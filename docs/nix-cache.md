# Nix Cache

The `attic` microvm on the hypervisor runs attic, a binary cache at `https://nix-cache.krsnik.at/main` (LAN and tailnet only).
Every machine that uses it also fills it: `attic-watch-store` pushes every path that lands in a machine's store, built or downloaded from cache.nixos.org.
So whichever machine needs a path first builds or fetches it, everyone else gets it from the LAN, and deploying something that was already fetched works without internet.

The vps doesn't use the cache: it is deployed with `remoteBuild = false`, so deploy-rs copies everything from the deploying machine anyway.
homebase, hypervisor and hypervisor-gpu are deployed with `remoteBuild = true` and fetch their dependencies from their own substituters, so they need it.

Everything is in `modules/system/hosts/server/hypervisor/services/nix-cache.nix`.

## Why attic and not harmonia

Harmonia serves the builder's own `/nix/store`.
That store has to be there at boot, so it can't live on an NVMe-oF drive (the connection only comes up after `network-online.target`), and a microvm's store is the hypervisor's, shared read-only.
Attic keeps its database and storage in `/var/lib/atticd`, which is an NVMe-oF mount, see [NVMe over Fabrics](nvme-of.md).

It also deduplicates chunks across NARs and drops paths by last use instead of all at once.

## Cleanup

Attic deletes paths not used for 6 months (`default-retention-period`), checked every 12 hours.
The machines' own stores are cleaned up as before; once a path is pushed, attic keeps it regardless.

## Services

In the `attic` microvm (`nix-cache` on the hypervisor):

- `atticd`: the cache, storage under `/var/lib/atticd` (NVMe-oF).
  Its database is PostgreSQL, with the data directory bind-mounted from `/var/lib/atticd/postgresql`.
  SQLite allows one writer at a time, and concurrent pushes plus narinfo lookups ran into pool timeouts (HTTP 500).
  The VM has 2 vCPUs and compresses with zstd level 3 (default 8): on one vCPU, compression was so slow that concurrent pushes held every database connection until the pool timed out, and their buffered data got atticd OOM-killed.
  Runs as a static `atticd` user because `DynamicUser` can't handle a mount point as its state directory.

- `attic-bootstrap`: one-shot after `atticd`, makes the cache reproducible from sops:

  1. waits until atticd answers HTTP,
  1. creates the cache `main` as public if it doesn't exist,
  1. writes the signing key from `attic/cache-key` into atticd's database,
  1. fails unless `attic cache info` shows `cachePublicKey`.

  Attic has no API to set a cache's key, it only generates one on `cache create`.
  It stores the key as a plain string in the `cache` table, in the same format as `nix key generate-secret`, so the key is written there with `psql`.
  If attic changes that, the last step makes the service fail instead of signing with a key no client trusts.
  It runs on every boot and is idempotent; a wiped volume comes back as an empty cache with the same key.

On every machine that uses the cache (`nix-cache-client`):

- `attic-watch-store`: pushes every new path in the store, including the ones from cache.nixos.org (`--ignore-upstream-cache-filter`).
  Paths already in the cache are skipped.
  Until the cache answers, it waits instead of failing, so a switch doesn't fail (and deploy-rs doesn't roll back) just because the cache isn't reachable.
  Paths added while it isn't running or the cache isn't reachable (a laptop away from home without the tailnet) are not pushed later.
  Its nix-daemon connection never closes, which blocks a new Nix's store migration (exclusive lock) in the bootloader step of a switch forever.
  So when a switch brings a different Nix, the pre-switch check `attic-watch-store-release-store` stops it and adds it to `/run/nixos/start-list`, from where switch-to-configuration starts it again (after `boot`, the reboot does).

Both services log in by writing `~/.config/attic/config.toml` with `printf`, a shell builtin, so tokens never show up in process arguments.

The vhost on homebase is not public, so the cache is only reachable from the private subnets and the tailnet.
That's why the cache is public in attic: pulling needs no token, only pushing does.

Pushes go through homebase's nginx, which streams them to attic (`proxy_request_buffering off`, with HTTP/1.1 because the uploads are chunked) with a 10-minute timeout, because single NARs can be GiBs.

Clients put the cache before cache.nixos.org with `?priority=30` (attic advertises 41, cache.nixos.org 40), use `connect-timeout = 3` so a missing internet connection fails fast, and `fallback = true` to build when nothing can be fetched.
`narinfo-cache-negative-ttl = 60` (default 3600): Nix remembers a missing path, and this cache fills while machines use it, so a miss from a minute ago is retried instead of going to cache.nixos.org for an hour.

## Trust

Every machine holds the push token, and attic signs whatever is pushed.
A stolen laptop could push a manipulated path that hasn't been built yet and every machine would trust it.
If a machine is lost, rotate the JWT secret and mint new tokens.

## Secrets

`secrets/host-keys/attic.sops.yaml`, encrypted for the host that runs it:

| Key | Content |
| --------------------------------- | ------------------------------------------------------------------ |
| `services/attic/ssh_host_ed25519` | the microvm's ssh host key, `just new-microvm-host-key attic` |

`secrets/services/attic.sops.yaml`, encrypted for the `attic` microvm:

| Key | Content |
| ----------------------- | ------------------------------------------------------------------------- |
| `nvmeofKey` | NVMe-oF DHCHAP key, see [NVMe over Fabrics](nvme-of.md) |
| `nvmeofCtrlKey` | NVMe-oF DHCHAP controller key |
| `atticd/environment` | `ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64="..."`, signs and verifies tokens |
| `attic/cache-key` | the cache's signing key (`nix-cache.krsnik.at-1:...`) |
| `attic/bootstrap-token` | token for `attic-bootstrap`: pull and create `main` |

`secrets/shared/nix-cache.sops.yaml`, encrypted for every machine with `nix-cache-client`:

| Key | Content |
| ------------------ | --------------------------------------------------- |
| `attic/push-token` | token for `attic-watch-store`: pull and push `main` |

### Generate the keys

Everything can be generated offline before the first deploy.

The cache's signing key: `nix run path:. -- new-attic-cache-key` writes it into sops and prints the public half for `cachePublicKey`.
Rotating it needs a new `cachePublicKey`; paths signed with the old key are re-signed when served.

The JWT secret and the tokens.
Tokens are JWTs signed with that secret, so `atticadm` mints them without a server or database.
`nix run path:. -- new-attic-tokens` generates a new secret, mints both tokens and writes all three into sops.
That rotates the secret and invalidates every existing token.

## Setup

1. Give `02:00:00:00:00:08` a static lease for `10.0.0.170` on the gateway (`inventory.attic`).

1. Prepare the NVMe-oF volume (~250 GB, ext4) as in [NVMe over Fabrics](nvme-of.md) and fill in `persist.volume` of the `attic` sandbox (`nix-cache.nix`).

1. Generate the microvm's host key with `just new-microvm-host-key attic`, put its keys into the inventory and run `just secrets-sync`:
   `secrets/services/attic.sops.yaml` is then readable by the microvm, and `secrets/shared/nix-cache.sops.yaml` by every machine with `nix-cache-client`.

1. Generate the keys (see [Generate the keys](#generate-the-keys)) and fill in `cachePublicKey`.

1. Deploy the hypervisor, which starts the microvm. `attic-bootstrap` creates the cache.

1. Deploy homebase, then the other hosts.

1. Paths that existed before `attic-watch-store` started are not pushed. Push the current systems once (logged in with the push token):

   ```sh
   attic push main /run/current-system
   ```

## Size

Measured 2026-11-20 by walking each host's runtime closure (sizes from the local store or cache.nixos.org, nothing built).
The walk gives x1 the same 31.8 GiB as `nix path-info -S /run/current-system` on x1.

| Host | Closure |
| -------------- | ------------------------------ |
| pc | 33.0 GiB |
| x1 | 31.8 GiB |
| t490 | 31.7 GiB |
| c13 | 31.2 GiB |
| hypervisor-gpu | 8.5 GiB |
| hypervisor | 5.5 GiB + 472 unbuilt paths |
| vps | 1.9 GiB |
| homebase | 1.7 GiB |
| **all hosts** | **39 GiB** + ~780 unbuilt paths |

- The workstations overlap almost completely.
  The largest paths are cef-binary (2 GiB), seerr, onlyoffice, rustc and qemu (~1 GiB each).
- Unbuilt paths (logseq, microvms, config units) have no known size, mostly small except logseq.
- Build-time inputs (compilers, sources, node/clojure deps) add roughly 20–50%.
- A nixpkgs bump that touches glibc/openssl adds a nearly full second copy (~40 GiB).
  nixpkgs was bumped once or twice between 2026-05 and 2026-11, so a 6-month cycle ends up at about 100–150 GiB.

The drive is 250 GB. Chunk deduplication should bring the real usage below these numbers.
Updating nixpkgs weekly would need about 500 GB.

## References

- [harmonia](https://github.com/nix-community/harmonia) (`real_nix_store`)
- [attic](https://docs.attic.rs/print.html)
- [nix-collect-garbage](https://nix.dev/manual/nix/2.28/command-ref/nix-collect-garbage)
- [nix.conf](https://nix.dev/manual/nix/2.28/command-ref/conf-file)

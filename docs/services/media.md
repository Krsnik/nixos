# Media (qBittorrent, Radarr, Sonarr, Prowlarr, FlareSolverr, Cleanuparr)

Each app runs in its own microvm on `hypervisor`.
qBittorrent, Prowlarr and FlareSolverr reach the internet only through the [VPN gateway](../vpn-gateway.md).
The apps only talk to each other through their domains (homebase's reverse proxy), so each VM only accepts connections from homebase.
The VPN clients resolve the domains through blocky on homebase (split DNS) and everything else through the VPN provider.
Each VM keeps its state on its own NVMe-oF volume ([NVMe over Fabrics](../nvme-of.md)), never on NFS, because SQLite on NFS risks corruption.

## Shared Volume

The apps' data is one folder of the TrueNAS dataset `TITAN/Media`: `Managed` (`inventory.volumes.managed`), mounted with `shared-volumes`.
It holds the downloads and the library, and nothing else, so the apps don't see the hand-curated rest of the dataset.
Radarr and Sonarr each mount it **as a whole** at `/data`: they create the hardlinks, and hardlinks don't cross mounts, even mounts of the same dataset.
So `Downloads` and the library folders have to stay in one folder of one dataset.
qBittorrent and Cleanuparr only mount `Downloads`, at `/data/Downloads` (Cleanuparr read-only): neither needs the library, and a file's link count is visible from its download path.
Everyone sees the downloads at the same paths, so no remote path mappings are needed.
Jellyfin mounts the library folders read-only under `/media`, alongside `Music` and `YouTube` from the rest of the dataset (`inventory.volumes.media`).

| Path | Owner | Mode | Written by |
| --------------------------------------------------- | ------------------- | ------ | ----------- |
| `/data/Movies` | `radarr:media` | `755` | Radarr |
| `/data/Shows`, `/data/Anime` | `sonarr:media` | `755` | Sonarr |
| `/data/Downloads/…` (below) | `qbittorrent:media` | `750` | qBittorrent |

```
/data/Downloads/
├── .incomplete/                     in-progress downloads
├── manual/                          default save path: torrents without a category
├── movies/   movies-imported/       Radarr's category and post-import category
└── shows/    shows-imported/        Sonarr's (shows and anime)
```

- Sonarr uses one category for shows and anime: where an episode is imported to depends on its series' root folder, not on the category.
- After an import, Radarr and Sonarr move the torrent to its `-imported` category. The category only still holds torrents that haven't been imported.
- Radarr and Sonarr read the downloads through the `media` group and import them as hardlinks. They can't change or delete downloads. qBittorrent removes torrents when the apps ask it to through its API.
- A hardlinked file keeps qBittorrent's owner (`qbittorrent:media 0640`). Renaming and deleting it in the library only needs write access to the library directory.
- `fs.protected_hardlinks = 0` in the Radarr and Sonarr VMs.
  With the default `1`, the kernel only lets you hardlink files you own or can write.
  These VMs run nothing else, so the VM boundary replaces that protection.
- All apps run with umask `0027`, so new files are readable by `media` and not by everyone.
  In Radarr and Sonarr, leave *Settings → Media Management → Set Permissions* off.

## IDs

Fixed in `inventory.ids`. The VMs' roots are wiped on every restart, so a fixed ID keeps each app's state on its volume readable.

| Name | ID | On the NAS |
| ----------------- | ---- | ---------------------------- |
| `media` (group) | 568 | `apps` |
| `qbittorrent` | 3001 | `qbittorrent` |
| `radarr` | 3002 | `radarr` |
| `sonarr` | 3003 | `sonarr` |
| `prowlarr` | 3004 | – (no media access) |
| `cleanuparr` | 3005 | – (read-only, mapped to `apps`) |

`media` is TrueNAS' `apps` group, which already owned the media.
Only the apps that write get their own NAS user, so the NAS keeps them out of each other's folders.
Read-only consumers (Cleanuparr, Jellyfin) are mapped to `apps`: they read through the group, and their shares can't write anyway.

## TrueNAS

1. Create the users `qbittorrent`, `radarr` and `sonarr` with the UIDs above and primary group `apps` (568).

1. Create one NFS share per VM, limited to its IP, with *Mapall User* set to its user and *Mapall Group* to `apps`:

   - qBittorrent `10.0.0.173`: `/mnt/TITAN/Media/Managed/Downloads`
   - Radarr `10.0.0.175`: `/mnt/TITAN/Media/Managed`
   - Sonarr `10.0.0.176`: `/mnt/TITAN/Media/Managed`

   With this, the NAS decides who a VM is, not the VM. Even root in a compromised qBittorrent VM is only `qbittorrent` on the NAS.

1. Create a **read-only** NFS share of `/mnt/TITAN/Media/Managed/Downloads` for Cleanuparr (`10.0.0.179`), with *Mapall User* and *Mapall Group* `apps`.

1. Jellyfin (`10.0.0.177`) gets one **read-only** share per library folder, with *Mapall User* and *Mapall Group* `apps`:
   `/mnt/TITAN/Media/Managed/Movies`, `/mnt/TITAN/Media/Managed/Shows`, `/mnt/TITAN/Media/Managed/Anime`, `/mnt/TITAN/Media/Music` and `/mnt/TITAN/Media/YouTube`.
   It reads through the `apps` group. Without mapall, the NAS may ignore the groups Jellyfin sends
   (*Support >16 groups* in the NFS service makes it look them up itself, and it doesn't know Jellyfin's UID),
   and folders the apps create (`750`) stay closed to it.

1. Set the owners and modes from the table above, once:

   ```sh
   chown -R radarr:apps /mnt/TITAN/Media/Managed/Movies
   chown -R sonarr:apps /mnt/TITAN/Media/Managed/Shows /mnt/TITAN/Media/Managed/Anime
   chown -R qbittorrent:apps /mnt/TITAN/Media/Managed/Downloads
   ```

1. Create the zvols for `qbittorrent`, `radarr`, `sonarr`, `prowlarr` and `cleanuparr` ([NVMe over Fabrics](../nvme-of.md)).

## Setup

The apps start without any configuration, so they're set up in their web UIs.
Everything refers to the other apps by domain: each app's VM only accepts connections from homebase's reverse proxy.

1. qBittorrent (`https://qbittorrent.krsnik.at`):
   - The first login uses a temporary password, printed in the VM's journal (`journalctl -u qbittorrent`). Change it right away.
   - Turn off *Host header validation*, or add the domain to it.
   - Default Torrent Management Mode: *Automatic*; *When Torrent Category changed*: *Relocate torrent*; *Use Category paths in Manual Mode* on.
   - Default save path: `/data/Downloads/manual`. Incomplete downloads: `/data/Downloads/.incomplete`.
   - Categories `movies`, `movies-imported`, `shows` and `shows-imported`, each with its **absolute** path (`/data/Downloads/movies`, …): relative ones resolve against the default save path.
1. Radarr and Sonarr (`https://radarr.krsnik.at`, `https://sonarr.krsnik.at`):
   - Set authentication on the first visit.
   - Root folders: `/data/Movies` for Radarr, `/data/Shows` and `/data/Anime` for Sonarr.
     Add the existing media with *Library Import*. It only registers the files where they are.
   - *Media Management*: *Use Hardlinks instead of Copy* on (the default), *Set Permissions* off.
   - Download client: qBittorrent at `qbittorrent.krsnik.at`, port 443, SSL on.
     Category `movies` with post-import category `movies-imported` (Radarr), `shows` and `shows-imported` (Sonarr).
1. Prowlarr (`https://prowlarr.krsnik.at`):
   - *Apps*: Radarr and Sonarr with their domains and API keys. The Prowlarr server is `https://prowlarr.krsnik.at`.
   - *Indexer Proxies*: FlareSolverr at `https://flaresolverr.krsnik.at`, with a tag for the indexers that need it.
1. Everything else that talks to the apps needs the new API keys:
   - Seerr (on `hypervisor-gpu`)
   - Cleanuparr (`https://cleanuparr.krsnik.at`), with the apps and qBittorrent by domain.
     Its download cleaner sees the downloads under the same `/data` paths as qBittorrent.
   - Jellyfin notifications (*Connect* in Radarr and Sonarr)

# Media (qBittorrent, Radarr, Sonarr, Prowlarr, FlareSolverr)

Each app runs in its own microvm on `hypervisor`.
qBittorrent, Prowlarr and FlareSolverr reach the internet only through the [VPN gateway](../vpn-gateway.md).
The apps only talk to each other through their domains (homebase's reverse proxy), so each VM only accepts connections from homebase.
The VPN clients resolve the domains through blocky on homebase (split DNS) and everything else through the VPN provider.
Each VM keeps its state on its own NVMe-oF volume ([NVMe over Fabrics](../nvme-of.md)), never on NFS, because SQLite on NFS risks corruption.

## Shared Volume

The media is one TrueNAS dataset, `TITAN/Media` (`inventory.volumes.media`), mounted with `shared-volumes`.
qBittorrent, Radarr and Sonarr each mount it **as a whole** at `/data`.
Hardlinks don't cross mounts, even mounts of the same dataset.
All three see the same paths, so no remote path mappings are needed.
Jellyfin mounts the library directories read-only under `/media`.

| Path | Owner | Mode | Written by |
| --------------------------------------------------- | ------------------- | ------ | ----------- |
| `/data/Movies` | `radarr:media` | `2755` | Radarr |
| `/data/Shows`, `/data/Anime` | `sonarr:media` | `2755` | Sonarr |
| `/data/<downloads>/{movies,shows,anime,.incomplete}` | `qbittorrent:media` | `2750` | qBittorrent |

- qBittorrent's categories `movies`, `shows` and `anime` save to the matching download directories.
- Radarr and Sonarr read the downloads through the `media` group and import them as hardlinks. They can't change or delete downloads. qBittorrent removes torrents when the apps ask it to through its API.
- A hardlinked file keeps qBittorrent's owner (`qbittorrent:media 0640`). Renaming and deleting it in the library only needs write access to the library directory.
- `fs.protected_hardlinks = 0` in the Radarr and Sonarr VMs.
  With the default `1`, the kernel only lets you hardlink files you own or can write.
  These VMs run nothing else, so the VM boundary replaces that protection.
- All apps run with umask `0027`, so new files are readable by `media` and not by everyone.
  In Radarr and Sonarr, leave *Settings → Media Management → Set Permissions* off.

## IDs

Fixed in `inventory.ids`, and the same on the NAS:

| Name | ID |
| ----------------- | ---- |
| `media` (group) | 568 |
| `qbittorrent` | 3001 |
| `radarr` | 3002 |
| `sonarr` | 3003 |
| `prowlarr` | 3004 |

`media` is TrueNAS' `apps` group, which already owned the media.

## TrueNAS

1. Create the users `qbittorrent`, `radarr` and `sonarr` with the UIDs above and primary group `apps` (568).

1. Create one NFS share of `/mnt/TITAN/Media` per VM, limited to its IP, with *Mapall User* set to its user and *Mapall Group* to `apps`:

   - qBittorrent `10.0.0.173`
   - Radarr `10.0.0.175`
   - Sonarr `10.0.0.176`

   With this, the NAS decides who a VM is, not the VM. Even root in a compromised qBittorrent VM is only `qbittorrent` on the NAS.

1. Set the owners and modes from the table above, once:

   ```sh
   chown -R radarr:apps /mnt/TITAN/Media/Movies
   chown -R sonarr:apps /mnt/TITAN/Media/Shows /mnt/TITAN/Media/Anime
   chown -R qbittorrent:apps /mnt/TITAN/Media/<downloads>
   chmod 2755 /mnt/TITAN/Media/Movies /mnt/TITAN/Media/Shows /mnt/TITAN/Media/Anime
   find /mnt/TITAN/Media/<downloads> -type d -exec chmod 2750 {} +
   ```

1. Create the zvols for `qbittorrent`, `radarr`, `sonarr` and `prowlarr` ([NVMe over Fabrics](../nvme-of.md)).

## Setup

The apps start without any configuration, so they're set up in their web UIs.
Everything refers to the other apps by domain: each app's VM only accepts connections from homebase's reverse proxy.

1. qBittorrent (`https://qbittorrent.krsnik.at`):
   - The first login uses a temporary password, printed in the VM's journal (`journalctl -u qbittorrent`). Change it right away.
   - Turn off *Host header validation*, or add the domain to it.
   - Default save path: `/data/<downloads>`. Incomplete downloads: `/data/<downloads>/.incomplete`.
   - Categories `movies`, `shows` and `anime` with the matching subdirectories.
1. Radarr and Sonarr (`https://radarr.krsnik.at`, `https://sonarr.krsnik.at`):
   - Set authentication on the first visit.
   - Root folders: `/data/Movies` for Radarr, `/data/Shows` and `/data/Anime` for Sonarr.
     Add the existing media with *Library Import*. It only registers the files where they are.
   - *Media Management*: *Use Hardlinks instead of Copy* on (the default), *Set Permissions* off.
   - Download client: qBittorrent at `qbittorrent.krsnik.at`, port 443, SSL on, with the category `movies`, `shows` or `anime`.
1. Prowlarr (`https://prowlarr.krsnik.at`):
   - *Apps*: Radarr and Sonarr with their domains and API keys. The Prowlarr server is `https://prowlarr.krsnik.at`.
   - *Indexer Proxies*: FlareSolverr at `https://flaresolverr.krsnik.at`, with a tag for the indexers that need it.
1. Everything else that talks to the apps needs the new API keys:
   - Seerr (on `hypervisor-gpu`)
   - Cleanuparr (still a TrueNAS app)
   - Jellyfin notifications (*Connect* in Radarr and Sonarr)

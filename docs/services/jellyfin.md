# Jellyfin

## NFS Mounts

The library folders are mounted read-only under `/media` (`shared-volumes`): `Movies`, `Shows` and `Anime` from the `managed` volume, `Music` and `YouTube` from `media`.
Their NFS shares on the NAS only allow this one IP and map it to `apps`, the group the media apps create their files for ([Media](media.md)).

## New Media

Jellyfin can't watch NFS mounts for changes, so it only finds new files at its next library scan.
Radarr and Sonarr trigger one after each import: *Settings → Connect → Emby / Jellyfin*, with *Update Library* on.

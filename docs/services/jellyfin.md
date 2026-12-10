# Jellyfin

## NFS Mounts

The library directories of the `media` volume (`shared-volumes`) are mounted read-only under `/media`.
Their NFS exports on the NAS only allow one IP.
`jellyfin` is in the `media` group, which the media apps create their files for ([Media](media.md)).

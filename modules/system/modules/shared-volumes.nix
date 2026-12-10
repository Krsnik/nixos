{ self, ... }: {
  flake = {
    # Data shared between machines, used like docker volumes: a consumer names a volume from the inventory
    # (`inventory.volumes`) and where it wants it, not the server or its protocol. Today every volume is an NFS export of the NAS;
    # when the storage moves, only this module changes.
    #
    # Per-service state (databases, config) does not belong here: it stays on that service's own NVMe-oF volume (nvme-of),
    # since a block device is faster and SQLite on NFS risks corruption.
    nixosModules.shared-volumes =
      { config, lib, ... }:
      let
        cfg = config.shared-volumes;
      in
      {
        key = "shared-volumes";

        options.shared-volumes.mounts = lib.mkOption {
          description = "Shared volumes to mount, keyed by mount point.";
          default = { };
          example = {
            "/data" = {
              volume = "media";
              services = [ "radarr" ];
            };
          };
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                volume = lib.mkOption {
                  type = lib.types.enum (lib.attrNames self.inventory.volumes);
                  description = "Name of the volume in `inventory.volumes`.";
                };

                subPath = lib.mkOption {
                  type = lib.types.str;
                  default = "";
                  example = "Movies";
                  description = ''
                    Directory within the volume to mount instead of its root.
                    Hardlinks only work within one mount: a service that links between two directories needs the root (or a common parent) mounted once.
                  '';
                };

                readOnly = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                };

                nofail = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = ''
                    Whether boot continues when this mount fails.
                    Keep this off on a machine dedicated to the services using the volume, so they fail visibly instead of running against an empty directory.
                  '';
                };

                services = lib.mkOption {
                  type = with lib.types; listOf str;
                  default = [ ];
                  example = [ "radarr" ];
                  description = "Services that need this mount: they get `RequiresMountsFor=` it, so they never run against the empty mount point.";
                };
              };
            }
          );
        };

        config = lib.mkIf (cfg.mounts != { }) {
          systemd.network.wait-online = lib.mkIf config.networking.useNetworkd {
            enable = true;
            anyInterface = true;
          };

          fileSystems = lib.mapAttrs (
            _mountPoint: mount:
            let
              volume = self.inventory.volumes.${mount.volume};
            in
            {
              device = "${self.inventory.${volume.node}.ip}:${volume.export}${
                lib.optionalString (mount.subPath != "") "/${mount.subPath}"
              }";
              fsType = "nfs";
              options = [
                "_netdev"
                "nfsvers=4.2"
                "noatime"
              ]
              ++ lib.optional mount.readOnly "ro"
              ++ lib.optional mount.nofail "nofail";
            }
          ) cfg.mounts;

          systemd.services = lib.mkMerge (
            lib.mapAttrsToList (
              mountPoint: mount:
              lib.genAttrs mount.services (_: {
                unitConfig.RequiresMountsFor = [ mountPoint ];
              })
            ) cfg.mounts
          );
        };
      };

    # The group that owns the shared media (docs/services/media.md), the same GID on every machine and on the NAS.
    nixosModules.media-group = {
      users.groups.media.gid = self.inventory.ids.media.gid;
    };
  };
}

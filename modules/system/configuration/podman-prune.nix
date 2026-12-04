{
  flake = {
    # Podman never deletes images by itself, so images and CI pulls pile up.
    # virtualisation.podman.autoPrune only covers root's storage, so every rootless container user gets its own timer.
    # --all also removes unused (not only dangling) images: oci-containers load theirs from the Nix store on every start.
    nixosModules.podman-prune =
      { config, lib, ... }:
      let
        podman = config.virtualisation.podman;
        rootlessUsers = lib.unique (
          lib.filter (user: user != "root") (
            lib.mapAttrsToList (
              _: container: container.podman.user or "root"
            ) config.virtualisation.oci-containers.containers
          )
        );
      in
      lib.mkIf podman.enable {
        virtualisation.podman.autoPrune = {
          enable = true;
          dates = "weekly";
          flags = [ "--all" ];
        };

        systemd.services = lib.listToAttrs (
          map (
            user:
            lib.nameValuePair "podman-prune-${user}" {
              description = "Prune ${user}'s rootless podman resources";
              startAt = "weekly";
              # Same environment as oci-containers' rootless units.
              after = [ "linger-users.service" ];
              environment.HOME = config.users.users.${user}.home;
              path = [ "/run/wrappers" ];
              serviceConfig = {
                Type = "oneshot";
                User = user;
                ExecStart = "${lib.getExe podman.package} system prune --force --all";
              };
            }
          ) rootlessUsers
        );
      };
  };
}

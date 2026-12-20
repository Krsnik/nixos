{ self, ... }: {
  flake = {
    # Runs on hypervisor-gpu for now; it needs no GPU and becomes a microVM on hypervisor once its keys exist
    # (runtime, vm, persist.volume.hostNqn).
    nixosModules.seerr = self.lib.sandbox "seerr" (
      { guest, ... }: {
        runtime = "host";

        expose.requests = {
          port = 5055;
          public = true;
          vhost.extraConfig = ''
            client_max_body_size 0M;
          '';
        };

        persist.volume = {
          uuid = "513964af-9d61-45d9-82c6-49c5b89c0770";
          mountPoint = guest.services.seerr.configDir;
          services = [ "seerr" ];
          # The host runs other services too, so a missing volume must not hold up its boot.
          nofail = true;
        };

        nixos =
          {
            config,
            lib,
            sandbox,
            ...
          }:
          {
            users = {
              users.seerr = {
                isSystemUser = true;
                group = config.users.groups.seerr.name;
              };
              groups.seerr = { };
            };

            # The state dir is an NVMe-oF mount. DynamicUser would try to move it into /var/lib/private (EBUSY on a mountpoint).
            systemd.services.seerr.serviceConfig = {
              DynamicUser = lib.mkForce false;
              User = config.users.users.seerr.name;
              Group = config.users.users.seerr.group;
            };

            services.seerr = {
              enable = true;
              inherit (sandbox.expose.requests) port;
              # Pinned so the stateVersion-dependent default (/var/lib/jellyseerr/config before 26.05) can't move it off the mount.
              configDir = "/var/lib/seerr";
            };
          };
      }
    );
  };
}

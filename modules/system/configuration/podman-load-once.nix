{ self, ... }: {
  flake = {
    # NixOS runs `podman load` before every container start, which reads the whole image file again even when it is loaded.
    # Here a container runs its image under a name made from the image file's store hash (lib.dockerImage), given to the
    # image once it is loaded: while that name exists, exactly this image is there, also after an update or a rollback.
    # Outlives a reboot only where podman's storage does (persist.cache).
    nixosModules.podman-load-once =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.virtualisation.oci-containers;
        pinned = lib.filterAttrs (_: container: container.imageFile != null) cfg.containers;
      in
      lib.mkIf (cfg.backend == "podman" && pinned != { }) {
        assertions = lib.mapAttrsToList (name: container: {
          assertion = lib.hasPrefix "localhost/" container.image && container.login.registry == null;
          message = "podman-load-once: container ${name} has to take image and imageFile from lib.dockerImage, without a registry login.";
        }) pinned;

        # In place of the NixOS module's own pre-start script, which does the same but always loads.
        systemd.services = lib.mapAttrs' (
          name: container:
          lib.nameValuePair container.serviceName {
            serviceConfig.ExecStartPre = lib.mkForce [
              (pkgs.writeShellScript "podman-pre-start-${name}" ''
                set -euo pipefail
                podman rm -f ${name} || true
                if podman image exists ${container.image}; then
                  echo "image already loaded: ${container.image}"
                else
                  loaded=$(podman load --quiet -i ${container.imageFile})
                  echo "$loaded"
                  podman tag "''${loaded#Loaded image: }" ${container.image}
                fi
                rm -f /run/${name}/ctr-id
              '')
            ];
          }
        ) pinned;
      };
  };

  perSystem = { pkgs, lib, ... }: {
    # A rootless container's image is loaded on the first boot and found again after a reboot.
    checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
      podman-load-once = pkgs.testers.runNixOSTest {
        name = "podman-load-once";
        nodes.machine = {
          imports = [ self.nixosModules.podman-load-once ];
          users.users.app = {
            isSystemUser = true;
            uid = 900;
            group = "app";
            linger = true;
            home = "/var/lib/app";
            createHome = true;
            autoSubUidGidRange = true;
          };
          users.groups.app = { };
          virtualisation.oci-containers = {
            backend = "podman";
            containers.app = {
              podman.user = "app";
              image = "localhost/app:storehash";
              imageFile = pkgs.dockerTools.buildImage {
                name = "example.com/some/app";
                tag = "latest";
                copyToRoot = pkgs.busybox;
                config.Cmd = [
                  "/bin/sleep"
                  "infinity"
                ];
              };
            };
          };
        };
        testScript = ''
          unit_log = "journalctl -b -u podman-app --no-pager"
          machine.wait_for_unit("podman-app.service")
          machine.succeed(f"{unit_log} | grep 'Loaded image: example.com/some/app:latest'")

          machine.shutdown()
          machine.wait_for_unit("podman-app.service")
          machine.succeed(f"{unit_log} | grep 'image already loaded: localhost/app:storehash'")
          machine.fail(f"{unit_log} | grep 'Loaded image'")
          machine.succeed("pgrep -f 'sleep infinity'")
        '';
      };
    };
  };
}

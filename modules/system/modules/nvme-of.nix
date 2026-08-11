{
  flake = {
    nixosModules.nvme-of =
      {
        lib,
        pkgs,
        config,
        ...
      }:
      let
        cfg = config.nvme-of;

        connectServiceName = target: "nvmeof-connect@${target.name}";

        connectServices = lib.listToAttrs (
          map (
            target:
            lib.nameValuePair (connectServiceName target) {
              description = "Connect NVMe-oF target ${target.name}";
              wantedBy = [
                "remote-fs.target"
                "sysinit-reactivation.target"
              ];
              before = [ "remote-fs.target" ];
              after = [
                "network-online.target"
                "nvmeof-prune-stale.service"
              ];
              wants = [
                "network-online.target"
                "nvmeof-prune-stale.service"
              ];

              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                TimeoutStartSec = 30;
                TimeoutStopSec = 20;
              };

              script = ''
                set -euo pipefail

                stdout_file="$(mktemp)"
                stderr_file="$(mktemp)"
                trap 'rm -f "$stdout_file" "$stderr_file"' EXIT

                connect_rc=0
                if ! ${lib.getExe pkgs.nvme-cli} connect \
                  --transport=tcp \
                  --nqn=${target.nqn} \
                  --traddr=${cfg.address} \
                  --trsvcid=${toString cfg.port} \
                  --reconnect-delay=2 \
                  --ctrl-loss-tmo=10 \
                  > >(${lib.getExe' pkgs.coreutils "tee"} "$stdout_file") \
                  2> >(${lib.getExe' pkgs.coreutils "tee"} "$stderr_file" >&2); then
                  connect_rc=$?
                fi

                connect_stdout="$(cat "$stdout_file")"
                connect_stderr="$(cat "$stderr_file")"

                if [ "$connect_rc" -eq 0 ]; then
                  exit 0
                fi

                if [ "$connect_rc" -eq 1 ] && [ "$connect_stdout" = "already connected" ]; then
                  exit 0
                fi

                exit "$connect_rc"
              '';
            }
          ) cfg.targets
        );

        pruneServices = {
          nvmeof-prune-stale = {
            description = "Disconnect stale NVMe-oF targets";
            wantedBy = [
              "remote-fs.target"
              "sysinit-reactivation.target"
            ];
            before = [ "remote-fs.target" ];
            after = [ "network-online.target" ];
            wants = [ "network-online.target" ];

            script = ''
              set -e

              desired_nqns=(${lib.concatMapStrings (target: "  \"${target.nqn}\"\n") cfg.targets})

              while IFS= read -r current_nqn; do
                [ -n "$current_nqn" ] || continue

                keep=0
                for desired_nqn in "''${desired_nqns[@]}"; do
                  if [ "$current_nqn" = "$desired_nqn" ]; then
                    keep=1
                    break
                  fi
                done

                if [ "$keep" -eq 0 ]; then
                  echo "Disconnecting stale NVMe-oF target: $current_nqn"
                  ${lib.getExe pkgs.nvme-cli} disconnect --nqn "$current_nqn"
                fi
              done < <(
                ${lib.getExe pkgs.nvme-cli} list-subsys --output-format=json 2>/dev/null \
                  | ${lib.getExe pkgs.jq} -r '.. | objects | .NQN? // empty' \
                  | sort -u
              )

              echo "Connected NVMe-oF devices after reconcile:"
              ${lib.getExe pkgs.nvme-cli} list || true
            '';

            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              TimeoutStartSec = 30;
            };
          };
        };
      in
      {
        key = "nvme-of";

        options.nvme-of = {
          enable = lib.mkEnableOption "nvme-of";

          address = lib.mkOption {
            type = lib.types.str;
          };

          port = lib.mkOption {
            type = lib.types.int;
            default = 4420;
          };

          targets = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule ({
                options = {
                  name = lib.mkOption {
                    type = lib.types.str;
                  };

                  nqn = lib.mkOption {
                    type = lib.types.str;
                  };
                };
              })
            );
            default = [ ];
          };
        };

        config = lib.mkIf cfg.enable {
          boot = {
            kernelModules = [
              "nvme_fabrics"
              "nvme_tcp"
            ];
          };

          systemd.services = connectServices // pruneServices;
        };
      };
  };
}

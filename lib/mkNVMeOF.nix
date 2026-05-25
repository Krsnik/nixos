# Helper function to create declarative NVMe-oF target configuration
# Usage in your config:
#   let
#     nvmeof = import ../lib/mkNVMeOF.nix { inherit lib pkgs; };
#   in
#   nvmeof.mkNVMeOFService {
#     address = "10.0.0.101";
#     port = 4420;
#     targets = [
#       { name = "anki-sync-server"; nqn = "nqn.2016-06.org.truenas:anki-sync-server"; }
#       { name = "jellyfin"; nqn = "nqn.2016-06.org.truenas:jellyfin"; }
#     ];
#   }

{ lib, pkgs }:
let
  inherit (lib)
    concatMapStrings
    getExe
    listToAttrs
    map
    nameValuePair
    ;
  inherit (pkgs) nvme-cli jq coreutils;
in
{
  # Connect to all configured NVMe-oF targets.
  # Generates one connect service per target plus a prune service that
  # disconnects stale NQNs no longer present in the declarative target list.
  mkNVMeOFService =
    {
      address,
      port ? 4420,
      targets, # { name, nqn }
    }:
    let
      connectServiceName = target: "nvmeof-connect@${target.name}";

      connectServices = listToAttrs (
        map (
          target:
          nameValuePair (connectServiceName target) {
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
              if ! ${getExe nvme-cli} connect \
                --transport=tcp \
                --nqn=${target.nqn} \
                --traddr=${address} \
                --trsvcid=${toString port} \
                --reconnect-delay=2 \
                --ctrl-loss-tmo=10 \
                > >(${coreutils}/bin/tee "$stdout_file") \
                2> >(${coreutils}/bin/tee "$stderr_file" >&2); then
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
        ) targets
      );

      pruneService = {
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

          desired_nqns=(
          ${concatMapStrings (target: "  \"${target.nqn}\"\n") targets}          )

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
              ${getExe nvme-cli} disconnect --nqn "$current_nqn"
            fi
          done < <(
            ${getExe nvme-cli} list-subsys --output-format=json 2>/dev/null \
              | ${getExe jq} -r '.. | objects | .NQN? // empty' \
              | sort -u
          )

          echo "Connected NVMe-oF devices after reconcile:"
          ${getExe nvme-cli} list || true
        '';

        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          TimeoutStartSec = 30;
        };
      };
    in
    {
      boot = {
        kernelModules = [
          "nvme_fabrics"
          "nvme_tcp"
        ];
      };

      systemd.services = connectServices // {
        nvmeof-prune-stale = pruneService;
      };
    };

  # # Generate fileSystems entries from target list
  # # Device path is discovered using the NQN
  # mkFileSystems =
  #   {
  #     targets,
  #     mountPathPrefix ? "/state",
  #   }:
  #   lib.listToAttrs (
  #     map (t: {
  #       name = "${mountPathPrefix}/${t.name}";
  #       value = {
  #         # Device will be /dev/nvmeXnY once discovered
  #         # Use glob pattern to match by device name
  #         device = "/dev/disk/by-id/nvme-*${lib.replaceStrings [ ":" ] [ "_" ] t.nqn}*";
  #         fsType = "ext4";
  #         options = [
  #           "defaults"
  #           "nofail"
  #         ];
  #         # Ensure parent directory exists
  #         depends = [ mountPathPrefix ];
  #       };
  #     }) targets
  #   );

  # # Convenience: combine service + filesystems
  # mkTargets =
  #   {
  #     address,
  #     port ? 4420,
  #     targets,
  #     mountPathPrefix ? "/state",
  #   }:
  #   lib.recursiveUpdate (mkNVMeOFService { inherit address port targets; }) {
  #     fileSystems = mkFileSystems { inherit targets mountPathPrefix; };
  #   };
}

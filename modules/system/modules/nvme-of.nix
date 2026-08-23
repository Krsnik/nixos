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
      in
      {
        key = "nvme-of";

        options.nvme-of = {
          pruneServiceName = lib.mkOption {
            type = lib.types.str;
            default = "nvme-of-prune-stale";
          };

          targets = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submodule (
                { name, ... }: {
                  options = {
                    enable = lib.mkEnableOption "the NVME-oF target" // {
                      default = true;
                    };

                    address = lib.mkOption {
                      type = lib.types.str;
                    };

                    port = lib.mkOption {
                      type = lib.types.port;
                      default = 4420;
                    };

                    nqn = lib.mkOption {
                      type = lib.types.str;
                    };

                    hostNqn = lib.mkOption {
                      type = with lib.types; nullOr str;
                      description = "Can be generated with the `nvme gen-hostnqn` provided by `pkgs.nvme-cli`";
                      example = "nqn.2014-08.org.nvmexpress:uuid:77d99c75-0925-4edf-874e-b7d208a3f16b";
                      default = null;
                    };

                    dhchapSecretFile = lib.mkOption {
                      type = with lib.types; nullOr path;
                      description = "Path to a file containing the CHAP secret for mutual authentication. If not provided, no authentication will be used.";
                      default = null;
                    };

                    dhchapCtrlSecretFile = lib.mkOption {
                      type = with lib.types; nullOr path;
                      description = "Path to a file containing the CHAP secret for bi-directional authentication. If not provided, no authentication will be used.";
                      default = null;
                    };

                    extrArgs = lib.mkOption {
                      type = with lib.types; listOf str;
                      description = "Additional arguments to pass to the `nvme connect` command.";
                      example = [ "--tls" ];
                      default = [
                        "--transport=tcp"
                        "--reconnect-delay=2"
                        "--ctrl-loss-tmo=10"
                      ];
                    };

                    restartTriggers = lib.mkOption {
                      type = with lib.types; listOf anything;
                      description = "additional restart triggers for the `nvmeof-connect@<target>.service` systemd service.";
                      default = [ ];
                    };

                    serviceName = lib.mkOption {
                      type = lib.types.str;
                      description = "Systemd service name for the NVMe-oF target connection service.";
                      defaultText = "nvme-of-connect@<name>";
                      default = "nvme-of-connect@${name}";
                    };
                  };
                }
              )
            );
            default = { };
          };
        };

        config = {
          assertions = builtins.attrValues (
            builtins.mapAttrs (name: target: {
              assertion = !(target.dhchapSecretFile != null && target.hostNqn == null);
              message = "dhchapSecretFile is set but hostNqn is not set for target ${name}. Please set hostNqn to enable mutual authentication.";
            }) cfg.targets
          );

          boot = {
            kernelModules = [
              "nvme_fabrics"
              "nvme_tcp"
            ];
          };

          systemd.services =
            (lib.attrsets.mapAttrs' (
              name: target:
              lib.attrsets.nameValuePair target.serviceName (
                lib.mkIf target.enable {
                  description = "Connect NVMe-oF target ${name}";
                  wantedBy = [
                    "remote-fs.target"
                    "sysinit-reactivation.target"
                  ];
                  before = [ "remote-fs.target" ];
                  after = [
                    "network-online.target"
                    "${cfg.pruneServiceName}.service"
                  ];
                  wants = [
                    "network-online.target"
                    "${cfg.pruneServiceName}.service"
                  ];

                  restartTriggers = [
                    (builtins.toJSON target)
                  ]
                  ++ target.restartTriggers;

                  serviceConfig = {
                    Type = "oneshot";
                    RemainAfterExit = true;
                    TimeoutStartSec = 30;
                    TimeoutStopSec = 20;
                  };

                  script = ''
                    set -euo pipefail

                    # Disconnect an existing connection first so a service restart applies the current target configuration.
                    if ${lib.getExe pkgs.nvme-cli} list-subsys --output-format=json \
                        | ${lib.getExe pkgs.jq} -e \
                            --arg nqn ${lib.escapeShellArg target.nqn} \
                            '.. | objects | select(.NQN? == $nqn)' \
                            > /dev/null
                    then
                      echo "Disconnecting existing NVMe-oF target: ${target.nqn}"
                      ${lib.getExe pkgs.nvme-cli} disconnect --nqn ${lib.escapeShellArg target.nqn}
                    fi

                    ${lib.getExe pkgs.nvme-cli} connect \
                      ${
                        lib.escapeShellArgs (
                          [
                            "--nqn=${target.nqn}"
                            "--traddr=${target.address}"
                            "--trsvcid=${toString target.port}"
                          ]
                          ++ lib.optional (target.hostNqn != null) "--hostnqn=${target.hostNqn}"
                          ++ target.extrArgs
                        )
                      } \
                      ${
                        lib.optionalString (
                          target.dhchapSecretFile != null
                        ) ''--dhchap-secret="$(< ${lib.escapeShellArg target.dhchapSecretFile})"''
                      } \
                      ${lib.optionalString (
                        target.dhchapCtrlSecretFile != null
                      ) ''--dhchap-ctrl-secret="$(< ${lib.escapeShellArg target.dhchapCtrlSecretFile})"''}
                  '';
                }
              )
            ) cfg.targets)
            // {
              ${cfg.pruneServiceName} =
                lib.mkIf (builtins.any (target: target.enable) (builtins.attrValues cfg.targets))
                  {
                    description = "Disconnect stale NVMe-oF targets";

                    wantedBy = [
                      "remote-fs.target"
                      "sysinit-reactivation.target"
                    ];

                    before = [ "remote-fs.target" ];
                    after = [ "network-online.target" ];
                    wants = [ "network-online.target" ];

                    restartTriggers = (lib.naturalSort (map (target: target.nqn) (builtins.attrValues cfg.targets)));

                    serviceConfig = {
                      Type = "oneshot";
                      TimeoutStartSec = 30;
                    };

                    script = ''
                      set -euo pipefail

                      declare -A desired_nqns=(
                        ${lib.strings.concatStringsSep "\n" (
                          map (target: "[${lib.escapeShellArg target.nqn}]=1") (builtins.attrValues cfg.targets)
                        )}
                      )

                      while IFS= read -r nqn; do
                        if [[ -z "''${desired_nqns[$nqn]+x}" ]]; then
                          echo "Disconnecting stale NVMe-oF target: $nqn"
                          ${lib.getExe pkgs.nvme-cli} disconnect --nqn "$nqn"
                        fi
                      done < <(
                        ${lib.getExe pkgs.nvme-cli} list-subsys --output-format=json \
                          | ${lib.getExe pkgs.jq} -r '.. | objects | .NQN? // empty' \
                          | sort -u
                      )
                    '';
                  };
            };
        };
      };
  };
}

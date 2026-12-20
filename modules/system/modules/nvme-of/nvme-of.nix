{ self, ... }: {
  flake = {
    nixosModules.nvme-of =
      {
        lib,
        pkgs,
        config,
        utils,
        ...
      }:
      let
        cfg = config.nvme-of;
        enabledTargets = lib.filterAttrs (_name: target: target.enable) cfg.targets;
        mountServices = lib.concatMap (
          target:
          lib.concatLists (
            lib.mapAttrsToList (
              mountPoint: mount: map (service: { inherit mountPoint service; }) mount.services
            ) target.mounts
          )
        ) (lib.attrValues enabledTargets);

        mountUnit = mountPoint: "${utils.escapeSystemdPath mountPoint}.mount";
        tmpfilesUnit = mountPoint: "nvme-of-tmpfiles@${utils.escapeSystemdPath mountPoint}.service";

        disconnectScript = pkgs.writeShellApplication {
          name = "nvme-of-disconnect";
          runtimeInputs = [
            pkgs.nvme-cli
            config.systemd.package
          ];
          text = builtins.readFile (self.lib.rootPath "modules/system/modules/nvme-of/disconnect.sh");
        };
        connectScript = pkgs.writeShellApplication {
          name = "nvme-of-connect";
          runtimeInputs = [
            pkgs.nvme-cli
            pkgs.jq
            disconnectScript
          ];
          text = builtins.readFile (self.lib.rootPath "modules/system/modules/nvme-of/connect.sh");
        };
        pruneScript = pkgs.writeShellApplication {
          name = "nvme-of-prune";
          runtimeInputs = [ disconnectScript ];
          text = builtins.readFile (self.lib.rootPath "modules/system/modules/nvme-of/prune.sh");
        };
      in
      {
        key = "nvme-of";

        options.nvme-of = {
          enable = lib.mkEnableOption "the NVMe-oF service";

          hostNqn = lib.mkOption {
            type = with lib.types; nullOr str;
            description = ''
              This machine's host NQN, used for every target.
              If not provided, the one an existing NVMe-oF connection uses, else nvme-cli's default (`nvme show-hostnqn`).
              Can be generated with the `nvme gen-hostnqn` provided by `pkgs.nvme-cli`.
            '';
            example = "nqn.2014-08.org.nvmexpress:uuid:77d99c75-0925-4edf-874e-b7d208a3f16b";
            default = null;
          };

          dhchapSecretFile = lib.mkOption {
            type = with lib.types; nullOr path;
            description = "Path to a file containing the CHAP secret for mutual authentication, shared by every target like `hostNqn`. If not provided, no authentication will be used.";
            default = null;
          };

          dhchapCtrlSecretFile = lib.mkOption {
            type = with lib.types; nullOr path;
            description = "Path to a file containing the CHAP secret for bi-directional authentication. If not provided, no authentication will be used.";
            default = null;
          };

          connectUnits = lib.mkOption {
            type = with lib.types; listOf str;
            readOnly = true;
            default = lib.mapAttrsToList (_name: target: "${target.serviceName}.service") enabledTargets;
            description = ''
              The connect services of all enabled targets.
              Put them in the secrets' `restartUnits` (sops-nix) so a changed secret value reconnects the targets:
              the units only refer to the secret files, so they don't change when the values do.
            '';
          };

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

                    transport = lib.mkOption {
                      type = lib.types.enum [
                        "tcp"
                        "rdma"
                        "fc"
                      ];
                      default = "tcp";
                    };

                    extraConfig = lib.mkOption {
                      type =
                        with lib.types;
                        attrsOf (oneOf [
                          bool
                          int
                          str
                        ]);
                      default = { };
                      example = {
                        nr_io_queues = 4;
                      };
                      description = ''
                        Further attributes for this target's port in libnvme's JSON config, which nvme-cli connects from,
                        e.g. `nr_io_queues` or `keep_alive_tmo`. Merged over `reconnect_delay = 2` and `ctrl_loss_tmo = 10`.
                      '';
                    };

                    connectMaxAttempts = lib.mkOption {
                      type = lib.types.ints.positive;
                      description = "Maximum number of `nvme connect` attempts for this target before failing.";
                      default = 15;
                    };

                    connectRetryDelaySec = lib.mkOption {
                      type = lib.types.ints.positive;
                      description = "Delay in seconds between failed `nvme connect` attempts for this target.";
                      default = 2;
                    };

                    serviceName = lib.mkOption {
                      type = lib.types.str;
                      description = "Systemd service name for the NVMe-oF target connection service.";
                      defaultText = "nvme-of-connect@<name>";
                      default = "nvme-of-connect@${name}";
                    };

                    mounts = lib.mkOption {
                      description = ''
                        Filesystems backed by this target, keyed by mount point.
                        Declaring them here rather than in `fileSystems` directly guarantees they are mounted with `_netdev` and ordered against this target's connect service.
                      '';
                      default = { };
                      example = {
                        "/var/lib/service" = {
                          device = "/dev/disk/by-uuid/00000000-0000-0000-0000-000000000000";
                        };
                      };
                      type = lib.types.attrsOf (
                        lib.types.submodule {
                          options = {
                            device = lib.mkOption {
                              type = lib.types.str;
                              description = "Backing device, or the source path when `extraOptions` contains `bind`.";
                            };

                            fsType = lib.mkOption {
                              type = lib.types.str;
                              default = "ext4";
                            };

                            nofail = lib.mkOption {
                              type = lib.types.bool;
                              default = false;
                              description = ''
                                Whether boot continues when this mount fails.
                                Keep this off on a host dedicated to the service that owns the mount,
                                so a missing volume surfaces as a failed unit instead of letting the service run against an empty directory.
                                Turn it on where the mount is incidental to the rest of the host.
                              '';
                            };

                            extraOptions = lib.mkOption {
                              type = with lib.types; listOf str;
                              default = [ ];
                              example = [ "bind" ];
                              description = "Mount options appended to the ones this module sets.";
                            };

                            services = lib.mkOption {
                              type = with lib.types; listOf str;
                              default = [ ];
                              example = [ "jellyfin" ];
                              description = ''
                                Services that need this mount. They get `RequiresMountsFor=` it, and the mount wants them,
                                so they come back up whenever the connect service brings the mount back after a reconnect.
                                They also start only after the tmpfiles rules under the mount point have been applied to the mounted filesystem.
                              '';
                            };
                          };
                        }
                      );
                    };
                  };
                }
              )
            );
            default = { };
          };
        };

        config = lib.mkIf cfg.enable {
          assertions = [
            {
              assertion = cfg.dhchapSecretFile != null -> cfg.hostNqn != null;
              message = "nvme-of.dhchapSecretFile is set but nvme-of.hostNqn is not. Please set nvme-of.hostNqn to enable mutual authentication.";
            }
            {
              # Implies hostNqn too, via the assertion above.
              assertion = cfg.dhchapCtrlSecretFile != null -> cfg.dhchapSecretFile != null;
              message = "nvme-of.dhchapCtrlSecretFile is set but nvme-of.dhchapSecretFile is not. Bi-directional authentication needs the host secret as well.";
            }
          ]
          ++ (
            # Catch filesystems wired to a target by hand that forgot `_netdev`.
            # Without it systemd sorts the mount under local-fs.target, which is ordered before sysinit.target,
            # while the connect service it needs runs after sysinit.target - an ordering cycle that systemd resolves
            # by dropping an arbitrary unit from the boot transaction.
            let
              serviceNames = lib.mapAttrsToList (_name: target: target.serviceName) enabledTargets;
              mountPoints = lib.concatMap (target: lib.attrNames target.mounts) (lib.attrValues enabledTargets);

              isUnder = path: parent: path == parent || lib.hasPrefix "${parent}/" path;

              ordersAgainstTarget =
                fs:
                lib.any (
                  option:
                  lib.any (
                    serviceName:
                    option == "x-systemd.requires=${serviceName}.service"
                    || option == "x-systemd.after=${serviceName}.service"
                  ) serviceNames
                ) fs.options;

              bindsIntoTarget = fs: lib.any (mountPoint: isUnder fs.device mountPoint) mountPoints;

              offenders = lib.filterAttrs (
                _mountPoint: fs: (ordersAgainstTarget fs || bindsIntoTarget fs) && !(lib.elem "_netdev" fs.options)
              ) config.fileSystems;
            in
            lib.mapAttrsToList (mountPoint: _fs: {
              assertion = false;
              message = ''
                fileSystems."${mountPoint}" depends on an NVMe-oF target but is missing the `_netdev` mount option,
                which would place it on local-fs.target and form a boot-time ordering cycle with its connect service.
                Prefer declaring it as `nvme-of.targets.<target>.mounts."${mountPoint}"`, which sets `_netdev` and the
                ordering against the connect service for you, instead of adding the options to `fileSystems` by hand.
              '';
            }) offenders
          );

          fileSystems = lib.mkMerge (
            lib.mapAttrsToList (
              _name: target:
              lib.mapAttrs (_mountPoint: mount: {
                inherit (mount) device fsType;
                options = [
                  "_netdev"
                  "x-systemd.requires=${target.serviceName}.service"
                  "x-systemd.after=${target.serviceName}.service"
                ]
                ++ lib.optional mount.nofail "nofail"
                ++ mount.extraOptions;
              }) target.mounts
            ) enabledTargets
          );

          # The connect units wait for network-online.target, which without wait-online is reached before any link is up.
          # Under load (every microVM booting at once) the NIC showed up after the connect attempts had given up (ENETUNREACH).
          # Same as shared-volumes for NFS.
          systemd.network.wait-online = lib.mkIf (config.networking.useNetworkd && enabledTargets != { }) {
            enable = true;
            anyInterface = true;
          };

          boot.kernelModules = [
            "nvme_fabrics"
            "nvme_tcp"
          ];

          # The kernel keeps its own copy of the DH-CHAP secrets in each controller and shows it in sysfs as 0644,
          # readable by every local user, whatever the mode of the secret files. Restrict it as each controller appears.
          # Also on "change", so `udevadm trigger --subsystem-match=nvme` applies it to controllers that already exist.
          services.udev.extraRules = ''
            ACTION=="add|change", SUBSYSTEM=="nvme", KERNEL=="nvme[0-9]*", ATTR{transport}!="pcie", RUN+="${pkgs.coreutils}/bin/chmod 0600 /sys%p/dhchap_secret /sys%p/dhchap_ctrl_secret"
          '';

          systemd.services = lib.mkMerge (
            map (
              { mountPoint, service }:
              {
                ${service} = {
                  wantedBy = [ (mountUnit mountPoint) ];
                  requires = [ (tmpfilesUnit mountPoint) ];
                  after = [ (tmpfilesUnit mountPoint) ];
                  unitConfig.RequiresMountsFor = [ mountPoint ];
                };
              }
            ) mountServices
            ++ [
              (
                (lib.attrsets.mapAttrs' (
                  name: target:
                  lib.attrsets.nameValuePair target.serviceName {
                    description = "Connect NVMe-oF target ${name}";
                    wantedBy = [
                      "remote-fs.target"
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

                    # A restarted mount does not come back on its own: its restart job runs against the device
                    # that ExecStop just removed. Upholds= starts it again (and, through its Wants=, its `services`)
                    # whenever this unit is active and the mount is not.
                    upholds = map mountUnit (lib.attrNames target.mounts);

                    # No restartTriggers: every connection setting is in the unit, so it changes exactly when the connection has to.
                    # Secret values are not in it, only their paths; see `connectUnits`. (`toString null` is "".)
                    environment = {
                      NQN = target.nqn;
                      ADDRESS = target.address;
                      PORT = toString target.port;
                      TRANSPORT = target.transport;
                      HOST_NQN = toString cfg.hostNqn;
                      PORT_OPTIONS = builtins.toJSON (
                        {
                          reconnect_delay = 2;
                          ctrl_loss_tmo = 10;
                        }
                        // target.extraConfig
                      );
                      DHCHAP_SECRET_FILE = toString cfg.dhchapSecretFile;
                      DHCHAP_CTRL_SECRET_FILE = toString cfg.dhchapCtrlSecretFile;
                      MAX_ATTEMPTS = toString target.connectMaxAttempts;
                      RETRY_DELAY = toString target.connectRetryDelaySec;
                    };

                    serviceConfig = {
                      Type = "oneshot";
                      RemainAfterExit = true;
                      ExecStart = lib.getExe connectScript;
                      # Holds the config file with the secrets while nvme-cli connects.
                      RuntimeDirectory = "nvme-of-${name}";
                      RuntimeDirectoryMode = "0700";
                      # Disconnect on stop rather than at the start of the next run: otherwise the stale device is still there when
                      # the mount is pulled back in, its fsck runs against it, and the device vanishing then cancels the mount job.
                      ExecStop = utils.escapeSystemdExecArgs [
                        (lib.getExe disconnectScript)
                        target.nqn
                      ];
                      # 15s of slack, plus up to 10s for udev to settle after disconnecting a mismatching connection.
                      TimeoutStartSec = 25 + (target.connectMaxAttempts * target.connectRetryDelaySec);
                      TimeoutStopSec = 20;
                    };
                  }
                ) enabledTargets)
                // {
                  ${cfg.pruneServiceName} = {
                    description = "Disconnect stale NVMe-oF targets";

                    wantedBy = [
                      "remote-fs.target"
                    ];

                    before = [ "remote-fs.target" ];
                    after = [ "network-online.target" ];
                    wants = [ "network-online.target" ];

                    serviceConfig = {
                      Type = "oneshot";
                      TimeoutStartSec = 30;
                      # The wanted NQNs as arguments: the unit changes, and the service runs again, when they do.
                      ExecStart = utils.escapeSystemdExecArgs (
                        [ (lib.getExe pruneScript) ]
                        ++ lib.naturalSort (map (target: target.nqn) (lib.attrValues cfg.targets))
                      );
                    };
                  };

                  # tmpfiles rules for paths on a mount are applied at boot to the empty directory underneath,
                  # and hidden once the filesystem is mounted over it, so apply them again on every mount.
                  # An instance per mount point (%f unescapes the instance name back into the path).
                  "nvme-of-tmpfiles@" = {
                    description = "Apply tmpfiles rules under %f to its NVMe-oF mount";
                    unitConfig.RequiresMountsFor = "%f";
                    serviceConfig = {
                      Type = "oneshot";
                      RemainAfterExit = true;
                      ExecStart = "${config.systemd.package}/bin/systemd-tmpfiles --create --prefix=%f";
                    };
                  };
                }
              )
            ]
          );
        };
      };
  };
}

{ self, ... }: {
  flake = {
    # Syncthing devices and folders, registered by the modules that need them on any host:
    # a workstation itself, the hypervisor its VM and the devices this flake doesn't configure (a phone).
    # Every machine with `enable` trusts exactly the registered devices it shares a folder with and shares exactly its registered folders; WebUI changes are reverted.
    # It runs as the system service (sandboxed below), or with `user` as that user's home-manager service.
    nixosModules.syncthing-mesh =
      {
        config,
        lib,
        options,
        pkgs,
        ...
      }:
      let
        inherit (lib) mkOption types;
        cfg = config.syncthing-mesh;

        # Every host's registrations, merged by the module system: an ID registered twice differently conflicts loudly.
        registry =
          (lib.evalModules {
            modules = [
              {
                options = {
                  folders = mkOption { inherit (options.syncthing-mesh.folders) type; };
                  devices = mkOption { inherit (options.syncthing-mesh.devices) type; };
                };
              }
            ]
            ++ map (host: {
              inherit (host.config.syncthing-mesh) devices;
              # Unset options are null and would conflict with another host's value.
              folders = lib.filterAttrsRecursive (_: value: value != null) host.config.syncthing-mesh.folders;
            }) (lib.filter (host: host.config ? syncthing-mesh) (lib.attrValues self.nixosConfigurations));
          }).config;

        labelsOf = device: lib.attrNames (if device.allFolders then registry.folders else device.folders);
        # Every folder lives in this machine's dataDir; links put it anywhere else.
        pathOf = label: "${cfg.dataDir}/${label}";
        # The other devices sharing the folder `label`.
        sharing =
          label:
          lib.filter (name: name != cfg.name && lib.elem label (labelsOf registry.devices.${name})) (
            lib.attrNames registry.devices
          );

        me =
          registry.devices.${cfg.name} or (throw "syncthing-mesh: no device `${cfg.name}` is registered.");
        # Everything the sandboxed service may touch: its folders, config and database.
        sandboxPaths = lib.unique (
          [
            cfg.dataDir
            cfg.stateDir
          ]
          ++ lib.optional (cfg.user == null) config.services.syncthing.databaseDir
        );
        # Created before Syncthing starts, owned by it: it refuses a missing folder path ("folder path missing").
        ownedPaths = lib.unique (sandboxPaths ++ map pathOf (labelsOf me));
        # Both services: Syncthing sees only sandboxPaths, the rest of the file system is read-only and /home, /root and
        # /run/user are empty. Adds to the hardening nixpkgs or home-manager already set (PrivateUsers, NoNewPrivileges, ...).
        sandbox = {
          ProtectSystem = "strict";
          ProtectHome = "tmpfs";
          BindPaths = sandboxPaths;
          ProtectClock = true;
          ProtectKernelLogs = true;
          ProtectProc = "invisible";
          # AF_NETLINK: the interface list for local discovery.
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
            "AF_NETLINK"
          ];
        };
        # What both backends hand to Syncthing.
        settings = {
          # No third parties: peers are found via LAN broadcast or the registry's static addresses.
          options = {
            globalAnnounceEnabled = false;
            relaysEnabled = false;
            urAccepted = -1;
            crashReportingEnabled = false;
            # 0 disables STUN, which asks public servers for this device's external address.
            stunKeepaliveStartS = 0;
            # Tailscale's ranges: tailnet connections count as LAN (preferred, never rate limited), not internet.
            alwaysLocalNets = [
              "100.64.0.0/10"
              "fd7a:115c:a1e0::/48"
            ];
          };

          devices = lib.genAttrs (lib.unique (lib.concatMap sharing (labelsOf me))) (name: {
            inherit (registry.devices.${name}) id addresses;
          });

          folders = lib.genAttrs (labelsOf me) (label: {
            inherit (registry.folders.${label}) id;
            versioning = if me.keepVersions then registry.folders.${label}.versioning else null;
            path = pathOf label;
            devices = sharing label;
          });
        };
        unknownLabels = lib.filter (label: !(registry.folders ? ${label})) (
          lib.concatMap (device: lib.attrNames device.folders) (lib.attrValues registry.devices)
        );
      in
      {
        key = "syncthing-mesh";

        options.syncthing-mesh = {
          enable = lib.mkEnableOption "Syncthing with the registered devices and folders";

          name = mkOption {
            type = types.str;
            default = config.networking.hostName;
            defaultText = "config.networking.hostName";
            description = "The registered device this machine is.";
          };

          user = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = ''
              Run Syncthing as this user's home-manager service (`services.syncthing`, while they are logged in) instead
              of the system service. Its config and database are then in the user's `~/.local/state/syncthing`.
            '';
          };

          dataDir = mkOption {
            type = types.str;
            default =
              if cfg.user == null then
                "/var/lib/syncthing"
              else
                "${config.users.users.${cfg.user}.home}/.local/share/syncthing";
            defaultText = lib.literalExpression ''if user == null then "/var/lib/syncthing" else "<user's home>/.local/share/syncthing"'';
            description = "Where this device keeps its folders, each in `<dataDir>/<label>` (see `links`).";
          };

          stateDir = mkOption {
            type = types.str;
            readOnly = true;
            default =
              if cfg.user == null then
                config.services.syncthing.configDir
              else
                # home-manager's fixed "$XDG_STATE_HOME/syncthing", with no option to move it.
                "${config.home-manager.users.${cfg.user}.xdg.stateHome}/syncthing";
            defaultText = lib.literalExpression ''if user == null then config.services.syncthing.configDir else "<user's XDG state home>/syncthing"'';
            description = "Where Syncthing keeps its config, keys and (with `user`) database.";
          };

          folders = mkOption {
            type = types.attrsOf (
              types.submodule {
                options = {
                  id = mkOption {
                    type = types.str;
                    description = "Folder ID.";
                  };

                  versioning = mkOption {
                    type = types.nullOr (types.attrsOf types.anything);
                    default = null;
                    example = {
                      type = "simple";
                      params.keep = "10";
                    };
                    description = "File versioning on the devices with `keepVersions` (`services.syncthing.settings.folders.<name>.versioning`).";
                  };
                };
              }
            );
            default = { };
            description = "Folders, by label; any host may register any folder.";
          };

          devices = mkOption {
            type = types.attrsOf (
              types.submodule {
                options = {
                  id = mkOption {
                    type = types.str;
                    description = "Device ID.";
                  };

                  addresses = mkOption {
                    type = types.listOf types.str;
                    default = [ "dynamic" ];
                    description = "Where the others dial it.";
                  };

                  folders = mkOption {
                    type = types.attrsOf (
                      types.submodule {
                        options = {
                          links = mkOption {
                            type = types.listOf types.str;
                            default = [ ];
                            example = [ "/home/alice/Sync" ];
                            description = ''
                              Symlinks to it on the device: it can show up in several places, and moving one is changing a
                              link, not moving files. An existing file or directory at a link's path is left alone.
                            '';
                          };
                        };
                      }
                    );
                    default = { };
                    description = "The folders it shares, by label.";
                  };

                  allFolders = lib.mkEnableOption "sharing every registered folder (the always-on server)";

                  # Versioning catches only changes from other devices, and every change made anywhere reaches the
                  # always-on server from another device: versions kept there cover the whole mesh.
                  keepVersions = lib.mkEnableOption "keeping its folders' versions (their `versioning`); the others keep only the current files";
                };
              }
            );
            default = { };
            description = "Devices, by name; any host may register any device.";
          };
        };

        config = lib.mkIf cfg.enable (
          lib.mkMerge [
            {
              assertions = [
                {
                  assertion = unknownLabels == [ ];
                  message = "syncthing-mesh: folders without a registered ID: ${toString (lib.unique unknownLabels)}.";
                }
                {
                  assertion = cfg.user == null || options ? home-manager;
                  message = "syncthing-mesh: `user` runs Syncthing through home-manager, which isn't imported.";
                }
                {
                  # BindPaths= separates paths by spaces.
                  assertion = lib.all (path: builtins.match ".*[[:space:]].*" path == null) sandboxPaths;
                  message = "syncthing-mesh: the sandbox can't bind paths with whitespace: ${toString sandboxPaths}.";
                }
              ];

              # `L`, not `L+`: never replaces what's already there (a folder's files before they moved into the store).
              systemd.tmpfiles.settings.syncthing-mesh = lib.listToAttrs (
                lib.concatLists (
                  lib.mapAttrsToList (
                    label: folder: map (link: lib.nameValuePair link { L.argument = pathOf label; }) folder.links
                  ) me.folders
                )
              );
            }

            (lib.mkIf (cfg.user == null) {
              # Syncthing sees only its config, its database and its folders: the rest of the file system is read-only and
              # /home, /root and /run/user are empty. Adds to the hardening nixpkgs already sets (no capabilities,
              # PrivateUsers, NoNewPrivileges, ...).
              # The bind sources and folders, owned by the service (a fresh volume's root is root's). Its own unit: systemd
              # sets up the namespace even for a `+` ExecStartPre, so that one fails on a missing source before it runs.
              systemd.services.syncthing-sandbox-paths = {
                description = "Create Syncthing's sandbox paths";
                before = [ "syncthing.service" ];
                requiredBy = [ "syncthing.service" ];
                unitConfig.RequiresMountsFor = sandboxPaths;
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                };
                script = lib.concatMapStrings (path: ''
                  install -d -m 700 -o ${config.services.syncthing.user} -g ${config.services.syncthing.group} ${lib.escapeShellArg path}
                '') ownedPaths;
              };

              systemd.services.syncthing.serviceConfig = sandbox // {
                LockPersonality = true;
                SystemCallArchitectures = "native";
                SystemCallFilter = [
                  "@system-service"
                  "~@privileged"
                ];
                SystemCallErrorNumber = "EPERM";
              };

              services.syncthing = {
                enable = true;
                inherit (cfg) dataDir;
                overrideDevices = true;
                overrideFolders = true;
                inherit settings;
              };
            })

            # Only where home-manager is imported: elsewhere the option doesn't exist, even under a false mkIf.
            (lib.mkIf (cfg.user != null) {
              # What services.syncthing.openDefaultPorts opens for the system service: sync (22000) so peers can dial in, and
              # local discovery (21027) so this machine hears the others' broadcasts; without them it only ever dials out.
              networking.firewall = {
                allowedTCPPorts = [ 22000 ];
                allowedUDPPorts = [
                  22000
                  21027
                ];
              };

              # The bind sources and folders, in the user's home: no mount to wait for, so tmpfiles creates them at boot.
              systemd.tmpfiles.settings.syncthing-mesh-sandbox = lib.genAttrs ownedPaths (_: {
                d = {
                  inherit (cfg) user;
                  group = config.users.users.${cfg.user}.group;
                  mode = "0700";
                };
              });
            })

            (lib.optionalAttrs (options ? home-manager) {
              home-manager.users = lib.optionalAttrs (cfg.user != null) {
                ${cfg.user} = {
                  services.syncthing = {
                    enable = true;
                    overrideDevices = true;
                    overrideFolders = true;
                    inherit settings;
                  };
                  # A user service may use mount namespaces: home-manager already runs it with PrivateUsers.
                  systemd.user.services.syncthing.Service = sandbox;
                };
              };
            })
          ]
        );
      };
  };
}

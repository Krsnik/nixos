{ inputs, self, ... }: {
  flake = {
    # A service declared like a container (docs/microvms.md): what it runs on, its secrets, its persistent volume,
    # what it exposes, and its NixOS config as the payload ("the image"). Declared with `self.lib.sandbox <name> { … }`
    # on the host that runs it, as plain data, so the host derives everything around it from the declarations alone:
    # the microVM (microvm-services) or the host's own config (runtime "host"), the vhosts of homebase's reverse proxy,
    # the DNS records of forwarded ports. The service's config gets its declaration as the `sandbox` module argument.
    #
    # A declaration may read the machine's evaluated config through the `guest` argument (the microVM's, or the host's
    # for runtime "host"), side by side with it (e.g. `mountPoint = guest.services.forgejo.stateDir`), and the host's
    # through `host`: each value has one source, on whichever side owns it.
    nixosModules.sandboxes =
      { config, lib, ... }:
      let
        hostConfig = config;
        cfgResources = config.sandbox-resources;
        enabled = lib.filterAttrs (_: sandbox: sandbox.enable) config.sandboxes;

        sandboxType = lib.types.submodule (
          { name, config, ... }:
          let
            sandbox = config;
            guest =
              if config.runtime == "host" then hostConfig else hostConfig.microvm.vms.${name}.config.config;
          in
          {
            config._module.args = {
              inherit guest;
              host = hostConfig;
            };

            options = {
              enable = lib.mkEnableOption "the sandbox" // {
                default = true;
              };

              name = lib.mkOption {
                type = lib.types.str;
                default = name;
                readOnly = true;
              };

              runtime = lib.mkOption {
                type = lib.types.enum [
                  "microvm"
                  "host"
                ];
                default = "microvm";
                description = ''
                  Where it runs: its own microVM, or the host itself (for what needs the host's hardware, e.g. a GPU only it has).
                  Read when the imports are collected, so it must not depend on `guest` or `host`.
                '';
              };

              address = lib.mkOption {
                type = lib.types.str;
                readOnly = true;
                default =
                  self.inventory.${if config.runtime == "host" then hostConfig.networking.hostName else name}.ip;
                defaultText = "the inventory address of its microVM, or of the host";
                description = "Where the reverse proxy reaches it.";
              };

              vm = lib.mkOption {
                type = lib.types.lazyAttrsOf lib.types.raw;
                default = { };
                example = {
                  memorySize = 2560;
                  vcpu = 2;
                };
                description = "Settings of the microVM it runs in (microvm-services.<name>, except modules and enable).";
              };

              topology = {
                service = lib.mkOption {
                  type = lib.types.str;
                  default = name;
                  description = "The nix-topology service the sandbox runs (its node shows it); its vhosts belong to it unless they say otherwise.";
                };

                name = lib.mkOption {
                  type = with lib.types; nullOr str;
                  default = null;
                  example = "Sonarr";
                  description = "The service's display name in the topology; null keeps nix-topology's own (from its extractor).";
                };
              };

              vpnGateway = lib.mkOption {
                type = with lib.types; nullOr str;
                default = null;
                example = "vpn-gateway";
                description = ''
                  The VPN gateway sandbox whose tunnel carries the machine's internet traffic (vpn-gateway-client), the LAN
                  direct. A gateway only runs while some enabled sandbox names it.
                '';
              };

              nixos = lib.mkOption {
                type = lib.types.deferredModule;
                default = { };
                description = "The service's NixOS config. It reads this declaration as the `sandbox` module argument.";
              };

              host = lib.mkOption {
                type = lib.types.deferredModule;
                default = { };
                description = ''
                  Config for the host that runs the sandbox, on either runtime: what must be set outside the microVM, such
                  as an unfree package name (the microVMs are built with the host's nixpkgs). Reads the declaration as the
                  `sandbox` module argument.
                '';
              };

              secrets.path = lib.mkOption {
                type = lib.types.str;
                default =
                  if config.runtime == "host" then
                    "secrets/hosts/${hostConfig.networking.hostName}.sops.yaml"
                  else
                    "secrets/services/${name}.sops.yaml";
                defaultText = "secrets/services/<name>.sops.yaml (runtime \"host\": secrets/hosts/<host>.sops.yaml)";
                description = "Repository path of the sops file; .sops.yaml lets the sandbox's machine read it even before it exists.";
              };

              secrets.file = lib.mkOption {
                type = with lib.types; nullOr path;
                default =
                  if builtins.pathExists "${self}/${config.secrets.path}" then
                    self.lib.rootPath config.secrets.path
                  else
                    null;
                defaultText = "secrets/services/<name>.sops.yaml (runtime \"host\": secrets/hosts/<host>.sops.yaml) if it exists, else null";
                description = ''
                  The sops file the entries come from. A microVM decrypts it with its own ssh host key and uses it as
                  sops.defaultSopsFile; on runtime "host" the host's sops setup stays as it is and only the entries name it.
                '';
              };

              secrets.entries = lib.mkOption {
                default = { };
                description = ''
                  The service's secrets, as sops.secrets.<name> from `secrets.file`. Read them as usual
                  (`config.sops.secrets.<name>.path`, `config.sops.placeholder.<name>`); templates stay in `nixos`.
                '';
                type = lib.types.attrsOf (
                  lib.types.submodule {
                    options = {
                      owner = lib.mkOption {
                        type = with lib.types; nullOr str;
                        default = null;
                        description = "The decrypted file's owner (root when null).";
                      };
                      group = lib.mkOption {
                        type = with lib.types; nullOr str;
                        default = null;
                        description = "The decrypted file's group (the owner's, else root, when null).";
                      };
                      mode = lib.mkOption {
                        type = lib.types.str;
                        default = "0400";
                      };
                      restartUnits = lib.mkOption {
                        type = with lib.types; listOf str;
                        default = [ ];
                        description = "Units restarted when the value changes.";
                      };
                      random = lib.mkOption {
                        type = lib.types.bool;
                        default = false;
                        description = ''
                          Whether any random value will do, as only the sandbox's own services use it (a database password):
                          `just generate-secrets` then creates it when it is missing. Not for a login somebody types.
                        '';
                      };
                    };
                  }
                );
              };

              persist.hostNqn = lib.mkOption {
                type = with lib.types; nullOr str;
                default = null;
                description = ''
                  The microVM's NVMe-oF host NQN (`just generate-secrets` suggests one), for its volume; its DH-CHAP
                  keys are `nvmeofKey`/`nvmeofCtrlKey` in the sops file. Null on runtime "host": the host's own NVMe-oF
                  identity (nvme-of.hostNqn and keys) serves all its sandboxes.
                '';
              };

              persist.cache = lib.mkOption {
                default = null;
                description = ''
                  A directory for what is worth keeping over a restart but no state: rebuilt when lost, so not backed up (e.g.
                  podman's images). It stays on the disk of the host that runs the sandbox: a volume image for a microVM, a
                  persisted directory on runtime "host". On another host it starts empty.
                '';
                type = lib.types.nullOr (
                  lib.types.submodule {
                    options = {
                      directory = lib.mkOption {
                        type = lib.types.str;
                        example = "/var/lib/passbolt";
                      };
                      user = lib.mkOption {
                        type = lib.types.str;
                        description = "Its owner; the group is the user's.";
                      };
                      size = lib.mkOption {
                        type = lib.types.ints.positive;
                        default = 10 * 1024;
                        description = "MiB the volume image of a microVM may grow to; not limited on runtime \"host\".";
                      };
                    };
                  }
                );
              };

              persist.volume = lib.mkOption {
                default = null;
                description = "The service's own persistent volume (an NVMe-oF zvol on the NAS), or null for a stateless service.";
                type = lib.types.nullOr (
                  lib.types.submodule {
                    options = {
                      uuid = lib.mkOption {
                        type = lib.types.str;
                        description = "Filesystem UUID of the volume (`mkfs -U`).";
                      };

                      address = lib.mkOption {
                        type = lib.types.str;
                        default = self.inventory.nas.ip;
                        defaultText = "inventory.nas.ip";
                        description = "The NVMe-oF target's address.";
                      };

                      nqn = lib.mkOption {
                        type = lib.types.str;
                        default = "${self.inventory.nas.nvmeofNqn}:${name}";
                        defaultText = "<inventory.nas.nvmeofNqn>:<name>";
                        description = "The target's NQN; TrueNAS names targets after their zvol.";
                      };

                      mountPoint = lib.mkOption {
                        type = lib.types.str;
                        description = "Where the volume is mounted.";
                      };

                      services = lib.mkOption {
                        type = with lib.types; listOf str;
                        default = [ ];
                        description = "Services that need the volume (nvme-of `services`): they start after it is mounted and its tmpfiles rules ran.";
                      };

                      nofail = lib.mkOption {
                        type = lib.types.bool;
                        default = false;
                      };

                      directories = lib.mkOption {
                        default = { };
                        example.loki = {
                          user = "loki";
                          bindTo = "/var/lib/loki";
                          services = [ "loki" ];
                        };
                        description = ''
                          Directories on the volume, by path relative to the mount point ("." is the mount point itself):
                          created with their owner each time the volume is mounted (tmpfiles rules `systemd.tmpfiles.settings.<name>`)
                          and/or bind-mounted to another path.
                        '';
                        type = lib.types.attrsOf (
                          lib.types.submodule (
                            { config, ... }: {
                              options = {
                                user = lib.mkOption {
                                  type = with lib.types; nullOr str;
                                  default = null;
                                  description = "Owner of the directory; null leaves it to whoever creates it.";
                                };
                                group = lib.mkOption {
                                  type = with lib.types; nullOr str;
                                  default = if config.user == null then null else guest.users.users.${config.user}.group;
                                  defaultText = "the user's group on the machine";
                                };
                                mode = lib.mkOption {
                                  type = lib.types.str;
                                  default = "0700";
                                };
                                bindTo = lib.mkOption {
                                  type = with lib.types; nullOr str;
                                  default = null;
                                  description = "Path the directory is bind-mounted to.";
                                };
                                services = lib.mkOption {
                                  type = with lib.types; listOf str;
                                  default = [ ];
                                  description = ''
                                    Services that need the bind mount. With an owner, they also wait for the volume's tmpfiles
                                    rules, which create the directory before it is bound.
                                  '';
                                };
                              };
                            }
                          )
                        );
                      };

                      postgresql = lib.mkEnableOption ''
                        PostgreSQL's data on the volume: its dataDir /var/lib/postgresql bind-mounted from `postgresql` on the volume
                      '';

                      backup = lib.mkOption {
                        type = lib.types.bool;
                        default = true;
                        description = "Whether the zvol needs a snapshot task on the NAS (`just sandbox-volumes` lists them).";
                      };
                    };
                  }
                );
              };

              expose = lib.mkOption {
                default = { };
                description = ''
                  HTTP ports served through homebase's reverse proxy, by name: each opens to homebase only (firewall-from)
                  and gets the vhost `<subdomain>.<domain>`.
                '';
                example.anki = {
                  port = 27701;
                  public = true;
                };
                type = lib.types.attrsOf (
                  lib.types.submodule (
                    { name, config, ... }: {
                      options = {
                        port = lib.mkOption { type = lib.types.port; };

                        subdomain = lib.mkOption {
                          type = lib.types.str;
                          default = name;
                        };

                        domain = lib.mkOption {
                          type = lib.types.str;
                          default = "krsnik.at";
                        };

                        fqdn = lib.mkOption {
                          type = lib.types.str;
                          readOnly = true;
                          default = "${config.subdomain}.${config.domain}";
                          description = "The vhost's name, for the service's own config (its public URL).";
                        };

                        public = lib.mkEnableOption "access from outside the private subnets";

                        websockets = lib.mkEnableOption "websocket upgrades (proxyWebsockets)";

                        firewall = lib.mkOption {
                          type = lib.types.bool;
                          default = true;
                          description = "Whether to open the port to homebase; off where the service's own module does that already.";
                        };

                        topologyService = lib.mkOption {
                          type = lib.types.str;
                          default = sandbox.topology.service;
                          defaultText = "the sandbox's topology.service";
                          description = "The nix-topology service the vhost belongs to (reverse-proxy's `topologyService`).";
                        };

                        vhost = lib.mkOption {
                          type = lib.types.deferredModule;
                          default = { };
                          description = "Merged into the vhost (`services.nginx.virtualHosts` syntax), e.g. extra locations.";
                        };
                      };
                    }
                  )
                );
              };

              forwarded = lib.mkOption {
                default = { };
                description = ''
                  Ports the home router forwards to the machine (set up by hand on the router), by name. Each one's name gets
                  a public A record with home's current IP (dns.zones, dynamic). For what doesn't go through the reverse proxy,
                  e.g. SSH or a sync protocol.
                '';
                example.ssh = {
                  name = "@";
                  port = 22;
                };
                type = lib.types.attrsOf (
                  lib.types.submodule (
                    { config, ... }: {
                      options = {
                        port = lib.mkOption {
                          type = with lib.types; nullOr port;
                          default = null;
                          description = "The forwarded port, for the service's config; null where it is more than one (e.g. a UDP range).";
                        };

                        name = lib.mkOption {
                          type = lib.types.str;
                          description = "The record's name within `domain`, \"@\" for its apex.";
                        };

                        domain = lib.mkOption {
                          type = lib.types.str;
                          default = "krsnik.at";
                        };

                        fqdn = lib.mkOption {
                          type = lib.types.str;
                          readOnly = true;
                          default = if config.name == "@" then config.domain else "${config.name}.${config.domain}";
                        };
                      };
                    }
                  )
                );
              };

              # The declaration as the machine sees it (`config.sandbox`).
              data = lib.mkOption {
                type = lib.types.raw;
                readOnly = true;
                internal = true;
                default = builtins.removeAttrs sandbox [
                  "vm"
                  "nixos"
                  "host"
                  "data"
                ];
              };
            };
          }
        );
      in
      {
        key = "sandboxes";

        imports = [
          self.nixosModules.microvm-services
          self.nixosModules.reverse-proxy-vhosts
          self.nixosModules.dns-zones
        ];

        options.sandbox-resources = {
          memoryOvercommit = lib.mkOption {
            type = lib.types.numbers.positive;
            default = 1.25;
            description = ''
              How far the sandboxes' memory may exceed the host's: ballooned guests hand back what they don't use
              (free page reporting, DAMON reclaim), so their sizes are maxima, not what they hold.
            '';
          };

          reservedMemory = lib.mkOption {
            type = lib.types.ints.unsigned;
            default = 2048;
            description = "MiB kept for the host itself before the sandboxes' share is computed.";
          };
        };

        options.sandboxes = lib.mkOption {
          type = lib.types.attrsOf sandboxType;
          default = { };
          description = "Services, each in its own microVM, declared like containers (docs/microvms.md).";
        };

        config = {
          # The host's hardware from its facter report (`just facter <host>`): warn before the sandboxes outgrow it.
          warnings =
            let
              report = config.hardware.facter.report;
              hostMemory =
                lib.foldl' (total: resource: total + resource.range) 0 (
                  lib.filter (resource: resource.type == "phys_mem") (
                    lib.concatMap (memory: memory.resources or [ ]) (report.hardware.memory or [ ])
                  )
                )
                / 1024
                / 1024;
              hostCores = lib.foldl' (total: cpu: total + (cpu.cores or 0)) 0 (report.hardware.cpu or [ ]);
              vms = lib.filterAttrs (_: vm: vm.enable) config.microvm-services;
              memory = lib.foldl' (total: vm: total + vm.memorySize) 0 (lib.attrValues vms);
              budget = builtins.floor (
                (hostMemory - cfgResources.reservedMemory) * cfgResources.memoryOvercommit
              );
              overcommit = toString (builtins.floor (cfgResources.memoryOvercommit * 100));
            in
            lib.optionals (config.hardware.facter.enable && hostMemory > 0) (
              lib.optional (memory > budget)
                "sandboxes: the microVMs on ${config.networking.hostName} are given ${toString memory} MiB, more than its ${toString hostMemory} MiB allow (minus ${toString cfgResources.reservedMemory} MiB for the host, at ${overcommit} % overcommit: ${toString budget} MiB)."
              ++ lib.mapAttrsToList (
                name: vm:
                "sandboxes: microVM ${name} has ${toString vm.vcpu} vCPUs, more than the ${toString hostCores} cores of ${config.networking.hostName}."
              ) (lib.filterAttrs (_: vm: hostCores > 0 && vm.vcpu > hostCores) vms)
            );

          assertions =
            let
              placement = {
                # Without a facter report there is nothing to check against.
                kvm =
                  config.hardware.facter.reportPath == null
                  || lib.any (
                    feature:
                    lib.elem feature [
                      "svm"
                      "vmx"
                    ]
                  ) ((lib.head (config.hardware.facter.report.hardware.cpu or [ { } ])).features or [ ]);
                home = (self.inventory.${config.networking.hostName}.site or null) == "home";
              };
            in
            lib.concatLists (
              lib.mapAttrsToList (name: sandbox: [
                {
                  assertion =
                    sandbox.runtime == "host"
                    -> sandbox.vm == { } && sandbox.vpnGateway == null && sandbox.persist.hostNqn == null;
                  message = "sandbox ${name}: `vm`, `vpnGateway` and `persist.hostNqn` are for runtime \"microvm\"; it runs on the host (which uses its own NVMe-oF identity).";
                }
                {
                  assertion =
                    sandbox.runtime == "microvm" -> sandbox.persist.volume == null || sandbox.persist.hostNqn != null;
                  message = "sandbox ${name}: its volume needs the microVM's NVMe-oF identity (persist.hostNqn).";
                }
                # Where a sandbox can run: not every host offers what it needs.
                {
                  assertion = sandbox.enable && sandbox.runtime == "microvm" -> placement.kvm;
                  message = "sandbox ${name} runs in a microVM, but ${config.networking.hostName} has no hardware virtualisation (no svm/vmx in its facter report); use runtime \"host\" or another host.";
                }
                {
                  assertion = sandbox.enable && sandbox.persist.volume != null -> placement.home;
                  message = "sandbox ${name} keeps its state on the NAS (NVMe-oF), which only machines at home reach; ${config.networking.hostName} isn't (inventory `site`).";
                }
              ]) config.sandboxes
            );

          # Each sandbox's sops file is readable by the machine it runs on, also before it exists (lib.sopsConfig).
          sops-readers =
            lib.mapAttrs'
              (
                name: sandbox:
                lib.nameValuePair sandbox.secrets.path [
                  (if sandbox.runtime == "microvm" then name else config.networking.hostName)
                ]
              )
              (
                lib.filterAttrs (
                  _: sandbox:
                  sandbox.enable
                  && (
                    sandbox.secrets.file != null || sandbox.secrets.entries != { } || sandbox.persist.hostNqn != null
                  )
                ) config.sandboxes
              );

          # The microVM host machinery only where some sandbox runs in a microVM.
          microvm.host.enable = lib.mkDefault (
            lib.any (sandbox: sandbox.runtime == "microvm") (lib.attrValues config.sandboxes)
          );

          microvm-services = lib.mapAttrs (
            _: sandbox:
            sandbox.vm
            // {
              inherit (sandbox) enable;
              volumes =
                sandbox.vm.volumes or { }
                // lib.optionalAttrs (sandbox.persist.cache != null) {
                  cache = {
                    mountPoint = sandbox.persist.cache.directory;
                    inherit (sandbox.persist.cache) size;
                    keep = true;
                  };
                };
              modules = [
                self.nixosModules.sandbox-guest
                { sandbox = sandbox.data; }
                sandbox.nixos
              ]
              ++ lib.optional (sandbox.vpnGateway != null) self.nixosModules.vpn-gateway-client;
            }
          ) (lib.filterAttrs (_: sandbox: sandbox.runtime == "microvm") config.sandboxes);

          # The caches of the sandboxes on the host itself; a microVM's is a volume (above).
          impermanent-root.directories = lib.concatMap (
            sandbox:
            lib.optional (sandbox.enable && sandbox.runtime == "host" && sandbox.persist.cache != null) {
              inherit (sandbox.persist.cache) directory user;
              inherit (config.users.users.${sandbox.persist.cache.user}) group;
              mode = "0700";
            }
          ) (lib.attrValues config.sandboxes);

          # What each one exposes, as vhosts of homebase's reverse proxy.
          reverse-proxy.virtualHosts = lib.mkMerge (
            lib.mapAttrsToList (
              name: sandbox:
              let
                guest = if sandbox.runtime == "host" then config else config.microvm.vms.${name}.config.config;
              in
              lib.mapAttrs' (
                _: expose:
                lib.nameValuePair expose.fqdn ({
                  imports = [ expose.vhost ];
                  inherit (expose) public topologyService;
                  locations = {
                    "/" = {
                      proxyPass = "http://${sandbox.address}:${toString expose.port}";
                      recommendedProxySettings = true;
                      proxyWebsockets = expose.websockets;
                    };
                  }
                  # Metrics served on the exposed port are for the monitoring server, which scrapes the machine directly.
                  // lib.optionalAttrs guest.monitoring.serverEnabled (
                    lib.listToAttrs (
                      map (scrape: lib.nameValuePair "= ${scrape.path}" { return = "404"; }) (
                        lib.filter (scrape: scrape.port == expose.port) (lib.attrValues guest.monitoring.scrape)
                      )
                    )
                  );
                })
              ) sandbox.expose
            ) enabled
          );

          # The names of the ports the router forwards, pointing at home's public IP.
          dns.zones = lib.mkMerge (
            lib.concatLists (
              lib.mapAttrsToList (
                _: sandbox:
                lib.mapAttrsToList (_: forwarded: {
                  ${forwarded.domain}.${forwarded.name}.A.values = [ { dynamic = true; } ];
                }) sandbox.forwarded
              ) enabled
            )
          );
        };
      };

    # The modules the wiring below hands its work to; once per machine.
    nixosModules.sandbox-backends = {
      key = "sandbox-backends";
      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.firewall-from
        self.nixosModules.nvme-of
        self.nixosModules.shared-volumes
        self.nixosModules.monitored
      ];
    };

    # Inside a microVM: its one declaration as `config.sandbox` (and the `sandbox` argument), wired into the backends.
    nixosModules.sandbox-guest =
      { config, lib, ... }:
      {
        key = "sandbox-guest";

        imports = [
          self.nixosModules.sandbox-backends
          (self.lib.sandboxWiring (cfg: cfg.config.sandbox))
        ];

        options.sandbox = lib.mkOption {
          type = lib.types.raw;
          readOnly = true;
          description = "This machine's declaration (self.lib.sandbox): read its ports, names and paths from here.";
        };

        config._module.args.sandbox = config.sandbox;
      };
  };

  # A module that wires one declaration (picked from the module's arguments) into the backends: sops, the NVMe-oF
  # volume, the firewall, the topology. Without a key, so a host can wire several.
  flake.lib.sandboxWiring =
    pick:
    args@{ config, lib, ... }:
    let
      cfg = pick args;
      volume = cfg.persist.volume;
      cache = cfg.persist.cache;
      under = rel: if rel == "." then volume.mountPoint else "${volume.mountPoint}/${rel}";
      bound = lib.filterAttrs (_: dir: dir.bindTo != null) volume.directories;
      owned = lib.filterAttrs (_: dir: dir.user != null) volume.directories;
      # target path -> { source; services; }
      binds =
        lib.mapAttrs' (
          rel: dir:
          lib.nameValuePair dir.bindTo {
            source = rel;
            inherit (dir) services;
          }
        ) bound
        // lib.optionalAttrs volume.postgresql {
          ${config.services.postgresql.dataDir} = {
            source = "postgresql";
            services = [ "postgresql" ];
          };
        };
      opened = lib.filterAttrs (_: expose: expose.firewall) cfg.expose;
    in
    {
      config = lib.mkMerge [
        (lib.mkIf (cfg.topology.name != null) {
          topology.self.services.${cfg.topology.service}.name = cfg.topology.name;
        })

        (lib.mkIf (cfg.runtime == "microvm" && cfg.secrets.file != null) {
          sops = {
            useSystemdActivation = true;
            defaultSopsFile = cfg.secrets.file;
          };
        })

        (lib.mkIf (cfg.secrets.entries != { }) {
          assertions = [
            {
              assertion = cfg.secrets.file != null;
              message = "sandbox ${cfg.name}: secrets.entries need a sops file (secrets.file).";
            }
          ];

          sops.secrets = lib.mapAttrs (
            _: entry:
            {
              inherit (entry) mode restartUnits;
              sopsFile = cfg.secrets.file;
            }
            // lib.optionalAttrs (entry.owner != null) { inherit (entry) owner; }
            // lib.optionalAttrs (entry.group != null) { inherit (entry) group; }
          ) cfg.secrets.entries;
        })

        # Only homebase's reverse proxy reaches the exposed ports.
        (lib.mkIf (opened != { }) {
          networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = lib.mapAttrsToList (
            _: expose: expose.port
          ) opened;
        })

        # The microVM's own NVMe-oF identity; on runtime "host" the host's serves (nvme-of.hostNqn and keys).
        (lib.mkIf (cfg.persist.hostNqn != null) {
          assertions = [
            {
              assertion = cfg.secrets.file != null;
              message = "sandbox ${cfg.name}: its NVMe-oF identity needs the DH-CHAP keys from a sops file (secrets.file).";
            }
          ];

          sops.secrets = {
            # Reconnect when a value changes; sops-nix compares the decrypted values, so other edits to the file don't.
            "nvmeofKey".restartUnits = config.nvme-of.connectUnits;
            "nvmeofCtrlKey".restartUnits = config.nvme-of.connectUnits;
          };

          nvme-of = {
            inherit (cfg.persist) hostNqn;
            dhchapSecretFile = config.sops.secrets."nvmeofKey".path;
            dhchapCtrlSecretFile = config.sops.secrets."nvmeofCtrlKey".path;
          };
        })

        (lib.mkIf (volume != null) {
          nvme-of = {
            enable = true;
            targets.${cfg.name} = {
              inherit (volume) address nqn;
              mounts = {
                ${volume.mountPoint} = {
                  device = "/dev/disk/by-uuid/${volume.uuid}";
                  inherit (volume) nofail;
                  # The tmpfiles rules under it run for these services only: the binds of owned directories need them too.
                  services =
                    volume.services
                    ++ lib.concatMap (dir: dir.services) (lib.attrValues (lib.intersectAttrs owned bound));
                };
              }
              // lib.mapAttrs (_: bind: {
                device = under bind.source;
                extraOptions = [ "bind" ];
                inherit (bind) services;
              }) binds;
            };
          };

          systemd.tmpfiles.settings = lib.mkIf (owned != { }) {
            ${cfg.name} = lib.mapAttrs' (
              rel: dir:
              lib.nameValuePair (under rel) {
                d = { inherit (dir) user group mode; };
              }
            ) owned;
          };
        })

        # A new volume image belongs to root.
        (lib.mkIf (cfg.runtime == "microvm" && cache != null) {
          systemd.tmpfiles.settings."${cfg.name}-cache".${cache.directory}.d = {
            inherit (cache) user;
            inherit (config.users.users.${cache.user}) group;
            mode = "0700";
          };
        })

        (lib.mkIf (volume != null && volume.postgresql) {
          services.postgresql.dataDir = "/var/lib/postgresql";

          systemd.tmpfiles.rules = [
            "d ${config.services.postgresql.dataDir} 0700 ${config.users.users.postgres.name} ${config.users.groups.postgres.name} - -"
          ];
        })
      ];
    };

  # Declares sandbox <name> on the host that runs it; returns that host's module. `decl` is the declaration
  # (sandboxes.<name>), an attrset or a function of { guest, host, lib, … }.
  # A function and not only the option, so that runtime "host" can import the service's config statically.
  flake.lib.sandbox =
    name: decl:
    { config, ... }:
    let
      lib = inputs.nixpkgs.lib;
      # Applied here only for `runtime`, `nixos` and `host`; none of them may depend on `guest` or `host`.
      d =
        if builtins.isFunction decl then
          decl {
            inherit lib name;
            guest = config;
            host = config;
            config = config.sandboxes.${name};
          }
        else
          decl;
      data = config.sandboxes.${name}.data;
      # The service's config with its declaration as the `sandbox` argument.
      withSandbox =
        module:
        if builtins.isFunction module then
          lib.setFunctionArgs (args: module (args // { sandbox = data; })) (
            builtins.removeAttrs (lib.functionArgs module) [ "sandbox" ]
          )
        else
          module;
    in
    {
      imports = [
        self.nixosModules.sandboxes
        (withSandbox (d.host or { }))
      ]
      ++ lib.optionals ((d.runtime or "microvm") == "host") [
        self.nixosModules.sandbox-backends
        (self.lib.sandboxWiring (args: args.config.sandboxes.${name}.data))
        (withSandbox (d.nixos or { }))
      ];

      sandboxes.${name} = decl;
    };
}

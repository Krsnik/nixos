{ inputs, self, ... }: {
  flake = {
    nixosModules.microvm-services =
      { lib, config, ... }:
      let
        cfg = config.microvm-services;
        mkNicId = name: builtins.substring 0 15 "nic-${name}"; # NOTE: NICs can at most have 15 characters
        hostKeyFile = name: "secrets/host-keys/${name}.sops.yaml";

        # The kernel kills the process with the highest score: its share of RAM + swap in thousandths, plus this.
        # The steps are larger than any VM's share (asserted below), so size only decides within a priority.
        # Not -1000 (never): a VM that causes the shortage itself must stay killable.
        oomScoreAdjust = {
          low = 500;
          normal = 0;
          high = -250;
          critical = -500;
        };

        # microvm.nix' optimizations without their overlay, which is only for stratovirt (unused here). Any overlay makes a
        # guest instantiate all of nixpkgs again instead of sharing the host's, which took most of the evaluation time.
        # Guests can still set their own overlays, at that cost.
        withoutStratovirtOverlay =
          let
            optimization = "${inputs.microvm}/nixos-modules/microvm/optimization.nix";
          in
          {
            config,
            options,
            lib,
            ...
          }@args:
          let
            module = import optimization args;
          in
          {
            disabledModules = [ optimization ];
            config = module // {
              content = builtins.removeAttrs module.content [ "nixpkgs" ];
            };
          };
      in
      {
        key = "microvm-services";

        imports = [
          inputs.microvm.nixosModules.host
          inputs.sops-nix.nixosModules.sops
          self.nixosModules.sops-readers
          self.nixosModules.impermanent-root
        ];

        options.microvm-services = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule (
              { name, ... }: {
                options = {
                  enable = lib.mkEnableOption "the microvm service" // {
                    default = true;
                  };

                  restartTriggers = lib.mkOption {
                    type = with lib.types; listOf anything;
                    default = [ ];
                    description = "Additional systemd restart triggers for microvm@<name>.service (same pattern as nvme-of restartTriggers).";
                  };

                  vcpu = lib.mkOption {
                    type = lib.types.ints.positive;
                    description = "Number of virtual CPUs of the VM.";
                    default = 1;
                  };

                  cpuWeight = lib.mkOption {
                    type = lib.types.nullOr (lib.types.ints.between 1 10000);
                    default = null;
                    example = 400;
                    description = ''
                      The VM's share of the CPU when the VMs compete for it, as when all of them boot at once (systemd's CPUWeight; null is 100).
                      For what others wait for or need first.
                    '';
                  };

                  memoryPriority = lib.mkOption {
                    type = lib.types.enum (builtins.attrNames oomScoreAdjust);
                    default = "normal";
                    example = "low";
                    description = ''
                      Which VMs the kernel kills first when the host runs out of memory: "low" ones, then "normal", "high" and "critical".
                      Within a priority the largest goes first; systemd starts it again.
                    '';
                  };

                  memorySize = lib.mkOption {
                    type = lib.types.ints.positive;
                    description = "Memory size of the VM in MiB.";
                    default = 512;
                  };

                  # Also frees the virtiofs (shared memfd) memory; only a passed-through (VFIO) device would block it.
                  balloon =
                    lib.mkEnableOption "a virtio balloon with free page reporting, so the guest hands memory it frees back to the hypervisor"
                    // {
                      default = true;
                    };

                  volumesDirectory = lib.mkOption {
                    type = lib.types.str;
                    description = "Directory where the VM's volumes will be stored. Default is given in the example.";
                    default = "${config.microvm.stateDir}/${name}/volumes";
                    defaultText = "<microvm.stateDir>/<name>/volumes";
                  };

                  volumes = lib.mkOption {
                    type = lib.types.attrsOf (
                      lib.types.submodule ({
                        options = {
                          mountPoint = lib.mkOption {
                            type = lib.types.str;
                            description = "Mount point of the volume inside the VM.";
                          };

                          size = lib.mkOption {
                            type = lib.types.ints.positive;
                            description = "Size of the volume in MiB, set when its image is created.";
                          };

                          keep = lib.mkEnableOption "keeping the volume when the VM restarts; otherwise it starts empty each time";
                        };
                      })
                    );
                    default = { };
                  };

                  mac = lib.mkOption {
                    type = lib.types.str;
                    default = self.inventory.${name}.mac;
                    defaultText = "self.inventory.<name>.mac";
                    description = "MAC address of the VM's network interface. Useful for static DHCP leases.";
                  };

                  nicLink = lib.mkOption {
                    type = lib.types.str;
                    # The hypervisor's NIC for the microVMs (hypervisor.nix): not the host's own, so they reach each other.
                    default = "vms";
                    description = "The network interface to which the VM's NIC will be linked.";
                  };

                  nicId = lib.mkOption {
                    type = lib.types.str;
                    defaultText = "first 15 characters of 'nic-<name>'";
                    default = mkNicId name;
                    description = "The ID of the VM's network interface. Must be unique across all VMs. Default is derived from the service name.";
                  };

                  modules = lib.mkOption {
                    type = with lib.types; listOf deferredModule;
                    default = [ ];
                  };

                  sopsFile = lib.mkOption {
                    type = lib.types.path;
                    # Its own file, readable by whichever host runs it, so the VM can move to another host (lib.sopsConfig).
                    default = self.lib.rootPath (hostKeyFile name);
                    defaultText = "secrets/host-keys/<name>.sops.yaml";
                    description = "The sops file the host decrypts this VM's ssh host key from.";
                  };

                  hostKeySecret = lib.mkOption {
                    type = lib.types.str;
                    default = "services/${name}/ssh_host_ed25519";
                    defaultText = "services/<name>/ssh_host_ed25519";
                    description = "Secret within sopsFile holding this VM's ed25519 ssh host key.";
                  };
                };
              }
            )
          );
          default = { };
        };

        config = lib.mkIf (builtins.any (service: service.enable) (builtins.attrValues cfg)) {
          assertions =
            let
              serviceByMac =
                builtins.foldl' (acc: elem: acc // { ${elem.mac} = (acc.${elem.mac} or [ ]) ++ [ elem.name ]; }) { }
                  (
                    builtins.attrValues (
                      builtins.mapAttrs (name: service: {
                        inherit name;
                        inherit (service) mac;
                      }) cfg
                    )
                  );

              duplicateMacs = builtins.filter (services: (builtins.length services) > 1) (
                builtins.attrValues serviceByMac
              );

              serviceByNicId =
                builtins.foldl' (acc: elem: acc // { ${elem.nicId} = (acc.${elem.nicId} or [ ]) ++ [ elem.name ]; })
                  { }
                  (
                    builtins.attrValues (
                      builtins.mapAttrs (name: service: {
                        inherit name;
                        inherit (service) nicId;
                      }) cfg
                    )
                  );

              # The largest VM the smallest step between two priorities covers. Of the RAM alone: swap only makes the shares smaller.
              scores = lib.sort lib.lessThan (lib.attrValues oomScoreAdjust);
              smallestStep = lib.foldl' lib.min 1000 (
                lib.zipListsWith (low: high: high - low) scores (lib.tail scores)
              );
              hostMemory = self.lib.hostMemory config;
              largestVm = hostMemory * smallestStep / 1000;

              duplicateNicIds = builtins.filter (services: (builtins.length services) > 1) (
                builtins.attrValues serviceByNicId
              );
            in
            (map (duplicateServices: {
              assertion = false;
              message = "Duplicate MAC addresses found for the following services: ${builtins.toString duplicateServices}.";
            }) duplicateMacs)
            ++ (map (duplicateServices: {
              assertion = false;
              message = "Duplicate NIC IDs found for the following services: ${builtins.toString duplicateServices}. NOTE: NIC IDs can at most have 15 characters.";
            }) duplicateNicIds)
            ++ lib.mapAttrsToList (name: service: {
              assertion = service.memorySize < largestVm;
              message = "microvm-services: ${name} has ${toString service.memorySize} MiB, but memoryPriority only holds for VMs below ${toString largestVm} MiB on ${config.networking.hostName}: widen the steps of oomScoreAdjust (${self.lib.relativePath __curPos.file}).";
            }) (lib.optionalAttrs (hostMemory > 0) (lib.filterAttrs (_: service: service.enable) cfg));

          networking.dhcpcd.denyInterfaces = lib.mapAttrsToList (name: service: service.nicId) cfg;

          # KSM merges identical pages across VMs.
          # This is a security risk as this lets one VM time writes to learn what another has in memory. Rowhammer attack: https://en.wikipedia.org/wiki/Row_hammer
          hardware.ksm.enable = false;

          # The VMs' state directories (runner links, volume images that aren't reset on restart).
          impermanent-root.directories = [
            {
              directory = config.microvm.stateDir;
              user = "microvm";
              group = "kvm";
              mode = "0775";
            }
          ];

          # The host decrypts each VM's ssh host key, so it reads the VM's host key file.
          sops-readers = lib.mapAttrs' (
            name: _: lib.nameValuePair (hostKeyFile name) [ config.networking.hostName ]
          ) (lib.filterAttrs (_: service: service.enable) cfg);

          # The host decrypts each VM's ssh host key and hands it to qemu as a credential.
          sops.secrets = lib.mapAttrs' (
            name: service:
            lib.nameValuePair service.hostKeySecret {
              inherit (service) sopsFile;
              owner = config.users.users.microvm.name;
              # On a changed key only: sops-nix compares the decrypted values.
              restartUnits = [ "microvm@${name}.service" ];
            }
          ) (lib.filterAttrs (_: service: service.enable) cfg);

          systemd.services = lib.mkMerge [
            (lib.mapAttrs' (
              name: service:
              lib.nameValuePair "microvm@${name}" (
                lib.mkIf service.enable (
                  let
                    # Keep this JSON trigger serializable; service.modules contains functions.
                    restartTrigger = builtins.toJSON (
                      builtins.removeAttrs service [
                        "modules"
                        "sopsFile"
                        # Applies to the running unit.
                        "cpuWeight"
                        # In the unit itself, so only a VM whose value changes restarts.
                        "memoryPriority"
                      ]
                    );
                  in
                  lib.mkMerge [
                    {
                      restartTriggers = [ restartTrigger ] ++ service.restartTriggers;
                      serviceConfig = lib.mkMerge [
                        (lib.mkIf (service.cpuWeight != null) { CPUWeight = service.cpuWeight; })
                        (lib.mkIf (service.memoryPriority != "normal") {
                          OOMScoreAdjust = oomScoreAdjust.${service.memoryPriority};
                        })
                      ];
                    }
                    {
                      # Every image but the kept ones, also those of volumes no longer declared.
                      preStart = lib.mkBefore ''
                        mkdir -p '${service.volumesDirectory}'
                        find '${service.volumesDirectory}' -maxdepth 1 -type f -name '*.img' ${
                          lib.concatMapStrings (label: "! -name '${label}.img' ") (
                            lib.attrNames (lib.filterAttrs (_: volume: volume.keep) service.volumes)
                          )
                        }-delete
                      '';
                    }
                  ]
                )
              )
            ) cfg)
            # The VM's shares hang on its virtiofsd, which has the guest's memory mapped and so counts as large itself.
            (lib.mapAttrs' (
              name: service:
              lib.nameValuePair "microvm-virtiofsd@${name}" {
                serviceConfig.OOMScoreAdjust = oomScoreAdjust.${service.memoryPriority};
              }
            ) (lib.filterAttrs (_: service: service.enable && service.memoryPriority != "normal") cfg))
          ];

          microvm.vms = builtins.mapAttrs (
            name: service:
            lib.mkIf service.enable {
              config = {
                imports = service.modules ++ [
                  { system.stateVersion = self.inventory.${name}.stateVersion; }
                  # nix-topology names the guest's NIC after its host-side link (nicLink); same name, so they merge.
                  { topology.self.interfaces.${service.nicLink}.addresses = [ self.inventory.${name}.ip ]; }
                  self.nixosModules.podman-prune
                  self.nixosModules.podman-load-once
                  self.nixosModules.remote-deploy
                  self.nixosModules.topology
                  self.nixosModules.monitoring-agent
                  { monitoring.host = config.networking.hostName; }
                  withoutStratovirtOverlay

                  # The kernel keeps page cache until memory runs out, so a guest's whole RAM ends up resident on the hypervisor.
                  # DAMON_RECLAIM evicts what no one read for min_age, and the balloon's free page reporting hands the freed memory back.
                  # Parameters per Documentation/admin-guide/mm/damon/reclaim.rst.
                  {
                    boot.kernelParams = lib.mkIf service.balloon [
                      # 5 minutes (µs): a cache refill costs I/O to the NAS (NVMe-oF), so keep what's read now and then.
                      "damon_reclaim.min_age=300000000"
                      # No swap in the guests: anonymous memory can't be paged out, so don't spend the quota trying.
                      "damon_reclaim.skip_anon=Y"
                      # Always active. The defaults (on below 40 % free, off below 20 %) stop exactly when page cache
                      # fills the guest, which is the case this is for; the guest's own LRU reclaim still runs below.
                      "damon_reclaim.wmarks_high=1000"
                      "damon_reclaim.wmarks_mid=999"
                      "damon_reclaim.wmarks_low=0"
                      "damon_reclaim.enabled=Y"
                    ];
                  }

                  # NOTE: Add the user supplied host key to the micro vm to mitigate MITM attacks and decrypt secrets
                  ({
                    services.openssh.hostKeys = [
                      {
                        path = "/run/credentials/@system/SSH_HOST_ED25519_KEY";
                        type = "ed25519";
                      }
                    ];
                  })
                ];

                microvm = {
                  credentialFiles = {
                    SSH_HOST_ED25519_KEY = config.sops.secrets.${service.hostKeySecret}.path;
                  };

                  mem = service.memorySize;
                  inherit (service) vcpu;
                  inherit (service) balloon;
                  deflateOnOOM = service.balloon;

                  shares = [
                    {
                      source = "/nix/store";
                      mountPoint = "/nix/.ro-store";
                      tag = "ro-store";
                      proto = "virtiofs";
                      # Store paths never change, so the guest needn't ask the host again for each file it opens.
                      # Those round trips made starting a program 5 times slower, and with it every boot.
                      cache = "always";
                    }
                  ];

                  volumes = lib.mapAttrsToList (label: volume: {
                    inherit label;
                    inherit (volume) mountPoint size;
                    image = "${service.volumesDirectory}/${label}.img";
                  }) service.volumes;

                  interfaces = [
                    {
                      mac = service.mac;
                      type = "macvtap";
                      id = service.nicId;
                      macvtap = {
                        link = service.nicLink;
                        mode = "bridge";
                      };
                      tap.vhost = true; # Enable vhost-net (~10 Gbps vs ~1.5 Gbps)
                    }
                  ];
                };
              };
            }
          ) cfg;
        };
      };
  };
}

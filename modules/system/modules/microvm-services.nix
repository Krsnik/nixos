{ inputs, self, ... }: {
  flake = {
    nixosModules.microvm-services =
      { lib, config, ... }:
      let
        cfg = config.microvm-services;
        mkNicId = name: builtins.substring 0 15 "nic-${name}"; # NOTE: NICs can at most have 15 characters
      in
      {
        key = "microvm-services";

        imports = [
          inputs.microvm.nixosModules.host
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

                  memorySize = lib.mkOption {
                    type = lib.types.ints.positive;
                    description = "Memory size of the VM in MiB.";
                    default = 512;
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
                            description = "Size of the volume in MiB.";
                          };
                        };
                      })
                    );
                    default = { };
                  };

                  resetVolumesOnRestart = lib.mkOption {
                    type = lib.types.bool;
                    default = true;
                    description = "Whether to wipe and recreate this VM's volume image files on each start/restart of microvm@<name>.service.";
                  };

                  mac = lib.mkOption {
                    type = lib.types.str;
                    description = "MAC address of the VM's network interface. Useful for static DHCP leases.";
                  };

                  nicLink = lib.mkOption {
                    type = lib.types.str;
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

                  credentialFiles = lib.mkOption {
                    type = with lib.types; attrsOf path;
                    default = { };
                  };
                };
              }
            )
          );
          default = { };
        };

        config = {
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
            }) duplicateNicIds);

          networking.dhcpcd.denyInterfaces = lib.mapAttrsToList (name: service: service.nicId) cfg;

          systemd.services = lib.mapAttrs' (
            name: service:
            lib.nameValuePair "microvm@${name}" (
              lib.mkIf service.enable (
                let
                  # Keep this JSON trigger serializable; service.modules contains functions.
                  restartTrigger = builtins.toJSON (builtins.removeAttrs service [ "modules" ]);
                in
                lib.mkMerge [
                  {
                    restartTriggers = [ restartTrigger ] ++ service.restartTriggers;
                  }
                  (lib.mkIf service.resetVolumesOnRestart {
                    preStart = lib.mkBefore ''
                      mkdir -p '${service.volumesDirectory}'
                      find '${service.volumesDirectory}' -maxdepth 1 -type f -name '*.img' -delete
                    '';
                  })
                ]
              )
            )
          ) cfg;

          microvm.vms = builtins.mapAttrs (
            name: service:
            lib.mkIf service.enable {
              config = {
                imports = service.modules ++ [
                  # NOTE: Get rid of the evaluation warning about system.stateVersion not being set.
                  # Since this is an impermanent microvm, the state version does not have any significance.
                  ({ config, ... }: { system.stateVersion = config.system.nixos.release; })

                  # NOTE: Add the user supplied host key to the micro vm to mitigate MITM attacks
                  ({ config, ... }: {
                    imports = [
                      inputs.sops-nix.nixosModules.default
                    ];

                    sops = {
                      useSystemdActivation = true;
                      age.keyFile = "/run/credentials/@system/SOPS_AGE_KEY";

                      secrets."services/${name}/ssh_host_ed25519" = {
                        sopsFile = "${self}/secrets/hypervisor.sops.yaml";
                      };
                    };

                    services.openssh.hostKeys = [
                      {
                        path = config.sops.secrets."services/${name}/ssh_host_ed25519".path;
                        type = "ed25519";
                      }
                    ];
                  })
                ];

                microvm = {
                  inherit (service) credentialFiles;

                  mem = service.memorySize;

                  shares = [
                    {
                      source = "/nix/store";
                      mountPoint = "/nix/.ro-store";
                      tag = "ro-store";
                      proto = "virtiofs";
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

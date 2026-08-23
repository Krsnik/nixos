{ inputs, ... }: {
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

                  volumesDirectory = lib.mkOption {
                    type = lib.types.str;
                    description = "Directory where the VM's volumes will be stored. Default is given in the example.";
                    default = "/var/lib/microvms/${name}/volumes";
                    defaultText = "/var/lib/microvms/<name>/volumes";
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
                    type = lib.types.attrsOf lib.types.path;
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

          networking.dhcpcd.denyInterfaces = lib.attrsets.mapAttrsToList (name: service: service.nicId) cfg;

          microvm.vms = builtins.mapAttrs (
            name: service:
            lib.mkIf service.enable {
              config = {
                imports = service.modules;

                microvm = {
                  preStart = ''
                    mkdir -p '${service.volumesDirectory}'
                    rm -f '${service.volumesDirectory}/*.img'
                  '';

                  inherit (service) credentialFiles;

                  shares = [
                    {
                      source = "/nix/store";
                      mountPoint = "/nix/.ro-store";
                      tag = "ro-store";
                      proto = "virtiofs";
                    }
                  ];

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

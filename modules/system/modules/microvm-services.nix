{ inputs, ... }: {
  flake = {
    nixosModules.microvm-services =
      { lib, config, ... }:
      let
        cfg = config.microvm-services;
      in
      {
        key = "microvm-services";

        imports = [
          inputs.microvm.nixosModules.host
        ];

        options.microvm-services = {
          enable = lib.mkEnableOption "microvm-services";

          services = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.submodule ({
                options = {
                  volumesDirectory = lib.mkOption {
                    type = with lib.types; nullOr str;
                    example = "/var/lib/microvms/<service-name>/volumes";
                    description = "Directory where the VM's volumes will be stored. Default is given in the example.";
                    default = null;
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
                    type = with lib.types; nullOr str;
                    default = null;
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
              })
            );
            default = { };
          };
        };

        config =
          let
            mkNicId = name: builtins.substring 0 15 "nic-${name}"; # NOTE: NICs can at most have 15 characters
          in
          lib.mkIf cfg.enable {
            assertions =
              let
                serviceByMac =
                  builtins.foldl' (acc: elem: acc // { ${elem.mac} = (acc.${elem.mac} or [ ]) ++ [ elem.name ]; }) { }
                    (
                      builtins.attrValues (
                        builtins.mapAttrs (name: service: {
                          inherit name;
                          inherit (service) mac;
                        }) cfg.services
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
                          nicId = if service.nicId != null then service.nicId else mkNicId name;
                        }) cfg.services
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

            networking.dhcpcd.denyInterfaces = lib.attrsets.mapAttrsToList (
              name: service: if service.nicId != null then service.nicId else mkNicId name
            ) cfg.services;

            microvm.vms = builtins.mapAttrs (name: service: {
              config = {
                imports = service.modules;

                microvm = {
                  preStart =
                    let
                      volumesDirectory =
                        if service.volumesDirectory != null then
                          service.volumesDirectory
                        else
                          "/var/lib/microvms/${name}/volumes";
                    in
                    ''
                      mkdir -p '${volumesDirectory}'
                      rm -f '${volumesDirectory}/*.img'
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
                      id = if service.nicId != null then service.nicId else mkNicId name;
                      macvtap = {
                        link = service.nicLink;
                        mode = "bridge";
                      };
                      tap.vhost = true; # Enable vhost-net (~10 Gbps vs ~1.5 Gbps)
                    }
                  ];
                };
              };
            }) cfg.services;
          };
      };
  };
}

{ inputs, self, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.mkMicroVm =
      {
        name,
        mac,
        modules ? [ ],
        shares ? [ ],
        volumes ? [ ], # { label, mountPoint, size (MiB) } volumes are impermanent
        devices ? [ ],
        credentialFiles ? { },
      }:
      let
        volumesDirectory = "/var/lib/microvms/${name}/volumes";
      in
      {
        config = {
          microvm = {

            preStart = ''
              mkdir -p '${volumesDirectory}'
              rm -f '${volumesDirectory}/*.img'
            '';

            inherit devices credentialFiles;

            volumes = map (volume: rec {
              inherit (volume) label mountPoint size;

              image = "${volumesDirectory}/${label}.img";
              autoCreate = true;
              fsType = "ext4";
            }) volumes;

            shares = [
              {
                source = "/nix/store";
                mountPoint = "/nix/.ro-store";
                tag = "ro-store";
                proto = "virtiofs";
              }
            ]
            ++ shares;

            interfaces = [
              {
                inherit mac;
                type = "macvtap";
                id = builtins.substring 0 15 "nic-${name}"; # NOTE: NICs can at most have 15 characters
                macvtap = {
                  link = "ens2";
                  mode = "bridge";
                };
                tap.vhost = true; # Enable vhost-net (~10 Gbps vs ~1.5 Gbps)
              }
            ];
          };

          imports = modules ++ [
            self.nixosModules.remote-deploy
          ];
        };
      };
  };
}

{
  inputs,
  self,
  lib,
  ...
}:
{
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.mkMicroVm =
      {
        name,
        modules ? [ ],
        shares ? [ ],
        forwardPorts ? [ ],
        vsockCid ? null,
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
              mkdir -p ${volumesDirectory}
              rm -f ${volumesDirectory}/*.img
            '';

            vsock = lib.mkIf (vsockCid != null) {
              cid = vsockCid;
              ssh.enable = true;
            };

            inherit forwardPorts devices credentialFiles;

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
                type = "user";
                id = "usernet";
                mac = "02:00:00:01:01:01";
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

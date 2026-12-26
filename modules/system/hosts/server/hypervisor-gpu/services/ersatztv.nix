{ self, ... }: {
  flake = {
    # On hypervisor-gpu: it transcodes with the GPU only that host has.
    nixosModules.ersatztv = self.lib.sandbox "ersatztv" {
      runtime = "host";
      topology.name = "ErsatzTV";

      expose.tv = {
        port = 8409;
        vhost.extraConfig = ''
          client_max_body_size 0M;
        '';
      };

      persist.volume = {
        uuid = "a1f25d41-4782-42c2-bd4c-ffc0337e4c6a";
        mountPoint = "/var/lib/ersatztv";
        services = [ "ersatztv" ];
        # The host runs other services too, so a missing volume must not hold up its boot.
        nofail = true;
      };

      nixos =
        { lib, sandbox, ... }:
        let
          inherit (sandbox.expose.tv) port;
        in
        {
          imports = [ self.nixosModules.hypervisor-gpu-nvidia ];

          # The state dir is an NVMe-oF mount. DynamicUser would try to move it into /var/lib/private (EBUSY on a mountpoint),
          # so use the module's static user instead. StateDirectory= then chowns the mounted dir to it recursively on every start.
          systemd.services.ersatztv.serviceConfig.DynamicUser = lib.mkForce false;

          users = {
            users.ersatztv.uid = self.inventory.ids.ersatztv.uid;
            groups.ersatztv.gid = self.inventory.ids.ersatztv.gid;
          };

          services.ersatztv = {
            enable = true;

            environment = {
              ETV_UI_PORT = port;
              ETV_STREAMING_PORT = port + 1;
            };
          };
        };
    };
  };
}

{ inputs, self, ... }: {
  flake = {
    deploy.nodes = {
      homebase = {
        hostname = "10.0.0.100";
        profiles.system = {
          user = "root";
          sshUser = "admin";
          # TODO: system from configuration
          path =
            let
              # nixpkgs with deploy-rs overlay but force the nixpkgs package (binary cache)
              pkgs = import inputs.nixpkgs {
                system = "x86_64-linux";
                overlays = [
                  inputs.deploy-rs.overlays.default
                  (final: prev: {
                    deploy-rs = {
                      inherit (import inputs.nixpkgs { inherit (prev.stdenv.hostPlatform) system; }) deploy-rs;
                      inherit (prev.deploy-rs) lib;
                    };
                  })
                ];
              };
            in
            pkgs.deploy-rs.lib.activate.nixos self.nixosConfigurations."homebase";
        };
      };
      vps = {
        hostname = "mail.krsnik.at";
        profiles.system = {
          user = "root";
          sshUser = "admin";
          # TODO: system from configuration
          path =
            let
              # nixpkgs with deploy-rs overlay but force the nixpkgs package (binary cache)
              pkgs = import inputs.nixpkgs {
                system = "x86_64-linux";
                overlays = [
                  inputs.deploy-rs.overlays.default
                  (final: prev: {
                    deploy-rs = {
                      inherit (import inputs.nixpkgs { inherit (prev.stdenv.hostPlatform) system; }) deploy-rs;
                      inherit (prev.deploy-rs) lib;
                    };
                  })
                ];
              };
            in
            pkgs.deploy-rs.lib.activate.nixos self.nixosConfigurations."vps";
        };
      };
      x1 = {
        hostname = "192.168.0.212";
        profiles.system = {
          user = "root";
          sshUser = "admin";
          # TODO: system from configuration
          path =
            let
              # nixpkgs with deploy-rs overlay but force the nixpkgs package (binary cache)
              pkgs = import inputs.nixpkgs {
                system = "x86_64-linux";
                overlays = [
                  inputs.deploy-rs.overlays.default
                  (final: prev: {
                    deploy-rs = {
                      inherit (import inputs.nixpkgs { inherit (prev.stdenv.hostPlatform) system; }) deploy-rs;
                      inherit (prev.deploy-rs) lib;
                    };
                  })
                ];
              };
            in
            pkgs.deploy-rs.lib.activate.nixos self.nixosConfigurations."x1";
        };
      };
    };
  };
}

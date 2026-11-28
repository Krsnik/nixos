{
  inputs,
  self,
  lib,
  ...
}:
let
  # A node's own attrs go on top of these (a shallow merge, so a node's `profiles` would replace them all).
  mkNode =
    name: node:
    let
      nixosConfiguration = self.nixosConfigurations.${name};
    in
    {
      hostname = self.inventory.${name}.ip;
      remoteBuild = true;
      profiles.system = {
        user = "root";
        sshUser = "admin";
        path =
          inputs.deploy-rs.lib.${nixosConfiguration.pkgs.stdenv.hostPlatform.system}.activate.nixos
            nixosConfiguration;
      };
    }
    // node;
in
{
  flake.deploy.nodes = lib.mapAttrs mkNode {
    homebase = { };
    hypervisor = { };
    hypervisor-gpu = { };
    vps = {
      remoteBuild = false;
    };
  };
}

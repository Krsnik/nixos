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
    # A switch that restarts several microVMs (one after another, each waiting for its shutdown) outlasts deploy-rs' default 240s, which then rolls back halfway through.
    hypervisor.activationTimeout = 900;
    hypervisor-gpu = { };
    vps = {
      remoteBuild = false;
    };
  };
}

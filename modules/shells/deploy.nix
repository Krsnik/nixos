{
  perSystem = { pkgs, ... }: {
    devShells.deploy = pkgs.mkShellNoCC {
      packages = with pkgs; [
        deploy-rs
        wireguard-tools
        magic-wormhole
        sops
        ssh-to-age
        just
        nix-output-monitor
      ];
    };
  };
}

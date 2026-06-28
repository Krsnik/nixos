{
  perSystem =
    { pkgs, ... }:
    {
      devShells.dconf = pkgs.mkShellNoCC {
        packages = with pkgs; [
          dconf2nix
        ];
      };
    };
}

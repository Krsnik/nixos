{
  perSystem =
    { pkgs, ... }:
    {
      devShells.first-install = pkgs.mkShellNoCC {
        packages = with pkgs; [
          disko
        ];
      };
    };
}

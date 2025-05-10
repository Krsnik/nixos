{ ... }:
{
  imports = [
    ../common

    ./mailserver.nix
    ./radicale.nix # needs mailserver
  ];

  system.stateVersion = "23.05";
}

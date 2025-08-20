{ ... }:
let
  inherit (import ../../../lib) getModulesinDir;
in
{
  imports = [
    ../common # needs mailserver
  ]
  ++ (getModulesinDir { dir = ./.; });

  system.stateVersion = "23.05";
}

{ ... }:
let
  inherit (import ../../../lib) getModulesInDir;
in
{
  imports = [
    ../common # needs mailserver
  ]
  ++ (getModulesInDir { dir = ./.; });

  system.stateVersion = "23.05";
}

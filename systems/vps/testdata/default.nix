{ ... }:
let
  inherit (import ../../../lib) getModulesInDir;
in
{
  imports = [
    ../common
  ]
  ++ (getModulesInDir { dir = ./.; });

  system.stateVersion = "23.11";
}

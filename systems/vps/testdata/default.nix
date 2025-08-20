{ ... }:
let
  inherit (import ../../../lib) getModulesinDir;
in
{
  imports = [
    ../common
  ]
  ++ (getModulesinDir { dir = ./.; });

  system.stateVersion = "23.11";
}

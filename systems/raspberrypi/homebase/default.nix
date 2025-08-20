{ ... }:
let
  inherit (import ../../../lib) getModulesInDir;
in
{
  imports = [ ../common ] ++ getModulesInDir { dir = ./.; };
}

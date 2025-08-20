{ ... }:
let
  inherit (import ../../../../lib) getModulesInDir;
in
{
  imports = getModulesInDir { dir = ./.; };
}

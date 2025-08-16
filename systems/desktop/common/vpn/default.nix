{ ... }:
let
  inherit (import ../../../../lib) getModulesinDir;
in
{
  imports = getModulesinDir { dir = ./.; };
}

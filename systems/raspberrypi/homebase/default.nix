{ self, ... }:
let
  inherit (self.lib) getModulesInDir;
in
{
  imports = (getModulesInDir { dir = ./.; }) ++ [ ../common ];
}

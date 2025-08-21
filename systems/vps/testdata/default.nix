{ self, ... }:
let
  inherit (self.lib) getModulesInDir;
in
{
  imports = (getModulesInDir { dir = ./.; }) ++ [ ../common ];

  system.stateVersion = "23.11";
}

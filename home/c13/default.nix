{ self, callWithInputs, ... }:
let
  inherit (self.lib) getModulesInDir;
in
{
  imports = (getModulesInDir { dir = ./.; }) ++ [ (callWithInputs ../common { }) ];

  targets.genericLinux.enable = false;

  dconf.settings = {
    "org/gnome/settings-daemon/plugins/power" = {
      sleep-inactive-battery-type = "nothing";
      sleep-inactive-ac-type = "nothing";
      power-button-action = "nothing";
    };
  };

  home.stateVersion = "24.05";
}

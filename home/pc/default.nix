{ self, callWithInputs, ... }:
let
  inherit (self.lib) getModulesInDir;
in
{
  imports = (getModulesInDir { dir = ./.; }) ++ [ (callWithInputs ../common { }) ];

  targets.genericLinux.enable = false;

  dconf.settings = {
    "org/gnome/settings-daemon/plugins/power" = {
      sleep-inactive-ac-type = "nothing"; # Automatic suspend/hibernation creates a suspend/hibernation loop
      power-button-action = "suspend";
    };
  };

  programs.obs-studio.autostartReplayBuffer = true;

  home.stateVersion = "23.11";
}

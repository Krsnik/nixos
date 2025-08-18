{
  inputs,
  system,
  ...
}:
{
  imports = [
    (import ../common { inherit inputs system; })
  ];

  targets.genericLinux.enable = false;

  dconf.settings = {
    "org/gnome/settings-daemon/plugins/power" = {
      sleep-inactive-ac-type = "suspend";
      power-button-action = "hibernate";
    };
  };

  home.stateVersion = "23.11";
}

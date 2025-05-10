{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.programs.keepassxc;
in
{
  options.programs.keepassxc = {
    enable = lib.mkEnableOption "Offline password manager with many features";

    package = lib.mkPackageOption pkgs "keepassxc" { example = "keepassxc"; };

    autostart = pkgs.lib.mkOption {
      type = pkgs.lib.types.bool;
      default = false;
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    xdg.configFile = pkgs.lib.mkIf cfg.autostart {
      "autostart/keepassxc.desktop" = pkgs.mkAutostart {
        name = "keepassxc";
        command = "${cfg.package}/bin/keepassxc";
      };
    };
  };
}

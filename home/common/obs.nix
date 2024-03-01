{
  pkgs,
  libs,
  config,
  ...
}: let
  cfg = config.programs.obs;
in {
  options.programs.obs = {
    autostart = pkgs.lib.mkOption {
      type = pkgs.lib.types.bool;
      default = false;
    };
  };

  config = {
    programs.obs-studio = {
      enable = true;
      plugins = with pkgs.obs-studio-plugins; [
        obs-source-record
      ];
    };

    xdg.configFile = pkgs.lib.mkIf cfg.autostart {
      "autostart/obs-autostart.desktop" = libs.mkAutostart {
        inherit pkgs;
        name = "obs";
        command = "obs --startreplaybuffer";
      };
    };
  };
}

{
  pkgs,
  config,
  ...
}: let
  cfg = config.programs.obs-studio;
in {
  options.programs.obs-studio = {
    autostartReplayBuffer = pkgs.lib.mkOption {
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

    xdg.configFile = pkgs.lib.mkIf (cfg.enable && cfg.autostartReplayBuffer) {
      "autostart/obs-replay-buffer.desktop" = pkgs.mkAutostart {
        name = "obs";
        command = "${config.programs.obs-studio.package}/bin/obs --disable-shutdown-check --startreplaybuffer --minimize-to-tray";
      };
    };
  };
}

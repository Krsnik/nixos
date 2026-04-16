{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.programs.obs-studio;
in
{
  # extend already existing options
  options.programs.obs-studio = {
    autostartReplayBuffer = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
  };

  config = lib.mkIf cfg.enable {
    xdg.configFile = lib.mkIf cfg.autostartReplayBuffer {
      "autostart/obs-replay-buffer.desktop" = pkgs.mkAutostart {
        name = "obs";
        command = "${lib.getExe cfg.package} --disable-shutdown-check --startreplaybuffer --minimize-to-tray";
      };
    };
  };
}

{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.programs.obs-studio;
  inherit (lib)
    mkOption
    types
    mkIf
    getExe
    ;
in
{
  # extend already existing options
  options.programs.obs-studio = {
    autostartReplayBuffer = mkOption {
      type = types.bool;
      default = false;
    };
    sentinelPath = mkOption {
      type = types.str;
      default = "${config.xdg.configHome or "$HOME/.config"}/obs-studio/.sentinel";
      description = "Path to the OBS .sentinel directory to remove before autostart.";
    };
  };

  config = mkIf cfg.enable {
    xdg.configFile = mkIf cfg.autostartReplayBuffer {
      "autostart/obs-replay-buffer.desktop" =
        let
          obsAutostartScript = pkgs.writeShellScriptBin "obs-autostart" ''
            rm -f "${cfg.sentinelPath}"/run_*
            exec ${getExe cfg.package} --startreplaybuffer --minimize-to-tray
          '';
        in
        pkgs.mkAutostart {
          name = "obs";
          command = getExe obsAutostartScript;
        };
    };
  };
}

{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.obs-studio =
      {
        config,
        lib,
        pkgs,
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
              self.pkgsLib.${pkgs.stdenv.hostPlatform.system}.mkAutostart
                {
                  name = "obs";
                  command = pkgs.writeShellScript "obs-autostart" ''
                    rm -f "${cfg.sentinelPath}"/run_*
                    exec ${getExe cfg.package} --startreplaybuffer --minimize-to-tray
                  '';
                };
          };
        };
      };
  };
}

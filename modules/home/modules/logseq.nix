{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.logseq =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.programs.logseq;
      in
      {
        # extend already existing options
        options.programs.logseq = {
          enable = lib.mkEnableOption "Logseq, knowledge management platform";

          package = lib.mkPackageOption self.packages.${pkgs.stdenv.hostPlatform.system} "logseq" {
            pkgsText = "self.packages";
          };

          autostart = lib.mkOption {
            type = lib.types.bool;
            default = false;
            example = true;
            description = ''
              Whether to start Logseq automatically on login through the XDG autostart mechanism.
            '';
          };
        };

        config = lib.mkIf cfg.enable {
          assertions = [
            {
              assertion = cfg.autostart -> config.xdg.autostart.enable;
              message = ''
                {option}`xdg.autostart.enable` has to be enabled in order for
                {option}`programs.keepassxc.autostart` to be effective.
              '';
            }
          ];

          home.packages = [ cfg.package ];

          xdg.autostart.entries = lib.mkIf cfg.autostart [
            "${cfg.package}/share/applications/Logseq.desktop"
          ];
        };
      };
  };
}

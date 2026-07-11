{ self, ... }: {
  perSystem = { pkgs, ... }: {
    pkgsLib.mkAutostart = { name, command }: {
      source = "${
        pkgs.makeDesktopItem {
          name = "${name}-autostart";
          desktopName = "${name}-autostart";
          exec = command;
          noDisplay = true;
        }
      }/share/applications/${name}-autostart.desktop";
    };
  };

  flake = {
    overlays.mkAutostart = final: prev: {
      mkAutostart = self.pkgsLib.${prev.stdenv.hostPlatform.system}.mkAutostart;
    };
  };
}

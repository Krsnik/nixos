{ inputs, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.mkAutostart =
      pkgs:
      { name, command }:
      {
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
}

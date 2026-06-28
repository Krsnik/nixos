{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.fonts =
      { pkgs, ... }:
      {
        fonts.fontconfig.enable = true;

        home.packages = with pkgs; [
          nerd-fonts.fira-code
          noto-fonts-cjk-sans
        ];
      };
  };
}

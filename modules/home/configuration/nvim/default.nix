{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.nvim = {
      programs.neovim = {
        enable = true;

        defaultEditor = true;
        viAlias = true;
        vimAlias = true;
        vimdiffAlias = true;

        extraConfig = "set number relativenumber";
      };
    };
  };
}

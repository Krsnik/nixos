{ inputs, ... }:
{
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.nvim =
      { pkgs, ... }:
      {
        programs.neovim = {
          enable = true;

          defaultEditor = true;
          viAlias = true;
          vimAlias = true;
          vimdiffAlias = true;

          plugins =
            with pkgs.vimPlugins;
            [
              telescope-nvim # fuzzy finder
              tokyonight-nvim # theme
              undotree # undotree
              vim-fugitive # git integration
              nvim-treesitter # syntax highlighting

              # Autocomplete and LSP
              nvim-lspconfig
              nvim-cmp
              cmp-nvim-lsp
              luasnip
            ]
            ++ (with pkgs.vimPlugins.nvim-treesitter-parsers; [
              # Parsers for syntax highlighting
              nix
              zig
              python
              vim
              vimdoc
              markdown
              dockerfile
              yaml
              json
              toml
              lua
              c
              glsl
              bash
            ]);

          extraPackages = with pkgs; [ pyright ];
          extraLuaConfig =
            builtins.readFile ./keybinds.lua
            + builtins.readFile ./colors.lua
            + builtins.readFile ./undotree.lua
            + builtins.readFile ./fugitive.lua
            + builtins.readFile ./treesitter.lua
            + builtins.readFile ./telescope.lua
            + builtins.readFile ./cmp.lua
            + builtins.readFile ./lspconfig.lua;
          extraConfig = "set number relativenumber";
        };
      };
  };
}

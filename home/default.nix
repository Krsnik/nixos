{ config, pkgs, inputs, ... }:
{
  imports = [
    inputs.hyprland.homeManagerModules.default
    inputs.nur.nixosModules.nur
  ];

  home.stateVersion = "23.05";
  home.username = "kristian";
  home.homeDirectory = "/home/kristian";

  # For cursor not showing in hyprland with nvidia
  home.sessionVariables.WLR_NO_HARDWARE_CURSORS = "1";

  # Symlinks
  home.file = {
    ".wallpaper".source = ./wallpaper; # Wallpaper
    "Media".source = config.lib.file.mkOutOfStoreSymlink "/mnt/Media";
    "Documents".source = config.lib.file.mkOutOfStoreSymlink "/mnt/Documents";
  };

  # TODO: make this true by default and let the main nixos flake override it
  targets.genericLinux.enable = false; # Enable on non-nixos ditros

  # Keyboard Layout
  home.keyboard.layout = "at"; # NOTE: Set by Hyprland config

  # Programs (additional programs)
  home.packages = import ./packages.nix { pkgs = pkgs; };

  # Services
  services.copyq.enable = true;
  services.playerctld.enable = true; # for mpris waybar module

  # Programs
  programs = {
    home-manager.enable = true; # Allow home-manager to manage itself
    wofi.enable = true;
    mpv.enable = true;
    obs-studio.enable = true;
    zathura.enable = true;
    yt-dlp.enable = true;
    lf.enable = true;
    vscode.enable = true;
    bashmount.enable = true;

    bash        = import ./bash.nix        { enable = true; };
    #bash = { enable = true; shellAliases = { ".." = "cd .."; };};
    alacritty   = import ./alacritty.nix   { enable = true; };
    neovim      = import ./nvim            { enable = true; pkgs = pkgs; };
    firefox     = import ./firefox.nix     { enable = true; nur = config.nur; };
    waybar      = import ./waybar.nix      { enable = true; pkgs = pkgs; };
    git         = import ./git.nix         { enable = true; };
    thunderbird = import ./thunderbird.nix { enable = true; };
  };

  wayland.windowManager.hyprland = import ./hyprland.nix { enable = true; };
}

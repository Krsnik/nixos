{
  self,
  inputs,
  impermanence,
  spicetify,
  nix-index-database,
  doomemacsSource,
}:
{ pkgs, ... }:
let
  inherit (self.lib) getModulesInDir;
in
{
  home.username = "kristian";
  home.homeDirectory = "/home/kristian";

  # Keyboard Layout
  home.keyboard.layout = "at";
  xsession.numlock.enable = true;

  imports = (getModulesInDir { dir = ./.; }) ++ [
    {
      _module.args = {
        inherit doomemacsSource spicetify;
        wallpaper = inputs.wallpaper.packages.${pkgs.stdenv.hostPlatform.system}.default;
      };
    }
    impermanence.nixosModules.home-manager.impermanence
    spicetify.homeManagerModules.default
    nix-index-database.homeModules.nix-index
  ];

  # Programs
  programs = {
    home-manager.enable = true; # Allow home-manager to manage itself
    yt-dlp.enable = true;
  };

  xdg = {
    autostart.enable = true;

    mimeApps =
      let
        imageViewer = [ "org.gnome.Loupe.desktop" ];
        videoViewer = [ "mpv.desktop" ];
        documentViewer = [ "org.gnome.Evince.desktop" ];
        browser = [ "firefox.desktop" ];
        calendar = [
          "org.gnome.Calendar.desktop"
          "thunderbird.desktop"
        ];
        email = [ "thunderbird.desktop" ];
      in
      {
        enable = true;

        associations.added = {
          "x-scheme-handler/http" = browser;
          "x-scheme-handler/https" = browser;
          "x-scheme-handler/chrome" = browser;
          "text/html" = browser;
          "application/x-extension-htm" = browser;
          "application/x-extension-html" = browser;
          "application/x-extension-shtml" = browser;
          "application/xhtml+xml" = browser;
          "application/x-extension-xhtml" = browser;
          "application/x-extension-xht" = browser;
        };

        defaultApplications = {
          "image/png" = imageViewer;
          "image/jpeg" = imageViewer;
          "video/webm" = videoViewer;
          "application/pdf" = documentViewer;
          "x-scheme-handler/http" = browser;
          "x-scheme-handler/https" = browser;
          "x-scheme-handler/chrome" = browser;
          "text/html" = browser;
          "application/x-extension-htm" = browser;
          "application/x-extension-html" = browser;
          "application/x-extension-shtml" = browser;
          "application/xhtml+xml" = browser;
          "application/x-extension-xhtml" = browser;
          "application/x-extension-xht" = browser;
          "text/calendar" = calendar;
          "x-scheme-handler/mailto" = email;
        };
      };
  };
}

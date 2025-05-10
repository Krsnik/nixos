{ ... }:
{
  home.username = "kristian";
  home.homeDirectory = "/home/kristian";

  # Keyboard Layout
  home.keyboard.layout = "at";
  xsession.numlock.enable = true;

  imports = [
    ../modules

    ./bash.nix
    ./direnv.nix
    ./firefox.nix
    ./fonts.nix
    ./git.nix
    ./gnome.nix
    ./gpg.nix
    ./keepassxc.nix
    ./nvim
    ./obs-studio.nix
    ./packages.nix
    ./starship.nix
    ./spicetify.nix
    ./thunderbird.nix
    ./vscode.nix
    ./mpv.nix
    ./zed.nix
  ];

  # Programs
  programs = {
    home-manager.enable = true; # Allow home-manager to manage itself
    yt-dlp.enable = true;
  };

  xdg.mimeApps =
    let
      imageViewer = [ "org.gnome.Loupe.desktop" ];
      videoViewer = [ "mpv.desktop" ];
      documentViewer = [ "org.gnome.Evince.desktop" ];
      browser = [ "firefox.desktop" ];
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
      };
    };
}

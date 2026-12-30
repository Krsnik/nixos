{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.default = { osConfig, ... }: {
      home.username = "kristian";
      home.homeDirectory = "/home/kristian";

      # Convenience alias for rebuilding the system configuration
      home.shellAliases = {
        nrs = "sudo nixos-rebuild switch --flake path:/etc/nixos#${osConfig.networking.hostName}";
        nrb = "sudo nixos-rebuild boot --flake path:/etc/nixos#${osConfig.networking.hostName}";
      };

      # Keyboard Layout
      home.keyboard.layout = "at";
      xsession.numlock.enable = true;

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
            thunderbird = [ "thunderbird.desktop" ];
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
              # Everything Thunderbird asks to be the default for: email, newsgroups, feeds, calendar, its own links (OAuth logins).
              "message/rfc822" = thunderbird;
              "x-scheme-handler/mailto" = thunderbird;
              "x-scheme-handler/mid" = thunderbird;
              "x-scheme-handler/news" = thunderbird;
              "x-scheme-handler/snews" = thunderbird;
              "x-scheme-handler/nntp" = thunderbird;
              "x-scheme-handler/feed" = thunderbird;
              "application/rss+xml" = thunderbird;
              "text/calendar" = thunderbird;
              "x-scheme-handler/webcal" = thunderbird;
              "x-scheme-handler/webcals" = thunderbird;
              "x-scheme-handler/net.thunderbird" = thunderbird;
            };
          };
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        files = [
          ".config/monitors.xml"
        ];
        directories = [
          "Documents"
          "Downloads"
          "Code"
          "Music"
          "Pictures"
          "Videos"
          "Games"

          # Audio Settings #
          ".local/state/wireplumber"
        ];
      };
    };
  };
}

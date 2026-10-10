{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.gnome = { lib, pkgs, ... }: {
      home.packages = with pkgs.gnomeExtensions; [
        quick-settings-audio-panel
        tray-icons-reloaded
        pano
        task-widget
      ];

      dconf.settings = {
        # Use `dconf watch /` to track stateful changes you are doing, then set them here.
        "org/gnome/shell" = {
          disable-user-extensions = false;
          enabled-extensions = [
            "quick-settings-audio-panel@rayzeq.github.io"
            "places-menu@gnome-shell-extensions.gcampax.github.com"
            "launch-new-instance@gnome-shell-extensions.gcampax.github.com"
            "trayIconsReloaded@selfmade.pl"
            "pano@elhan.io"
            "task-widget@juozasmiskinis.gitlab.io"
          ];
        };

        "org/gnome/desktop/input-sources".sources = with lib.hm.gvariant; [
          (mkTuple [
            "xkb"
            "at+nodeadkeys"
          ])
          (mkTuple [
            "ibus"
            "mozc-jp"
          ])
        ];

        "org/gnome/desktop/interface" = {
          color-scheme = "prefer-dark";
          gtk-theme = "Adwaita-dark";
        };

        "org/gnome/desktop/background" =
          let
            width = 3840;
            height = 2160;
            wallpaper = inputs.wallpaper.packages.${pkgs.stdenv.hostPlatform.system}.default;
          in
          {
            picture-uri = "file://${
              wallpaper.override {
                preset = "nord-snow-aurora";
                inherit width height;
              }
            }/share/wallpapers/nixos-wallpaper.png";

            picture-uri-dark = "file://${
              wallpaper.override {
                preset = "nord-night-aurora";
                inherit width height;
              }
            }/share/wallpapers/nixos-wallpaper.png";
          };

        "org/gnome/desktop/wm/keybindings" = {
          switch-to-workspace-left = [ "<Alt>1" ];
          switch-to-workspace-right = [ "<Alt>2" ];
          move-to-workspace-left = [ "<Shift><Alt>1" ];
          move-to-workspace-right = [ "<Shift><Alt>2" ];
        };

        "org/gnome/settings-daemon/plugins/media-keys" = {
          mic-mute = [ "<Shift>AudioMute" ];
        };

        "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0" = {
          binding = "<Shift><Alt>a";
          command = "kgx";
          name = "Console";
        };

        "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1" = {
          binding = "<Shift><Alt>f";
          command = "nautilus";
          name = "File Manager";
        };

        "org/gnome/settings-daemon/plugins/media-keys" = {
          custom-keybindings = [
            "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/"
            "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1/"
            "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom2/"
          ];
        };

        "org/gnome/mutter" = {
          edge-tiling = true;
          dynamic-workspaces = true;
          workspaces-only-on-primary = true;
        };

        "org/gnome/Console" = {
          theme = "auto";
        };

        "org/gnome/simple-scan" = {
          text-dpi = 300;
        };

        "org/gnome/shell/extensions/pano" = {
          play-audio-on-copy = false;
          # This solves the stuttering issue for me.
          # https://github.com/oae/gnome-shell-pano/issues/79
          send-notification-on-copy = false;
        };

        "org/gnome/nautilus/preferences" = {
          show-image-thumbnails = "always";
        };

        "org/gnome/shell/extensions/task-widget" = {
          last-active = "merge";
        };

        "org/gnome/desktop/peripherals/mouse" = {
          accel-profile = "flat";
        };
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          {
            directory = ".local/share/keyrings";
            mode = "0700";
          }
          ".config/dconf"
          ".config/gtk-3.0" # Nautilus bookmarks
          ".config/gtk-4.0"
          ".config/goa-1.0" # Gnome Online Accounts
          ".config/evolution" # WebDAV data
          ".cache/evolution" # WebDAV data
        ];
      };
    };
  };
}

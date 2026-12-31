{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.gnome =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        home.packages = with pkgs.gnomeExtensions; [
          quick-settings-audio-panel
          tray-icons-reloaded
          clipboard-indicator
          tailscale-qs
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
              "clipboard-indicator@tudmotu.com"
              "tailscale-gnome-qs@tailscale-qs.github.io"
            ];

            # The dock in the overview; `or false` because the logseq option only exists with homeModules.logseq.
            favorite-apps =
              lib.optional config.programs.thunderbird.enable "thunderbird.desktop"
              ++ lib.optional (config.programs.logseq.enable or false) "logseq.desktop";
          };

          # Idle suspend on AC; the power button hibernates.
          "org/gnome/settings-daemon/plugins/power" = {
            sleep-inactive-ac-type = lib.mkDefault "suspend";
            power-button-action = lib.mkDefault "hibernate";
          };

          "org/gnome/settings-daemon/plugins/housekeeping" = {
            donation-reminder-enabled = false;
          };

          # GNOME only shows the mic slider while an app is recording.
          "org/gnome/shell/extensions/quick-settings-audio-panel" = {
            always-show-input-volume-slider = true;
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
            mic-mute = [ "<Shift>AudioMute" ];
            # Every custom-keybindings/* entry defined above.
            custom-keybindings = map (path: "/${path}/") (
              lib.filter (lib.hasPrefix "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/") (
                lib.attrNames config.dconf.settings
              )
            );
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

          "org/gnome/nautilus/preferences" = {
            show-image-thumbnails = "always";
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

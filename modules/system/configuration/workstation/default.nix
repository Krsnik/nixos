{ inputs, self, ... }: {
  flake = {
    nixosModules.common = { config, pkgs, ... }: {
      boot.loader = {
        efi.canTouchEfiVariables = true;

        systemd-boot = {
          enable = true;

          # Limit the number of generations nixos should keep
          configurationLimit = 100;
        };
      };

      networking = {
        hostName = "nixos"; # Define your hostname.

        # Enable networking
        networkmanager.enable = true;
        # wireless.enable = true;  # Enables wireless support via wpa_supplicant.

        firewall.enable = true;
        firewall.allowPing = false;
      };

      # Allow Flakes
      nix = {
        settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];

          # Reduce the space nix takes
          auto-optimise-store = true;
        };

        # automatic garbage collection
        gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than 30d";
        };
      };

      # Set your time zone.
      time.timeZone = "Europe/Vienna";

      # Select internationalisation properties.
      i18n.defaultLocale = "en_US.UTF-8";

      i18n.extraLocaleSettings = {
        LC_ADDRESS = "de_AT.UTF-8";
        LC_IDENTIFICATION = "de_AT.UTF-8";
        LC_MEASUREMENT = "de_AT.UTF-8";
        LC_MONETARY = "de_AT.UTF-8";
        LC_NAME = "de_AT.UTF-8";
        LC_NUMERIC = "de_AT.UTF-8";
        LC_PAPER = "de_AT.UTF-8";
        LC_TELEPHONE = "de_AT.UTF-8";
        LC_TIME = "de_AT.UTF-8";
      };

      # https://nixos.wiki/wiki/Fcitx5
      i18n.inputMethod = {
        enable = true;

        type = "fcitx5";
        fcitx5 = {
          waylandFrontend = true;

          addons = with pkgs; [
            fcitx5-gtk
            fcitx5-mozc # japanese
          ];

          # /etc/xdg/fcitx5/profile #
          settings.inputMethod = {
            "Groups/0" = {
              Name = "Default";
              "Default Layout" = "at";
              "DefaultIM" = "mozc";
            };
            "Groups/0/Items/0" = {
              Name = "keyboard-at";
              Layout = "";
            };
            "Groups/0/Items/1" = {
              Name = "mozc";
              Layout = "";
            };
            "GroupOrder" = {
              "0" = "Default";
            };
          };
        };
      };

      # Configure console keyboard layout
      console.keyMap = "de";

      # Configure keymap in X11
      services.xserver.xkb = {
        layout = "at";
        variant = "nodeadkeys";
      };

      # Define a user account. Don't forget to set a password with `passwd`.
      users.users."kristian" = {
        isNormalUser = true;
        description = "Kristian";
        hashedPasswordFile = config.sops.secrets."users/kristian/hashed-password".path;
        extraGroups = [
          "networkmanager"
          "wheel"
        ];
        packages = [ pkgs.home-manager ];
      };

      # Enable automatic login for the user.
      services.getty.autologinUser = "kristian";
    };

    nixosModules.secrets = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        secrets."users/kristian/hashed-password" = {
          sopsFile = "${self}/secrets/workstation.sops.yaml";
        };
      };
    };
  };
}

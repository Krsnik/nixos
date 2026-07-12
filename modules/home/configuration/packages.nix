{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.packages = { pkgs, ... }: {
      imports = [
        self.homeModules.unfree
      ];

      allowedUnfreePackageNames = [
        "github-copilot-cli"
        "davinci-resolve"
        "steam" # Lutris
        "steam-unwrapped" # Lutris
        "osu-lazer-bin"
      ];

      home.packages = with pkgs; [
        ############################
        # Basic command-line utils #
        ############################
        magic-wormhole

        ###############
        # Programming #
        ###############
        github-copilot-cli

        ############################
        # Office-type Applications #
        ############################
        xournalpp
        rnote
        onlyoffice-desktopeditors
        gnome-decoder

        #################
        # Communication #
        #################
        vesktop
        telegram-desktop
        signal-desktop
        element-desktop
        deltachat-desktop

        #####################
        # Creative Software #
        #####################
        gimp
        kdePackages.kdenlive
        davinci-resolve

        ###############
        # Audio/Music #
        ###############
        easyeffects

        #########
        # Games #
        #########
        lutris
        osu-lazer-bin
        # rhythia # TODO

        ############################
        # Android (Flash Firmware) #
        ############################
        chromium

        ########
        # Misc #
        ########
        nix-output-monitor
        tor-browser
        rustdesk-flutter
        wireshark
        mullvad-vpn
        anki

        ########
        # Work #
        #########
        # citrix_workspace # TODO: marked as broken
      ];
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          # Mullvad VPN #
          ".config/Mullvad VPN"

          # Lustris #
          ".local/share/lutris"

          # osu! #
          ".local/share/osu"

          # RustDesk #
          ".config/rustdesk"

          # DaVinci Resolve #
          ".local/share/DaVinciResolve"
          ".cache/DaVinci_Resolve_Welcome"

          # Communication #
          ".config/vesktop"
          ".local/share/TelegramDesktop"
          ".config/Signal"
          ".config/Element"
          ".config/DeltaChat"

          # GitHub Copilot CLI #
          ".copilot"

          # Anki #
          ".local/share/Anki2"
        ];
      };
    };
  };
}

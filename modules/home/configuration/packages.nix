{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.packages = { pkgs, ... }: {
      imports = [
        self.homeModules.unfree
      ];

      allowedUnfreePackages = [
        pkgs.github-copilot-cli
        pkgs.davinci-resolve
      ];

      home.packages = with pkgs; [
        ############################
        # Basic command-line utils #
        ############################
        magic-wormhole

        ################
        # Organisation #
        ################
        planify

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
  };
}

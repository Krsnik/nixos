{ pkgs, ... }:
{
  home.packages = with pkgs; [
    ############################
    # Basic command-line utils #
    ############################
    magic-wormhole

    ################
    # Organisation #
    ################
    unstable.planify

    ###############
    # Programming #
    ###############
    unstable.github-copilot-cli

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
    unstable.deltachat-desktop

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
    rhythia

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
}

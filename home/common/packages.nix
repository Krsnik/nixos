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

    ############################
    # Office-type Applications #
    ############################
    xournalpp
    rnote
    onlyoffice-bin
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
    libsForQt5.kdenlive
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

    ############################
    # Android (Flash Firmware) #
    ############################
    chromium

    ########
    # Misc #
    ########
    nix-output-monitor
    tor-browser-bundle-bin
    rustdesk-flutter
    wireshark
    mullvad-vpn
    anki

    ########
    # Work #
    #########
    citrix_workspace
  ];
}

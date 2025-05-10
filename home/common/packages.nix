{ pkgs, ... }:
{
  home.packages = with pkgs; [
    ############################
    # Basic command-line utils #
    ############################
    magic-wormhole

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
    unstable.vesktop
    telegram-desktop
    signal-desktop
    element-desktop
    deltachat-desktop

    #####################
    # Creative Software #
    #####################
    gimp
    libsForQt5.kdenlive
    starc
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
    tor-browser-bundle-bin
    rustdesk-flutter
    wireshark
    mullvad-vpn

    ########
    # Work #
    #########
    citrix_workspace
  ];
}

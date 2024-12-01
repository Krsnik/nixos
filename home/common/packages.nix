{pkgs, ...}: {
  home.packages = with pkgs; [
    ############################
    # Basic command-line utils #
    ############################
    magic-wormhole

    ############################
    # Office-type Applications #
    ############################
    keepassxc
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

    ###############
    # Audio/Music #
    ###############
    easyeffects

    #########
    # Games #
    #########
    unstable.lutris
    unstable.osu-lazer-bin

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

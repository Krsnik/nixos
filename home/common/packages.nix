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
    webcord
    # vesktop
    telegram-desktop
    signal-desktop
    element-desktop
    deltachat-desktop

    #####################
    # Creative software #
    #####################
    gimp
    libsForQt5.kdenlive

    ###############
    # Audio/Music #
    ###############
    easyeffects

    ########
    # Misc #
    ########
    tor-browser-bundle-bin
    rustdesk
    wireshark
    mullvad-vpn
  ];
}

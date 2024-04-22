{pkgs, ...}: {
  home.packages = with pkgs; [
    # Basic utils
    unzip
    magic-wormhole

    # Important graphical applications
    keepassxc
    logseq
    xournalpp
    libreoffice
    onlyoffice-bin
    komikku

    # For windows applications
    bottles

    # Games
    lutris
    osu-lazer
    r2modman
    prismlauncher

    # Communication
    webcord
    # Does not save login information.
    # Don't know the location where it should be saved to.
    # unstable.discord-screenaudio
    telegram-desktop
    signal-desktop
    element-desktop

    # Creative software
    gimp
    inkscape
    davinci-resolve
    libsForQt5.kdenlive

    ardour # DAW
    zrythm
    # plugins
    sfizz
    swh_lv2
    zynaddsubfx
    caps
    cmt
    distrho
    surge
    calf
    dexed
    odin2
    ninjas2
    linuxsampler

    yabridge
    yabridgectl

    geonkick # for drums

    # Misc
    gnome-decoder
    tor-browser-bundle-bin
    obsidian
    easyeffects

    starc
    scanned-image-extractor

    rustdesk
    wireshark
    mullvad-vpn

    # Entertainment
    hypnotix

    # VPN client for university
    (
      pkgs.writeScriptBin "univpn"
      ''
        read -p "Username: " username
        read -s -p "Password: " password

        # newline
        echo ""

        read -p "OTP: " otp

        sudo ${pkgs.gof5}/bin/gof5 --server "vpn.univie.ac.at" --username "$username@$otp" --password "$password"
      ''
    )
  ];
}

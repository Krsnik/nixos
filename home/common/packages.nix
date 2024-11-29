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
    (
      citrix_workspace.overrideAttrs {
        src = fetchurl {
          url = "https://downloads.citrix.com/22629/linuxx64-24.2.0.65.tar.gz?__gda__=exp=1732886232~acl=/*~hmac=8b3607ef4c304db310f0dd47b8e88ac1ec3f1bd2042624d37d5fa89d7ee8e877";
          hash = "sha256-6utdO9B51OXJcH2mf196Jct2XhnDbQGGEpBlXb8qruQ=";
          name = "linuxx64-24.2.0.65.tar.gz";
        };
      }
    )
  ];
}

{pkgs, ...}: {
  hardware.pulseaudio = {
    enable = true;
    # For extra codecs
    package = pkgs.pulseaudioFull;
    # Does not currently work
    # extraConfig = ''
    #   load-module module-switch-on-connect
    # '';
  };

  hardware.bluetooth.settings = {
    General = {
      Enable = "Source,Sink,Media,Socket";
    };
  };
}

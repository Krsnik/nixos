{
  flake = {
    nixosModules.audio = { pkgs, ... }: {
      security.rtkit.enable = true;
      services.pipewire = {
        enable = true;

        pulse.enable = true;
        alsa = {
          enable = true;
          support32Bit = true;
        };
      };

      # JACK apps run via `pw-jack <app>`; jack.enable is deprecated (global LD_LIBRARY_PATH impurity).
      environment.systemPackages = [ pkgs.pipewire.jack ];

      # Desktop environments seems to enable pulseaudio by default, so we need to explicitly disable it.
      services.pulseaudio.enable = false;
    };
  };
}

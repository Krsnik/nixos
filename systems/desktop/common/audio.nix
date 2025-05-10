{ ... }:
{
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;

    pulse.enable = true;
    jack.enable = true;
    alsa = {
      enable = true;
      support32Bit = true;
    };
  };

  # Desktop environments seems to enable pulseaudio by default, so we need to explicitly disable it.
  hardware.pulseaudio.enable = false;
}

{...}: {
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # Desktop environments seems to enable pulseaudio by default, so we need to explicitly disable it.
  hardware.pulseaudio.enable = false;
}

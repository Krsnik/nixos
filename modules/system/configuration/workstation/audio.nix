{ self, ... }: {
  flake = {
    nixosModules.audio = { pkgs, ... }: {
      nixpkgs.overlays = [ self.overlays.unstable ];

      # BlueZ 5.86 connects A2DP source before sink, so two-way headsets (e.g. Bose QC) get no output after the phone takes over; fixed in 5.87 (bluez/bluez#1898).
      # TODO: Drop once stable nixpkgs has >= 5.87.
      hardware.bluetooth.package = pkgs.unstable.bluez;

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
      services.pulseaudio.enable = false;
    };
  };
}

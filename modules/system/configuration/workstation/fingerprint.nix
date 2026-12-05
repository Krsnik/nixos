{ inputs, ... }: {
  flake = {
    nixosModules.fingerprint = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      services.fprintd.enable = true; # use `fprintd-enroll` to add a fingerprint

      preservation.preserveAt."/persist".directories = [ "/var/lib/fprint" ];
    };
  };
}

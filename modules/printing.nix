{pkgs, ...}: {
  config = {
    # Printing
    # https://nixos.wiki/wiki/Printing
    services.printing.enable = true;
    services.avahi.enable = true;
    services.avahi.nssmdns = true;
    # for a WiFi printer
    services.avahi.openFirewall = true;

    # Scanning
    # https://nixos.wiki/wiki/Scanners
    hardware.sane.enable = true;
    users.users.kristian.extraGroups = ["scanner" "lp"];
    hardware.sane.extraBackends = [pkgs.sane-airscan];
  };
}

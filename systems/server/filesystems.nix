{
  # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
  networking.dhcpcd.wait = "ipv4";

  fileSystems = {
    "/mnt/configs/jellyfin" = {
      device = "10.0.0.101:/mnt/RHEA/configs/jellyfin";
      fsType = "nfs";
    };
    "/mnt/media/Anime" = {
      device = "10.0.0.101:/mnt/TITAN/Media/Anime";
      fsType = "nfs";
    };
    "/mnt/media/Movies" = {
      device = "10.0.0.101:/mnt/TITAN/Media/Movies";
      fsType = "nfs";
    };
    "/mnt/media/Music" = {
      device = "10.0.0.101:/mnt/TITAN/Media/Music";
      fsType = "nfs";
    };
    "/mnt/media/Shows" = {
      device = "10.0.0.101:/mnt/TITAN/Media/Shows";
      fsType = "nfs";
    };
    "/mnt/media/YouTube" = {
      device = "10.0.0.101:/mnt/TITAN/Media/YouTube";
      fsType = "nfs";
    };
  };
}

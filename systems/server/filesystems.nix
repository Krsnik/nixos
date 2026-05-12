{
  # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
  networking.dhcpcd.wait = "ipv4";

  fileSystems = {
    # Jellyfin #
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

    # Forgejo #
    # "/mnt/configs/forgejo" = {
    #   device = "10.0.0.101:/mnt/TITAN/configs/forgejo";
    #   fsType = "nfs";
    # };
    # "/mnt/home/git" = {
    #   device = "10.0.0.101:/mnt/TITAN/home/git";
    #   fsType = "nfs";
    # };

    # Woodpecker #
    "/mnt/configs/woodpecker-server" = {
      device = "10.0.0.101:/mnt/TITAN/configs/woodpecker-server";
      fsType = "nfs";
    };
    "/mnt/configs/woodpecker-agent" = {
      device = "10.0.0.101:/mnt/TITAN/configs/woodpecker-agent";
      fsType = "nfs";
    };
  };
}

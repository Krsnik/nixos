{
  # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
  networking.dhcpcd.wait = "ipv4";

  fileSystems = {
    "/mnt/services/jellyfin" = {
      device = "/dev/disk/by-uuid/3155dddc-dd0e-4a4d-97cc-9478c66e9e53";
      fsType = "ext4";
      options = [ "nofail" ];
    };

    # Jellyfin #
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

    # Anki Sync Server #
    "/mnt/services/anki-sync-server" = {
      device = "/dev/disk/by-uuid/44b64997-1ddc-41a7-addd-dde89f0b85a1";
      fsType = "ext4";
      options = [ "nofail" ];
    };
    #   # Forgejo #
    #   # "/mnt/configs/forgejo" = {
    #   #   device = "10.0.0.101:/mnt/TITAN/configs/forgejo";
    #   #   fsType = "nfs";
    #   # };
    #   # "/mnt/home/git" = {
    #   #   device = "10.0.0.101:/mnt/TITAN/home/git";
    #   #   fsType = "nfs";
    #   # };

    #   # Woodpecker #
    #   "/mnt/configs/woodpecker-server" = {
    #     device = "10.0.0.101:/mnt/TITAN/configs/woodpecker-server";
    #     fsType = "nfs";
    #   };
    #   "/mnt/configs/woodpecker-agent" = {
    #     device = "10.0.0.101:/mnt/TITAN/configs/woodpecker-agent";
    #     fsType = "nfs";
    #   };
  };
}

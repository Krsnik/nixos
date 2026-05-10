{
  imports = [
    (import ./jellyfin.nix {
      animePath = "/mnt/media/Anime";
      moviesPath = "/mnt/media/Movies";
      musicPath = "/mnt/media/Music";
      showsPath = "/mnt/media/Shows";
      youtubePath = "/mnt/media/YouTube";
      configPath = "/mnt/configs/jellyfin";
    })
  ];
}

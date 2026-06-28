{
  flake = {
    overlays.obs-studio-with-cuda = final: prev: {
      obs-studio = prev.obs-studio.override { cudaSupport = true; };
    };
  };
}

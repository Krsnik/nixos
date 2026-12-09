{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.pc = {
      nixpkgs.overlays = [
        self.overlays.obs-studio-with-cuda
      ];

      programs.obs-studio.autostartReplayBuffer = true;
    };
  };
}

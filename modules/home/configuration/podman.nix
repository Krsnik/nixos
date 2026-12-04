{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.podman =
      { config, lib, ... }:
      {
        services.podman.enable = true;

        # Podman never deletes images by itself. Only dangling ones here: pulled images are kept for development.
        systemd.user = {
          services.podman-prune = {
            Unit.Description = "Prune dangling podman images";
            Service = {
              Type = "oneshot";
              ExecStart = "${lib.getExe config.services.podman.package} image prune --force";
            };
          };
          timers.podman-prune = {
            Unit.Description = "Prune dangling podman images weekly";
            Timer = {
              OnCalendar = "weekly";
              Persistent = true;
            };
            Install.WantedBy = [ "timers.target" ];
          };
        };
      };
  };
}

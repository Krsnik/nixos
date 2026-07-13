{ inputs, ... }: {
  flake = {
    nixosModules.outage-detector = {
      imports = [
        inputs.outage-detector.nixosModules.default
      ];

      outage-detector = {
        # TODO: enable and fix evaluation error
        enable = false;

        timer = 15;

        settings = {
          logFile = "/home/kristian/outage-detector.log";
          host = "1.1.1.1";
          timeout = 2;
        };
      };
    };
  };
}

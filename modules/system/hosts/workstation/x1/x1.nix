{
  flake = {
    # The x1's own settings; its hardware comes from its facter report (facter/x1.json).
    nixosModules.x1 = { config, ... }: {
      # NetworkManager and tailscale configure the interfaces at runtime, so the topology can't extract them.
      topology.self = {
        interfaces.wlp0s20f3.physicalConnections = [ (config.lib.topology.mkConnection "gateway" "Wi-Fi") ];
      };

      boot.loader = {
        efi.canTouchEfiVariables = true;

        limine = {
          enable = true;
          maxGenerations = 100;
        };
      };
    };
  };
}

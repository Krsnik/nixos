{ self, ... }: {
  flake = {
    # What the CPU and the GPU draw, for the Energy dashboard; nothing else of the PC is monitored.
    # Scraped over the tailnet, where its address is fixed (the policy in vpn-server.nix allows it).
    nixosModules.pc-power =
      { config, pkgs, ... }:
      let
        inherit (config.services.prometheus) exporters;
      in
      {
        imports = [ self.nixosModules.monitored ];

        monitoring = {
          address = self.inventory.pc.tailnetIp;
          serverAddress = self.inventory.monitoring.tailnetIp;
          mayBeOff = true;
          scrape = {
            rapl.port = exporters.node.port;
            nvidia-gpu.port = exporters.nvidia-gpu.port;
          };
        };

        services.prometheus.exporters = {
          nvidia-gpu.enable = true;
          node = {
            enable = true;
            enabledCollectors = [ "rapl" ];
            extraFlags = [ "--collector.disable-defaults" ];
          };
        };

        # The CPU's energy counters, for AMD too. Only root may read them, as they can leak secrets to other processes.
        boot.kernelModules = [ "intel_rapl_msr" ];
        systemd.services.prometheus-node-exporter.serviceConfig.ExecStartPre =
          "+${pkgs.writeShellScript "rapl-access" ''
            chgrp ${exporters.node.group} /sys/class/powercap/intel-rapl:*/energy_uj
            chmod g+r /sys/class/powercap/intel-rapl:*/energy_uj
          ''}";
      };
  };
}

{
  flake = {
    # Ports open to one source address only, e.g. a service only homebase's reverse proxy talks to:
    # the rest of the LAN, the tailnet and the CI VM can't reach it directly (and can't fake their address with proxy headers there).
    nixosModules.firewall-from =
      { config, lib, ... }:
      let
        cfg = config.networking.firewall.allowedTCPPortsFrom;
      in
      {
        key = "firewall-from";

        options.networking.firewall.allowedTCPPortsFrom = lib.mkOption {
          type = with lib.types; attrsOf (listOf port);
          default = { };
          example = {
            "10.0.0.100" = [ 8080 ];
          };
          description = "TCP ports open only to one IPv4 source address, by address. IPv6 stays closed.";
        };

        config = lib.mkIf (cfg != { }) {
          assertions = [
            {
              assertion = !config.networking.nftables.enable;
              message = "firewall-from: allowedTCPPortsFrom writes iptables rules, but the nftables firewall is enabled.";
            }
          ];

          # -I: ahead of the chain's final refuse rule. The chain is rebuilt on every firewall start, so no cleanup.
          networking.firewall.extraCommands = lib.concatStrings (
            lib.mapAttrsToList (
              address: ports:
              lib.concatMapStrings (port: ''
                iptables -I nixos-fw -p tcp -s ${address} --dport ${toString port} -j nixos-fw-accept
              '') ports
            ) cfg
          );
        };
      };
  };
}

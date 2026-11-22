{ inputs, self, ... }:
{
  flake = {
    nixosModules.homebase = { config, ... }: {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      networking.hostName = "homebase";

      # Used by dns.sync and the reverse proxy's DNS-01 certificate.
      sops = {
        useSystemdActivation = true;
        secrets.cloudflare-api-key.sopsFile = self.lib.rootPath "secrets/homebase.sops.yaml";
      };

      # Syncs the DNS records of all hosts to Cloudflare, see docs/dns.md. Only plans until `apply` is on.
      dns.sync = {
        apply = true;
        zones = [
          "krsnik.at"
          "krezzlu.com"
        ];
        tokenFile = config.sops.secrets.cloudflare-api-key.path;
      };

      # The front door for every krsnik.at service.
      reverse-proxy = {
        domains = [ "krsnik.at" ];
        address = self.inventory.homebase.ip;
        inherit (self.inventory) privateSubnets;
        cloudflareTokenFile = config.sops.secrets.cloudflare-api-key.path;
      };
    };
  };
}

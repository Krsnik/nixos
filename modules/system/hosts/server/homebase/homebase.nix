{
  flake = {
    nixosModules.homebase = { config, ... }: {
      networking.hostName = "homebase";

      # Syncs the DNS records of all hosts to Cloudflare, see docs/dns.md. Only plans until `apply` is on.
      dns.sync = {
        apply = true;
        zones = [
          "krsnik.at"
          "krezzlu.com"
        ];
        tokenFile = config.sops.secrets.cloudflare-api-key.path;
      };
    };
  };
}

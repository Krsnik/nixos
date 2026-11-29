{
  flake = {
    inventory = {
      vps = {
        ip = "46.226.105.234";
      };

      gateway = {
        ip = "10.0.0.1";
      };
      nas = {
        ip = "10.0.0.101";
      };

      homebase = {
        ip = "10.0.0.100";
        # Behind the home connection, so its public IPv4 is the dynamic one (dns: dynamic A values).
        site = "home";
      };
      hypervisor = {
        ip = "10.0.0.113";
        site = "home";
      };
      hypervisor-gpu = {
        ip = "10.0.0.177";
        site = "home";
      };

      anki-sync-server = {
        ip = "10.0.0.163";
      };
      passbolt = {
        ip = "10.0.0.164";
      };
      logseq = {
        ip = "10.0.0.165";
      };
      keycloak = {
        ip = "10.0.0.166";
      };
      forgejo = {
        ip = "10.0.0.167";
      };
      woodpecker-server = {
        ip = "10.0.0.168";
      };
      woodpecker-agents = {
        ip = "10.0.0.169";
      };
      attic = {
        ip = "10.0.0.170";
      };

      privateSubnets = [
        "10.0.0.0/8"
        "100.64.0.0/10"
      ];
    };
  };
}

{
  flake = {
    inventory = {
      vps = {
        ip = "46.226.105.234";
        nixos = true;
      };

      gateway = {
        ip = "10.0.0.1";
        nixos = false;
      };
      nas = {
        ip = "10.0.0.101";
        nixos = false;
      };

      homebase = {
        ip = "10.0.0.100";
        # Behind the home connection, so its public IPv4 is the dynamic one (dns: dynamic A values).
        site = "home";
        nixos = true;
      };
      hypervisor = {
        ip = "10.0.0.113";
        site = "home";
        nixos = true;
      };
      hypervisor-gpu = {
        ip = "10.0.0.177";
        site = "home";
        nixos = true;
      };

      anki-sync-server = {
        ip = "10.0.0.163";
        nixos = true;
      };
      passbolt = {
        ip = "10.0.0.164";
        nixos = true;
      };
      logseq = {
        ip = "10.0.0.165";
        nixos = true;
      };
      keycloak = {
        ip = "10.0.0.166";
        nixos = true;
      };
      forgejo = {
        ip = "10.0.0.167";
        nixos = true;
      };
      woodpecker-server = {
        ip = "10.0.0.168";
        nixos = true;
      };
      woodpecker-agents = {
        ip = "10.0.0.169";
        nixos = true;
      };
      attic = {
        ip = "10.0.0.170";
        nixos = true;
      };

      privateSubnets = [
        "10.0.0.0/8"
        "100.64.0.0/10"
      ];
    };
  };
}

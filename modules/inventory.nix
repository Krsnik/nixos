{
  flake = {
    # stateVersion: the NixOS release a machine's state (data dirs, database majors, ...) was created with;
    # set as `system.stateVersion` for hosts (nixosConfigurations.nix) and microvms (microvm-services.nix).
    # Never follow the running release: on 26.11 that moved PostgreSQL 17 -> 18 under attic, forgejo and keycloak.
    # homeStateVersion: the Home Manager release a workstation's home was created with; set as `home.stateVersion`
    # mac: the microvms' NIC (microvm-services.nix); the router's static DHCP lease maps it to ip.
    # syncthingId: the machine's Syncthing device ID (syncthing-mesh).
    # tailnetIp: the address headscale gave the machine, where only the tailnet reaches it (monitoring of the vps).
    # sshUser: who ssh logs in as (just remote), when not admin.
    # hardware: the machine's model, as its maker names it; the topology shows it (topology.nix).
    # sshHostKey: the machine's public ssh host key, pinned by the workstations (known-hosts) and the backup VM (backup-source).
    # Check a new one against the machine's age key in .sops.yaml: `echo '<key>' | ssh-to-age`.
    inventory = {
      # Fixed IDs: the microvms' roots are wiped on every restart, so these keep the owners of their persistent state stable.
      # The media apps that write to the NAS have the same UIDs there (docs/services/media.md).
      ids = {
        # TrueNAS' `apps` group, which already owns the existing media.
        media.gid = 568;
        qbittorrent.uid = 3001;
        radarr.uid = 3002;
        sonarr.uid = 3003;
        prowlarr.uid = 3004;
        cleanuparr.uid = 3005;
        # The backups keep owners as numbers (backup-source), so a restore onto a new machine needs the same IDs there.
        # NixOS fixes most service users' IDs itself (postgres, rspamd; the mailserver's virtualMail is 5000), not radicale's.
        # These are the IDs the vps allocated, so nothing on it changes owner.
        radicale = {
          uid = 992;
          gid = 991;
        };
      };
      # Shared data, mounted with shared-volumes like a docker volume: consumers name the volume, not the server.
      volumes = {
        # The media dataset: the hand-curated parts (Music, ...).
        media = {
          node = "nas";
          export = "/mnt/TITAN/Media";
        };
        # The part of it the media apps manage: the downloads and the library they import them into.
        # One folder of one dataset, so imports can hardlink, and the apps see nothing else of it.
        managed = {
          node = "nas";
          export = "/mnt/TITAN/Media/Managed";
        };
        # Backups, one dataset per source (backups/<host>), each exported on its own: a consumer mounts the subPath of its source.
        backups = {
          node = "nas";
          export = "/mnt/TITAN/backups";
        };
      };
      authorizedKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
      ];
      privateSubnets = [
        "10.0.0.0/8"
        "100.64.0.0/10"
      ];
      gateway = {
        hardware = "GL.iNet Flint 2 (GL-MT6000)";
        ip = "10.0.0.1";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO6VyaiRynS+kfuiqL7kyAxlQ8CPcJUHPCusyFSsYxAS";
        sshUser = "root";
      };
      phone = {
        hardware = "Google Pixel 6a";
        syncthingId = "OX4266A-MQMAWIC-YPI5XBP-CAQVRWM-ZLYNXZZ-GWLITUB-XMPZVLH-EHSOFQB";
      };
      phone-mother = {
        syncthingId = "37HUK4A-3EITEDK-2QL5ITV-5UFD2N5-VNG3PJX-XJGLAUZ-JFHP4N2-QZFEQAP";
      };
      nas = {
        ip = "10.0.0.101";
        # TrueNAS' NVMe-oF base NQN: each target (a zvol) is `<nvmeofNqn>:<zvol>` (sandbox volumes).
        nvmeofNqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOXx5AGjXWhWhumjwUnwvkYjDtLZ8w12o02WTSJCaF3V";
      };
      vps = {
        hardware = "Gandi Cloud VPS";
        ip = "46.226.105.234";
        tailnetIp = "100.64.0.6";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILSAPuaD/5CdogaUUqAggkazNT5dzPqDpyMpOBh9qG8n";
        stateVersion = "24.05";
      };
      pc = {
        syncthingId = "GTKFGDU-Y3XMBLL-XSLMJDN-HJI47F6-LSU5FU2-CRVE3GY-RBCQOWW-H2YYKQE";
        stateVersion = "24.11";
        homeStateVersion = "26.05";
      };
      x1 = {
        hardware = "Lenovo ThinkPad X1 Carbon 7th Gen";
        syncthingId = "FNRY3HZ-UZKLFX3-7ZX3LVL-ZAYCET6-MPSNBGZ-22HABOX-5PZYL3V-IFSHLAN";
        stateVersion = "23.11";
        homeStateVersion = "26.05";
      };
      c13 = {
        hardware = "Lenovo ThinkPad C13 Yoga Gen 1 Chromebook";
        syncthingId = "ELQOE4F-MJ7C4FY-466A3TY-KZP5IJO-UL2EPYR-S72PETA-FEHA3M6-4ENK7A3";
        stateVersion = "24.05";
        homeStateVersion = "26.05";
      };
      t490 = {
        hardware = "Lenovo ThinkPad T490";
        syncthingId = "TQ2PNWG-QPYGDQX-UCLMN3G-N2FZ7L2-XX4CMBZ-W5JSXOI-NYWRBVH-KZVIEAO";
        stateVersion = "25.05";
        homeStateVersion = "26.05";
      };
      homebase = {
        ip = "10.0.0.100";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB5S6nJ+ioIoOwYieR738tVyIcSkxj2sBe0wMfyPvuRj";
        # Behind the home connection, so its public IPv4 is the dynamic one (dns: dynamic A values).
        site = "home";
        stateVersion = "26.05";
      };
      hypervisor = {
        ip = "10.0.0.113";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOxN/7Uhp1g42ApZXacIeL+bnMbSuL4zL2WWCQKsz5dv";
        site = "home";
        stateVersion = "26.05";
      };
      hypervisor-gpu = {
        ip = "10.0.0.177";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM4F1ORG1atpe2b/gVReqK9sWgzNJXLWXOA6M8lTVMYs";
        site = "home";
        stateVersion = "26.05";
      };

      anki-sync-server = {
        ip = "10.0.0.163";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMsXybouNS8lIlOIe4kF5Awm26ZkdY8dD6bwsCKummSz";
        mac = "02:00:00:00:00:01";
        stateVersion = "26.05";
      };
      passbolt = {
        ip = "10.0.0.164";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJaC2cKfCiq9SIMUsdKAS/+8G901qEUSk5010vbWiEeC";
        mac = "02:00:00:00:00:02";
        stateVersion = "26.05";
      };
      logseq = {
        ip = "10.0.0.165";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDUPGol71vXnOm8zb2p1uS5FXmvS9ORi3mK3QCwQT7k8";
        mac = "02:00:00:00:00:03";
        stateVersion = "26.05";
      };
      keycloak = {
        ip = "10.0.0.166";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMEk/NT+wWtG+KFFWf23dWN0+9lTPoeo2kb4OGi5H1ZZ";
        mac = "02:00:00:00:00:04";
        stateVersion = "26.05";
      };
      forgejo = {
        ip = "10.0.0.167";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEFur0ZbO2bbQ2+VuDmpCeKgMJMI/paytMXq1FaMEczp";
        mac = "02:00:00:00:00:05";
        stateVersion = "26.05";
      };
      woodpecker-server = {
        ip = "10.0.0.168";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINQ7vIq08D5NPxUqiiYKjISovQKdxEAor6gDQJbazbxq";
        mac = "02:00:00:00:00:06";
        stateVersion = "26.05";
      };
      woodpecker-agents = {
        ip = "10.0.0.169";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGe63lm9T/db11LXZc9AWGGbIycP6Di8nlhF0VVIEzfp";
        mac = "02:00:00:00:00:07";
        stateVersion = "26.05";
      };
      attic = {
        ip = "10.0.0.170";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGLKOf7xqA/hzwSVKdYvkG5Jj9s/TCpPp/MfkXzR1+Xa";
        mac = "02:00:00:00:00:08";
        stateVersion = "26.05";
      };
      syncthing = {
        ip = "10.0.0.171";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGmvBO7tVv90bXvmL900AmMAmzKT7sxGTy5wParAhzJ3";
        mac = "02:00:00:00:00:09";
        syncthingId = "YD4PPBU-NAMXK4K-TEOW3NY-BYIIAJC-HYDJO4U-7IJMV2O-4XAESPO-3XUWDQM";
        stateVersion = "26.11";
      };
      vpn-gateway = {
        ip = "10.0.0.172";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFEWbwqlmPXYCbvEXCBxGB7FO6x3nzlXISsGnAQ3eWTB";
        mac = "02:00:00:00:00:0a";
        stateVersion = "26.11";
      };
      qbittorrent = {
        ip = "10.0.0.173";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGdIsfor10p8Ir/EJ09lOuRnrPTwSpENYhkLUGUqDMb2";
        mac = "02:00:00:00:00:0b";
        stateVersion = "26.11";
      };
      flaresolverr = {
        ip = "10.0.0.174";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDxTsg0rX0c67GubclTTzWgS8uLGP2wuMhnA+OmnfuxT";
        mac = "02:00:00:00:00:0c";
        stateVersion = "26.11";
      };
      radarr = {
        ip = "10.0.0.175";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPkLqGdcGmQN0ipdrT6gl0jypN4TwqJsFFXJyNZnJ3T0";
        mac = "02:00:00:00:00:0d";
        stateVersion = "26.11";
      };
      sonarr = {
        ip = "10.0.0.176";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAHt33QMsO6/2O7b0nIs9E+muNUdHPJyhU7PpwrPIxgy";
        mac = "02:00:00:00:00:0e";
        stateVersion = "26.11";
      };
      prowlarr = {
        ip = "10.0.0.178";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILMEu9NHWEIY87Gp3sxAXmDE7WMD2fTVh90dERer7UB8";
        mac = "02:00:00:00:00:0f";
        stateVersion = "26.11";
      };
      cleanuparr = {
        ip = "10.0.0.179";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICgptrhQjWU4ngrjQLWwMtrwVgRPxSmsEzzm6NeoEnPo";
        mac = "02:00:00:00:00:10";
        stateVersion = "26.11";
      };
      mail-reports = {
        ip = "10.0.0.180";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID3YgZxwK5QPNHFY6935NlyJXdQzI+Z49dcPUj/Da+DA";
        mac = "02:00:00:00:00:11";
        stateVersion = "26.11";
      };
      dawarich = {
        ip = "10.0.0.181";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDkAx0vkGbqT3ZU13mvjNkaGfF82Nu92mtegjFJ5YLpT";
        mac = "02:00:00:00:00:12";
        stateVersion = "26.11";
      };
      monitoring = {
        ip = "10.0.0.182";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFBE3kJnj/qh0/zbYCZPRzHnapqv13z206AetcStUgqL";
        tailnetIp = "100.64.0.7";
        mac = "02:00:00:00:00:13";
        stateVersion = "26.11";
      };
      backup = {
        ip = "10.0.0.183";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN7hD63FCLawgsQBPYu7njgHWfFaYeIlWkh/xOLM7Mmh";
        mac = "02:00:00:00:00:14";
        stateVersion = "26.11";
      };
      seerr = {
        ip = "10.0.0.184";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGMEWa/LSSGq+PKNLZ6iTDfsWwx43ISTA/vMLiWvacc0";
        mac = "02:00:00:00:00:15";
        stateVersion = "26.11";
      };
    };
  };
}

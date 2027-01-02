{
  flake = {
    # stateVersion: the NixOS release a machine's state (data dirs, database majors, ...) was created with;
    # set as `system.stateVersion` for hosts (nixosConfigurations.nix) and microvms (microvm-services.nix).
    # Never follow the running release: on 26.11 that moved PostgreSQL 17 -> 18 under attic, forgejo and keycloak.
    # homeStateVersion: the Home Manager release a workstation's home was created with; set as `home.stateVersion`
    # mac: the microvms' NIC (microvm-services.nix); the router's static DHCP lease maps it to ip.
    # syncthingId: the machine's Syncthing device ID (syncthing-mesh).
    # tailnetIp: the address headscale gave the machine, where only the tailnet reaches it (monitoring of the vps and the pc).
    # sshUser: who ssh logs in as (just remote), when not admin.
    # hardware: the machine's model, as its maker names it; the topology shows it (topology.nix).
    # age: the machine's sops identity (`ssh-to-age` of its ssh host key); who may read a sops file follows from which machines use it (lib.sopsConfig).
    # sshHostKey: the machine's public ssh host key, pinned by the workstations (known-hosts).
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
        jellyfin = {
          uid = 993;
          gid = 990;
        };
        ersatztv = {
          uid = 992;
          gid = 989;
        };
        # Files keep their owner as a number, so a new system needs the same IDs.
        # NixOS fixes most service users' IDs itself (postgres, rspamd; the mailserver's virtualMail is 5000), not radicale's.
        # These are the IDs its files have had since they were on the vps.
        radicale = {
          uid = 992;
          gid = 991;
        };
        # Likewise homebase's.
        headscale = {
          uid = 996;
          gid = 996;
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
      };
      # Who can decrypt every sops file (and re-encrypt them, `just secrets-sync`).
      adminAgeKeys.kristian = "age1q9tpcueku6cr2uxxkdr8cmxmr7l9xg4gr52zy0p9kj3yvr5uwuds2p2x0a";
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
      # A portable power meter (myStrom WiFi Switch v2 EU), read by the monitoring only.
      power-meter.ip = "10.0.0.183";
      vps = {
        age = "age1w7ddx72ns0m4vxn7ufudtcl07ke6l9kalkly98pmcf52jj4ufvps9wyhll";
        hardware = "Gandi Cloud VPS";
        ip = "46.226.105.234";
        tailnetIp = "100.64.0.6";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILSAPuaD/5CdogaUUqAggkazNT5dzPqDpyMpOBh9qG8n";
        stateVersion = "24.05";
      };
      pc = {
        tailnetIp = "100.64.0.1";
        age = "age12h3xdypq5euzq58rv6fu0jw5kq9kmunkrx5f4gge0pscug8drdjs9th0a3";
        syncthingId = "GTKFGDU-Y3XMBLL-XSLMJDN-HJI47F6-LSU5FU2-CRVE3GY-RBCQOWW-H2YYKQE";
        stateVersion = "24.11";
        homeStateVersion = "26.05";
      };
      x1 = {
        age = "age1tywszgdrcycxp3gsdx62y9w9te6wwu64lhp3t5xwd8c8yt62n99q277rf4";
        hardware = "Lenovo ThinkPad X1 Carbon 7th Gen";
        syncthingId = "FNRY3HZ-UZKLFX3-7ZX3LVL-ZAYCET6-MPSNBGZ-22HABOX-5PZYL3V-IFSHLAN";
        stateVersion = "23.11";
        homeStateVersion = "26.05";
      };
      c13 = {
        age = "age1jccxrmjy7xzv2ahy6xe8azhy7p2ps538yv3vk3w0xhsdrh9t9yvsrn8kdq";
        hardware = "Lenovo ThinkPad C13 Yoga Gen 1 Chromebook";
        syncthingId = "ELQOE4F-MJ7C4FY-466A3TY-KZP5IJO-UL2EPYR-S72PETA-FEHA3M6-4ENK7A3";
        stateVersion = "24.05";
        homeStateVersion = "26.05";
      };
      t490 = {
        age = "age19895lnmljpl9r9qf7fhhcrj36468dw0nh7s3newaeu4qk947kc4saw87jf";
        hardware = "Lenovo ThinkPad T490";
        syncthingId = "TQ2PNWG-QPYGDQX-UCLMN3G-N2FZ7L2-XX4CMBZ-W5JSXOI-NYWRBVH-KZVIEAO";
        stateVersion = "25.05";
        homeStateVersion = "26.05";
      };
      homebase = {
        age = "age15t3wgaxvgza40leef56tr6x4lvdnugwd0z38zphs2rwzl3lte56s4nmrcc";
        ip = "10.0.0.100";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB5S6nJ+ioIoOwYieR738tVyIcSkxj2sBe0wMfyPvuRj";
        # Behind the home connection, so its public IPv4 is the dynamic one (dns: dynamic A values).
        site = "home";
        stateVersion = "26.05";
      };
      hypervisor = {
        age = "age1hz7tk9lkyywm9p6ldd89sudvnxjel6xwa82xhps6x2vlm38fgeuqmw4hev";
        ip = "10.0.0.113";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOxN/7Uhp1g42ApZXacIeL+bnMbSuL4zL2WWCQKsz5dv";
        site = "home";
        stateVersion = "26.05";
      };
      hypervisor-gpu = {
        age = "age1n6hdf5q9m2qcvy2z0e4f3grr2ptjwu8r4fswmh5lq2crk7zrsqmsjqervz";
        ip = "10.0.0.177";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM4F1ORG1atpe2b/gVReqK9sWgzNJXLWXOA6M8lTVMYs";
        site = "home";
        stateVersion = "26.05";
      };

      anki-sync-server = {
        age = "age1yel6gqanwsg4lh07u69zxunk2ftddrw95lcjgrt6s8f8k7cn09mq6w7ue7";
        ip = "10.0.0.163";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMsXybouNS8lIlOIe4kF5Awm26ZkdY8dD6bwsCKummSz";
        mac = "02:00:00:00:00:01";
        stateVersion = "26.05";
      };
      passbolt = {
        age = "age1fj297jf8dls3ujluyj2vhamgtr6l9sxd92c0gatcqwfpv8lrzpdqe7v3hs";
        ip = "10.0.0.164";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJaC2cKfCiq9SIMUsdKAS/+8G901qEUSk5010vbWiEeC";
        mac = "02:00:00:00:00:02";
        stateVersion = "26.05";
      };
      logseq = {
        age = "age1k0rksxep93q3mxna05gufxth04etkwy94a79nc9k5rjjchwv93uq2nv364";
        ip = "10.0.0.165";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDUPGol71vXnOm8zb2p1uS5FXmvS9ORi3mK3QCwQT7k8";
        mac = "02:00:00:00:00:03";
        stateVersion = "26.05";
      };
      keycloak = {
        age = "age1qhu7ty3pzz4du77yqws9c9wvq2x4qrzx85hust3v5eq4rpw2vqgq79v9ud";
        ip = "10.0.0.166";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMEk/NT+wWtG+KFFWf23dWN0+9lTPoeo2kb4OGi5H1ZZ";
        mac = "02:00:00:00:00:04";
        stateVersion = "26.05";
      };
      forgejo = {
        age = "age1slrh4pfc3la7kkcm877ze9fhmf0c9krjkcxhc4lasdlp0srpua8q6mwez2";
        ip = "10.0.0.167";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEFur0ZbO2bbQ2+VuDmpCeKgMJMI/paytMXq1FaMEczp";
        mac = "02:00:00:00:00:05";
        stateVersion = "26.05";
      };
      woodpecker-server = {
        age = "age1889ekeqtp66vea22mjkzv6r8gvqp8wqt776rw0qfctdm8krazaqqwjx3zw";
        ip = "10.0.0.168";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINQ7vIq08D5NPxUqiiYKjISovQKdxEAor6gDQJbazbxq";
        mac = "02:00:00:00:00:06";
        stateVersion = "26.05";
      };
      woodpecker-agents = {
        age = "age17qsqddcesv4axc3v30xephnfw2fxq5rag2k4rzyuu2kf6sqs6p4s839g79";
        ip = "10.0.0.169";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGe63lm9T/db11LXZc9AWGGbIycP6Di8nlhF0VVIEzfp";
        mac = "02:00:00:00:00:07";
        stateVersion = "26.05";
      };
      attic = {
        age = "age1lg3aqlfzhws497m7p00nnyd2pgm0m0zs6txkg2w38lw8qahlzgdsawsysq";
        ip = "10.0.0.170";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGLKOf7xqA/hzwSVKdYvkG5Jj9s/TCpPp/MfkXzR1+Xa";
        mac = "02:00:00:00:00:08";
        stateVersion = "26.05";
      };
      syncthing = {
        age = "age1gt6748afpwg6nfkl3dhh7nrymqdrkcgvae7psz32n3rxhghzgupskdrjtv";
        ip = "10.0.0.171";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGmvBO7tVv90bXvmL900AmMAmzKT7sxGTy5wParAhzJ3";
        mac = "02:00:00:00:00:09";
        syncthingId = "YD4PPBU-NAMXK4K-TEOW3NY-BYIIAJC-HYDJO4U-7IJMV2O-4XAESPO-3XUWDQM";
        stateVersion = "26.11";
      };
      vpn-gateway = {
        age = "age1yjq46g055p0qczfv0yvm7dtq3em3vywzaxxck0c5r7vrhatd6vjst6y53k";
        ip = "10.0.0.172";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFEWbwqlmPXYCbvEXCBxGB7FO6x3nzlXISsGnAQ3eWTB";
        mac = "02:00:00:00:00:0a";
        stateVersion = "26.11";
      };
      qbittorrent = {
        age = "age1k9qzz65y33e20mcy8wwc7qhy4jm90027uc9qmnpc5uaxytcvqycqy23sfq";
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
        age = "age168aj7ufwn59mv3nqpjec5qhjpfmhg6umsla0jzrx38a7ge0vsudq5py55w";
        ip = "10.0.0.175";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPkLqGdcGmQN0ipdrT6gl0jypN4TwqJsFFXJyNZnJ3T0";
        mac = "02:00:00:00:00:0d";
        stateVersion = "26.11";
      };
      sonarr = {
        age = "age1ekeq6p5tasvtcejphg93vq73krzexz2nh4k0wm8sydjfqtvv9p0s02q3lh";
        ip = "10.0.0.176";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAHt33QMsO6/2O7b0nIs9E+muNUdHPJyhU7PpwrPIxgy";
        mac = "02:00:00:00:00:0e";
        stateVersion = "26.11";
      };
      prowlarr = {
        age = "age18xrp0vm298hk39hulp7hr2d89a49pxndm9dfczp4cxv4jc78xsdslxuefy";
        ip = "10.0.0.178";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILMEu9NHWEIY87Gp3sxAXmDE7WMD2fTVh90dERer7UB8";
        mac = "02:00:00:00:00:0f";
        stateVersion = "26.11";
      };
      cleanuparr = {
        age = "age1m3dcmv6je22y9zn4pdsc792ax08cta2tpqud6u9llz9rf3yx04fs04p5d2";
        ip = "10.0.0.179";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICgptrhQjWU4ngrjQLWwMtrwVgRPxSmsEzzm6NeoEnPo";
        mac = "02:00:00:00:00:10";
        stateVersion = "26.11";
      };
      mail-reports = {
        age = "age1mt8wlkyzu06ssatxhm53ymafm5cwnjdlq3suw4t7g2z990658fvs6acpuj";
        ip = "10.0.0.180";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAID3YgZxwK5QPNHFY6935NlyJXdQzI+Z49dcPUj/Da+DA";
        mac = "02:00:00:00:00:11";
        stateVersion = "26.11";
      };
      dawarich = {
        age = "age1vpupghh7lltxcsmwg76tdtu9n9pfuxm23xas8ktw8rh2m9ns0u6sc4ly08";
        ip = "10.0.0.181";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDkAx0vkGbqT3ZU13mvjNkaGfF82Nu92mtegjFJ5YLpT";
        mac = "02:00:00:00:00:12";
        stateVersion = "26.11";
      };
      monitoring = {
        age = "age1yrcc04jt0weyefv6cvn5fegex8epap5xp38wpscxng56fk6t0prqkvl2pj";
        ip = "10.0.0.182";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFBE3kJnj/qh0/zbYCZPRzHnapqv13z206AetcStUgqL";
        tailnetIp = "100.64.0.7";
        mac = "02:00:00:00:00:13";
        stateVersion = "26.11";
      };
      seerr = {
        age = "age19p079lghtlaksrx904p4df8xhrvh3s7c2nl8wdhtjnc070f7aars9gqf35";
        ip = "10.0.0.184";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGMEWa/LSSGq+PKNLZ6iTDfsWwx43ISTA/vMLiWvacc0";
        mac = "02:00:00:00:00:15";
        stateVersion = "26.11";
      };
      freenet = {
        age = "age18axultzpewpfuqnh308ny3qyx70d2q2f88tphnkx7d0ftddymy0s4wy3cg";
        ip = "10.0.0.185";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIkij7TWNvB7YgDhyucHOV/lDpZVJyasHZ1WC4sXoham";
        mac = "02:00:00:00:00:16";
        stateVersion = "26.11";
      };
      mail = {
        age = "age1753d4cq38zt4xegj3jq7xrrj5flxy9lzwdtpgn5hlp4ckw2t396qv9s29y";
        ip = "10.0.0.186";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDrk129tkB1Fh9pvcF/nf3ML5uMCPOwfe24s7Sw5nE43";
        tailnetIp = "100.64.0.8";
        mac = "02:00:00:00:00:17";
        stateVersion = "26.11";
      };
      pds = {
        age = "age1nctcunfywgcq8mckkxl4yxz4u8c4q0sgxdzh5qw6qph063hw5cdsr4cyrf";
        ip = "10.0.0.187";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFIZ+28467+JkweVzkio60VGScgxngEP5CAbGURranBd";
        mac = "02:00:00:00:00:18";
        stateVersion = "26.11";
      };
    };
  };
}

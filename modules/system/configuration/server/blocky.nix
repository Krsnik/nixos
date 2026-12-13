{ self, ... }: {
  flake = {
    nixosModules.blocky = { config, lib, ... }: {
      imports = [ self.nixosModules.monitored ];

      options.blocky.allowlist = lib.mkOption {
        type = with lib.types; listOf str;
        default = [ ];
        description = "Names never blocked: added to the allowlist of every denylist group.";
      };

      config = lib.mkMerge [
        # The group names come from denylists below; without mkAfter this definition recurses into them.
        {
          # Inline list: blocky reads a source with a newline as entries, not a file or URL.
          services.blocky.settings.blocking.allowlists = lib.mkAfter (
            lib.mapAttrs
              (_: _: [
                (lib.concatLines (lib.unique config.blocky.allowlist))
              ])
              (
                lib.optionalAttrs (
                  config.blocky.allowlist != [ ]
                ) config.services.blocky.settings.blocking.denylists
              )
          );
        }
        {
          networking.firewall.allowedTCPPorts = [ config.services.blocky.settings.ports.dns ];
          monitoring = {
            scrape.blocky.port = config.services.blocky.settings.ports.http;
            dashboards.blocky = {
              id = 13768;
              revision = 8;
              hash = "sha256-gwPOcnVC7BXTlhOCRvENAXZfGdQGVCPEUrLCl4ASkVE=";
            };
          };
          networking.firewall.allowedUDPPorts = [ config.services.blocky.settings.ports.dns ];

          services.blocky = {
            enable = true;

            # https://0xerr0r.github.io/blocky/latest/configuration/
            settings = {
              ports.dns = 53; # Port for incoming DNS Queries.
              # API and metrics; only the monitoring server may reach it (monitoring.scrape).
              ports.http = 4000;
              prometheus.enable = true;
              bootstrapDns.upstream = "9.9.9.9";
              upstreams = {
                init.strategy = "fast";
                timeout = "2s";
                groups = {
                  default = [
                    # Cloudflare https://1.1.1.1/
                    "1.1.1.1"
                    "1.0.0.1"
                    # DNS.WATCH https://dns.watch/
                    "84.200.69.80"
                    "84.200.70.40"
                    # quad9 https://www.quad9.net/
                    "9.9.9.9"
                    "149.112.112.112"
                    "https://dns.quad9.net/dns-query"
                    # dnsforge https://dnsforge.de/
                    "176.9.93.198"
                    "176.9.1.117"
                    "https://dnsforge.de/dns-query"
                  ];
                };
              };

              customDNS = {
                # Names served by the reverse proxy are added there; these are the other machines.
                mapping = {
                  "gateway.krsnik.at" = self.inventory.gateway.ip;
                  "nas.krsnik.at" = self.inventory.nas.ip;
                };
                filterUnmappedTypes = true;
              };

              # Enable Blocking of certain domains.
              blocking = {
                loading = {
                  strategy = "fast"; # DNS resolution starts immediately without blocking which will be enabled after list load is completed
                  refreshPeriod = "4h";
                };

                allowlists = {
                  facebook = [
                    ''
                      # Whats App #
                      *.whatsapp.com
                      *.whatsapp.net

                      # Instagram #
                      *.instagram.com
                      *.cdninstagram.com
                      /^instagram\..*\.fbcdn\.net$/
                      # DM media is served via Messenger infra.
                      lookaside.fbsbx.com
                      /^(scontent|video)[^.]*\.xx\.fbcdn\.net$/
                      www.facebook.com
                    ''
                  ];
                };

                # Merged per category: both sources have advertising, tracking and porn lists.
                denylists = lib.zipAttrsWith (_: lib.concatLists) [
                  # Lists from https://firebog.net/
                  {
                    suspicious = [
                      "https://raw.githubusercontent.com/PolishFiltersTeam/KADhosts/master/KADhosts.txt"
                      "https://raw.githubusercontent.com/FadeMind/hosts.extras/master/add.Spam/hosts"
                      "https://v.firebog.net/hosts/static/w3kbl.txt"
                    ];
                    advertising = [
                      "https://adaway.org/hosts.txt"
                      "https://v.firebog.net/hosts/AdguardDNS.txt"
                      "https://v.firebog.net/hosts/Admiral.txt"
                      "https://raw.githubusercontent.com/anudeepND/blacklist/master/adservers.txt"
                      "https://s3.amazonaws.com/lists.disconnect.me/simple_ad.txt"
                      "https://v.firebog.net/hosts/Easylist.txt"
                      "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=hosts&showintro=0&mimetype=plaintext"
                      "https://raw.githubusercontent.com/FadeMind/hosts.extras/master/UncheckyAds/hosts"
                      "https://raw.githubusercontent.com/bigdargon/hostsVN/master/hosts"
                    ];
                    tracking = [
                      "https://v.firebog.net/hosts/Easyprivacy.txt"
                      "https://v.firebog.net/hosts/Prigent-Ads.txt"
                      "https://raw.githubusercontent.com/FadeMind/hosts.extras/master/add.2o7Net/hosts"
                      "https://raw.githubusercontent.com/crazy-max/WindowsSpyBlocker/master/data/hosts/spy.txt"
                      "https://hostfiles.frogeye.fr/firstparty-trackers-hosts.txt"
                    ];
                    malicious = [
                      "https://raw.githubusercontent.com/DandelionSprout/adfilt/master/Alternate%20versions%20Anti-Malware%20List/AntiMalwareHosts.txt"
                      "https://osint.digitalside.it/Threat-Intel/lists/latestdomains.txt"
                      "https://s3.amazonaws.com/lists.disconnect.me/simple_malvertising.txt"
                      "https://v.firebog.net/hosts/Prigent-Crypto.txt"
                      "https://raw.githubusercontent.com/FadeMind/hosts.extras/master/add.Risk/hosts"
                      "https://bitbucket.org/ethanr/dns-blacklists/raw/8575c9f96e5b4a1308f2f12394abd86d0927a4a0/bad_lists/Mandiant_APT1_Report_Appendix_D.txt"
                      "https://phishing.army/download/phishing_army_blocklist_extended.txt"
                      "https://gitlab.com/quidsup/notrack-blocklists/raw/master/notrack-malware.txt"
                      "https://v.firebog.net/hosts/RPiList-Malware.txt"
                      "https://v.firebog.net/hosts/RPiList-Phishing.txt"
                      "https://raw.githubusercontent.com/Spam404/lists/master/main-blacklist.txt"
                      "https://raw.githubusercontent.com/AssoEchap/stalkerware-indicators/master/generated/hosts"
                      "https://urlhaus.abuse.ch/downloads/hostfile/"
                    ];
                    other = [
                      "https://zerodot1.gitlab.io/CoinBlockerLists/hosts_browser"
                    ];
                    porn = [
                      "https://raw.githubusercontent.com/chadmayfield/my-pihole-blocklists/master/lists/pi_blocklist_porn_top1m.list"
                      "https://v.firebog.net/hosts/Prigent-Adult.txt"
                    ];
                    "4chan" = [
                      ''
                        *.4chan.org
                        *.4channel.org
                      ''
                    ];
                  }
                  # Lists from https://github.com/blocklistproject/Lists
                  {
                    # Lists of sites created to deceive
                    abuse = [ "https://blocklistproject.github.io/Lists/abuse.txt" ];

                    # Ad servers / sites
                    advertising = [ "https://blocklistproject.github.io/Lists/ads.txt" ];

                    # Crypto / cryptojacking based sites.
                    # Can break normal "good" crypto sites
                    crypto = [ "https://blocklistproject.github.io/Lists/crypto.txt" ];

                    # RE sites that deal with illegal drugs
                    # Including RX drugs illegal to posses in the US
                    drugs = [ "https://blocklistproject.github.io/Lists/drugs.txt" ];

                    # List including all non beta list domains
                    # everything = ["https://blocklistproject.github.io/Lists/everything.txt"];

                    # Block FB and FB related / owned services
                    facebook = [ "https://blocklistproject.github.io/Lists/facebook.txt" ];

                    # Sites created to defraud
                    fraud = [ "https://blocklistproject.github.io/Lists/fraud.txt" ];

                    # All gambling based site legit and illegal
                    gambling = [ "https://blocklistproject.github.io/Lists/gambling.txt" ];

                    # Known sites that host malware
                    malware = [ "https://blocklistproject.github.io/Lists/malware.txt" ];

                    # Sites created to phish info
                    phishing = [ "https://blocklistproject.github.io/Lists/phishing.txt" ];

                    # Known sites that allow for illegal downloads
                    # piracy = ["https://blocklistproject.github.io/Lists/piracy.txt"];

                    # Porn or sites that promote porn
                    porn = [ "https://blocklistproject.github.io/Lists/porn.txt" ];

                    # Known sites that host or contain ransomware
                    ransomware = [ "https://blocklistproject.github.io/Lists/ransomware.txt" ];

                    # Sites that redirect you from your intended site
                    redirect = [ "https://blocklistproject.github.io/Lists/redirect.txt" ];

                    # Sites that intend to scam
                    scam = [ "https://blocklistproject.github.io/Lists/scam.txt" ];

                    # Copy and pasted into your device
                    tiktok = [ "https://blocklistproject.github.io/Lists/tiktok.txt" ];

                    # Torrent directory
                    # Will likely block legit torrent sites used for legal software download
                    # torrent = ["https://blocklistproject.github.io/Lists/torrent.txt"];

                    # Sites dedicated to tracking and gathering visitor info
                    tracking = [ "https://blocklistproject.github.io/Lists/tracking.txt" ];
                  }
                ];

                clientGroupsBlock = {
                  default = lib.lists.unique (
                    (builtins.attrNames config.services.blocky.settings.blocking.denylists)
                    ++ (builtins.attrNames config.services.blocky.settings.blocking.allowlists)
                  );
                };
              };
            };
          };
        }
      ];
    };
  };
}

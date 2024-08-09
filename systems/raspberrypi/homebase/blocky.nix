{pkgs, ...}: {
  networking.firewall.allowedTCPPorts = [53];
  networking.firewall.allowedUDPPorts = [53];

  services.blocky = {
    enable = true;

    # https://0xerr0r.github.io/blocky/latest/installation/
    settings = {
      port = 53; # Port for incoming DNS Queries.
      bootstrapDns.upstream = "9.9.9.9";
      upstreamTimeout = "2s";
      upstream = {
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

      customDNS = {
        mapping = let
          proxy = "10.0.0.100";
          nas = "10.0.0.101";
          vps = "46.226.105.234";
          blog = "185.199.108.153"; # GitHub Pages
        in {
          "krsnik.at" = nas;
          "vpn.krsnik.at" = proxy;
          "mail.krsnik.at" = vps;
          "cal.krsnik.at" = vps;
          "blog.krsnik.at" = blog;
          "cloud.krsnik.at" = proxy;
          "theater.krsnik.at" = proxy;
          "git.krsnik.at" = proxy;
          "plex.krsnik.at" = proxy;
          "neko.krsnik.at" = proxy;
          "manga.krsnik.at" = proxy;
          "manga.nadja.krsnik.at" = proxy;
        };
        filterUnmappedTypes = false;
      };

      #Enable Blocking of certian domains.
      blocking = rec {
        startStrategy = "fast"; # DNS resolution starts immediately without blocking which will be enabled after list load is completed
        refreshPeriod = "4h";

        whiteLists =
          # TODO: Will be renamed to 'allowlists' in v0.24
          {
            everything = [
              "${pkgs.writeText "whitelist.txt" ''
                instagram.com
              ''}"
            ];
          };

        blackLists =
          # TODO: Will be renamed to 'denylists' in v0.24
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
          }
          // {
            # Lists from https://github.com/blocklistproject/Lists
            abuse = ["https://blocklistproject.github.io/Lists/abuse.txt"];
            advertising = ["https://blocklistproject.github.io/Lists/ads.txt"];
            crypto = ["https://blocklistproject.github.io/Lists/crypto.txt"];
            drugs = ["https://blocklistproject.github.io/Lists/drugs.txt"];
            everything = ["https://blocklistproject.github.io/Lists/everything.txt"];
            facebook = ["https://blocklistproject.github.io/Lists/facebook.txt"];
            fraud = ["https://blocklistproject.github.io/Lists/fraud.txt"];
            gambling = ["https://blocklistproject.github.io/Lists/gambling.txt"];
            malware = ["https://blocklistproject.github.io/Lists/malware.txt"];
            phishing = ["https://blocklistproject.github.io/Lists/phishing.txt"];
            piracy = ["https://blocklistproject.github.io/Lists/piracy.txt"];
            porn = ["https://blocklistproject.github.io/Lists/porn.txt"];
            ransomware = ["https://blocklistproject.github.io/Lists/ransomware.txt"];
            redirect = ["https://blocklistproject.github.io/Lists/redirect.txt"];
            scam = ["https://blocklistproject.github.io/Lists/scam.txt"];
            tiktok = ["https://blocklistproject.github.io/Lists/tiktok.txt"];
            torrent = ["https://blocklistproject.github.io/Lists/torrent.txt"];
            tracking = ["https://blocklistproject.github.io/Lists/tracking.txt"];
          };

        clientGroupsBlock = {
          default = pkgs.lib.lists.unique ((builtins.attrNames blackLists) ++ (builtins.attrNames whiteLists));
        };
      };
    };
  };
}

# {
#   flake = {
#     nixosModules.reverseProxy =
#       { pkgs, ... }:
#       let
#         makeReverseProxy =
#           let
#             httpConfig = [
#               {
#                 addr = "0.0.0.0";
#                 port = 80;
#               }
#             ];
#             httpsConfig = [
#               {
#                 addr = "0.0.0.0";
#                 port = 443;
#                 ssl = true;
#               }
#             ];
#           in
#           {
#             host,
#             port,
#             public ? false,
#             allowedIPs ? [ ],
#             listen ? httpConfig ++ (if public then httpsConfig else [ ]),
#           }:
#           {
#             inherit listen;

#             forceSSL = public;
#             enableACME = public;

#             # Server Setup
#             locations."/" = {
#               proxyPass = "http://${host}:${toString port}";
#               recommendedProxySettings = true;
#             };
#             extraConfig = ''
#               ${builtins.foldl' (x: y: x + y + ";\n") "" (builtins.map (x: "allow " + x) allowedIPs)}
#               ${if !public then "deny all;" else ""}
#             '';
#           };
#       in
#       {
#         networking.firewall.allowedTCPPorts = [
#           80 # HTTP
#           443 # HTTPS
#         ];
#         networking.firewall.allowedUDPPorts = [
#           80 # HTTP
#           443 # HTTPS
#         ];

#         # For neko
#         networking.firewall.allowedUDPPortRanges = [
#           {
#             from = 52000;
#             to = 52100;
#           }
#         ];

#         # For SSL
#         security.acme = {
#           acceptTerms = true;
#           defaults.email = "red.acme@krsnik.at";
#         };

#         services.nginx = {
#           enable = true;
#           package = pkgs.nginxStable.override { openssl = pkgs.libressl; };
#           virtualHosts =
#             let
#               allowedIPs = [
#                 "10.0.0.0/8"
#                 "100.64.0.0/10"
#               ];
#               host = "10.0.0.101";
#               nixosVMHost = "10.0.0.113";
#             in
#             {
#               "theater.krsnik.at" = import ./theater.krsnik.at.nix {
#                 inherit allowedIPs;
#                 host = nixosVMHost;
#                 port = 8096;
#                 public = true;
#               };
#               "git.krsnik.at" = import ./git.krsnik.at.nix {
#                 inherit host allowedIPs;
#                 port = 50080;
#                 public = true;
#               };
#               "ci.krsnik.at" = import ./ci.krsnik.at.nix {
#                 inherit allowedIPs;
#                 host = nixosVMHost;
#                 port = 8000;
#                 public = true;
#               };
#               "plex.krsnik.at" = import ./plex.krsnik.at.nix {
#                 inherit host allowedIPs;
#                 port = 32400;
#                 public = true;
#               };
#               "neko.krsnik.at" = import ./neko.krsnik.at.nix {
#                 inherit host allowedIPs;
#                 port = 8080;
#                 public = true;
#               };
#               "manga.krsnik.at" = import ./manga.krsnik.at.nix {
#                 inherit host allowedIPs;
#                 port = 9456;
#                 public = true;
#               };
#               "manga.nadja.krsnik.at" = import ./manga.nadja.krsnik.at.nix {
#                 inherit host allowedIPs;
#                 port = 9457;
#                 public = true;
#               };
#               "syncthing.krsnik.at" = makeReverseProxy {
#                 inherit host allowedIPs;
#                 port = 20910;
#                 public = false;
#               };
#               "qbittorrent.krsnik.at" = makeReverseProxy {
#                 inherit host allowedIPs;
#                 port = 6011;
#                 public = false;
#               };
#               "sonarr.krsnik.at" = makeReverseProxy {
#                 inherit host allowedIPs;
#                 port = 30027;
#                 public = false;
#               };
#               "radarr.krsnik.at" = makeReverseProxy {
#                 inherit host allowedIPs;
#                 port = 30025;
#                 public = false;
#               };
#               "prowlarr.krsnik.at" = makeReverseProxy {
#                 inherit host allowedIPs;
#                 port = 9696;
#                 public = false;
#               };
#               "flaresolverr.krsnik.at" = makeReverseProxy {
#                 inherit host allowedIPs;
#                 port = 8191;
#                 public = false;
#               };
#               "anki.krsnik.at" = makeReverseProxy {
#                 inherit allowedIPs;
#                 host = "10.0.0.225";
#                 port = 50090;
#                 public = true;
#               };
#               "track.krsnik.at" = makeReverseProxy {
#                 inherit host allowedIPs;
#                 port = 50095;
#                 public = true;
#               };
#               "dmarc.krsnik.at" = makeReverseProxy {
#                 inherit host allowedIPs;
#                 port = 50085;
#                 public = false;
#               };
#               "share.krsnik.at" = import ./share.krsnik.at.nix {
#                 inherit allowedIPs;
#                 host = "10.0.0.225";
#                 port = 50086;
#                 public = true;
#               };
#             };
#         };
#       };
#   };
# }
{ }

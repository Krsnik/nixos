{ self, inputs, ... }:
let
  subdomain = "neko";
  domain = "krsnik.at";
  port = 8080;
  public = true;

  httpConfig = [
    {
      addr = "0.0.0.0";
      port = 80;
    }
  ];
  httpsConfig = [
    {
      addr = "0.0.0.0";
      port = 443;
      ssl = true;
    }
  ];
  listen = httpConfig ++ (if public then httpsConfig else [ ]);
in
{
  flake = {
    nixosModules.neko = { config, pkgs, ... }: {
      imports = [
        self.nixosModules.hypervisor-gpu-hardware-configuration
        self.nixosModules.neko-secrets
      ];

      users = {
        users.neko = {
          isSystemUser = true;
          description = "Neko user";
          group = config.users.groups.neko.name;
          linger = true;
          home = "/var/lib/neko";
          createHome = true;

          subUidRanges = [
            {
              startUid = 200000;
              count = 65536;
            }
          ];

          subGidRanges = [
            {
              startGid = 200000;
              count = 65536;
            }
          ];
        };

        groups.neko = { };
      };

      networking.firewall = {
        allowedTCPPorts = [ port ];
        allowedUDPPortRanges = [
          {
            from = 52000;
            to = 52100;
          }
        ];
      };

      virtualisation.podman.autoPrune = {
        enable = config.virtualisation.podman.enable;
        dates = "daily";
        flags = [ "--all" ];
      };

      environment.etc."cdi/nvidia-container-toolkit.json".source =
        "/run/cdi/nvidia-container-toolkit.json";

      virtualisation.oci-containers =
        let
          firefoxConfig = ''
            {
              "policies": {
                "BlockAboutAddons": false,
                "BlockAboutConfig": true,
                "BlockAboutProfiles": true,
                "BlockAboutSupport": true,
                "Bookmarks": [
                  {
                    "Title": "Downloads",
                    "URL": "file:///home/neko/Downloads",
                    "Favicon": "",
                    "Folder": "",
                    "Placement": "toolbar"
                  },
                  {
                    "Title": "Jellyfin",
                    "URL": "https://theater.krsnik.at/",
                    "Favicon": "https://theater.krsnik.at/web/favicon.ico",
                    "Folder": "",
                    "Placement": "toolbar"
                  },
                  {
                    "Title": "YouTube",
                    "URL": "https://www.youtube.com/",
                    "Favicon": "https://www.youtube.com/favicon.ico",
                    "Folder": "",
                    "Placement": "toolbar"
                  },
                  {
                    "Title": "IPLeak",
                    "URL": "https://ipleak.net/",
                    "Favicon": "https://ipleak.net/favicon.ico",
                    "Folder": "",
                    "Placement": "toolbar"
                  }
                ],
                "CaptivePortal": false,
                "DisableAppUpdate": true,
                "DisableBuiltinPDFViewer": true,
                "DisableDeveloperTools": false,
                "DisableFeedbackCommands": true,
                "DisableFirefoxAccounts": true,
                "DisableFirefoxScreenshots": false,
                "DisableFirefoxStudies": true,
                "DisableForgetButton": true,
                "DisableMasterPasswordCreation": true,
                "DisablePocket": true,
                "DisablePrivateBrowsing": true,
                "DisableProfileImport": true,
                "DisableProfileRefresh": true,
                "DisableSafeMode": true,
                "DisableSetDesktopBackground": true,
                "DisableSystemAddonUpdate": true,
                "DisableTelemetry": true,
                "DisplayBookmarksToolbar": false,
                "DontCheckDefaultBrowser": true,
                "EnableTrackingProtection": {
                  "Cryptomining": true,
                  "Fingerprinting": true,
                  "Value": true
                },
                "EncryptedMediaExtensions": {
                  "Enabled": true,
                  "Locked": false
                },
                "ExtensionSettings": {
                  "*": {
                    "installation_mode": "blocked"
                  },
                  "sponsorBlocker@ajay.app": {
                    "install_url": "https://addons.mozilla.org/firefox/downloads/latest/sponsorblock/latest.xpi",
                    "installation_mode": "force_installed"
                  },
                  "uBlock0@raymondhill.net": {
                    "install_url": "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi",
                    "installation_mode": "force_installed"
                  }
                },
                "ExtensionUpdate": false,
                "FirefoxHome": {
                  "Highlights": false,
                  "Pocket": false,
                  "Search": true,
                  "Snippets": false,
                  "TopSites": false
                },
                "FlashPlugin": {},
                "HardwareAcceleration": false,
                "Homepage": {
                  "Additional": [],
                  "StartPage": "home"
                },
                "NewTabPage": true,
                "NoDefaultBookmarks": true,
                "OfferToSaveLogins": false,
                "OfferToSaveLoginsDefault": false,
                "OverrideFirstRunPage": "",
                "OverridePostUpdatePage": "",
                "PasswordManagerEnabled": false,
                "Permissions": {
                  "Camera": {
                    "BlockNewRequests": true
                  },
                  "Location": {
                    "BlockNewRequests": true
                  },
                  "Microphone": {
                    "BlockNewRequests": true
                  },
                  "Notifications": {
                    "BlockNewRequests": true
                  }
                },
                "Preferences": {
                  "browser.tabs.warnOnClose": false,
                  "browser.urlbar.suggest.bookmark": false,
                  "browser.urlbar.suggest.history": false,
                  "browser.urlbar.suggest.openpage": false,
                  "datareporting.policy.dataSubmissionPolicyBypassNotification": true,
                  "dom.disable_window_flip": true,
                  "dom.disable_window_move_resize": true,
                  "dom.event.contextmenu.enabled": true,
                  "extensions.getAddons.showPane": false,
                  "places.history.enabled": false,
                  "privacy.file_unique_origin": true,
                  "ui.key.menuAccessKeyFocuses": false
                },
                "PromptForDownloadLocation": false,
                "SanitizeOnShutdown": {
                  "Cache": false,
                  "Cookies": false,
                  "Downloads": true,
                  "FormData": true,
                  "History": true,
                  "OfflineApps": true,
                  "Sessions": true,
                  "SiteSettings": false
                }
              }
            }
          '';
        in
        {
          backend = "podman";
          containers = {
            neko = rec {
              podman.user = config.users.users.neko.name;

              image = "ghcr.io/m1k1o/neko/firefox:latest";
              autoStart = true;

              ports = [
                "${toString port}:${toString port}/tcp"
                "52000-52100:52000-52100/udp"
              ];

              environment = {
                NEKO_SERVER_BIND = "0.0.0.0:${toString port}";
                NEKO_SERVER_PROXY = "true";
                NEKO_SERVER_METRICS = "true";
                NEKO_WEBRTC_EPR = "52000-52100";
                NEKO_WEBRTC_ICELITE = "1";
                NEKO_WEBRTC_NAT1TO1 = self.inventory.hypervisor.ip;
                NEKO_DESKTOP_SCREEN = "1920x1080@30";
                NEKO_MEMBER_PROVIDER = "file";
                NEKO_MEMBER_FILE_PATH = "/opt/neko/members.json";
                NEKO_MEMBER_FILE_HASH = "false";
                NEKO_SESSION_IMPLICIT_HOSTING = "true";
                NEKO_SESSION_CONTROL_PROTECTION = "true";
              };

              volumes = [
                "${pkgs.writeText "" firefoxConfig}:/usr/lib/firefox/distribution/policies.json:ro"
                "${config.sops.templates.nekoMemberFile.path}:${environment.NEKO_MEMBER_FILE_PATH}:ro"
              ];

              extraOptions = [
                "--uidmap=1000:0:1"
                "--uidmap=0:1:1000"
                "--uidmap=1001:1001:64536"
                "--gidmap=1000:0:1"
                "--gidmap=0:1:1000"
                "--gidmap=1001:1001:64536"
                "--device=nvidia.com/gpu=0"
              ];
            };
          };
        };
    };

    nixosModules.neko-secrets = { config, pkgs, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        useSystemdActivation = true;

        secrets = {
          "services/neko/admin-password" = {
            sopsFile = self.lib.rootPath "secrets/hypervisor-gpu.sops.yaml";
          };
          "services/neko/user-password" = {
            sopsFile = self.lib.rootPath "secrets/hypervisor-gpu.sops.yaml";
          };
        };

        templates.nekoMemberFile = {
          content = builtins.toJSON {
            admin = {
              password = config.sops.placeholder."services/neko/admin-password";
              profile = {
                name = "";
                is_admin = true;
                can_login = true;
                can_connect = true;
                can_watch = true;
                can_host = true;
                can_share_media = true;
                can_access_clipboard = true;
                sends_inactive_cursor = true;
                can_see_inactive_cursors = true;
                plugins = { };
              };
            };
            user = {
              password = config.sops.placeholder."services/neko/user-password";
              profile = {
                name = "";
                is_admin = false;
                can_login = true;
                can_connect = true;
                can_watch = true;
                can_host = true;
                can_share_media = true;
                can_access_clipboard = true;
                sends_inactive_cursor = true;
                can_see_inactive_cursors = false;
                plugins = { };
              };
            };
          };
          owner = config.users.users.neko.name;
        };
      };
    };

    nixosModules."${subdomain}.${domain}" = { config, lib, ... }: {
      networking.firewall.allowedTCPPorts = builtins.map (
        x: x.port
      ) config.services.nginx.virtualHosts."${subdomain}.${domain}".listen;

      networking.firewall.allowedUDPPortRanges = [
        {
          from = 52000;
          to = 52100;
        }
      ];

      security.acme = lib.mkIf public {
        acceptTerms = true;
        defaults.email = "acme@krsnik.at";
      };

      services.nginx = {
        enable = true;

        virtualHosts."${subdomain}.${domain}" = {
          inherit listen;

          forceSSL = public;
          enableACME = public;

          locations."/" = {
            proxyPass = "http://${self.inventory.hypervisor-gpu.ip}:${toString port}";
            extraConfig = ''
              proxy_http_version 1.1;
              proxy_set_header Upgrade $http_upgrade;
              proxy_set_header Connection "upgrade";
              proxy_read_timeout 86400;
              proxy_set_header Host $host;
              proxy_set_header X-Real-IP $remote_addr;
              proxy_set_header X-Forwarded-For $remote_addr;
              proxy_set_header X-Forwarded-Host $host;
              proxy_set_header X-Forwarded-Port $server_port;
              proxy_set_header X-Forwarded-Protocol $scheme;
            '';
          };

          extraConfig = ''
            ${builtins.foldl' (x: y: x + y + ";\n") "" (
              builtins.map (x: "allow " + x) self.inventory.privateSubnets
            )}
            ${if !public then "deny all;" else ""}
          '';
        };
      };
    };

    nixosModules.cloudns = { config, ... }: {
      imports = [
        inputs.cloudns.nixosModules.default
      ];

      cloudns.settings.api.${config.sops.secrets.cloudflare-api-key.path}.${domain} = [ subdomain ];
    };

    nixosModules.blocky = {
      services.blocky.settings.customDNS.mapping."${subdomain}.${domain}" = self.inventory.homebase.ip;
    };
  };
}

{ self, ... }:
let
  # The default, checkip.amazonaws.com, is on blocky's blocklists.
  ipRetrievalUrl = "https://api.ipify.org";
in
{
  flake = {
    # On hypervisor-gpu: the browser renders on the GPU only that host has.
    nixosModules.neko = self.lib.sandbox "neko" {
      runtime = "host";
      topology.name = "Neko";

      expose.neko = {
        port = 8080;
        public = true;
        websockets = true;
        # Keep the long-lived websocket open while the session is idle.
        vhost.locations."/".extraConfig = "proxy_read_timeout 86400;";
      };

      # The public IP browsers send media to; the router forwards NEKO_WEBRTC_EPR (UDP 52000-52100) to this host.
      forwarded.webrtc.name = "@";

      # Podman's images; neko's home, which holds nothing else.
      persist.cache = {
        directory = "/var/lib/neko";
        user = "neko";
      };

      # From the host's sops file (secrets/hosts/hypervisor-gpu.sops.yaml).
      secrets.entries = {
        "services/neko/admin-password" = { };
        "services/neko/user-password" = { };
      };

      nixos =
        {
          config,
          lib,
          pkgs,
          sandbox,
          ...
        }:
        let
          inherit (sandbox.expose.neko) port;
        in
        {
          imports = [ self.nixosModules.hypervisor-gpu-nvidia ];

          users = {
            users.neko = {
              isSystemUser = true;
              # Fixed, so rootless podman's RequiresMountsFor=/run/user/<uid>/containers gets a uid; the value it had.
              uid = 994;
              description = "Neko user";
              group = config.users.groups.neko.name;
              linger = true;
              home = sandbox.persist.cache.directory;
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

            groups.neko.gid = 992;
          };

          # WebRTC media comes from the browsers (the web UI only from homebase's reverse proxy, sandbox).
          networking.firewall = {
            allowedUDPPortRanges = [
              {
                from = 52000;
                to = 52100;
              }
            ];
          };

          environment.etc."cdi/nvidia-container-toolkit.json".source =
            "/run/cdi/nvidia-container-toolkit.json";
          # With its image cached, neko would start before that file is written.
          systemd.services.${config.virtualisation.oci-containers.containers.neko.serviceName} = rec {
            wants = [ "nvidia-container-toolkit-cdi-generator.service" ];
            after = wants;
          };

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
                    "HardwareAcceleration": true,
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

                  inherit (self.lib.dockerImage pkgs "ghcr.io/m1k1o/neko/nvidia-firefox:latest") image imageFile;

                  autoStart = true;

                  ports = [
                    "${toString port}:${toString port}/tcp"
                    "52000-52100:52000-52100/udp"
                  ];

                  environment = {
                    NEKO_SERVER_BIND = "0.0.0.0:${toString port}";
                    NEKO_SERVER_PROXY = "true";
                    NEKO_WEBRTC_EPR = "52000-52100";
                    NEKO_WEBRTC_ICELITE = "1";
                    NEKO_WEBRTC_IP_RETRIEVAL_URL = ipRetrievalUrl;
                    # No NEKO_WEBRTC_NAT1TO1: neko advertises the public IP from ip_retrieval_url, which the router
                    # forwards NEKO_WEBRTC_EPR from. shortcut: fetched once at start, so a new public IP needs a
                    # container restart; set NAT1TO1 = domain once an image after neko 3.2.0 (with #732) is out.
                    NEKO_DESKTOP_SCREEN = "1920x1080@30";
                    # NVENC, from upstream's examples/gpu-nvidia-browser; nvh264enc because the driver is older than 590.
                    NEKO_CAPTURE_VIDEO_CODEC = "h264";
                    NEKO_CAPTURE_VIDEO_PIPELINE = ''
                      ximagesrc display-name={display} show-pointer=true use-damage=false
                        ! video/x-raw,framerate=25/1
                        ! cudaupload ! cudaconvert ! queue
                        ! video/x-raw(memory:CUDAMemory),format=NV12
                        ! nvh264enc
                          name=encoder
                          preset=2
                          gop-size=25
                          spatial-aq=true
                          temporal-aq=true
                          bitrate=4096
                          vbv-buffer-size=4096
                          rc-mode=6
                        ! h264parse config-interval=-1
                        ! video/x-h264,stream-format=byte-stream
                        ! appsink name=appsink
                    '';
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
                    # Upstream's GPU example; Firefox's GPU process uses shared memory.
                    "--shm-size=2g"
                  ];
                };
              };
            };

          warnings =
            lib.optional
              (!config.virtualisation.oci-containers.containers.neko.environment ? NEKO_WEBRTC_NAT1TO1)
              ''
                neko: NEKO_WEBRTC_NAT1TO1 is unset, so neko advertises the public IP it fetched from ${ipRetrievalUrl} at start;
                after an IP change WebRTC breaks until the container restarts. Neko 3.2.0 only accepts IPs there; hostnames
                (resolved per connection) came with https://github.com/m1k1o/neko/pull/732, not released yet.
                Check https://github.com/m1k1o/neko/releases for a release after 3.2.0. Once it is out: `just pin-image`,
                set NEKO_WEBRTC_NAT1TO1 = domain, and drop NEKO_WEBRTC_IP_RETRIEVAL_URL with its blocky allowlist entry.
              '';

          sops = {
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
    };

    # neko's NEKO_WEBRTC_IP_RETRIEVAL_URL is on blocky's blocklists; hypervisor-gpu resolves through blocky.
    nixosModules.blocky.blocky.allowlist = builtins.match "https?://([^/:]+).*" ipRetrievalUrl;
  };
}

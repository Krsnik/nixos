{ self, ... }:
let
  # Declaring any scope stops Keycloak from creating its built-in ones, so every realm declares the ones it needs:
  # basic/profile/email with the claims the clients read (sub, preferred_username, email, email_verified).
  scope = name: protocolMappers: {
    inherit name protocolMappers;
    protocol = "openid-connect";
    attributes."include.in.token.scope" = "true";
  };
  claim = protocolMapper: attribute: name: type: {
    name = attribute;
    protocol = "openid-connect";
    inherit protocolMapper;
    config = {
      "user.attribute" = attribute;
      "claim.name" = name;
      "jsonType.label" = type;
      "id.token.claim" = "true";
      "access.token.claim" = "true";
      "userinfo.token.claim" = "true";
    };
  };
  identityScopes = [
    (scope "basic" [
      {
        name = "sub";
        protocol = "openid-connect";
        protocolMapper = "oidc-sub-mapper";
        config = {
          "access.token.claim" = "true";
          "introspection.token.claim" = "true";
        };
      }
    ])
    (scope "profile" [
      (claim "oidc-usermodel-attribute-mapper" "username" "preferred_username" "String")
    ])
    (scope "email" [
      (claim "oidc-usermodel-attribute-mapper" "email" "email" "String")
      (claim "oidc-usermodel-property-mapper" "emailVerified" "email_verified" "boolean")
    ])
  ];

  # The same person in every realm, with the same password and authenticator (TOTP) entry; `placeholder` is
  # sops.placeholder. Keycloak's DB is wiped on every VM restart (tmp-var), so a fixed id per realm keeps `sub` stable.
  kristian =
    placeholder: id: extra:
    {
      inherit id;
      enabled = true;
      firstName = "Kristian";
      lastName = "Krsnik";
      username = "kristian";
      email = "kristian@krsnik.at";
      credentials = [
        {
          type = "password";
          temporary = false;
          value = placeholder."realms/logseq/users/kristian/password";
        }
        {
          # MFA, declaratively. The browser login asks for a code whenever a user has one. See docs/services/keycloak.md.
          type = "otp";
          userLabel = "authenticator";
          secretData = builtins.toJSON { value = placeholder."realms/logseq/users/kristian/totp"; };
          credentialData = builtins.toJSON {
            subType = "totp";
            digits = 6;
            period = 30;
            algorithm = "HmacSHA1";
            counter = 0;
          };
        }
      ];
    }
    // extra;

in
{
  flake = {
    nixosModules.service-keycloak = { config, sandbox, ... }: {

      sops = {
        templates."realms/logseq" = {
          content = builtins.toJSON {
            realm = "logseq";
            enabled = true;
            # Locks an account for a while after repeated failed logins.
            bruteForceProtected = true;
            clients = [
              {
                clientId = "logseq";
                enabled = true;

                protocol = "openid-connect";
                publicClient = true;
                standardFlowEnabled = true;

                # Only MCP clients redirect: the Logseq apps sign in with the
                # device flow, which never does.
                redirectUris = [
                  # Claude Code, added with --callback-port 47111.
                  "http://localhost:47111/callback"
                  # opencode, with the same callbackPort (it keeps its own host and path).
                  "http://127.0.0.1:47111/mcp/oauth/callback"
                  # Claude's web/mobile/desktop app connectors (OAuth Client ID "logseq" in the connector's advanced settings).
                  "https://claude.ai/api/mcp/auth_callback"
                  "https://claude.com/api/mcp/auth_callback"
                ];

                webOrigins = [
                  "https://${(self.lib.configOf "logseq").services.logseq-webapp.clientConfig.apiDomain}"
                  "lsp://logseq.com" # the desktop app's page origin
                  "http://localhost" # the Android app's (Capacitor, androidScheme http)
                ];

                # Logseq's clients sign in with the OAuth device flow.
                attributes."oauth2.device.authorization.grant.enabled" = "true";

                # MCP and API clients send the access token: the sync worker
                # wants its `aud` to be exactly "logseq" (so no `roles`
                # scope, which adds "account") and the API scopes in `scope`.
                defaultClientScopes = [
                  "basic"
                  "profile"
                  "email"
                  "logseq/read"
                  "logseq/write"
                ];
                # The apps ask for it at sign-in, so they stay signed in for
                # 30 days unused (offline session) rather than 30 minutes.
                optionalClientScopes = [ "offline_access" ];
                protocolMappers = [
                  {
                    name = "logseq-audience";
                    protocol = "openid-connect";
                    protocolMapper = "oidc-audience-mapper";
                    config = {
                      "included.client.audience" = "logseq";
                      "access.token.claim" = "true";
                      "id.token.claim" = "false";
                    };
                  }
                ];
              }
            ];
            clientScopes = identityScopes ++ [
              # What the sync worker's REST API and MCP check for.
              (scope "logseq/read" [ ])
              (scope "logseq/write" [ ])
              (scope "offline_access" [ ])
            ];
            users = [
              # The Logseq sync server keys graphs by `sub`.
              (kristian config.sops.placeholder "c1c76ed6-8dbf-41a4-a3c4-44213d86baef" {
                # For the apps' offline_access. On the user itself: a realm
                # import ignores composites given in `defaultRole`.
                realmRoles = [ "offline_access" ];
              })
            ];
          };
          owner = config.systemd.services.keycloak.serviceConfig.User;
        };

        # The realm for my own services (Grafana, ...), apart from Logseq's API audience and scopes.
        templates."realms/krsnik" = {
          content =
            let
              grafana = "https://${(self.lib.configOf "monitoring").monitoring.server.grafana.domain}";
              freenet = "https://${(self.lib.configOf "freenet").sandbox.expose.freenet.fqdn}";
            in
            builtins.toJSON {
              realm = "krsnik";
              enabled = true;
              # Locks an account for a while after repeated failed logins.
              bruteForceProtected = true;
              clients = [
                {
                  clientId = "grafana";
                  enabled = true;
                  protocol = "openid-connect";
                  # PKCE instead of a client secret, so neither side keeps one.
                  publicClient = true;
                  standardFlowEnabled = true;
                  directAccessGrantsEnabled = false;
                  attributes = {
                    "pkce.code.challenge.method" = "S256";
                    "post.logout.redirect.uris" = "${grafana}/*";
                  };
                  redirectUris = [ "${grafana}/login/generic_oauth" ];
                  webOrigins = [ grafana ];
                  defaultClientScopes = [
                    "basic"
                    "profile"
                    "email"
                  ];
                }
                # The login in front of the node (oauth2-proxy).
                {
                  clientId = "freenet";
                  enabled = true;
                  protocol = "openid-connect";
                  # PKCE, like Grafana.
                  publicClient = true;
                  standardFlowEnabled = true;
                  directAccessGrantsEnabled = false;
                  attributes."pkce.code.challenge.method" = "S256";
                  redirectUris = [ "${freenet}/oauth2/callback" ];
                  webOrigins = [ freenet ];
                  defaultClientScopes = [
                    "basic"
                    "profile"
                    "email"
                  ];
                }
              ];
              clientScopes = identityScopes;
              users = [
                (kristian config.sops.placeholder "5b0f3c2e-8f7a-4d1e-9b6c-2a4e7d9f1c38" {
                  # oauth2-proxy only accepts verified addresses.
                  emailVerified = true;
                })
              ];
            };
          owner = config.systemd.services.keycloak.serviceConfig.User;
        };
      };

      # The management interface (metrics-enabled below).
      monitoring.scrape.keycloak.port = 9000;

      users = {
        users.keycloak = {
          isSystemUser = true;
          description = "Keycloak user";
          group = config.users.groups.keycloak.name;
        };

        groups.keycloak = { };
      };

      services.postgresql.enable = true;

      # Startup takes ~2 minutes when every VM boots at once, past systemd's default timeout,
      # and a failed start would otherwise leave Keycloak (and every sign-in) down until a manual restart.
      systemd.services.keycloak.serviceConfig = {
        TimeoutStartSec = "10min";
        Restart = "on-failure";
      };

      services.keycloak = {
        enable = true;

        database = {
          type = "postgresql";
          createLocally = true;
          passwordFile = config.sops.secrets."database/password".path;
        };

        settings = {
          hostname = sandbox.expose.auth.fqdn;

          http-enabled = true;
          http-port = sandbox.expose.auth.port;

          # On the management interface (port 9000), which the reverse proxy doesn't forward.
          metrics-enabled = true;

          proxy-headers = "xforwarded";
          # Only homebase's reverse proxy may set the client address; a direct LAN client can't fake it.
          proxy-trusted-addresses = self.inventory.homebase.ip;
        };

        realmFiles = [
          config.sops.templates."realms/logseq".path
          config.sops.templates."realms/krsnik".path
        ];
      };
    };

    nixosModules.keycloak = self.lib.sandbox "keycloak" ({
      topology.name = "Keycloak";

      vm = {
        memorySize = 1536;
        cpuWeight = 400;
        # No persistent volume: the database is rebuilt from the realm files on every start.
        volumes.tmp-var = {
          mountPoint = "/var";
          size = 2 * 1024;
        };
      };

      expose.auth = {
        port = 80;
        public = true;
        vhost.extraConfig = ''
          client_max_body_size 0M;
        '';
      };

      secrets.entries = {
        "database/password".random = true;
        "realms/logseq/users/kristian/password" = { };
        "realms/logseq/users/kristian/totp" = { };
      };

      nixos = self.nixosModules.service-keycloak;
    });
  };
}

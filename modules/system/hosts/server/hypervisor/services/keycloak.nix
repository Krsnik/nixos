{ inputs, self, ... }:
let
  subdomain = "auth";
  domain = "krsnik.at";
  port = 80;
  public = true;

in
{
  flake = {
    nixosModules.service-keycloak = { config, ... }: {
      topology.self.services.keycloak.name = "Keycloak";

      imports = [
        inputs.sops-nix.nixosModules.default
        self.nixosModules.firewall-from
      ];

      sops = {
        useSystemdActivation = true;

        defaultSopsFile = self.lib.rootPath "secrets/services/keycloak.sops.yaml";
        secrets = {
          "database/password" = { };
          "realms/logseq/users/kristian/password" = { };
          "realms/logseq/users/kristian/totp" = { };
        };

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
            # Declaring any scope stops Keycloak from creating its built-in
            # ones, so basic/profile/email are here with the claims Logseq
            # reads (sub, preferred_username, email, email_verified).
            clientScopes =
              let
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
              in
              [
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
                # What the sync worker's REST API and MCP check for.
                (scope "logseq/read" [ ])
                (scope "logseq/write" [ ])
                (scope "offline_access" [ ])
              ];
            users = [
              {
                # Keycloak's DB is wiped on every VM restart (tmp-var);
                # A fixed id keeps the token's `sub` stable, which the Logseq sync server keys graphs by.
                id = "c1c76ed6-8dbf-41a4-a3c4-44213d86baef";
                enabled = true;
                firstName = "Kristian";
                lastName = "Krsnik";
                username = "kristian";
                email = "kristian@krsnik.at";
                # For the apps' offline_access. On the user itself: a realm
                # import ignores composites given in `defaultRole`.
                realmRoles = [ "offline_access" ];
                credentials = [
                  {
                    type = "password";
                    temporary = false;
                    value = config.sops.placeholder."realms/logseq/users/kristian/password";
                  }
                  {
                    # MFA, declaratively. The browser login asks for a code whenever a user has one. See docs/services/keycloak.md.
                    type = "otp";
                    userLabel = "authenticator";
                    secretData = builtins.toJSON {
                      value = config.sops.placeholder."realms/logseq/users/kristian/totp";
                    };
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
            ];
          };
          owner = config.systemd.services.keycloak.serviceConfig.User;
        };
      };

      # Only for homebase's reverse proxy (firewall-from).
      networking.firewall.allowedTCPPortsFrom.${self.inventory.homebase.ip} = [ port ];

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
          hostname = "${subdomain}.${domain}";

          http-enabled = true;
          http-port = port;

          proxy-headers = "xforwarded";
          # Only homebase's reverse proxy may set the client address; a direct LAN client can't fake it.
          proxy-trusted-addresses = self.inventory.homebase.ip;
        };

        realmFiles = [ config.sops.templates."realms/logseq".path ];
      };
    };

    nixosModules.keycloak = {
      imports = [
        self.nixosModules.microvm-services
        self.nixosModules.reverse-proxy-vhosts
      ];

      microvm-services = {
        keycloak = {
          memorySize = 2560;
          modules = [
            self.nixosModules.service-keycloak
          ];
          volumes = {
            tmp-var = {
              mountPoint = "/var";
              size = 2 * 1024;
            };
          };
        };
      };

      reverse-proxy.virtualHosts."${subdomain}.${domain}" = {
        inherit public;
        topologyService = "keycloak";

        locations."/" = {
          proxyPass = "http://${self.inventory.keycloak.ip}:${toString port}";
          recommendedProxySettings = true;
        };

        extraConfig = ''
          client_max_body_size 0M;
        '';
      };
    };
  };
}

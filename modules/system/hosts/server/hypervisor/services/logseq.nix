{ inputs, self, ... }: {
  flake = {
    nixosModules.logseq = self.lib.sandbox "logseq" ({
      topology.name = "Logseq";

      vm = {
        memorySize = 2560;
        volumes.tmp-var = {
          mountPoint = "/var";
          size = 5 * 1024;
        };
      };

      expose = {
        web = {
          subdomain = "notes";
          port = 8080;
          public = true;
          vhost.extraConfig = ''
            client_max_body_size 0M;
          '';
        };
        sync = {
          subdomain = "sync.notes";
          port = 8081;
          public = true;
          websockets = true;
          vhost = {
            # The sync websocket can sit idle for long (no client-side ping);
            # nginx would drop it after the default 60s.
            locations."/".extraConfig = ''
              proxy_read_timeout 3600s;
            '';
            extraConfig = ''
              client_max_body_size 0M;
            '';
          };
        };
        publish = {
          subdomain = "blog";
          port = 8082;
          public = true;
          vhost.extraConfig = ''
            client_max_body_size 0M;
          '';
        };
      };

      persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:42bf9084-4ef0-4b2a-a48b-86d811451b27";
      persist.volume = {
        uuid = "8d02e252-16eb-4925-a184-7ae45f052fe4";
        mountPoint = "/var/lib/logseq";
        services = [
          "logseq-sync-worker"
          "logseq-publish"
        ];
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
          inherit (sandbox.expose) web sync publish;
          dataRoot = sandbox.persist.volume.mountPoint;
          oidc = rec {
            oidcIssuer = "https://${(self.lib.configOf "keycloak").services.keycloak.settings.hostname}/realms/logseq";
            oidcClientId = "logseq";
            oidcJwksUrl = "${oidcIssuer}/protocol/openid-connect/certs";
          };
        in
        {

          imports = [
            inputs.logseq.nixosModules.logseq-webapp
            inputs.logseq.nixosModules.logseq-sync-worker
            inputs.logseq.nixosModules.logseq-publish
          ];

          users = {
            users.logseq = {
              isSystemUser = true;
              description = "Logseq user";
              group = config.users.groups.logseq.name;
            };

            groups.logseq = { };
          };

          services.logseq-webapp = {
            enable = true;

            port = web.port;
            plugins = self.lib.logseqPlugins pkgs;
            clientConfig = {
              inherit (oidc) oidcIssuer;

              cognitoClientId = oidc.oidcClientId;
              # The web app's own nginx answers POST /file-sync/user_info.
              apiDomain = web.fqdn;
              syncUrl = "https://${sync.fqdn}";
              publishUrl = "https://${publish.fqdn}";
            };
          };

          services.logseq-sync-worker = {
            enable = true;

            inherit (oidc) oidcIssuer oidcClientId oidcJwksUrl;

            port = sync.port;
            user = config.users.users.logseq.name;
            dataDir = "${dataRoot}/sync-worker";
            # MCP clients check the OAuth metadata against the URL they use.
            publicUrl = "https://${sync.fqdn}";
          };

          services.logseq-publish = {
            enable = true;

            inherit (oidc) oidcIssuer oidcClientId oidcJwksUrl;

            port = publish.port;
            user = config.users.users.logseq.name;
            dataDir = "${dataRoot}/publish-worker";
          };
        };
    });
  };
}

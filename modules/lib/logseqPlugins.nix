{ inputs, lib, ... }: {
  # The Logseq plugins, for both the desktop app and the web app.
  # The names are the plugins' IDs: they name the settings files in ~/.logseq/settings, so renaming one loses its settings.
  flake.lib.logseqPlugins =
    pkgs:
    lib.mapAttrs
      (
        id:
        {
          repo,
          version,
          asset,
          hash,
          # Runs in the app's own origin; from the plugin's manifest in github.com/logseq/marketplace.
          effect ? false,
          settings ? { },
        }:
        {
          inherit settings;
          package = inputs.logseq.lib.mkLogseqPlugin pkgs {
            inherit
              id
              version
              hash
              effect
              ;
            url = "https://github.com/${repo}/releases/download/v${version}/${asset}.zip";
          };
        }
      )
      {
        degrande-bullet-threading = {
          repo = "mugpet/logseq-db-degrande-bullet-threading";
          version = "0.3.14";
          asset = "logseq-db-degrande-bullet-threading";
          hash = "sha256-C1OaV9xTyQJTE9AN6yZfAS84CxOrr+p0eooh6grumqI=";
          effect = true;
        };
        logseq-better-graph = {
          repo = "vivanotica/logseq-better-graph";
          version = "0.1.3";
          asset = "logseq-better-graph-v0.1.3";
          hash = "sha256-dCCW+FQwMFKrKbjyizbld3MA7uFTueb2V/GeF098hwc=";
        };
        logseq-journals-calendar = {
          repo = "xyhp915/logseq-journals-calendar";
          version = "0.11.1";
          asset = "logseq-journals-calendar-v0.11.1";
          hash = "sha256-dhpBnTnR0YDBMByx67lPL1WyZQRHOxX8BHt5hhmyJck=";
        };
        logseq-kanban-plugin = {
          repo = "benjypng/logseq-kanban-plugin";
          version = "3.8.1";
          asset = "logseq-kanban-plugin";
          hash = "sha256-yvNyuNzt7I8Z9xMVcE2Y/73rE9X4zyv5e2mJMo/MJeQ=";
          effect = true;
        };
        logseq-link-preview = {
          repo = "pengx17/logseq-plugin-link-preview";
          version = "2.3.0";
          asset = "logseq-plugin-link-preview-2.3.0";
          hash = "sha256-jb/diTY9wuenRQrOHe3d4udvuiIhxJotiKzi62xJ6co=";
          effect = true;
        };
        logseq-query-builder = {
          repo = "hdansou/logseq-query-builder";
          version = "1.1.0";
          asset = "logseq-query-builder";
          hash = "sha256-Ip4mCZ8Ev6H/9ounoYg/bxUCusfoVKc6kqzv42Q7V6U=";
        };
        logseq-tabs = {
          repo = "pengx17/logseq-plugin-tabs";
          version = "1.19.4";
          asset = "logseq-plugin-tabs-1.19.4";
          hash = "sha256-E/d5reLv/sfrNgJ5LxdnMnDbHCfNTzmu6s+A1DxLXAs=";
          effect = true;
        };
      }
    // {
      # Our own, packaged by its flake.
      constellation.package = inputs.constellation.packages.${pkgs.stdenv.hostPlatform.system}.default;
    };
}

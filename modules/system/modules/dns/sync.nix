{ self, ... }: {
  flake = {
    # The dynamic DNS lookup (api.ipify.org, see octodns/dns_sync.py) is on blocky's blocklists; dns-sync's host
    # resolves through blocky.
    nixosModules.blocky = { config, lib, ... }: {
      # Inline list: blocky reads a source with a newline as entries, not a file or URL.
      services.blocky.settings.blocking.allowlists = lib.mkAfter (
        lib.mapAttrs (_: _: [ "api.ipify.org\n" ]) config.services.blocky.settings.blocking.denylists
      );
    };

    # Syncs the managed zones with Cloudflare through octodns: whatever is not declared gets deleted.
    nixosModules.dns-sync =
      {
        config,
        lib,
        options,
        pkgs,
        ...
      }:
      let
        cfg = config.dns.sync;

        hosts = lib.attrValues self.nixosConfigurations;
        declaredZones = lib.unique (
          lib.concatMap (host: lib.attrNames (host.config.dns.zones or { })) hosts
        );
        # The longest declared or managed zone containing a fully qualified name, or null.
        zoneOf =
          fqdn:
          lib.findFirst (zone: fqdn == zone || lib.hasSuffix ".${zone}" fqdn) null (
            lib.sort (a: b: lib.stringLength a > lib.stringLength b) (lib.unique (declaredZones ++ cfg.zones))
          );

        # CAA: only the CAs that some host's ACME certificates come from may issue, at the apex of the longest declared
        # or managed zone containing the certificate's name. Derived here, not in dns.zones: there it would recurse on
        # its own zones.
        caaRecords = lib.concatMap (
          cert:
          let
            # CAA identities of the ACME directories in use; an unknown one fails evaluation instead of locking the CA out.
            caa =
              {
                "https://acme-v02.api.letsencrypt.org/directory" = "letsencrypt.org";
                "https://acme-staging-v02.api.letsencrypt.org/directory" = "letsencrypt.org";
              }
              .${cert.server} or (throw "dns.sync: no CAA identity known for the ACME server ${cert.server}");
          in
          map (
            domain:
            # A name in no known zone can't be managed, so there is nowhere to publish its CAA.
            lib.optionalAttrs (zoneOf domain != null) {
              ${zoneOf domain} = lib.listToAttrs [
                (lib.nameValuePair "" {
                  CAA.values = [
                    {
                      flags = 0;
                      tag = "issue";
                      value = caa;
                    }
                  ];
                })
              ];
            }
          ) ([ cert.domain ] ++ cert.extraDomainNames)
        ) (lib.concatMap (host: lib.attrValues host.config.security.acme.certs) hosts);

        # Merged with the module system: values from all hosts are concatenated, a differing ttl conflicts loudly.
        # "@" becomes octodns' "" as a separate definition, so records under both spellings merge instead of one winning.
        zones =
          (lib.evalModules {
            modules = [
              { options.zones = lib.mkOption { inherit (options.dns.zones) type; }; }
            ]
            ++ map (host: {
              zones = lib.mapAttrs (
                _: names:
                lib.mkMerge [
                  (removeAttrs names [ "@" ])
                  (lib.optionalAttrs (names ? "@") (lib.listToAttrs [ (lib.nameValuePair "" names."@") ]))
                ]
                # Unset options (a type, a ttl) are null and would conflict with another host's value.
              ) (lib.filterAttrsRecursive (_: value: value != null) host.config.dns.zones or { });
            }) hosts
            ++ map (zones: { inherit zones; }) caaRecords;
          }).config.zones;

        # Stands in for the dynamic IP in the zone files, so they validate; the dynamic-ipv4 processor replaces it.
        placeholder = "192.0.2.1";
        isDynamic = lib.isAttrs;

        # octodns' YAML format; single-valued types take `value`, the rest `values`.
        toOctodns = lib.mapAttrs (
          _name: records:
          lib.mapAttrsToList (
            type: record:
            {
              inherit type;
              octodns = lib.recursiveUpdate (lib.optionalAttrs (record.ttl == null) {
                cloudflare.auto-ttl = true;
              }) record.octodns;
            }
            // lib.optionalAttrs (record.ttl != null) { inherit (record) ttl; }
            // (
              if record ? value then
                { inherit (record) value; }
              else if type == "A" && lib.any isDynamic record.values then
                # Marked, so the processor only touches these records.
                {
                  values = lib.unique (map (value: if isDynamic value then placeholder else value) record.values);
                  octodns =
                    lib.recursiveUpdate (lib.optionalAttrs (record.ttl == null) {
                      cloudflare.auto-ttl = true;
                    }) record.octodns
                    // {
                      dns-sync.dynamic = true;
                    };
                }
              else
                { values = lib.unique record.values; }
            )
          ) (lib.filterAttrs (_: record: record != null) records)
        );

        # The IP is looked up on this host, so dynamic values may only come from hosts behind the same connection
        # (the same `site` in the inventory).
        site = self.inventory.${config.networking.hostName}.site or null;
        otherDynamicHosts =
          lib.filter
            (
              host:
              lib.any (names: lib.any (types: lib.any isDynamic (types.A.values or [ ])) (lib.attrValues names)) (
                lib.attrValues host.config.dns.zones or { }
              )
            )
            (
              lib.attrValues (
                lib.filterAttrs (
                  name: _:
                  name != config.networking.hostName && (site == null || self.inventory.${name}.site or null != site)
                ) self.nixosConfigurations
              )
            );

        zonesDir = pkgs.linkFarm "dns-sync-zones" (
          map (zone: {
            name = "${zone}.yaml";
            path = pkgs.writeText "${zone}.yaml" (builtins.toJSON (toOctodns zones.${zone}));
          }) cfg.zones
        );

        configFile = pkgs.writeText "dns-sync.yaml" (
          builtins.toJSON {
            providers = {
              config = {
                class = "octodns.provider.yaml.YamlProvider";
                directory = "${zonesDir}";
                enforce_order = false;
                # TXT values as they appear in DNS; octodns escapes `;` itself.
                escaped_semicolons = false;
              };
              cloudflare = {
                class = "octodns_cloudflare.CloudflareProvider";
                token = "env/CLOUDFLARE_TOKEN";
                # Page rules are not DNS and would need more permissions.
                pagerules = false;
              };
            };
            processors = {
              # Written by ACME DNS-01 validations while they run.
              acme-challenge = {
                class = "octodns.processor.filter.NameRejectlistFilter";
                rejectlist = [ "/^_acme-challenge(\\.|$)/" ];
              };
              # Cloudflare's own nameservers.
              root-ns.class = "octodns.processor.filter.IgnoreRootNsFilter";
              # From octodns/dns_sync.py: one IP lookup per run, a failed one aborts the run.
              dynamic-ipv4 = {
                class = "dns_sync.DynamicIpv4";
                inherit placeholder;
              };
              # Also from octodns/dns_sync.py: TLSA only if it includes the key the mailserver serves.
              dane-guard.class = "dns_sync.DaneGuard";
            };
            zones = lib.genAttrs (map (zone: "${zone}.") cfg.zones) (zone: {
              sources = [ "config" ];
              processors = [
                "acme-challenge"
                "root-ns"
                "dynamic-ipv4"
                "dane-guard"
              ];
              targets = [ "cloudflare" ];
            });
          }
        );
      in
      {
        imports = [ self.nixosModules.dns-zones ];

        options.dns.sync = {
          zones = lib.mkOption {
            type = with lib.types; listOf str;
            description = "Zones to manage. Records in other zones are ignored, records in these not declared deleted.";
          };

          tokenFile = lib.mkOption {
            type = lib.types.str;
            description = "Cloudflare API token with DNS edit permission for the zones.";
          };

          apply = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Write to Cloudflare. Off, the timer only logs the plan.";
          };

          interval = lib.mkOption {
            type = lib.types.str;
            # Also the dynamic DNS updater: a changed IP is published within ~5 minutes.
            default = "*:0/5";
            example = "hourly";
            description = "When to sync, as a systemd calendar expression (`man systemd.time`).";
          };

          package = lib.mkOption {
            type = lib.types.package;
            readOnly = true;
            description = "`dns-sync plan|apply [--force]|validate|dump <zone> <dir>` with this host's config; reads CLOUDFLARE_TOKEN.";
          };
        };

        config = {
          assertions = [
            {
              assertion = otherDynamicHosts == [ ];
              message = "dynamic A values are declared on ${
                lib.concatMapStringsSep ", " (host: host.config.networking.hostName) otherDynamicHosts
              }, but the IP is looked up on ${config.networking.hostName}, which runs dns-sync and isn't on the same `site` (inventory).";
            }
          ];

          dns.sync.package = pkgs.writeShellApplication {
            name = "dns-sync";
            runtimeInputs = [
              (pkgs.octodns.withProviders (_: [
                pkgs.octodns-providers.cloudflare
              ]))
              # dane-guard reads the served key's hash.
              pkgs.openssl
            ];
            text = ''
              # Our own octodns processors.
              export PYTHONPATH=${self.lib.rootPath "modules/system/modules/dns/octodns"}''${PYTHONPATH:+:$PYTHONPATH}
              config=${configFile}
              command=''${1:-plan}
              shift || true
              case "$command" in
                # Extra arguments go to octodns-sync, e.g. --force for a plan over the safety thresholds.
                plan) exec octodns-sync --config-file "$config" "$@" ;;
                apply) exec octodns-sync --config-file "$config" --doit "$@" ;;
                # Offline: checks the config and the records, the token is never used.
                validate) CLOUDFLARE_TOKEN=''${CLOUDFLARE_TOKEN:-unused} exec octodns-validate --config-file "$config" ;;
                dump) exec octodns-dump --config-file "$config" --output-dir "$2" "$1." cloudflare ;;
                *) echo "usage: dns-sync [plan|apply [--force]|validate|dump <zone> <dir>]" >&2; exit 2 ;;
              esac
            '';
          };

          systemd.services.dns-sync = {
            startAt = cfg.interval;
            wants = [ "network-online.target" ];
            after = [ "network-online.target" ];
            serviceConfig = {
              Type = "oneshot";
              DynamicUser = true;
              LoadCredential = "token:${cfg.tokenFile}";
            };
            script = ''
              CLOUDFLARE_TOKEN=$(< "$CREDENTIALS_DIRECTORY/token")
              export CLOUDFLARE_TOKEN
              exec ${lib.getExe cfg.package} ${if cfg.apply then "apply" else "plan"}
            '';
          };
        };
      };
  };

  perSystem = { lib, system, ... }: {
    # Every zone any host declares records for, managed or not, checked offline: unknown types, malformed values.
    checks = lib.optionalAttrs (system == "x86_64-linux") {
      dns-zones =
        let
          homebase = self.nixosConfigurations.homebase;
          # Managed ones too: CAA records may fall into a zone nobody declares records in directly.
          declared = lib.unique (
            homebase.config.dns.sync.zones
            ++ lib.concatMap (host: lib.attrNames (host.config.dns.zones or { })) (
              lib.attrValues self.nixosConfigurations
            )
          );
          sync =
            (homebase.extendModules {
              modules = [ { dns.sync.zones = lib.mkForce declared; } ];
            }).config.dns.sync.package;
        in
        homebase.pkgs.runCommand "dns-zones" { } ''
          ${lib.getExe sync} validate
          touch $out
        '';
    };
  };
}

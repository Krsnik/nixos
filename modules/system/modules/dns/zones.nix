{
  flake = {
    # DNS records, contributed by the modules that need them (a mailserver its MX, SPF, ...) on any host.
    # dns-sync (on one host) collects them from all nixosConfigurations and syncs the zones it manages.
    nixosModules.dns-zones =
      { lib, ... }:
      let
        inherit (lib) mkOption types;
        common = {
          ttl = mkOption {
            type = types.nullOr types.ints.positive;
            default = null;
            description = "TTL in seconds; null uses Cloudflare's automatic TTL.";
          };
          octodns = mkOption {
            type = types.attrsOf types.anything;
            default = { };
            description = "octodns record options, e.g. `cloudflare.proxied = true`.";
          };
        };
        # One target per name: two modules naming different ones conflict, the same one merges.
        single = types.submodule {
          options = common // {
            value = mkOption {
              type = types.str;
              description = "The target, a fully qualified name with trailing dot.";
            };
          };
        };
        # An A value can instead be the current public IPv4 of the host running dns-sync.
        address = types.submodule {
          options = common // {
            values = mkOption {
              type = types.listOf (
                types.either types.str (
                  types.submodule {
                    options.dynamic = mkOption {
                      type = types.enum [ true ];
                      description = ''
                        This host's current public IPv4, looked up on every sync (dynamic DNS).
                        Only the host running dns-sync may use it.
                      '';
                    };
                  }
                )
              );
              description = "IPv4 addresses, or `{ dynamic = true; }` for the current public one.";
            };
          };
        };
        # Values from different modules are concatenated (duplicates removed when synced).
        multi = types.submodule {
          options = common // {
            values = mkOption {
              type = types.listOf types.anything;
              description = "Values in octodns' format: strings, or attrsets for MX, SRV, CAA, TLSA, ...";
            };
          };
        };
        # name -> type -> record.
        recordsType = types.attrsOf (
          types.submodule {
            # Every other record type takes a list.
            freeformType = types.attrsOf multi;
            options =
              # The types octodns allows only one value for.
              lib.genAttrs [ "ALIAS" "CNAME" "DNAME" ] (
                _:
                mkOption {
                  type = types.nullOr single;
                  default = null;
                }
              )
              // {
                A = mkOption {
                  type = types.nullOr address;
                  default = null;
                };
              };
          }
        );
      in
      {
        key = "dns-zones";

        options.dns.zones = lib.mkOption {
          # zone -> name ("@" or "" for the apex) -> type -> record.
          type = types.attrsOf recordsType;
          default = { };
          example = {
            "example.com"."@".MX.values = [
              {
                preference = 10;
                exchange = "mail.example.com.";
              }
            ];
          };
          description = "DNS records: `<zone>.<name>.<type>`, `\"@\"` (or `\"\"`, octodns' spelling) is the zone's apex.";
        };
      };
  };
}

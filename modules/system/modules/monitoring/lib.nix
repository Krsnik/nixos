{ lib, ... }: {
  # Pure functions behind the monitoring server. Every machine declares what it offers (nixosModules.monitored);
  # these turn the declarations of all machines into Prometheus scrape configs, blackbox probe jobs and rule groups.
  # They know nothing about NixOS evaluation beyond `machine`, so tests can feed them plain attrsets.
  flake.lib.monitoring = rec {
    # The declarations of one machine, from its NixOS config.
    machine = config: {
      inherit (config.monitoring)
        address
        host
        mayBeOff
        scrape
        probes
        rules
        logRules
        dashboards
        builtDashboards
        logs
        internetProbe
        ;
    };

    # Whether a monitoring server runs anywhere: the `monitoring` sandbox, enabled on some host.
    serverEnabled =
      nixosConfigurations:
      lib.any (host: host.config.sandboxes.monitoring.enable or false) (
        lib.attrValues nixosConfigurations
      );

    # Every host and microVM that imports nixosModules.monitored, by name.
    machines =
      nixosConfigurations:
      let
        declared = name: config: lib.optionalAttrs (config ? monitoring) { ${name} = machine config; };
      in
      lib.concatMapAttrs (
        name: host:
        declared name host.config
        // lib.concatMapAttrs (vmName: vm: declared vmName vm.config.config) (
          host.config.microvm.vms or { }
        )
      ) nixosConfigurations;

    # One scrape config per job. Each target is labelled with its machine (`instance`) and the host it runs on,
    # so a guest's metrics line up with its hypervisor's; the path is per target, so machines may differ in it.
    scrapeConfigs =
      machines:
      let
        targets = lib.concatLists (
          lib.mapAttrsToList (
            name: m:
            lib.mapAttrsToList (job: scrape: {
              inherit job;
              inherit (scrape) honorLabels;
              targets = [ "${m.address}:${toString scrape.port}" ];
              labels = {
                instance = name;
                inherit (m) host;
                __metrics_path__ = scrape.path;
              };
            }) m.scrape
          ) machines
        );
      in
      lib.mapAttrsToList (
        job: jobTargets:
        {
          job_name = job;
          static_configs = map (target: { inherit (target) targets labels; }) jobTargets;
        }
        // lib.optionalAttrs (lib.any (target: target.honorLabels) jobTargets) { honor_labels = true; }
      ) (lib.groupBy (target: target.job) targets);

    # One scrape job per blackbox module, sent through the exporter at `exporter` (host:port).
    # `probe` names what is probed (the vhost, "internet-..."), `instance` the machine that declared it.
    probeConfigs =
      { machines, exporter }:
      let
        probes = lib.concatLists (
          lib.mapAttrsToList (
            name: m:
            lib.mapAttrsToList (probe: p: {
              inherit (p) module;
              targets = [ p.target ];
              labels = {
                inherit probe;
                instance = name;
                inherit (m) host;
              };
            }) m.probes
          ) machines
        );
      in
      lib.mapAttrsToList (module: moduleProbes: {
        job_name = "probe-${module}";
        metrics_path = "/probe";
        params.module = [ module ];
        static_configs = map (p: { inherit (p) targets labels; }) moduleProbes;
        relabel_configs = [
          {
            source_labels = [ "__address__" ];
            target_label = "__param_target";
          }
          {
            source_labels = [ "__param_target" ];
            target_label = "target";
          }
          {
            target_label = "__address__";
            replacement = exporter;
          }
        ];
      }) (lib.groupBy (p: p.module) probes);

    # What several machines declare under the same name (every agent the node rules, every PostgreSQL machine its
    # dashboard) is kept once, by name; the same name with a different value is a mistake, not something to merge.
    declaredOnce =
      what: declarationsOf: machines:
      lib.mapAttrs (
        name: values:
        if lib.length (lib.unique values) > 1 then
          throw "monitoring: the ${what} ${name} is declared differently on several machines."
        else
          lib.head values
      ) (lib.zipAttrs (map declarationsOf (lib.attrValues machines)));

    ruleGroups =
      groupsOf: machines:
      lib.mapAttrsToList (name: rules: { inherit name rules; }) (
        declaredOnce "rule group" groupsOf machines
      );

    # Community dashboards by name.
    dashboards = declaredOnce "dashboard" (m: m.dashboards);

    # Dashboards built in Nix by name.
    builtDashboards = declaredOnce "dashboard" (m: m.builtDashboards);

    # The machines whose journal reaches Loki, i.e. that may push to it.
    logSources =
      machines: lib.mapAttrsToList (_: m: m.address) (lib.filterAttrs (_: m: m.logs) machines);

    # The machines that probe their own internet and push the results, i.e. that may remote-write to Prometheus.
    metricSources =
      machines:
      lib.mapAttrsToList (_: m: m.address) (
        lib.filterAttrs (_: m: m.internetProbe.enable or false) machines
      );
  };
}

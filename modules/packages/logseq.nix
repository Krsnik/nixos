{ self, lib, ... }: {
  systems = lib.systems.flakeExposed;

  perSystem = { inputs', ... }: {
    # The desktop app, pointed at our Logseq instance: Keycloak sign-in (device
    # flow) and our sync/publish servers. It can't be configured at runtime,
    # so the web app's clientConfig is baked in.
    packages.logseq = inputs'.logseq.packages.logseq.override {
      clientConfig =
        lib.filterAttrs (_: value: value != null)
          self.nixosConfigurations.hypervisor.config.microvm.vms.logseq.config.config.services.logseq-webapp.clientConfig;
    };
  };
}

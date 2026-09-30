{ self, lib, ... }: {
  systems = lib.systems.flakeExposed;

  perSystem = { inputs', ... }: {
    # The Android app, pointed at our Logseq instance.
    # It can't be configured at runtime, so the web app's clientConfig is baked in.
    # Unsigned: see docs/services/logseq.md.
    packages.logseq-android = inputs'.logseq.packages.logseq-android.override {
      clientConfig =
        lib.filterAttrs (_: value: value != null)
          self.nixosConfigurations.hypervisor.config.microvm.vms.logseq.config.config.services.logseq-webapp.clientConfig;
    };
  };
}

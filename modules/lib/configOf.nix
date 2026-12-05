{ lib, self, ... }: {
  flake = {
    # The NixOS config of a host or microVM by name, wherever the microVM runs: for reading values another machine defines (its hostname, ports) instead of repeating them.
    lib.configOf =
      name:
      let
        hosts = lib.filterAttrs (
          _: host: host.config.microvm.vms or { } ? ${name}
        ) self.nixosConfigurations;
      in
      self.nixosConfigurations.${name}.config or (
        if hosts == { } then
          throw "configOf: no host or microVM named ${name}"
        else if lib.length (lib.attrNames hosts) > 1 then
          throw "configOf: microVM ${name} runs on several hosts (${lib.concatStringsSep ", " (lib.attrNames hosts)}), so its config is ambiguous"
        else
          (lib.head (lib.attrValues hosts)).config.microvm.vms.${name}.config.config
      );
  };
}

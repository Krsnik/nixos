{ lib, ... }: {
  # The RAM of a NixOS configuration's machine in MiB, from its facter report (`just facter <host>`); 0 without one.
  flake.lib.hostMemory =
    config:
    if !config.hardware.facter.enable then
      0
    else
      lib.foldl' (total: resource: total + resource.range) 0 (
        lib.filter (resource: resource.type == "phys_mem") (
          lib.concatMap (memory: memory.resources or [ ]) (
            config.hardware.facter.report.hardware.memory or [ ]
          )
        )
      )
      / 1024
      / 1024;
}

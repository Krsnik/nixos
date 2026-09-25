{ inputs, lib, ... }:
{
  systems = lib.systems.flakeExposed;

  # Built in ./logseq-flake; re-exported here so `nix build path:.#logseq`
  # keeps working. Its checks stay over there on purpose — they boot VMs and
  # build an Android SDK, which has no business in this flake's `nix flake check`.
  perSystem =
    { system, ... }:
    {
      packages = inputs.logseq.packages.${system} or { };
    };
}

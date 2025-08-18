{
  inputs,
  system,
}:
{ ... }:
{
  imports = [
    (import ./moduleArgs.nix { inherit inputs system; })
  ]
  ++ (import ./modules.nix { inherit inputs; });
}

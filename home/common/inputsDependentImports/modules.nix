{ inputs }:
with inputs;
[
  impermanence.nixosModules.home-manager.impermanence
  spicetify.homeManagerModules.default
  nix-index-database.homeModules.nix-index
]

{
  description = "Kris' NixOS Configurations";

  # Follows for nested inputs named like one of ours are kept up to date by `just follow` (flake-edit);
  # exceptions are in flake-edit.toml. modules/checks.nix checks that no follows are missing and every input is used.
  inputs = {

    import-tree.url = "github:denful/import-tree";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      # Named differently from ours, so `just follow` does not catch it.
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    flake-parts-lib-module = {
      url = "github:meallia/flake-parts-lib-module";
      inputs.flake-parts.follows = "flake-parts";
    };

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    preservation.url = "github:nix-community/preservation";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-topology = {
      url = "github:oddlama/nix-topology";
      inputs = {
        flake-parts.follows = "flake-parts";
        nixpkgs.follows = "nixpkgs";
      };
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nur = {
      url = "github:nix-community/NUR";
      inputs = {
        flake-parts.follows = "flake-parts";
        nixpkgs.follows = "nixpkgs";
      };
    };

    vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    spicetify = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:Mic92/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    wallpaper = {
      url = "github:lunik1/nix-wallpaper";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        # Only used for its own checks; "" points it at this flake instead of fetching it.
        pre-commit-hooks.follows = "";
      };
    };

    # NOTE: Don't overwrite nixpkgs to ensure stability
    mailserver = {
      url = "gitlab:simple-nixos-mailserver/nixos-mailserver/nixos-26.05";
      inputs = {
        # Only used for its own checks and non-flake use; "" points them at this flake instead of fetching them.
        git-hooks.follows = "";
        flake-compat.follows = "";
      };
    };

    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        # Only used for non-flake use; "" points it at this flake instead of fetching it.
        flake-compat.follows = "";
      };
    };

    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    logseq = {
      url = "git+https://git.krsnik.at/kristian/logseq-flake";
      inputs = {
        import-tree.follows = "import-tree";
        flake-parts.follows = "flake-parts";
        # NOTE: Not following nixpkgs (nor nixpkgs-unstable, its pipeline tests its own lock): the sync worker needs a wrangler whose workerd supports its compatibility date, and 26.05's is too old.
      };
    };

    claude-code = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ponytail = {
      url = "github:DietrichGebert/ponytail";
      flake = false;
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}

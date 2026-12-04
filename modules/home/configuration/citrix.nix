{ inputs, self, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    # The tarball can't be fetched (Citrix EULA), see the requireFile message of citrix-workspace for how to add it
    # to the store before building.
    homeModules.citrix = { pkgs, ... }: {
      imports = [
        self.homeModules.insecure
        self.homeModules.unfree
      ];

      allowedUnfreePackageNames = [
        "citrix-workspace"
        # 26.11 checks the license on the Citrix tarball (requireFile) separately.
        "linuxx64"
      ];

      allowedInsecurePackages = [
        "libsoup-2.74.3"
      ];

      home.packages = [ pkgs.citrix-workspace ];
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      # Settings (wfclient.ini, All_Regions.ini), stores/accounts and trusted certificates.
      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".ICAClient"
        ];
      };
    };
  };
}

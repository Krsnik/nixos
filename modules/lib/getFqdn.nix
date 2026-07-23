{ inputs, lib, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.getFqdn =
      url:
      let
        # Remove protocol prefix
        withoutProtocol =
          if lib.hasInfix "://" url then
            lib.substring (
              lib.stringLength (lib.elemAt (lib.splitString "://" url) 0) + 3
            ) (lib.stringLength url) url
          else
            url;
        # Get the first part after protocol (before first /)
        domainWithPort = lib.head (lib.splitString "/" withoutProtocol);
        # Remove port if present
        domain = lib.head (lib.splitString ":" domainWithPort);
      in
      domain;
  };
}

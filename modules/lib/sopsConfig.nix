{ self, lib, ... }:
let
  inherit (self) inventory;

  # Every machine that decrypts secrets, by its sops identity's name: the hosts and the microVMs they run.
  machines = lib.concatMapAttrs (
    host: system:
    {
      ${host} = system.config;
    }
    // lib.mapAttrs (_: vm: vm.config.config) (system.config.microvm.vms or { })
  ) self.nixosConfigurations;

  # The sops files in the repository, by path, e.g. "secrets/hosts/pc.sops.yaml". Only their names are read.
  files =
    let
      walk =
        dir:
        lib.concatLists (
          lib.mapAttrsToList (
            name: type:
            if type == "directory" then
              walk "${dir}/${name}"
            else
              lib.optional (lib.hasSuffix ".sops.yaml" name) "${dir}/${name}"
          ) (builtins.readDir "${self}/${dir}")
        );
    in
    walk "secrets";

  # Declared readers, from every host's sops-readers (its own and its microVMs'); also files that don't exist yet.
  declared = lib.zipAttrsWith (_: lib.concatLists) (
    lib.mapAttrsToList (_: system: system.config.sops-readers or { }) self.nixosConfigurations
  );
  allFiles = lib.unique (files ++ lib.attrNames declared);

  # sopsFile values are store paths (lib.rootPath); map them back to the repository path.
  # Attribute names can't carry store path context, so it is dropped on both sides; only the paths are compared.
  storePathOf = path: builtins.unsafeDiscardStringContext (toString path);
  byStorePath = lib.listToAttrs (
    map (file: lib.nameValuePair (storePathOf (self.lib.rootPath file)) file) files
  );

  # The files each machine's sops-nix reads.
  usedBy = lib.mapAttrs (
    machine: config:
    lib.unique (
      map (
        secret:
        byStorePath.${storePathOf secret.sopsFile}
        or (throw "lib.sopsConfig: ${machine}'s secret ${secret.name} comes from ${toString secret.sopsFile}, which is no file under secrets/ (use lib.rootPath)")
      ) (lib.attrValues (config.sops.secrets or { }))
    )
  ) machines;

  # Who reads each file, besides the admins.
  readers =
    file:
    lib.sort lib.lessThan (
      lib.unique (
        lib.attrNames (lib.filterAttrs (_: used: lib.elem file used) usedBy) ++ declared.${file} or [ ]
      )
    );

  ageOf =
    machine:
    inventory.${machine}.age
      or (throw "lib.sopsConfig: ${machine} reads sops secrets but has no `age` identity in the inventory");

  admins = lib.attrNames inventory.adminAgeKeys;
  identities = lib.unique (lib.concatMap readers allFiles);
  escape = lib.replaceStrings [ "." ] [ "\\." ];
in
{
  perSystem = { pkgs, ... }: {
    # .sops.yaml must be what the flake generates (`just secrets-sync`), and every machine's age identity must belong to
    # its ssh host key, or its secrets would be encrypted for a key it doesn't have.
    checks.sops-config =
      let
        pinned = lib.filterAttrs (_: machine: machine ? age && machine ? sshHostKey) inventory;
      in
      pkgs.runCommand "check-sops-config"
        {
          nativeBuildInputs = [
            pkgs.ssh-to-age
            pkgs.diffutils
          ];
        }
        ''
          diff -u ${self.lib.rootPath ".sops.yaml"} ${pkgs.writeText "sops.yaml" self.lib.sopsConfig} \
            || { echo ".sops.yaml is out of date: run \`just secrets-sync\`"; exit 1; }
          ${lib.concatMapAttrsStringSep "\n" (name: machine: ''
            [ "$(echo ${lib.escapeShellArg machine.sshHostKey} | ssh-to-age)" = ${lib.escapeShellArg machine.age} ] \
              || { echo "inventory.${name}: age is not the ssh-to-age of its sshHostKey"; exit 1; }
          '') pinned}
          touch $out
        '';
  };

  # Files a machine will read before they exist (a new service's sops file, a VM's host key file), so .sops.yaml has
  # their rule and sops can create them: { "<path>" = [ "<machine>" … ]; }.
  flake.nixosModules.sops-readers = { lib, ... }: {
    key = "sops-readers";
    options.sops-readers = lib.mkOption {
      type = with lib.types; attrsOf (listOf str);
      default = { };
      description = "Sops files (by repository path) and the machines that will read them, whether or not they exist yet.";
    };
  };

  flake.lib = {
    # Each sops file with the machines that read it, e.g. { "secrets/hosts/pc.sops.yaml" = [ "pc" ]; }.
    sopsReaders = lib.genAttrs allFiles readers;

    # The content of .sops.yaml: every file is readable by the admins and by the machines whose secrets come from it,
    # so moving a service to another machine moves its readers along. `just secrets-sync` writes it and re-encrypts.
    sopsConfig = ''
      # Generated from the flake (lib.sopsConfig, modules/lib/sopsConfig.nix): a file's readers are the admins and every
      # machine whose sops secrets come from it. Don't edit; `just secrets-sync` regenerates it and re-encrypts the files.
      keys:
      ${lib.concatMapStrings (admin: "  - &${admin} ${inventory.adminAgeKeys.${admin}}\n") admins}${
        lib.concatMapStrings (machine: "  - &${machine} ${ageOf machine}\n") (
          lib.sort lib.lessThan identities
        )
      }creation_rules:
      ${lib.concatMapStrings (
        file:
        "  - {path_regex: ${escape file}$, key_groups: [{age: [${
            lib.concatMapStringsSep ", " (name: "*${name}") (admins ++ readers file)
          }]}]}\n"
      ) (lib.sort lib.lessThan allFiles)}'';
  };
}

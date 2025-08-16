{
  diskSetup =
    {
      device ? throw "Missing required argument device. (e.g. /dev/sda)",
      swapCapacity ? throw "Missing required argument swapCapacity. (e.g. 16G)",
      ssd ? false,
      ...
    }:
    {
      disko.devices = {
        disk.main = {
          inherit device;

          type = "disk";
          content = {
            type = "gpt";
            partitions = {
              "esp" = {
                size = "512M";
                type = "EF00";
                content = {
                  type = "filesystem";
                  format = "vfat";
                  mountpoint = "/boot";
                  mountOptions = [ "umask=0077" ];
                };
              };

              "luks" = {
                size = "100%";
                content = {
                  type = "luks";
                  name = "crypted";
                  settings.allowDiscards = true;

                  content = {
                    type = "btrfs";
                    extraArgs = [ "-f" ];
                    subvolumes = {
                      "/root" = {
                        mountpoint = "/";
                        mountOptions = [
                          "compress=zstd"
                          "noatime"
                        ]
                        ++ (if ssd then [ "ssd" ] else [ ]);
                      };
                      "/persist" = {
                        mountpoint = "/persist";
                        mountOptions = [
                          "compress=zstd"
                          "noatime"
                        ]
                        ++ (if ssd then [ "ssd" ] else [ ]);
                      };
                      "/nix" = {
                        mountpoint = "/nix";
                        mountOptions = [
                          "compress=zstd"
                          "noatime"
                        ]
                        ++ (if ssd then [ "ssd" ] else [ ]);
                      };
                      "/swap" = {
                        mountpoint = "/.swapvol";
                        swap.swapfile.size = swapCapacity;
                      };
                    };
                  };
                };
              };
            };
          };
        };
      };
    };
  getModulesinDir =
    let
      inherit (builtins)
        readDir
        attrNames
        filter
        elem
        map
        all
        ;
      not = predicate: x: !(predicate x);
      and = predicates: x: all (predicate: predicate x) predicates;
    in
    {
      dir,
      excludeFileNames ? [ "default.nix" ],
      excludeFilePaths ? [ ],
      ignoreFileNamesPredicate ? (filename: false),
      ignoreFilePathsPredicate ? (filepath: false),
    }:
    let
      excludeFileNamesPredicate = filename: elem filename excludeFileNames;
      excludeFilePathsPredicate = filename: elem filename excludeFilePaths;

      fileNamesFilter = and [
        (not ignoreFileNamesPredicate)
        (not excludeFileNamesPredicate)
      ];
      filePathFilter = and [
        (not ignoreFilePathsPredicate)
        (not excludeFilePathsPredicate)
      ];

      files = readDir dir;
      moduleFileNames = filter fileNamesFilter (attrNames files);
      moduleFilePaths = map (filename: dir + "/${filename}") moduleFileNames;
      filteredModuleFilePaths = filter filePathFilter moduleFilePaths;
    in
    filteredModuleFilePaths;
}

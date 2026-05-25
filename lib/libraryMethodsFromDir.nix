{ dir, lib }:
let
  inherit (builtins)
    attrNames
    readDir
    filter
    elem
    foldl'
    all
    ;

  inherit (lib.strings) hasSuffix removeSuffix;

  not = predicate: x: !(predicate x);
  and = predicates: x: all (predicate: predicate x) predicates;

  excludeFileNamesPredicate = and [
    (fileName: hasSuffix ".nix" fileName)
    (not (fileName: elem fileName [ "default.nix" ]))
  ];
  removeFileExtension = fileName: removeSuffix ".nix" fileName;

  filesNames = filter excludeFileNamesPredicate (attrNames (readDir dir));
in
foldl' (
  acc: fileName: acc // { ${removeFileExtension fileName} = import ./${fileName}; }
) { } filesNames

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
filteredModuleFilePaths

# https://github.com/NixOS/nixpkgs/commit/fd268b4852d39c18e604c584dd49a611dc795a9b#diff-b3ee5c3056f3e01075c3051db83fc85f78b5707f3d888e931cd7bc08ce7d0c00R87
# NOTE: removed 'makeOverridable' as this adds an extra function 'override' to the atterSet, which messes up other tool's expectations.
autoArgs: fn: args:
let
  inherit (builtins) intersectAttrs functionArgs;
  f = import fn;
in
f ((intersectAttrs (functionArgs f) autoArgs) // args)

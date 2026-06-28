{
  perSystem =
    { self', ... }:
    {
      devShells.default = self'.devShells.deploy;
    };
}

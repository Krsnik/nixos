{ lib, self, ... }: {
  flake = {
    # The other direction of rootPath: a file's path relative to the repository, for messages that name it.
    # Call it as `self.lib.relativePath __curPos.file`: __curPos is the place it is written at, so it can't be a default in here.
    lib.relativePath = file: lib.removePrefix "${self}/" (toString file);
  };
}

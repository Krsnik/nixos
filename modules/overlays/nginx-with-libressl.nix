{
  flake = {
    overlays.nginx-with-libressl = final: prev: {
      nginx = prev.nginxStable.override { openssl = final.libressl; };
    };
  };
}

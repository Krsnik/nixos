let
  httpConfig = [
    {
      addr = "0.0.0.0";
      port = 80;
    }
  ];
  httpsConfig = [
    {
      addr = "0.0.0.0";
      port = 443;
      ssl = true;
    }
  ];
in
{
  host,
  port,
  public ? false,
  allowedIPs ? [ ],
  listen ? httpConfig ++ (if public then httpsConfig else [ ]),
}:
{
  inherit listen;

  forceSSL = public;
  enableACME = public;

  # Server Setup
  locations."/" = {
    proxyPass = "http://${host}:${toString port}";
    recommendedProxySettings = true;
  };
  extraConfig = ''
    client_max_body_size 0M;
    ${builtins.foldl' (x: y: x + y + ";\n") "" (builtins.map (x: "allow " + x) allowedIPs)}
    ${if !public then "deny all;" else ""}
  '';
}

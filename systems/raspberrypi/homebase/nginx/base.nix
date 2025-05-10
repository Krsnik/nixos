{
  host,
  port,
  public ? false,
  allowedIPs ? [ ],
  listen ?
    [
      {
        addr = "0.0.0.0";
        port = 80;
      }
    ]
    ++ (
      if public then
        [
          {
            addr = "0.0.0.0";
            port = 443;
            ssl = true;
          }
        ]
      else
        [ ]
    ),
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
    ${builtins.foldl' (x: y: x + y + ";\n") "" (builtins.map (x: "allow " + x) allowedIPs)}
    ${if !public then "deny all;" else ""}
  '';
}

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
    extraConfig = ''
      client_max_body_size 512M;
      proxy_set_header Host $host;
      proxy_set_header X-Real-IP $remote_addr;
      proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
      proxy_set_header X-Forwarded-Proto $scheme;
    '';
  };
  extraConfig = ''
    ${builtins.foldl' (x: y: x + y + ";\n") "" (builtins.map (x: "allow " + x) allowedIPs)}
    ${if !public then "deny all;" else ""}
  '';
}

{
  host,
  port,
  public ? false,
  allowedIPs ? [],
  listen ?
    [
      {
        addr = "0.0.0.0";
        port = 80;
      }
    ]
    ++ (
      if public
      then [
        {
          addr = "0.0.0.0";
          port = 443;
          ssl = true;
        }
      ]
      else []
    ),
}: {
  inherit listen;

  forceSSL = public;
  enableACME = public;

  locations."/" = {
    proxyPass = "http://${host}:${toString port}";
    extraConfig = ''
      proxy_http_version 1.1;
      proxy_set_header Upgrade $http_upgrade;
      proxy_set_header Connection "upgrade";
      proxy_read_timeout 86400;
      proxy_set_header Host $host;
      proxy_set_header X-Real-IP $remote_addr;
      proxy_set_header X-Forwarded-For $remote_addr;
      proxy_set_header X-Forwarded-Host $host;
      proxy_set_header X-Forwarded-Port $server_port;
      proxy_set_header X-Forwarded-Protocol $scheme;
    '';
  };
  extraConfig = ''
    client_max_body_size 0M;
    ${builtins.foldl' (x: y: x + y + ";\n") "" (builtins.map (x: "allow " + x) allowedIPs)}
    ${
      if !public
      then "deny all;"
      else ""
    }
  '';
}

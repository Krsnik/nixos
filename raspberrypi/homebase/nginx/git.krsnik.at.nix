{
  ssl ? {},
  server,
  listen,
  port,
}:
{
  inherit listen;

  # Server Setup
  locations."/" = {
    proxyPass = "http://${server}:${toString port}";
    extraConfig = ''
      client_max_body_size 512M;
      proxy_set_header Host $host;
      proxy_set_header X-Real-IP $remote_addr;
      proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
      proxy_set_header X-Forwarded-Proto $scheme;
    '';
  };
}
// ssl

{
  ssl ? {},
  server,
  listen,
  port,
}:
{
  inherit listen;
  locations = {
    "/" = {
      proxyPass = "http://${server}:${toString port}";
      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        add_header Front-End-Https on;
        add_header Strict-Transport-Security "max-age=31536000" always;
      '';
    };
    "/.well-known/carddav" = {
      return = "301 $scheme://$host/remote.php/dav";
    };
    "/.well-known/caldav" = {
      return = "301 $scheme://$host/remote.php/dav";
    };
  };
  extraConfig = ''
    client_max_body_size 0M;
  '';
}
// ssl

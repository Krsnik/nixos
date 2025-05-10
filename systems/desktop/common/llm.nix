{ ... }:
{
  services.ollama.enable = false;

  services.open-webui = {
    enable = false;

    environment = {
      ANONYMIZED_TELEMETRY = "False";
      DO_NOT_TRACK = "True";
      SCARF_NO_ANALYTICS = "True";

      # Disable authentication
      WEBUI_AUTH = "False";
    };
  };
}

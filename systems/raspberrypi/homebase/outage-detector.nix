{ ... }:
{
  outage-detector = {
    enable = true;
    timer = 15;

    settings = {
      logFile = "/home/kristian/outage-detector.log";
      host = "1.1.1.1";
      timeout = 2;
    };
  };
}

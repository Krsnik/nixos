{...}: {
  outage-detector = {
    enable = true;
    timer = 15;

    settings = {
      host = "1.1.1.1";
      timeout = 2;
      log = "/home/kristian/outage-detector.log";
    };
  };
}

{config, ...}: let
  port = 8079;
in {
  security.nix-secrets.secrets.gotify-admin-password = {
    recipients = ["vps"];
    trimTrailingNewline = false;
    isSymlink = false;
  };

  services.gotify = {
    enable = true;
    environment = {
      GOTIFY_SERVER_PORT = port;
      GOTIFY_SERVER_LISTENADDR = "127.0.0.1";
      GOTIFY_DATABASE_DIALECT = "sqlite3";
      GOTIFY_DATABASE_CONNECTION = "data/gotify.db";
      GOTIFY_DEFAULTUSER_NAME = "admin";
      # GOTIFY_DEFAULTUSER_PASS is loaded from environmentFile
      GOTIFY_UPLOADEDIMAGESDIR = "data/images";
      GOTIFY_PLUGINSDIR = "data/plugins";
    };
    environmentFiles = [config.security.nix-secrets.secrets.gotify-admin-password.path];
  };

  services.traefik.dynamicConfigOptions.http = {
    routers.gotify = {
      rule = "Host(`gotify.vpn.cri.su`)";
      entryPoints = ["websecure"];
      service = "gotify";
      tls.certResolver = "hetzner";
      middlewares = ["tailnet-only"];
    };

    services.gotify.loadBalancer.servers = [
      {
        url = "http://127.0.0.1:${toString port}";
      }
    ];
  };
}

# Network configuration shared across independently evaluated hosts
# Contains host identities and cross-host contracts, not host-local service ports
{lib, ...}: {
  options.networkVars = {
    domain = lib.mkOption {
      type = lib.types.str;
      default = "cri.su";
      description = "Domain for all services";
    };

    # Stable tailnet hostnames by host. Prefer these for service URLs so node
    # address changes only need Headscale/DNS updates.
    hosts = {
      crisuflix = lib.mkOption {
        type = lib.types.str;
        default = "crisuflix.tailnet.cri.su";
        description = "Crisuflix stable tailnet hostname";
      };
    };

    # IP literals for consumers that cannot use hostnames, such as firewall
    # source matches, DNS listeners, and local bind/readiness checks.
    tailnetIPs = {
      pixel10 = lib.mkOption {
        type = lib.types.str;
        default = "100.64.0.8";
        description = "Pixel 10 Headscale IPv4 address";
      };

      vps = lib.mkOption {
        type = lib.types.str;
        default = "100.64.0.4";
        description = "VPS Headscale IPv4 address";
      };

      crisuflix = lib.mkOption {
        type = lib.types.str;
        default = "100.64.10.1";
        description = "Crisuflix Headscale IPv4 address";
      };
    };

    # Service ports shared by independently evaluated hosts. Host-local ports
    # belong beside their service definitions instead of here.
    crisuflix = {
      ylePodcast.port = lib.mkOption {
        type = lib.types.port;
        default = 49375;
        description = "Private Yle podcast HTTP port for the podcast module and VPS Traefik route";
      };

      opencode.port = lib.mkOption {
        type = lib.types.port;
        default = 49374;
        description = "OpenCode V2 API and web server port for crisuflix and the VPS Traefik route";
      };

      homeAssistant.port = lib.mkOption {
        type = lib.types.port;
        default = 8123;
        description = "Home Assistant service port for crisuflix and the rpi5 kiosk";
      };

      esphome.uiPort = lib.mkOption {
        type = lib.types.port;
        default = 6052;
        description = "ESPHome Web UI port for crisuflix, VPS Traefik, and Homepage monitoring";
      };
    };

    # Beszel Hub URL
    beszel = {
      hubUrl = lib.mkOption {
        type = lib.types.str;
        default = "http://crisuflix.tailnet.cri.su:8090";
        description = "Beszel hub URL for agents to connect to";
      };
    };
  };
}

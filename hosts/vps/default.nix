{
  modulesPath,
  inputs,
  config,
  ...
}: let
  # Roaming paths can drop tunnel packets above 1200 bytes. Advertise a
  # smaller MSS in both SYNs and SYN-ACKs so peers send smaller segments.
  tailnetMss = "OUTPUT -o ${config.services.tailscale.interfaceName} -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --set-mss 1100";
in {
  system.stateVersion = "24.05";

  security.nix-secrets.secrets.tailscale-preauth-vps = {
  };

  services.tailscale = {
    authKeyFile = config.security.nix-secrets.secrets.tailscale-preauth-vps.path;
    extraSetFlags = [
      "--ssh"
    ];
  };

  networking.firewall = {
    extraCommands = ''
      for cmd in iptables ip6tables; do
        "$cmd" -w -t mangle -C ${tailnetMss} 2>/dev/null || "$cmd" -w -t mangle -I ${tailnetMss}
      done
    '';
    extraStopCommands = ''
      for cmd in iptables ip6tables; do
        "$cmd" -w -t mangle -D ${tailnetMss} 2>/dev/null || true
      done
    '';
  };

  imports = [
    inputs.disko.nixosModules.disko
    ./disk-config.nix
    ./ddns.nix
    ./reverse-proxy.nix
    ./homepage.nix
    ./headscale.nix
    ./pocketid.nix
    ./christiansandberg-website.nix
    ./gotify.nix
    ./uptime-kuma.nix
    ./../../modules/core
    ./../../modules/hjem.nix
    ./../../modules/cli-basic.nix

    (modulesPath + "/installer/scan/not-detected.nix")
    (modulesPath + "/profiles/qemu-guest.nix")
  ];

  boot.loader.grub = {
    # no need to set devices, disko will add all devices that have a EF02 partition to the list already
    # devices = [ ];
    efiSupport = true;
    efiInstallAsRemovable = true;
    configurationLimit = 10;
  };

  # SSH only over the tailnet (disable automatic firewall opening of port 22).
  services.openssh = {
    enable = true;
    openFirewall = false;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [22];

  services.fail2ban = {
    enable = true;
    maxretry = 5;
    bantime = "1h";
  };
}

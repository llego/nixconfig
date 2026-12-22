{
  modulesPath,
  username,
  inputs,
  pkgs,
  config,
  lib,
  ...
}: let
  net = config.networkVars;
in {
  system.stateVersion = "24.05";

  imports = [
    inputs.disko.nixosModules.disko
    ./../../modules/core
    ./../../modules/hjem.nix
    ./../../modules/cli-basic.nix
    ./../../modules/cli-apps.nix
    ./beets.nix
    ./home-automation.nix
    ./opencode.nix
    ./../../modules/yle-podcast.nix
    # ./../../modules/hermes
    ./restic-backup.nix
    ./ups.nix
    ./disk-config.nix
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  environment.systemPackages = with pkgs; [
    # Packages useful for NAS management
    zfs
    iotop
    smartmontools
    lm_sensors
    nfs-utils
  ];

  # Hardware configuration
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  # Boot configuration
  boot = {
    # Boot loader
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
      };
      efi.canTouchEfiVariables = true;
    };

    # Hardware-specific kernel modules
    initrd.availableKernelModules = ["xhci_pci" "ahci" "nvme" "sd_mod"];
    initrd.kernelModules = [];
    kernelModules = ["kvm-intel"];
    extraModulePackages = [];

    # Kernel settings
    kernel.sysctl = {
      "fs.inotify.max_user_watches" = 524288; # For media servers, file sync, dev tools
      "fs.inotify.max_user_instances" = 512; # For multiple Docker containers
      "vm.zfs.arc_max" = 8589934592; # 8GB ZFS ARC cap (25% of 32GB RAM)
    };

    # Filesystem support
    supportedFilesystems = ["zfs"];

    # aarch64 build support via QEMU user-mode emulation
    binfmt.emulatedSystems = ["aarch64-linux"];

    # ZFS configuration
    zfs = {
      forceImportRoot = false;
      extraPools = ["illby" "veckjarvi"]; # Import existing pools from TrueNAS
    };
  };

  # aarch64 build support
  nix.settings.extra-platforms = ["aarch64-linux"];

  # Required for ZFS - from existing TrueNAS
  networking.hostId = "447b046a";

  fileSystems."/".device = lib.mkForce "/dev/disk/by-uuid/a0bbceb1-f3a4-482d-90b3-f9c029f5f151";
  fileSystems."/boot".device = lib.mkForce "/dev/disk/by-uuid/83AD-3B37";
  fileSystems."/var/lib/docker" = {
    device = "illby/transient/docker-engine";
    fsType = "zfs";
    options = [ "zfsutil" "X-mount.mkdir" ];
  };

  # ZFS services
  services.zfs = {
    autoScrub = {
      enable = true;
      interval = "monthly";
      pools = ["illby" "veckjarvi"];
    };
    trim = {
      enable = true;
      interval = "weekly";
    };
  };

  # Use sanoid for flexible snapshot management
  services.sanoid = {
    enable = true;

    templates.default = {
      frequently = 4; # 15-min intervals
      hourly = 24;
      daily = 7;
      weekly = 4;
      monthly = 12;
      autosnap = true;
      autoprune = true;
    };

    datasets = {
      "illby" = {
        useTemplate = ["default"];
        recursive = true;
      };
      "illby/transient" = {
        recursive = true;
        autosnap = false;
        autoprune = false;
      };
      "veckjarvi" = {
        useTemplate = ["default"];
        recursive = true;
      };
      "veckjarvi/frigate-storage" = {
        autosnap = false;
        autoprune = false;
      };
    };
  };

  # Subnet router for home + IoT VLANs
  services.tailscale = {
    authKeyFile = config.age.secrets.tailscale-preauth-crisuflix.path;
    useRoutingFeatures = "both";
    extraUpFlags = [
      "--advertise-routes=192.168.1.0/24,192.168.3.0/24"
    ];
    extraSetFlags = [
      "--ssh"
    ];
  };

  # Docker
  virtualisation.docker = {
    enable = true;
    daemon.settings.live-restore = true;
  };

  # Docker restores containers with restart=unless-stopped as soon as dockerd
  # starts. Traefik binds the tailnet IP on 80/443 and traefik-kop publishes routes
  # over tailscale0, so wait until Tailscale has restored the tailnet address.
  systemd.services.docker = {
    after = ["tailscaled.service" "tailscaled-set.service" "zfs-mount.service"];
    wants = ["tailscaled.service" "tailscaled-set.service"];
    unitConfig.RequiresMountsFor = "/var/lib/docker";
    preStart = ''
      ${pkgs.util-linux}/bin/mountpoint -q /var/lib/docker
      for _ in $(seq 1 120); do
        if [ "$(${pkgs.tailscale}/bin/tailscale ip -4 2>/dev/null)" = "${net.tailnetIPs.crisuflix}" ]; then
          exit 0
        fi
        sleep 1
      done

      echo "Timed out waiting for Tailscale IPv4 ${net.tailnetIPs.crisuflix}"
      exit 1
    '';
  };

  # Provision shared external networks after Docker starts. Docker persists them
  # across reboots; Compose stacks need them before their first `up`.
  systemd.services.docker-network-arr-stack = {
    description = "Create shared Arr Docker network";
    after = ["docker.service"];
    requires = ["docker.service"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      ${pkgs.docker}/bin/docker network inspect arr-stack > /dev/null 2>&1 || \
        ${pkgs.docker}/bin/docker network create --driver bridge arr-stack
    '';
  };
  systemd.services.docker-network-traefik-home = {
    description = "Create shared Home Traefik Docker network";
    after = ["docker.service"];
    requires = ["docker.service"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      ${pkgs.docker}/bin/docker network inspect traefik-home > /dev/null 2>&1 || \
        ${pkgs.docker}/bin/docker network create --driver bridge traefik-home
    '';
  };
  users.users.${username}.extraGroups = ["docker" "apps" "llego" "hermes"];

  # Apps user for Docker containers (UID/GID 568)
  users.groups.apps = {
    gid = 568;
  };

  users.users.apps = {
    isSystemUser = true;
    uid = 568;
    group = "apps";
    description = "Apps user for Docker containers";
  };

  # Beszel monitoring agent (crisuflix-specific settings)
  services.beszel.agent = {
    extraPath = [pkgs.intel-gpu-tools];
    environment = {
      GPU_COLLECTOR = "intel_gpu_top";
      INTEL_GPU_DEVICE = "drm:/dev/dri/card0";
    };
    smartmon = {
      enable = true;
      deviceAllow = [
        "/dev/sda"
        "/dev/sdb"
        "/dev/sdc"
        "/dev/sdd"
        "/dev/sde"
        "/dev/sdf"
        "/dev/sdg"
        "/dev/sdh"
        "/dev/nvme0"
        "/dev/nvme1"
        "/dev/nvme2"
      ];
    };
  };

  systemd.services.beszel-agent.serviceConfig = {
    AmbientCapabilities = lib.mkAfter ["CAP_PERFMON"];
    CapabilityBoundingSet = lib.mkAfter ["CAP_PERFMON"];
    SystemCallFilter = lib.mkAfter ["perf_event_open"];
    SupplementaryGroups = lib.mkAfter ["render" "video"];
    DeviceAllow = lib.mkAfter [
      "/dev/dri/card0 r"
      "/dev/dri/renderD128 rw"
    ];
  };

  # NFS Server
  services.nfs.server = {
    enable = true;
    exports = ''
      /mnt/veckjarvi/media 100.64.0.0/10(sec=sys,rw,anonuid=568,anongid=568,all_squash,crossmnt,no_subtree_check)
      /mnt/veckjarvi/fotografier/wallpapers 100.64.0.0/10(sec=sys,rw,anonuid=568,anongid=568,all_squash,crossmnt,no_subtree_check)
      /mnt/illby/docker 100.64.0.0/10(sec=sys,rw,anonuid=568,anongid=568,all_squash,crossmnt,no_subtree_check)
      /mnt/illby/transient 100.64.0.0/10(sec=sys,rw,anonuid=568,anongid=568,all_squash,crossmnt,no_subtree_check)
    '';
  };

  # OpenSSH with hardening
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  # fail2ban for SSH protection
  services.fail2ban = {
    enable = true;
    maxretry = 5;
    bantime = "1h";
  };

  # Accept Home LAN IPv6 router advertisements while forwarding for Tailscale.
  boot.kernel.sysctl."net.ipv6.conf.br0.accept_ra" = 2;

  # Network bridges (matching TrueNAS setup)
  networking = {
    useDHCP = false;
    networkmanager.enable = false;

    bridges = {
      br0 = {
        interfaces = ["enp5s0"];
      };
      br1 = {
        interfaces = ["enp6s0"];
      };
    };

    interfaces = {
      br0.ipv4.addresses = [
        {
          address = "192.168.1.101";
          prefixLength = 24;
        }
      ];
      # Stable Home ULA for local services, independent of ISP delegation.
      br0.ipv6.addresses = [
        {
          address = "fdad:3928:7958:1::101";
          prefixLength = 64;
        }
      ];
      br1.ipv4.addresses = [
        {
          address = "192.168.3.103";
          prefixLength = 24;
        }
      ];
    };

    defaultGateway = {
      address = "192.168.1.1";
      interface = "br0";
    };

    nameservers = ["192.168.1.1"];

    # Firewall
    firewall = {
      enable = true;
      allowedTCPPorts = [
        22 # SSH
        5201 # iperf3
        9200 # OpenCloud
        9980 # Collabora
        net.crisuflix.jellyfin.port # Jellyfin
        # 45876 # Beszel Agent (opened by services.beszel.agent.openFirewall)
      ];
      interfaces.tailscale0 = {
        allowedTCPPorts = [
          net.nfs.rpcbind.port # NFS rpcbind
          net.nfs.port # NFS
          net.nfs.mountd.port # NFS mountd
        ];
        allowedUDPPorts = [
          net.nfs.rpcbind.port # NFS rpcbind
          net.nfs.port # NFS
          net.nfs.mountd.port # NFS mountd
        ];
      };
      # Homelable's scanner needs the backend on host networking (TCP 8020) to
      # discover LAN MAC addresses. Its frontend and MCP reach that backend
      # through this dedicated Docker bridge, so allow the port on this
      # interface only—not on the LAN or tailnet interfaces.
      interfaces.br-homelable.allowedTCPPorts = [8020];
      interfaces.br0.allowedTCPPorts = [
        1688 # KMS activation, LAN only
      ];
    };
  };

  # Enable SMART monitoring for disk health
  services.smartd = {
    enable = true;
    autodetect = true;
  };
}

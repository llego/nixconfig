{
  config,
  inputs,
  username,
  reporoot,
  ...
}: {
  imports = [
    inputs.nix-secrets.nixosModules.default
  ];

  security.nix-secrets = {
    enable = true;
    storage = reporoot + "/secrets";
    storagePath = "/home/${username}/nixconfig/secrets";
    identityPaths = [
      "/var/lib/nix-secrets/identities.txt"
    ] ++ (map (key: key.path) (
      builtins.filter
        (key: builtins.elem key.type [ "ed25519" "rsa" ])
        config.services.openssh.hostKeys
    )) ++ [
      "/home/${username}/.ssh/id_ed25519"
    ];

    recipientAliases = {
      # SSH host public keys
      laptop = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILva2Z3+lvyJvKkOQ+0E6AwVYJxVsZD53VHajMMc01qi";
      crisuflix = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGgGmbiMVNWY5xjHb66kKSHRvUFTkjsp1/2h+5/6IK/z";
      vps = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMen/Dv1097eSwB/8kx2vDGVrE1THvuHKNI4VN0LCgok";
      rpi5 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIF8tEPMZr64GQEKQcVrEP9wojWAqmlCWUVqiH0oG1yAF";

      # User key for encryption/decryption
      user = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJADwUps+xVBj5uHuO68oR3USlmXdSosizvCQlKyKJnu";

      allHosts = ["laptop" "crisuflix" "vps" "rpi5"];
    };

    defaultRecipients = ["user"];
    defaultOwner = "root";
    defaultGroup = "root";
    defaultMode = "0400";

    # Beszel is used by all hosts
    secrets.beszel-env = {
      recipients = ["allHosts"];
      path = "/var/lib/beszel-agent/env";
      mode = "0640";
      group = "beszel-agent";
    };
  };
}

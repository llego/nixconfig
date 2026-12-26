{
  config,
  lib,
  pkgs,
  username,
  ...
}: {
  imports = [
    ./yazi.nix
  ];

  security.nix-secrets.secrets = {
    git-signing-key = {
      recipients = ["crisuflix" "laptop"];
      owner = username;
      group = "users";
      trimTrailingNewline = false;
      isSymlink = false;
    };

    ha-mcp-token = {
      recipients = ["laptop" "crisuflix"];
      owner = username;
      group = "users";
      trimTrailingNewline = false;
      isSymlink = false;
    };
  };

  programs.git.config = {
    gpg.format = "ssh";
    gpg.ssh.allowedSignersFile = "/home/${username}/.config/git/allowed_signers";
    user.signingkey = config.security.nix-secrets.secrets.git-signing-key.path;
    commit.gpgsign = true;
  };

  # Expose the shared credentials as environment variables on importing hosts
  environment.extraInit = lib.mkIf (config.security.nix-secrets.enable) ''
    if [ -r ${lib.escapeShellArg config.security.nix-secrets.secrets.ha-mcp-token.path} ]; then
      export HA_MCP_TOKEN="$(cat ${lib.escapeShellArg config.security.nix-secrets.secrets.ha-mcp-token.path})"
    fi
  '';

  # System packages
  environment.systemPackages = with pkgs; [
    btop
    ncdu
    opencode
    gh
    lazygit
    marksman
    (mdformat.withPlugins (ps: [ps.mdformat-gfm])) # markdown formatter with table support
    parted
    nitch
    usbutils
    atool
    bitwarden-cli
    taplo # toml linter

    # Nix stuff
    nixd
    alejandra
  ];
}

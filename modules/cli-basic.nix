{
  pkgs,
  username,
  dots,
  ...
}: {
  # Git
  programs.git = {
    enable = true;
    config = {
      user = {
        email = "github.login@cri.su";
        name = "${username}";
      };
      init.defaultBranch = "main";
      gpg.format = "ssh";
      gpg.ssh.allowedSignersFile = "/home/${username}/.config/git/allowed_signers";
      user.signingkey = "/run/agenix/git-signing-key";
      commit.gpgsign = true;
    };
  };

  # Some programs need SUID wrappers, can be configured further or are started in user sessions.
  # programs.mtr.enable = true;
  programs.gnupg.agent = {
    enable = true;
    enableSSHSupport = true;
  };

  # not another nix helper
  programs.nh = {
    enable = true;
    flake = "/home/${username}/nixconfig";
    clean.enable = true;
    clean.extraArgs = "--keep-since 4d --keep 3";
  };

  environment.sessionVariables = {
    FLAKE = "/home/${username}/nixconfig"; # Needed by nh to work from any dir
  };

  environment.systemPackages = with pkgs; [
    htop
    screen
    bat
    lsd
    jq
    wget
    curl
    dig
    helix # text editor
    oh-my-posh
    fzf
    dig
    openssl
  ];

  environment.sessionVariables = {
    EDITOR = "hx"; # Set default text editor
    # Store oh-my-posh cache in /tmp to prevent stale cache accumulation
    OMP_CACHE_DIR = "/tmp";
  };

  users.users.${username}.shell = pkgs.zsh;

  # Zsh configuration
  programs.zsh = {
    enable = true;
    syntaxHighlighting.enable = true;
    autosuggestions.enable = true;
    enableCompletion = true;
    enableGlobalCompInit = true;

    # Shell aliases
    shellAliases = {
      l = "lsd";
      ll = "lsd -al";
      ltree = "lsd -a --tree";
      yz = "yazi";
    };

    # History settings
    histSize = 10000;
    histFile = "$HOME/.local/share/zsh/history";

    # Runs for interactive shells
    interactiveShellInit = ''
      # Ensure history directory exists
      mkdir -p "''${HISTFILE:h}"

      # History options
      setopt APPEND_HISTORY HIST_IGNORE_DUPS HIST_IGNORE_SPACE SHARE_HISTORY
      setopt HIST_FCNTL_LOCK
      unsetopt EXTENDED_HISTORY HIST_EXPIRE_DUPS_FIRST HIST_FIND_NO_DUPS
      unsetopt HIST_IGNORE_ALL_DUPS HIST_SAVE_NO_DUPS

      # fzf integration
      if [[ $options[zle] = on ]]; then
        source <(fzf --zsh)
      fi

      # oh-my-posh prompt
      eval "$(oh-my-posh init zsh --config /etc/oh-my-posh/config.json --print)"

      # Key bindings
      bindkey -e
      bindkey "''${key[Up]}" up-line-or-search
      bindkey '^[[1;5C' emacs-forward-word
      bindkey '^[[1;5D' emacs-backward-word
      bindkey '^p' history-search-backward
      bindkey '^n' history-search-forward
      bindkey '^[w' kill-region
      bindkey '^[[3~' delete-char
    '';
  };

  # Nano
  programs.nano.enable = true;

  # oh-my-posh config via NixOS (environment.etc) so it works on all hosts,
  # including the VPS which doesn't have the nixconfig repo checked out.
  environment.etc."oh-my-posh/config.json".text = builtins.readFile (dots + "/oh-my-posh/config.json");

  # CLI application dotfiles
  hjem.users.${username}.xdg.config.files = {
    # Helix configuration files
    "helix/config.toml".source = dots + "/helix/config.toml";
    "helix/languages.toml".source = dots + "/helix/languages.toml";
    "helix/themes/rose_pine_transparent.toml".source = dots + "/helix/themes/rose_pine_transparent.toml";
  };
}

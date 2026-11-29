{pkgs}: let
  script = pkgs.writeShellApplication {
    name = "yle-podcast";
    runtimeInputs = [pkgs.python3 pkgs.yle-dl pkgs.ffmpeg pkgs.wget];
    text = ''exec python3 ${./yle-podcast.py} "$@"'';
  };
in script

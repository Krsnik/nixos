{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.bash =
      { config, ... }:
      {
        programs.bash = {
          enable = true;

          initExtra =
            let
              green = ''\033[32;1m'';
              red = ''\033[31;1m'';
              cyan = ''\033[36;1m'';
              endColor = ''\033[0m'';

              cwdColor = green;
              gitDirtyColor = red;
              gitCleanColor = cyan;
            in
            ''
              ###################
              # Terminal Prompt #
              ###################
              # Inspiration: https://code.mendhak.com/simple-bash-prompt-for-developers-ps1-git/

              ps1_git_color() {
                  local dirty=$(git status --porcelain 2>/dev/null)

                  if [[ $dirty ]]; then
                      echo -e "${gitDirtyColor}"
                  else
                      echo -e "${gitCleanColor}"
                  fi
              }

              ps1_git_ref() {
                  local ref=$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)

                  if [[ $ref ]]; then
                    echo " $ref"
                  fi
              }

              PS1="[\t \[${cwdColor}\]\w\[${endColor}\]\[\$(ps1_git_color)\]\$(ps1_git_ref)\[${endColor}\]]\$ "
            '';

          shellAliases = {
            # List Files #
            ll = "ls -lh";
            la = "ls -lah";
            ".." = "cd ..";

            # Nix #
            nd = "nix develop";
            nb = "nix build";
            nr = "nix run";
            ns = "nix shell";
          }
          // (
            if config.programs.vscode.enable then
              {
                code = config.programs.vscode.package.meta.mainProgram; # Alias to dynamically work with VSCode and VSCodium
              }
            else
              { }
          )
          // (
            if config.programs.git.enable then
              {
                gs = "git status";
                ga = "git add";
                gc = "git commit";
                gca = "git add --all && git commit -m ";
                gpp = "git pull && git push";
                gl = "git log";
              }
            else
              { }
          )
          // (
            if config.programs.emacs.enable then
              {
                "emacs" = "emacsclient --create-frame --alternate-editor=";
              }
            else
              { }
          );
        };
      };
  };
}

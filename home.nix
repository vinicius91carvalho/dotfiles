{ pkgs, lib, config, username, signingKey, ... }:

{
  imports = [
    # The local LLM server. Its own file because everything in it is gated on
    # the machine having more than 32 GB of memory, and that gate is easier to
    # trust when it wraps a whole file than when it is sprinkled through this
    # one.
    ./local-llm.nix

    # Codex, and the MCP servers both it and Claude Code use. Its own file
    # because it is one subject - agent parity - spread over three mechanisms
    # (config.toml, an instructions link and two activation scripts), and that
    # reads better together than scattered through this file.
    ./codex.nix
    ./skills.nix

    # The Android SDK, emulators and Bubblewrap for find-best-job's Android
    # app. Its own file because most of it is one activation step that
    # installs Google's SDK, which neither Homebrew nor nixpkgs ships in a form
    # that runs the arm64 emulator.
    ./android.nix
  ];

  home.username = username;
  home.homeDirectory = "/Users/${username}";

  # Leave at the release this config was first written against. It pins
  # backwards-compatible defaults; it is not a version to keep bumping.
  home.stateVersion = "26.05";

  ##########################################################################
  # Command-line tools
  #
  # Two ways to add one:
  #
  #   1. If home-manager has a `programs.<name>` module, prefer it. You get the
  #      package AND its config file AND its shell integration, all declarative.
  #      Search: https://home-manager-options.extranix.com/
  #
  #   2. Otherwise drop the package name into `home.packages` below.
  #      Search: nix search nixpkgs <name>
  ##########################################################################

  # Tools with no dedicated module — just the binary on PATH.
  home.packages = with pkgs; [
    tree
    wget
    postgresql
    google-cloud-sdk

    # The `go install` copy in ~/go/bin (2.12.2) cannot read Go 1.27.3's export
    # data, so lint never ran on a work repo; 2.14.0 from nixpkgs does.
    golangci-lint

    # `aws ssm start-session` needs it: find-best-job reaches its production
    # database through a Systems Manager port forward, with no SSH port open.
    ssm-session-manager-plugin

    # Patched font with icon glyphs. The nvim UI (file icons, statusline
    # separators) and starship both need a Nerd Font to render properly.
    nerd-fonts.hack
  ];

  # Links fonts from home.packages into ~/Library/Fonts and generates
  # fontconfig, so both macOS apps and CLI tools can see them.
  fonts.fontconfig.enable = true;

  home.file.".config/fbj-google-mcp/ads-tools.yaml".text = ''
    namespaces:
      customers: true
      search: true
      metadata: true
      labels: false
      assets: false
  '';

  home.file.".config/fbj-mcp/google-ads/pyproject.toml".source = ./.config/fbj-mcp/google-ads/pyproject.toml;
  home.file.".config/fbj-mcp/google-ads/uv.lock".source = ./.config/fbj-mcp/google-ads/uv.lock;
  home.file.".config/fbj-mcp/google-ads/login.py".source = ./.config/fbj-mcp/google-ads/login.py;
  home.file.".config/fbj-mcp/search-console/pyproject.toml".source = ./.config/fbj-mcp/search-console/pyproject.toml;
  home.file.".config/fbj-mcp/search-console/uv.lock".source = ./.config/fbj-mcp/search-console/uv.lock;
  home.file.".config/fbj-mcp/chrome/package.json".source = ./.config/fbj-mcp/chrome/package.json;
  home.file.".config/fbj-mcp/chrome/package-lock.json".source = ./.config/fbj-mcp/chrome/package-lock.json;

  home.file.".local/bin/fbj-meta-ads-mcp" = {
    executable = true;
    text = ''
      #!/bin/sh
      set -eu
      token_file="$HOME/.config/fbj-meta-mcp/token"
      if [ ! -s "$token_file" ]; then
        echo "fbj-meta-ads-mcp: no token in $token_file" >&2
        exit 1
      fi
      API_ACCESS_TOKEN="$(tr -d '[:space:]' < "$token_file")"
      export API_ACCESS_TOKEN
      exec /opt/homebrew/bin/uvx --exclude-newer 2026-12-08T00:00:00Z --from mcp-proxy==0.15.2 \
        mcp-proxy --transport streamablehttp https://mcp.facebook.com/ads
    '';
  };

  home.sessionVariables = {
    EDITOR = "nvim";
  };

  # `go install` and every Go tool installer (a project Makefile fetching a
  # release tarball into `$(go env GOPATH)/bin`, for instance) write here, and
  # nothing else puts it on PATH. See the mise block below for why this is the
  # one Go bin directory rather than one of two.
  home.sessionPath = [ "$HOME/go/bin" ];

  programs.ripgrep = {
    enable = true;
    arguments = [
      "--smart-case"
      "--hidden"
      "--glob=!.git/*"
    ];
  };

  programs.fd = {
    enable = true;
    hidden = true;
    ignores = [ ".git/" "node_modules/" ];
  };

  programs.jq.enable = true;

  programs.rclone.enable = true;

  programs.fzf = {
    enable = true;
    # Adds Ctrl-R history search and Ctrl-T file search to zsh.
    enableZshIntegration = true;
    # Use fd for fzf's file listing so both honour the same ignore rules.
    defaultCommand = "fd --type f";
  };

  ##########################################################################
  # Ghostty
  #
  # The app itself comes from the Homebrew cask declared in configuration.nix
  # (ghostty has no darwin build in nixpkgs), so `package = null` tells
  # home-manager to manage only ~/.config/ghostty/config.
  ##########################################################################
  programs.ghostty = {
    enable = true;
    package = null;
    settings = {
      background-opacity = 0.8;
      # Blur whatever shows through the transparent background. Only has a
      # visible effect while background-opacity is below 1.
      background-blur = 50;
      theme = "Dracula";
      command = "/bin/zsh";
      #window-decoration = "none";
      macos-titlebar-style = "hidden";
      # Must be the "Mono" variant. Ghostty only accepts strictly monospaced
      # families, and the plain "Hack Nerd Font" has double-width icon glyphs
      # that disqualify it — it silently falls back to the default font.
      # Check what is actually available with:
      #   ghostty +list-fonts | grep Hack
      font-family = "Hack Nerd Font Mono";
      font-size = 15.0;

      # Breathing room between the text and the window edge. The default is
      # 2px, which sits almost flush. Raise or lower to taste.
      window-padding-x = 10;
      window-padding-y = 10;
    };
  };

  ##########################################################################
  # mise — manages the node, bun and go toolchains, writes ~/.config/mise/config.toml
  ##########################################################################
  programs.mise = {
    enable = true;
    enableZshIntegration = true; # replaces the `mise activate zsh` line in .zshrc
    globalConfig = {
      settings = {
        # mise otherwise points GOBIN at the *versioned* toolchain directory
        # (~/.local/share/mise/installs/go/<version>/bin) and puts that on PATH.
        # Two things go wrong with that. `go = "latest"` above means the version
        # moves, and every binary installed under the old one silently drops off
        # PATH — an upgrade uninstalls your tools. And anything that installs to
        # the conventional `go env GOPATH`/bin instead lands somewhere PATH never
        # looked, which is how `make gosec` reported the binary as missing while
        # it sat in ~/go/bin. Off, GOBIN is unset and Go falls back to
        # $GOPATH/bin, so there is one stable location and home.sessionPath above
        # covers it.
        go.set_gobin = false;
      };
      tools = {
        node = "latest";
        bun = "latest";
        # Some of the Claude skills I use ship a Go CLI that gets built from
        # source, and their go.mod requires >= 1.26.2.
        go = "latest";
      };
    };
  };

  ##########################################################################
  # zsh — writes ~/.zshrc and ~/.zprofile
  ##########################################################################
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    # ~/.zshrc
    initContent = ''
      # Ctrl-F accepts the inline autosuggestion.
      bindkey '^f' autosuggest-accept

      # Name this repo as a zsh directory, so `~home` is a path anywhere:
      #   nvim ~home/home.nix     ls ~home/config     git -C ~home status
      # Tab completion works after the `~`, e.g. `nvim ~home/<TAB>`.
      hash -d home=$HOME/.dotfiles

      # ...and let `cd home` work without the tilde. cdablevars only applies
      # when the argument is not already a real directory, so a local ./home
      # still wins and nothing is shadowed.
      setopt cdablevars
    '';

    shellAliases = {
      ".." = "cd ..";
      add = "git add .";
      push = "git push";
      pull = "git pull";
      m = "git switch main";
      cc = "claude --dangerously-skip-permissions";
    };

    # ~/.zprofile — Homebrew's prefix needs to be on PATH for login shells.
    profileExtra = ''
      eval "$(/opt/homebrew/bin/brew shellenv zsh)"
    '';
  };

  ##########################################################################
  # starship — shell prompt
  ##########################################################################
  programs.starship = {
    enable = true;
    settings = {
      add_newline = false;
      format = "$directory$git_branch$git_status$cmd_duration$line_break$character";
      character = {
        # Parentheses are syntax in starship format strings, so a literal one
        # must be escaped. In Nix "\\)" produces the \) that starship wants.
        success_symbol = "[\\)](purple)";
        error_symbol = "[›](red)";
      };
      cmd_duration.format = "[$duration]($style) ";
    };
  };

  ##########################################################################
  # git — identity and commit signing
  ##########################################################################
  programs.git = {
    enable = true;

    # Sign every commit and tag with $DOTFILES_GPG_KEY, the long form of the
    # signing (sec) key. `signer` defaults to the gpg from programs.gpg.package,
    # so it does not depend on gpg being on $PATH.
    #
    # Signing is only turned on when the variable is set. A machine without the
    # secret key in its keyring cannot sign, and leaving signByDefault on there
    # fails every `git commit` with "No secret key" instead of just producing
    # unsigned commits. Export the id (`gpg --list-secret-keys --keyid-format=long`)
    # before ./rebuild.sh on any machine that holds the key.
    signing = {
      key = if signingKey != "" then signingKey else null;
      format = "openpgp";
      signByDefault = signingKey != "";
    };

    settings = {
      user.name = "Vinicius Carvalho";
      user.email = "vinicius91carvalho@gmail.com";
      init.defaultBranch = "main";
      pull.rebase = true;
    };
  };

  # Installs gnupg and manages ~/.gnupg/gpg.conf. `mutableKeys` defaults to
  # true, so keys generated with `gpg --generate-key` are left alone rather
  # than being managed declaratively.
  programs.gpg.enable = true;

  ##########################################################################
  # GitHub CLI
  #
  # This manages ~/.config/gh/config.yml only. The login itself lives in
  # ~/.config/gh/hosts.yml, which is NOT managed here and NOT in this repo —
  # it holds an OAuth token. Authenticate once per machine with:
  #   gh auth login
  ##########################################################################
  programs.gh = {
    enable = true;
    settings = {
      # Clone and push over SSH, reusing the key configured above, rather
      # than HTTPS + a stored token.
      git_protocol = "ssh";
      prompt = "enabled";
    };
  };

  ##########################################################################
  # ssh
  ##########################################################################
  programs.ssh = {
    enable = true;
    # The module's implicit "*" defaults are deprecated upstream, so opt out
    # and state what we actually want.
    enableDefaultConfig = false;

    # Attribute names are Host patterns; keys are upstream ssh_config(5)
    # directive names.
    settings."github.com" = {
      HostName = "github.com";
      User = "git";
      IdentityFile = "${config.home.homeDirectory}/.ssh/id_ed25519";
      # Offer only this key, rather than every key the agent holds.
      IdentitiesOnly = true;
      AddKeysToAgent = "yes";
    };
  };

  ##########################################################################
  # Neovim
  #
  # The package comes from Nix (moved off Homebrew so the version is pinned
  # by flake.lock).
  #
  # The module always generates a small init.lua to disable the node/perl/ruby/
  # python providers, and would write it to ~/.config/nvim/init.lua — which
  # collides with the config directory linked below. `sideloadInitLua` passes
  # that Lua through the neovim wrapper instead of writing the file, leaving
  # the whole nvim config directory to lazy.nvim.
  ##########################################################################
  programs.neovim = {
    enable = true;
    viAlias = true;
    vimAlias = true;
    sideloadInitLua = true;
  };

  # The nvim config lives as plain Lua in ./.config/nvim.
  #
  # `mkOutOfStoreSymlink` links to the working copy rather than to a read-only
  # copy in the Nix store. That matters: lazy.nvim writes lazy-lock.json into
  # its own config directory, which a store path would forbid. This way the
  # lockfile lands back in this repo and can be committed, which is what pins
  # the plugin versions.
  xdg.configFile."nvim".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.dotfiles/.config/nvim";
  ##########################################################################
  # Claude Code
  #
  # `home.file`, not `xdg.configFile`: Claude Code reads ~/.claude, and
  # xdg.configFile is rooted at ~/.config — it would land these in
  # ~/.config/.claude, which nothing ever reads.
  #
  # Individual files, not the whole directory: ~/.claude also holds history,
  # caches, project transcripts and credentials. Linking the directory would
  # drag all of that into this public repo.
  #
  # CLAUDE.md points at AGENTS.md so the repo keeps one canonical set of
  # agent instructions, whatever tool happens to read it.
  #
  # settings.json is deliberately NOT managed here. Claude Code rewrites it
  # itself (/config, theme changes, statusline setup) by writing a temp file
  # and rename()ing it into place, which replaces the symlink with a regular
  # file instead of writing through it. Nix loses that race every time: the
  # file silently detaches from the repo, and the next activation aborts
  # because the backup from the previous activation is already there.
  #
  # ./.claude/settings.json stays in the repo as the seed to copy onto a new
  # machine, but ~/.claude/settings.json belongs to Claude Code.
  #
  # ~/.claude.json - the MCP servers, and project history beside them - is the
  # same story, and ./codex.nix merges the declared servers into it instead of
  # linking it, for the same reason.
  ##########################################################################
  home.file.".claude/CLAUDE.md".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.dotfiles/AGENTS.md";

  home.activation.claudeDenyLaunchctlSubmit = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    target="$HOME/.claude/settings.json"
    if [ -z "''${DRY_RUN_CMD:-}" ]; then
      if [ ! -e "$target" ]; then
        mkdir -p "$(dirname "$target")"
        echo '{}' > "$target"
      fi
      if ${pkgs.jq}/bin/jq -e 'type == "object"' "$target" >/dev/null 2>&1; then
        tmp="$(${pkgs.coreutils}/bin/mktemp "$target.hm.XXXXXX")"
        if ${pkgs.jq}/bin/jq '.permissions.deny = (((.permissions.deny // []) + ["Bash(launchctl submit:*)"]) | unique)' "$target" > "$tmp"; then
          mv "$tmp" "$target"
        else
          rm -f "$tmp"
        fi
      fi
    fi
  '';

  ##########################################################################
  # TurboFieldfare - local Gemma 4 26B server, OpenAI-compatible
  #
  # Deliberately NOT a Nix package.
  # Upstream ships source only - every release including 0.4 says "This is a
  # source-only release. It does not include model weights or application
  # binaries" - so a derivation would have to run `swift build` against the
  # macOS 26 SDK and the Metal 4 toolchain inside Nix's sandbox, which the
  # darwin stdenv does not provide. The model is worse: TurboFieldfareRepack
  # streams ~15 GB of byte ranges from a pinned Hugging Face revision, which
  # is neither reproducible nor something to keep in the store.
  #
  # Bootstrap once, by hand (see README.md):
  #   git clone https://github.com/drumih/turbo-fieldfare.git \
  #     ~/.local/share/turbo-fieldfare
  #   cd ~/.local/share/turbo-fieldfare
  #   swift build -c release --product TurboFieldfareServer
  #   swift run -c release TurboFieldfareRepack \
  #     --output scratch/gemma4.gturbo --overwrite
  #
  # What Nix owns is the process: its flags, its lifecycle and its logs. That
  # is the part worth having identical on every machine, and the part that is
  # easy to get subtly wrong by hand (binding beyond loopback, or forgetting
  # --max-context and silently getting a smaller window than the client
  # assumes).
  #
  # The wrapper exits 0 when the bootstrap has not been done. Paired with
  # KeepAlive.SuccessfulExit = false, that means "missing build -> stay quiet",
  # while a real crash of a running server still gets restarted. Without it,
  # launchd would respawn a nonexistent binary forever on a fresh machine.
  ##########################################################################
  launchd.agents.turbo-fieldfare = {
    enable = true;
    config = {
      ProgramArguments = [
        "${pkgs.writeShellScript "turbo-fieldfare-server" ''
          root="$HOME/.local/share/turbo-fieldfare"
          bin="$root/.build/release/TurboFieldfareServer"
          model="$root/scratch/gemma4.gturbo"

          if [ ! -x "$bin" ] || [ ! -e "$model" ]; then
            echo "turbo-fieldfare is not bootstrapped ($bin / $model missing);" \
                 "see dotfiles/README.md. Not starting."
            exit 0
          fi

          # --port and --max-context must match AI_BASE_URL / AI_MAX_CONTEXT in
          # PayCore Academy's .env.local. The server binds 127.0.0.1 with no
          # auth or TLS, so it must never be put behind a proxy or tunnel.
          exec "$bin" --model "$model" --port 8080 --max-context 16384
        ''}"
      ];
      RunAtLoad = true;
      KeepAlive = { SuccessfulExit = false; };
      # A crash loop against a 15 GB model would otherwise thrash the disk.
      ThrottleInterval = 30;
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/turbo-fieldfare.log";
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/turbo-fieldfare.log";
    };
  };

}



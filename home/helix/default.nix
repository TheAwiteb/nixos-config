{
  pkgs,
  flakeInputsPkgs,
  ...
}:
let
  helixGrammarOverlays = [
    (import ./helix-perl.nix)
  ];

  # Helix calls `rustPlatform.buildRustPackage` and passes it a function that
  # takes one argument and returns a set. This set should be passed to
  # `buildRustPackage`, but here I intercept it, add my patches, and then pass
  # it to the real `buildRustPackage`.
  #
  # I read the Helix flake multiple times; it is hard to understand, and I don't
  # think I can patch `helix-unwrapped` while keeping it inside the wrapper
  # other than this.
  patchedRustPlatform = pkgs.rustPlatform // {
    buildRustPackage =
      helixFn:
      let
        helixSet = (helixFn null);
        # Collect the patches that Helix upstream already declares plus our own
        patches = (helixSet.patches or [ ]) ++ [ ./my-patches.patch ];
        # Patch the upstream `Cargo.lock` so it matches the patched sources
        patchedLockFile = pkgs.runCommand "Cargo.lock" { } ''
          cp ${helixSet.cargoLock.lockFile} Cargo.lock
          chmod +w Cargo.lock
          ${pkgs.lib.concatMapStringsSep "\n" (p: "patch -p1 -f < ${p} || true") patches}
          cp Cargo.lock $out
        '';
        patchedSet = helixSet // {
          patches = patches;
          cargoLock = helixSet.cargoLock // {
            # Point the build at our locally patched copy of `Cargo.lock`
            lockFile = patchedLockFile;
          };
        };
      in
      pkgs.rustPlatform.buildRustPackage (_: patchedSet);
  };

  helixPatched = flakeInputsPkgs.helix.override {
    grammarOverlays = helixGrammarOverlays;
    rustPlatform = patchedRustPlatform;
  };
in
{
  imports = [
    ./keys-insert.nix
    ./keys-normal.nix
    ./keys-select.nix
    ./languages.nix
    ./themes
  ];

  # symlink `runtime` directory
  home.file.".config/helix/runtime" = {
    source = ./runtime;
    recursive = true;
  };

  programs.helix = {
    enable = true;
    package = helixPatched;
  };
  programs.helix.settings = {
    theme = "catppuccin_mocha_updated"; # Custom theme in ./themes/

    icons =
      let
        padding = left: right: { inherit left right; };
        icon = glyph: fg: padding: { inherit glyph fg padding; };
        todoSet = icon "" "#579ff2" (padding 0 2);
        tauriSet = icon "" "#ffc034" (padding 0 1);
      in
      {
        fs.enable = true;
        vcs.enable = true;
        kind.enable = true;

        kind = {
          type = icon "" "#89b4fa" (padding 1 2);
          macro = icon "" "#f9e2af" (padding 1 2);
        };

        fs.directory = {
          "src-tauri" = tauriSet;
        };

        fs.file.filename = {
          "TODO.md" = todoSet;
          "todo.md" = todoSet;
          "TODO" = todoSet;
          "todo" = todoSet;
          "tauri.conf.json" = tauriSet;
          "vite.config.ts" = icon "" "#9a35ff" (padding 0 2);
        };

        fs.file.extension = {
          tsx = icon "" "#129fee" (padding 0 2);
        };
      };

    editor = {
      end-of-line-diagnostics = "hint";
      cursorline = true;
      color-modes = true;
      line-number = "relative";
      scroll-lines = 6;
      trim-trailing-whitespace = true;
      bufferline = "always";
      mouse = false;
      rainbow-brackets = true;
      true-color = true;
      popup-border = "all";
    };

    editor.breadcrumb = {
      enable = true;
      path = "file";
    };

    editor.inline-diagnostics.cursor-line = "hint";

    editor.statusline = {
      left = [
        "mode"
        "version-control"
        "file-name"
        "total-line-numbers"
        "file-modification-indicator"
      ];
      right = [
        "diagnostics"
        "spacer"
        "workspace-diagnostics"
        "read-only-indicator"
        "primary-selection-length"
        "selections"
        "position"
        "file-encoding"
        "file-type"
      ];
      mode.normal = "𝙉";
      mode.insert = "𝙄";
      mode.select = "𝙎";
    };

    editor.lsp = {
      display-messages = true;
      display-progress-messages = true;
      auto-document-highlight = true;
      display-inlay-hints = true;
    };

    editor.whitespace.render = {
      newline = "none";
      space = "all";
      tab = "all";
    };

    editor.indent-guides = {
      render = true;
      character = "┊"; # Some characters that work well: "▏", "┆", "╎", "⸽"
    };

    editor.file-picker = {
      hidden = false;
      ignore = false;
      git-ignore = true;
    };
  };
}

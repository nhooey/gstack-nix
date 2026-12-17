{
  inputs,
  skillNamesFor,
  ...
}:
{
  imports = [
    inputs.devshell.flakeModule
    inputs.treefmt-nix.flakeModule
  ];

  perSystem =
    {
      pkgs,
      self',
      system,
      ...
    }:
    let
      inherit (pkgs) lib;
      inherit (self'.packages) gstack;
      inherit (gstack.passthru) skills src;
      skillNames = skillNamesFor lib src;
      skillPackages = lib.filterAttrs (key: _: lib.hasPrefix "agent-skill-" key) self'.packages;

      # The repository's maintenance tool, from pkgs/gstack/gstack-nix.sh.
      gstack-nix = pkgs.writeShellApplication {
        name = "gstack-nix";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gawk
          pkgs.git
          pkgs.gnugrep
          pkgs.gnused
          pkgs.nix
        ];
        text = builtins.readFile ../pkgs/gstack/gstack-nix.sh;
      };
    in
    {
      checks = {
        # Refuses the build if bun.lock references any package name
        # listed in pkgs/gstack/compromised-packages.txt (Mini Shai-Hulud, etc.).
        # Runs on `nix flake check` so supply-chain regressions surface
        # without a full FOD rebuild.
        supply-chain = gstack.passthru.supplyChainCheck;

        # The scan behind `supply-chain` rejects a listed name, and only
        # exact package names, and fails on inputs it cannot read: fixture
        # lockfiles in tests/fixtures/supply-chain-scan.
        supply-chain-scan =
          pkgs.runCommand "supply-chain-scan-test" { nativeBuildInputs = [ pkgs.bun ]; }
            ''
              bash ${../tests/unit/supply-chain-scan.sh} \
                ${../pkgs/gstack/supply-chain-scan.sh} ${../tests/fixtures/supply-chain-scan}
              touch $out
            '';

        # gstack-nix's argument parsing and its edits to pkgs/gstack/default.nix.
        gstack-nix = pkgs.runCommand "gstack-nix-test" { } ''
          bash ${../tests/integration/gstack-nix.sh} ${../pkgs/gstack/gstack-nix.sh} ${../pkgs/gstack/default.nix}
          touch $out
        '';

        # Every packaged skill is rendered to point at the store, not at
        # ~/.claude/skills/gstack.
        skills-render = pkgs.runCommand "skills-render-test" { } ''
          bash ${../tests/integration/skills-render.sh} ${skills} ${lib.escapeShellArgs skillNames}
          touch $out
        '';

        # `nix flake check` only evaluates packages; this builds them all,
        # so a failed upstream patch (--replace-fail) or a broken skill
        # package fails the check.
        packages = pkgs.linkFarmFromDrvs "gstack-nix-packages" (
          lib.attrValues skillPackages
          ++ [
            gstack
            gstack-nix
          ]
        );
      };

      treefmt = {
        projectRootFile = "flake.nix";
        # Only nixfmt: shfmt, prettier and the like would force opinions
        # on consumers, so each needs its excludes worked out before it
        # is enabled.
        programs.nixfmt.enable = true;
        settings.global.excludes = [
          "**/*.lock"
          ".agents/**"
          ".claude/**"
        ];
        settings.formatter.markdown-sentence-per-line = {
          command = pkgs.lib.getExe inputs.document-skills.packages.${system}.markdown-sentence-per-line;
          includes = [ "*.md" ];
        };
      };

      devshells.default = {
        name = "gstack-nix-dev";
        motd = ''
          {bold}{14}🥞 Entering gstack-nix dev shell{reset}
          Run {bold}menu{reset} to list available commands.
        '';

        packages = [
          pkgs.gh
          pkgs.git
          pkgs.jq
          pkgs.nix
          pkgs.ripgrep
        ];

        commands = [
          {
            category = "ci";
            name = "check";
            help = "Run all flake checks";
            command = "nix flake check";
          }
          {
            category = "ci";
            name = "fmt-check";
            help = "Verify formatting without writing changes";
            command = "nix fmt -- --ci";
          }
          {
            category = "dev";
            name = "fmt";
            help = "Format all files";
            command = "nix fmt";
          }
          {
            category = "maintenance";
            package = gstack-nix;
            help = "Re-pin gstack's source and node_modules hashes (gstack-nix pin)";
          }
          {
            category = "maintenance";
            name = "update-flake";
            help = "Update flake.lock inputs";
            command = "nix flake update";
          }
        ];
      };
    };
}

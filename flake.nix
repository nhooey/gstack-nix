{
  description = "gstack-nix — Nix packaging for gstack, consumable by NUR";

  inputs = {
    # Track the rolling `nixos-unstable` channel so gstack picks up recent Bun
    # and Node releases. Switch to `nixos-XX.YY` if you'd rather have boring
    # upgrades.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    # aarch64-darwin only: the node_modules hash for gstack 088bfc5 has been
    # computed only there. Override this input with github:nix-systems/default
    # (or another nix-systems list) once pkgs/gstack/default.nix has the other hashes.
    systems.url = "github:nix-systems/aarch64-darwin";

    # `agent-skills-nix` is the builder library used below (`lib.mkSkillFlake`)
    # to package each rendered gstack skill as `agent-skill-garrytan-<name>`.
    agent-skills-nix = {
      url = "github:nhooey/agent-skills-nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
      };
    };
  };

  outputs =
    {
      nixpkgs,
      flake-parts,
      systems,
      ...
    }@inputs:
    let
      # Every upstream skill: a top-level folder with a SKILL.md template,
      # except these. The root `gstack` skill routes to all the others,
      # and a consumer installs only the ones it picks; `claude-code` and
      # `connect-chrome` have templates that render nothing for Claude Code.
      notRendered = [
        "claude-code"
        "connect-chrome"
        "gstack"
      ];

      skillNamesFor =
        lib: src:
        lib.filter (
          name: !lib.elem name notRendered && builtins.pathExists "${src}/${name}/SKILL.md.tmpl"
        ) (lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir src)));
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = import systems;

      imports = [
        inputs.flake-parts.flakeModules.partitions
      ];

      partitionedAttrs = {
        checks = "dev";
        devShells = "dev";
        formatter = "dev";
      };

      partitions.dev = {
        extraInputsFlake = ./dev;
        module = {
          _module.args = {
            inherit skillNamesFor;
          };
          imports = [
            ./dev/flake-module.nix
          ];
        };
      };

      perSystem =
        { pkgs, system, ... }:
        let
          inherit (pkgs) lib;
          gstack = pkgs.callPackage ./pkgs/gstack { };
          inherit (gstack.passthru) skills src;

          skillNames = skillNamesFor lib src;

          # One `agent-skill-garrytan-<name>` package per skill, from its
          # rendered folder, so an agent-skills-nix consumer can list gstack-nix
          # as a source and pick skills by name, with a `prefix` if it wants one.
          skillPackages = lib.foldl' (
            acc: name:
            acc
            //
              lib.filterAttrs (key: _: lib.hasPrefix "agent-skill-" key)
                (inputs.agent-skills-nix.lib.mkSkillFlake {
                  inherit nixpkgs;
                  skillName = name;
                  source.owner = "garrytan";
                  src = "${skills}/${name}";
                  systems = [ system ];
                  description = "gstack skill: ${name}";
                  inherit (gstack.passthru.gstack) version;
                }).packages.${system}
          ) { } skillNames;
        in
        {
          packages = skillPackages // {
            inherit gstack;
            default = gstack;
          };
        };
    };
}

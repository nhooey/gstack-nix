# nix-gstack

A Nix flake packaging [gstack](https://github.com/garrytan/gstack): a hermetic build of its binaries in `pkgs/gstack/default.nix`, and one `agent-skill-garrytan-<name>` package per gstack skill for agent-skills-nix consumers.
The build is pinned by a per-system `nodeModulesHash` table, computed only for `aarch64-darwin`, the one system the flake builds for.

## Build and test

- `nix develop`: the dev shell, with the `check`, `fmt`, `fmt-check` and `update-flake` commands, and `nix-gstack pin` to re-pin gstack's source and `nodeModulesHash` to a new upstream commit.
- Project AI skills are declared in `.agents/skills.yaml` and reconciled into `.agents/skills/`.
- `nix build`: builds `gstack`, the default package.
- `nix flake check`: runs the supply-chain check, which refuses a `bun.lock` naming any package in `pkgs/gstack/compromised-packages.txt`; the tests under `tests/{unit,integration,fixtures}/`; a build of every package; and fails on any file `nix fmt` would change.
- `nix fmt`: formats every Nix file with nixfmt.

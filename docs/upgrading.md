# Upgrading Blood & `bloodywork`

Blood is pre-alpha with no backward compatibility before 1.0, so global Blood toolchain updates and `bloodywork` project migrations are intentionally split into **two independent scripts** plus an **Antigravity agent skill**:

- **Part 1 — Global Blood (`scripts/update-blood.sh`):** updates `~/.blood/toolchains/`, fast-forwards `~/dev/blood`, and syncs the global Blood agent skill. **Never touches `bloodywork`.**
- **Part 2 — `bloodywork` project (`scripts/upgrade-bloodywork.sh`):** migrates `bloodywork` on a dedicated Git branch, verifies `check`/`lint`/`test`, and atomically replaces `~/.local/bin/bloodywork` only after every gate passes. **Never runs `blood update` or modifies `~/dev/blood`.**
- **Agent skill (`.agents/skills/blood-upgrade/SKILL.md`):** guides coding agents to run the scripts in order and resolve any leftover manual compiler, capability, or API changes.

Because `workspace.blood` pins `toolchain: "X.Y.Z"`, upgrading your global default Blood compiler will never silently break `bloodywork` — Blood automatically dispatches to the pinned toolchain until you choose to migrate.

---

## Quick Start

```sh
# 1. Check for a newer Blood release (read-only)
./scripts/update-blood.sh --check

# 2. Update global Blood, ~/dev/blood, and ~/.gemini/config/skills/blood
./scripts/update-blood.sh

# 3. Migrate bloodywork on branch `upgrade/blood-<VER>` and reinstall ~/.local/bin/bloodywork
./scripts/upgrade-bloodywork.sh
```

Review the branch diff (`git diff main..HEAD`), then merge `upgrade/blood-<VER>` into `main` when satisfied.

---

## Part 1: `scripts/update-blood.sh`

Updates your machine's global Blood environment without altering `bloodywork`:

1. Runs `blood update` (installs the newest release into `~/.blood/toolchains/v<VER>/` and updates `~/.blood/default`, keeping older pinned versions installed).
2. Fast-forwards `~/dev/blood` with `git pull --ff-only` if the working tree is clean (skips with a warning if dirty or diverged).
3. Symlinks `~/.gemini/config/skills/blood` -> `~/.blood/default/share/skill` so coding agents always read the `SKILL.md`, `references/`, `std.sig`, and `pkg.sig` matching your default compiler.
4. Prints the paths to `UPGRADE.md`, `api-diff.txt`, and the exact `upgrade-bloodywork.sh` command to run next.

### Options

| Flag | Default | Description |
|---|---|---|
| `--check` | off | Read-only check for newer Blood releases, `~/dev/blood` commits behind upstream, and skill symlink state |
| `--no-pull` | off | Skip pulling `~/dev/blood` |
| `--no-skill` | off | Skip syncing `~/.gemini/config/skills/blood` |
| `--force-skill` | off | Replace an existing non-symlink directory at `--skill-dir` |
| `--blood-repo DIR` | `~/dev/blood` | Path to local Blood repository clone (env: `BLOOD_REPO`) |
| `--skill-dir PATH` | `~/.gemini/config/skills/blood` | Path for the global Blood skill symlink (env: `BLOOD_SKILL_LINK`) |

---

## Part 2: `scripts/upgrade-bloodywork.sh`

Migrates `bloodywork` to an already-installed Blood toolchain safely:

1. Auto-detects the target version (`--to`, defaulting to `~/.blood/default`) and starting version (`--from`, read from `workspace.blood` `toolchain:` or `package.lock`).
2. Creates and switches to Git branch `upgrade/blood-<TO>` (leaving `main` untouched).
3. Runs `BLOOD_TOOLCHAIN=<TO> blood pkg update` and commits `package.lock` (required so `blood rewrite --apply` sees a clean Git tree).
4. Runs cumulative `BLOOD_TOOLCHAIN=<TO> blood rewrite --to <TO> --from <FROM> --apply`.
5. Pins `toolchain: "<TO>"` in `workspace.blood`.
6. Rebuilds the local Blood store (`blood load .`) and runs the full finish gate: `blood check`, `blood lint --fix`, `blood lint`, and `blood test`.
7. Only after all checks pass: builds `bloodywork.main --release` to a temp file next to `~/.local/bin/bloodywork`, smoke-tests `status`, and atomically swaps it in with `mv -f` (avoiding `ETXTBSY` while `bloodywork mcp` is running).
8. Reports any live `bloodywork mcp` or `bloodywork watch` processes still running the previous binary in memory.

### Options

| Flag | Default | Description |
|---|---|---|
| `--to VER` | `~/.blood/default` | Target Blood version (leading `v` optional, e.g. `0.0.30`) |
| `--from VER` | auto-detected | Starting Blood version (from `workspace.blood` or `package.lock`) |
| `--preview`, `--dry-run` | off | Preview `blood pkg update --dry-run` (and `blood rewrite` if `package.lock` already matches) without editing files |
| `--no-branch` | off | Stay on the current Git branch (used when resuming after manual fixes) |
| `--allow-dirty` | off | Allow running with uncommitted changes |
| `--skip-rewrite` | off | Skip `pkg update` and `rewrite`; jump straight to `blood load`, checks, tests, and atomic install |
| `--no-lint-fix` | off | Skip `blood lint --fix` |
| `--no-install` | off | Run verification only; do not rebuild or replace `~/.local/bin/bloodywork` |
| `--restart-mcp` | off | Send `SIGTERM` to running `bloodywork mcp` processes after install so MCP clients respawn the new binary |
| `--bin PATH` | `~/.local/bin/bloodywork` | Binary install destination (env: `BLOODYWORK_BIN`) |

---

## Handling Manual Migration Steps

When a Blood release introduces breaking changes that cannot be rewritten automatically, `upgrade-bloodywork.sh` exits early on `upgrade/blood-<TO>` without modifying `main` or `~/.local/bin/bloodywork`:

### 1. New capability or FFI approval required during `blood pkg update`

If a first-party dependency adds a capability or requires `allow_ffi: true` (for example, `git` in `pkg/impact/package.blood` in Blood `0.0.29+`), `blood pkg update` prints the exact manifest line needed and exits without modifying `package.lock`.

```sh
# 1. Update the reported package.blood or workspace.blood manifest
# 2. Commit the manifest change on upgrade/blood-<TO>
git add pkg/... workspace.blood
git commit -m "chore: update dependency capabilities for Blood <TO>"

# 3. Resume the upgrade from the existing branch
./scripts/upgrade-bloodywork.sh --to <TO> --no-branch
```

### 2. Compile, lint, or test failures after `blood rewrite`

1. Inspect `~/.blood/toolchains/v<TO>/share/migrations/UPGRADE.md` and `api-diff.txt`.
2. Fix the remaining errors in `bloodywork` (keeping each member's `caps` minimal per `AGENTS.md`).
3. Resume verification and atomic install without re-running `rewrite`:

```sh
./scripts/upgrade-bloodywork.sh --to <TO> --no-branch --skip-rewrite
```

### 3. Reloading running `bloodywork mcp` / `bloodywork watch` processes

Because the install uses an atomic `mv -f`, running processes keep executing their previous binary in memory until restarted:

- **MCP server (`bloodywork mcp`):** restart your editor/CLI session, or pass `--restart-mcp` when running `upgrade-bloodywork.sh` outside an active agent turn so your MCP host respawns the new binary.
- **Background watcher (`bloodywork watch`):** stop and restart your watcher command.

---

## Using the `blood-upgrade` Agent Skill

The repository includes an Antigravity skill at [`.agents/skills/blood-upgrade/SKILL.md`](../.agents/skills/blood-upgrade/SKILL.md).

Link it globally once so any Antigravity session can invoke it:

```sh
ln -sfn "$PWD/.agents/skills/blood-upgrade" ~/.gemini/config/skills/blood-upgrade
```

Then ask your agent:
- *"Check if a newer Blood release is available"* (runs `update-blood.sh --check`)
- *"Update Blood and migrate bloodywork to the latest version"* (runs Part 1, then Part 2, fixes any remaining breaking changes against `UPGRADE.md`/`api-diff.txt`, verifies all tests, and rebuilds `~/.local/bin/bloodywork`)

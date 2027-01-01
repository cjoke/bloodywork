# Upgrading Blood & `bloodywork`

Blood is pre-alpha with no backward compatibility before 1.0. To let you stay on the newest Blood globally without breaking `bloodywork`, upgrades are split into **two scripts** plus an **Antigravity skill**:

| Tool | Scope | What it touches |
|---|---|---|
| [`scripts/update-blood.sh`](../scripts/update-blood.sh) | **Global Blood** | `~/.blood/toolchains/`, `~/dev/blood`, `~/.gemini/config/skills/blood`. **Never touches `bloodywork`.** |
| [`scripts/upgrade-bloodywork.sh`](../scripts/upgrade-bloodywork.sh) | **`bloodywork` repo** | Creates branch `upgrade/blood-<VER>`, updates `package.lock` & `workspace.blood`, runs `rewrite`/`check`/`lint`/`test`, atomically replaces `~/.local/bin/bloodywork` only if everything passes. **Never touches `main` or `~/dev/blood`.** |
| [`.agents/skills/blood-upgrade/SKILL.md`](../.agents/skills/blood-upgrade/SKILL.md) | **Agent workflow** | Lets an Antigravity agent run both scripts and fix any leftover breaking changes automatically. |

### How branch & toolchain isolation works

- **`workspace.blood` pins `toolchain: "X.Y.Z"`.** When you run `blood` inside `bloodywork`, Blood automatically dispatches to that pinned version under `~/.blood/toolchains/v<X.Y.Z>/`, even after you install a newer global default.
- **Day-to-day work belongs on `main`** (or feature branches cut from `main`).
- **`upgrade/blood-<VER>` is temporary.** `upgrade-bloodywork.sh` creates it so an upgrade never dirties `main`. Once verified, merge it into `main` and delete the temporary branch (or delete it to abort cleanly).
- **`~/.local/bin/bloodywork` is only replaced after `check`, `lint`, and `test` all pass**, using an atomic `mv -f` so running `bloodywork mcp` processes don't hit `ETXTBSY`.

---

## Step-by-Step: Standard Upgrade

Run from the `bloodywork` repository root (starting on a clean `main` branch):

### Step 1 — Update global Blood (safe anytime)

```sh
./scripts/update-blood.sh --check   # optional read-only check
./scripts/update-blood.sh           # installs new toolchain, pulls ~/dev/blood, syncs Blood skill
```

*(If you don't maintain a local `~/dev/blood` checkout or Antigravity skill symlink, pass `--no-pull --no-skill`.)*

**State after Step 1:** Global `blood` is on `<NEW>`, `~/dev/blood` is pulled, `~/.gemini/config/skills/blood` matches `<NEW>`. `bloodywork` is still untouched on `main` and still compiles with its pinned older toolchain.

### Step 2 — Migrate `bloodywork` on a temporary branch

```sh
./scripts/upgrade-bloodywork.sh     # defaults to ~/.blood/default (or pass --to X.Y.Z)
```

What this does automatically:
1. Creates and switches to branch `upgrade/blood-<NEW>`.
2. Runs `BLOOD_TOOLCHAIN=<NEW> blood pkg update` and commits `package.lock`.
3. Runs cumulative `blood rewrite --to <NEW> --from <OLD> --apply`.
4. Pins `toolchain: "<NEW>"` in `workspace.blood`.
5. Runs `blood load .`, `blood check`, `blood lint --fix`, `blood lint`, and `blood test`.
6. Builds `bloodywork.main --release`, smoke-tests `status`, and atomically installs `~/.local/bin/bloodywork`.

**State after Step 2 (on success):**
- **Active Git branch:** `upgrade/blood-<NEW>` (with `workspace.blood` and any rewritten files modified — review before committing).
- **`main`:** still untouched at the previous version.
- **Disk binary (`~/.local/bin/bloodywork`):** updated to the new release build (new CLI calls use it immediately).
- **Running `bloodywork mcp` / `watch`:** still running the previous binary in memory until restarted.

### Step 3 — Review, commit, merge to `main`, and clean up

```sh
git status -sb
git diff                             # review remaining edits (e.g. workspace.blood)
git add -A && git commit -m "chore: finish Blood <NEW> upgrade"

git switch main
git merge --ff-only upgrade/blood-<NEW>
git branch -d upgrade/blood-<NEW>
# git push                           # when ready to publish
```

**State after Step 3:** Back on `main`, fully upgraded and pinned to `<NEW>`, temporary branch deleted. Resume normal work on `main`.

### Step 4 — Reload live MCP / watcher processes

- **`bloodywork mcp`:** restart your Antigravity/editor session (or run `upgrade-bloodywork.sh --restart-mcp` outside an active agent turn so the MCP host respawns the new binary).
- **`bloodywork watch`:** stop and restart your watcher command.

---

## Common Scenarios

### Scenario A: Check for updates without changing anything

```sh
./scripts/update-blood.sh --check
./scripts/upgrade-bloodywork.sh --preview
```

Read-only. Shows whether a newer Blood release exists, whether `~/dev/blood` is behind upstream, and previews `blood pkg update --dry-run`.

### Scenario B: Update global Blood, but defer upgrading `bloodywork`

```sh
./scripts/update-blood.sh
```

Stop there. Because `workspace.blood` pins `toolchain:`, `bloodywork` keeps using its older installed toolchain under `~/.blood/toolchains/` until you run `upgrade-bloodywork.sh`.

### Scenario C: Upgrade stops during `blood pkg update` (new `caps` or `allow_ffi` needed)

Blood refuses to silently expand dependency permissions. If a first-party package adds a capability or requires `allow_ffi: true`, `blood pkg update` prints the exact manifest snippet and exits without modifying `package.lock`.

```sh
# 1. Edit the reported app/package.blood, pkg/*/package.blood, or workspace.blood
# 2. Commit the manifest change on upgrade/blood-<NEW>
git add app/ pkg/ workspace.blood
git commit -m "chore: update dependency capabilities for Blood <NEW>"

# 3. Resume on the existing branch (do NOT create a new branch)
./scripts/upgrade-bloodywork.sh --to <NEW> --no-branch
```

### Scenario D: Upgrade stops during `blood rewrite`, `check`, `lint`, or `test`

`upgrade-bloodywork.sh` exits early on `upgrade/blood-<NEW>` **without touching `main` or `~/.local/bin/bloodywork`**.

```sh
# 1. Read the migration notes shipped with the new toolchain:
#    ~/.blood/toolchains/v<NEW>/share/migrations/UPGRADE.md
#    ~/.blood/toolchains/v<NEW>/share/migrations/api-diff.txt
# 2. Fix the remaining compiler/API/test errors on upgrade/blood-<NEW>
#    (keep member `caps` minimal per AGENTS.md)
# 3. Resume verification & atomic install without re-running rewrite:
./scripts/upgrade-bloodywork.sh --to <NEW> --no-branch --skip-rewrite
```

### Scenario E: Test an upgrade without replacing `~/.local/bin/bloodywork`

```sh
./scripts/upgrade-bloodywork.sh --to <NEW> --no-install
```

Runs the full branch migration, `check`, `lint`, and `test`, but leaves your installed `~/.local/bin/bloodywork` untouched.

### Scenario F: Abort / roll back an unwanted or broken upgrade

Because `main` is never touched during migration:

```sh
git switch main
git branch -D upgrade/blood-<NEW>
```

If `upgrade-bloodywork.sh` had already installed a new binary before you decided to roll back, rebuild the previous binary from `main`:

```sh
blood load . && blood build --release bloodywork.main -o ~/.local/bin/bloodywork.tmp && mv -f ~/.local/bin/bloodywork.tmp ~/.local/bin/bloodywork
```

### Scenario G: Let an Antigravity agent handle the upgrade

Link the bundled skill globally once (from the `bloodywork` repository root):

```sh
ln -sfn "$PWD/.agents/skills/blood-upgrade" ~/.gemini/config/skills/blood-upgrade
```

Then ask the agent: *"Update Blood and migrate bloodywork to the latest version."* It will run Part 1, run Part 2, read `UPGRADE.md` + `api-diff.txt` to fix any remaining breaking changes, verify all checks/tests, and reinstall `~/.local/bin/bloodywork`.

---

## Script Reference

### `scripts/update-blood.sh`

| Flag | Default | Description |
|---|---|---|
| `--check` | off | Read-only check for newer Blood releases, `~/dev/blood` upstream commits, and skill symlink |
| `--no-pull` | off | Skip `git pull --ff-only` in `~/dev/blood` |
| `--no-skill` | off | Skip syncing `~/.gemini/config/skills/blood` |
| `--force-skill` | off | Replace an existing non-symlink directory at `--skill-dir` |
| `--blood-repo DIR` | `~/dev/blood` | Path to Blood git checkout (env: `BLOOD_REPO`) |
| `--skill-dir PATH` | `~/.gemini/config/skills/blood` | Path for global Blood skill symlink (env: `BLOOD_SKILL_LINK`) |

### `scripts/upgrade-bloodywork.sh`

| Flag | Default | Description |
|---|---|---|
| `--to VER` | `~/.blood/default` | Target Blood version (`v` prefix optional, e.g. `0.0.30`) |
| `--from VER` | auto-detected | Starting version (read from `workspace.blood` or `package.lock`) |
| `--preview`, `--dry-run` | off | Preview `pkg update --dry-run` (and `rewrite` if lock matches) without editing files |
| `--no-branch` | off | Stay on current branch (for resuming after manual fixes) |
| `--allow-dirty` | off | Allow running with uncommitted changes |
| `--skip-rewrite` | off | Skip `pkg update` & `rewrite`; run `load`, `check`, `lint`, `test`, and atomic install |
| `--no-lint-fix` | off | Skip `blood lint --fix` |
| `--no-install` | off | Skip building and installing `~/.local/bin/bloodywork` |
| `--restart-mcp` | off | `SIGTERM` running `bloodywork mcp` processes after install so MCP hosts respawn them |
| `--bin PATH` | `~/.local/bin/bloodywork` | Binary install path (env: `BLOODYWORK_BIN`) |

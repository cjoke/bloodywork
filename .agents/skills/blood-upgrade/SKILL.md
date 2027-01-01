---
name: blood-upgrade
description: >-
  Use this skill when upgrading the global Blood toolchain, updating ~/dev/blood
  and the Blood agent skill, or migrating ~/dev/bloodywork to a newer Blood
  release (including resolving leftover breaking changes after `blood rewrite`
  and atomically rebuilding `~/.local/bin/bloodywork`).
---

# Upgrading Blood & `bloodywork`

Keep global Blood updates and `bloodywork` project migrations strictly separated into two scripts under `~/dev/bloodywork/scripts/`:

1. **Part 1 — Global Blood toolchain, clone, and skill:**
   [update-blood.sh](../../../scripts/update-blood.sh)
   Updates `~/.blood/toolchains/` (`blood update`), fast-forwards `~/dev/blood` when clean, and syncs `~/.gemini/config/skills/blood -> ~/.blood/default/share/skill`. Never modifies `~/dev/bloodywork`.
2. **Part 2 — `bloodywork` migration, verification, and binary reinstall:**
   [upgrade-bloodywork.sh](../../../scripts/upgrade-bloodywork.sh)
   Creates `upgrade/blood-<VER>`, updates and commits `package.lock`, runs cumulative `blood rewrite --to <VER> --from <OLD> --apply`, pins `toolchain:` in `workspace.blood`, runs `blood load .`, `blood check`, `blood lint --fix`, `blood lint`, `blood test`, and atomically installs `~/.local/bin/bloodywork` only after all gates pass.

## Workflow

### Step 1: Update Blood (global)

Check first, or update directly:

```sh
~/dev/bloodywork/scripts/update-blood.sh --check
~/dev/bloodywork/scripts/update-blood.sh
```

Read the release migration notes before touching `bloodywork`:
- `~/.blood/toolchains/v<VER>/share/migrations/UPGRADE.md`
- `~/.blood/toolchains/v<VER>/share/migrations/api-diff.txt`
- Refreshed Blood skill: `~/.gemini/config/skills/blood/SKILL.md`

### Step 2: Upgrade `bloodywork` (isolated branch)

Optional preview, then run the full upgrade:

```sh
~/dev/bloodywork/scripts/upgrade-bloodywork.sh --to <VER> --preview
~/dev/bloodywork/scripts/upgrade-bloodywork.sh --to <VER>
```

### Step 3: If `upgrade-bloodywork.sh` stops on manual migration errors

The script leaves `main` and `~/.local/bin/bloodywork` untouched on failure and stays on `upgrade/blood-<VER>`.

1. **If it stopped on `blood pkg update` (authority approval, exit 3):**
   - Update the reported `app/package.blood`, `pkg/*/package.blood`, or `workspace.blood` (`caps`, `allow_ffi`, or `grants`), commit the manifest change on `upgrade/blood-<VER>`, and resume **with rewrite still enabled**:
     ```sh
     ~/dev/bloodywork/scripts/upgrade-bloodywork.sh --to <VER> --no-branch
     ```
2. **If it stopped on `blood rewrite`, `check`, `lint`, or `test`:**
   - Read `~/.blood/toolchains/v<VER>/share/migrations/UPGRADE.md` + `api-diff.txt` and the refreshed `~/.gemini/config/skills/blood/SKILL.md`.
   - Apply the minimal fixes in `~/dev/bloodywork`, preserving `AGENTS.md` least-privilege rules (`caps` minimal; concrete host `provide { ... }` only in `app/` and `test` blocks).
   - Resume verification and atomic install without re-running `rewrite`:
     ```sh
     ~/dev/bloodywork/scripts/upgrade-bloodywork.sh --to <VER> --no-branch --skip-rewrite
     ```
3. **Finish locally — never `git push` automatically:**
   - Review `git diff` (or `git_impact`) and commit fixes on `upgrade/blood-<VER>`.
   - Ask before merging into `main` or passing `--restart-mcp` (killing a live `bloodywork mcp` process during an active agent turn drops the current session's MCP connection).
   - Always wait to `git push` until everything is confirmed running smoothly and the user explicitly asks to push.
   - Full scenarios and rollback steps: [docs/upgrading.md](../../../docs/upgrading.md).

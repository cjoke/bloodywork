#!/usr/bin/env bash
set -euo pipefail

# Part 1: Update the global Blood toolchain, optional ~/dev/blood git clone,
# and global Antigravity Blood skill symlink.
# Never modifies ~/dev/bloodywork (use scripts/upgrade-bloodywork.sh for that).

BLOOD_HOME="${BLOOD_HOME:-$HOME/.blood}"
BLOOD_REPO="${BLOOD_REPO:-$HOME/dev/blood}"
SKILL_LINK="${BLOOD_SKILL_LINK:-$HOME/.gemini/config/skills/blood}"

CHECK_ONLY=0
PULL_REPO=1
SYNC_SKILL=1
FORCE_SKILL=0

usage() {
    cat <<'EOF'
Usage: update-blood.sh [OPTIONS]

Update global Blood tooling without touching bloodywork:
  1. Run `blood update` (updates ~/.blood/toolchains/ and default symlink)
  2. Fast-forward pull ~/dev/blood (when clean)
  3. Sync ~/.gemini/config/skills/blood -> ~/.blood/default/share/skill

Options:
  --check            Check for updates without modifying anything
  --no-pull          Skip updating the ~/dev/blood git clone
  --no-skill         Skip syncing the Blood agent skill symlink
  --force-skill      Replace an existing non-symlink directory at --skill-dir
  --blood-repo DIR   Path to Blood git checkout (default: ~/dev/blood)
  --skill-dir PATH   Path for Blood agent skill symlink
                     (default: ~/.gemini/config/skills/blood)
  -h, --help         Show this help
EOF
}

log() { printf '[update-blood] %s\n' "$*"; }
warn() { printf '[update-blood] WARN: %s\n' "$*" >&2; }
die() { printf '[update-blood] ERROR: %s\n' "$*" >&2; exit 1; }

while [ $# -gt 0 ]; do
    case "$1" in
        --check) CHECK_ONLY=1 ;;
        --no-pull) PULL_REPO=0 ;;
        --no-skill) SYNC_SKILL=0 ;;
        --force-skill) FORCE_SKILL=1 ;;
        --blood-repo)
            [ $# -ge 2 ] || die "--blood-repo requires a directory"
            BLOOD_REPO="$2"
            shift
            ;;
        --skill-dir)
            [ $# -ge 2 ] || die "--skill-dir requires a path"
            SKILL_LINK="$2"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "Unknown option: $1 (try --help)"
            ;;
    esac
    shift
done

if [ -d "$BLOOD_HOME/bin" ]; then
    case ":$PATH:" in
        *":$BLOOD_HOME/bin:"*) ;;
        *) export PATH="$BLOOD_HOME/bin:$PATH" ;;
    esac
fi

command -v blood >/dev/null 2>&1 || die "blood binary not found in PATH or $BLOOD_HOME/bin"

default_version() {
    if [ -L "$BLOOD_HOME/default" ]; then
        local target base
        target="$(readlink "$BLOOD_HOME/default")"
        base="$(basename "$target")"
        printf '%s\n' "${base#v}"
        return 0
    fi
    blood --version | awk '{print $2}'
}

OLD_VER="$(default_version)"
UPDATE_AVAILABLE=0
log "Current default Blood toolchain: $OLD_VER"

# 1. Blood toolchain check/update
if [ "$CHECK_ONLY" -eq 1 ]; then
    set +e
    blood update --check
    rc=$?
    set -e
    case "$rc" in
        0) log "Toolchain is up to date (or no rollout available)." ;;
        1)
            UPDATE_AVAILABLE=1
            log "A newer Blood toolchain is available! Run without --check to install."
            ;;
        *) die "blood update --check failed (exit $rc)" ;;
    esac
else
    log "Running blood update..."
    blood update
fi

NEW_VER="$(default_version)"
if [ "$NEW_VER" != "$OLD_VER" ]; then
    log "Default Blood toolchain updated: $OLD_VER -> $NEW_VER"
else
    log "Default Blood toolchain remains: $NEW_VER"
fi

# 2. Update ~/dev/blood git clone
if [ "$PULL_REPO" -eq 1 ]; then
    if [ -d "$BLOOD_REPO/.git" ]; then
        branch="$(git -C "$BLOOD_REPO" rev-parse --abbrev-ref HEAD)"
        if [ "$CHECK_ONLY" -eq 1 ]; then
            log "Checking upstream for $BLOOD_REPO ($branch)..."
            git -C "$BLOOD_REPO" fetch --quiet
            if behind="$(git -C "$BLOOD_REPO" rev-list --count 'HEAD..@{u}' 2>/dev/null)"; then
                if [ "$behind" -gt 0 ]; then
                    log "$BLOOD_REPO is $behind commit(s) behind upstream."
                else
                    log "$BLOOD_REPO is up to date with upstream."
                fi
            else
                warn "$BLOOD_REPO ($branch) has no upstream tracking branch."
            fi
        else
            if [ -n "$(git -C "$BLOOD_REPO" status --porcelain)" ]; then
                warn "$BLOOD_REPO has uncommitted changes; skipping git pull."
            else
                log "Pulling $BLOOD_REPO ($branch) with --ff-only..."
                if ! git -C "$BLOOD_REPO" pull --ff-only; then
                    warn "Fast-forward pull failed in $BLOOD_REPO; resolve manually."
                fi
            fi
        fi
    else
        warn "Blood git clone not found at $BLOOD_REPO; skipping pull."
    fi
fi

# 3. Sync global Blood agent skill symlink
if [ "$SYNC_SKILL" -eq 1 ]; then
    SKILL_TARGET="$BLOOD_HOME/default/share/skill"
    if [ ! -f "$SKILL_TARGET/SKILL.md" ]; then
        warn "Bundled skill not found at $SKILL_TARGET/SKILL.md; skipping skill sync."
    elif [ "$CHECK_ONLY" -eq 1 ]; then
        if [ -L "$SKILL_LINK" ] && [ "$(readlink "$SKILL_LINK")" = "$SKILL_TARGET" ]; then
            log "Blood skill symlink is synced: $SKILL_LINK -> $SKILL_TARGET"
        else
            log "Blood skill symlink needs sync: $SKILL_LINK -> $SKILL_TARGET"
        fi
    else
        mkdir -p "$(dirname "$SKILL_LINK")"
        if [ -e "$SKILL_LINK" ] && [ ! -L "$SKILL_LINK" ]; then
            if [ "$FORCE_SKILL" -eq 1 ]; then
                rm -rf "$SKILL_LINK"
                ln -sfn "$SKILL_TARGET" "$SKILL_LINK"
                log "Replaced $SKILL_LINK with symlink -> $SKILL_TARGET"
            else
                warn "$SKILL_LINK exists and is not a symlink; re-run with --force-skill to replace."
            fi
        else
            ln -sfn "$SKILL_TARGET" "$SKILL_LINK"
            log "Synced Blood skill: $SKILL_LINK -> $SKILL_TARGET (v$NEW_VER)"
        fi
    fi
fi

# 4. Summary & next step
MIG_DIR="$BLOOD_HOME/toolchains/v$NEW_VER/share/migrations"
printf '\n'
log "Installed toolchains:"
blood toolchain list
if [ -d "$MIG_DIR" ]; then
    log "Migration notes: $MIG_DIR/UPGRADE.md"
    [ -f "$MIG_DIR/api-diff.txt" ] && log "API diff:        $MIG_DIR/api-diff.txt"
fi
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ "$CHECK_ONLY" -eq 1 ] && [ "$UPDATE_AVAILABLE" -eq 1 ]; then
    log "Next steps:"
    printf '  %s/update-blood.sh\n' "$SCRIPT_DIR"
    printf '  %s/upgrade-bloodywork.sh\n' "$SCRIPT_DIR"
else
    log "Next step (when ready to migrate bloodywork):"
    printf '  %s/upgrade-bloodywork.sh --to %s\n' "$SCRIPT_DIR" "$NEW_VER"
fi

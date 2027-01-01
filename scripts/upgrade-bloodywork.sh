#!/usr/bin/env bash
set -euo pipefail

# Part 2: Safely upgrade ~/dev/bloodywork to an already-installed Blood toolchain.
# Creates an isolated git branch, updates package.lock, runs cumulative
# `blood rewrite`, verifies check/lint/test, and atomically reinstalls the
# release binary only after everything passes.
# Never runs `blood update` or modifies ~/dev/blood (use scripts/update-blood.sh).

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BLOOD_HOME="${BLOOD_HOME:-$HOME/.blood}"
INSTALL_BIN="${BLOODYWORK_BIN:-$HOME/.local/bin/bloodywork}"
ENTRY="bloodywork.main"

TO_VER=""
FROM_VER=""
PREVIEW=0
CREATE_BRANCH=1
ALLOW_DIRTY=0
SKIP_REWRITE=0
RUN_LINT_FIX=1
DO_INSTALL=1
RESTART_MCP=0
TMP_BIN=""

usage() {
    cat <<'EOF'
Usage: upgrade-bloodywork.sh [OPTIONS]

Upgrade the bloodywork workspace to an installed Blood toolchain:
  1. Create git branch `upgrade/blood-<TO>`
  2. Update `package.lock` (`blood pkg update`) and commit it
  3. Apply cumulative `blood rewrite --to <TO> --from <FROM> --apply`
  4. Pin `toolchain: "<TO>"` in `workspace.blood`
  5. Rebuild store (`blood load .`), run `check`, `lint --fix`, `lint`, `test`
  6. Atomically build & install release binary to ~/.local/bin/bloodywork

Options:
  --to VER         Target Blood version (default: ~/.blood/default version)
  --from VER       Starting Blood version (auto-detected from workspace.blood
                   or package.lock if omitted)
  --preview        Dry-run pkg update (and rewrite if lock already matches)
  --no-branch      Stay on current git branch (for resuming after manual fixes)
  --allow-dirty    Allow running with uncommitted changes
  --skip-rewrite   Skip pkg update & rewrite; run load/check/lint/test/install
  --no-lint-fix    Skip `blood lint --fix`
  --no-install     Skip building and installing the release binary
  --restart-mcp    Send SIGTERM to running `bloodywork mcp` processes after
                   install so MCP clients respawn with the new binary
  --bin PATH       Binary install path (default: ~/.local/bin/bloodywork)
  -h, --help       Show this help
EOF
}

log() { printf '[upgrade-bloodywork] %s\n' "$*"; }
warn() { printf '[upgrade-bloodywork] WARN: %s\n' "$*" >&2; }
die() { printf '[upgrade-bloodywork] ERROR: %s\n' "$*" >&2; exit 1; }

cleanup() {
    if [ -n "$TMP_BIN" ] && [ -e "$TMP_BIN" ]; then
        rm -f "$TMP_BIN"
    fi
}
trap cleanup EXIT

while [ $# -gt 0 ]; do
    case "$1" in
        --to)
            [ $# -ge 2 ] || die "--to requires a version"
            TO_VER="${2#v}"
            shift
            ;;
        --from)
            [ $# -ge 2 ] || die "--from requires a version"
            FROM_VER="${2#v}"
            shift
            ;;
        --preview|--dry-run) PREVIEW=1 ;;
        --no-branch) CREATE_BRANCH=0 ;;
        --allow-dirty) ALLOW_DIRTY=1 ;;
        --skip-rewrite) SKIP_REWRITE=1 ;;
        --no-lint-fix) RUN_LINT_FIX=0 ;;
        --no-install) DO_INSTALL=0 ;;
        --restart-mcp) RESTART_MCP=1 ;;
        --bin)
            [ $# -ge 2 ] || die "--bin requires a path"
            INSTALL_BIN="$2"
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
cd "$REPO_ROOT"
[ -f workspace.blood ] || die "workspace.blood not found in $REPO_ROOT"

default_version() {
    if [ -L "$BLOOD_HOME/default" ]; then
        local base
        base="$(basename "$(readlink "$BLOOD_HOME/default")")"
        printf '%s\n' "${base#v}"
        return 0
    fi
    blood --version | awk '{print $2}'
}

detect_workspace_pin() {
    sed -nE 's/^[[:space:]]*toolchain:[[:space:]]*"([^"]+)".*/\1/p' workspace.blood | head -n1
}

detect_lock_version() {
    [ -f package.lock ] || return 0
    sed -nE 's/^[[:space:]]*ref:[[:space:]]*"refs\/tags\/v([^"]+)".*/\1/p' package.lock | head -n1
}

if [ -z "$TO_VER" ]; then
    TO_VER="$(default_version)"
fi
[ -n "$TO_VER" ] || die "Could not determine target Blood version; pass --to X.Y.Z"

TOOLCHAIN_DIR="$BLOOD_HOME/toolchains/v$TO_VER"
if [ ! -d "$TOOLCHAIN_DIR" ]; then
    die "Blood toolchain v$TO_VER is not installed at $TOOLCHAIN_DIR. Run scripts/update-blood.sh (or \`blood toolchain install $TO_VER\`) first."
fi

WORKSPACE_PIN="$(detect_workspace_pin)"
LOCK_VER="$(detect_lock_version)"

if [ -z "$FROM_VER" ]; then
    if [ -n "$WORKSPACE_PIN" ]; then
        FROM_VER="$WORKSPACE_PIN"
    elif [ -n "$LOCK_VER" ]; then
        FROM_VER="$LOCK_VER"
    else
        die "Could not auto-detect starting version from workspace.blood or package.lock; pass --from X.Y.Z"
    fi
fi

MIG_DIR="$TOOLCHAIN_DIR/share/migrations"
log "Repo:      $REPO_ROOT"
log "Migration: $FROM_VER -> $TO_VER (workspace pin: ${WORKSPACE_PIN:-<unpinned>}, lock: ${LOCK_VER:-<none>})"
[ -f "$MIG_DIR/UPGRADE.md" ] && log "Notes:     $MIG_DIR/UPGRADE.md"

# Preview mode: read-only
if [ "$PREVIEW" -eq 1 ]; then
    log "Previewing package lock update..."
    BLOOD_TOOLCHAIN="$TO_VER" blood pkg update --dry-run
    if [ "$LOCK_VER" = "$TO_VER" ] && [ "$FROM_VER" != "$TO_VER" ]; then
        log "Previewing blood rewrite --to $TO_VER --from $FROM_VER..."
        BLOOD_TOOLCHAIN="$TO_VER" blood rewrite --to "$TO_VER" --from "$FROM_VER"
    elif [ "$FROM_VER" != "$TO_VER" ]; then
        log "Skipping rewrite preview because package.lock is still on v${LOCK_VER:-?} (stale lock refs fail rewrite preview)."
        log "Run without --preview to create branch upgrade/blood-$TO_VER, update package.lock, and run rewrite."
    fi
    exit 0
fi

# Clean-tree safety check
if [ "$ALLOW_DIRTY" -eq 0 ] && [ "$SKIP_REWRITE" -eq 0 ]; then
    if [ -n "$(git status --porcelain)" ]; then
        die "Git working tree is dirty. Commit/stash changes first, or pass --allow-dirty (or --no-branch --skip-rewrite when resuming manual fixes)."
    fi
fi

# 1. Create dedicated upgrade branch
if [ "$CREATE_BRANCH" -eq 1 ]; then
    BRANCH="upgrade/blood-$TO_VER"
    CUR_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
    if [ "$CUR_BRANCH" = "$BRANCH" ]; then
        log "Already on branch $BRANCH."
    elif git show-ref --verify --quiet "refs/heads/$BRANCH"; then
        die "Branch $BRANCH already exists (currently on $CUR_BRANCH). Switch to it and re-run with --no-branch."
    else
        log "Creating branch $BRANCH..."
        git checkout -b "$BRANCH"
    fi
fi

# 2. Update package.lock & run cumulative blood rewrite
if [ "$SKIP_REWRITE" -eq 0 ]; then
    log "Updating package.lock with Blood $TO_VER..."
    if ! BLOOD_TOOLCHAIN="$TO_VER" blood pkg update; then
        warn "blood pkg update failed (for example, a dependency now needs updated caps/allow_ffi/grants)."
        warn "Update the manifest(s) noted above, commit them on this branch, then resume with:"
        printf '  %s/scripts/upgrade-bloodywork.sh --to %s --no-branch\n' "$REPO_ROOT" "$TO_VER" >&2
        exit 1
    fi

    if [ -n "$(git status --porcelain -- package.lock)" ]; then
        log "Committing updated package.lock (required for clean blood rewrite --apply)..."
        git add package.lock
        git commit -m "chore: update package.lock for Blood $TO_VER"
    else
        log "package.lock already up to date."
    fi

    if [ "$FROM_VER" != "$TO_VER" ]; then
        REWRITE_ARGS=(--to "$TO_VER" --from "$FROM_VER" --apply)
        [ "$ALLOW_DIRTY" -eq 1 ] && REWRITE_ARGS+=(--allow-dirty)

        log "Running blood rewrite ${REWRITE_ARGS[*]}..."
        if ! BLOOD_TOOLCHAIN="$TO_VER" blood rewrite "${REWRITE_ARGS[@]}"; then
            warn "blood rewrite reported issues or held the pin."
            warn "Review output above and $MIG_DIR/UPGRADE.md, fix manually on this branch, then resume with:"
            printf '  %s/scripts/upgrade-bloodywork.sh --to %s --no-branch --skip-rewrite\n' "$REPO_ROOT" "$TO_VER" >&2
            exit 1
        fi
    else
        log "FROM_VER equals TO_VER ($TO_VER); skipping blood rewrite."
    fi

    CUR_PIN="$(detect_workspace_pin)"
    if [ "$CUR_PIN" != "$TO_VER" ]; then
        log "Pinning workspace.blood to toolchain \"$TO_VER\"..."
        BLOOD_TOOLCHAIN="$TO_VER" blood toolchain use "$TO_VER"
    fi
fi

# 3. Rebuild local store & run finish gate
log "Rebuilding local Blood store (blood load .)..."
blood load .

log "Running blood check..."
if ! blood check; then
    warn "blood check failed. Binary at $INSTALL_BIN was NOT modified."
    warn "Check $MIG_DIR/UPGRADE.md and $MIG_DIR/api-diff.txt, fix errors on this branch, then resume with:"
    printf '  %s/scripts/upgrade-bloodywork.sh --to %s --no-branch --skip-rewrite\n' "$REPO_ROOT" "$TO_VER" >&2
    exit 1
fi

if [ "$RUN_LINT_FIX" -eq 1 ]; then
    log "Running blood lint --fix..."
    blood lint --fix
fi

log "Running blood lint..."
if ! blood lint; then
    warn "blood lint reported issues. Binary at $INSTALL_BIN was NOT modified."
    warn "Fix lints on this branch, then resume with:"
    printf '  %s/scripts/upgrade-bloodywork.sh --to %s --no-branch --skip-rewrite\n' "$REPO_ROOT" "$TO_VER" >&2
    exit 1
fi

log "Running blood test..."
if ! blood test; then
    warn "blood test failed. Binary at $INSTALL_BIN was NOT modified."
    warn "Fix failing tests on this branch, then resume with:"
    printf '  %s/scripts/upgrade-bloodywork.sh --to %s --no-branch --skip-rewrite\n' "$REPO_ROOT" "$TO_VER" >&2
    exit 1
fi

# 4. Atomic release build & install
if [ "$DO_INSTALL" -eq 1 ]; then
    mkdir -p "$(dirname "$INSTALL_BIN")"
    TMP_BIN="${INSTALL_BIN}.tmp.$$"
    log "Building release binary ($ENTRY) -> $TMP_BIN..."
    blood build --release "$ENTRY" -o "$TMP_BIN"

    log "Smoke-testing new binary..."
    "$TMP_BIN" status >/dev/null

    mv -f "$TMP_BIN" "$INSTALL_BIN"
    TMP_BIN=""
    log "Atomically installed: $INSTALL_BIN ($(du -h "$INSTALL_BIN" | awk '{print $1}'))"

    # Check live bloodywork mcp / watch processes
    MCP_PIDS="$(pgrep -f '[b]loodywork mcp' || true)"
    WATCH_PIDS="$(pgrep -f '[b]loodywork watch' || true)"

    if [ -n "$MCP_PIDS" ]; then
        if [ "$RESTART_MCP" -eq 1 ]; then
            log "Stopping running bloodywork mcp process(es) ($MCP_PIDS) so MCP clients respawn the new binary..."
            # shellcheck disable=SC2086
            kill $MCP_PIDS || true
        else
            warn "Running bloodywork mcp process(es) detected (PIDs: $(printf '%s' "$MCP_PIDS" | tr '\n' ' ')) — still executing the previous binary in memory."
            warn "Restart your MCP host/session (or re-run with --restart-mcp) to load the new binary."
        fi
    fi

    if [ -n "$WATCH_PIDS" ]; then
        warn "Running bloodywork watch process(es) detected (PIDs: $(printf '%s' "$WATCH_PIDS" | tr '\n' ' ')) — restart them to use the new binary."
    fi
fi

printf '\n'
log "Upgrade to Blood $TO_VER succeeded!"
git status -sb
log "Review changes (\`git diff\`), commit, and merge into main when satisfied."

# bloodywork

Fast, least-privilege native CLI and MCP server suite written in [Blood](https://blood-lang.org) (`v0.0.30`) to make AI coding agents faster, sharper, and more token-efficient.

One **6.8 MB** standalone binary — zero Python, zero Node, zero `libgit2`, zero `libsqlite`, zero shell-outs for Git or SQLite.

## Capabilities & Least-Privilege Architecture

Each capability lives in its own Blood workspace package with minimal explicit `caps`; concrete host `provide { ... }` layers are wired only in `app/` and `test` blocks:

| Package | Purpose | Capabilities (`caps`) |
|---|---|---|
| `bloodywork.compress` | Strip ANSI escapes, collapse `\r` spinners, deduplicate/group build & test errors into compact verdicts | `[]` (pure) |
| `bloodywork.codemap` | Multi-language symbol mapper, exact line-range slicer, and whole-word reference finder (`walk` + `fuzzy`) | `[.Env, .Fs, .Random]` |
| `bloodywork.impact` | Pure-Blood Git symbol-level diff (`Added`, `Removed`, `SignatureChanged`, `BodyChanged`) and affected-caller lookup (`git` + `diff` + `codemap`) | `[.Env, .Fs, .Random]` |
| `bloodywork.memory` | Storage-agnostic SQLite project knowledge & fuzzy-ranked session memory index (`sql` + `fuzzy`; SQLite wired in `app/`) | `[.Clock]` |
| `bloodywork.watch` | Pure-Blood recursive `.gitignore`-aware workspace watcher and compressed diagnostics cache (`watch` + `std.sys.Process` + `compress`) | `[.Clock, .Env, .Fs, .Process, .Scheduler]` |
| `bloodywork` (`app/`) | Unified CLI (`cli.Command`) and MCP stdio server (`mcp` + `mcp.stdio`, 11 tools) | union of member caps + `.Stdio` |

## Build & Install

Requires [Blood](https://blood-lang.org) (`v0.0.30`; on Linux, native builds also require `clang` and `lld`):

```sh
blood check && blood lint && blood test
blood build --release bloodywork.main -o ~/.local/bin/bloodywork
```

## Upgrading Blood & `bloodywork`

Global Blood updates and `bloodywork` migrations are split into two scripts (plus the [`blood-upgrade`](.agents/skills/blood-upgrade/SKILL.md) agent skill):

```sh
# 1. Update global Blood, ~/dev/blood, and the Blood agent skill (never touches bloodywork)
./scripts/update-blood.sh

# 2. Migrate bloodywork on branch `upgrade/blood-<VER>`, verify, and atomically reinstall
./scripts/upgrade-bloodywork.sh
```

See [docs/upgrading.md](docs/upgrading.md) for all flags (`--check`, `--preview`, `--no-branch --skip-rewrite`, `--restart-mcp`) and manual migration recovery steps.

## CLI Usage

```sh
bloodywork status [--json]
bloodywork compress [LOG_FILE] [--no-warnings] [--max-groups N] [--tail N] [--json]
bloodywork map [PATH] [-q QUERY] [-k KIND] [-p|--public] [--max-files N] [--max-symbols N] [--json]
bloodywork show SYMBOL [PATH] [-n LIMIT] [--json]
bloodywork refs SYMBOL [PATH] [-n LIMIT] [--json]
bloodywork impact [worktree|staged|unstaged|head|REV|A..B] [PATH] [--no-callers] [--all-callers] [--max-files N] [--max-callers N] [--json]
bloodywork remember TITLE BODY [-p PROJECT] [-k KIND] [-t TAGS] [--db PATH] [--json]
bloodywork recall [QUERY] [-p PROJECT] [-k KIND] [-t TAG] [-n LIMIT] [--db PATH] [--json]
bloodywork forget ID [--db PATH] [--json]
bloodywork watch [PATH] [-c CMD] [-o SNAPSHOT] [--debounce MS] [--timeout MS] [--once] [--max-cycles N] [--json]
bloodywork mcp
```

## MCP Server (`bloodywork mcp`)

Add to your MCP stdio client config (for example, `~/.gemini/config/mcp_config.json`):

```json
{
  "mcpServers": {
    "bloodywork": {
      "command": "/path/to/.local/bin/bloodywork",
      "args": ["mcp"]
    }
  }
}
```

Replace `/path/to/.local/bin/bloodywork` with the absolute path from `which bloodywork` (or `"bloodywork"` if `~/.local/bin` is on your client's `PATH`).

Exposed MCP tools (all returning compact `structuredContent` + JSON text fallback):
- `compress_output`
- `codemap_map`, `codemap_show`, `codemap_refs`
- `git_impact`
- `memory_save`, `memory_search`, `memory_list`, `memory_delete`
- `watch_diagnostics`
- `bloodywork_status`

## Measured Footprint

Measured with `blood 0.0.30` release build (`6.8 MB` binary) on Ubuntu 26.04 Linux x86-64 (Intel Core i7-4600U):

| Workload | Elapsed | Peak RSS |
|---|---|---|
| `bloodywork status` | `< 10 ms` | `3.9 MB` |
| `bloodywork map .` | `< 10 ms` | `4.8 MB` |
| `bloodywork impact head --no-callers` | `< 10 ms` | `5.2 MB` |
| Full 8-request `bloodywork mcp` session (all 5 pillars + live `blood check`) | `59 ms` | `34.0 MB` |

## Support

If you find `bloodywork` useful, you can support development with a coffee:

[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-FFDD00?style=flat&logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/allanolsen)
[![Buy me a coffee (PayPal)](https://img.shields.io/badge/Buy%20me%20a%20coffee-PayPal-00457C?style=flat&logo=paypal&logoColor=white)](https://paypal.me/allanolsen)

## License

[MIT](LICENSE) © 2026 Allan Olsen (cjoke)


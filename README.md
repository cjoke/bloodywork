# bloodywork

Fast, least-privilege native CLI and MCP server suite written in [Blood](https://blood-lang.org) (`v0.0.28`) to make AI coding agents faster, sharper, and more token-efficient.

One **7.4 MB** standalone binary — zero Python, zero Node, zero `libgit2`, zero `libsqlite`, zero shell-outs for Git or SQLite.

## Where `bloodywork` Fits in an Agent Stack

AI coding agents burn context tokens, latency, and RAM when they read entire files, ingest thousands of raw build/test lines, or spin up heavy language servers just to get their bearings.

`bloodywork` is the **fast, offline, low-memory diagnostic and context-compression layer** (`< 10 ms`, `4–6 MB` RSS). It is built to complement—not replace—specialized MCP tools:

| Tool Layer | Best Used For |
|---|---|
| **`bloodywork`** | **Fast local overview & token savings** — zero-warmup multi-language symbol maps/slices (`codemap_*`), deduplicated build/test error verdicts (`compress_output`), offline local Git symbol-impact analysis (`git_impact`), SQLite project memory (`memory_*`), and cached watch diagnostics (`watch_diagnostics`). |
| **Editor bridge** (e.g. [`nvim-pybridge`](https://github.com/cjoke/nvim-pybridge)) | **Live editor workflow** — reading unsaved Neovim buffers, visual selections, registers, and presenting or applying undo-safe edits directly inside your editor. |
| **LSP MCP server** (e.g. Serena) | **Deep semantic intelligence** — type-resolved cross-file references and LSP-backed symbol renames/refactorings when a full language server is worth the warmup and RAM. |
| **GitHub MCP server** | **Remote Git collaboration** — creating repositories, issues, pull requests, reviews, and releases on GitHub (while `bloodywork`'s `git_impact` inspects your local `.git` worktree/commits offline). |

## Capabilities & Least-Privilege Architecture

Each capability lives in its own Blood workspace package with minimal explicit `caps`; concrete host `provide { ... }` layers are wired only in `app/` and `test` blocks:

| Package | Purpose | Capabilities (`caps`) |
|---|---|---|
| `bloodywork.compress` | Strip ANSI escapes, collapse `\r` spinners, deduplicate/group build & test errors into compact verdicts | `[]` (pure) |
| `bloodywork.codemap` | Multi-language symbol mapper, exact line-range slicer, and whole-word reference finder (`walk` + `fuzzy`) | `[.Env, .Fs, .Random]` |
| `bloodywork.impact` | Pure-Blood Git symbol-level diff (`Added`, `Removed`, `SignatureChanged`, `BodyChanged`) and affected-caller lookup (`git` + `diff` + `codemap`) | `[.Env, .Fs, .Random]` |
| `bloodywork.memory` | Storage-agnostic SQLite project knowledge & fuzzy-ranked session memory index (`sql` + `fuzzy`; SQLite wired in `app/`) | `[.Clock]` |
| `bloodywork.watch` | Pure-Blood recursive `.gitignore`-aware workspace watcher and compressed diagnostics cache (`watch` + `std.sys.Process` + `compress`) | `[.Clock, .Env, .Fs, .Process, .Scheduler]` |
| `bloodywork` (`app/`) | Unified CLI (`cli.Command`) and dual-era MCP stdio server (`mcp` + `mcp.stdio`, 11 tools) | union of member caps + `.Stdio` |

## Documentation

- [Install & MCP Client Setup Guide](docs/install-and-mcp.md) — step-by-step build/install and MCP config for **Antigravity (`agy`)**, **Claude (Claude Code & Desktop)**, and **Cursor**
- [Developer Reference](docs/developer-reference.md) — CLI subcommands, all 11 MCP tool contracts, and public `pkg/*` APIs
- [Technical Architecture](docs/architecture.md) — workspace coupling, capability/effect boundaries, SQLite IoC, and sans-I/O MCP pipeline

## Build & Install

```sh
blood check && blood lint && blood test
blood build --release bloodywork.main -o ~/.local/bin/bloodywork
```

## CLI Usage

```sh
bloodywork status [--json]
bloodywork compress [LOG_FILE] [--no-warnings] [--max-groups N] [--tail N] [--json]
bloodywork map [PATH] [-q QUERY] [-k KIND] [-p|--public] [--max-files N] [--max-symbols N] [--json]
bloodywork show SYMBOL [PATH] [-n LIMIT] [--json]
bloodywork refs SYMBOL [PATH] [-n LIMIT] [--json]
bloodywork impact [worktree|staged|unstaged|head|REV|A..B] [PATH] [--no-callers] [--all-callers] [--json]
bloodywork remember TITLE BODY [-p PROJECT] [-k KIND] [-t TAGS] [--db PATH] [--json]
bloodywork recall [QUERY] [-p PROJECT] [-k KIND] [-t TAG] [-n LIMIT] [--db PATH] [--json]
bloodywork forget ID [--db PATH] [--json]
bloodywork watch [PATH] [-c CMD] [-o SNAPSHOT] [--debounce MS] [--timeout MS] [--once] [--json]
bloodywork mcp
```

## MCP Server (`bloodywork mcp`)

Add to `~/.gemini/config/mcp_config.json` (or any MCP stdio client):

```json
{
  "mcpServers": {
    "bloodywork": {
      "command": "/home/cjoke/.local/bin/bloodywork",
      "args": ["mcp"]
    }
  }
}
```

Exposed MCP tools (all returning compact `structuredContent` + JSON text fallback):
- `compress_output`
- `codemap_map`, `codemap_show`, `codemap_refs`
- `git_impact`
- `memory_save`, `memory_search`, `memory_list`, `memory_delete`
- `watch_diagnostics`
- `bloodywork_status`

## Measured Footprint

Measured with `blood 0.0.28` release build (`7.4 MB` binary) on Ubuntu 26.04 Linux x86-64 (Intel Core i7-4600U):

| Workload | Elapsed | Peak RSS |
|---|---|---|
| `bloodywork status` | `< 10 ms` | `4.1 MB` |
| `bloodywork map .` | `< 10 ms` | `5.1 MB` |
| `bloodywork impact head --no-callers` | `< 10 ms` | `6.2 MB` |
| Full 8-request `bloodywork mcp` session (all 5 pillars + live `blood check`) | `60 ms` | `35.1 MB` |

## Support

If you find `bloodywork` useful, you can support development with a coffee:

[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-FFDD00?style=flat&logo=buy-me-a-coffee&logoColor=black)](https://buymeacoffee.com/allanolsen)
[![Buy me a coffee (PayPal)](https://img.shields.io/badge/Buy%20me%20a%20coffee-PayPal-00457C?style=flat&logo=paypal&logoColor=white)](https://paypal.me/allanolsen)

## License

[MIT](LICENSE) © 2026 Allan Olsen (cjoke)


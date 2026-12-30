# bloodywork

Fast, least-privilege native CLI and MCP server suite written in [Blood](https://blood-lang.org) to make AI coding agents faster and more token-efficient.

## Architecture

Each capability lives in its own workspace package with explicit least-privilege `caps`:

| Package | Purpose | Capabilities (`caps`) |
|---|---|---|
| `bloodywork.compress` | Strip ANSI noise, deduplicate/group build & test errors, emit compact verdicts | `[]` (pure) |
| `bloodywork.codemap` | Multi-language AST symbol mapper, slicer, and reference lookup (`tree_sitter` + `walk` + `fuzzy`) | `[.Fs, .Random]` |
| `bloodywork.impact` | Symbol-level Git diff and affected-caller analyzer (`git` + `diff` + `tree_sitter`) | `[.Env, .Fs]` |
| `bloodywork.memory` | Local SQLite project knowledge & decision index (`bsqlite` + `fuzzy`) | `[.Clock, .Fs, .Random]` |
| `bloodywork.watch` | Live background workspace watcher & diagnostics cache (`watch` + `pty`) | `[.Clock, .Env, .Fs, .Process, .Scheduler]` |
| `bloodywork` (`app/`) | Unified CLI and `mcp.stdio` server wiring the 5 packages | union of member caps + `.Stdio` |

## Commands

```sh
blood check
blood lint
blood test
blood run
```

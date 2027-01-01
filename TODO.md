# bloodywork — Roadmap & TODO

Fast, least-privilege native CLI and MCP server suite written in Blood to make AI coding agents faster, sharper, and more token-efficient.

## Design Principles

- **Least-privilege capabilities:** keep each `pkg/*` member's `caps` minimal; wire concrete host `provide { ... }` layers only in `app/` and `test` blocks.
- **Deterministic tests first:** test pure logic on the VM, filesystem logic with `std.sys.MemFs`, time with `std.sys.Clock.Fixed` / `SimClock`, SQL with `sql.sqlite.Memory`, and concurrency with `std.tasks.Tasks.Deterministic`.
- **Token-first output:** every capability supports both concise human text and compact JSON (`@derive(std.Json)`), reusable from CLI subcommands and MCP tools.
- **Finish gate per milestone:** `blood check && blood lint && blood test` green before moving to the next phase.

---

## Next / Backlog

- [ ] Optional: add `.bstb` Tree-sitter grammar loader (`tree_sitter`) in `bloodywork.codemap` for full CST mode when `.bstb` tables are present

---

## Completed (`v0.1.0`)

- [x] **Workspace Foundation & CLI / MCP Shell (`app/`)** — Blood workspace (`app` + 5 `pkg/*` members with minimal `caps`), `cli.Command` subcommand routing, and newline-delimited JSON-RPC `mcp` + `mcp.stdio` server loop (11 tools)
- [x] **Phase 1 — `bloodywork.compress` (`caps: []`, pure)** — ANSI stripping, `\r` spinner collapse, diagnostic parser/classifier, deduplication & file grouping, `@derive(std.Json)` verdicts, seeded property tests (`std.Tape`), CLI `compress`, and MCP `compress_output`
- [x] **Phase 2 — `bloodywork.codemap` (`caps: [.Env, .Fs, .Random]`)** — multi-language symbol extractor (Blood, Rust, Python, TypeScript/JS, Go, C/C++, Lua, Shell, Markdown) with block bounds, multi-line signature handling, `public_only` filter, `map` / `show` / `refs` CLI & MCP tools, and `MemFs` tests
- [x] **Phase 3 — `bloodywork.impact` (`caps: [.Env, .Fs, .Random]`)** — pure-Blood Git diff (`worktree`, `staged`, `unstaged`, `head`, `<rev>`, `base..tip`), symbol change classification (`SignatureChanged`, `BodyChanged`, `Added`, `Removed`), external caller lookup, CLI `impact`, and MCP `git_impact`
- [x] **Phase 4 — `bloodywork.memory` (`caps: [.Clock]`)** — storage-agnostic SQLite project memory (`sql.Db` + `fuzzy`; `sql.sqlite` wired in `app/` and `test_deps`), `remember`/`recall`/`forget` CLI, MCP `memory_*` tools, and `sql.sqlite.Memory` tests
- [x] **Phase 5 — `bloodywork.watch` (`caps: [.Clock, .Env, .Fs, .Process, .Scheduler]`)** — debounced `.gitignore`-aware workspace watcher, compressed diagnostics cache (`.bloodywork/watch.json`), CLI `watch` (`--once` and live loop), MCP `watch_diagnostics`, and deterministic tests
- [x] **Phase 6 — Integration, Upgrade Automation & Release** — end-to-end `mcp.stdio` tests, workspace skills (`.agents/skills/bloodywork`, `.agents/skills/blood-upgrade`), split Blood toolchain upgrade scripts (`scripts/update-blood.sh`, `scripts/upgrade-bloodywork.sh`), `blood 0.0.30` migration, and public MIT release

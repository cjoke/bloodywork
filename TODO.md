# bloodywork — Implementation Plan & TODO

Fast, least-privilege native CLI and MCP server suite written in Blood to make AI coding agents faster, sharper, and more token-efficient.

## Design Principles

- **Least-privilege capabilities:** keep each `pkg/*` member's `caps` minimal; wire concrete host `provide { ... }` layers only in `app/` and `test` blocks.
- **Deterministic tests first:** test pure logic on the VM, filesystem logic with `std.sys.MemFs`, time with `std.sys.Clock.Fixed` / `SimClock`, SQL with `sql.sqlite.Memory`, and concurrency with `std.tasks.Tasks.Deterministic`.
- **Token-first output:** every capability supports both concise human text and compact JSON (`@derive(std.Json)`), reusable from CLI subcommands and MCP tools.
- **Finish gate per milestone:** `blood check && blood lint && blood test` green before moving to the next phase.

---

## Phase 0 — Workspace Foundation & CLI / MCP Shell

- [x] Initialize Blood workspace and Git repo at `~/dev/bloodywork`
- [x] Scaffold `app/` (`bloodywork`) and 5 capability packages under `pkg/*` with explicit `caps`
- [x] Verify baseline `blood check`, `blood lint`, and `blood test --engine vm`
- [x] Install host native toolchain prerequisites (`sudo apt install clang lld`) and verify `blood build` / `blood run`
- [x] Add `cli.Command` subcommand routing in `app/` (`compress`, `mcp`, `status` — ready to extend for phases 2–5)
- [x] Add `mcp` + `mcp.stdio` server loop in `app/` (`bloodywork mcp`) with `tools/list` and `tools/call` dispatch
- [x] Create initial Git commit and verify clean repo state

---

## Phase 1 — `bloodywork.compress` (`caps: []`, pure)

*Test & build output compressor: turn noisy compiler/test logs into compact root-cause verdicts.*

- [x] Add `ansi` dependency (`source: .Blood`, `caps: []`)
- [x] Strip ANSI escapes, progress spinners, and carriage-return overwrites
- [x] Implement diagnostic parser/classifier (errors, warnings, test failures, panics/backtraces)
- [x] Deduplicate cascading/identical diagnostics and group by file & root cause
- [x] Define `@derive(std.Json)` verdict schema (`ok`, `raw_lines`, `kept_lines`, `error_count`, `warning_count`, `suppressed_duplicates`, `groups`, `tail`)
- [x] Add unit + seeded property tests (`std.Tape`) covering noisy logs, empty input, huge logs, and malformed ANSI
- [x] Wire `bloodywork compress` CLI (file or stdin) and MCP tool `compress_output`

---

## Phase 2 — `bloodywork.codemap` (`caps: [.Env, .Fs, .Random]`)

*Multi-language `map` / `show` / `refs`: return exact symbol signatures and slices instead of whole files.*

- [x] Add `walk` and `fuzzy` dependencies (`source: .Blood`)
- [x] Implement zero-setup multi-language symbol extractor (Blood, Rust, Python, TypeScript/JS, Go, C/C++, Lua, Shell, Markdown) with accurate block line bounds
- [x] Implement `map_symbols(root, opts)` returning file paths, symbol kinds, signatures, and exact line ranges
- [x] Implement `show_symbol(root, query, max_results)` returning exact numbered symbol bodies
- [x] Implement `find_references(root, symbol, max_hits)` with whole-word matching and definition flagging
- [x] Add deterministic tests with `std.sys.MemFs`
- [x] Wire `bloodywork map|show|refs` CLI and MCP tools (`codemap_map`, `codemap_show`, `codemap_refs`)
- [ ] Optional: add `.bstb` Tree-sitter grammar loader (`tree_sitter`) for full CST mode when `.bstb` tables are present

---

## Phase 3 — `bloodywork.impact` (`caps: [.Env, .Fs, .Random]`)

*Symbol-level Git diff & impact analyzer: know which functions/types changed and who calls them.*

- [x] Add `git` and `bloodywork.codemap` dependencies (with workspace `Grant` for `git -> diff`)
- [x] Read working-tree, staged, unstaged, `head`, and commit-range (`base..tip`) diffs via pure-Blood `git` (zero shell-outs)
- [x] Map changed diff hunks to enclosing symbols using `bloodywork.codemap`
- [x] Classify changes (`SignatureChanged`, `BodyChanged`, `Added`, `Removed`)
- [x] Locate affected external callers for changed/removed symbols
- [x] Add tests covering symbol classification, added files, and JSON round-trip
- [x] Wire `bloodywork impact` CLI and MCP tool `git_impact`

---

## Phase 4 — `bloodywork.memory` (`caps: [.Clock]`)

*Fast local SQLite project knowledge & session memory index.*

- [x] Add `sql` and `fuzzy` dependencies to `pkg/memory` (keeping `pkg/memory` storage-agnostic over `sql.Db`), and wire `sql.sqlite` in `app/` + `pkg/memory` `test_deps`
- [x] Define SQLite schema & idempotent init (`notes`: id, project, kind, title, body, tags, created_at, updated_at)
- [x] Implement `remember` (upsert by `project + title`), `recall` (fuzzy-ranked search with project/kind/tag filters), `list_notes`, `get_note`, and `forget`
- [x] Add deterministic tests using `sql.sqlite.Memory`, `std.sys.Clock.Fixed`, and `std.sys.Random.Fixed`
- [x] Wire `bloodywork remember|recall|forget` CLI and MCP tools (`memory_save`, `memory_search`, `memory_list`, `memory_delete`)

---

## Phase 5 — `bloodywork.watch` (`caps: [.Clock, .Env, .Fs, .Process, .Scheduler]`)

*Live background workspace watcher and incremental diagnostics cache.*

- [x] Add `watch` and `bloodywork.compress` dependencies (pure-Blood `inotify`/FSEvents/IOCP + `std.sys.Process`, zero C files)
- [x] Implement debounced `.gitignore`-aware file watcher loop (`watch_loop`, ignoring `.bloodywork/` self-writes)
- [x] Run configured check/test commands on change (or on demand), compressing stdout+stderr through `bloodywork.compress`
- [x] Maintain latest JSON diagnostic snapshot cache (`.bloodywork/watch.json`: status, timestamp, elapsed ms, changed files, grouped errors)
- [x] Add deterministic tests with `MemFs`, `Clock.Fixed`, `Env.Empty`, and `Process.Test`
- [x] Wire `bloodywork watch` CLI (`--once` and live loop) and MCP tool `watch_diagnostics`

---

## Phase 6 — Integration, Agent Wiring & Polish

- [x] End-to-end tests exercising MCP tools over `mcp.stdio` (both in-process `Stdio.Capture` tests and live release binary stdio smoke test)
- [x] Register `bloodywork mcp` in `~/.gemini/config/mcp_config.json` and add workspace agent skill `.agents/skills/bloodywork/SKILL.md`
- [x] Measure startup time, query latency, and peak RAM on release binary (`<10ms` CLI, `60ms` full 8-request MCP session, `4–6 MB` CLI RSS)
- [x] Build release binary (`blood build --release bloodywork.main -o ~/.local/bin/bloodywork`)
- [x] Publish public repository to GitHub (`https://github.com/cjoke/bloodywork`) with MIT `LICENSE` and `.github/FUNDING.yml`

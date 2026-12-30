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
- [ ] Install host native toolchain prerequisites (`sudo apt install clang lld`) and verify `blood build` / `blood run`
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

## Phase 2 — `bloodywork.codemap` (`caps: [.Fs, .Random]`)

*Multi-language `map` / `show` / `refs`: return exact symbol signatures and slices instead of whole files.*

- [ ] Add `tree_sitter`, `walk`, and `fuzzy` dependencies (`source: .Blood`)
- [ ] Design language/extractor service interface (Tree-sitter `.bstb` grammars + clean fallback extractor where needed)
- [ ] Implement `map_symbols(root, glob/filter)` returning file paths, symbol kinds, signatures, and exact line ranges
- [ ] Implement `show_symbol(path, symbol_or_range)` returning the exact symbol body with line numbers
- [ ] Implement `find_references(root, query)` with `fuzzy` ranking and bounded token budget
- [ ] Add deterministic tests with `std.sys.MemFs`
- [ ] Wire `bloodywork codemap` CLI and MCP tools (`codemap_map`, `codemap_show`, `codemap_refs`)

---

## Phase 3 — `bloodywork.impact` (`caps: [.Env, .Fs]`)

*Symbol-level Git diff & impact analyzer: know which functions/types changed and who calls them.*

- [ ] Add `git`, `diff`, and `bloodywork.codemap` dependencies
- [ ] Read working-tree, staged, and commit-range diffs via pure-Blood `git` (zero shell-outs)
- [ ] Map changed diff hunks to enclosing symbols using `bloodywork.codemap`
- [ ] Classify changes (`signature_changed`, `body_changed`, `added`, `removed`)
- [ ] Locate affected callers/files for changed public/exported symbols
- [ ] Add tests covering staged/unstaged/commit diffs and rename/delete edge cases
- [ ] Wire `bloodywork impact` CLI and MCP tool `git_impact`

---

## Phase 4 — `bloodywork.memory` (`caps: [.Clock, .Fs, .Random]`)

*Fast local SQLite project knowledge & session memory index.*

- [ ] Add `sql` + `sql.sqlite` (or `bsqlite`) and `fuzzy` dependencies
- [ ] Define SQLite schema & migrations (`notes`: id, project, kind, tags, title, body, updated_at)
- [ ] Implement `remember`, `recall` (ranked search with tag/project filters), `list`, and `forget`
- [ ] Add deterministic tests using `sql.sqlite.Memory` and `std.sys.Clock.Fixed`
- [ ] Wire `bloodywork memory` CLI and MCP tools (`memory_save`, `memory_search`, `memory_list`, `memory_delete`)

---

## Phase 5 — `bloodywork.watch` (`caps: [.Clock, .Env, .Fs, .Process, .Scheduler]`)

*Live background workspace watcher and incremental diagnostics cache.*

- [ ] Add `watch`, `pty`, and `bloodywork.compress` dependencies
- [ ] Implement debounced `.gitignore`-aware file watcher loop
- [ ] Run configured check/test commands on change, compressing output through `bloodywork.compress`
- [ ] Maintain latest per-target diagnostic snapshot (status, timestamp, changed files, grouped errors)
- [ ] Add deterministic concurrency tests with `std.tasks.Tasks.Deterministic` and `SimClock`
- [ ] Wire `bloodywork watch` CLI and MCP tool `watch_diagnostics`

---

## Phase 6 — Integration, Agent Wiring & Polish

- [ ] End-to-end tests exercising all MCP tools over `mcp.stdio`
- [ ] Register `bloodywork mcp` in local agent MCP configuration and verify live tool calls
- [ ] Profile startup time, query latency, and peak RAM (`blood profile`, `blood bench`)
- [ ] Build release binary (`blood build --release`) and publish initial repository to GitHub

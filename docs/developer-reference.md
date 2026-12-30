# Developer Reference — CLI, MCP Tools, and Package APIs

Complete inventory of `bloodywork`'s CLI subcommands, MCP tool contracts, and internal Blood package APIs.

---

## 1. CLI Reference (`app/main.blood`)

The root CLI is derived via `@derive(cli.Command)` on `pub enum Command` and dispatched through `dispatch(cmd)` from `main()`.

| Subcommand | Handler (`app/main.blood`) | Flags & Positionals (defaults) | Exit Code |
|---|---|---|---|
| `compress` | `run_compress` | `[FILE]` (stdin if omitted), `--json`, `--no-warnings`, `--max-groups 20`, `--tail 10` | `0` if `verdict.ok`, `1` on errors/IO fault |
| `map` | `run_map` | `[PATH]` (`.`), `-q/--query STR`, `-k/--kind STR`, `-p/--public`, `--max-files 100`, `--max-symbols 200`, `--json` | `0` on success, `1` on stdout error |
| `show` | `run_show` | `<QUERY>`, `[PATH]` (`.`), `-n/--limit 5`, `--json` | `0` if ≥1 symbol matched, `1` if none |
| `refs` | `run_refs` | `<SYMBOL>`, `[PATH]` (`.`), `-n/--limit 100`, `--json` | `0` on success |
| `impact` | `run_impact` | `[SCOPE]` (`worktree`), `[PATH]` (`.`), `--no-callers`, `--all-callers`, `--max-files 50`, `--max-callers 50`, `--json` | `0` on success, `1` on Git/IO error |
| `remember` | `run_remember` | `<TITLE>`, `<BODY>`, `-p/--project ""`, `-k/--kind "note"`, `-t/--tags ""`, `--db ".bloodywork/memory.db"`, `--json` | `0` on success, `1` on SQL/validation error |
| `recall` | `run_recall` | `[QUERY]`, `-p/--project`, `-k/--kind`, `-t/--tag`, `-n/--limit 20`, `--db ".bloodywork/memory.db"`, `--json` | `0` on success, `1` on SQL error |
| `forget` | `run_forget` | `<ID>`, `--db ".bloodywork/memory.db"`, `--json` | `0` if row deleted, `1` if not found / error |
| `watch` | `run_watch_once` / `run_watch_live` | `[PATH]` (`.`), `-c/--cmd "blood check"`, `-o/--out ".bloodywork/watch.json"`, `--debounce 150`, `--timeout 30000`, `--once`, `--max-cycles 0`, `--json` | `0` if latest snapshot `ok`, `1` otherwise |
| `mcp` | `serve_mcp` (`app/mcp_server.blood`) | *(none — speaks newline-delimited JSON-RPC over stdio)* | `0` on EOF/broken pipe, `1` on protocol/IO error |
| `status` | `run_status` | `--json` | `0` on success |

---

## 2. MCP Server Tool Reference (`app/mcp_server.blood`)

`bloodywork mcp` serves dual-era MCP (`2025-06-18`, `2025-11-25`, `2026-07-28`) via `mcp.Session` + `mcp.stdio.Runner`. Every tool returns `mcp.Tool.Result.structured<T>(...)` (emitting both `structuredContent` and a compact JSON text fallback) and never writes to stderr unless a fatal transport/setup error occurs.

### Tool Inventory (11 Tools)

| Tool Name | Handler | Annotations | Required / Optional Arguments | Return Payload (`@derive(std.Json)`) | Effects (`needs`) |
|---|---|---|---|---|---|
| `compress_output` | `handle_compress_tool` | readOnly, idempotent | **`input`**; `include_warnings`, `max_groups`, `max_items_per_group`, `tail_lines` | `bloodywork.compress.Verdict` | *(pure)* |
| `codemap_map` | `handle_codemap_map_tool` | readOnly, idempotent | `root` (`.`), `query`, `kind`, `public_only` (`false`), `max_files` (`100`), `max_symbols` (`200`) | `bloodywork.codemap.MapResult` | `Fs` |
| `codemap_show` | `handle_codemap_show_tool` | readOnly, idempotent | **`query`**; `root` (`.`), `max_results` (`5`) | `CodemapShowPayload` (`{ root, query, count, results }`) | `Fs` |
| `codemap_refs` | `handle_codemap_refs_tool` | readOnly, idempotent | **`symbol`**; `root` (`.`), `max_hits` (`100`) | `bloodywork.codemap.RefsResult` | `Fs` |
| `git_impact` | `handle_git_impact_tool` | readOnly, idempotent | `path` (`.`), `scope` (`"worktree"`), `include_callers` (`true`), `callers_for_body_changes` (`false`), `max_files` (`50`), `max_callers` (`50`) | `bloodywork.impact.ImpactReport` | `Fs` |
| `memory_save` | `handle_memory_save_tool` | write, idempotent | **`title`**, **`body`**; `project`, `kind` (`"note"`), `tags`, `db_path` (`".bloodywork/memory.db"`) | `bloodywork.memory.Note` | `Clock, Fs, Random` |
| `memory_search` | `handle_memory_search_tool` | readOnly, idempotent | `query`, `project`, `kind`, `tag`, `limit` (`20`), `db_path` | `bloodywork.memory.SearchResult` | `Clock, Fs, Random` |
| `memory_list` | `handle_memory_list_tool` | readOnly, idempotent | `project`, `limit` (`50`), `db_path` | `MemoryListPayload` (`{ db_path, count, notes }`) | `Clock, Fs, Random` |
| `memory_delete` | `handle_memory_delete_tool` | write, destructive | **`id`**; `db_path` | `MemoryDeletePayload` (`{ db_path, id, deleted }`) | `Clock, Fs, Random` |
| `watch_diagnostics` | `handle_watch_diagnostics_tool` | readOnly, idempotent | `root` (`.`), `cmd` (`"blood check"`), `snapshot_path` (`".bloodywork/watch.json"`), `run` (`false`), `timeout_ms` (`30000`) | `bloodywork.watch.Snapshot` | `Clock, Env, Fs, Process` |
| `bloodywork_status` | `handle_status_tool` | readOnly, idempotent | *(none)* | `StatusReport` | *(pure)* |

### Sans-I/O Entry Points (`app/mcp_server.blood`)

- `pub fn new_mcp_session() -> mcp.Session fails { mcp.Error }` — builds the 11-tool catalog and initializes a sans-I/O `mcp.Session`.
- `pub fn handle_mcp_event(mut session: mcp.Session, move event: mcp.Event) needs { Clock, Env, Fs, Process, Random }` — dispatches `.CallTool` events and queues structured tool replies.
- `pub fn serve_mcp() -> u8 needs { Clock, Env, Fs, Process, Random, Stdio }` — drives `mcp.stdio.Runner` until EOF or broken pipe.

---

## 3. Package Public API Reference (`pkg/*`)

### `bloodywork.compress` (`pkg/compress/lib.blood`, `caps: []`)

Pure log normalization, diagnostic classification, deduplication, and grouping.

- **Types:** `Options`, `Severity` (`Error | Warning`), `Finding`, `Group`, `Verdict`
- **Functions:**
  - `strip_ansi(raw: str) -> str` — strips SGR/CSI/OSC/C1 sequences via `ansi.strip_into`
  - `normalize_lines(raw: str) -> Vec<str>` — strips ANSI, normalizes `\r\n`, collapses `\r` progress overwrites, trims empties
  - `compress(raw: str, opts: Options = Options {}) -> Verdict` — classifies errors/warnings across Blood, Rust, GCC/Clang, Python, and generic logs, deduplicates, groups by file, and retains fallback `tail`
  - `format_text(v: Verdict) -> str` / `format_json(v: Verdict) -> str`

### `bloodywork.codemap` (`pkg/codemap/{extract,lib}.blood`, `caps: [.Env, .Fs, .Random]`)

Split into a pure extractor (`extract.blood`) and a `.gitignore`-aware workspace walker + fuzzy ranker (`lib.blood`).

- **Types (`extract.blood`):** `Lang` (`Blood`, `Rust`, `Python`, `TypeScript`, `JavaScript`, `Go`, `C`, `Lua`, `Shell`, `Markdown`, `Unknown`), `SymbolKind` (`Fn`, `Struct`, `Enum`, `Trait`, `Impl`, `Service`, `Layer`, `Class`, `Interface`, `Type`, `Const`, `Test`, `Section`), `Symbol`, `RefHit`
- **Types (`lib.blood`):** `MapOptions`, `FileMap`, `MapResult`, `ShowResult`, `RefsResult`
- **Pure Functions (`extract.blood`):**
  - `detect_lang(path: str) -> Lang`, `lang_name(lang: Lang) -> str`, `kind_name(kind: SymbolKind) -> str`, `is_ident_byte(b: u8) -> bool`
  - `extract_symbols(path: str, source: str) -> Vec<Symbol>` — extracts symbols with 1-based inclusive `[start_line, end_line]`
  - `slice_lines(source: str, start_line: u64, end_line: u64) -> str` — formats numbered source lines
  - `find_word_matches_in_text(file: str, source: str, symbol: str, max_matches: u64) -> Vec<RefHit>`
- **Filesystem Functions (`lib.blood`, `needs { std.sys.Fs }`):**
  - `map_symbols(root: str, opts: MapOptions = MapOptions {}) -> MapResult`
  - `show_symbol(root: str, query: str, max_results: u64 = 5, max_files: u64 = 200) -> Vec<ShowResult>`
  - `find_references(root: str, symbol: str, max_hits: u64 = 100, max_files: u64 = 300) -> RefsResult`
  - `format_map_text(r: MapResult) -> str`, `format_show_text(items: [ShowResult]) -> str`, `format_refs_text(r: RefsResult) -> str`

### `bloodywork.impact` (`pkg/impact/lib.blood`, `caps: [.Env, .Fs, .Random]`)

Pure-Blood Git symbol-level diff and external caller impact analyzer.

- **Types:** `Error`, `FileStatus` (`Added | Modified | Deleted | TypeChanged`), `ChangeKind` (`Added | Removed | SignatureChanged | BodyChanged`), `SymbolChange`, `FileImpact`, `CallerImpact`, `Options`, `ImpactReport`
- **Functions:**
  - `analyze_file_change(path: str, status: FileStatus, old_text: str, new_text: str) -> FileImpact` *(pure)*
  - `analyze_impact(path: str, opts: Options = Options {}) -> ImpactReport needs { std.sys.Fs } fails { Error }` — supports `"worktree"`, `"staged"`, `"unstaged"`, `"head"`, `"<rev>"`, and `"base..tip"`
  - `format_text(r: ImpactReport) -> str` / `format_json(r: ImpactReport) -> str`

### `bloodywork.memory` (`pkg/memory/lib.blood`, `caps: [.Clock]`)

Storage-agnostic SQLite project knowledge index over `sql.Db` + `fuzzy`.

- **Types:** `Error`, `Note` (`@derive(sql.Row, std.Json)`), `SaveInput`, `SearchOptions`, `SearchHit`, `SearchResult`
- **Functions:**
  - `init_schema() needs { sql.Db } fails { Error }` — idempotent DDL for `notes` + indexes
  - `remember(input: SaveInput) -> Note needs { sql.Db, std.sys.Clock } fails { Error }` — upserts by `(project, title)`, normalizes tags
  - `get_note(id: i64) -> Option<Note> needs { sql.Db } fails { Error }`
  - `list_notes(project: Option<str> = .None, limit: u64 = 50) -> Vec<Note> needs { sql.Db } fails { Error }`
  - `recall(opts: SearchOptions = SearchOptions {}) -> SearchResult needs { sql.Db } fails { Error }` — filters via SQL + tags and ranks title (2x+50), tag (+25), and body with `fuzzy.Matcher`
  - `forget(id: i64) -> bool needs { sql.Db } fails { Error }`
  - `format_note_text`, `format_search_text`, `format_list_text`

### `bloodywork.watch` (`pkg/watch/lib.blood`, `caps: [.Clock, .Env, .Fs, .Process, .Scheduler]`)

Recursive `.gitignore`-aware workspace watcher and compressed diagnostics snapshot cache.

- **Types:** `Error`, `Config`, `Snapshot`
- **Functions:**
  - `run_check(cfg: Config, run_number: u64, changed_files: [str]) -> Snapshot needs { Clock, Env, Process } fails { Error }`
  - `save_snapshot(path: str, snap: Snapshot) needs { Fs } fails { Error }`
  - `load_snapshot(path: str) -> Option<Snapshot> needs { Fs } fails { Error }`
  - `run_once_and_save(cfg: Config, changed_files: [str] = []) -> Snapshot needs { Clock, Env, Fs, Process } fails { Error }`
  - `watch_loop(cfg: Config) -> Snapshot needs { std.os.Libc, Clock, Env, Fs, Process, Stdio } fails { Error }`
  - `format_snapshot_text(s: Snapshot) -> str` / `format_snapshot_json(s: Snapshot) -> str`

---

## 4. Development & Test Commands

```sh
blood check                                   # Full workspace type & ownership check
blood lint                                    # Zero-warning lint gate
blood test                                    # Full native + VM test suite (25 tests)
blood test --engine vm pkg/compress/          # Pure VM-only fast run (includes 8-case property test)
blood build --dev bloodywork.main -o /tmp/bw  # Fast unoptimized binary
blood build --release bloodywork.main -o ~/.local/bin/bloodywork
```

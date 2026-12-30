# Technical Architecture & Coupling Guide

This document explains how `bloodywork`'s workspace packages, Blood capabilities, effect layers, and MCP transport fit together—and why specific boundaries exist.

---

## 1. Workspace Topology & Dependency Graph

`bloodywork` is structured as a 6-member Blood workspace ([workspace.blood](../workspace.blood)): one composition root (`app/`) and five focused library packages (`pkg/*`).

```mermaid
flowchart TD
    subgraph Root["app/ — Composition Root (bloodywork)"]
        CLI["main.blood<br/>@derive(cli.Command)<br/>provide { std.os.Libc }"]
        MCP["mcp_server.blood<br/>mcp.Session + mcp.stdio.Runner<br/>provide { sql.sqlite.Open }"]
    end

    subgraph Internal["pkg/* — Capability-Scoped Workspace Libraries"]
        COMPRESS["bloodywork.compress<br/>caps: [] (pure)"]
        CODEMAP["bloodywork.codemap<br/>caps: [.Env, .Fs, .Random]"]
        IMPACT["bloodywork.impact<br/>caps: [.Env, .Fs, .Random]"]
        MEMORY["bloodywork.memory<br/>caps: [.Clock]"]
        WATCH["bloodywork.watch<br/>caps: [.Clock, .Env, .Fs, .Process, .Scheduler]"]
    end

    subgraph Official["Official Blood Packages (.Blood, locked in package.lock)"]
        ANSI["ansi"]
        WALK["walk + git.config"]
        FUZZY["fuzzy"]
        GIT["git + diff"]
        SQL["sql"]
        SQLITE["sql.sqlite + bsqlite"]
        PKGWATCH["watch"]
        PKGMCP["mcp + mcp.stdio + jsonrpc"]
    end

    CLI --> MCP
    CLI --> COMPRESS
    CLI --> CODEMAP
    CLI --> IMPACT
    CLI --> MEMORY
    CLI --> WATCH
    CLI --> SQLITE

    MCP --> PKGMCP
    MCP --> COMPRESS
    MCP --> CODEMAP
    MCP --> IMPACT
    MCP --> MEMORY
    MCP --> WATCH
    MCP --> SQLITE

    COMPRESS --> ANSI
    CODEMAP --> WALK
    CODEMAP --> FUZZY
    IMPACT --> CODEMAP
    IMPACT --> GIT
    MEMORY --> SQL
    MEMORY --> FUZZY
    WATCH --> COMPRESS
    WATCH --> PKGWATCH
```

### Deliberate Cross-Package Reuse

Only two internal edges exist between sibling `pkg/*` libraries—both are pure/read-only reuse that avoids duplicating parsers or heuristics:

1. **`bloodywork.impact` -> `bloodywork.codemap`**
   - `impact` calls `codemap.extract_symbols` (pure) on old and new file blobs to align unified diff hunks (`git.diff.BlobDiff.hunks`, 1-based line coordinates) against enclosing symbol spans (`Symbol.start_line..end_line`, also 1-based).
   - For breaking candidates (`SignatureChanged` or `Removed`), `impact` calls `codemap.find_references` against `repo.root` and strips self-file hits to emit `CallerImpact`.
2. **`bloodywork.watch` -> `bloodywork.compress`**
   - Every command execution in `watch.run_check` feeds combined `stdout + stderr` directly into `compress.compress(...)`, storing the structured `Verdict` inside `Snapshot`. There is only one log parser/deduplicator in the entire workspace.

All other sibling packages (`compress`, `codemap`, `memory`) have **zero** coupling to each other.

---

## 2. Capability & Trust Boundaries (`caps`, `allow_ffi`, `grants`)

Blood enforces capability monotonicity at compile time (`blood check` and `blood pkg add`). Every workspace member declares an explicit `caps` ceiling in its `package.blood` (leaving `caps` omitted would grant full host access locally).

| Package | `caps` | `allow_ffi` | Why |
|---|---|---|---|
| `bloodywork.compress` | `[]` | `false` | 100% pure string/byte processing; guaranteed unable to touch disk, env, clock, or network |
| `bloodywork.memory` | `[.Clock]` | `false` | Talks only to abstract `sql.Db` + `std.sys.Clock`; cannot touch the filesystem directly (`sql.sqlite` is wired only by `app/` and `memory`'s `test_deps`) |
| `bloodywork.codemap` | `[.Env, .Fs, .Random]` | `true` (via `walk`) | `walk` declares `.Env` + `.Fs` + macOS `getattrlistbulk` FFI symbol (zero C files); runtime functions only declare `needs { std.sys.Fs }` |
| `bloodywork.impact` | `[.Env, .Fs, .Random]` | `true` (via `codemap`, `git -> diff`) | Pure-Blood Git reader + `diff`; zero shell-outs (`Process` is not granted) |
| `bloodywork.watch` | `[.Clock, .Env, .Fs, .Process, .Scheduler]` | `true` (via `watch`) | Native OS file watcher (`inotify`/`FSEvents`/`IOCP`, zero C files) + child check runner (`std.sys.Process`) |
| `bloodywork` (`app/`) | `[.Clock, .Env, .Fs, .Process, .Random, .Scheduler, .Stdio]` | `ffi: Ffi {}` | Composition root: owns `main()`, `provide { std.os.Libc }`, `provide { sql.sqlite.Open }`, and stdio MCP transport |

### Transitive Grants ([workspace.blood](../workspace.blood))

Two transitive authorities are approved explicitly at the workspace root so no dependency can silently acquire privileges:

- `Grant { via: ["git", "diff"], allow_ffi: true, allow_callbacks: ["blood_diff_*", ...] }` — permits `git`'s `diff` dependency.
- `Grant { via: ["sql.sqlite", "bsqlite"], caps: [.Clock, .Fs, .Random, .Stdio] }` — permits `sql.sqlite`'s pure-Blood SQLite 3 storage engine.

Note that **no package in `bloodywork` holds `.Net`** — the entire binary is strictly local and offline.

---

## 3. Effect Wiring & Testability Architecture

Blood's `needs { ... }` / `provide { ... }` system replaces runtime dependency injection and mocking frameworks with compile-time monomorphized service wiring.

```mermaid
flowchart LR
    subgraph Prod["Production Execution (app/main.blood)"]
        MAIN["main()<br/>needs { Clock, Env, Fs, Process, Random, Stdio }<br/>provide { std.os.Libc }"]
        MEM_LIVE["provide { sql.sqlite.Open(db_path, .{}) }"]
        MAIN --> MEM_LIVE
    end

    subgraph Tests["Deterministic Tests (pkg/*_tests.blood & app/app_tests.blood)"]
        T_PURE["compress & codemap/extract<br/>(no provide — runs on VM)"]
        T_MEM["memory_tests<br/>provide { Clock.Fixed, Random.Fixed, sql.sqlite.Memory }"]
        T_APP["app_tests<br/>provide { Clock.Fixed, Env.Empty, MemFs,<br/>Process.Test, Random.Fixed, Stdio.Capture }"]
    end

    MEM_LIVE -. "satisfies sql.Db" .-> LIB_MEM["bloodywork.memory.*<br/>needs { sql.Db, std.sys.Clock }"]
    T_MEM -. "satisfies sql.Db" .-> LIB_MEM
```

### Key Decoupling Patterns Used

1. **Root-only `provide` law:** Only `main()` (for `std.os.Libc`), storage adapters in `app/` (for `sql.sqlite.Open`), and `test` blocks wire concrete layers. Library functions only declare `needs { ... }`.
2. **Inversion of Control for SQLite (`pkg/memory`):** `bloodywork.memory` never imports `sql.sqlite` or `bsqlite` in non-test code. It depends solely on `sql` (`sql.Db`) and `fuzzy`. This keeps `pkg/memory` at `caps: [.Clock]` and allows `memory_tests.blood` to test real SQLite queries, upserts, and transactions in memory (`sql.sqlite.Memory`) without touching disk.
3. **Pure Core / Thin Shell in `codemap` and `impact`:**
   - `pkg/codemap/extract.blood` has zero `needs` — language parsing, brace/indent block tracking, slicing, and whole-word scanning are pure functions.
   - `pkg/impact/lib.blood` isolates `analyze_file_change` (pure) from `analyze_impact` (`needs { std.sys.Fs }`).
4. **Linear Resource Ownership in `watch`:** `watch.Watch` is a `linear` type; `watch_loop` immediately binds `defer watch.Watch.close(move w)` after `Watch.open`, guaranteeing kernel `inotify`/IOCP/`FSEvents` descriptors are released on every normal or error exit path.
5. **Process/Watcher Decoupling via Snapshot File:** `bloodywork watch` writes compressed `Snapshot` JSON to `.bloodywork/watch.json` (ignoring `.bloodywork/` paths in `should_ignore_changed_path` so writes never self-trigger). `watch_diagnostics` reads that snapshot directly over `std.sys.Fs` in `< 1 ms`, or falls back to `run_once_and_save` on demand—avoiding IPC sockets or daemon locking protocols.

---

## 4. MCP Stdio Wire Pipeline (`app/mcp_server.blood`)

`pkg/mcp` is intentionally **sans-I/O** (`caps: []`). `bloodywork` keeps session/event handling decoupled from stdio framing:

```mermaid
sequenceDiagram
    participant Client as MCP Client (agy / Claude / Cursor)
    participant Runner as mcp.stdio.Runner (caps: [.Stdio])
    participant Session as mcp.Session (caps: [])
    participant Handler as handle_mcp_event (app/mcp_server.blood)
    participant Pkg as bloodywork.{compress,codemap,impact,memory,watch}

    Client->>Runner: newline-delimited JSON-RPC frame (stdin)
    Runner->>Session: LineFramer -> Session.feed(line)
    alt Protocol request (initialize, ping, tools/list, server/discover)
        Session-->>Runner: Outbound JSON-RPC reply queued automatically
        Runner->>Client: write_out_no_sigpipe (stdout)
    else Application event (tools/call)
        Session-->>Runner: Event.CallTool(call)
        Runner-->>Handler: handle_mcp_event(mut session, move event)
        Handler->>Handler: call.decode<*Args>() (@derive(std.Json))
        Handler->>Pkg: Execute domain logic
        Pkg-->>Handler: Typed @derive(std.Json) result
        Handler->>Session: session.reply_tool(id, Tool.Result.structured(res))
        Runner->>Client: flush Outbound JSON-RPC reply (stdout)
    end
```

### Wire Guarantees

- **Zero stderr pollution:** `mcp.stdio.Runner` never writes to stderr; protocol/decode errors return JSON-RPC errors or `Tool.Result.error(...)` (`isError: true`).
- **Safe broken-pipe handling:** outbound writes use `std.sys.Stdio.write_out_no_sigpipe`, turning closed client pipes into clean `StopReason.BrokenPipe` shutdowns.
- **Strict argument validation:** every `*Args` struct uses `@derive(std.Json)` + `@std.Json(deny_unknown_fields)`, rejecting mistyped or unexpected fields cleanly before calling domain code.
- **Dual-era compatibility:** `mcp.Session` supports both handshake-era (`2025-06-18`, `2025-11-25`) and stateless modern-era (`2026-07-28`) clients, and every tool wraps array results (like `codemap_show` and `memory_list`) inside top-level JSON objects (`CodemapShowPayload`, `MemoryListPayload`) so `2025-*` `structuredContent` clients always receive an object.

---

## 5. Git Index & Diff Subtlety (`pkg/impact`)

When comparing index vs. working tree (`diff_index_to_worktree`) or `HEAD` vs. index (`diff_tree_to_index`), `pkg/impact` opens `.git/index` using `git.index.Options.with_oids()` (not `Options.all()`). Without `include_oids: true`, `FileDiff.old_oid` is `.None` for worktree modifications, which would treat modified files as empty on the old side.

For `"worktree"` scope (the default), `collect_worktree_pairs` merges `diff_tree_to_index(HEAD, index)` and `diff_index_to_worktree(repo, index)` deduplicated by path, comparing `HEAD` blobs against live disk bytes so both staged and unstaged edits are captured in a single symbol-impact pass.

---

## 6. How to Extend `bloodywork`

To add a new capability (e.g., `bloodywork.foo`):

1. Scaffold with `blood new --lib pkg/foo --name bloodywork.foo` and set the narrowest `caps` in `pkg/foo/package.blood`.
2. Keep pure parsing/transform logic free of `needs { ... }` so it runs on `--engine vm`.
3. Add `Dep { name: "bloodywork.foo", caps: [...] }` to `app/package.blood` (and any transitive `Grant` to `workspace.blood`).
4. Add a variant to `Command` in `app/main.blood`, a `*Args` struct + `mcp.Tool` + handler in `app/mcp_server.blood`, and an entry in `build_status_report()`.
5. Add unit tests in `pkg/foo/foo_tests.blood` and CLI/MCP assertions in `app/app_tests.blood`.
6. Pass the finish gate: `blood check && blood lint && blood test`, then rebuild `~/.local/bin/bloodywork`.

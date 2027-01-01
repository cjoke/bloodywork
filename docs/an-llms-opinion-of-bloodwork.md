# An LLM's Opinion of `bloodywork`

> Field test and architectural comparison of the `bloodywork` MCP server tested live against the Neovim repository (~2,797 files across `src/` and `runtime/`), compared against **Serena** (LSP + Python REPL) and **nvim-pybridge** (live Neovim RPC).

---

## 1. Live Test Results on a Large C + Lua Repository (Neovim)

All calls returned almost instantly with zero indexing or `compile_commands.json` warmup.

### What Worked Well

- **`bloodywork_status`**: Reported 5 ready modules (`compress`, `codemap`, `impact`, `memory`, `watch`) with scoped least-privilege capabilities (e.g., `compress` has `caps: []`; only `watch` spawns processes).
- **`codemap_map`** (`src/nvim/api`, `runtime/lua/vim/lsp`): Extracted C and Lua symbol outlines with signatures, exact line ranges, and `is_public` flags.
- **`codemap_show`** (`nvim_open_win` in `src/nvim/api`): Pulled just lines `197–346` of `src/nvim/api/win_config.c`—correctly handling Neovim's `FUNC_API_SINCE(6) FUNC_API_TEXTLOCK` attributes before `{`—without reading the whole file.
- **`codemap_refs`** (`nvim_open_win` in `src/nvim`): Located the definition (`is_def: true` at `src/nvim/api/win_config.c:197`) and references immediately.
- **`git_impact`** (`HEAD` and `HEAD~3..HEAD`): Analyzed 30 changed files and 19 changed symbols across C and Lua **without shelling out to `git`**, classifying:
  - `Added`: `api_client_chan`, `event_call`
  - `BodyChanged`: `nvim_cmd`, `multiqueue_process_events`, `Query.iter_captures`, etc.
  - `SignatureChanged`: `buf_range_get_text` in `runtime/lua/vim/treesitter.lua` (`(buf, range)` -> `(buf, start_row, start_col, end_row, end_col)`), while rightly keeping `breaking_candidates: 0` because it is `local`.

### Real Limits Observed on a Repo This Size

1. **Multi-line C signatures**: `codemap_map` on `src/nvim/api/buffer.c` missed `nvim_buf_get_lines` (lines `264–271`) because its parameter list wraps across multiple lines.
2. **Heuristic Lua end-lines**: In `runtime/lua/vim/lsp/_folding_range.lua`, `State.evaluate` reported `end_line: 446`, overlapping subsequent functions.
3. **Lexical refs & scan caps**: `codemap_refs` is whole-word text search (so it also matches `///` doc comments) and hit its 300-file scan cap (`truncated: true`) when pointed at all of `src/nvim`.

---

## 2. What `bloodywork` Can Do & Why Use It

`bloodywork` is a fast, native, token-saving toolkit built around 5 workflows:

1. **Code reconnaissance (`codemap_map`, `codemap_show`, `codemap_refs`)** — Get outlines and pull single function bodies instead of burning context reading 1,500-line files.
2. **Symbol-level Git blast radius (`git_impact`)** — See *which functions* changed (added, removed, signature vs. body) and which external callers may break across `worktree`, `staged`, `head`, or `base..tip`.
3. **Noisy log compression (`compress_output`)** — Strip ANSI codes, collapse progress output, and deduplicate/group failing compiler or test errors by file.
4. **Cross-session project memory (`memory_save/search/list/delete`)** — Store build quirks, conventions, and architectural notes in a local SQLite DB (`.bloodywork/memory.db`) with fuzzy search.
5. **Cached workspace health (`watch_diagnostics`)** — Read the latest compressed check/test snapshot from a running `bloodywork watch` daemon (or run on demand).

**Why use it:** Zero startup cost, works immediately on polyglot repos with no LSP configuration, stays strictly lightweight in token usage, and covers workflows (`git_impact`, log compression, cached diagnostics, SQLite memory) that editor/LSP bridges do not.

---

## 3. `bloodywork` vs. `serena` vs. `nvim-pybridge`

These three servers solve different layers of the problem rather than replacing each other:

| Dimension | `bloodywork` | `serena` | `nvim-pybridge` |
| --- | --- | --- | --- |
| **Core engine** | Native fast scanner + Git/SQLite/log tools | Full LSP servers + persistent Python REPL | Live RPC (`pynvim`) into a running Neovim instance |
| **Startup / config** | Instant, zero config | Needs project activation + LSP indexing (e.g., `clangd` + `compile_commands.json`) | Auto-attaches to an active Neovim instance |
| **Semantic accuracy** | Heuristic/lexical (fast, can miss multi-line C sigs or match comments) | Compiler/LSP-accurate (true types, scopes, real callers, no comment noise) | Live Neovim LSP + Treesitter AST |
| **Editing code** | Read-only (no file edits) | Symbol-aware edits & refactors on disk | Surgical live buffer edits with native undo, marks, and unsaved state |
| **Unique strengths** | `git_impact`, `compress_output`, `watch_diagnostics`, SQLite `memory_*` | Complex multi-step queries & filtering in Python REPL, safe cross-repo refactors | Unsaved buffers, visual selection, cursor/registers, quickfix, extmarks, live buffer-vs-disk diff |

### When to Pick Which

- **Choose `bloodywork` first** for quick orientation in an unfamiliar directory, checking commit/PR blast radius (`git_impact`), compressing giant compiler/test failure logs, or recalling saved project notes—especially when you do not want to spin up `clangd` on ~2,800 files.
- **Choose `serena`** when lexical matching is not enough: you need exact type/scope-aware references across the entire codebase (no false positives from comments, no missed multi-line signatures), or you want to script batch symbol analysis/refactoring over disk files.
- **Choose `nvim-pybridge`** whenever the task involves **live editor state**—what is currently under the cursor, highlighted in Visual mode, sitting in an unsaved buffer or register, or edits that should land straight into an open Neovim session with clean native undo (`u`).

---

## 4. Serena's REPL vs. `bloodywork`'s Discrete Tool Approach

The core trade-off is **programmable composition (Serena's REPL)** vs. **pre-baked native pipelines + parallel tool calls (`bloodywork`)**.

### Independent Operations in One Turn — Tie

For N *independent* queries in a single prompt, `bloodywork` handles them cleanly via **parallel MCP tool calls** (e.g., calling `codemap_map`, `codemap_show`, `codemap_refs`, and `git_impact` concurrently in one turn).

### Dependent / Chained Operations (`A -> filter -> B`) — Serena's REPL Wins

- **Serena's REPL** lets the model write one Python snippet that chains dependent steps, filters intermediate noise in memory, and returns only the distilled result:
  - Example: *"Find all functions in `src/nvim/api/` matching `*_win*`, get references for each, and return only the ones with fewer than 3 callers."*
  - In Serena: **1 turn**, intermediate lists stay in Python variables (`s.vars()`), and only the final compact summary enters the LLM context.
- **`bloodywork` MCP** is **stateless request/response**:
  - That same dependent workflow takes **multiple LLM turns** (`codemap_map` -> model reads JSON -> calls `codemap_refs` for each match -> model filters results), and every intermediate payload spends context tokens.

### How `bloodywork` Compensates

- **Pre-baked compound tools**: Rather than requiring the agent to script common multi-step workflows, `bloodywork` fuses them into single native calls:
  - `git_impact` is already a 4-step pipeline in one call (git diff -> parse old/new symbols -> classify signature vs. body changes -> look up external callers).
  - `codemap_show` fuses symbol lookup + line-range extraction.
  - `watch_diagnostics` fuses command execution + log compression + caching.
- **Native CLI fallback**: When ad-hoc chaining is needed, an agent can pipe the `bloodywork` CLI through `jq`/shell in one command—though that steps outside the typed MCP boundary and requires shell permissions.

### Where `bloodywork`'s Discrete Tool Design Beats a REPL

Serena's REPL comes with its own costs:

- **Discovery overhead**: Agents often burn an extra turn calling `s.info("facade")` / `s.info("Type")` to check method signatures and return shapes before writing Python.
- **Code-gen failure modes**: Writing glue Python introduces `AttributeError`/`KeyError`/logic bugs that consume retry turns. Typed JSON-schema tools rarely misfire.
- **Least-privilege security**: `bloodywork` enforces strict per-module capabilities (`compress` has `caps: []`; `codemap` cannot spawn processes). A stateful Python REPL has a much broader blast radius and is harder to sandbox tightly.
- **Lower prompt/output token cost on 1-shot tasks**: Calling `git_impact(scope="head")` or `codemap_show(query="nvim_open_win")` is cheaper and faster than generating a Python snippet to express the same operation.

### Bottom Line & Ideas for Evolving `bloodywork`

- **Serena's REPL** shines on **open-ended, multi-hop exploration and batch refactoring** where keeping intermediate data out of the LLM context saves multiple turns.
- **`bloodywork`** shines on **fast, predictable, high-frequency workflows** baked into native pipelines or fanned out in parallel—with zero warmup and tight capability boundaries.
- **High-leverage improvements for `bloodywork`** (capturing most of the REPL's multi-step advantages without taking on a Python REPL's complexity or security surface):
  1. Handle **multi-line C signatures** and tighter **Lua block-end tracking** in `codemap`.
  2. Optionally exclude comments/strings in `codemap_refs` (and allow raising/paginating the 300-file cap cleanly).
  3. Add a lightweight declarative **`batch`/pipeline** or richer server-side filter/projection options (e.g., compact output mode or "symbols with <= N callers") so multi-hop queries do not spill intermediate JSON into the LLM context.

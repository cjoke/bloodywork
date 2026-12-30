---
name: bloodywork
description: Use the native `bloodywork` MCP server and CLI tools to save tokens and time when exploring multi-language codebases, compressing noisy test/build logs, analyzing symbol-level Git diffs, persisting project memory, or reading cached workspace diagnostics.
---

# Using `bloodywork`

Prefer `bloodywork` MCP tools (or the `bloodywork` CLI) whenever they avoid reading whole files, running verbose shell pipes, or re-discovering past decisions:

- **Explore unfamiliar code (`codemap_map`, `codemap_show`, `codemap_refs`):**
  - Call `codemap_map` first to get symbol signatures and exact line ranges before calling `read_file`.
  - Call `codemap_show` to read just one function/struct/class body instead of an entire file.
  - Call `codemap_refs` for whole-word definitions and usages across `.gitignore`-visible files.
- **Compress noisy logs (`compress_output`):**
  - Pass raw failing compiler/test output to `compress_output` to strip ANSI escapes, collapse duplicates, and group root-cause errors by file.
- **Review changes & blast radius (`git_impact`):**
  - Call `git_impact` (`scope: "worktree"`, `"staged"`, `"head"`, or `"base..tip"`) before commits or PR reviews to see which symbols had signature vs. body changes and which external callers are affected.
- **Persist & search project memory (`memory_save`, `memory_search`, `memory_list`, `memory_delete`):**
  - Save non-obvious repo quirks, build commands, and architectural decisions with `memory_save` (upserts cleanly by `project + title`).
  - Query with `memory_search` at the start of a task to recover past context in milliseconds.
- **Check live workspace health (`watch_diagnostics`):**
  - Call `watch_diagnostics` to read the latest compressed snapshot from a running `bloodywork watch` daemon (or set `run: true` to run and cache a check command on demand).

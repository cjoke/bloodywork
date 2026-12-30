# Installing `bloodywork` & Configuring MCP Clients

This guide walks through cloning `bloodywork`, building the standalone native binary, verifying the MCP server, and connecting it to **Antigravity (`agy`)**, **Claude (Claude Code & Claude Desktop)**, and **Cursor** (plus any generic stdio MCP client).

---

## 1. Prerequisites

| Requirement | Notes |
|---|---|
| **OS / CPU** | Linux x86-64 (Haswell/Zen or newer, glibc 2.27+), Linux arm64, or macOS 15+ Apple Silicon |
| **Clang 16+ & LLD** | Required to compile native Blood binaries (e.g. Ubuntu/Debian: `sudo apt install -y clang lld`; macOS: `xcode-select --install`) |
| **Blood toolchain** | Tested with Blood `v0.0.28` |

### Install Blood (if not installed yet)

```sh
curl -fsSL https://blood-lang.org/install.sh | sh
export PATH="$HOME/.blood/bin:$PATH"
blood --version
```

Add `export PATH="$HOME/.blood/bin:$PATH"` to your `~/.zshrc` or `~/.bashrc` so `blood` stays available in new shells.

---

## 2. Clone, Test, Build, and Install `bloodywork`

```sh
git clone https://github.com/cjoke/bloodywork.git
cd bloodywork

# Optional: verify types, lints, and all unit/integration tests
blood check && blood lint && blood test

# Build the standalone release binary into ~/.local/bin
mkdir -p "$HOME/.local/bin"
blood build --release bloodywork.main -o "$HOME/.local/bin/bloodywork"
```

Make sure `$HOME/.local/bin` is on your `PATH`, then verify the binary:

```sh
bloodywork status
```

Expected output:

```text
bloodywork 0.1.0
- bloodywork.compress [ready] — pure (caps: [])
- bloodywork.codemap [ready] — Env, Fs, Random
- bloodywork.impact [ready] — Env, Fs, Random
- bloodywork.memory [ready] — Clock
- bloodywork.watch [ready] — Clock, Env, Fs, Process, Scheduler
```

### Verify the MCP Server over Stdio

Run a quick two-line JSON-RPC handshake directly against `bloodywork mcp`:

```sh
printf '%s\n%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"verify","version":"1"}}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  | "$HOME/.local/bin/bloodywork" mcp
```

You should see two JSON-RPC responses on stdout (initialize result + the list of all 11 tools) and nothing on stderr.

> **Important:** In MCP client configs below, replace `/ABSOLUTE/PATH/TO/bloodywork` with your actual absolute path (run `which bloodywork`, e.g. `/home/<user>/.local/bin/bloodywork` on Linux or `/Users/<user>/.local/bin/bloodywork` on macOS). GUI clients often do not inherit your interactive shell `PATH`.

---

## 3. Configure Your MCP Client

### Option A — Antigravity (`agy`)

1. Edit `~/.gemini/config/mcp_config.json` and add `bloodywork` under `mcpServers`:

   ```json
   {
     "mcpServers": {
       "bloodywork": {
         "command": "/ABSOLUTE/PATH/TO/bloodywork",
         "args": ["mcp"]
       }
     }
   }
   ```

2. Reload MCP servers inside `agy` by running `/mcp` (or start a new session).
3. *(Optional, recommended)* Install the bundled agent skill globally so Antigravity proactively uses `bloodywork` tools in every project:

   ```sh
   mkdir -p "$HOME/.gemini/config/skills"
   ln -sfn "$(pwd)/.agents/skills/bloodywork" "$HOME/.gemini/config/skills/bloodywork"
   ```

---

### Option B — Claude (Claude Code CLI & Claude Desktop)

#### Claude Code CLI

Register `bloodywork` for all projects (`user` scope) with one command:

```sh
claude mcp add --transport stdio --scope user bloodywork -- /ABSOLUTE/PATH/TO/bloodywork mcp
```

Verify registration:

```sh
claude mcp list
```

#### Claude Desktop

1. Open your Claude Desktop config file:
   - **macOS:** `~/Library/Application Support/Claude/claude_desktop_config.json`
   - **Linux:** `~/.config/Claude/claude_desktop_config.json`
2. Add `bloodywork` under `mcpServers`:

   ```json
   {
     "mcpServers": {
       "bloodywork": {
         "command": "/ABSOLUTE/PATH/TO/bloodywork",
         "args": ["mcp"]
       }
     }
   }
   ```

3. Completely quit and relaunch Claude Desktop. All 11 tools will appear under the MCP tools menu.

---

### Option C — Cursor

1. Open Cursor's global MCP config at `~/.cursor/mcp.json` (or per-workspace at `.cursor/mcp.json`):

   ```json
   {
     "mcpServers": {
       "bloodywork": {
         "command": "/ABSOLUTE/PATH/TO/bloodywork",
         "args": ["mcp"]
       }
     }
   }
   ```

2. Open **Cursor Settings -> Tools & MCP** (or reload the window) and verify the `bloodywork` server shows green with 11 tools.

*(The same `"command"` + `"args": ["mcp"]` stdio configuration works in VS Code Copilot `.vscode/mcp.json`, Windsurf, Zed, and OpenCode.)*

---

## 4. First Test Prompt in Your Agent

Once connected, try asking your agent:

- *"Run `bloodywork_status` and map the symbols in `src/` with `codemap_map`."*
- *"Check `git_impact` on my working tree and tell me if any public signatures changed."*
- *"Save a project convention with `memory_save` and search for it with `memory_search`."*

---

## 5. Troubleshooting

- **`clang` not found during `blood build`:** install Clang 16+ (`sudo apt install -y clang lld` on Ubuntu/Debian; `xcode-select --install` on macOS).
- **MCP client says server failed to start:** make sure `"command"` is an **absolute path** (`which bloodywork`), not bare `"bloodywork"`, and confirm the binary is executable (`chmod +x ~/.local/bin/bloodywork`).
- **Where are memory notes and watch snapshots stored?** By default under `.bloodywork/memory.db` and `.bloodywork/watch.json` relative to the server's working directory (or pass an explicit `db_path` / `snapshot_path` parameter in tool calls). Add `.bloodywork/` to your project's `.gitignore`.
- **Updating after `git pull`:** re-run `blood build --release bloodywork.main -o ~/.local/bin/bloodywork` and restart/reload the MCP server in your client.

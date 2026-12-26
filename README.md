# PC & Workspace Bootstrap (`pc`)

Main bootstrap repository for setting up a new Windows PC from scratch.

## Folder Layout on Target Drive (e.g. `F:\`)

- `F:\pc\` — Main bootstrap scripts, `repos.json` manifest, and `shared-brain` (runs without Docker)
- `F:\docker\` — `ai-router`, `hermes-telegram-stack` (Hermes/DeepSeek + Telegram Bot), `n8n-telegram-with-gemini`
- `F:\Projects\` — All individual project repositories

## Quick Start on a New PC

```powershell
git clone https://github.com/jubayerkhan2-lab/pc.git F:\pc
cd F:\pc
.\setup.ps1
```

`setup.ps1` will:
1. Ask at the start which components to include or skip.
2. Allow pausing at any step (`P` or `Ctrl+C`) and resuming later.
3. Run a seamless handoff for `ai-router`:
   - Starts `ai-router` directly on the PC (Python, port `4100`) right after Antigravity so **DeepSeek Harness** and **Codvian** can connect immediately.
   - Loads `shared-brain` memory, skills, rules, and MCP config right after **DeepSeek Harness** and **Codvian** connect.
   - Once **Docker Desktop** is installed, stops the PC `ai-router` and starts `ai-router` inside Docker on the same port `4100`.
   - Starts the **Telegram Bot** first, then **Hermes** (`hermes-agent`), then the rest of Docker (`n8n` stack), and finally clones all project repositories.

---
name: ai-router-helper
description: >-
  Offload heavy file reading, codebase audits, bug-hunting, boilerplate drafts,
  and second-opinion reviews to the user's local ai-router (http://localhost:4100/v1)
  to save Antigravity tokens. Use when analyzing large files, scanning multiple
  files for issues, or generating documentation/boilerplate before doing
  targeted Antigravity edits and verification.
---

# AI Router Helper (`ask_router.py`)

Use `C:\Users\hp\.gemini\config\skills\ai-router-helper\ask_router.py` to query the user's local `ai-router` (`http://localhost:4100/v1/chat/completions`, default model `auto-cloud`) directly via `run_command`.

## When to Use
- **Large file summarization / audit:** Before reading a 500–2000 line file in full, send it via `--file` and ask `ai-router` for exact line ranges and issues.
- **Multi-file bug scan:** Pass multiple `--file` arguments to locate where a bug, missing validation, or pattern occurs.
- **Boilerplate / docs / translations:** Generate initial `README.md`, comments, or type drafts, then review and apply cleanly.
- **Second-opinion review:** Ask `ai-router` to review a modified file for edge cases.

## When NOT to Use
- Trivial 1–2 line edits on files already in your context.
- Final verification — **always** inspect the exact cited lines with `read_file` and run `tsc` / `lint` / `build` / tests yourself. Never trust `ai-router` claims without checking.
- **Tag every verified response:** After checking `ai-router`'s answer, tag it as `RIGHT` or `WRONG` so the Monitor tracks model accuracy:
  ```powershell
  python "C:\Users\hp\.gemini\config\skills\ai-router-helper\ask_router.py" --mark-last RIGHT
  ```

## Usage
```powershell
python "C:\Users\hp\.gemini\config\skills\ai-router-helper\ask_router.py" `
  --prompt "List bugs or missing validation with exact L<line> numbers." `
  --file "F:\Projects\my-app\route.ts"
```

Options:
- `--model` / `-m`: Override model (default `auto-cloud`).
- `--file` / `-f`: Repeatable; attaches file contents with `L1:` line numbers.
- `--max-lines`: Max lines per file (default `800`).
- `--timeout`: HTTP timeout in seconds (default `90`).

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
- Trivial 1–2 line edits or small targeted changes on files **already cached in your context**, where calling `ai-router` + verifying would cost more Antigravity tokens/turns than doing it directly.
- Pure browser or shell tasks with no heavy file reading or code drafting.
- Final verification — **always** inspect the exact cited lines with `read_file` and run `tsc` / `lint` / `build` / tests yourself. Never trust `ai-router` claims without checking.

## Non-Blocking Execution
- Do **not** sit idle waiting for `ask_router.py`. Run it with `WaitMsBeforeAsync: 500` (backgrounded) alongside other independent work (e.g., checking server/test status or preparing non-overlapping edits). Use its result if it succeeds; otherwise complete the work directly yourself.
- **Always prompt `ai-router` in concise English:** Even when conversing with the user in Bengali, ask `ai-router` to respond in concise English (`Be concise in English`). It saves ~3x tokens and improves accuracy across all models.
- **Tag every verified response:** After checking `ai-router`'s answer, tag it as `RIGHT` or `WRONG` so the Monitor tracks model accuracy:
  ```powershell
  python "C:\Users\hp\.gemini\config\skills\ai-router-helper\ask_router.py" --mark-last RIGHT
  ```

## Routing Modes (`--mode`)
`ask_router.py` runs a fallback loop based on `--mode`:
- `--mode fast` *(default)*: Fastest responses first (`openai/gpt-oss-20b` → `qwen/qwen3.8-27b` → `gemini-3.5-flash-lite` → `gemini-3.1-flash-lite` → `auto-cloud`).
- `--mode cheap`: Lowest-cost / free models first (`auto/coding:free` → `auto/chat:free` → `google/gemma-4-26b-a4b-it:free` → `liquid/lfm-3-1.7b:free` → `openai/gpt-oss-20b` → `gemini-3.1-flash-lite` → `auto-free`).
- `--mode quality`: Most powerful models first (`gemini-3.1-pro-preview` → `gemini-pro-latest` → `nvidia/nemotron-3-ultra-550b-a55b:free` → `openai/gpt-oss-120b` → `gemini-4-hydrogen` → `gemini-3.5-flash` → `auto-cloud`).

## Usage
```powershell
python "C:\Users\hp\.gemini\config\skills\ai-router-helper\ask_router.py" `
  --mode fast `
  --task "Audit route validation" `
  --prompt "List bugs or missing validation with exact L<line> numbers." `
  --file "F:\Projects\my-app\route.ts"
```

Options:
- `--mode`: `fast` (default), `cheap`, or `quality`.
- `--model` / `-m`: Override with a specific model ID (skips mode loop).
- `--file` / `-f`: Repeatable; attaches file contents with `L1:` line numbers.
- `--max-lines`: Max lines per file (default `800`).
- `--timeout`: HTTP timeout per attempt in seconds (default `90`).

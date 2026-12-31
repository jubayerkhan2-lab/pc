# AI Router Token-Saving Helper

1. **Cost-First Routing (Smart Mandatory):**
   - **Use `ai-router` when it saves Antigravity tokens:** Whenever doing the work directly in Antigravity would cost **more** Antigravity tokens than delegating + verifying (e.g., reading 2+ unread files, large files >150 lines, codebase audits, multi-file bug scans, or drafting substantial new code/docs), you **MUST** read `C:\Users\hp\.gemini\config\skills\ai-router-helper\SKILL.md` and run `ask_router.py` (`http://localhost:4100/v1`) **first**.
   - **Do it directly when Antigravity is cheaper:** If files are already cached in context, or the task is a small/targeted edit, quick lookup, or pure browser/shell work where calling `ai-router` + verifying would cost **more** turns/tokens than doing it yourself, skip `ai-router` and do it directly. (Also skip if the user explicitly forbids `ai-router` in that conversation.)
2. **Non-Blocking Parallel Execution (Never Sit Idle):**
   - Do **not** sit idle waiting on `ask_router.py`. Launch `ask_router.py` in the background (e.g., `WaitMsBeforeAsync: 500`) or in parallel while continuing other independent work (checking server/test status, reading small target lines, or preparing non-overlapping edits).
   - Once `ask_router.py` completes: if its result is complete and usable, use it; if it fails, times out, or is incomplete, complete that work yourself without delay.
3. **Verify & Tag:** Always verify any file paths, line numbers, and code returned by `ai-router` with `read_file` before editing or reporting, and tag every verified call with `--mark-last RIGHT` or `--mark-last WRONG`.

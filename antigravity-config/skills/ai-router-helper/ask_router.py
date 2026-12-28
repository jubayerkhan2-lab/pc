#!/usr/bin/env python3
"""Helper script to query the local ai-router OpenAI-compatible endpoint."""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime

DEFAULT_URL = os.environ.get("AI_ROUTER_URL", "http://localhost:4100/v1/chat/completions")
DEFAULT_MODEL = os.environ.get("AI_ROUTER_MODEL", "auto-cloud")
DEFAULT_API_KEY = os.environ.get("AI_ROUTER_API_KEY", "local-router")
DEFAULT_TIMEOUT = 90
DEFAULT_LOG_MD = os.environ.get("AI_ROUTER_LOG_MD", r"F:\docker\ai-router-helper\router_log.md")
DEFAULT_LOG_JSONL = os.environ.get("AI_ROUTER_LOG_JSONL", r"F:\docker\ai-router-helper\router_history.jsonl")
DEFAULT_CONFIG_JSON = os.environ.get("AI_ROUTER_CONFIG", r"F:\docker\ai-router-helper\router_config.json")

LOG_HEADER = (
    "# AI Router Live Log\n\n"
    "> Antigravity থেকে `ai-router`-এ পাঠানো প্রতিটি প্রম্পট এবং প্রাপ্ত উত্তর এখানে সর্বশেষটি সবার উপরে দেখা যাবে।\n\n"
    "---\n\n"
)


def load_router_config(config_path: str) -> dict:
    if not config_path or not os.path.isfile(config_path):
        return {}
    try:
        with open(config_path, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def read_numbered_file(path: str, max_lines: int) -> str:
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        lines = f.readlines()
    truncated = len(lines) > max_lines
    selected = lines[:max_lines]
    numbered = "".join(f"L{idx}: {line}" for idx, line in enumerate(selected, start=1))
    if truncated:
        numbered += f"\n... [truncated after {max_lines} of {len(lines)} lines]"
    return f"=== FILE: {path} ===\n{numbered}\n"


def log_exchange(
    log_md_path: str,
    log_jsonl_path: str,
    *,
    timestamp: str,
    model: str,
    resolved_model: str = "",
    url: str,
    prompt: str,
    files: list[str],
    status: str,
    duration_s: float,
    response_text: str,
    prompt_chars: int | None = None,
    prompt_tokens: int | None = None,
    completion_tokens: int | None = None,
    total_tokens: int | None = None,
    verdict: str = "unverified",
) -> None:
    actual_model = resolved_model or model
    model_display = f"{model} -> {actual_model}" if actual_model != model else model
    tok_label = (
        f"In: {prompt_tokens}, Out: {completion_tokens}, Total: {total_tokens}"
        if total_tokens is not None
        else f"~{max(1, round((prompt_chars or len(prompt)) / 4))}->{max(1, round(len(response_text) / 4))} est"
    )

    if log_md_path:
        os.makedirs(os.path.dirname(log_md_path), exist_ok=True)
        existing_body = ""
        if os.path.isfile(log_md_path):
            with open(log_md_path, "r", encoding="utf-8", errors="replace") as f:
                raw = f.read()
            if "---\n\n" in raw:
                existing_body = raw.split("---\n\n", 1)[1]
            else:
                existing_body = raw

        files_label = ", ".join(f"`{p}`" for p in files) if files else "None"
        entry = (
            f"## [{timestamp}] {status} | `{model_display}` ({duration_s:.1f}s | {tok_label})\n"
            f"- **Files:** {files_label} | **Verdict:** `{verdict}`\n"
            f"- **Prompt:**\n\n```text\n{prompt}\n```\n\n"
            f"- **Response:**\n\n{response_text}\n\n"
            f"---\n\n"
        )
        with open(log_md_path, "w", encoding="utf-8") as f:
            f.write(LOG_HEADER + entry + existing_body)

    if log_jsonl_path:
        os.makedirs(os.path.dirname(log_jsonl_path), exist_ok=True)
        record = {
            "timestamp": timestamp,
            "model": model,
            "resolved_model": actual_model,
            "url": url,
            "files": files,
            "prompt": prompt,
            "status": status,
            "duration_s": round(duration_s, 2),
            "prompt_chars": prompt_chars if prompt_chars is not None else len(prompt),
            "response_chars": len(response_text),
            "prompt_tokens": prompt_tokens,
            "completion_tokens": completion_tokens,
            "total_tokens": total_tokens,
            "verdict": verdict,
            "response": response_text,
        }
        with open(log_jsonl_path, "a", encoding="utf-8") as f:
            f.write(json.dumps(record, ensure_ascii=False) + "\n")


def mark_last_verdict(log_jsonl_path: str, verdict: str) -> bool:
    if not log_jsonl_path or not os.path.isfile(log_jsonl_path):
        return False
    with open(log_jsonl_path, "r", encoding="utf-8", errors="replace") as f:
        lines = [line.strip() for line in f if line.strip()]
    if not lines:
        return False
    last = json.loads(lines[-1])
    last["verdict"] = verdict
    lines[-1] = json.dumps(last, ensure_ascii=False)
    with open(log_jsonl_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    return True


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")

    cfg = load_router_config(DEFAULT_CONFIG_JSON)
    cfg_model = str(cfg.get("model") or DEFAULT_MODEL)
    cfg_url = str(cfg.get("url") or DEFAULT_URL)
    cfg_timeout = int(cfg.get("timeout") or DEFAULT_TIMEOUT)

    parser = argparse.ArgumentParser(description="Query local ai-router to offload heavy reading/audits.")
    parser.add_argument("--prompt", "-p", help="Task or question for ai-router")
    parser.add_argument("--file", "-f", action="append", default=[], help="File path(s) to include with line numbers")
    parser.add_argument("--model", "-m", default=cfg_model, help=f"Model ID (default: {cfg_model})")
    parser.add_argument("--url", default=cfg_url, help=f"Endpoint URL (default: {cfg_url})")
    parser.add_argument("--max-lines", type=int, default=800, help="Max lines per file (default: 800)")
    parser.add_argument("--timeout", type=int, default=cfg_timeout, help=f"HTTP timeout in seconds (default: {cfg_timeout})")
    parser.add_argument("--log-md", default=DEFAULT_LOG_MD, help="Markdown live log path")
    parser.add_argument("--log-jsonl", default=DEFAULT_LOG_JSONL, help="JSONL history log path")
    parser.add_argument("--no-log", action="store_true", help="Disable writing logs")
    parser.add_argument("--mark-last", choices=["RIGHT", "WRONG"], help="Tag the latest log entry as RIGHT or WRONG")
    args = parser.parse_args()

    if args.mark_last:
        ok = mark_last_verdict(args.log_jsonl, args.mark_last)
        if not ok:
            print("[ai-router-helper] No log entry found to mark.", file=sys.stderr)
            return 1
        print(f"[ai-router-helper] Marked latest entry as {args.mark_last}.")
        return 0

    if not args.prompt:
        parser.error("--prompt/-p is required unless --mark-last is used.")

    file_blocks = []
    for path in args.file:
        if not os.path.isfile(path):
            print(f"[ai-router-helper] File not found: {path}", file=sys.stderr)
            return 2
        file_blocks.append(read_numbered_file(path, args.max_lines))

    user_content = args.prompt
    if file_blocks:
        user_content += "\n\n" + "\n".join(file_blocks)

    payload = {
        "model": args.model,
        "messages": [
            {
                "role": "system",
                "content": (
                    "You are a concise code-auditor assistant. Cite exact file paths and L<number> "
                    "line numbers from the provided files. Do not invent unprinted code or lines."
                ),
            },
            {"role": "user", "content": user_content},
        ],
        "temperature": 0.2,
    }

    req = urllib.request.Request(
        args.url,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {DEFAULT_API_KEY}",
        },
        method="POST",
    )

    started = time.monotonic()
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    status = "OK"
    output_text = ""
    resolved_model = args.model
    prompt_tokens = None
    completion_tokens = None
    total_tokens = None
    exit_code = 0

    try:
        with urllib.request.urlopen(req, timeout=args.timeout) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        output_text = data["choices"][0]["message"]["content"].strip()
        resolved_model = str(data.get("model") or args.model)
        usage = data.get("usage") if isinstance(data.get("usage"), dict) else {}
        if isinstance(usage.get("prompt_tokens"), int):
            prompt_tokens = usage["prompt_tokens"]
        if isinstance(usage.get("completion_tokens"), int):
            completion_tokens = usage["completion_tokens"]
        if isinstance(usage.get("total_tokens"), int):
            total_tokens = usage["total_tokens"]
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        status = f"HTTP_{e.code}"
        output_text = f"[ai-router-helper] HTTP {e.code}: {body[:500]}"
        exit_code = 1
    except Exception as e:
        status = "ERROR"
        output_text = f"[ai-router-helper] Request failed: {e}"
        exit_code = 1

    duration_s = time.monotonic() - started

    if not args.no_log:
        try:
            log_exchange(
                args.log_md,
                args.log_jsonl,
                timestamp=timestamp,
                model=args.model,
                resolved_model=resolved_model,
                url=args.url,
                prompt=args.prompt,
                files=args.file,
                status=status,
                duration_s=duration_s,
                response_text=output_text,
                prompt_chars=len(user_content),
                prompt_tokens=prompt_tokens,
                completion_tokens=completion_tokens,
                total_tokens=total_tokens,
            )
        except Exception as log_err:
            print(f"[ai-router-helper] Warning: failed to write log: {log_err}", file=sys.stderr)

    if exit_code == 0:
        print(output_text)
    else:
        print(output_text, file=sys.stderr)
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())

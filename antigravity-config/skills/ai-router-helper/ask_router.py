#!/usr/bin/env python3
"""Helper script to query the local ai-router OpenAI-compatible endpoint."""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid
from datetime import datetime

DEFAULT_URL = os.environ.get("AI_ROUTER_URL", "http://localhost:4100/v1/chat/completions")
DEFAULT_MODEL = os.environ.get("AI_ROUTER_MODEL", "")
DEFAULT_MODE = os.environ.get("AI_ROUTER_MODE", "fast")
DEFAULT_API_KEY = os.environ.get("AI_ROUTER_API_KEY", "local-router")
DEFAULT_TIMEOUT = 90
DEFAULT_LOG_MD = os.environ.get("AI_ROUTER_LOG_MD", r"F:\docker\ai-router-helper\router_log.md")
DEFAULT_LOG_JSONL = os.environ.get("AI_ROUTER_LOG_JSONL", r"F:\docker\ai-router-helper\router_history.jsonl")
DEFAULT_CONFIG_JSON = os.environ.get("AI_ROUTER_CONFIG", r"F:\docker\ai-router-helper\router_config.json")
DEFAULT_PERF_JSON = os.environ.get("AI_ROUTER_PERF_JSON", r"F:\docker\ai-router-helper\model_performance.json")

MODE_MODELS: dict[str, list[str]] = {
    "fast": [
        "openai/gpt-oss-20b",
        "qwen/qwen3.8-27b",
        "openai/gpt-oss-120b",
        "gemini-3.5-flash-lite",
        "gemini-3.1-flash-lite",
        "gemini-flash-lite-latest",
        "gemini-3.1-flash-lite-preview",
        "gemini-3-flash-preview",
        "gemini-3.5-flash",
        "gemini-3.6-flash",
        "gemini-3.7-flash",
        "gemini-3.8-flash",
        "gemini-flash-latest",
        "auto/chat:free",
        "auto/coding:free",
        "google/gemma-4-26b-a4b-it:free",
        "google/gemma-4-31b-it:free",
        "liquid/lfm-3-1.7b:free",
        "z-ai/glm-5.3:free",
        "nvidia/nemotron-3.5-lightning:free",
        "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free",
        "prime-intellect/intellect-4:free",
        "scaledown/toolcall:free",
        "recursive/flint-v1.1:free",
        "particle-ai/particle-1:free",
        "nvidia/nemotron-3.5-super-vl:free",
        "nvidia/nemotron-3-ultra-550b-a55b:free",
        "auto/reasoning:free",
        "openrouter/free",
        "gemini-4-hydrogen",
        "gemini-4-helium",
        "gemini-3.1-pro-preview",
        "gemini-3.1-pro-preview-customtools",
        "gemini-pro-latest",
        "llama3.2:1b",
        "auto-cloud",
        "auto-free",
    ],
    "cheap": [
        "auto/coding:free",
        "auto/chat:free",
        "auto/reasoning:free",
        "llama3.2:1b",
        "liquid/lfm-3-1.7b:free",
        "google/gemma-4-26b-a4b-it:free",
        "google/gemma-4-31b-it:free",
        "openai/gpt-oss-20b",
        "qwen/qwen3.8-27b",
        "openai/gpt-oss-120b",
        "z-ai/glm-5.3:free",
        "nvidia/nemotron-3.5-lightning:free",
        "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free",
        "prime-intellect/intellect-4:free",
        "scaledown/toolcall:free",
        "recursive/flint-v1.1:free",
        "particle-ai/particle-1:free",
        "nvidia/nemotron-3.5-super-vl:free",
        "nvidia/nemotron-3-ultra-550b-a55b:free",
        "openrouter/free",
        "gemini-3.1-flash-lite",
        "gemini-3.5-flash-lite",
        "gemini-flash-lite-latest",
        "gemini-3.1-flash-lite-preview",
        "gemini-3-flash-preview",
        "gemini-flash-latest",
        "gemini-4-hydrogen",
        "gemini-4-helium",
        "gemini-3.6-flash",
        "gemini-3.7-flash",
        "gemini-3.8-flash",
        "gemini-3.5-flash",
        "gemini-3.1-pro-preview",
        "gemini-3.1-pro-preview-customtools",
        "gemini-pro-latest",
        "auto-free",
        "auto-cloud",
    ],
    "quality": [
        "gemini-3.1-pro-preview",
        "gemini-3.1-pro-preview-customtools",
        "gemini-pro-latest",
        "gemini-4-hydrogen",
        "gemini-4-helium",
        "nvidia/nemotron-3-ultra-550b-a55b:free",
        "openai/gpt-oss-120b",
        "z-ai/glm-5.3:free",
        "gemini-3.5-flash",
        "gemini-3.6-flash",
        "gemini-3.7-flash",
        "gemini-3.8-flash",
        "gemini-3-flash-preview",
        "gemini-flash-latest",
        "auto/reasoning:free",
        "auto/coding:free",
        "qwen/qwen3.8-27b",
        "google/gemma-4-31b-it:free",
        "google/gemma-4-26b-a4b-it:free",
        "nvidia/nemotron-3.5-super-vl:free",
        "nvidia/nemotron-3.5-lightning:free",
        "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free",
        "prime-intellect/intellect-4:free",
        "scaledown/toolcall:free",
        "recursive/flint-v1.1:free",
        "particle-ai/particle-1:free",
        "openai/gpt-oss-20b",
        "gemini-3.5-flash-lite",
        "gemini-3.1-flash-lite",
        "gemini-flash-lite-latest",
        "gemini-3.1-flash-lite-preview",
        "auto/chat:free",
        "openrouter/free",
        "liquid/lfm-3-1.7b:free",
        "llama3.2:1b",
        "auto-cloud",
        "auto-free",
    ],
}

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


def resolve_candidates(mode: str | None, explicit_model: str | None, cfg: dict) -> list[str]:
    if explicit_model:
        return [explicit_model]
    chosen_mode = (mode or str(cfg.get("mode") or DEFAULT_MODE)).strip().lower()
    base = list(MODE_MODELS[chosen_mode]) if chosen_mode in MODE_MODELS else []
    if not base:
        cfg_model = str(cfg.get("model") or DEFAULT_MODEL).strip()
        return [cfg_model] if cfg_model else list(MODE_MODELS["fast"])
    avail = cfg.get("available_models")
    if isinstance(avail, list) and avail:
        avail_set = set(str(x) for x in avail)
        ordered = [m for m in base if m in avail_set]
        extras = [str(m) for m in avail if str(m) not in ordered]
        return ordered + extras
    return base


def read_numbered_file(path: str, max_lines: int) -> str:
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        lines = f.readlines()
    truncated = len(lines) > max_lines
    selected = lines[:max_lines]
    numbered = "".join(f"L{idx}: {line}" for idx, line in enumerate(selected, start=1))
    if truncated:
        numbered += f"\n... [truncated after {max_lines} of {len(lines)} lines]"
    return f"=== FILE: {path} ===\n{numbered}\n"


def upsert_jsonl_record(log_jsonl_path: str, run_id: str, record: dict) -> None:
    if not log_jsonl_path:
        return
    os.makedirs(os.path.dirname(log_jsonl_path), exist_ok=True)
    lines: list[str] = []
    if os.path.isfile(log_jsonl_path):
        with open(log_jsonl_path, "r", encoding="utf-8", errors="replace") as f:
            lines = [line.strip() for line in f if line.strip()]
    encoded = json.dumps(record, ensure_ascii=False)
    replaced = False
    if run_id:
        for idx in range(len(lines) - 1, -1, -1):
            try:
                obj = json.loads(lines[idx])
                if obj.get("run_id") == run_id:
                    lines[idx] = encoded
                    replaced = True
                    break
            except Exception:
                continue
    if not replaced:
        lines.append(encoded)
    with open(log_jsonl_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


def log_exchange(
    log_md_path: str,
    log_jsonl_path: str,
    *,
    run_id: str = "",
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
    task: str = "",
    write_md: bool = True,
) -> None:
    actual_model = resolved_model or model
    model_display = f"{model} -> {actual_model}" if actual_model != model else model
    tok_label = (
        f"In: {prompt_tokens}, Out: {completion_tokens}, Total: {total_tokens}"
        if total_tokens is not None
        else f"~{max(1, round((prompt_chars or len(prompt)) / 4))}->{max(1, round(len(response_text) / 4))} est"
    )

    if write_md and log_md_path:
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
        record = {
            "run_id": run_id,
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
            "task": task,
            "response": response_text,
        }
        upsert_jsonl_record(log_jsonl_path, run_id, record)


def _load_perf_data(perf_path: str) -> dict:
    if not perf_path or not os.path.isfile(perf_path):
        return {"days": {}}
    try:
        with open(perf_path, "r", encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict) and isinstance(data.get("days"), dict):
            return data
    except Exception:
        pass
    return {"days": {}}


def _save_perf_data(perf_path: str, data: dict) -> None:
    if not perf_path:
        return
    os.makedirs(os.path.dirname(perf_path), exist_ok=True)
    with open(perf_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)


def record_model_performance(
    perf_path: str,
    *,
    day: str,
    model_id: str,
    ok: bool,
    duration_s: float,
    tokens: int,
) -> None:
    if not perf_path or not model_id:
        return
    data = _load_perf_data(perf_path)
    day_bucket = data["days"].setdefault(day, {})
    entry = day_bucket.setdefault(
        model_id,
        {"calls": 0, "ok": 0, "err": 0, "right": 0, "wrong": 0, "duration_s": 0.0, "tokens": 0},
    )
    entry["calls"] = int(entry.get("calls", 0)) + 1
    if ok:
        entry["ok"] = int(entry.get("ok", 0)) + 1
    else:
        entry["err"] = int(entry.get("err", 0)) + 1
    entry["duration_s"] = round(float(entry.get("duration_s", 0.0)) + max(0.0, duration_s), 2)
    entry["tokens"] = int(entry.get("tokens", 0)) + max(0, int(tokens))
    _save_perf_data(perf_path, data)


def update_perf_verdict(perf_path: str, day: str, model_id: str, old_verdict: str, new_verdict: str) -> None:
    if not perf_path or not model_id or old_verdict == new_verdict:
        return
    data = _load_perf_data(perf_path)
    day_bucket = data["days"].setdefault(day, {})
    entry = day_bucket.setdefault(
        model_id,
        {"calls": 0, "ok": 0, "err": 0, "right": 0, "wrong": 0, "duration_s": 0.0, "tokens": 0},
    )
    if old_verdict == "RIGHT":
        entry["right"] = max(0, int(entry.get("right", 0)) - 1)
    elif old_verdict == "WRONG":
        entry["wrong"] = max(0, int(entry.get("wrong", 0)) - 1)
    if new_verdict == "RIGHT":
        entry["right"] = int(entry.get("right", 0)) + 1
    elif new_verdict == "WRONG":
        entry["wrong"] = int(entry.get("wrong", 0)) + 1
    _save_perf_data(perf_path, data)


def mark_last_verdict(log_jsonl_path: str, verdict: str, perf_path: str = "") -> bool:
    if not log_jsonl_path or not os.path.isfile(log_jsonl_path):
        return False
    with open(log_jsonl_path, "r", encoding="utf-8", errors="replace") as f:
        lines = [line.strip() for line in f if line.strip()]
    if not lines:
        return False
    target_idx = len(lines) - 1
    for idx in range(len(lines) - 1, -1, -1):
        try:
            if json.loads(lines[idx]).get("status") != "RUNNING":
                target_idx = idx
                break
        except Exception:
            continue
    last = json.loads(lines[target_idx])
    old_verdict = str(last.get("verdict") or "unverified")
    last["verdict"] = verdict
    lines[target_idx] = json.dumps(last, ensure_ascii=False)
    with open(log_jsonl_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    if perf_path:
        day = str(last.get("timestamp") or "")[:10] or datetime.now().strftime("%Y-%m-%d")
        model_id = str(last.get("resolved_model") or last.get("model") or "")
        update_perf_verdict(perf_path, day, model_id, old_verdict, verdict)
    return True


def _post_completion(url: str, model: str, user_content: str, timeout: int) -> dict:
    payload = {
        "model": model,
        "messages": [
            {
                "role": "system",
                "content": (
                    "You are a concise code-auditor assistant. Reply in concise English. "
                    "Cite exact file paths and L<number> line numbers from the provided files. "
                    "Do not invent unprinted code or lines."
                ),
            },
            {"role": "user", "content": user_content},
        ],
        "temperature": 0.2,
    }
    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {DEFAULT_API_KEY}",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")

    cfg = load_router_config(DEFAULT_CONFIG_JSON)
    cfg_url = str(cfg.get("url") or DEFAULT_URL)
    cfg_timeout = int(cfg.get("timeout") or DEFAULT_TIMEOUT)

    parser = argparse.ArgumentParser(description="Query local ai-router to offload heavy reading/audits.")
    parser.add_argument("--prompt", "-p", help="Task or question for ai-router")
    parser.add_argument("--task", "-t", default="", help="Short 2-4 word task label for the monitor")
    parser.add_argument("--file", "-f", action="append", default=[], help="File path(s) to include with line numbers")
    parser.add_argument(
        "--mode",
        choices=["fast", "cheap", "quality"],
        default=None,
        help="Routing mode loop: fast, cheap, or quality (default: fast)",
    )
    parser.add_argument("--model", "-m", default=None, help="Override with a specific model ID")
    parser.add_argument("--url", default=cfg_url, help=f"Endpoint URL (default: {cfg_url})")
    parser.add_argument("--max-lines", type=int, default=800, help="Max lines per file (default: 800)")
    parser.add_argument("--timeout", type=int, default=cfg_timeout, help=f"HTTP timeout per attempt in seconds (default: {cfg_timeout})")
    parser.add_argument("--log-md", default=DEFAULT_LOG_MD, help="Markdown live log path")
    parser.add_argument("--log-jsonl", default=DEFAULT_LOG_JSONL, help="JSONL history log path")
    parser.add_argument("--no-log", action="store_true", help="Disable writing logs")
    parser.add_argument("--mark-last", choices=["RIGHT", "WRONG"], help="Tag the latest log entry as RIGHT or WRONG")
    args = parser.parse_args()

    if args.mark_last:
        ok = mark_last_verdict(args.log_jsonl, args.mark_last, DEFAULT_PERF_JSON)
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

    candidates = resolve_candidates(args.mode, args.model, cfg)
    chosen_mode = (args.mode or str(cfg.get("mode") or DEFAULT_MODE)).strip().lower()
    if not args.model and chosen_mode in ("fast", "cheap", "quality"):
        candidates = [f"auto-{chosen_mode}"] + [c for c in candidates if c != f"auto-{chosen_mode}"]
    mode_label = f"mode:{chosen_mode}" if not args.model else args.model

    started = time.monotonic()
    timestamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    run_id = uuid.uuid4().hex[:12]
    task_label = args.task.strip() if args.task else " ".join(args.prompt.strip().split()[:4])
    status = "OK"
    output_text = ""
    resolved_model = candidates[-1]
    prompt_tokens = None
    completion_tokens = None
    total_tokens = None
    exit_code = 1
    errors: list[str] = []

    if not args.no_log:
        try:
            log_exchange(
                args.log_md,
                args.log_jsonl,
                run_id=run_id,
                timestamp=timestamp,
                model=mode_label,
                resolved_model=candidates[0],
                url=args.url,
                prompt=args.prompt,
                files=args.file,
                status="RUNNING",
                duration_s=0.0,
                response_text="Running via ai-router...",
                prompt_chars=len(user_content),
                task=task_label,
                write_md=False,
            )
        except Exception:
            pass

    for candidate in candidates:
        try:
            data = _post_completion(args.url, candidate, user_content, args.timeout)
            content = str(data["choices"][0]["message"]["content"] or "").strip()
            if not content:
                errors.append(f"{candidate}(empty)")
                continue
            output_text = content
            resolved_model = str(data.get("model") or candidate)
            usage = data.get("usage") if isinstance(data.get("usage"), dict) else {}
            if isinstance(usage.get("prompt_tokens"), int):
                prompt_tokens = usage["prompt_tokens"]
            if isinstance(usage.get("completion_tokens"), int):
                completion_tokens = usage["completion_tokens"]
            if isinstance(usage.get("total_tokens"), int):
                total_tokens = usage["total_tokens"]
            status = "OK"
            exit_code = 0
            break
        except urllib.error.HTTPError as e:
            body = e.read().decode("utf-8", errors="replace")
            status = f"HTTP_{e.code}"
            errors.append(f"{candidate}(HTTP_{e.code}: {body[:120]})")
        except Exception as e:
            status = "ERROR"
            errors.append(f"{candidate}({e})")

    if exit_code != 0:
        output_text = f"[ai-router-helper] All candidates failed ({mode_label}): " + " | ".join(errors)

    duration_s = time.monotonic() - started

    if not args.no_log:
        try:
            log_exchange(
                args.log_md,
                args.log_jsonl,
                run_id=run_id,
                timestamp=timestamp,
                model=mode_label,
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
                task=task_label,
                write_md=True,
            )
            tok_total = total_tokens if total_tokens is not None else max(1, round((len(user_content) + len(output_text)) / 4))
            record_model_performance(
                DEFAULT_PERF_JSON,
                day=timestamp[:10],
                model_id=resolved_model,
                ok=(status == "OK"),
                duration_s=duration_s,
                tokens=tok_total,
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

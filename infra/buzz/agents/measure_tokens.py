#!/usr/bin/env python3
"""Token usage of Claude and Codex sessions in a home directory, for a time window.

Usage: measure_tokens.py --home DIR --since ISO [--until ISO]
  e.g. sudo -u projc-runner python3 -I measure_tokens.py --home /var/lib/projc-runner \
         --since 2026-10-13T08:40:00Z --until 2026-10-13T10:30:00Z

Reads only the usage counters of the session transcripts (Claude Code: ~/.claude/projects/**/*.jsonl,
Codex: ~/codex-*/sessions/** and ~/.codex/sessions/**); it never prints message content. Claude
streams the same message several times, so entries are de-duplicated by message id. Codex
records cumulative totals, so the window is the difference between the last total before the window
and the last total inside it. Counts are tokens, not money or subscription percent.
"""
import argparse
import json
import sys
from collections.abc import Iterator
from datetime import datetime, timezone
from pathlib import Path


def parse_ts(value: str) -> datetime:
    return datetime.fromisoformat(value.replace("Z", "+00:00")).astimezone(timezone.utc)


def entries(path: Path) -> Iterator[dict]:
    with path.open(errors="replace") as handle:
        for line in handle:
            try:
                yield json.loads(line)
            except ValueError:
                continue


def claude_usage(path: Path, since: datetime, until: datetime) -> tuple[dict, set]:
    totals = {"messages": 0, "input": 0, "cache_write": 0, "cache_read": 0, "output": 0}
    models, seen = set(), set()
    for entry in entries(path):
        message = entry.get("message") or {}
        usage = message.get("usage")
        stamp = entry.get("timestamp")
        if not usage or not stamp or not (since <= parse_ts(stamp) <= until):
            continue
        key = message.get("id") or entry.get("uuid")
        if key in seen:
            continue
        seen.add(key)
        totals["messages"] += 1
        totals["input"] += usage.get("input_tokens", 0)
        totals["cache_write"] += usage.get("cache_creation_input_tokens", 0)
        totals["cache_read"] += usage.get("cache_read_input_tokens", 0)
        totals["output"] += usage.get("output_tokens", 0)
        if message.get("model"):
            models.add(message["model"])
    return totals, models


def codex_usage(path: Path, since: datetime, until: datetime) -> dict | None:
    before, inside = {}, {}
    for entry in entries(path):
        payload = entry.get("payload") or {}
        info = payload.get("info")
        stamp = entry.get("timestamp")
        if payload.get("type") != "token_count" or not info or not stamp:
            continue
        total = info.get("total_token_usage") or {}
        when = parse_ts(stamp)
        if when < since:
            before = total
        elif when <= until:
            inside = total
    if not inside:
        return None
    keys = ("input_tokens", "cached_input_tokens", "output_tokens", "reasoning_output_tokens", "total_tokens")
    return {k: inside.get(k, 0) - before.get(k, 0) for k in keys}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--home", required=True)
    parser.add_argument("--since", required=True)
    parser.add_argument("--until", default="2100-01-01T00:00:00Z")
    args = parser.parse_args()
    home, since, until = Path(args.home), parse_ts(args.since), parse_ts(args.until)

    print("== Claude (per transcript)")
    grand = {"messages": 0, "input": 0, "cache_write": 0, "cache_read": 0, "output": 0}
    for path in sorted(home.glob(".claude/projects/**/*.jsonl")):
        totals, models = claude_usage(path, since, until)
        if not totals["messages"]:
            continue
        for key in grand:
            grand[key] += totals[key]
        print(f"{path.parent.name[-40:]}/{path.stem[:8]}  models={','.join(sorted(models))}  "
              + "  ".join(f"{k}={v:,}" for k, v in totals.items()))
    print("TOTAL Claude  " + "  ".join(f"{k}={v:,}" for k, v in grand.items()))

    print("== Codex (per session)")
    codex_total = 0
    paths = list(home.glob("codex-*/sessions/**/*.jsonl")) + list(home.glob(".codex/sessions/**/*.jsonl"))
    for path in sorted(paths):
        totals = codex_usage(path, since, until)
        if not totals:
            continue
        codex_total += totals["total_tokens"]
        source = path.relative_to(home).parts[0]
        print(f"{source}/{path.stem[-12:]}  " + "  ".join(f"{k}={v:,}" for k, v in totals.items()))
    print(f"TOTAL Codex  total_tokens={codex_total:,}")

    return 0


if __name__ == "__main__":
    sys.exit(main())

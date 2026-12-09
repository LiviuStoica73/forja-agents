#!/usr/bin/env python3
"""Handover gate: refuses to hand a Buzz task over unless its Buzz thread proves the workflow was followed.

Called by import_lab.sh <project> <task> after the Lab branches are fetched. It reads the task thread
(the thread of the Orchestrator's `PLAN <task>` message) and checks, from the signed messages:
  1. the latest plan (a message whose first line is `PLAN <task> | review: audit[, security]`) is followed by
     an approval (a message whose first line starts with "Approved", or a word in GATE_APPROVAL_WORDS, not as a question), signed by an
     approver key (GATE_APPROVERS in project.env; default: the Owner only);
  2. no delivered commit is older than the first approval (work started after the plan was approved);
  3. every reviewer the plan names has, as its latest sign-off covering each head, a passing
     `VERDICT <task> <40-hex sha> <verdict>` line signed by its own key. A sign-off covers a head when its
     SHA is the head, is followed only by commits inside docs/ai-tasks/<task>/, or contains the head and is
     itself part of what is imported from that repo.
The Owner's key never reaches the agents' runner, so an agent cannot forge the approval. The reviewers'
keys live on the shared project runner, and commit times are set by the agents: the gate catches skipped,
stale or out-of-order steps, not a hostile agent.

Exit: 0 gate passed, 1 gate blocked, 2 the thread could not be read or the input is invalid.
The summary goes to stdout (it is pasted into the hand-over prompt).
"""
import argparse
import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass, field
from datetime import datetime, timezone

CLOCK_SKEW_SECS = 120
THREAD_LIMIT = 1000
DEFAULT_APPROVAL_WORDS = ["approved"]
PASSING = {
    "audit": {"SAFE TO MERGE", "SAFE WITH FOLLOW-UPS"},
    "security": {"NO FINDINGS", "FINDINGS"},
}
VERDICTS = ["SAFE TO MERGE", "SAFE WITH FOLLOW-UPS", "DO NOT MERGE", "NOT VERIFIABLE",
            "NO FINDINGS", "FINDINGS", "BLOCKING"]
MARKUP = "`*_>#- \t"
LEADING_TAG_RE = re.compile(r"^\s*\[[^\]\n]*\]\s*")
LEADING_MENTION_RE = re.compile(r"^@\S+\s*")


@dataclass
class Head:
    repo: str
    role: str
    path: str
    ref: str


@dataclass
class Result:
    ok: bool = True
    reasons: list = field(default_factory=list)
    lines: list = field(default_factory=list)

    def block(self, reason):
        self.ok = False
        self.reasons.append(reason)


@dataclass
class Scope:
    task: str
    base: str
    also_base: list
    imported: dict  # repo path -> head SHAs imported from it


def utc(ts):
    return datetime.fromtimestamp(ts, timezone.utc).strftime("%Y-%m-%d %H:%M UTC")


def load_ids(path):
    ids = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            key, sep, value = line.strip().partition("=")
            if sep and re.fullmatch(r"[A-Z_]+", key):
                ids[key] = value.strip().strip('"')
    return ids


def pub_of(ids, role):
    value = ids.get(f"{role.upper()}_PUB", "")
    return value if re.fullmatch(r"[0-9a-f]{64}", value) else None


def clean_line(line):
    """A message line without the session tag, leading @mentions and markdown wrapping."""
    line = LEADING_TAG_RE.sub("", line, count=1).strip(MARKUP)
    while LEADING_MENTION_RE.match(line):
        line = LEADING_MENTION_RE.sub("", line, count=1).strip(MARKUP)
    return line


def first_line(content):
    return next((c for c in map(clean_line, content.splitlines()) if c), "")


def plan_line(content, task):
    match = re.match(rf"PLAN\s+{re.escape(task)}(?=[\s|]|$)(.*)$", first_line(content))
    return match.group(1) if match else None


def is_approval(content, words):
    pattern = "|".join(map(re.escape, words))
    return re.match(rf"(?:{pattern})(?![\w?])", first_line(content), re.IGNORECASE) is not None


def verdict_lines(content, task):
    pattern = re.compile(rf"VERDICT\s+{re.escape(task)}\s+([0-9a-f]{{40}})\s+(.+)$")
    for line in content.splitlines():
        match = pattern.match(clean_line(line))
        if not match:
            continue
        upper = " ".join(match.group(2).upper().split()).rstrip(".;:`*")
        name = next((v for v in VERDICTS if upper == v or upper.startswith((v + " ", v + ","))), None)
        yield match.group(1), name or upper


def review_roles(rest):
    """(roles, error) from the plan line's `review:` list: audit always, plus security."""
    match = re.search(r"review:([^|]*)", (rest or "").lower().replace("`", ""))
    roles = [r for r in re.split(r"[\s,]+", match.group(1)) if r] if match else []
    unknown = [r for r in roles if r not in PASSING]
    if unknown or "audit" not in roles:
        return None, f"the plan's `review:` list must be `audit` or `audit, security` (found: {roles or 'nothing'})"
    return list(dict.fromkeys(roles)), None


def check_plan(task, messages, ids, approvers, words, result):
    """Returns (review roles, first approval time) or (None, None) when the plan gate fails."""
    orch = pub_of(ids, "orch")
    approver_keys = {pub_of(ids, a) for a in approvers} - {None}
    if not approver_keys:
        result.block(f"no approver with a key in ids: {', '.join(approvers)}")
        return None, None
    plans = [m for m in messages if m["pubkey"] == orch and plan_line(m["content"], task) is not None]
    if not plans:
        result.block(f"no `PLAN {task}` message from the Orchestrator in the thread")
        return None, None
    approvals = [m for m in messages if m["pubkey"] in approver_keys and is_approval(m["content"], words)]
    first_plan, latest = plans[0], plans[-1]
    current = [a for a in approvals if a["created_at"] >= latest["created_at"]]
    if not current:
        result.block(f"no approval of the current plan ({latest['id'][:8]}, {utc(latest['created_at'])})")
        return None, None
    roles, error = review_roles(plan_line(latest["content"], task))
    if error:
        result.block(error)
        return None, None
    first = next(a for a in approvals if a["created_at"] >= first_plan["created_at"])
    result.lines.append(f"- Plan {latest['id'][:8]} ({utc(latest['created_at'])}), review: {', '.join(roles)}")
    result.lines.append(f"- Approval {current[0]['id'][:8]} ({utc(current[0]['created_at'])}); "
                        f"first approval {utc(first['created_at'])}")
    return roles, first["created_at"]


def git(path, *args):
    return subprocess.run(["git", "-C", path, *args], capture_output=True, text=True)


def is_ancestor(path, older, newer):
    return git(path, "merge-base", "--is-ancestor", older, newer).returncode == 0


def coverage(head, sha, head_sha, scope):
    """How a sign-off on `sha` covers the head, or None."""
    if sha == head_sha:
        return "exact"
    if git(head.path, "cat-file", "-e", f"{sha}^{{commit}}").returncode != 0:
        return None
    if is_ancestor(head.path, head_sha, sha):
        imported = scope.imported.get(head.path, [])
        return f"contained in {sha[:12]}" if any(is_ancestor(head.path, sha, h) for h in imported) else None
    if not is_ancestor(head.path, sha, head_sha):
        return None
    out = git(head.path, "diff", "--name-only", "--no-renames", "-z", sha, head_sha).stdout
    changed = [p for p in out.split("\0") if p]
    prefix = f"docs/ai-tasks/{scope.task}/"
    if changed and all(p.startswith(prefix) for p in changed):
        return f"{sha[:12]} + only {prefix}"
    return None


def first_commit_time(head, scope):
    bases = [b for b in scope.also_base if git(head.path, "cat-file", "-e", f"{b}^{{commit}}").returncode == 0]
    times = git(head.path, "log", "--format=%ct", head.ref, "--not", scope.base, *bases).stdout.split()
    return min(map(int, times)) if times else None


def check_head(head, scope, signoffs, approved_at, result):
    head_sha = git(head.path, "rev-parse", head.ref).stdout.strip()
    label = f"{head.repo}/{head.role} {head_sha[:12]}"
    started = first_commit_time(head, scope)
    if started is not None and started < approved_at - CLOCK_SKEW_SECS:
        result.block(f"{label}: commit from {utc(started)}, before the approval ({utc(approved_at)})")
    notes = []
    for role, entries in signoffs.items():
        covering = [(s, how) for s in entries if (how := coverage(head, s["sha"], head_sha, scope))]
        if not covering:
            result.block(f"{label}: no `VERDICT {scope.task} <sha>` from {role} on this SHA")
            continue
        latest, how = max(covering, key=lambda item: item[0]["created_at"])
        if latest["verdict"] not in PASSING[role]:
            result.block(f"{label}: {role} {latest['verdict']} ({how})")
            continue
        notes.append(f"{role} {latest['verdict']} ({how})")
    result.lines.append(f"- {label}: " + ("; ".join(notes) if notes else "no valid sign-off"))


def evaluate(task, messages, ids, approvers, base, heads, approval_words=None, also_base=None):
    result = Result()
    messages = sorted((m for m in messages if channel_of(m) in (None, ids.get("CH"))),
                      key=lambda m: m["created_at"])
    words = approval_words or DEFAULT_APPROVAL_WORDS
    roles, approved_at = check_plan(task, messages, ids, approvers, words, result)
    if roles is None:
        return result
    signoffs = {}
    for role in roles:
        key = pub_of(ids, role)
        if key is None:
            result.block(f"review role {role} has no key in ids")
            continue
        signoffs[role] = [{"sha": sha, "verdict": verdict, "created_at": m["created_at"]}
                          for m in messages if m["pubkey"] == key for sha, verdict in verdict_lines(m["content"], task)]
    imported = {}
    for head in heads:
        imported.setdefault(head.path, []).append(git(head.path, "rev-parse", head.ref).stdout.strip())
    scope = Scope(task, base, list(also_base or []), imported)
    for head in heads:
        check_head(head, scope, signoffs, approved_at, result)
    return result


def channel_of(message):
    return next((t[1] for t in message.get("tags", []) if len(t) > 1 and t[0] == "h"), None)


def read_json(cmd):
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    if out.returncode != 0:
        raise RuntimeError(f"{' '.join(cmd[1:3])} failed: {out.stderr.strip()[:300]}")
    return json.loads(out.stdout)


def fetch_thread(reader, ids, task):
    channel, orch = ids.get("CH"), pub_of(ids, "orch")
    if not channel or not orch:
        raise RuntimeError("ids has no CH or ORCH_PUB")
    found = read_json([reader, "messages", "search", "--query", f"PLAN {task}", "--author", orch, "--limit", "50"])
    plans = [m for m in found if channel_of(m) == channel and plan_line(m["content"], task) is not None]
    if not plans:
        return []
    anchor = max(plans, key=lambda m: m["created_at"])
    return read_json([reader, "messages", "thread", "--channel", channel, "--event", anchor["id"],
                      "--limit", str(THREAD_LIMIT)])


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--task", required=True)
    ap.add_argument("--ids", required=True, help="KEY=VALUE file with CH and <ROLE>_PUB")
    ap.add_argument("--base-branch", required=True)
    ap.add_argument("--also-base", action="append", default=[], help="SHA whose history is not the task's work")
    ap.add_argument("--approvers", default="owner", help="roles whose approval counts (space-separated)")
    ap.add_argument("--approval-words", default=" ".join(DEFAULT_APPROVAL_WORDS))
    ap.add_argument("--reader", default=os.path.expanduser("~/bin/buzz-claude"), help="read-only Buzz CLI")
    ap.add_argument("--thread-json", help="read the thread from this file instead of Buzz")
    ap.add_argument("--head", nargs=4, action="append", required=True, metavar=("REPO", "ROLE", "PATH", "REF"))
    args = ap.parse_args(argv)
    try:
        ids = load_ids(args.ids)
        if args.thread_json:
            with open(args.thread_json, encoding="utf-8") as fh:
                messages = json.load(fh)
        else:
            messages = fetch_thread(args.reader, ids, args.task)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print(f"handover gate: cannot read the task thread: {exc}", file=sys.stderr)
        return 2
    result = evaluate(args.task, messages, ids, args.approvers.split(), args.base_branch,
                      [Head(*h) for h in args.head], args.approval_words.split(), args.also_base)
    print(f"Handover gate: {'PASSED' if result.ok else 'BLOCKED'}")
    print("\n".join(result.lines + [f"- BLOCKED: {r}" for r in result.reasons]))
    return 0 if result.ok else 1


if __name__ == "__main__":
    sys.exit(main())

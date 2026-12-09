"""Tests for handover_gate.py. Run: python3 -m pytest infra/buzz/agents/test_handover_gate.py"""
import json
import subprocess
import sys
from pathlib import Path

import pytest

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import handover_gate as gate  # noqa: E402

TASK = "PA-090"
CH = "11111111-2222-3333-4444-555555555555"
KEYS = {name: (str(i) * 64)[:64] for i, name in enumerate(["owner", "orch", "dev", "audit", "security", "claude"], 1)}
T0 = 1_800_000_000  # plan time; everything else is relative to it


def ids_map():
    ids = {f"{k.upper()}_PUB": v for k, v in KEYS.items()}
    ids["CH"] = CH
    return ids


def msg(author, ts, content, mid=None):
    return {"id": mid or f"{author}{ts}".ljust(64, "0")[:64], "pubkey": KEYS[author],
            "created_at": T0 + ts, "content": content, "tags": [["h", CH]]}


def git(repo, *args, ts=None):
    env = None
    if ts is not None:
        stamp = f"@{T0 + ts} +0000"
        env = {"GIT_COMMITTER_DATE": stamp, "GIT_AUTHOR_DATE": stamp, "PATH": "/usr/bin:/bin", "HOME": str(repo)}
    out = subprocess.run(["git", "-C", str(repo), *args], check=True, capture_output=True, text=True, env=env)
    return out.stdout.strip()


def commit(repo, path, ts):
    f = repo / path
    f.parent.mkdir(parents=True, exist_ok=True)
    f.write_text(f"{path} {ts}\n")
    git(repo, "add", path)
    git(repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", path, ts=ts)
    return git(repo, "rev-parse", "HEAD")


@pytest.fixture
def repo(tmp_path):
    r = tmp_path / "repo"
    r.mkdir()
    git(r, "init", "-q", "-b", "main")
    commit(r, "base.txt", -1000)
    git(r, "checkout", "-q", "-b", "buzz/dev")
    return r


def plan(ts=0, review="audit"):
    return msg("orch", ts, f"PLAN {TASK} | review: {review}\nObjective: ...\nMode: FAST")


def verdict(role, sha, text, ts):
    return msg(role, ts, f"@Orchestrator review done.\nVERDICT {TASK} {sha} {text}\nReport: outbox/...")


def run(repo, messages, approvers=("owner",)):
    heads = [gate.Head("repo", "dev", str(repo), "buzz/dev")]
    return gate.evaluate(TASK, messages, ids_map(), list(approvers), "main", heads)


def test_passes_with_approved_plan_and_verdict_on_exact_head(repo):
    head = commit(repo, "src/a.py", 100)
    result = run(repo, [plan(), msg("owner", 60, "Approved"), verdict("audit", head, "SAFE TO MERGE", 200)])
    assert result.ok, result.reasons


def test_fails_without_any_plan(repo):
    head = commit(repo, "src/a.py", 100)
    result = run(repo, [msg("owner", 60, "Approved"), verdict("audit", head, "SAFE TO MERGE", 200)])
    assert not result.ok
    assert any("PLAN" in r for r in result.reasons)


def test_fails_without_approval(repo):
    head = commit(repo, "src/a.py", 100)
    result = run(repo, [plan(), verdict("audit", head, "SAFE TO MERGE", 200)])
    assert not result.ok
    assert any("approval" in r for r in result.reasons)


def test_approval_must_follow_the_latest_plan(repo):
    head = commit(repo, "src/a.py", 100)
    messages = [plan(), msg("owner", 60, "Approved"), plan(ts=90), verdict("audit", head, "SAFE TO MERGE", 200)]
    result = run(repo, messages)
    assert not result.ok


def test_approval_from_a_non_approver_is_ignored(repo):
    head = commit(repo, "src/a.py", 100)
    result = run(repo, [plan(), msg("orch", 60, "Approved"), verdict("audit", head, "SAFE TO MERGE", 200)])
    assert not result.ok


def test_approval_with_tag_and_mentions_is_recognised(repo):
    head = commit(repo, "src/a.py", 100)
    approval = msg("owner", 60, "[ProjA] @Orchestrator @Developer Approved, go ahead.")
    result = run(repo, [plan(), approval, verdict("audit", head, "SAFE TO MERGE", 200)])
    assert result.ok, result.reasons


def test_negated_or_embedded_approval_is_not_an_approval(repo):
    head = commit(repo, "src/a.py", 100)
    for text in ("Unapproved yet", "Not approved", "Read it; approved later"):
        result = run(repo, [plan(), msg("owner", 60, text), verdict("audit", head, "SAFE TO MERGE", 200)])
        assert not result.ok, text


def test_delegated_approver_from_ids(repo):
    head = commit(repo, "src/a.py", 100)
    messages = [plan(), msg("claude", 60, "[ProjA] Approved"), verdict("audit", head, "SAFE TO MERGE", 200)]
    assert not run(repo, messages).ok
    assert run(repo, messages, approvers=("owner", "claude")).ok


def test_fails_when_work_started_before_approval(repo):
    commit(repo, "src/early.py", 10)
    head = commit(repo, "src/a.py", 100)
    result = run(repo, [plan(), msg("owner", 600, "Approved"), verdict("audit", head, "SAFE TO MERGE", 700)])
    assert not result.ok
    assert any("before the approval" in r for r in result.reasons)


def test_revised_plan_keeps_work_done_under_the_first_approval(repo):
    commit(repo, "src/a.py", 100)
    head = commit(repo, "src/b.py", 400)
    messages = [plan(), msg("owner", 60, "Approved"), plan(ts=300), msg("owner", 350, "Approved"),
                verdict("audit", head, "SAFE TO MERGE", 500)]
    assert run(repo, messages).ok


def test_fails_when_code_changed_after_the_reviewed_sha(repo):
    reviewed = commit(repo, "src/a.py", 100)
    commit(repo, "src/b.py", 300)
    result = run(repo, [plan(), msg("owner", 60, "Approved"), verdict("audit", reviewed, "SAFE TO MERGE", 200)])
    assert not result.ok


def test_passes_when_only_the_task_dossier_changed_after_review(repo):
    reviewed = commit(repo, "src/a.py", 100)
    commit(repo, f"docs/ai-tasks/{TASK}/HANDOFF.md", 300)
    result = run(repo, [plan(), msg("owner", 60, "Approved"), verdict("audit", reviewed, "SAFE WITH FOLLOW-UPS", 200)])
    assert result.ok, result.reasons


def test_fails_when_other_docs_changed_after_review(repo):
    reviewed = commit(repo, "src/a.py", 100)
    commit(repo, "docs/ai-tasks/OTHER-1/HANDOFF.md", 300)
    result = run(repo, [plan(), msg("owner", 60, "Approved"), verdict("audit", reviewed, "SAFE TO MERGE", 200)])
    assert not result.ok


def test_latest_verdict_on_the_head_wins(repo):
    head = commit(repo, "src/a.py", 100)
    messages = [plan(), msg("owner", 60, "Approved"), verdict("audit", head, "SAFE TO MERGE", 200),
                verdict("audit", head, "DO NOT MERGE", 300)]
    result = run(repo, messages)
    assert not result.ok
    assert any("DO NOT MERGE" in r for r in result.reasons)


def test_verdict_signed_by_another_role_does_not_count(repo):
    head = commit(repo, "src/a.py", 100)
    result = run(repo, [plan(), msg("owner", 60, "Approved"), verdict("dev", head, "SAFE TO MERGE", 200)])
    assert not result.ok


def test_short_sha_is_not_a_sign_off(repo):
    head = commit(repo, "src/a.py", 100)
    result = run(repo, [plan(), msg("owner", 60, "Approved"), verdict("audit", head[:12], "SAFE TO MERGE", 200)])
    assert not result.ok


@pytest.mark.parametrize("sec_verdict,ok", [("NO FINDINGS", True), ("FINDINGS — 2 MEDIUM", True),
                                            ("BLOCKING", False), (None, False)])
def test_security_required_when_the_plan_lists_it(repo, sec_verdict, ok):
    head = commit(repo, "src/a.py", 100)
    messages = [plan(review="audit, security"), msg("owner", 60, "Approved"),
                verdict("audit", head, "SAFE TO MERGE", 200)]
    if sec_verdict:
        messages.append(verdict("security", head, sec_verdict, 210))
    assert run(repo, messages).ok is ok


def test_unknown_reviewer_in_plan_fails(repo):
    head = commit(repo, "src/a.py", 100)
    messages = [plan(review="audit, qa"), msg("owner", 60, "Approved"), verdict("audit", head, "SAFE TO MERGE", 200)]
    assert not run(repo, messages).ok


def test_head_contained_in_reviewed_sha_passes(repo):
    ux_head = commit(repo, "ui/a.dart", 100)
    reviewed = commit(repo, "src/a.py", 200)
    git(repo, "branch", "-q", "buzz/ux", ux_head)
    heads = [gate.Head("repo", "dev", str(repo), "buzz/dev"), gate.Head("repo", "ux", str(repo), "buzz/ux")]
    messages = [plan(), msg("owner", 60, "Approved"), verdict("audit", reviewed, "SAFE TO MERGE", 300)]
    result = gate.evaluate(TASK, messages, ids_map(), ["owner"], "main", heads)
    assert result.ok, result.reasons


@pytest.mark.parametrize("review", ["", "dev", "security", "audit and security", "audit, qa"])
def test_review_list_must_name_known_reviewers_including_audit(repo, review):
    head = commit(repo, "src/a.py", 100)
    messages = [plan(review=review), msg("owner", 60, "Approved"), verdict("audit", head, "SAFE TO MERGE", 200)]
    assert not run(repo, messages).ok, review


def test_review_list_is_case_and_backtick_tolerant(repo):
    head = commit(repo, "src/a.py", 100)
    messages = [msg("orch", 0, f"`PLAN {TASK} | review: Audit, `security``"), msg("owner", 60, "Approved"),
                verdict("audit", head, "SAFE TO MERGE", 200), verdict("security", head, "NO FINDINGS", 210)]
    assert run(repo, messages).ok


def test_markdown_wrapped_lines_are_recognised(repo):
    head = commit(repo, "src/a.py", 100)
    messages = [msg("orch", 0, f"`PLAN {TASK} | review: audit`"), msg("owner", 60, "**Approved**"),
                msg("audit", 200, f"Done.\n- `VERDICT {TASK} {head} SAFE TO MERGE`")]
    assert run(repo, messages).ok


def test_approval_is_read_only_from_the_first_line_and_not_as_a_question(repo):
    head = commit(repo, "src/a.py", 100)
    for text in ("Not yet.\nApproved? Let us talk.", "Approved? Still thinking."):
        result = run(repo, [plan(), msg("owner", 60, text), verdict("audit", head, "SAFE TO MERGE", 200)])
        assert not result.ok, text


def test_plan_quoted_inside_a_status_message_is_not_a_new_plan(repo):
    head = commit(repo, "src/a.py", 100)
    quote = msg("orch", 120, f"📋 Status {TASK}\nPLAN {TASK} | review: audit — in progress")
    messages = [plan(), msg("owner", 60, "Approved"), quote, verdict("audit", head, "SAFE TO MERGE", 200)]
    assert run(repo, messages).ok


def test_custom_approval_words(repo):
    head = commit(repo, "src/a.py", 100)
    messages = [plan(), msg("owner", 60, "Genehmigt"), verdict("audit", head, "SAFE TO MERGE", 200)]
    heads = [gate.Head("repo", "dev", str(repo), "buzz/dev")]
    assert not gate.evaluate(TASK, messages, ids_map(), ["owner"], "main", heads).ok
    assert gate.evaluate(TASK, messages, ids_map(), ["owner"], "main", heads, approval_words=["genehmigt"]).ok


def test_renaming_code_into_the_dossier_after_review_is_blocked(repo):
    commit(repo, "src/auth.py", 50)
    reviewed = commit(repo, "src/a.py", 100)
    (repo / f"docs/ai-tasks/{TASK}").mkdir(parents=True)
    git(repo, "mv", "src/auth.py", f"docs/ai-tasks/{TASK}/auth.py")
    git(repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "mv", ts=300)
    result = run(repo, [plan(), msg("owner", 40, "Approved"), verdict("audit", reviewed, "SAFE TO MERGE", 200)])
    assert not result.ok


def test_dossier_file_with_spaces_and_diacritics_is_allowed(repo):
    reviewed = commit(repo, "src/a.py", 100)
    commit(repo, f"docs/ai-tasks/{TASK}/handover notes ü.md", 300)
    result = run(repo, [plan(), msg("owner", 60, "Approved"), verdict("audit", reviewed, "SAFE TO MERGE", 200)])
    assert result.ok, result.reasons


def test_head_reset_behind_the_reviewed_fix_is_blocked(repo):
    old_head = commit(repo, "src/a.py", 100)
    reviewed_fix = commit(repo, "src/fix.py", 200)
    git(repo, "branch", "-q", "-f", "buzz/old", old_head)
    heads = [gate.Head("repo", "dev", str(repo), "buzz/old")]
    messages = [plan(), msg("owner", 60, "Approved"), verdict("audit", reviewed_fix, "SAFE TO MERGE", 300)]
    assert not gate.evaluate(TASK, messages, ids_map(), ["owner"], "main", heads).ok


def test_old_commits_from_the_labs_base_are_not_counted_as_work(repo):
    git(repo, "checkout", "-q", "main")
    upstream = commit(repo, "upstream.txt", -500)
    git(repo, "checkout", "-q", "buzz/dev")
    git(repo, "merge", "-q", "--ff-only", "main")
    git(repo, "branch", "-q", "-f", "main", f"{upstream}~1")
    head = commit(repo, "src/a.py", 100)
    messages = [plan(), msg("owner", 60, "Approved"), verdict("audit", head, "SAFE TO MERGE", 200)]
    heads = [gate.Head("repo", "dev", str(repo), "buzz/dev")]
    assert not gate.evaluate(TASK, messages, ids_map(), ["owner"], "main", heads).ok
    assert gate.evaluate(TASK, messages, ids_map(), ["owner"], "main", heads, also_base=[upstream]).ok


def test_fetch_thread_anchors_on_latest_plan_in_the_project_channel(tmp_path):
    other = dict(plan(ts=500), tags=[["h", "99999999-2222-3333-4444-555555555555"]], id="b" * 64)
    found = [dict(plan(ts=0), id="a" * 64), dict(plan(ts=100), id="c" * 64), other]
    log = tmp_path / "calls.log"
    reader = tmp_path / "reader"
    reader.write_text(
        "#!/usr/bin/env python3\nimport json, sys\n"
        f"open({str(log)!r}, 'a').write(' '.join(sys.argv[1:]) + '\\n')\n"
        f"print(json.dumps({found!r} if sys.argv[2] == 'search' else [{{'thread': True}}]))\n")
    reader.chmod(0o755)
    assert gate.fetch_thread(str(reader), ids_map(), TASK) == [{"thread": True}]
    calls = log.read_text().splitlines()
    assert calls[0].startswith(f"messages search --query PLAN {TASK} --author {KEYS['orch']}")
    assert f"--channel {CH} --event {'c' * 64}" in calls[1]


def test_cli_reads_thread_json_and_exits_nonzero_on_failure(repo, tmp_path):
    head = commit(repo, "src/a.py", 100)
    ids = tmp_path / "ids"
    ids.write_text("".join(f"{k}={v}\n" for k, v in ids_map().items()))
    thread = tmp_path / "thread.json"
    base_args = [sys.executable, "-I", str(HERE / "handover_gate.py"), "--task", TASK, "--ids", str(ids),
                 "--base-branch", "main", "--thread-json", str(thread), "--head", "repo", "dev", str(repo), "buzz/dev"]
    thread.write_text(json.dumps([plan(), msg("owner", 60, "Approved"), verdict("audit", head, "SAFE TO MERGE", 200)]))
    ok = subprocess.run(base_args, capture_output=True, text=True)
    assert ok.returncode == 0, ok.stderr
    assert "PASSED" in ok.stdout
    thread.write_text(json.dumps([plan(), verdict("audit", head, "SAFE TO MERGE", 200)]))
    bad = subprocess.run(base_args, capture_output=True, text=True)
    assert bad.returncode == 1
    assert "BLOCKED" in bad.stdout

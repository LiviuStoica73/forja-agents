#!/usr/bin/env bash
# End-to-end test of the handover gate in import_lab.sh, on a throwaway project (no Buzz, no /srv/agents).
# Usage: infra/buzz/agents/test_import_lab_gate.sh
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
passed=0 failed=0
pass() { echo "ok   - $1"; passed=$((passed + 1)); }
fail() { echo "FAIL - $1"; failed=$((failed + 1)); }

g() { git -c user.name=t -c user.email=t@t "$@"; }
task=DEMO-1
owner=$(printf '1%.0s' {1..64}); orch=$(printf '2%.0s' {1..64}); audit=$(printf '4%.0s' {1..64})
ch=11111111-2222-3333-4444-555555555555

# Project layout: owner's repo, bare mirror, the Dev Lab with one commit after the approval.
mkdir -p "$work/base/repos" "$work/base/worktrees" "$work/base/outbox"
g init -q -b main "$work/src"; echo base >"$work/src/a.txt"; g -C "$work/src" add a.txt; g -C "$work/src" commit -qm base
g clone -q --bare "$work/src" "$work/base/repos/demo.git"
g clone -q "$work/base/repos/demo.git" "$work/base/worktrees/lab-dev"
g -C "$work/base/worktrees/lab-dev" checkout -q -b agents/demo-lab-dev
echo change >"$work/base/worktrees/lab-dev/b.txt"
g -C "$work/base/worktrees/lab-dev" add b.txt; g -C "$work/base/worktrees/lab-dev" commit -qm change
head="$(git -C "$work/base/worktrees/lab-dev" rev-parse HEAD)"
now="$(date +%s)"
printf 'BASE_BRANCH=main\nROLES="orch dev audit"\nREPO_SRC_DEMO=%s\n' "$work/src" >"$work/base/project.env"
printf 'CH=%s\nOWNER_PUB=%s\nORCH_PUB=%s\nAUDIT_PUB=%s\n' "$ch" "$owner" "$orch" "$audit" >"$work/ids"

thread() {  # $1 = verdict text of the Auditor
  python3 -I - "$1" >"$work/thread.json" <<EOF
import json, sys
def m(i, who, dt, text): return {"id": str(i) * 64, "pubkey": who, "created_at": $now + dt, "content": text, "tags": [["h", "$ch"]]}
print(json.dumps([m(1, "$orch", -600, "PLAN $task | review: audit"), m(2, "$owner", -500, "Approved"),
                  m(3, "$audit", 10, "VERDICT $task $head " + sys.argv[1])]))
EOF
}
cat >"$work/reader" <<EOF
#!/usr/bin/env bash
if [[ "\$2" == search ]]; then python3 -I -c 'import json; print(json.dumps(json.load(open("$work/thread.json"))[:1]))'
else cat "$work/thread.json"; fi
EOF
chmod +x "$work/reader"

run_import() {
  BASE="$work/base" IDS_FILE="$work/ids" BUZZ_READER="$work/reader" HANDOVER_ROOT="$work/handover" \
    ROLES_DIR="$here/../roles" bash "$here/import_lab.sh" demo "$task" "$@"
}

thread "SAFE TO MERGE"
if out="$(run_import 2>"$work/err")" && grep -q "Handover gate: PASSED" <<<"$out" \
   && git -C "$work/src" rev-parse -q --verify "refs/heads/buzz/$task/dev" >/dev/null; then
  pass "approved plan + passing verdict: hand-over printed, branch kept"
else
  fail "approved plan + passing verdict"; cat "$work/err"
fi

thread "DO NOT MERGE"
status=0; run_import >/dev/null 2>"$work/err" || status=$?
if [[ "$status" == 3 ]] && grep -q "DO NOT MERGE" "$work/err" \
   && ! git -C "$work/src" rev-parse -q --verify "refs/heads/buzz/$task/dev" >/dev/null; then
  pass "blocking verdict: exit 3, branch removed"
else
  fail "blocking verdict (exit $status)"; cat "$work/err"
fi

status=0; out="$(run_import --skip-gate "Buzz offline" 2>"$work/err")" || status=$?
if [[ "$status" == 0 ]] && grep -q "SKIPPED by the Owner (--skip-gate): Buzz offline" <<<"$out"; then
  pass "--skip-gate: hand-over printed with the reason"
else
  fail "--skip-gate (exit $status)"; cat "$work/err"
fi

echo "$passed passed, $failed failed"
((failed == 0))

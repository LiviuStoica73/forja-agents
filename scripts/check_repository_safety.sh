#!/usr/bin/env bash
# Forja must never carry client project data or agent identities/secrets.
set -euo pipefail

tracked_forbidden="$(
  git ls-files |
    grep -Ei '(^|/)[^/]*_Projects(/|$)|(^|/)secrets/|\.(nsec|keypair|pem|key|p12|pfx|pdf|zip|xls|xlsx)$|(^|/)\.env$' ||
    true
)"

if [[ -n "$tracked_forbidden" ]]; then
  echo "ERROR: repository contains project data or secrets:" >&2
  echo "$tracked_forbidden" >&2
  exit 1
fi

if git grep -nIE 'nsec1[02-9ac-hj-np-z]{20,}|sk-ant-[A-Za-z0-9_-]{20,}|ghp_[A-Za-z0-9]{30,}|BEGIN [A-Z ]*PRIVATE KEY' -- . ':!scripts/check_repository_safety.sh' >/dev/null; then
  echo "ERROR: a secret-looking value is tracked:" >&2
  git grep -nlIE 'nsec1[02-9ac-hj-np-z]{20,}|sk-ant-[A-Za-z0-9_-]{20,}|ghp_[A-Za-z0-9]{30,}|BEGIN [A-Z ]*PRIVATE KEY' -- . ':!scripts/check_repository_safety.sh' >&2
  exit 1
fi

echo "Repository safety check passed."

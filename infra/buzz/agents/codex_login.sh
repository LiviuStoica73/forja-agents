#!/usr/bin/env bash
# Log one project role's Codex into a ChatGPT subscription (device code).
# Usage: sudo -u <project-runner> /opt/buzz-agents/codex_login.sh <orch|audit>
set -euo pipefail

role="${1:?usage: codex_login.sh <orch|audit>}"
[[ "$role" == "orch" || "$role" == "audit" ]] || { echo "role must be orch or audit" >&2; exit 2; }

runtime=/opt/buzz-agents
export HOME
HOME="$(getent passwd "$(id -un)" | cut -d: -f6)"
export CODEX_HOME="$HOME/codex-$role"
export PATH="$runtime/node/bin:$runtime/acp/node_modules/.bin:/usr/bin:/bin"

umask 077
mkdir -p "$CODEX_HOME"
# Codex reads project config from the working directory upward; never start
# from the caller's home.
cd "$CODEX_HOME"
exec codex login --device-auth

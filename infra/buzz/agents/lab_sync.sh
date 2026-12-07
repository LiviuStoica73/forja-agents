#!/usr/bin/env bash
# Shared by run_agent.sh (at agent start) and sync_labs.sh (periodic timer): bring a Lab up to date
# with its mirror. Sourced, not executed. Expects: BASE_BRANCH, and for sync_lab_dir the array `mirrors`.
#
# Rules (nothing the role did is ever lost):
#   - Lab already at origin/BASE_BRANCH                 -> nothing
#   - uncommitted changes in tracked files             -> left alone, reported
#   - Lab is behind and has no commits of its own      -> fast-forward
#   - every Lab commit already exists upstream         -> reset to origin/BASE_BRANCH (rebased/cherry-picked)
#   - otherwise (real unmerged work)                   -> left alone, reported

# The runner only reads mirrors; local transport ignores -c/GIT_CONFIG_* for upload-pack, so trust them globally.
trust_mirrors() {
  local mirror
  for mirror in "${mirrors[@]}"; do
    if ! git config --global --get-all safe.directory | grep -qxF "$mirror"; then
      git config --global --add safe.directory "$mirror"
    fi
  done
}

# 0 when the clone's HEAD differs from origin/BASE_BRANCH (after fetching the mirror), 1 otherwise.
clone_is_behind() {
  local dir="$1" target="origin/$BASE_BRANCH"
  git -C "$dir" fetch -q origin 2>/dev/null || return 1
  git -C "$dir" rev-parse -q --verify "$target" >/dev/null || return 1
  [[ "$(git -C "$dir" rev-parse HEAD)" != "$(git -C "$dir" rev-parse "$target")" ]]
}

# Warnings for a Lab that is left alone repeat on every run; with LABSYNC_STATE set (sync_labs.sh) each
# distinct message is printed once per clone until it changes.
note() {
  local dir="$1" msg="$2" state
  if [[ -n "${LABSYNC_STATE:-}" ]]; then
    mkdir -p "$LABSYNC_STATE"
    state="$LABSYNC_STATE/$(printf '%s' "$dir" | tr '/' '_')"
    [[ -f "$state" && "$(cat "$state")" == "$msg" ]] && return 0
    printf '%s' "$msg" >"$state"
  fi
  echo "$msg" >&2
}

sync_clone() {
  local dir="$1" target="origin/$BASE_BRANCH"
  git -C "$dir" fetch -q origin 2>/dev/null || { echo "[lab_sync] warning: cannot fetch mirror for $dir" >&2; return 0; }
  git -C "$dir" rev-parse -q --verify "$target" >/dev/null || return 0
  if [[ "$(git -C "$dir" rev-parse HEAD)" == "$(git -C "$dir" rev-parse "$target")" ]]; then
    [[ -n "${LABSYNC_STATE:-}" ]] && rm -f "$LABSYNC_STATE/$(printf '%s' "$dir" | tr '/' '_')"
    return 0
  fi
  if [[ -n "$(git -C "$dir" status --porcelain --untracked-files=no)" ]]; then
    note "$dir" "[lab_sync] lab $dir has uncommitted changes; not updated to $target"
  elif git -C "$dir" merge-base --is-ancestor HEAD "$target"; then
    git -C "$dir" merge -q --ff-only "$target" \
      && echo "[lab_sync] lab $dir updated to $(git -C "$dir" rev-parse --short HEAD)" >&2
  elif [[ -z "$(git -C "$dir" rev-list --merges "$target..HEAD")" ]] \
       && ! git -C "$dir" cherry "$target" HEAD | grep -q '^+'; then
    git -C "$dir" reset -q --hard "$target" \
      && echo "[lab_sync] lab $dir reset to $(git -C "$dir" rev-parse --short HEAD) (its commits are already in $target)" >&2
  else
    note "$dir" "[lab_sync] lab $dir has commits not in $target; not updated (the role must integrate $target)"
  fi
}

# Same rule as the clone step of run_agent.sh: one mirror = the Lab is the clone, several = one clone per repo.
# (Do not test for $lab/.git: Codex creates an empty .git placeholder in its workspace root.)
lab_clones() {
  local lab="$1" clone
  if [[ ${#mirrors[@]} -eq 1 ]]; then
    [[ -d "$lab/.git" ]] && echo "$lab"
  else
    for clone in "$lab"/*/; do
      [[ -d "${clone}.git" ]] && echo "${clone%/}"
    done
  fi
  return 0
}

sync_lab_dir() {
  local clone
  while IFS= read -r clone; do
    [[ -n "$clone" ]] && { sync_clone "$clone" || true; }
  done < <(lab_clones "$1")
}

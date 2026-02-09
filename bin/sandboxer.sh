#!/usr/bin/env bash
set -euo pipefail

# sandbox.sh
# Create a sandbox project folder under ~/Sites/sandbox, symlink AGENTS.md to AGENTS_BASELINE.md,
# write a minimal verify script, write a first agent prompt, and optionally start Matchlock.
#
# Usage:
#   ~/Sites/sandbox/bin/sandbox.sh <project-name> [--kind <kind>] [--scope <path>] [--no-run]
#
# Examples:
#   sandbox.sh my-experiment --no-run
#   sandbox.sh wp-intake-fix --kind wp --scope wp-content/mu-plugins/intake-fix
#   SANDBOX_ALLOW_HOSTS="api.openai.com registry.npmjs.org" sandbox.sh agent-test
#
# Optional env:
#   SANDBOX_ROOT=~/Sites/sandbox
#   SANDBOX_IMAGE=node:20-alpine
#   SANDBOX_ALLOW_HOSTS="api.openai.com registry.npmjs.org dl-cdn.alpinelinux.org"

SANDBOX_ROOT="${SANDBOX_ROOT:-${HOME}/Sites/sandbox}"
BASELINE="${SANDBOX_ROOT}/AGENTS_BASELINE.md"
SANDBOX_IMAGE="${SANDBOX_IMAGE:-node:20-alpine}"
SANDBOX_ALLOW_HOSTS="${SANDBOX_ALLOW_HOSTS:-api.openai.com registry.npmjs.org dl-cdn.alpinelinux.org}"

usage() {
  cat <<'USAGE'
Usage:
  sandbox.sh <project-name> [--kind <kind>] [--scope <path>] [--no-run]

Args:
  <project-name>            Name for sandbox project folder (slugged)

Options:
  --kind <kind>             Prefix folder with kind (default: exp)
  --scope <path>            Editable scope directory inside project (default: src)
  --no-run                  Do not launch matchlock (only scaffold)

Env:
  SANDBOX_ROOT              Sandbox root directory (default: ~/Sites/sandbox)
  SANDBOX_IMAGE             Matchlock image (default: node:20-alpine)
  SANDBOX_ALLOW_HOSTS       Space-separated hostname allowlist
USAGE
}

sanitize_name() {
  echo "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g'
}

ensure_baseline() {
  if [[ ! -f "$BASELINE" ]]; then
    echo "Missing baseline file: $BASELINE"
    echo "Create it first."
    exit 1
  fi
}

write_verify_script() {
  local project_dir="$1"
  local verify_path="$project_dir/scripts/verify.sh"

  mkdir -p "$project_dir/scripts"

  cat >"$verify_path" <<'VERIFY'
#!/usr/bin/env bash
set -euo pipefail

echo "No verification configured."
echo "Add stack-specific checks to scripts/verify.sh."
VERIFY

  chmod +x "$verify_path"
}

write_first_prompt() {
  local project_dir="$1"
  local scope_dir="$2"
  local prompt_path="$project_dir/FIRST_PROMPT.txt"

  cat >"$prompt_path" <<EOF
You are working in a sandbox. Follow AGENTS.md strictly.

Goal:
- Implement the requested change in this repository.

Hard constraints:
- Only modify files under: $scope_dir/
- Do not modify secrets, deployment/infra, backups, or anything outside scope.
- Ask before adding dependencies or running installs.

Workflow:
- Before large edits, outline a 5–10 bullet plan.
- After each change: run ./scripts/verify.sh
- Summarize the diff after each step.
- If verification fails, fix it before continuing.

First, ask me:
1) the exact intended behavior
2) acceptance criteria / edge cases
3) constraints on stack/tools
EOF
}

symlink_agents() {
  local project_dir="$1"
  local link_path="$project_dir/AGENTS.md"
  local rel_target="../AGENTS_BASELINE.md"

  if [[ -e "$link_path" && ! -L "$link_path" ]]; then
    echo "AGENTS.md exists and is not a symlink: $link_path"
    exit 1
  fi

  ln -snf "$rel_target" "$link_path"
}

maybe_copy_prompt_to_clipboard() {
  local project_dir="$1"
  if command -v pbcopy >/dev/null 2>&1; then
    pbcopy < "$project_dir/FIRST_PROMPT.txt"
    echo "Copied FIRST_PROMPT.txt to clipboard."
  fi
}

run_matchlock_shell() {
  local project_dir="$1"
  local args=()
  local h

  for h in $SANDBOX_ALLOW_HOSTS; do
    args+=("--allow-host" "$h")
  done

  cd "$project_dir"
  matchlock run --image "$SANDBOX_IMAGE" -it "${args[@]}" sh
}

main() {
  if [[ -z "${1:-}" || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
  fi

  ensure_baseline

  local raw_name="$1"
  shift

  local name
  name="$(sanitize_name "$raw_name")"

  local kind="exp"
  local scope_dir="src"
  local no_run="false"

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --kind) kind="$2"; shift 2 ;;
      --scope) scope_dir="$2"; shift 2 ;;
      --no-run) no_run="true"; shift ;;
      *) echo "Unknown arg: $1"; usage; exit 1 ;;
    esac
  done

  local project_dir="$SANDBOX_ROOT/${kind}-${name}"
  mkdir -p "$project_dir/$scope_dir"

  symlink_agents "$project_dir"
  write_verify_script "$project_dir"
  write_first_prompt "$project_dir" "$scope_dir"
  maybe_copy_prompt_to_clipboard "$project_dir"

  echo "Project ready: $project_dir"
  echo "Scope: $scope_dir/"
  echo "Matchlock image: $SANDBOX_IMAGE"
  echo "Allow hosts: $SANDBOX_ALLOW_HOSTS"

  if [[ "$no_run" == "false" ]]; then
    run_matchlock_shell "$project_dir"
  fi
}

main "$@"

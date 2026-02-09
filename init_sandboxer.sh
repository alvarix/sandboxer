#!/usr/bin/env bash
set -euo pipefail

# init_sandboxer.sh
# One-time initializer for ~/Sites/sandboxer.
# Creates:
# - AGENTS_BASELINE.md (if missing)
# - bin/sandboxer.sh (if missing)
# - bin/sandboxer-status.sh (if missing)
# - templates/ (placeholder)
# - .gitignore
#
# Then runs: bin/sandboxer-status.sh to print a status summary.

SANDBOXER_ROOT="${SANDBOXER_ROOT:-${HOME}/Sites/sandboxer}"
SANDBOXER_IMAGE="${SANDBOXER_IMAGE:-node:20-alpine}"
SANDBOXER_ALLOW_HOSTS="${SANDBOXER_ALLOW_HOSTS:-api.anthropic.com}"

ensure_dir() {
  local dir="$1"
  mkdir -p "$dir"
}

write_file_if_missing() {
  local path="$1"
  if [[ -e "$path" ]]; then
    echo "Exists: $path (skipped)"
    return 0
  fi
  cat >"$path"
  echo "Created: $path"
}

main() {
  ensure_dir "$SANDBOXER_ROOT"
  ensure_dir "$SANDBOXER_ROOT/bin"
  ensure_dir "$SANDBOXER_ROOT/templates"

  write_file_if_missing "$SANDBOXER_ROOT/.gitignore" <<'EOF'
.DS_Store
*.log
EOF

  # Baseline rules (only created if missing)
  write_file_if_missing "$SANDBOXER_ROOT/AGENTS_BASELINE.md" <<'EOF'
# AGENTS_BASELINE.md

## Scope
Allowed change locations (default; a project may narrow further):
- Project-local scope directory defined by the launcher (see FIRST_PROMPT.txt)

Disallowed (unless explicitly authorized in-project):
- Secrets and credentials: `.env*`, keychains, SSH keys, tokens, auth files
- Deployment/infra: CI, hosting configs, Dockerfiles, Terraform, etc.
- Databases, dumps, uploads, backups, caches
- `.git/`, `.github/` (unless explicitly allowed)

## Operating mode
- Sandbox work: fast iteration, reversible changes.
- Prefer minimal diffs and small steps.
- If uncertain, stop and ask one concrete question.

## LLM policy
- Default provider: Claude (Anthropic API).
- Do not switch providers/models unless the user explicitly approves.
- If you think another model/provider is better, propose it with:
  - why it’s needed
  - what changes in cost/quality
  - what new network hosts would need to be allowlisted

## Commands
Always allowed:
- `./scripts/verify.sh` (project-provided)

Ask first:
- adding dependencies (npm/composer/pip/brew/etc.)
- installs/updates
- commands that touch anything outside scope
- anything involving production, deployment, or databases

## Data handling
- Do not print secrets.
- Do not attempt to discover secrets.
- Do not access keychains/credential stores.
- Do not exfiltrate code or data outside of allowed hosts.

## Output expectations
- Start with a 5–10 bullet plan.
- After each change:
  - run `./scripts/verify.sh`
  - summarize the diff
  - stop on failure and fix before continuing
EOF

  # Launcher (only created if missing). Assumes you already renamed/updated your launcher elsewhere if needed.
  write_file_if_missing "$SANDBOXER_ROOT/bin/sandboxer.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail

# sandboxer.sh
# Placeholder created by init if missing.
# If you already maintain a customized sandboxer.sh, keep that file and ignore this.

echo "sandboxer.sh exists as a placeholder. Replace with your customized launcher if needed."
exit 0
EOF
  chmod +x "$SANDBOXER_ROOT/bin/sandboxer.sh"

  # Status script (only created if missing)
  write_file_if_missing "$SANDBOXER_ROOT/bin/sandboxer-status.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

SANDBOXER_ROOT="${SANDBOXER_ROOT:-${HOME}/Sites/sandboxer}"
STATUS_IMAGE="${STATUS_IMAGE:-alpine:latest}"
STATUS_NET_TEST="${STATUS_NET_TEST:-1}"

TEST_DIR="${SANDBOXER_ROOT}/_ml-test"
TEST_FILE="${TEST_DIR}/host.txt"

ok()   { printf "✅ %s\n" "$*"; }
warn() { printf "⚠️  %s\n" "$*"; }
fail() { printf "❌ %s\n" "$*"; exit 1; }
info() { printf "• %s\n" "$*"; }

section() {
  printf "\n%s\n" "$1"
  printf "%s\n" "----------------------------------------"
}

require_cmd() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || fail "Missing command: $cmd"
}

main() {
  section "Sandboxer status"

  info "SANDBOXER_ROOT: ${SANDBOXER_ROOT}"
  info "STATUS_IMAGE:   ${STATUS_IMAGE}"

  section "Host toolchain"

  require_cmd xcode-select
  local devdir
  devdir="$(xcode-select -p 2>/dev/null || true)"
  if [[ -z "${devdir}" ]]; then
    fail "xcode-select -p returned empty"
  fi

  info "Active developer dir: ${devdir}"
  if [[ "${devdir}" == "/Applications/Xcode.app/Contents/Developer" ]]; then
    ok "Full Xcode selected"
  else
    warn "Not using full Xcode (recommended). Current: ${devdir}"
    warn "Fix: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  fi

  section "Matchlock"

  require_cmd matchlock
  local ml_path
  ml_path="$(command -v matchlock)"
  info "matchlock: ${ml_path}"

  if matchlock --version >/dev/null 2>&1; then
    ok "matchlock --version"
  else
    fail "matchlock --version failed"
  fi

  section "VM boot test"

  if matchlock run --image "${STATUS_IMAGE}" -- cat /etc/os-release >/dev/null 2>&1; then
    ok "VM boots (${STATUS_IMAGE})"
  else
    fail "VM boot failed (${STATUS_IMAGE})"
  fi

  section "Workspace mount test"

  mkdir -p "${TEST_DIR}"
  printf "ok\n" > "${TEST_FILE}"

  if matchlock run --image "${STATUS_IMAGE}" -v "${TEST_DIR}":. -- sh -c 'test "$(pwd)" = "/workspace" && test -f host.txt && grep -q "^ok$" host.txt' >/dev/null 2>&1; then
    ok "Host mount visible at /workspace (host.txt readable)"
  else
    warn "Mount test failed; printing minimal VM state:"
    matchlock run --image "${STATUS_IMAGE}" -v "${TEST_DIR}":. -- sh -c 'pwd; ls -la; (ls -la /workspace || true)' || true
    fail "Workspace mount test failed"
  fi

  section "Network allowlist test (best-effort)"

  if [[ "${STATUS_NET_TEST}" != "1" ]]; then
    warn "Network test skipped (STATUS_NET_TEST=${STATUS_NET_TEST})"
    ok "Status complete"
    exit 0
  fi

  if ! matchlock run --image "${STATUS_IMAGE}" -v "${TEST_DIR}":. -- sh -c 'command -v wget >/dev/null 2>&1' >/dev/null 2>&1; then
    warn "wget not present in ${STATUS_IMAGE}; skipping network test"
    ok "Status complete"
    exit 0
  fi

  local blocked
  blocked="$(matchlock run --image "${STATUS_IMAGE}" -v "${TEST_DIR}":. -- sh -c 'wget -qO- https://example.com >/dev/null 2>&1 && echo allowed || echo blocked' 2>/dev/null || true)"
  if [[ "${blocked}" == "blocked" ]]; then
    ok "Network blocked by default"
  else
    warn "Expected blocked by default; got: ${blocked:-<empty>}"
  fi

  local allowed
  allowed="$(matchlock run --image "${STATUS_IMAGE}" --allow-host example.com -v "${TEST_DIR}":. -- sh -c 'wget -qO- https://example.com >/dev/null 2>&1 && echo allowed || echo blocked' 2>/dev/null || true)"
  if [[ "${allowed}" == "allowed" ]]; then
    ok "Network allowlist works (example.com)"
  else
    warn "Expected allowed with allowlist; got: ${allowed:-<empty>}"
  fi

  ok "Status complete"
}

main "$@"
EOF
  chmod +x "$SANDBOXER_ROOT/bin/sandboxer-status.sh"

  echo "Initialized: $SANDBOXER_ROOT"
  echo "Running status check..."
  "$SANDBOXER_ROOT/bin/sandboxer-status.sh"
}

main "$@"

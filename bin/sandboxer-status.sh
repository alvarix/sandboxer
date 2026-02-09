#!/usr/bin/env bash
set -euo pipefail

# sandboxer-status.sh
# Verifies host + Matchlock basics for sandboxer.
#
# What it checks:
# - Xcode developer directory points to full Xcode (recommended)
# - matchlock is installed and runnable
# - VM boots
# - host dir mounts into /workspace
# - network allowlist behavior (best-effort; skipped if wget missing)
#
# Usage:
#   ~/Sites/sandboxer/bin/sandboxer-status.sh
#
# Optional env:
#   SANDBOXER_ROOT=~/Sites/sandboxer
#   STATUS_IMAGE=alpine:latest
#   STATUS_NET_TEST=1 (default) | 0 to skip network test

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

  # Mount host test dir into /workspace via -v .:.
  if matchlock run --image "${STATUS_IMAGE}" -v "${TEST_DIR}":. -- sh -c 'test "$(pwd)" = "/workspace" && test -f host.txt && grep -q "^ok$" host.txt' >/dev/null 2>&1; then
    ok "Host mount visible at /workspace (host.txt readable)"
  else
    # Print minimal debug without dumping lots of VM output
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

  # Try to use wget if present; if not, skip (do not install packages here).
  if ! matchlock run --image "${STATUS_IMAGE}" -v "${TEST_DIR}":. -- sh -c 'command -v wget >/dev/null 2>&1' >/dev/null 2>&1; then
    warn "wget not present in ${STATUS_IMAGE}; skipping network test"
    ok "Status complete"
    exit 0
  fi

  # Blocked by default
  local blocked
  blocked="$(matchlock run --image "${STATUS_IMAGE}" -v "${TEST_DIR}":. -- sh -c 'wget -qO- https://example.com >/dev/null 2>&1 && echo allowed || echo blocked' 2>/dev/null || true)"
  if [[ "${blocked}" == "blocked" ]]; then
    ok "Network blocked by default"
  else
    warn "Expected blocked by default; got: ${blocked:-<empty>}"
  fi

  # Allowed when allowlisted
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
#!/usr/bin/env bash
set -euo pipefail

event=${1:?event is required}
before=${2:?base commit is required}
after=${3:?head commit is required}
zero=0000000000000000000000000000000000000000

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

[[ "$event" == push || "$event" == pull_request ]] || fail "Unsupported secret scanning event."
[[ "$before" =~ ^[0-9a-f]{40}$ && "$after" =~ ^[0-9a-f]{40}$ ]] || fail "Expected full Git commit IDs."
[[ "$(git rev-parse --is-shallow-repository)" == false ]] || fail "Secret scanning requires complete Git history."
git cat-file -e "${after}^{commit}" || fail "Secret scanning head commit is unavailable."

if [[ "$event" == push && "$before" == "$zero" ]]; then
  range=$after
else
  git cat-file -e "${before}^{commit}" || fail "Secret scanning base commit is unavailable."
  range="$before..$after"
fi

printf 'Scanning Git revisions %s\n' "$range"

# Gitleaks 8.30.1 can log a Git failure but exit successfully. Treat error output as a scan failure.
log=$(mktemp)
trap 'rm -f "$log"' EXIT
status=0
gitleaks git --redact=100 --no-banner --log-level error --exit-code 2 \
  --log-opts="--diff-merges=first-parent $range" 2>"$log" || status=$?
if [[ -s "$log" ]]; then
  cat "$log" >&2
  if [[ "$status" == 0 ]]; then
    fail "Gitleaks reported an error."
  fi
fi
if [[ "$status" == 2 ]]; then
  fail "Gitleaks found potential secrets in the scanned history."
fi
exit "$status"

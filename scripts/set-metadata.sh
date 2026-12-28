#!/usr/bin/env bash
# Applies GitHub repository topics for Wave review and prints the exact
# branch-protection `gh api` payload using the real CI check contexts.
#
# Usage:
#   gh auth login                     # as an org owner or repo admin
#   scripts/set-metadata.sh           # set topics + print protection payload
#   APPLY_PROTECTION=1 scripts/set-metadata.sh   # also apply branch protection
#   REPO=owner/name scripts/set-metadata.sh
#
# Topics are applied in place on every run. Branch protection is printed by
# default because it needs an admin-authenticated token; set
# APPLY_PROTECTION=1 to apply the payload shown.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

REPO="${REPO:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"
BRANCH="${BRANCH:-main}"
WORKFLOW="${WORKFLOW:-.github/workflows/ci.yml}"

TOPICS=(stellar soroban smart-contracts rust wasm orinex)

# These must match the `name:` fields of the jobs in .github/workflows/ci.yml.
# They are verified against the workflow below before any branch-protection
# payload is produced, so a renamed job cannot silently break required checks.
CHECKS=("rustfmt" "clippy" "cargo test" "wasm build")

if ! command -v gh >/dev/null 2>&1; then
  echo "error: gh CLI not found" >&2
  exit 1
fi
if ! gh auth status >/dev/null 2>&1; then
  echo "error: gh is not authenticated (run: gh auth login)" >&2
  exit 1
fi
if [ ! -f "$WORKFLOW" ]; then
  echo "error: workflow not found: ${WORKFLOW}" >&2
  exit 1
fi

for check in "${CHECKS[@]}"; do
  if ! grep -Eq "^[[:space:]]+name:[[:space:]]+${check}[[:space:]]*$" "$WORKFLOW"; then
    echo "error: CI check context '${check}' not found in ${WORKFLOW}" >&2
    exit 1
  fi
done

echo "repo: ${REPO}"

echo "→ topics"
topic_failed=0
names_json="$(printf '"%s",' "${TOPICS[@]}")"
names_json="[${names_json%,}]"
if ! gh api --method PUT "repos/${REPO}/topics" --input - >/dev/null <<JSON
{"names": ${names_json}}
JSON
then
  echo "warning: cannot set topics (needs a token with admin or maintain access)" >&2
  topic_failed=1
fi

checks_json="$(printf '"%s",' "${CHECKS[@]}")"
checks_json="[${checks_json%,}]"

payload="$(cat <<JSON
{
  "required_status_checks": {
    "strict": true,
    "contexts": ${checks_json}
  },
  "enforce_admins": false,
  "required_pull_request_reviews": {
    "dismiss_stale_reviews": true,
    "require_code_owner_reviews": false,
    "required_approving_review_count": 1
  },
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "required_conversation_resolution": true
}
JSON
)"

if [ "${APPLY_PROTECTION:-0}" = "1" ]; then
  echo "→ branch protection on ${BRANCH}"
  if ! printf '%s\n' "$payload" | gh api --method PUT \
    "repos/${REPO}/branches/${BRANCH}/protection" --input - >/dev/null; then
    echo "error: cannot apply branch protection (needs an admin-authenticated token)" >&2
    exit 1
  fi
else
  echo
  echo "Branch protection payload for ${BRANCH} (exact, using real CI check contexts):"
  echo
  echo "gh api --method PUT \"repos/${REPO}/branches/${BRANCH}/protection\" --input - <<'JSON'"
  printf '%s\n' "$payload"
  echo "JSON"
  echo
  echo "Re-run with APPLY_PROTECTION=1 to apply this payload now."
fi

if [ "$topic_failed" = "1" ]; then
  echo "error: topics were not applied; run with an admin-authenticated gh token" >&2
  exit 1
fi

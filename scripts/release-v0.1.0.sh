#!/usr/bin/env bash
# Verifies the testnet deployment manifest, creates the annotated tag v0.1.0,
# and publishes a GitHub release with the deployed addresses in the body.
#
# The release notes are built from deployments/testnet.json only. No contract
# ID or Wasm hash is invented here; the script refuses to continue when the
# manifest is incomplete or when the local Wasm artifact does not match the
# recorded hash.
#
# Usage:
#   make build                         # produce artifacts/primary.wasm
#   gh auth login                      # with repo write access
#   scripts/release-v0.1.0.sh
#
# Optional environment variables:
#   REPO       owner/name (default: current gh repo)
#   MANIFEST   deployment manifest (default: deployments/testnet.json)
#   WASM_FILE  local wasm artifact (default: artifacts/primary.wasm)
#
# Safe by design: refuses to move or overwrite an existing tag or release.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

TAG="v0.1.0"
TITLE="v0.1.0 — single-asset escrow (testnet)"
REPO="${REPO:-$(gh repo view --json nameWithOwner --jq .nameWithOwner)}"
MANIFEST="${MANIFEST:-deployments/testnet.json}"
WASM_FILE="${WASM_FILE:-artifacts/primary.wasm}"

if ! command -v gh >/dev/null 2>&1; then
  echo "error: gh CLI not found" >&2
  exit 1
fi
if ! gh auth status >/dev/null 2>&1; then
  echo "error: gh is not authenticated (run: gh auth login)" >&2
  exit 1
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "error: jq not found" >&2
  exit 1
fi
if [ ! -f "$MANIFEST" ]; then
  echo "error: deployment manifest not found: ${MANIFEST}" >&2
  exit 1
fi
if ! jq empty "$MANIFEST" >/dev/null 2>&1; then
  echo "error: deployment manifest is not valid JSON: ${MANIFEST}" >&2
  exit 1
fi

CONTRACT_ID="$(jq -r '.contract_id // empty' "$MANIFEST")"
WASM_SHA256="$(jq -r '.wasm_sha256 // empty' "$MANIFEST")"
ADMIN="$(jq -r '.admin // empty' "$MANIFEST")"
TOKEN="$(jq -r '.token // empty' "$MANIFEST")"
FEE_RECIPIENT="$(jq -r '.fee_recipient // empty' "$MANIFEST")"
FEE_BPS="$(jq -r '.fee_bps // empty' "$MANIFEST")"
RPC_URL="$(jq -r '.rpc_url // empty' "$MANIFEST")"
NETWORK="$(jq -r '.network // empty' "$MANIFEST")"
DEPLOYED_AT="$(jq -r '.deployed_at // empty' "$MANIFEST")"

fail() {
  echo "error: $*" >&2
  exit 1
}

# Soroban contract ids start with C; account addresses start with G.
# Both are 56-character base32 strings.
[[ "$CONTRACT_ID" =~ ^C[A-Z2-7]{55}$ ]] || fail "contract_id is not a real Soroban contract id: '${CONTRACT_ID}'"
[[ "$TOKEN" =~ ^C[A-Z2-7]{55}$ ]] || fail "token is not a real Soroban contract id: '${TOKEN}'"
[[ "$ADMIN" =~ ^G[A-Z2-7]{55}$ ]] || fail "admin is not a real Stellar account address: '${ADMIN}'"
[[ "$FEE_RECIPIENT" =~ ^G[A-Z2-7]{55}$ ]] || fail "fee_recipient is not a real Stellar account address: '${FEE_RECIPIENT}'"
[[ "$WASM_SHA256" =~ ^[0-9a-f]{64}$ ]] || fail "wasm_sha256 is not a 64-character lowercase hex hash: '${WASM_SHA256}'"
[ "$WASM_SHA256" != "0000000000000000000000000000000000000000000000000000000000000000" ] \
  || fail "wasm_sha256 is all zeros"
[[ "$FEE_BPS" =~ ^[0-9]+$ ]] || fail "fee_bps is not an integer: '${FEE_BPS}'"
[ "$FEE_BPS" -le 1000 ] || fail "fee_bps exceeds the contract cap of 1000: '${FEE_BPS}'"
[ "$NETWORK" = "testnet" ] || fail "manifest network is '${NETWORK}', expected testnet"
[ -n "$RPC_URL" ] || fail "rpc_url is empty"
[ -n "$DEPLOYED_AT" ] || fail "deployed_at is empty"

if [ ! -f "$WASM_FILE" ]; then
  fail "wasm artifact not found: ${WASM_FILE} (run: make build)"
fi
LOCAL_SHA256="$(sha256sum "$WASM_FILE" | cut -d' ' -f1)"
[ "$LOCAL_SHA256" = "$WASM_SHA256" ] \
  || fail "local wasm sha256 ${LOCAL_SHA256} does not match manifest ${WASM_SHA256}"

if git rev-parse -q --verify "refs/tags/${TAG}" >/dev/null 2>&1; then
  fail "tag ${TAG} already exists locally; refusing to overwrite it"
fi
if git ls-remote --exit-code --tags origin "refs/tags/${TAG}" >/dev/null 2>&1; then
  fail "tag ${TAG} already exists on origin; refusing to overwrite it"
fi
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  fail "release ${TAG} already exists on ${REPO}; refusing to overwrite it"
fi

BODY_FILE="$(mktemp)"
trap 'rm -f "$BODY_FILE"' EXIT

cat > "$BODY_FILE" <<BODY
First tagged release of the primary escrow contract.

## Deployment (Stellar testnet)

These values are copied from \`${MANIFEST}\` at tag \`${TAG}\`:

- Contract: \`${CONTRACT_ID}\`
- Escrowed asset (SEP-41): \`${TOKEN}\`
- Admin: \`${ADMIN}\`
- Fee recipient: \`${FEE_RECIPIENT}\`
- Fee: ${FEE_BPS} bps (cap 1000)
- Wasm sha256: \`${WASM_SHA256}\`
- RPC: ${RPC_URL}
- Deployed at: ${DEPLOYED_AT}

Explorer: https://stellar.expert/explorer/testnet/contract/${CONTRACT_ID}

**Unaudited.** Do not use with real funds before an independent audit.
BODY

echo "verified manifest: ${MANIFEST}"
echo "contract:  ${CONTRACT_ID}"
echo "wasm hash: ${WASM_SHA256}"

git tag -a "$TAG" -m "Orinex v0.1.0 - testnet deployment ${CONTRACT_ID}"
git push origin "refs/tags/${TAG}"

gh release create "$TAG" \
  --repo "$REPO" \
  --title "$TITLE" \
  --notes-file "$BODY_FILE" \
  --latest

echo "published release ${TAG} on ${REPO}"

#!/usr/bin/env bash
# Fetch Patch 11 + Sultan Patch 51 from yapixel/xxksu_susfs_patch at ONE
# pinned commit and verify both against patches/manifest.json at that same
# commit. Fail-closed: any resolution/download/hash problem exits non-zero.
#
# Usage: fetch_pinned_upstream_patches.sh <dest_dir> [commit]
#   commit omitted  -> resolve current main HEAD once (the pinning job).
#   commit given    -> fetch exactly that commit (build jobs); never main.
# Optional env: EXPECTED_PATCH11_SHA256 / EXPECTED_PATCH51_SHA256, when set,
# must also match the manifest hashes (build jobs pass the pinning job's
# outputs so every job provably uses the same locked patch set).
#
# Emits upstream_patch_commit / patch11_sha256 / patch51_sha256 to stdout
# and, when present, $GITHUB_OUTPUT; appends a record to $GITHUB_STEP_SUMMARY.
set -euo pipefail

DEST_DIR="${1:?usage: fetch_pinned_upstream_patches.sh <dest_dir> [commit]}"
COMMIT="${2:-}"
UPSTREAM_REPO="yapixel/xxksu_susfs_patch"
PATCH11_PATH="patches/xxksu/11_enable_susfs_for_ksu.patch"
PATCH51_PATH="patches/sultan-android14-6.1/51_deinlined_susfs_hooks_sultan-android14-6.1.patch"

if [ -z "$COMMIT" ]; then
  COMMIT=$(git ls-remote "https://github.com/${UPSTREAM_REPO}.git" refs/heads/main | awk '{print $1}')
fi
if ! printf '%s' "$COMMIT" | grep -Eq '^[0-9a-f]{40}$'; then
  echo "::error::Could not resolve a valid ${UPSTREAM_REPO} commit (got: '${COMMIT}')"
  exit 1
fi

mkdir -p "$DEST_DIR"
RAW_BASE="https://raw.githubusercontent.com/${UPSTREAM_REPO}/${COMMIT}"

echo "📌 Pinned ${UPSTREAM_REPO} commit: ${COMMIT}"
curl -fsSL "${RAW_BASE}/patches/manifest.json" -o "${DEST_DIR}/manifest.json"

manifest_sha() {
  jq -r --arg p "$1" '.patches[] | select(.relative_path == $p) | .sha256 // empty' "${DEST_DIR}/manifest.json"
}
PATCH11_SHA256=$(manifest_sha "$PATCH11_PATH")
PATCH51_SHA256=$(manifest_sha "$PATCH51_PATH")
for pair in "Patch 11:${PATCH11_SHA256}" "Patch 51:${PATCH51_SHA256}"; do
  if ! printf '%s' "${pair#*:}" | grep -Eq '^[0-9a-f]{64}$'; then
    echo "::error::manifest.json at ${COMMIT} has no valid sha256 for ${pair%%:*}; refusing to use unverified patches"
    exit 1
  fi
done

if [ -n "${EXPECTED_PATCH11_SHA256:-}" ] && [ "$EXPECTED_PATCH11_SHA256" != "$PATCH11_SHA256" ]; then
  echo "::error::Patch 11 sha256 mismatch vs pinned job output (manifest: ${PATCH11_SHA256}, expected: ${EXPECTED_PATCH11_SHA256})"
  exit 1
fi
if [ -n "${EXPECTED_PATCH51_SHA256:-}" ] && [ "$EXPECTED_PATCH51_SHA256" != "$PATCH51_SHA256" ]; then
  echo "::error::Patch 51 sha256 mismatch vs pinned job output (manifest: ${PATCH51_SHA256}, expected: ${EXPECTED_PATCH51_SHA256})"
  exit 1
fi

curl -fsSL "${RAW_BASE}/${PATCH11_PATH}" -o "${DEST_DIR}/$(basename "$PATCH11_PATH")"
curl -fsSL "${RAW_BASE}/${PATCH51_PATH}" -o "${DEST_DIR}/$(basename "$PATCH51_PATH")"

echo "${PATCH11_SHA256}  ${DEST_DIR}/$(basename "$PATCH11_PATH")" | sha256sum -c -
echo "${PATCH51_SHA256}  ${DEST_DIR}/$(basename "$PATCH51_PATH")" | sha256sum -c -
echo "✅ Patch 11 + Patch 51 verified against manifest at ${COMMIT}"

{
  echo "upstream_patch_commit=${COMMIT}"
  echo "patch11_sha256=${PATCH11_SHA256}"
  echo "patch51_sha256=${PATCH51_SHA256}"
} | tee -a "${GITHUB_OUTPUT:-/dev/null}"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### 📌 Pinned upstream patches (\`${UPSTREAM_REPO}\`)"
    echo "- **Commit**: \`${COMMIT}\`"
    echo "- **Patch 11 sha256**: \`${PATCH11_SHA256}\`"
    echo "- **Patch 51 sha256**: \`${PATCH51_SHA256}\`"
  } >> "$GITHUB_STEP_SUMMARY"
fi

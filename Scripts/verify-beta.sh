#!/usr/bin/env bash
# Run from the directory containing all five release assets, using a current GitHub CLI.
set -euo pipefail
sha=${1:?Supply the full reviewed commit SHA}
[[ "$sha" =~ ^[0-9a-f]{40}$ ]]
repo=TheSuper123/SpinStore
gh attestation verify SpinStore.ipa --repo "$repo" \
    --signer-workflow "$repo/.github/workflows/spinstore.yml" \
    --source-ref refs/heads/development/spinstore --source-digest "$sha"
for file in SpinStore.ipa CHANGELOG.md PROGRESS.md HARDWARE-TESTS.md; do
    shasum -a 256 "$file"
done | diff -u SHA256SUMS.txt -
unzip -tq SpinStore.ipa

#!/usr/bin/env bash
# =============================================================================
# set-placeholders.sh - replaces <your-github-username>, <your-state-bucket-name>
# and <your-email> in every project file, so you do not edit 6 files by hand.
# Run ONCE from the repo root:   bash scripts/set-placeholders.sh
# =============================================================================
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

read -rp "GitHub username (exact case, e.g. JohnDoe): " GH_USER
read -rp "Terraform state S3 bucket name: " TF_BUCKET
read -rp "Your email (used in README only): " EMAIL

if [[ -z "$GH_USER" || -z "$TF_BUCKET" || -z "$EMAIL" ]]; then
  echo "ERROR: all three values are required." >&2
  exit 1
fi

# Find text files that still contain a placeholder (skip .git, caches and this script).
mapfile -t FILES < <(grep -rlI \
  --exclude-dir=.git --exclude-dir=.terraform --exclude-dir=.venv \
  --exclude="set-placeholders.sh" \
  -e '<your-github-username>' -e '<your-state-bucket-name>' -e '<your-email>' . || true)

if [[ ${#FILES[@]} -eq 0 ]]; then
  echo "No placeholders found - already done."
  exit 0
fi

for f in "${FILES[@]}"; do
  sed -i \
    -e "s|<your-github-username>|${GH_USER}|g" \
    -e "s|<your-state-bucket-name>|${TF_BUCKET}|g" \
    -e "s|<your-email>|${EMAIL}|g" \
    "$f"
  echo "updated: $f"
done
echo "Done. (<ACCOUNT_ID> in values-dev.yaml is left alone - CI fills it in.)"

#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

for wf in .github/workflows/*.yml; do
  while read -r action; do
    repo="${action%@*}"
    ref="${action#*@}"

    if [[ "$ref" =~ ^[0-9a-f]{40}$ ]]; then
      continue
    fi

    out="$(git ls-remote "https://github.com/${repo}.git" \
      "refs/tags/${ref}" "refs/tags/${ref}^{}")"

    sha="$(printf '%s\n' "$out" | awk '/\^\{\}$/ {print $1}')"

    if [[ -z "$sha" ]]; then
      sha="$(printf '%s\n' "$out" | awk 'NR==1 {print $1}')"
    fi

    if [[ ! "$sha" =~ ^[0-9a-f]{40}$ ]]; then
      echo "ERROR: Could not resolve ${repo}@${ref}" >&2
      exit 1
    fi

    sed -i "s|uses: ${repo}@${ref}\$|uses: ${repo}@${sha} # ${ref}|" "$wf"

    echo "Pinned ${repo}@${ref} -> ${sha}"

  done < <(
    grep -ohE 'uses: [A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+@[A-Za-z0-9_.-]+' "$wf" |
      awk '{print $2}' |
      sort -u
  )
done

#!/usr/bin/env bash
# Refuse a release the tag of which is not `v<version of Cargo.toml>`, on a commit of <branch>
# the <workflow> passed there. Prints the version, and writes it to GITHUB_OUTPUT.
# Usage: scripts/release-check.sh <branch> <workflow file>
# Reads GITHUB_REF_NAME, GITHUB_SHA, GITHUB_REPOSITORY and GH_TOKEN (actions: read), as a
# workflow sets them. A run still going is waited for, CI_WAIT_MINUTES at most (30).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

branch="$1"
workflow="$2"
tag="$GITHUB_REF_NAME"
sha="$GITHUB_SHA"

fail() {
  echo "::error title=Release check::$1"
  exit 1
}

[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "the tag is not v<major>.<minor>.<patch>"
version="${tag#v}"

manifest=$(sed -n 's/^version = "\(.*\)"$/\1/p' Cargo.toml | head -n 1)
[[ "$manifest" == "$version" ]] || fail "the tag names $version, Cargo.toml $manifest"

# `behind` or `identical`: the branch holds the commit.
status=$(gh api "repos/$GITHUB_REPOSITORY/compare/$branch...$sha" --jq .status)
[[ "$status" == behind || "$status" == identical ]] || fail "$sha is not a commit of $branch ($status)"

runs="repos/$GITHUB_REPOSITORY/actions/workflows/$workflow/runs?head_sha=$sha&branch=$branch&event=push"
deadline=$(( SECONDS + ${CI_WAIT_MINUTES:-30} * 60 ))
while true; do
  conclusions=$(gh api "$runs" --jq '[.workflow_runs[] | .conclusion // "pending"] | join(" ")')
  case " $conclusions " in
    *" success "*) break ;;
    *" pending "*) ;;
    # A tag pushed with its commit: the run may not be listed yet.
    "  ") (( SECONDS < 120 )) || fail "$workflow never ran on $branch for $sha" ;;
    *) fail "$workflow did not pass on $branch for $sha ($conclusions)" ;;
  esac
  (( SECONDS < deadline )) || fail "$workflow has not ended for $sha"
  echo "$workflow has not passed yet for $sha: waiting"
  sleep "${CI_POLL_SECONDS:-30}"
done

echo "$tag: $sha is on $branch, $workflow passed"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "version=$version" >> "$GITHUB_OUTPUT"
fi

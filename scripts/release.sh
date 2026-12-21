#!/usr/bin/env bash
# Releases a new version: scripts/release.sh 0.2.0
# Sets the version, tags it and pushes. GitHub Actions does the rest (see RELEASING.md).
set -euo pipefail

version="${1:-}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Usage: scripts/release.sh <version>, e.g. scripts/release.sh 0.2.0" >&2
    exit 1
fi
tag="v$version"

cd "$(dirname "$0")/.."

if [[ "$(git branch --show-current)" != "main" ]]; then
    echo "Release from the main branch." >&2
    exit 1
fi
if [[ -n "$(git status --porcelain)" ]]; then
    echo "Commit or stash your changes first." >&2
    exit 1
fi
if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    echo "$tag already exists." >&2
    exit 1
fi
git pull --ff-only

sed -i '' -E "s/(badgebarVersion = \")[^\"]*\"/\1$version\"/" Sources/BadgebarKit/Version.swift
swift test

if ! git diff --quiet; then
    git commit -am "Release $tag"
fi
git tag "$tag"
git push origin main "$tag"

echo "Pushed $tag. Follow the release on GitHub, under Actions."

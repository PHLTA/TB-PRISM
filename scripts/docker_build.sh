#!/usr/bin/env bash
# Build the TB-PRISM Docker image with the current git commit baked in, so
# reports made by the image say which TB-PRISM version produced them
# (.dockerignore excludes .git from the image, so it can't be read there).
#
# Usage: scripts/docker_build.sh [image_tag] [extra docker build args...]
#   e.g. scripts/docker_build.sh tbprism:dev
#        scripts/docker_build.sh tbprism:latest --no-cache
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_dir"

tag="${1:-tbprism:dev}"
[ $# -gt 0 ] && shift

if ! git rev-parse --git-dir > /dev/null 2>&1; then
  echo "Not a git checkout: building without commit information." >&2
  exec docker build -t "$tag" "$@" .
fi

commit="$(git rev-parse HEAD)"
# Mark images built from uncommitted changes, so a report never claims a
# commit whose code it didn't actually run.
if ! git diff --quiet HEAD --; then
  commit="${commit}-dirty"
  echo "Warning: uncommitted changes; the image will report commit ${commit}" >&2
fi

exec docker build \
  --build-arg TBPRISM_GIT_COMMIT="$commit" \
  --build-arg TBPRISM_GIT_AUTHOR="$(git log -1 --format=%an)" \
  --build-arg TBPRISM_GIT_DATE="$(git log -1 --format=%ad)" \
  --build-arg TBPRISM_GIT_TAGS="$(git tag | tr '\n' ' ')" \
  -t "$tag" "$@" .

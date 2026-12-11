#!/usr/bin/env sh
# Install the pinned betterleaks (Linux x64) for scripts/check.sh. Same script in
# GitHub and GitLab CI. BETTERLEAKS_VERSION and BETTERLEAKS_SHA256 come from the
# CI file (check-consistency.ts keeps both CI files equal).
# Locally: brew install betterleaks (or the release binary).
set -eu
: "${BETTERLEAKS_VERSION:?set BETTERLEAKS_VERSION}" "${BETTERLEAKS_SHA256:?set BETTERLEAKS_SHA256}"
dir="${BETTERLEAKS_INSTALL_DIR:-/usr/local/bin}"
tgz="betterleaks_${BETTERLEAKS_VERSION}_linux_x64.tar.gz"
curl -sSLo "/tmp/$tgz" "https://github.com/betterleaks/betterleaks/releases/download/v${BETTERLEAKS_VERSION}/$tgz"
echo "${BETTERLEAKS_SHA256}  /tmp/$tgz" | sha256sum -c - >/dev/null
mkdir -p "$dir"
tar -xzf "/tmp/$tgz" -C "$dir" betterleaks
"$dir/betterleaks" version

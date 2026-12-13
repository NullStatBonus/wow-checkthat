#!/bin/sh
# Linux x86_64 runners. Update the version and checksum together.
set -eu
CONFTEST_VERSION=0.71.1
CONFTEST_SHA256=c3f6b2a753bd56e377a1e51a95ae3e057f926f2e9139f7d5b5dfbbaf810f7985
archive=$(mktemp)
trap 'rm -f "$archive"' EXIT
curl -sSfL -o "$archive" "https://github.com/open-policy-agent/conftest/releases/download/v${CONFTEST_VERSION}/conftest_${CONFTEST_VERSION}_Linux_x86_64.tar.gz"
echo "${CONFTEST_SHA256}  $archive" | sha256sum -c -
sudo tar -xzf "$archive" -C /usr/local/bin conftest
conftest --version

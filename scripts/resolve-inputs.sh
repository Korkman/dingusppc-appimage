#!/bin/bash
# Prints the current concrete value of every build input that the Containerfile leaves floating,
# as KEY=VALUE lines for ./build.sh -i. A build given these values can be repeated identically.
#
#   BASE_IMAGE          ubuntu:22.04 pinned to the digest it has now
#   UBUNTU_SNAPSHOT     the Ubuntu archive as of now (snapshot.ubuntu.com)
#   SDL_VERSION         the newest SDL 2 release
#   LINUXDEPLOY_*, APPIMAGETOOL_*, RUNTIME_*
#                       the latest dated (not "continuous") release of each tool, with its SHA-256
#
# Needs curl, jq and sha256sum. Set GITHUB_TOKEN to avoid GitHub API rate limits.
# The AppImage tools differ between architectures, so each one needs its own file.
# Usage: scripts/resolve-inputs.sh [x86_64|aarch64] > build-inputs.env   (default: this machine's)
set -euo pipefail

ARCH=${1:-$(uname -m)}
case $ARCH in
    x86_64|amd64) ARCH=x86_64 ;;
    aarch64|arm64) ARCH=aarch64 ;;
    *) echo "Unsupported architecture: $ARCH (use x86_64 or aarch64)" >&2; exit 2 ;;
esac

github() {
    curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        -H "Accept: application/vnd.github+json" "https://api.github.com/repos/$1"
}

# URL of ASSET in the newest release of REPO that is not "continuous" or a prerelease.
latest_dated_asset() {
    github "$1/releases?per_page=30" | jq -r --arg asset "$2" '
        [.[] | select(.tag_name != "continuous" and (.prerelease | not) and (.draft | not))
             | select(any(.assets[]; .name == $asset))][0]
        | .assets[] | select(.name == $asset) | .browser_download_url'
}

sha256_of() {
    curl -fsSL "$1" | sha256sum | cut -d' ' -f1
}

image="library/ubuntu" tag="22.04"
token=$(curl -fsSL "https://auth.docker.io/token?service=registry.docker.io&scope=repository:$image:pull" | jq -r .token)
digest=$(curl -fsSI -H "Authorization: Bearer $token" \
    -H "Accept: application/vnd.oci.image.index.v1+json" \
    -H "Accept: application/vnd.docker.distribution.manifest.list.v2+json" \
    "https://registry-1.docker.io/v2/$image/manifests/$tag" \
    | tr -d '\r' | awk 'tolower($1) == "docker-content-digest:" {print $2}')
[ -n "$digest" ] || { echo "Cannot resolve the digest of $image:$tag" >&2; exit 1; }
echo "BASE_IMAGE=docker.io/$image:$tag@$digest"

echo "UBUNTU_SNAPSHOT=$(date -u +%Y%m%dT%H%M%SZ)"

# From the tags, because SDL's latest release on GitHub is an SDL 3 one.
sdl=$(github libsdl-org/SDL/git/matching-refs/tags/release-2. | jq -r '.[].ref | sub("^refs/tags/"; "")' | sort -V | tail -n 1)
case "$sdl" in release-2.*) ;; *) echo "Unexpected newest SDL 2 release: $sdl" >&2; exit 1 ;; esac
echo "SDL_VERSION=${sdl#release-}"

for spec in LINUXDEPLOY:linuxdeploy/linuxdeploy:linuxdeploy-$ARCH.AppImage \
            APPIMAGETOOL:AppImage/appimagetool:appimagetool-$ARCH.AppImage \
            RUNTIME:AppImage/type2-runtime:runtime-$ARCH; do
    IFS=: read -r key repo asset <<< "$spec"
    url=$(latest_dated_asset "$repo" "$asset")
    [ -n "$url" ] && [ "$url" != null ] || { echo "No dated release of $repo has $asset" >&2; exit 1; }
    echo "${key}_URL=$url"
    echo "${key}_SHA256=$(sha256_of "$url")"
done

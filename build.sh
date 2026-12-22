#!/bin/bash
# Builds the DingusPPC AppImage inside a podman container.
# Usage: ./build.sh [-p ARCH] [-d DISTRO] [-r REF] [-R REPO] [-s SRC_DIR] [-i FILE] [-a KEY=VALUE] [-- extra cmake args]
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
DISTRO=ubuntu-22.04
HOST_ARCH=$(uname -m)
ARCH=$HOST_ARCH
REF=HEAD
REPO=https://github.com/dingusdev/dingusppc
SRC=
REBUILD=
BUILD_ARGS=()

usage() {
    cat <<USAGE
Usage: $0 [options] [-- extra cmake args]
  -p ARCH     architecture to build for, x86_64 or aarch64 (default: this machine's, $HOST_ARCH)
              another one than this machine's needs QEMU user emulation, and is slow
  -d DISTRO   build environment, a directory under containers/ (default: $DISTRO)
              available: $(ls "$HERE/containers" | tr '\n' ' ')
  -r REF      git branch, tag or commit to build (default: $REF)
  -R REPO     git repository URL (default: $REPO)
  -s DIR      build a local source tree instead of fetching from git
  -i FILE     container build arguments from FILE, one KEY=VALUE per line (# for comments),
              as scripts/resolve-inputs.sh prints them, to pin the build environment
  -a K=V      one container build argument, e.g. -a SDL_VERSION=2.32.10 (after -i overrides it)
  -n          rebuild the container image without the layer cache
              (cache/ keeps git mirrors and ccache; delete it to start over)
  -h          this help
The AppImage is written to out/.
USAGE
}

add_build_arg() {
    case $1 in
        [A-Za-z_]*=*) BUILD_ARGS+=(--build-arg "$1") ;;
        *) echo "Not a KEY=VALUE build argument: $1" >&2; exit 2 ;;
    esac
}

while getopts "p:d:r:R:s:i:a:nh" opt; do
    case $opt in
        p) ARCH=$OPTARG ;;
        d) DISTRO=$OPTARG ;;
        r) REF=$OPTARG ;;
        R) REPO=$OPTARG ;;
        s) SRC=$(cd "$OPTARG" && pwd) ;;
        i) while IFS= read -r line || [ -n "$line" ]; do
               case $line in ''|'#'*) continue ;; esac
               add_build_arg "$line"
           done < "$OPTARG" ;;
        a) add_build_arg "$OPTARG" ;;
        n) REBUILD=--no-cache ;;
        h) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))

case $ARCH in
    x86_64|amd64) ARCH=x86_64 PLATFORM=linux/amd64 ;;
    aarch64|arm64) ARCH=aarch64 PLATFORM=linux/arm64 ;;
    *) echo "Unsupported architecture: $ARCH (use -p x86_64 or -p aarch64)" >&2; exit 2 ;;
esac

CTX="$HERE/containers/$DISTRO"
[ -f "$CTX/Containerfile" ] || { echo "No such build environment: $DISTRO" >&2; exit 1; }
IMAGE="localhost/dingusppc-appimage-builder:$DISTRO-$ARCH"

CACHE="$HERE/cache"
mkdir -p "$HERE/out" "$CACHE"

echo ">> Building container image $IMAGE"
# The volumes are only seen by RUN steps and do not affect layer caching.
if [ ${#BUILD_ARGS[@]} -gt 0 ]; then printf '   %s\n' "${BUILD_ARGS[@]}" | grep -v -- --build-arg; fi
podman build --platform "$PLATFORM" $REBUILD "${BUILD_ARGS[@]}" -t "$IMAGE" -f "$CTX/Containerfile" \
    -v "$HERE/scripts:/recipe-scripts:ro,z" -v "$CACHE:/cache:z" "$CTX"

MOUNTS=(-v "$HERE:/work/recipe:ro,z" -v "$HERE/out:/work/out:z" -v "$CACHE:/work/cache:z")
ENVS=(-e HOME=/tmp -e "DPPC_DISTRO=$DISTRO" -e "DPPC_UPDATE_INFORMATION=${DPPC_UPDATE_INFORMATION:-}" -e "DPPC_REPO=$REPO" -e "DPPC_REF=$REF" -e "CMAKE_EXTRA_ARGS=$*")
if [ -n "$SRC" ]; then
    MOUNTS+=(-v "$SRC:/work/local-src:ro,z")
    ENVS+=(-e DPPC_SRC=/work/local-src)
fi

echo ">> Running build in container"
# --userns=keep-id makes files in out/ belong to the calling user.
podman run --rm --platform "$PLATFORM" --userns=keep-id "${MOUNTS[@]}" "${ENVS[@]}" \
    "$IMAGE" /work/recipe/scripts/build-appimage.sh

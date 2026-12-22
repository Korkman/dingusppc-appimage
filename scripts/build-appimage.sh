#!/bin/bash
# Runs inside the build container. Fetches DingusPPC, builds it and packs an AppImage.
#   /work/out      output directory (mounted from the host)
#   /work/recipe   this repository (mounted read-only)
#   /work/cache    persistent cache (mounted from the host's cache/): git mirrors, ccache
# Environment: DPPC_REPO, DPPC_REF, DPPC_SRC (optional local source tree), CMAKE_EXTRA_ARGS,
#              DPPC_UPDATE_INFORMATION (optional AppImage update information)
set -euo pipefail
umask 022

REPO=${DPPC_REPO:-https://github.com/dingusdev/dingusppc}
REF=${DPPC_REF:-HEAD}
RECIPE=/work/recipe
OUT=/work/out
CACHE=/work/cache
SRC=/work/src
BUILD=/work/build
APPDIR=/work/AppDir

if [ -n "${DPPC_SRC:-}" ]; then
    echo ">> Using local source tree $DPPC_SRC"
    cp -a "$DPPC_SRC" "$SRC"
else
    "$RECIPE/scripts/git-cache.sh" "$CACHE/git" "$REPO" "$REF" "$SRC"
fi

# Submodules (cubeb, capstone) at the commits upstream records, through the git cache too. A local
# tree keeps the ones it has. cubeb's own submodules are only for its tests, sanitizers and Rust
# backends, which are not built.
if [ -f "$SRC/.gitmodules" ]; then
    git config -f "$SRC/.gitmodules" --get-regexp '^submodule\..*\.path$' | while read -r key path; do
        if [ -n "$(ls -A "$SRC/$path" 2>/dev/null)" ]; then continue; fi
        url=$(git config -f "$SRC/.gitmodules" "${key%.path}.url")
        commit=$(git -C "$SRC" rev-parse "HEAD:$path")
        "$RECIPE/scripts/git-cache.sh" "$CACHE/git" "$url" "$commit" "$SRC/$path"
    done
fi

VERSION=$(git -C "$SRC" describe --tags --always 2>/dev/null || echo unknown)
case "$VERSION" in unknown) ;; *[!0-9a-f]*) ;; *) VERSION="g$VERSION" ;; esac
echo ">> Version: $VERSION"

# Reproducible builds: every timestamp that ends up in the AppImage (file times in the
# squashfs, __DATE__ if the code uses it) is the source commit's time, unless SOURCE_DATE_EPOCH is given.
if [ -z "${SOURCE_DATE_EPOCH:-}" ]; then
    if SOURCE_DATE_EPOCH=$(git -C "$SRC" log -1 --format=%ct 2>/dev/null); then :; else
        SOURCE_DATE_EPOCH=$(date +%s)
        echo "WARNING: source is not a git checkout, so the build is not reproducible" >&2
    fi
fi
export SOURCE_DATE_EPOCH
echo ">> SOURCE_DATE_EPOCH: $SOURCE_DATE_EPOCH ($(date -u -d "@$SOURCE_DATE_EPOCH" '+%F %T') UTC)"

export CCACHE_DIR="$CACHE/ccache" CCACHE_BASEDIR=/work CCACHE_MAXSIZE=${CCACHE_MAXSIZE:-2G}
ccache --zero-stats >/dev/null

echo ">> Configuring"
# Upstream's own Linux builds have the 68k debugger on, too.
# shellcheck disable=SC2086
cmake -S "$SRC" -B "$BUILD" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache \
    -DDPPC_68K_DEBUGGER=ON -DUSE_SANITIZERS=OFF \
    ${CMAKE_EXTRA_ARGS:-}

echo ">> Building"
cmake --build "$BUILD" --target dingusppc
ccache --show-stats | grep -iE 'hits|misses' || true

echo ">> Installing into AppDir"
# By hand: upstream's install target copies into its own source tree.
install -Dm755 -t "$APPDIR/usr/bin" "$BUILD/bin/dingusppc"
install -Dm644 -t "$APPDIR/usr/share/doc/dingusppc" \
    "$SRC/README.md" "$SRC/LICENSE" "$SRC/CREDITS.md" "$SRC/zdocs/users/manual.md"
DATA="$APPDIR/usr/share/dingusppc-appimage"
mkdir -p "$DATA"
# The configuration file AppRun creates for the user, with the defaults of this very version.
"$RECIPE/scripts/make-config.py" "$BUILD/bin/dingusppc" "$RECIPE/appimage/dingusppc.conf.in" \
    "$DATA/ram-banks.txt" > "$DATA/dingusppc.conf"
"$RECIPE/scripts/make-config.py" --rambanks "$BUILD/bin/dingusppc" > /work/RAMBANKS.md
if ! cmp -s /work/RAMBANKS.md "$RECIPE/RAMBANKS.md"; then
    cp /work/RAMBANKS.md "$OUT/RAMBANKS.md"
    echo "WARNING: RAMBANKS.md does not match this DingusPPC version. Copy the new one from out/." >&2
fi

# Build information, printed by the AppImage's --build-info. Everything in it is fixed for a given
# set of inputs, so it does not affect reproducibility. (The recipe's remote URL is left out: it
# differs between clones, e.g. ssh and https.)
src_commit=$(git -C "$SRC" rev-parse -q --verify HEAD 2>/dev/null || echo "not a git checkout")
recipe_commit=$(git -C "$RECIPE" rev-parse -q --verify HEAD 2>/dev/null || echo "not a git checkout")
if [ -n "$(git -C "$RECIPE" status --porcelain 2>/dev/null)" ]; then recipe_commit="$recipe_commit, with uncommitted changes"; fi
{
    echo "DingusPPC AppImage"
    echo
    echo "DingusPPC:         $VERSION"
    echo "  source:          ${DPPC_SRC:+local tree, }$REPO"
    echo "  commit:          $src_commit"
    echo "  commit date:     $(date -u -d "@$SOURCE_DATE_EPOCH" '+%F %T') UTC"
    echo "AppImage recipe:   $recipe_commit"
    echo "Build environment: ${DPPC_DISTRO:-unknown}, $(uname -m), $(cat /etc/dingusppc-compiler 2>/dev/null || echo "unknown compiler")"
    echo "CMake options:     ${CMAKE_EXTRA_ARGS:-(none)}"
    echo "Update info:       ${DPPC_UPDATE_INFORMATION:-(none)}"
    echo
    echo "Build inputs (see BUILD.md, Reproducing a release):"
    sed 's/^/  /' /etc/dingusppc-build-env 2>/dev/null || echo "  unknown"
} > "$DATA/build-info.txt"
chmod 644 "$DATA/build-info.txt"

install -Dm644 -t "$APPDIR/usr/share/metainfo" "$RECIPE/appimage/io.github.korkman.dingusppc_appimage.appdata.xml"
ICON=/work/dingusppc.png
cp "$SRC/icon.png" "$ICON"

echo ">> Bundling libraries"
ARCH=$(uname -m)
export ARCH
OUTNAME="DingusPPC-$ARCH.AppImage"
linuxdeploy --appdir "$APPDIR" \
    --executable "$APPDIR/usr/bin/dingusppc" \
    --custom-apprun "$RECIPE/appimage/AppRun" \
    --desktop-file "$RECIPE/appimage/io.github.korkman.dingusppc_appimage.desktop" \
    --icon-file "$ICON"

echo ">> Packing AppImage"
# File times are the last thing that differs between two builds of the same source.
find "$APPDIR" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
# e.g. DPPC_UPDATE_INFORMATION="gh-releases-zsync|owner|repo|latest|DingusPPC-x86_64.AppImage.zsync"
UPDATE_ARGS=()
if [ -n "${DPPC_UPDATE_INFORMATION:-}" ]; then UPDATE_ARGS=(-u "$DPPC_UPDATE_INFORMATION"); fi
rm -f "${OUT:?}/${OUTNAME:?}" "${OUT:?}/${OUTNAME:?}.zsync"
# mksquashfs takes the filesystem time from SOURCE_DATE_EPOCH too. With update information,
# appimagetool also writes a .zsync file into its working directory, /work.
appimagetool --runtime-file "$APPIMAGE_RUNTIME" "${UPDATE_ARGS[@]}" "$APPDIR" "$OUT/$OUTNAME"

chmod 755 "$OUT/$OUTNAME"
touch -d "@$SOURCE_DATE_EPOCH" "$OUT/$OUTNAME"
if [ ${#UPDATE_ARGS[@]} -gt 0 ]; then
    # Made again after the touch: the .zsync file records the AppImage's modification time.
    rm -f "/work/${OUTNAME:?}.zsync"
    ( cd "$OUT" && zsyncmake -u "$OUTNAME" -o "$OUTNAME.zsync" "$OUTNAME" >/dev/null )
fi
( cd "$OUT" && sha256sum "$OUTNAME" > "$OUTNAME.sha256" )
echo ">> Done: out/$OUTNAME"

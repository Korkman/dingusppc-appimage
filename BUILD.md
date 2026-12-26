# Building the DingusPPC AppImage

The AppImage of [DingusPPC](https://github.com/dingusdev/dingusppc) is built inside a
podman container, so the host only needs podman. For using the AppImage, see [README.md](README.md).

## Usage

```sh
./build.sh                          # upstream default branch, Ubuntu 22.04 environment
./build.sh -r Alpha105              # a branch, tag or commit
./build.sh -s ~/src/dingusppc       # a local source tree instead of git
./build.sh -- -DDPPC_68K_DEBUGGER=OFF   # extra CMake options after --
./build.sh -p aarch64               # for another architecture than this machine's
./build.sh -n                       # rebuild the container image without the layer cache
./build.sh -i build-inputs.env      # pin the build environment (see Reproducible builds)
```

The result is written to `out/DingusPPC-<arch>.AppImage`, along with a `.sha256` file. `<arch>` is
`x86_64` or `aarch64`. Each build replaces the previous one for the same architecture. The build log
shows the version built (from `git describe`).

To embed AppImage update information, set `DPPC_UPDATE_INFORMATION`, for example
`DPPC_UPDATE_INFORMATION='gh-releases-zsync|owner|repo|latest|DingusPPC-x86_64.AppImage.zsync' ./build.sh`
(with the name of the architecture being built).
The build then also writes `out/DingusPPC-<arch>.AppImage.zsync`, which must be published next
to the AppImage. Local builds leave it out by default, so they don't offer updates to the
official releases. The release workflow sets it to this repository's latest release.

### Architectures

The build runs in a container of the target architecture, so nothing is cross-compiled. By default, that
is the architecture of your machine. `-p` chooses another one, which then runs through QEMU:
```sh
sudo apt install qemu-user-binfmt    # once; on Ubuntu 24.04, Debian 12 and older: qemu-user-static
./build.sh -p aarch64
```
This is much slower than on a machine of that architecture, mainly the first time, when the
container image is built. The images of both architectures and their compiler caches are kept side by side.

An AppImage for another architecture does not start directly under QEMU: the marker that identifies
an AppImage keeps the kernel from recognizing the program. Remove it from a copy to test it:
```sh
cp out/DingusPPC-aarch64.AppImage test.AppImage
printf '\0\0\0' | dd of=test.AppImage bs=1 seek=8 conv=notrunc
./test.AppImage --appimage-extract-and-run list machines
```

## Caching

Rebuilding an unchanged source takes about 10 seconds. Three caches make that possible:

- **Git mirrors** in `cache/git/`, one bare mirror per repository with all branches and tags,
  for DingusPPC, its submodules (cubeb and capstone) and SDL. They are updated at each build. Without network, the cached copy is
  used with a warning. The full history also lets `git describe` name the version after upstream's tags.
- **ccache** in `cache/ccache` (2 GB maximum; set `CCACHE_MAXSIZE` in the container script to
  change it) for the DingusPPC compile.
- **Podman layers** for the build environment, ordered from the least to the most likely to
  change: base packages, toolchain, SDL build dependencies, SDL itself, the AppImage tools
  and runtime, then the audio headers for cubeb. Changing a layer only rebuilds it and the ones after it.
  Changing `SDL_VERSION` keeps the package layers; changing the audio packages keeps SDL.

`cache/` is in `.gitignore`. Delete it to start over. `build.sh` mounts `cache/` and `scripts/`
into `podman build` (the SDL step clones through the git cache), so build the image through
`build.sh` rather than with `podman build` alone. Once the image and caches exist, a build needs
no network.

Without `-i`, the build environment takes the latest of everything (see Reproducible builds),
and a cached layer keeps what it got when it was built: the Ubuntu packages, the newest SDL 2
release and the `continuous` AppImage tools of that day. `./build.sh -n` gets the current
ones. With `-i`, every changed value rebuilds the layers that use it.

## Reproducible builds

A build is reproducible when its inputs are pinned. Building the same DingusPPC version with
the same commit of this repository, the same inputs and the same architecture then gives a
bit-identical AppImage, on any machine, with or without caches. Every release is built this way, so anyone can check that
it was built from the sources it claims (see Reproducing a release).

Two things make this work:

- **Pinned inputs.** By default, the Containerfile takes the latest of everything: the
  `ubuntu:22.04` image, the live Ubuntu archive, the newest SDL 2 release and the `continuous`
  linuxdeploy, appimagetool and AppImage runtime. Its build arguments pin each of them:

  | Argument | Pins |
  |---|---|
  | `BASE_IMAGE` | the base image, by digest |
  | `UBUNTU_SNAPSHOT` | the Ubuntu packages, to a dated [archive snapshot](https://snapshot.ubuntu.com/) |
  | `SDL_VERSION` | the SDL release |
  | `LINUXDEPLOY_URL`, `APPIMAGETOOL_URL`, `RUNTIME_URL` | the AppImage tools and runtime |
  | `LINUXDEPLOY_SHA256`, `APPIMAGETOOL_SHA256`, `RUNTIME_SHA256` | their checksums, which are verified |

  [scripts/resolve-inputs.sh](scripts/resolve-inputs.sh) looks up the current value of each
  input: the base image digest, a snapshot of now, the newest SDL 2 release, and the latest
  dated release of each tool with its checksum. It skips `continuous`, because that release
  keeps changing and a checksum taken from it would stop matching. `./build.sh -i FILE` passes
  the values to the build, and `-a KEY=VALUE` sets a single one:
  ```sh
  scripts/resolve-inputs.sh > build-inputs.env    # needs curl, jq and sha256sum
  ./build.sh -i build-inputs.env
  ```
  The tools differ between architectures, so for another one than your machine's, name it:
  `scripts/resolve-inputs.sh aarch64`, then `./build.sh -p aarch64`.
- **Fixed timestamps.** `SOURCE_DATE_EPOCH` is set to the time of the DingusPPC commit being
  built. GCC would use it for `__DATE__`, too. Every file in the AppImage
  gets it as its modification time, and so do the squashfs and the `.zsync` file.

Other things must match too:
- **Update information:** set `DPPC_UPDATE_INFORMATION` exactly as the release did, because
  it is embedded in the AppImage.
- **Local source trees:** `-s` builds are reproducible only if the tree is a git checkout.
  Otherwise the build uses the current time and prints a warning.
- **Extra CMake options** change the result, as they should.

### Reproducing a release

Every AppImage records what it was built from. Print it with `--build-info`:
```
$ ./DingusPPC-x86_64.AppImage --build-info
DingusPPC:         Alpha105
  commit:          82aa59be4a51fd1c891925433d8afe2f6477fb49
AppImage recipe:   <commit of this repository>
Update info:       gh-releases-zsync|Korkman|dingusppc-appimage|latest|DingusPPC-x86_64.AppImage.zsync
Build inputs (see BUILD.md, Reproducing a release):
  BASE_IMAGE=docker.io/library/ubuntu:22.04@sha256:...
  ...
```
(This is shortened. The file is also in the AppImage, at `usr/share/dingusppc-appimage/build-info.txt`.)
Each release also has its inputs as `build-inputs-<arch>.env`. To rebuild a release, check out the
recipe commit, then build the same tag with the release's inputs and update information. For x86_64:
```sh
git clone https://github.com/Korkman/dingusppc-appimage && cd dingusppc-appimage
git checkout <AppImage recipe commit>
curl -fsSLO https://github.com/Korkman/dingusppc-appimage/releases/download/<tag>/build-inputs-x86_64.env
DPPC_UPDATE_INFORMATION='<Update info>' ./build.sh -p x86_64 -i build-inputs-x86_64.env -r <tag>
sha256sum out/DingusPPC-x86_64.AppImage
```
The checksum matches the one in the release notes and in the release's `.sha256` file. For a
release, the inputs block of `--build-info` is the same as that file, so it can be saved
and passed to `-i` instead.

A build with unpinned inputs records them too: the tag of the base image, an empty
`UBUNTU_SNAPSHOT` for the live archive, and the checksums of the `continuous` tools it
downloaded. That shows what was used, but such a build cannot be repeated once those move on.

## Automatic releases

[.github/workflows/upstream-release.yml](.github/workflows/upstream-release.yml) checks every day
whether upstream's newest release has a release here with the same tag. Prereleases count, because
upstream marks every release as one; drafts do not. If not, it builds the AppImages for x86_64 and aarch64
in parallel, each on a runner of that architecture: it pins the build inputs with `scripts/resolve-inputs.sh` and runs
`./build.sh`. When both have succeeded, it publishes a release with that tag. The release
contains the AppImages, their `.sha256` and `.zsync` files, and the inputs, `build-inputs-<arch>.env`. Its notes link to
the upstream release, give the checksums and point to Reproducing a release.

Each AppImage also gets a signed [build provenance attestation](https://docs.github.com/actions/security-for-github-actions/using-artifact-attestations)
(SLSA provenance, signed keylessly through Sigstore with the workflow's identity). It records which
workflow, commit and run built the file, and `gh attestation verify DingusPPC-x86_64.AppImage
-R <owner>/<repo>` checks it. The attestation sits beside the AppImage, not inside it, so
signing doesn't affect reproducibility. The AppImage
carries update information pointing to the latest release here. The `cache/` directory is kept
between runs, one per architecture, with `actions/cache`. The container image is built from scratch each time.

To run it by hand, use **Run workflow** on the Actions tab. **tag** builds a given upstream
release instead of the newest, and **replace** rebuilds a release that already exists here,
for example after a fix to the build. Building an older release this way leaves the newest one as
the latest release here. Only the newest upstream release is checked, so if
upstream publishes two releases between two daily checks, the older one is skipped. Build it by hand if
it is needed.

GitHub turns off scheduled workflows in a public repository after 60 days without activity in it.
It then shows a button on the Actions tab to turn the workflow back on.

## Layout

| Path | Purpose |
|---|---|
| `build.sh` | Host side: builds the container image and runs the build in it |
| `containers/<distro>/Containerfile` | One build environment per directory, chosen with `-d <distro>` |
| `scripts/build-appimage.sh` | Container side: fetch with submodules, configure, build, install to an AppDir, run linuxdeploy |
| `scripts/git-cache.sh` | Checks out a ref (or the newest matching tag) through the bare mirror in `cache/git/` |
| `scripts/make-config.py` | Container side: makes the default `dingusppc.conf` from `appimage/dingusppc.conf.in` and the built emulator's own list of machines, properties and defaults |
| `scripts/resolve-inputs.sh` | Prints the current concrete value of every build input, for `./build.sh -i` |
| `.github/workflows/upstream-release.yml` | Daily check for upstream releases; builds and releases the AppImages |
| `RAMBANKS.md` | User documentation of memory sizes and RAM banks, made by `scripts/make-config.py` |
| `appimage/AppRun` | AppImage entry point: answers `--build-info`, finds the configuration file (`--config`, `$DPPC_CONFIG`, a portable folder, or `dingusppc.conf` beside the AppImage), creates it if it is missing, changes to its folder, reads it and turns its lines into options, then starts the emulator |
| `appimage/` | Desktop file, AppStream metadata and the hand-written part of `dingusppc.conf`. The icon is upstream's `icon.png` |

## Build environments

**ubuntu-22.04** (default): GCC 12 from the Ubuntu archive, and SDL2 built from source
(`SDL_VERSION` build argument in the Containerfile), because Ubuntu 22.04 packages the old 2.0.20.
Packages come from the live Ubuntu archive, or from the snapshot at `UBUNTU_SNAPSHOT`.
It works for x86_64 and aarch64.
The AppImage needs glibc 2.35 or newer. It has been tested starting on
Debian 12, Ubuntu 22.04 and 24.04, Fedora, Arch and openSUSE Tumbleweed. The aarch64 one has been tested on the same ones except Arch,
but only under QEMU, not on real hardware.

To add another environment, create `containers/<name>/Containerfile`. It must provide:
- a toolchain for C and C++20 (with `CC`/`CXX` set if it isn't the default), CMake, Ninja and pkg-config
- SDL2 with its CMake files, and the PulseAudio, ALSA and JACK headers. cubeb leaves out a backend
  without a warning if its header is missing.
- for `-p`, everything for the architecture of the platform podman builds for
- `linuxdeploy`, `appimagetool` and `zsyncmake` on `PATH` (extracted, since there is no FUSE in
  the container), `APPIMAGE_RUNTIME` pointing to a downloaded AppImage runtime,
  `git` and `ccache`
- build arguments that pin its inputs, if its builds are to be reproducible (see Reproducible
  builds). `scripts/resolve-inputs.sh` resolves the ubuntu-22.04 ones.
- Python 3.9 or newer, for `scripts/make-config.py`
- a world-writable `/work`, because the build runs as your user (`--userns=keep-id`)

Build on the oldest distribution you want to support: the AppImage runs only on systems with
the same glibc version as the build environment, or a newer one.

## Differences from upstream's build

- `-DDPPC_68K_DEBUGGER=ON` is set, as in upstream's own Linux builds. It adds 68k disassembly to the
  debugger, through capstone.
- `-DUSE_SANITIZERS=OFF` is set for cubeb. The sanitizers are only for its development and would need
  another submodule.
- The files are installed by the build script, because upstream's install target copies the program
  into its own source tree.

## The configuration file

Upstream has no configuration file: [appimage/AppRun](appimage/AppRun) reads `dingusppc.conf` and passes
each line on as `--name=value`. It knows no option names, so new upstream options work without a change. The exception is `ram`, which it
translates to `rambankN_size` with a table of each machine's banks, `ram-banks.txt`. That is made at build
time, too, except for two facts in [scripts/make-config.py](scripts/make-config.py) that the emulator does not
print: which machines need equal banks, and the G3's limit of 1 GB.
The emulator refuses most options given twice, so AppRun leaves out those that are on the command line.

The machine settings in the default file are made at build time by
[scripts/make-config.py](scripts/make-config.py), which runs the built emulator once per machine. The
emulator options at its top are written by hand in
[appimage/dingusppc.conf.in](appimage/dingusppc.conf.in): check them against `--help` when upstream adds any.

The script also makes [RAMBANKS.md](RAMBANKS.md). Because it is part of this repository, it must be updated by
hand when upstream changes the RAM banks: the build then prints a warning and writes the new version to
`out/RAMBANKS.md`, to be copied here.

## What is bundled

Only SDL2. cubeb and capstone are linked into the program. SDL loads X11, Wayland and OpenGL from the
host when it starts, and cubeb loads PulseAudio, ALSA or JACK the same way. On PipeWire systems, sound
goes through PipeWire's PulseAudio service. SDL's own audio support is mostly left out, because
DingusPPC does not use it.

## Known limitations

- **OpenGL is required**: the emulator creates an OpenGL window, so it does not start with SDL's
  `dummy` video driver. To test it without a screen, use Xvfb with Mesa.
- **Working directory**: DingusPPC keeps `nvram.bin`, `pram.bin` and `dingusppc.log` in the current
  directory, so [appimage/AppRun](appimage/AppRun) starts it in the configuration
  file's folder. Relative paths on the command line are therefore not relative to the user's current
  directory, except the one given to `--config`.
- **Clock**: without `--start-date`, upstream's clock is an hour ahead unless daylight saving time is in
  effect, because `ViaCuda::ViaCuda()` always asks `mktime()` for the 1904 epoch with `tm_isdst = 1`. With
  glibc 2.35, `mktime()` refuses that and the clock is decades off. AppRun passes today's date as
  `--start-date`, which avoids this code. With it, the Mac's clock stands still while the host is
  suspended, and does not follow a change to or from daylight saving time while running.

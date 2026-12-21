# DingusPPC AppImage

[DingusPPC](https://github.com/dingusdev/dingusppc) emulates PowerPC Macs, such as the Power
Macintosh 6100, 7500 and G3 Beige. This project packs it as an AppImage: one file that runs on
most Linux desktops, with nothing to install.

DingusPPC is experimental: upstream calls it "highly unfinished". It has no settings window and is
operated from the command line.

## What you need

- A 64-bit x86 PC running Linux with glibc 2.35 or newer. That includes Ubuntu 22.04 and newer,
  Debian 12 and newer, and current Fedora, Arch and openSUSE.
- A ROM file of a supported Mac. The AppImage does not include one. The Power Macintosh 6100, 7500
  and G3 Beige work best.
- A disk, CD or floppy image to start from. According to the upstream manual, Mac OS 7.1.2 to
  9.2.2 and Mac OS X 10.0 to 10.3 work, though not every system runs on every machine.

## Getting started

1. Download the latest
   [DingusPPC-x86_64.AppImage](https://github.com/Korkman/dingusppc-appimage/releases/latest/download/DingusPPC-x86_64.AppImage).
   Every new upstream release gets an AppImage here within about an hour, with the same version
   name; older ones are on the [releases page](https://github.com/Korkman/dingusppc-appimage/releases).
2. Make it executable, either in your file manager (Properties → Permissions) or in a terminal:
   ```
   chmod +x DingusPPC-x86_64.AppImage
   ```
3. Make a folder for your Mac, with the ROM and disk images in it, and start the emulator from
   there in a terminal:
   ```
   cd ~/Macs/g3
   ~/Applications/DingusPPC-x86_64.AppImage -b g3.rom --rambank1_size 128 --hdd_img system.img --cdr_img install.iso
   ```

The machine is recognized from the ROM. The upstream
[user manual](https://github.com/dingusdev/dingusppc/blob/master/zdocs/users/manual.md) explains the
options, how to prepare a hard disk image, and the keyboard shortcuts. The most useful ones are
Ctrl+G to grab or release the mouse, and Ctrl+F for full screen.

### Checking the download (optional)

Each release lists the AppImage's SHA-256 checksum, and has a signed attestation which shows the
AppImage was built by this project's release workflow on GitHub, from the source code in this
repository. With the [GitHub CLI](https://cli.github.com/), check it with:
```
gh attestation verify DingusPPC-x86_64.AppImage -R Korkman/dingusppc-appimage
```
The builds are also reproducible: the release notes link to how to build the same file yourself.

## Files it writes

DingusPPC writes these files to the folder it is started from:

| File | Contents |
|---|---|
| `nvram.bin`, `pram.bin` | The Mac's saved settings, such as the startup disk |
| `dingusppc.log` | The emulator's log, which grows with every start |

So give each Mac its own folder, and start the emulator from that folder. Or name the folder with
`-w`, as the first option, so that the paths after it are relative to that folder:
```
DingusPPC-x86_64.AppImage -w ~/Macs/g3 -b g3.rom --hdd_img system.img
```

## Starting it without a terminal

Started without options, by double-click for example, the emulator boots a ROM named `bootrom.bin`
from the current folder. If there is none, the AppImage looks in the folder it is in itself.
No disks are attached that way, so a small script per Mac is more useful:
```
#!/bin/sh
cd ~/Macs/g3 && exec ~/Applications/DingusPPC-x86_64.AppImage -b g3.rom --rambank1_size 128 --hdd_img system.img
```

For an entry in your application menu, save this as `~/.local/share/applications/mac-g3.desktop`,
with `Exec` set to the full path of your script:
```
[Desktop Entry]
Type=Application
Name=Power Macintosh G3
Comment=Emulated with DingusPPC
Exec=/home/you/Macs/g3/start.sh
Terminal=true
Categories=System;Emulator;
```
The terminal shows messages, and the debugger if the emulator stops with an error.

To update, replace the AppImage file with the new one. [Gear Lever](https://flathub.org/apps/it.mijorus.gearlever),
[AppImageLauncher](https://github.com/TheAssassin/AppImageLauncher) and
[AppImageUpdate](https://github.com/AppImageCommunity/AppImageUpdate) can also update it in place,
downloading only the parts that changed.

## Command line

```
./DingusPPC-x86_64.AppImage --help             # the emulator's options
./DingusPPC-x86_64.AppImage list machines      # the machines it emulates
./DingusPPC-x86_64.AppImage list properties    # machine settings: memory, disks, monitor, ...
./DingusPPC-x86_64.AppImage --build-info       # versions and commits it was built from
./DingusPPC-x86_64.AppImage --appimage-help    # options of the AppImage runtime
```
`--version` is the same as `--build-info`.

## Questions

### Where do I get a ROM file?
Mac ROMs are copyrighted by Apple and cannot be included. Read the ROM from a Mac you own. The
[E-Maculation](https://www.emaculation.com/) wiki and forum help with setting up Mac emulators.

### The AppImage does not start
- Check that it is executable (see Getting started), and start it in a terminal to see its messages.
- `File does not exist: bootrom.bin` means that no ROM was given. Use `-b`.
- If it stops without a message, look at the end of `dingusppc.log`.
- AppImages need FUSE, which nearly every desktop has. Without it, run
  `./DingusPPC-x86_64.AppImage --appimage-extract-and-run`.
- A message about `GLIBC` means your distribution is older than the AppImage supports.
- `SDL_CreateWindow failed` can mean that OpenGL, which the emulator needs, does not work on your system.
- A message about a missing `.so` library means the AppImage expected your system to provide it.
  Please [report it](https://github.com/Korkman/dingusppc-appimage/issues), with your
  distribution, the message, and the output of `--build-info`.

### Something goes wrong inside the emulated Mac
That is most likely DingusPPC itself. See the
[upstream issues](https://github.com/dingusdev/dingusppc/issues).

## Building it yourself

See [BUILD.md](BUILD.md).

## License and credits

DingusPPC is licensed under the GPL, version 3 or later, and is written by the DingusPPC Development
Team. Its readme, manual, license and
[credits](https://github.com/dingusdev/dingusppc/blob/master/CREDITS.md) are also inside the
AppImage, in `usr/share/doc/dingusppc`.

## AI usage disclosure

_Applies to this repository's build scripts only, not to DingusPPC itself._

The build scripts and documentation in this repository were written with Claude (AI), under
human direction and review.

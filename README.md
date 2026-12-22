# DingusPPC AppImage

[DingusPPC](https://github.com/dingusdev/dingusppc) emulates PowerPC Macs, such as the Power
Macintosh 6100, 7500 and G3 Beige. This project packs it as an AppImage: one file that runs on
most Linux desktops, with nothing to install.

DingusPPC is experimental: upstream calls it "highly unfinished". It has no settings window: you set it
up in a configuration file or on the command line.

## What you need

- A 64-bit PC (x86_64) or 64-bit ARM computer (aarch64) running Linux with glibc 2.35 or newer.
  That includes Ubuntu 22.04 and newer, Debian 12 and newer, and current Fedora, Arch and openSUSE.
  The ARM version has only been tested in emulation so far, not on a real ARM computer.
- A ROM file of a supported Mac. The AppImage does not include one. The Power Macintosh 6100, 7500
  and G3 Beige work best.
- A disk, CD or floppy image to start from. According to the upstream manual, Mac OS 7.1.2 to
  9.2.2 and Mac OS X 10.0 to 10.3 work, though not every system runs on every machine.

## Getting started

1. Download the latest AppImage for your computer:
   - Intel or AMD:
     [DingusPPC-x86_64.AppImage](https://github.com/Korkman/dingusppc-appimage/releases/latest/download/DingusPPC-x86_64.AppImage)
   - ARM:
     [DingusPPC-aarch64.AppImage](https://github.com/Korkman/dingusppc-appimage/releases/latest/download/DingusPPC-aarch64.AppImage)

   `uname -m` prints which one you need. The rest of this page uses the x86_64 name.

   Every new upstream release gets an AppImage here within about an hour, with the same version
   name; older ones are on the [releases page](https://github.com/Korkman/dingusppc-appimage/releases).
2. Make it executable, either in your file manager (Properties → Permissions) or in a terminal:
   ```
   chmod +x DingusPPC-x86_64.AppImage
   ```
3. Move it to a folder of its own, such as `~/Macs`, because its files will appear next to it.
4. Start it once, by double-click or with `./DingusPPC-x86_64.AppImage`. It stops, because it has no ROM
   yet, but creates the configuration file `dingusppc.conf` next to the AppImage.
5. Put the ROM and disk images in the same folder. `dingusppc.conf` expects a ROM named `bootrom.bin` and a
   hard disk image named `system.dsk`. Name your files like that, or change the names in the file. To
   start from a CD, set `cdr_img`, too:
   ```
   bootrom = bootrom.bin
   hdd_img = system.dsk
   cdr_img = install.iso
   ```
   Without a hard disk image, put a `#` before the `hdd_img` line.
6. Start it again.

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

## The configuration file

The AppImage reads `dingusppc.conf` from the folder it is in, wherever you start it from. The file lists
the settings with a description, its default and its valid values for each machine. Most are
commented out at first, so the emulator's defaults apply. To change one, remove the `#` and set the
value. Only these are set: `bootrom` and `hdd_img`, the names of the ROM and the hard disk image;
`mon_id`, a 17-inch multiscan monitor; `ram`, the memory size in MiB; and `realtime`, which
keeps double clicks and key repeat at their normal pace. `--deterministic` on the
command line turns `realtime` off again.

- Any long option of the emulator works: `--hdd_img system.dsk` on the command line is
  `hdd_img = system.dsk` in the file, and a switch like `--realtime` is `realtime = on`.
- `ram` is an option of the AppImage, also as `--ram 256` on the command line. It is the total memory in
  MiB. 16, 32, 64, 128 and 256 work for most machines. If `machine` is set, too, others such as 192 on a
  G3 work as well. See [RAMBANKS.md](RAMBANKS.md) for details and other RAM layouts.
- Options on the command line take precedence over the file. `--cdr_img other.iso` replaces its
  `cdr_img` for one start.
- Relative paths start at the configuration file's folder. `~` does not work in the file.
- That goes for the other options on the command line too: they do not start at your current folder.
  Give full paths there, for example `--cdr_img "$PWD/install.iso"`.

The AppImage creates the file only if it is missing, and never changes it. After an update, compare
your file with the new version's defaults, which `--default-config` prints and
`--create-config FILE` writes to a new file. It does not overwrite existing files. To start over, delete
the file.

The emulator keeps these files in the configuration file's folder, too:

| File | Contents |
|---|---|
| `nvram.bin`, `pram.bin` | The Mac's saved settings, such as the startup disk |
| `dingusppc.log` | The emulator's log, which grows with every start |

### Another configuration file, or several Macs

`--config` names another configuration file, which is created if it is missing. Its folder must exist:
```
./DingusPPC-x86_64.AppImage --config ~/Macs/g3/dingusppc.conf
```
The environment variable `DPPC_CONFIG` does the same. `--config` takes precedence over it. Relative
names start at your current folder.

Give each Mac a folder of its own. Two configuration files in one folder would share the saved settings
in `nvram.bin` and `pram.bin`.

### Portable folders

The AppImage and its files can move to another place or computer together. To keep the files out of the
AppImage's own folder, create a portable folder for them:
```
./DingusPPC-x86_64.AppImage --appimage-portable-home
```
This creates `DingusPPC-x86_64.AppImage.home`, and `dingusppc.conf` is then in
`.config/dingusppc-appimage` in there. With `--appimage-portable-config`, it is in
`DingusPPC-x86_64.AppImage.config/dingusppc-appimage`. `--config` and `DPPC_CONFIG` take precedence.

## Starting it without a terminal

Once `dingusppc.conf` names a ROM and disks, a double-click starts the Mac. For several Macs, write a
small script for each:
```
#!/bin/sh
exec ~/Applications/DingusPPC-x86_64.AppImage --config ~/Macs/g3/dingusppc.conf
```

For an entry in your application menu, save this as `~/.local/share/applications/mac-g3.desktop`,
with `Exec` set to the full path of the AppImage or your script:
```
[Desktop Entry]
Type=Application
Name=Power Macintosh G3
Comment=Emulated with DingusPPC
Exec=/home/you/Applications/mac-g3.sh
Terminal=true
Categories=System;Emulator;
```
The terminal shows messages, and the debugger if the emulator stops with an error.

To update, replace the AppImage file with the new one. [Gear Lever](https://flathub.org/apps/it.mijorus.gearlever),
[AppImageLauncher](https://github.com/TheAssassin/AppImageLauncher) and
[AppImageUpdate](https://github.com/AppImageCommunity/AppImageUpdate) can also update it in place,
downloading only the parts that changed. Gear Lever and AppImageLauncher
move the AppImage to their own folder, and it then looks for `dingusppc.conf` there: move your files along, or
use `--config`.

## Command line

```
./DingusPPC-x86_64.AppImage --help             # the emulator's options
./DingusPPC-x86_64.AppImage list machines      # the machines it emulates
./DingusPPC-x86_64.AppImage list properties    # machine settings: memory, disks, monitor, ...
./DingusPPC-x86_64.AppImage --default-config   # print the default configuration file
./DingusPPC-x86_64.AppImage --create-config g3.conf   # write it to a new file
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
- `File does not exist` means the ROM was not found. Relative paths start at the folder of
  `dingusppc.conf` (see The configuration file). If it names `bootrom.bin`, give your ROM
  that name or set `bootrom` in `dingusppc.conf`.
- `could not open image file` means a disk image was not found. Set `hdd_img` in `dingusppc.conf`, or put a `#`
  before it if you have none.
- If it stops without a message, look at the end of `dingusppc.log`, next to `dingusppc.conf`.
- `cannot create ... dingusppc.conf` means the AppImage is in a folder you cannot write to. Move it, or use
  `--config`.
- AppImages need FUSE, which nearly every desktop has. Without it, run
  `./DingusPPC-x86_64.AppImage --appimage-extract-and-run`.
- A message about `GLIBC` means your distribution is older than the AppImage supports.
- `Exec format error` or `cannot execute binary file` means you have the AppImage for the
  other kind of processor (see Getting started).
- `SDL_CreateWindow failed` can mean that OpenGL, which the emulator needs, does not work on your system.
- A message about a missing `.so` library means the AppImage expected your system to provide it.
  Please [report it](https://github.com/Korkman/dingusppc-appimage/issues), with your
  distribution, the message, and the output of `--build-info`.

### The Mac forgets the time I set
The Mac's clock is set to your computer's date and local time at every start. A time set inside the Mac
only lasts until the emulator is closed. To start at another date, set `start-date` in `dingusppc.conf`.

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

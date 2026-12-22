# RAM sizes and banks

<!-- Made by scripts/make-config.py --rambanks. Change the text there. -->

Most of the time, `ram` in `dingusppc.conf` (or `--ram` on the command line) is all you need. It is the
total memory in MiB, which the AppImage divides among the RAM banks of the emulated Mac. A bank is
roughly a memory slot of the real Mac.

## Sizes for `ram`

If `machine` is set, too, these sizes work. Others are refused:

| Machine | Total MiB |
|---|---|
| `imacg3` | 16, 32, 64, 128, 256, 512, 1024 |
| `pippin` | 5, 6, 7, 9, 10, 13, 14, 17, 21, 22, 25, 29, 37 |
| `pm5400`, `pm6400` | 4 to 120 in steps of 4, some larger sizes up to 160 |
| `pm5500`, `pm6500`, `tam` | 4, 8, 12, 16, 20, 24, 32, 36, 40, 48, 64, 68, 72, 80, 96, 128 |
| `pm6100`, `pm7100`, `pm8100` | 4, 8, 16, 32, 64, 128, 256 |
| `pm7200` | 4 to 120 in steps of 4, some larger sizes up to 512 |
| `pm7300`, `pm7500`, `pm7600`, `pm8500`, `pm8600`, `pm9500`, `pm9600` | 4 to 1144 in steps of 4, some larger sizes up to 1536 |
| `pmg3dt`, `pmg3twr` | 8 to 112 in steps of 8, some larger sizes up to 1024 |
| `pmg3nw` | 8 to 240 in steps of 8, some larger sizes up to 1024 |

- The memory is divided into two equal banks if possible. Otherwise each bank gets the largest size
  that still fits: `ram = 192` on a `pmg3dt` is 128 + 64.
- `pm6100`, `pm7100` and `pm8100` have another 8 MiB built in.
- Without `machine`, the AppImage does not know the Mac, because only the emulator recognizes it from the
  ROM. Then `ram` can be 4, 8, 16, ... 1024 for two equal banks, or 12, 24, 48, ... 768 for a large and a
  small one. If that does not suit the Mac, it either does not start, or logs an error and uses the
  emulator's default.

## Setting the banks yourself

For any other layout, remove `ram` and set the size of each bank in MiB, for example:
```
rambank1_size = 64
rambank2_size = 64
rambank3_size = 64
```

- Use either `ram` or `rambank` settings. Both together are an error.
- On the command line (`--rambank1_size=64`), they replace `ram` from the file.
- Banks that are not set have the emulator's default, which is not always 0.
- `pm6100`, `pm7100` and `pm8100` do not start if bank 2 is set to another size than bank 1. `imacg3` needs
  the same size in both, too.
- Bank 0 is memory on the logic board.

The banks of each machine:

| Machine | Banks | Default | Possible sizes |
|---|---|---|---|
| `imacg3` | 1 to 2 | 128 | 8, 16, 32, 64, 128, 256, 512 |
| `pippin` | 1 | 4 | 4 |
|  | 2 | 1 | 1 |
|  | 3 to 4 | 0 | 0, 1, 4, 8, 16 |
| `pm5400`, `pm6400` | 1 | 32 | 4, 8, 16, 32 |
|  | 2 to 5 | 0 | 0, 4, 8, 16, 32 |
| `pm5500`, `pm6500`, `tam` | 0 | 0 | 0, 4, 8, 16, 32 |
|  | 1 | 32 | 4, 8, 16, 32, 64 |
|  | 2 | 0 | 0, 4, 8, 16, 32, 64 |
| `pm6100`, `pm7100`, `pm8100` | 1 to 2 | 0 | 0, 2, 4, 8, 16, 32, 64, 128 |
| `pm7200` | 1 | 8 | 4, 8, 16, 32, 64, 128 |
|  | 2 to 4 | 0 | 0, 4, 8, 16, 32, 64, 128 |
| `pm7300`, `pm7500`, `pm7600`, `pm8500`, `pm8600`, `pm9500`, `pm9600` | 0 | 0 | 0, 4, 8, 16, 32, 64, 128 |
|  | 1 | 16 | 4, 8, 16, 32, 64, 128 |
|  | 2 to 12 | 0 | 0, 4, 8, 16, 32, 64, 128 |
| `pmg3dt`, `pmg3twr` | 1 | 256 | 8, 16, 32, 64, 128, 256, 512 |
|  | 2 to 3 | 0 | 0, 8, 16, 32, 64, 128, 256, 512 |
| `pmg3nw` | 1 | 256 | 8, 16, 32, 64, 128, 256, 512 |
|  | 2 to 4 | 0 | 0, 8, 16, 32, 64, 128, 256, 512 |

The layouts are defined in `machines/machine*.cpp` of the emulator, see
[its source code](https://github.com/dingusdev/dingusppc/tree/master/machines).

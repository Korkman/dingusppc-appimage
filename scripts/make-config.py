#!/usr/bin/python3
"""Prints the AppImage's default configuration file.

That is the TEMPLATE, with its @...@ lines replaced by every machine property the emulator knows, with
its defaults and valid values per machine. These come from the emulator itself, so the file always
matches the version built.

Also writes RAM_BANKS, the table AppRun uses to divide the memory size among the RAM banks. A line has
the machine, the rule (equal: only two equal banks, any: any banks), the largest total in MB, and for
each bank from 1 on its possible sizes, the largest first.

With --rambanks, prints RAMBANKS.md instead, the documentation of the RAM banks.

Usage: make-config.py DINGUSPPC TEMPLATE RAM_BANKS
       make-config.py --rambanks DINGUSPPC
"""
import os
import re
import subprocess
import sys
import tempfile

# Properties set in the default file, and notes on some.
PRESETS = {'hdd_img': 'system.dsk', 'mon_id': 'Multiscan17in'}
SEVERAL = 'On SCSI, separate several images with a colon (:). An IDE drive takes one.'
# The emulator does not list the settings of cards in slots, and their defaults only with a window open.
ATI = 'imacg3, pmg3dt, pmg3twr and pmg3nw have this setting, too. It belongs to their ATI graphics card.'
HINTS = {
    'hdd_img': [SEVERAL, 'The emulator stops if the file is missing: put a # before the line to start '
                         'without a hard disk.'],
    'hdd_img2': [SEVERAL],
    'cdr_img': [SEVERAL],
    'cdr_img2': [SEVERAL],
    'mon_id': [ATI],
    'gfxmem_size': [ATI],
}
# Descriptions of properties that the emulator does not describe.
EXTRA_HELP = {'hdd_config': 'hard disk device path in [bus]:[device#] format'}

# The sections: placeholder in the template, title, patterns. Each property goes to the first pattern it
# matches, in the order of the patterns.
SECTIONS = [
    ('@DISKS@', 'Disks', ['hdd_img', 'cdr_img', 'fdd_img', 'fdd_', '(hdd|cdr)_']),
    ('@DISPLAY@', 'Monitor', ['mon_id']),
    ('@MEMORY@', 'Memory', ['rambank', 'gfxmem']),
    ('@OTHER@', 'Expansion slots', ['pci|vci|pds']),
    ('@OTHER@', 'Other hardware', ['.']),
]

# Not printed by the emulator, but in its source code: machines that need equal banks. And the 1 GB
# limit of the G3 memory controller.
EQUAL_BANKS = {'pm6100', 'pm7100', 'pm8100', 'imacg3'}
RAM_LIMITS = {'pmg3dt': 1024, 'pmg3twr': 1024, 'pmg3nw': 1024}

RAM_SETTING = '''\
# Total RAM in MiB: sizes like 16, 32, 64, 128 and 256 work for most machines.
# For complex RAM layouts, see https://github.com/Korkman/dingusppc-appimage/blob/main/RAMBANKS.md
ram = 128
'''

RAMBANKS_INTRO = '''\
# RAM sizes and banks

<!-- Made by scripts/make-config.py --rambanks. Change the text there. -->

Most of the time, `ram` in `dingusppc.conf` (or `--ram` on the command line) is all you need. It is the
total memory in MiB, which the AppImage divides among the RAM banks of the emulated Mac. A bank is
roughly a memory slot of the real Mac.

## Sizes for `ram`

If `machine` is set, too, these sizes work. Others are refused:

'''

RAMBANKS_RULES = '''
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

'''

RAMBANKS_OUTRO = '''
The layouts are defined in `machines/machine*.cpp` of the emulator, see
[its source code](https://github.com/dingusdev/dingusppc/tree/master/machines).
'''


def fail(message):
    sys.exit(f'make-config: {message}')


def wrap(text, prefix):
    """TEXT in lines of up to 100 characters. Lines after the first are indented further."""
    lines = []
    line = prefix
    empty = True
    for word in text.split(' '):
        if not empty and len(line) + 1 + len(word) > 100:
            lines.append(line)
            line = prefix + '  '
            empty = True
        line += word if empty else ' ' + word
        empty = False
    return '\n'.join(lines + [line]) + '\n'


def natural(name):
    """Sort key that puts rambank10 after rambank9."""
    return re.sub(r'\d+', lambda m: m[0].zfill(4), name)


def group_by(items, key):
    """The items in lists by their key, in order of appearance. Items without a key are left out."""
    groups = {}
    for item in items:
        value = key(item)
        if value:
            groups.setdefault(value, []).append(item)
    return groups


class Emulator:
    """What the emulator tells about its machines and their properties."""

    def __init__(self, exe):
        self.exe = exe
        self.machines = []
        self.help = {}       # property: description
        self.valid = {}      # property: {machine: valid values}
        self.defaults = {}   # property: {machine: default}
        self.read_machines_and_properties()
        self.read_defaults()

    def run(self, *args, **options):
        """The emulator's output. Its exit status is not checked: it fails on purpose without video."""
        return subprocess.run([self.exe, *args], stdout=subprocess.PIPE, text=True, check=False,
                              **options).stdout.splitlines()

    def read_machines_and_properties(self):
        ids = {}    # by description
        for line in self.run('list', 'machines'):
            if m := re.match(r'\s*(\S+)\t+(.+?)\s*$', line):
                self.machines.append(m[1])
                ids[m[2]] = m[1]
        if not self.machines:
            fail('no machines found')

        # The first of two properties with one name counts, as in the emulator.
        machine = prop = None
        for line in self.run('list', 'properties'):
            if m := re.match(r'(\S.*) supported properties:', line):
                machine = ids.get(m[1]) or fail(f'unknown machine {m[1]}')
            elif m := re.match(r'\s*Valid values: (.*?)\s*$', line):
                self.valid.setdefault(prop, {}).setdefault(machine, m[1])
            elif m := re.match(r'\s*(\S+)\t\t(.*?)\s*$', line):
                prop = m[1]
                self.help[prop] = self.help.get(prop) or m[2] or EXTRA_HELP.get(prop, '')

    def read_defaults(self):
        """The emulator prints a machine's defaults before it opens a window. Without a video driver it
        then stops. It needs a ROM file, but not a real one when the machine is given."""
        with tempfile.TemporaryDirectory() as directory:
            with open(os.path.join(directory, 'zero.rom'), 'wb') as rom:
                rom.truncate(4 << 20)
            for machine in self.machines:
                for line in self.run('-b', 'zero.rom', '-m', machine, cwd=directory,
                                     env={**os.environ, 'SDL_VIDEODRIVER': 'none'}):
                    if m := re.match(r'\s*(\w+) : (.*?)\s*$', line):
                        self.defaults.setdefault(m[1], {}).setdefault(machine, m[2])

    def values(self, prop, machine):
        """Default and valid values of a property, as text. None if the machine does not have it."""
        valid = self.valid[prop].get(machine)
        if valid is None:
            return None
        default = self.defaults.get(prop, {}).get(machine)
        if default is None:
            fail(f'no default of {prop} for {machine}')
        valid = valid.removesuffix(', ON, OFF').replace("'', ", '', 1).replace("'", '')
        return f'default {default or "none"}' + ('' if valid == 'Any' else f'; valid: {valid}')

    def names(self, machines):
        return 'all machines' if len(machines) == len(self.machines) else ', '.join(machines)


def setting(prop):
    """The line that sets a property: commented out, unless the default file sets it."""
    return f'{prop} = {PRESETS[prop]}\n' if prop in PRESETS else f'#{prop} =\n'


def property_block(emulator, prop):
    """Comment and setting of one property. Machines with the same values share a line."""
    text = emulator.help[prop]
    out = wrap(f'{prop}: {text}' if text else prop, '# ')
    for hint in HINTS.get(prop, []):
        out += wrap(hint, '# ')
    groups = group_by(emulator.machines, lambda machine: emulator.values(prop, machine))
    for values, machines in groups.items():
        out += wrap(f'{emulator.names(machines)}: {values}', '#   ')
    return out + setting(prop)


def bank_rows(emulator, machine):
    """The RAM banks of a machine, as (banks, default, valid sizes). Consecutive banks with the same
    values share a row."""
    runs = []    # [first bank, last bank, values]
    for prop in sorted(emulator.valid, key=natural):
        if not prop.startswith('rambank') or emulator.values(prop, machine) is None:
            continue
        m = re.fullmatch(r'rambank(\d+)_size', prop) or fail(f'unexpected property {prop}')
        bank = int(m[1])
        values = (emulator.defaults[prop][machine], emulator.valid[prop][machine])
        if runs and runs[-1][1] == bank - 1 and runs[-1][2] == values:
            runs[-1][1] = bank
        else:
            runs.append([bank, bank, values])
    return tuple((str(first) if first == last else f'{first} to {last}', *values)
                 for first, last, values in runs)


def ram_banks(emulator, machine):
    """The possible sizes of each bank from 1 on, the largest first, and the largest total."""
    banks = []
    while valid := emulator.valid.get(f'rambank{len(banks) + 1}_size', {}).get(machine):
        banks.append(sorted(map(int, valid.split(', ')), reverse=True))
    if machine in EQUAL_BANKS:
        banks = banks[:2]
    largest = sum(sizes[0] for sizes in banks)
    return banks, min(largest, RAM_LIMITS.get(machine, largest))


def ram_totals(emulator, machine):
    """All memory sizes that a machine can have, as text."""
    banks, largest = ram_banks(emulator, machine)
    if machine in EQUAL_BANKS:
        sums = {2 * size for size in banks[0]}
    else:
        sums = {0}
        for sizes in banks:
            sums = {total + size for total in sums for size in sizes}
    totals = sorted(total for total in sums if 0 < total <= largest)
    if len(totals) <= 24:
        return ', '.join(map(str, totals))
    step = last = totals[0]
    while last + step in totals:
        last += step
    larger = f', some larger sizes up to {largest}' if last < largest else ''
    return f'{step} to {last} in steps of {step}{larger}'


def rambanks_document(emulator):
    """RAMBANKS.md. Machines with the same values share rows of its tables."""
    def names(machines):
        return ', '.join(f'`{machine}`' for machine in machines)

    out = RAMBANKS_INTRO + '| Machine | Total MiB |\n|---|---|\n'
    groups = group_by(emulator.machines, lambda machine: ram_totals(emulator, machine))
    for totals, machines in groups.items():
        out += f'| {names(machines)} | {totals} |\n'
    out += RAMBANKS_RULES + '| Machine | Banks | Default | Possible sizes |\n|---|---|---|---|\n'
    groups = group_by(emulator.machines, lambda machine: bank_rows(emulator, machine))
    for rows, machines in groups.items():
        cell = names(machines)
        for row in rows:
            out += f'| {cell} | {" | ".join(row)} |\n'
            cell = ''
    return out + RAMBANKS_OUTRO


def sections(emulator):
    """The text for each placeholder of the template."""
    texts = {'@MACHINES@': wrap(', '.join(emulator.machines), '#   ')}
    remaining = sorted(emulator.valid, key=natural)
    for placeholder, title, patterns in SECTIONS:
        blocks = []
        for pattern in patterns:
            props = [prop for prop in remaining if re.match(pattern, prop)]
            remaining = [prop for prop in remaining if prop not in props]
            if pattern == 'rambank':
                blocks.append(RAM_SETTING)    # the banks themselves are in RAMBANKS.md
            else:
                blocks += [property_block(emulator, prop) for prop in props]
        if blocks:
            before = texts[placeholder] + '\n' if placeholder in texts else ''
            texts[placeholder] = f'{before}### {title} ###\n\n' + '\n'.join(blocks)
    return texts


def main():
    if len(sys.argv) == 3 and sys.argv[1] == '--rambanks':
        sys.stdout.write(rambanks_document(Emulator(os.path.abspath(sys.argv[2]))))
        return
    if len(sys.argv) != 4:
        sys.exit('Usage: make-config.py DINGUSPPC TEMPLATE RAM_BANKS\n'
                 '       make-config.py --rambanks DINGUSPPC')
    exe, template, table = map(os.path.abspath, sys.argv[1:])
    emulator = Emulator(exe)

    with open(table, 'w', encoding='utf-8') as file:
        for machine in emulator.machines:
            banks, largest = ram_banks(emulator, machine)
            rule = 'equal' if machine in EQUAL_BANKS else 'any'
            print(machine, rule, largest, *(','.join(map(str, sizes)) for sizes in banks), file=file)

    texts = sections(emulator)
    with open(template, encoding='utf-8') as file:
        for line in file:
            if re.fullmatch(r'@[A-Z]+@\n', line):
                line = texts.pop(line.strip(), None) or fail(f'nothing for {line.strip()}')
            sys.stdout.write(line)
    if texts:
        fail(f'not in the template: {" ".join(texts)}')


if __name__ == '__main__':
    main()

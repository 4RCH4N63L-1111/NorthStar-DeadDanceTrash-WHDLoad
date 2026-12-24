# Dead Dance Trash (NorthStar, 1990) – WHDLoad install

A [WHDLoad](https://www.whdload.de) install of **Dead Dance Trash** (the "Dead
Dance Thrash Demodisk") by NorthStar: code Flysry, music Moby, graphics
Lecostrike and Raistlin. It runs the trackloading demo from hard disk and fixes
the self-modifying code and timing that stopped it working properly on anything
faster than a 68000.

[![Dead Dance Trash running: click to watch the whole demo on YouTube](DeadDanceTrash.gif)](https://www.youtube.com/watch?v=cEBUMMXl6cE)

*Click the animation to watch the whole demo on YouTube (video by arps' Mostly Demoscene).*

## Installing

You need the original Dead Dance Trash disk; it is not included here.

1. **Download** [DeadDanceTrash-Install.lha](https://github.com/4RCH4N63L-1111/NorthStar-DeadDanceTrash-WHDLoad/raw/main/DeadDanceTrash-Install.lha)
   (21 KB) and copy it to your Amiga.
2. **Unpack** it, for example in a Shell:

   ```
   lha x DeadDanceTrash-Install.lha RAM:
   ```

   This creates the drawer `DeadDanceTrash Install`, with its own icon, holding
   the installer, the slave, the demo icon, the ReadMe and the slave source.
3. **Start the installer**: open the drawer and double-click **Install**. Choose
   where the demo should go; a drawer called `DeadDanceTrash` is created there.
4. **Insert the original disk** in DF0: when asked. DIC (from the WHDLoad
   package) reads the whole disk into the file `Disk.1`. The disk has no
   AmigaDOS file system (Workbench shows it as `DF0:NDOS`), so the installer
   can't check it is the right one. To read it from another drive, start
   Install with the user level Average or Expert.
5. **Run the demo** by double-clicking the `DeadDanceTrash` icon in the new
   drawer. The demo loops forever; press **F10** to quit back to Workbench.

Requirements:

- WHDLoad 17 or newer, with DIC, in `C:` or the path
- Commodore's Installer
- Kickstart 2.0 or newer (needed by WHDLoad; on 1.3 WHDLoad doesn't load:
  "Error code 121")
- 512K chip memory for the demo plus memory for WHDLoad itself: an A500+ with
  1 MB chip is enough
- any CPU from 68000 to 68060

## What the slave changes

- the three boot stages and the ten IFF pictures load from `Disk.1` instead of
  trackdisk.device; all other operating system calls are removed
- a self-modifying jump in the effect sequencer, and another to the old level 3
  vector in the main interrupt, are replaced
- the music replayer kept its counters (speed, tick, song and pattern position,
  DMA mask, break flag) inside its own instructions; they are now read as data,
  so the music plays at the right speed with caches and on a 68060
- main loops waited for one raster line and ran several times per frame on fast
  CPUs; they now run as often as on a 68000, including the two places where a
  68000 calls a short delay routine several times per frame (the intro texts and
  the picture display)
- blitter registers were written while the blitter was still busy; waits added
- the frame loop and blitter fixes are used only on a 68020 or better: a 68000
  runs the original code, so it has exactly the original timing
- the interrupt acknowledge directly before RTE is fixed (double interrupts on
  68040/68060)
- the picture at the end of the intro stays on screen for 4 seconds, as long as
  the original took to load the next part from floppy
- a keyboard handler for the quit key (the demo never reads the keyboard)

Every patch is documented in [`src/DeadDanceTrash.s`](src/DeadDanceTrash.s).

## Tested

FS-UAE 3.2.35 with WHDLoad 20.1, started from the Shell, run into the main part
and quit with F10:

| Kickstart | Machine | CPU | Memory | Result |
|---|---|---|---|---|
| 2.04 (37.175) | A500+ (cycle-exact) | 68000 | 1 MB chip only | ok |
| 3.1 (40.068) | A1200 (cycle-exact) | 68020 | 2 MB chip + 4 MB fast | ok |
| 3.1 (40.068) | A1200 | 68060 | 2 MB chip + fast | ok |
| 3.1 (40.070) | A4000 | 68040 | 2 MB chip + fast | ok |
| 3.1 (40.070) | A4000 | 68060 | 2 MB chip + fast | ok |
| 1.3 (34.005) | A500, A2000 with 8 MB fast | 68000 | | WHDLoad doesn't load (error 121) |

The sound was recorded from the emulator and compared with the original disk on
a cycle-exact A500: on a 68000 and on a 68060 both tunes have the original
length and speed, and every part of the demo lasts as long as on the original,
to within a second.

The whole installation was run on Workbench 3.1 (A1200, Kickstart 3.1,
Installer 44.10): the archive was made with LhA 2.15, Install started from its
icon, DIC read the original disk in DF0: into a `Disk.1` identical to the
original, the demo started from the installed icon, and F10 returned to
Workbench.

Not tested: Kickstart 3.2 and 3.9, installing from an ADF or another drive.

## Building

The slave is assembled with [vasm](http://sun.hasenbraten.de/vasm/) (Motorola
syntax). Copy the `Include` files from the WHDLoad developer package into
`src/include`, then:

```sh
make               # the slave, copied into the install package
make icons         # the Workbench icons (src/mkicons.py)
make disk          # copies the original ADF to DeadDanceTrash/Disk.1
```

`DeadDanceTrash/` is the ready-installed drawer (add `Disk.1`),
`DeadDanceTrash Install/` the install package that is in the archive.

## Credits

Dead Dance Trash is by NorthStar. WHDLoad and DIC are by Bert Jahn (Wepl), the
Installer script is WHDLoad's install template. This install is by
4RCH4N63L-1111.

# Maelstrom X16

A Commander X16 port of **Maelstrom**, the classic Macintosh asteroids game, written in
[Prog8](https://github.com/irmen/prog8). It runs at the original 640x480 with the original
artwork, sounds and game rules.

Maelstrom was written by Andrew Welch of Ambrosia Software (1992). Its source was released
under the GNU GPL as Maelstrom 3.0, the SDL port by Sam Lantinga, and the artwork under the
Creative Commons Attribution licence. This port starts from
[Richard Schneider's fork](https://github.com/richardjs/Maelstrom) of that SDL port; the
unmodified SDL version lives at [libsdl-org/Maelstrom](https://github.com/libsdl-org/Maelstrom).

## Playing

You need the X16 emulator (R48 or later) or a real Commander X16, and the files in `bin/`.

```
cd bin
x16emu -ram 1024 -prg maelstrom.prg -run
```

With 1 MB or more of banked RAM (`-ram 1024` or `-ram 2048`) every sound is loaded at the
original quality. On a 512 KB machine the game runs with a smaller set of the most important
sounds.

Default keys (change them with **C** on the title screen):

| Key | Action |
| --- | --- |
| Left / Right | turn |
| Up | thrust |
| Tab | fire |
| Space | shield |
| Down | air brakes (with the power-up) |
| P | pause |
| Esc | abort the game |

SNES-style gamepads (any of pads 1-4) work alongside the keyboard, mapped like the original's
joystick support:

| Pad | Action |
| --- | --- |
| D-pad left / right | turn |
| D-pad up | thrust |
| D-pad down | air brakes (with the power-up) |
| B or Y | fire |
| A or X | shield |
| Start | pause; in the menus, Start / B / A act as Return |

Title screen: **P** play, **C** controls, **Z** zap the high scores, **A** about, **Q** quit,
**0**-**8** set the sound volume (top row or keypad). High scores are saved to `maelstrom.hi`, keys and volume to
`maelstrom.cfg`.

## Building

1. Install Prog8 (tested with 14.0) and Java.
2. `make` builds `bin/maelstrom.prg`. Set `PROG8C` if your compiler is not on the path, for
   example `make PROG8C="java -jar /usr/local/bin/prog8c-14.0-all.jar"`.
3. `make run` starts the emulator in `bin/`.

The converted game data in `bin/` is included. To regenerate it from the original files in
`orig/`, run `make assets` (Python 3 with Pillow).

## How it fits on the X16

- **Background:** layer 1 in 80x60 text mode with the T256C bit set. The 30 twinkling stars are
  single-pixel glyphs, and the status bar is text.
- **Rocks:** 4bpp, all 120 frames resident in VRAM ($00000-$0D1FF).
- **Explosions** (reduced from 23 to 15 colours), **shield** and **shots**: resident at
  $0D200-$0FDFF.
- **Everything else** (ship, thrust, enemies, mines, steel rocks, prizes, shrapnel...): 8bpp in
  banked RAM (banks 1-56), copied into 44 shared 1 KB VRAM slots ($10000-$1AFFF) when an
  object's frame changes.
- **Sprites:** 1-3 ship, shield, thrust; 4-21 your shots; 22-39 enemy shots; 40-45 status icons;
  46-127 up to 82 objects.
- **Collisions:** hit rectangles, then per-row opaque spans of the ship and of the rock, steel,
  mine, enemy, nova and vortex frames (banks 57-59), close to the original pixel-mask test.
- **Sound:** the original 4-channel priority mixer, written in assembly, feeding VERA PCM. Full
  set at 11 kHz in banks 64-113 on 1 MB+ machines, a reduced set in banks 60-63 otherwise.
- **Title pictures:** 8bpp tiles on layer 0, loaded into the rock VRAM while the menus are
  shown; starting a game reloads the game data.
- **Full-size pictures:** the splash and the three About pages have at most 7 colours, so they
  are shown at the original 512x384 as 64x64 4bpp sprites (up to 48 of them, 96 KB). The
  91-colour intro picture is shown as a 320x240 8bpp bitmap with VERA scaling the display 2x.
- **Fades:** the palette steps towards black or towards a target palette held in RAM; the
  routine is adapted from Anthony W. Henry's VIDKIT (MIT No Attribution).
- **Physics:** 12.4 fixed point at 30 logic frames per second, with the velocity, thrust and
  shot tables from the original `init.cpp`.

## Status

- [x] Ship, rocks, shots, explosions, collisions, shields, scoring, lives, waves, bonus
- [x] Sound
- [x] Title screen, high scores with name entry, controls screen, zap scores, credits
- [x] Enemy ships, homing mines, steel rocks, vortexes, novas, damaged ships, prizes,
      multipliers, bonuses
- [x] Power-ups: machine guns, air brakes, triple fire, long range, luck, shields, freeze, nova blast
- [x] Fades between screens, the Ambrosia splash and intro picture while loading, the three
      full-size About pages (with page 2's animated objects)
- [x] Gamepad support (SNES-style pads through the KERNAL)
- [x] The original fonts: Geneva 9 bold converted to an 8x16 character set (80x30 text)

## Repository layout

| Path | Contents |
| --- | --- |
| `src/` | Prog8 source (`assets.p8` is generated) |
| `tools/` | Python converter for the original Mac resource files |
| `bin/` | converted game data; the program is built here |
| `orig/` | original Maelstrom files the converter reads, with their licence notes |

## Licence and credits

Maelstrom X16 is Copyright (C) 2026 Anthony W. Henry. The program code in this repository is free software under the **GNU General Public License,
version 2** (see `LICENSE`), the same licence as the Maelstrom 3.0 source it is based on.
The game rules, tables and logic are translated from that GPL source.

The artwork, animations and sounds (in `orig/` and their converted forms in `bin/`) are
Copyright Ambrosia Software, Inc. and used under the
[Creative Commons Attribution 3.0 licence](http://creativecommons.org/licenses/by/3.0/legalcode),
as stated in `orig/COPYING`. As that file requires, `orig/Docs/` contains the
*Ambrosia Software, Inc. FAQ* and the *Maelstrom GPL press release*.

- **Original game:** Andrew Welch, Ambrosia Software, Inc. (1992-1994)
- **Animation artwork:** Ian Gilman. **Title artwork:** Mark W. Lewis.
- **GPL / SDL port:** Sam Lantinga (see `orig/CREDITS`)
- **Fork this port starts from:** Richard Schneider
- **Commander X16 port:** written by Claude (Anthropic), directed by Anthony W. Henry, 2026

This port is not supported by or affiliated with Ambrosia Software.

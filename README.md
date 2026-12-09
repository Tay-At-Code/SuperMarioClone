<div align="center">

# 🍄 SUPER MARIO ENGINE

**A 16-bit side-scrolling platformer written entirely in x86 Assembly**

`NASM` • `DOSBox` • `VGA Mode 13h` • `Real Mode .COM`

*EL2003 – Computer Organization and Assembly Language*
*National University of Computer & Emerging Sciences – Chiniot-Faisalabad Campus*
*BS(AI) 3A – Fall 2026 Semester Project*

</div>

---

## 📌 About the Project

Super Mario Engine is a single-player platform game built from scratch with **no libraries, no game engine and no high-level code**. Everything the player sees and touches is written by our team in assembly: the screen, the keyboard, the clock, every sprite and every rule.

Mario runs, jumps and stomps across a scrolling 60-tile level. He collects coins and mushrooms, fights Goombas and Koopa Troopas, and has to touch the flag pole before he runs out of lives or time.

**Course:** EL2003 – COAL | **Instructor:** Mr. Hassan Sami
---

## 👥 Team and Work Division

| Part | Member | Roll No. | Manual modules |
|------|--------|----------|----------------|
| **Part 1** | **Ali Zeeshan** | 25F-0026 | Modules 1, 2, 5, 7, 8, 14 + drawing library (parts of 4 and 13) |
| **Part 2** | **Tayyab Atta** | 25F-0003 | Modules 3 (logic), 6, 9, 10, 12 (blocks), 13 (score logic), 15 |
| **Part 3** | **Wahaaj Humayun** | 25F-0100 | Modules 4 (art), 11, 12 (mushroom), 3 (tiles + level map), 13 (HUD drawing) |

The work was split by **what is connected to what**, not by position in the file. Each person's procedures are spread across the source file, and every procedure has a comment block saying what it does.

### 🔧 Part 1: Engine, Drawing Library and Screens (Ali Zeeshan, 25F-0026)
- **Startup and exit:** `main` (video mode, hooks, game loop, clean exit with vectors restored).
- **Interrupts:** `isr8` (timer, INT 08h, 30 ticks per second), `isr9` (keyboard, INT 09h, key-state table, E0h handling), `waittick`.
- **State machine:** `tick` with the `statetab` jump table, and the states `stTitle`, `stPlay`, `stPause`, `stDone`, `stExit`.
- **Drawing library:** `clrscr` (REP STOSW), `flip` (REP MOVSW), `fillrect`, `putpixel`, `drawsprite` (mirroring and clipping), `putch`, `drawstr`, `putstr`, `putnum`, `putnuma`, `setpal`.
- **Screens:** `drawTitle`, `drawLife`, `drawOver`, `drawDone`, `drawPause`, `drawPausedScene` and the `draw` dispatcher.
- **Sound:** `sound` (PC speaker).

### 🏃 Part 2: Mario, Collision, Score and Game Flow (Tayyab Atta, 25F-0003)
- **Collision:** `GetTile`, `solid`, `boxHit`, `mbox`, `ovl` (rectangle overlap), `setHB` (Mario hit box), `snapfloor`.
- **Mario:** `updMario` (acceleration, friction, run, jump, variable jump height, gravity, X-then-Y movement, coins, flag pole) and `updCam` (camera rules of Section 5.3).
- **Blocks:** `trigger` (brick, "?" coin block, "?" mushroom block).
- **Health and death:** `hurt`, `die`, `die_hit`, `die_pit`.
- **Score, coins and lives:** `add_score` (32-bit ADD/ADC), `stompPts` (stomp chain), `addCoin`, `addlife`, `putscore`, `startPop`, `updPop`.
- **Game flow:** `newGame`, `resetLevel` (REP MOVSW), `playFrame` (the frame order of Section 5.13), and the states `stDying`, `stLife`, `stWin`.

### 👾 Part 3: Enemies, Items, Scene and Art (Wahaaj Humayun, 25F-0100)
- **Enemy AI:** `updEn` (Goomba and Koopa walking, turning, activation, removal, shell states, kick grace, shell kills) and `updEnMario` (stomp or hurt, kick).
- **Items:** `updMush` (mushroom movement, falling, collecting).
- **Scene drawing:** `drawtile`, `drawmario`, `drawenemy`, `drawcloud`, `drawbush`, `drawdeco`, `drawcastle`, `drawpops` and `drawscene` (the whole game picture and HUD).
- **Data and art:** sprite pixel art, palette colours, the 60 x 12 level map `map0`, the enemy list `EN` and scenery positions.

### 🔗 How the parts connect

| Caller | Calls | Examples |
|--------|-------|----------|
| Part 1 | Part 2 | `stTitle` → `newGame`, `stPlay` → `playFrame`, `drawOver` → `putscore` |
| Part 1 | Part 3 | `drawTitle` → `drawtile`, `drawmario`, `drawenemy`; `draw` → `drawscene` |
| Part 2 | Part 1 | every sound effect → `sound`; Mario reads the `keys[]` table |
| Part 2 | Part 3 | `playFrame` → `updEn`, `updMush`, `updEnMario` |
| Part 3 | Part 1 | all drawing → `fillrect`, `putpixel`, `drawsprite`, `putch`, `putnum` |
| Part 3 | Part 2 | `updEn`, `updMush`, `updEnMario` → `solid`, `ovl`, `setHB`, `stompPts`, `hurt`, `add_score` |

---

## 🎮 Controls

| Key | Scan code | Action |
|-----|-----------|--------|
| ← / → | 4Bh / 4Dh | Move left / right |
| Left Shift | 2Ah | Run |
| Space | 39h | Jump (hold for a higher jump, no double jump) |
| ↑ / ↓ | 48h / 50h | Move the menu highlight |
| Enter | 1Ch | Select in menus, continue on end screens |
| P | 19h | Pause / resume |
| Esc | 01h | Back to title / exit from the title |

---

## 🛠️ Build and Run

**Requirements:** NASM, and DOSBox 0.74-3 or later.

```bash
# Build
nasm -f bin mario.asm -o mario.com
```

```
# Run inside DOSBox
mount c C:\path\to\project
c:
mario
```
---

## ⚠️ Deviations from the Manual

Every deviation from the manual and the reason for it:

| # | Manual says | What we did | Reason |
|---|-------------|-------------|--------|
| 1 | Positions and velocities in **8.8** fixed point | We use **12.4** fixed point (1 pixel = 16 units) | A 16-bit word in 8.8 covers only 256 pixels, but the level is 960 pixels wide. The Appendix A.5 physics constants were rescaled to 12.4 so the movement feels the same. |
| 2 | Up to **8** enemies active on screen | The enemy table holds **6** records | The level has exactly 4 Goombas and 2 Koopas (the required minimum), so 6 is enough for our level. |
| 3 | Procedures take inputs through the **stack**, not hidden globals | Stack parameters are used for `fillrect`, `putpixel`, `drawsprite`, `GetTile`, `add_score`, `startPop` and `sound`. Text routines (`drawstr`, `putnum`, `putnuma`) take their inputs from registers and small global variables. | Text drawing needs many parameters (position, colour, scale, alignment) and is called very often. Registers and globals kept the code simple. |
| 4 | Frame buffer reserved by releasing memory and allocating (INT 21h) | We use the free 64 KB segment directly after the program (`CS + 1000h`) | The manual allows "the free segment above your program". |
| 5 | Timer: hook INT 08h or INT 1Ch | INT 08h is hooked and the PIT is reprogrammed to 30 Hz, with the BIOS handler chained 18 times per second | Gives a steady 30 fps and keeps the DOS clock correct. |
| 6 | Text from BIOS output or own bitmap font | We copy the BIOS 8x8 ROM font into our own buffer and draw it with our own routines at any scale | The text is drawn into the frame buffer without flicker. |
---

## 🌟 Bonus Features
- ✅ Walking animation
- ✅ Score pop-ups above the action
- ✅ Coin pop out of "?" blocks and mushroom rising out of the block
- ✅ "Hurry" blink when time is below 100
- ✅ PC speaker sound effects
---

## 🚧 Known Limitations

- Only one level (World 1-1).
- At most 6 enemies at the same time (see Deviation 2).
- Needs a fast DOSBox cycle setting (see Deviation 7).
- Sound uses the PC speaker only.

---

<div align="center">

**Made with love and coffee by**
**Ali Zeeshan • Tayyab Atta • Wahaaj Humayun**

</div>

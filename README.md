# Inside Commando

**Capcom · 1985 · Arcade World set · Main Z80 disassembly**

[Sound Z80 listing](sound/commented_commando_sound.asm) · [Inside the sound board](sound/README.md) · [Python sound player](sound/player/README.md)

The first four map bytes of Area 1 are `0E 0F 1A 20`. They describe a strip of ground 256 pixels wide and 64 pixels deep. Another 124 bytes take you all the way to the fortress.

Where are the palms that bend under the helicopter? Where is the soldier behind the first rock? And if you stop scrolling, why do the men keep coming?

Those questions lead to three different parts of the program. The easiest place to see them together is `$A570`, where the game sets up three independent pointers before play begins.

![The same opening terrain shown on its own, with palm sprites, and beneath the helicopter](docs/figures/layers.png)

| Source | Cursor in RAM | What it supplies |
|---|---|---|
| `$4000` | `$E05E` | Palm crowns and rock tops |
| `$71AE` | `$E08F` | Placed objects, including gunners, bridges, doors and ammunition |
| `$AFB1` | `$E096` | Opportunities to send in more infantry |

The terrain itself has a fourth reader at `$A65B`. All four readers use the same position in the world, but each advances according to its own rules.

**Reading guide** · [Maps](#how-an-area-fits-in-128-bytes) · [Collision](#from-a-leaf-to-a-collision-bit) · [Angles and bullets](#one-byte-for-a-full-turn) · [Enemy arrivals](#two-ways-to-bring-enemies-on-screen) · [Difficulty](#why-the-later-areas-feel-so-busy) · [Helicopter](#how-the-helicopter-moves-the-palms) · [Debugger stops](#six-useful-debugger-stops)

Addresses refer to the World main CPU. Search for an address such as `A6D1:` in the listing. A dollar sign denotes hexadecimal. Coordinates here follow the upright cabinet, with X increasing to the right and world Y increasing upwards from the bottom of the Area 1 map. The vertical scroll position is the world Y at the bottom of the window.

## How an Area fits in 128 bytes

A background tile is 16 × 16 pixels. The map designer works one level above that, choosing **64 × 64 pixel blocks** made from four rows of four tiles. Each block, sometimes called a metatile, has a one-byte number.

| Unit | Composition | Storage |
|---|---|---:|
| Tile reference | Graphic number and attribute | 2 bytes |
| Shared block definition | 4 × 4 tile references | 32 bytes |
| Strip of terrain | 4 block numbers across | 4 bytes |
| One Area | 32 strips, 256 × 2,048 pixels | **128 bytes** |
| Eight Areas | 1,024 block placements | **1 KiB** |

The board displays the middle 224 pixels. The map still describes all 256, including a 16-pixel margin on each side. Four strips cover the height of the screen. The scrolling code prepares another strip ahead of play.

![All 128 bytes of Area 1 aligned with their terrain rows. The opening four rows are enlarged on the right.](docs/figures/area-1.png)

Read the diagram **from the bottom up**. At the bottom, `$4134` supplies the four opening blocks. At the top, `$41B0` supplies `54 55 56 57`, the last row of the fortress. The block definitions have their own orientation. Within a block, the first four tile pairs form its **top** row.

### Follow the first byte

1. At `$A6C6` the Z80 reads block number `$0E` from `$4134`.
2. Five consecutive `ADD HL,HL` instructions at `$A6D1–$A6D5` multiply it by 32. Adding the base gives `$45C4 + $01C0 = $4784`.
3. The first eight bytes there are `3B 84  37 84  21 03  22 03`. Each pair supplies one tile.
4. The `LDIR` at `$A6E7` copies eight bytes at a time. For the initial destination, the four writes begin at `$F060`, `$F040`, `$F020` and `$F000`. Adding `$E0` to the low byte effectively steps backwards by 32. The next block starts eight bytes farther across.

The first pair, `3B 84`, is a useful check on a graphics decoder. Attribute bits 7–6 supply the two high bits of the tile number. Bits 5 and 4 reflect the tile horizontally and vertically in the upright picture. Bits 3–0 choose the palette. That gives tile `$23B`, palette 4, with neither reflection set.

### Where the other seven Areas live

The map reader tests bit 6 of the high scroll byte at `$A661`. This selects one of two strips. The second begins at world Y `$4000`. There is no corresponding expanse of empty map bytes in the ROM.

| Area | World Y | Map bytes, inclusive | Different blocks | Most common block |
|---:|---:|---|---:|---|
| 1 | `$0000` | `$4134–$41B3` | 58 | `$34` × 43 |
| 2 | `$0800` | `$41B4–$4233` | 39 | `$95` and `$9F` × 38 each |
| 3 | `$1000` | `$4234–$42B3` | 26 | `$41` × 41 |
| 4 | `$1800` | `$42B4–$4333` | 41 | `$34` × 54 |
| 5 | `$4000` | `$4374–$43F3` | 53 | `$34` × 44 |
| 6 | `$4800` | `$43F4–$4473` | 37 | `$9F` × 30 |
| 7 | `$5000` | `$4474–$44F3` | 34 | `$41` × 43 |
| 8 | `$5800` | `$44F4–$4573` | 40 | `$34` × 34 |

The helicopter flights occupy the intervening 64 bytes at `$4334–$4373` and the final 80 bytes at `$4574–$45C3`. The very next byte begins the block library.

**[Open all eight background maps at native resolution](docs/figures/atlas.png)**. Look halfway up Area 1. The apparent gap in the crossing has its own explanation in the [object records](#a-bridge-with-a-sprite-address).

A direct map of tile pairs would take 4,096 bytes per Area. The block map costs 128 bytes per Area **plus one shared library** of 213 × 32 bytes. Including both flight strips, the entire layout and library occupy 7,984 bytes. The equivalent 1,168 placements written out as tile pairs would take 37,376 bytes. Both totals exclude the graphics ROMs, collision data and sprite objects.

Across the two complete strips, only blocks `$0D` and `$94` go unreferenced. Block `$D4` really is used.

## From a leaf to a collision bit

Go back to the third pair of that opening block. It gives a compact example of how the game lets Joe walk close to a ragged edge.

![Block 0E with the third tile highlighted, the same tile enlarged, and its eight rows of collision bits](docs/figures/collision.png)

| Read | Result |
|---|---|
| `$4788` | `21 03` selects tile `$021`, palette 3 |
| `$6064 + $021 = $6085` | Shape number `$10` |
| `$6464 + 8 × $10 = $64E4` | `00 0F 3F FF FF FF FF FF` |

Each bit covers a **2 × 2 pixel** patch. The top row is clear. On the next row, `$0F` blocks the right half. Two pixels farther down, `$3F` blocks the right three quarters. Several different drawings can share a shape.

The player test at `$8BCF` samples a point near Joe’s feet. For a point within the tile, measured upwards from its bottom, the mask row is `7 - (y >> 1)`. The bit is `$80 >> (x >> 1)` for an unreflected tile. The code reverses the column for horizontal reflection. The shape and reflection data are already in the scrolling collision buffer when the test runs.

Shape zero is clear. The player path also distinguishes pits (`$C8–$CF`) and water (`$D0` upwards). The bullet test at `$907B` ignores values from `$C0` upwards. This is how a stretch of ground can be fatal to Joe yet allow a shot through.

## One byte for a full turn

A soldier can run in one direction and turn his gun towards Joe. The drawing code has 16 facings, while the movement code accepts a full byte. Right is `$00`, up is `$40`, left is `$80` and down is `$C0`. Adding `$80` reverses a heading. Adding `$40` turns it through a right angle. Overflow takes care of wrapping.

Two routines answer different questions. **`$6CE2` finds a heading from two positions. `$6C64` turns a heading and a speed into movement.** A scripted soldier can skip the first calculation entirely.

![The speed-one velocity pairs plotted around the direction circle, with a worked example for heading 10 hex](docs/figures/directions.png)

### Aiming without an arctangent

Suppose Joe is 64 pixels to the right and 32 pixels above a rifleman. At `$946D` the rifle code calls `$6CE2`. The routine records the signs of the differences and which axis is longer. For unequal, nonzero distances, the eight-pass division at `$6D1B` produces a fraction. The code keeps its top five fractional bits.

```text
step = floor(32 × shorter / longer)
     = floor(32 × 32 / 64)
     = 16 = $10
```

The pairs at `$6D4B` tell the routine which axis to start from and whether to add or subtract the step. In this octant it adds to `$00`. Equal distances take the diagonal shortcut at `$6D79`. Horizontal and vertical shots have their own exits.

This is a linear approximation within each eighth of a turn. The target slope is ½. A true arctangent would give about 26.6 degrees. The selected heading `$10` represents 22.5 degrees. You can see the approximation in the shot itself.

### Getting two components out of one curve

The directory at `$6E12` contains 14 pointers. Each selects 32 unsigned words describing one quadrant of motion at a particular speed. A word holds an **8.8 fixed-point** magnitude, so `$0100` means one pixel per update.

The routine adds one to the heading, wraps to eight bits, shifts right and keeps five bits. The resulting index and its five-bit complement select the two components. The quadrant decides which component goes where and which signs to apply. Index zero takes a separate path at `$6CAF` to produce an exact zero on the stationary axis.

For the example above, speed index 1 selects `$6E6E`.

| Component | Index | Word address | Value | Pixels per update |
|---|---:|---|---|---:|
| X | 8 | `$6E7E` | `$0104` | 260 / 256 |
| Y | 31 − 8 = 23 | `$6E9C` | `$0078` | 120 / 256 |

After 32 uninterrupted updates the displacement is **32½ pixels right and 15 pixels up**. The fractional parts carry into the position as the object moves. Integer truncation on every frame would lose the entire vertical component.

At this speed, all 256 heading inputs produce 128 distinct velocity pairs. The ring in the diagram plots those pairs directly from the table.

### Following Joe’s shot

At `$936F` the game searches six 32-byte records beginning at `$E200`. A full pool returns before the firing sound. On success, the code copies the heading and uses two different resolutions for the same shot.

* **Muzzle position.** At `$939B`, adding 7 and taking the upper nibble selects one of 16 signed X/Y pairs at `$93DD`. The shot starts at the drawn gun barrel.
* **Flight.** At `$93C1` the original heading goes through the shared movement routine with speed index `$0D`. The caller doubles both components. An axial shot therefore advances `2 × $029A / 256`, or about 5.20 pixels per update.
* **Range and sound.** The shot-length field starts at `$13` (19). The successful path jumps to `$8647` for sound command `$03`. The text printer at `$0E84` uses the same entry. Enemy rifles use `$04`. [Follow Joe’s shot through both CPUs](sound/README.md#follow-a-shot-across-the-board).

**One tap can ask for two shots.** When the request counter is empty, the path at `$9350` sets it to two. The first attempt is due immediately and the next four updates later. At `$9368` the code consumes a request even if the slot search failed. Watch `$E089` while firing into a wall to separate requests from live bullets.

The ordinary rifle path takes its speed from `$E0F9`. Its `$78` at `$9493` is a lifetime field. The delay between shots lives elsewhere, at `$E0F3`.

## Two ways to bring enemies on screen

The first gunner and the first running soldier look as though they belong to the same wave. Try waiting near the bottom of the map. The gunner has a fixed address in the scenery. The running soldiers can keep arriving without another pixel of ground appearing.

![Area 1 terrain with fixed object positions in turquoise and the two early recruitment targets in yellow](docs/figures/entries.png)

The dots show object origins. The horizontal lines mark recruitment targets. A target supplies a reference height for a route, so a soldier can appear above or below the line.

| | Placed objects | Regular infantry |
|---|---|---|
| First record | `$71AE` | `$AFB1` |
| Record format | Y, type, X parameter, sprite destination | Target Y, pointer to eight choices |
| Record size | 6 bytes | 4 bytes |
| Working pool | Eight slots at `$E500` | Eight slots at `$E600` |
| After a successful entry | Advance to the next object | Rotate the choice and keep the target while in range |

### A bridge with a sprite address

The object list has **235 records** followed by a two-byte `$FFFF` marker at `$7730`. The words are little-endian. Here are three of the first records.

| Address | Bytes | Interpretation |
|---|---|---|
| `$71AE` | `1A 02 2F A0 D4 FE` | Gunner at Y `$021A`, X `$A0`, sprites at `$FED4` |
| `$71B4` | `30 02 23 A1 28 FE` | Grenade box at Y `$0230`, packed X `$A1`, sprites at `$FE28` |
| `$71D8` | `11 04 1A 60 90 FE` | Bridge at Y `$0411`, X `$60`, sprites at `$FE90` |

The test at `$2747` subtracts scroll from the next object’s world Y. At scroll `$011A` the gunner is exactly `$0100` pixels ahead, just outside the window. At `$011B` the difference is `$00FF`. He can enter if an object slot is free.

The scanner can skip several records that have fallen behind, but admits only one visible record on a pass. The two guards and prisoner at `$71BA–$71CB` all have Y `$02FE`. With space available, they enter one after another. **Keep the ROM order.** The stream even contains a Y of `$06E0` followed by `$06DA`. Sorting the list would change the game.

The grenade box illustrates how much information fits into six bytes. Type `$23` masks off the bottom two bits of `$A1`, leaving X `$A0`. The remaining 1 selects the second reward pair at `$3137`, worth three grenades. Its sprite destination is hardware slot 10, calculated as `($FE28 - $FE00) / 4`. The type table reserves two slots.

The bridge is even more economical. A single event places **14 sprite pieces**. The group reader at `$2B88` takes a count and common flags, then reads displacement/code pairs. The two nibbles of the displacement are signed tile offsets. For example, `$F1` means one tile left and one tile up. A code of `$FF` leaves a gap.

The hardware destination also explains why a player, an open door and a dying soldier can overlap differently from what their Y positions suggest. A map record can specify exactly where its pieces will be written in sprite RAM.

### A soldier with a little program

The infantry directory contains **32 targets**. Its 32 pointers lead to 23 different selector tables. Each selector contains eight words. Following all the choices reaches 133 distinct route starts.

Try the first target with scroll at `$00AC`. The subtraction at `$9519` gives `$0180 - $00AC = $D4`.

| Distance ahead | Action |
|---|---|
| `$0100` or more | Keep the target for later and try a fallback entry |
| `$0040–$00FF` | Use the target’s selector |
| Below `$0040` or already passed | Advance the directory pointer by four and try a fallback |

Our example is in range. At `$952A`, the low three bits of `$E0A9` index the eight words at `$B031`.

```asm
; Target Y and selector address
AFB1:   dw  $0180,$B031

; The same three routes get a second turn
B031:   dw  $B041,$B04D,$B05B,$B069,$B075,$B041,$B04D,$B05B
```

The sequence rotates. Repeating a pointer gives its route another turn in the cycle. Several targets can also point at the same selector. The four targets from `$4AA0` to `$4B60` all use `$B661`.

With the selector at zero, the soldier starts at `$B041`. The first two bytes are X and a Y offset. The low bit of the offset enables a terrain test **and still participates in the addition** at `$956E`. The sum wraps at eight bits. A result below `$58`, or a failed terrain check, sends the attempt to `$95BE`.

| Address | Bytes | Order |
|---|---|---|
| `$B041` | `F0 00` | Enter at X `$F0` on the right edge, with no extra Y offset |
| `$B043` | `80 20` | Walk left for 32 updates |
| `$B045` | `BF` | Jump for 64 updates using the arc at `$150E` |
| `$B046` | `5F` | Switch on terrain checks |
| `$B047` | `C0 40` | Head down for 64 updates |
| `$B049` | `7F 20` | Take Joe’s bearing once and follow it for 32 updates |
| `$B04B` | `C0 FF` | Head down for 255 updates |

Most orders are a heading followed by a duration. Headings with the low five bits all set are reserved for commands. The dispatcher at `$15D8` rotates the top three bits into a jump-table index.

| Byte | Meaning | Byte | Meaning |
|---|---|---|---|
| `1F` | Signal the door controller | `9F` | Throw a grenade |
| `3F` | Read a speed index | `BF` | Jump |
| `5F` | Switch to terrain-tested movement | `DF` | Hold position and check for a shot |
| `7F` | Aim once, then read a duration | `FF` | Repeat the current course |

The last `FF` at `$B04C` is **a duration**. Read as an order, `FF` has a different effect. The handler at `$163E` sets a 255-tick run and backs the program counter up one byte. The soldier will fetch the same command again if still active. A route decoder that simply searches for `FF` loses this distinction.

### What happens when you stand still?

Outside the fortress battle, `$94FA` checks the standing timer before looking at the target. The counter drops on alternate updates. The opening value is `$F0`, giving roughly 480 updates without a reload before the game switches to flank grenadiers. Advancing into another 64-pixel strip can restart the timer.

The three fallback routines are top entry at `$962C`, flank grenadier at `$9668` and mortar soldier at `$96CB`. The ten-byte queue at `$9825` supplies variation. Its update at `$982F` mixes in the frame counter and Joe’s first sprite number. Even a change in the timing of a turn can affect the next arrival.

The two systems meet when a door releases a man or a gunner leaves cover. At `$1C50` the gunner needs a free infantry slot before the old object can be removed. Look at the seven-pixel step at `$1C58` and the countdown at `$1C98`. They explain the abrupt change of pose as he emerges from behind a rock.

## Why the later Areas feel so busy

A single call sequence ties the scrolling map to the difficulty curve. At `$9F8B` the game reloads the local settings, then at `$9F92` it expands the next terrain strip. The terrain changes every 64 pixels. The **settings index changes every 256 pixels**, so the same record can be loaded several times.

At `$9FD7`, bit 6 of the high scroll byte selects `$A04B` or `$A18B`. Its low five bits select one of 32 ten-byte records in the bank. Each Area has eight records. Here is the first one.

```asm
A04B:   db  $03,$28,$3C,$03,$2D,$F0,$01,$00,$00,$00
```

| Offset | First value | Meaning |
|---|---|---|
| +0 | `03` | How many enemy projectile slots to search |
| +1 | `28` | Half-width of the no-fire square around Joe, 40 pixels |
| +2 | `3C` | Shared rifle delay, 60 updates |
| +3 | `03` | Infantry admission threshold, equality allowed |
| +4 | `2D` | Delay between recruitment attempts after a successful entry, 45 updates |
| +5 | `F0` | Standing counter, updated at half rate |
| +6 | `01` | Normal projectile speed index |
| +7 | `00` | Fallback entry type |
| +8 | `00` | Formation selector |
| +9 | `00` | Low nibble holds the formation count, bit 7 controls a special entry |

The last two fields are copied only when the low scroll byte is zero. The difficult DIP adds one to the ordinary bullet speed index at `$A028`. The bullet capacity and infantry threshold come from the map record on either setting.

### Three bullets, four soldiers

The opening record contains a 3 in both capacity fields. The Z80 uses them quite differently.

**Infantry.** At `$9807`, A holds the threshold and B holds the sampled count. `CP B` followed by `RET C` rejects an entrant only when the count exceeds the threshold. Three counted men can admit a fourth. The physical pool has eight slots. The spawner at `$0808` runs before the infantry pass at `$080B` rebuilds the count. A dying soldier can therefore affect the next decision. Some placed objects also contribute.

**Bullets.** At `$9447` the value goes straight into B as a loop count. A 3 searches exactly the first three records at `$E2C0`. Ordinary riflemen and mortars share eight physical records. The common update at `$8E9A` walks all 14 projectile records, including Joe’s six.

Watch what happens in Area 2 as the scroll moves from `$0BFF` to `$0C00`. The search shrinks from eight slots to five. Bullets already in slots 5–7 continue to fly. If slot 2 becomes free, another shot can be admitted even with seven bullets still active. Conversely, five occupied low slots can prevent a shot with three empty high slots.

### When can a rifleman actually fire?

The ordinary firing path first matches the low four bits of the frame counter against the soldier’s phase at `$1859`. Then it checks Joe’s state, the shared delay, the no-fire square and the available records. A successful rifle shot reloads the shared timer at `$94D2`. A timer reaching zero only permits an attempt.

| Position | Enemy slots searched | Rifle delay | Normal speed index |
|---|---:|---:|---:|
| Area 1 opening, `$0000` | 3 | 60 | 1 |
| Area 1 fortress, `$0700` | 5 | 30 | 2 |
| Area 2, `$0B00` | 8 | 20 | 2 |
| Area 2, `$0C00` | 5 | 25 | 2 |
| Area 8 fortress, `$5F00` | 8 | 14 | 2 |

The fortress also has a separate quota. At `$0843` the game starts a count of 16. Each successful scripted admission at `$95A0` spends one. Once the quota and remaining infantry are exhausted, Joe can walk through the gate. The game never needs 16 simultaneous infantry slots.

## How the helicopter moves the palms

The four-byte records at `$4000` contain X, a sprite offset and a packed Y word. In the low nibble of Y, bit 3 reflects the image and the bottom three bits identify the kind of scenery. Masking with `$FFF0` gives the placement height. A high byte of `$FF` ends the list.

The opening animation has a neat control-flow trick. A search for `CALL $A2CF` can miss the connection between the rotor and the leaves.

```asm
ABD6: 21 CF A2    ld   hl,$A2CF
ABD9: E5          push hl
```

The rotor routine puts the address on the stack itself. A later `RET` takes execution into the palm routine. The helicopter size selects a phase increment from `$A2CB`. The increments are `01 02 04 00`. Bits 4–5 of the accumulated phase at `$E08A` select `02 10 12 10` from `$A314`. The palm tops rock through three poses and back through the middle one.

The aircraft has a separate body table at `$AB34` and three sets of six blade poses at `$AC54`. Each blade row starts relative to the **end of the previous row**. Joe has his own passenger routine at `$AD63`, with jump poses at `$ADE8` and signed vertical steps at `$ADFE`. That is why decoding the background alone misses so much of the opening.

## Six useful debugger stops

| Break at | Inspect | What to look for |
|---|---|---|
| `$A6C6` | HL and the byte it points to | Four consecutive block numbers become one strip |
| `$2747` | Object cursor at `$E08F` | The two guards and prisoner arrive from consecutive six-byte records |
| `$952A` | IX and `$E0A9 & 7` | A target remains selected as the route choice rotates |
| `$946D` | Shooter X/Y and Joe at `$E103/$E105` | Step over the call to see the computed heading in A |
| `$9487` | DE and BC | Signed horizontal and vertical increments just returned by `$6C64` |
| `$ABD9` | HL and the top of the stack | Step over `PUSH HL` to find the return into the palm animation |

### One open question

At `$9776` there is a separate formation handler. The seven words at `$B7C8` all point to `$B7D6`, a five-man formation. Another block at `$B7F0` has the same structure. All 64 World settings have zero in the formation-count nibble. One row, `$A091`, even contains selector 7 although the directory has entries 0–6.

The data and handler are present. A live path that activates them in ordinary World-set play remains unconfirmed. A useful experiment is to watch writes to `$E0BB` and look for a nonzero value before the test at `$97F4`.

## About this disassembly

Original reverse engineering by **Scott Tunstall**. Extended disassembly, map decoding and technical investigation by **Michael J Archer**. This guide follows the World main CPU listing, including the table work in revision 2.1. The illustrations were generated from the World graphics and program data. The layer views omit the HUD and show selected drawing passes.

The source is an annotated debugger listing. The byte column in revision 2.1 uses the opcode-fetch view for opcodes and the ordinary ROM view for operands and data. The very first opcode is unmodified. This distinction matters when turning apparent instructions back into tables.

| Main program chip | CPU address range | CRC32 |
|---|---|---|
| `cm04.9m` | `$0000–$7FFF` | `8438B694` |
| `cm03.8m` | `$8000–$BFFF` | `35486542` |

The v2.1 byte comparison covered 44,951 distinct addresses, including 9,937 instruction rows and 23,257 data bytes. The comparison checks bytes and declared data. A label or a proposed use for a table still needs evidence from the code that reads it.

*Commando © 1985 Capcom. This document describes the arcade World set.*

# Inside Commando’s sound board

[Main CPU guide](../README.md) · [Commented sound Z80 listing](commented_commando_sound.asm) · [Python sound player](player/README.md)

Joe’s rifle and the opening text printer use the same sound. The giveaway is in the main Z80 listing. At `$93D9` a successful shot jumps to `$8647`. At `$0E84` the text printer jumps there too. The routine is labelled `SFX_BLEEP`, and both callers send `$03`.

The enemy rifle has its own command, `$04`. Those two commands make a useful starting point for following one event across both processors.

## Follow a shot across the board

The main Z80 puts a command in the queue at `$ED40–$ED5F` via `$8717`. The routine at `$8727` services the queue, and `$0399` writes the latch at `$C800`. The sound Z80 sees the other side of that latch at `$6000`.

| Sound Z80 | What to watch |
|---|---|
| `$0076` | Load the last latch value from `$4001`. |
| `$007A` | Read the new value. An unchanged byte returns immediately. |
| `$007F` | Remember the change, including a change to the idle byte `$FF`. |
| `$0085` | Mask the command to six bits. |
| `$0087` | Execute `RST $30`. The word table follows this single-byte instruction. |
| `$008E` | Entry 3 contains `34 08`, so the handler is at `$0834`. |

The compact dispatch is worth a look. At `$0030`, **POP HL** recovers the return address of the restart. That address is also the start of the table, `$0088`. The helper at `$0028` fetches the word at HL plus twice A. The dispatcher exchanges DE and HL and jumps through HL. The handler can return straight to the interrupt routine.

A repeated latch value is easy to miss when testing. The sequence `03 03` starts one effect. With `03 FF 03`, the driver can recognise two shots provided it samples the intervening idle value. The comparison happens before the six-bit mask.

## Four interrupts per video frame

The 3 MHz sound Z80 spends most of its time in a two-instruction idle loop at `$0073`. The interrupt enters at `$0038` on scanlines 44, 109, 175 and 240. At about 59.64 video frames per second the driver gets roughly 238.5 updates per second. The four intervals are not quite equal.

| Call site | Routine | Job |
|---|---|---|
| `$0040` | `$0076` | Sample the command latch |
| `$0043` | `$02B3` | Advance the current FM music layer |
| `$0046` | `$0530` | Interpret active effect streams |
| `$0049` | `$094E` | Send the selected tone and noise settings to the chips |

Each YM2203 runs at 1.5 MHz. Chip 1 uses address and data ports `$8000/$8001`, chip 2 uses `$8002/$8003`. Each chip provides three FM channels and a separate three-tone generator with noise, called the SSG. The driver assigns the six FM channels to music and the two SSG sections to effects. A rifle shot can therefore sound over the theme without taking one of its FM channels.

## Two kinds of priority

**A higher priority pauses the lower priority.** Music has one scheduler for the whole board. Effects have a separate scheduler on each chip.

The music system reserves four pages starting at `$4100`, `$4200`, `$4300` and `$4400`. Each holds six channel records of 32 bytes. The scheduler tests channel zero to decide whether a layer is active. Only the highest active layer advances. The World command table uses the first three layers.

The start sequence sends `$20` for the opening jingle and `$21` for the looping theme. Layer 3 wins while layer 1 waits. To see the handover, watch the status bytes at `$4300` and `$4100`, then the stream pointer at offsets `+$0C/+$0D` in each channel record.

Each chip has four 32-byte effect slots. A slot describes all three tones and the noise setting. At `$0537` and `$0564` the driver searches downwards and jumps to `$0591` on the first active slot. That jump ends the search. A lower slot can sit unchanged for seconds, then play a tenth-of-a-second shot when the siren stops.

| Priority | Chip 1 | Example | Chip 2 | Example |
|---|---|---|---|---|
| Highest | `$4560` | Helicopter, pickup, credit | `$4660` | Vehicle or motorcycle |
| High | `$4540` | Siren | `$4640` | Enemy hit or vehicle explosion |
| Medium | `$4520` | Joe’s shot or explosion | `$4620` | Mortar |
| Lowest | `$4500` | Impact or grenade | `$4600` | Enemy shot |

Two commands targeting the **same** slot replace one another. That is why a pickup can cut off the helicopter. A higher slot on the same chip suspends the lower one. The other chip continues independently.

## How a helicopter stops

The approach, landing and lift-off commands all select `$4560`. The landing sound loops. Leaving the latch idle does nothing to stop that loop.

| Command | Handler | Data | Result |
|---|---|---|---|
| `$0F` | `$08AC` | `$1DA1` | Approach |
| `$10` | `$08B6` | `$1FD9` | Loop at landing |
| `$11` | `$08C0` | `$2019` | Replace the loop with lift-off |
| `$12` | `$08CA` | `$234D` | Loop during the mission flight |
| `$19` | `$0910` | `$277C` | Replace the slot with an immediate end |

The last entry points to a stream containing just `$1C`. It ends as soon as the interpreter reads it. The game uses the ordinary effect loader to silence a particular slot. Command `$0E`, historically labelled `SFX_FLUSH`, does that to the vehicle slot at `$4660`. It cannot stop the rotor on the other chip.

## What fits in 16 KiB

The sound program, instrument definitions and sequences all fit in `cm02.9f`. The voice bank at `$0AA7` takes exactly 1 KiB, with 32 records of 32 bytes. The first 24 bytes describe six register groups for four FM operators. Watch the hardware order **1, 3, 2, 4** when interpreting register writes. Byte 24 supplies feedback and algorithm, and byte 25 selects which operators are keyed on.

The effect interpreter can change a sound while it waits. Its tone periods retain four fractional bits. A signed sweep changes the period every driver tick, while volume and noise slides update every fourth tick. A short instruction stream can therefore produce a continuous pitch movement without storing a register value for every interrupt.

## Three experiments in the player

1. **Two chips.** Start `$15` and try `$03` and `$04` separately while the siren runs. The siren outranks Joe’s shot on chip 1. The enemy shot uses chip 2. Stop the siren with `$16`. Listen for Joe’s delayed shot as soon as the siren releases the chip.

2. **Slot ownership.** Start `$10`, send `$0E`, then send `$19`. Only the last command addresses the looping helicopter slot.

3. **The death sequence.** Compare sending `$2B` over an active theme with the game’s sequence at main CPU `$8A42`, which sends `2D 00 0E 2B`. The game explicitly stops music first. Testing the death cue alone can leave a lower layer waiting to resume.

To reset the sound state between experiments, `$00` clears effects and `$2D` stops music. The complete command table and stream formats are in the header of the sound listing.

*Commando, Capcom 1985. World sound ROM CRC32 `F9CC4A74`. The commented sound listing and original Python player were developed with Claude to accompany Michael J Archer’s main CPU disassembly.*

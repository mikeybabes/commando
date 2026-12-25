;================================================================================
; COMMANDO (Capcom 1985) - SOUND CPU PROGRAM  cm02.9f  (CRC f9cc4a74)
;
; Commented disassembly to accompany Mike Archer's commented_commando.asm
; (https://github.com/mikeybabes/commando). Generated from the ROM by
; tools/make_asm.py; the byte column reproduces the ROM exactly (verify_asm.py).
; Checked by running the driver (tools/z80run.py executes this disassembler's own
; decode): all 2973 notes of the 13 songs match the decoded streams in pitch and
; tick timing, and all 27 SFX run for exactly the decoded number of ticks.
; Clock facts (prescaler, rates) confirmed against ymfm, MAME's YM2203 core, and by
; synthesising the output (commando_sound_player): the start jingle's lead plays
; E4 A4 F#4 E4 C5 A4 C5 D5 exactly as decoded.
;
; HARDWARE
;   Z80A @ 3MHz. ROM $0000-$3FFF, RAM $4000-$47FF (2K).
;   $6000       read : sound latch (main CPU writes $C800)
;   $8000/$8001 write: YM2203 #1 address/data   (1.5MHz)
;   $8002/$8003 write: YM2203 #2 address/data   (1.5MHz)
;   IRQ: RST $38, 4 per video frame at scanlines 44, 109, 175, 240 (PROM vtb5.6l)
;        6MHz / 384 / 262 = 59.64Hz frames  ->  238.5Hz driver tick.
;   Prescaler: INIT writes $2D then $2E to both chips -> FM /3, SSG /2 (as in ymfm/MAME):
;     FM sample rate 1.5MHz/36 = 41,667Hz;  f = Fnum x 2^block x 41,667 / 2^21
;       (FM_NOTE_TABLE entry n = MIDI note n+12: entry 1 = C#0 17.3Hz, entry 57 = A4 440Hz)
;     SSG: f = 1.5MHz / (16 x period)
;
; DRIVER OVERVIEW
;   * MUSIC uses the 6 FM channels (3 per chip). Four music layers of 6 channels;
;     only the highest active layer is updated, lower ones are frozen and resume
;     when it finishes (jingles over the in-game theme, the 'killed' tune...).
;   * SOUND EFFECTS use the SSG (PSG) half of the chips: 4 priority slots per chip,
;     each slot drives all three SSG tones + noise of its chip. The highest active
;     slot owns the chip's SSG; the others keep running silently underneath.
;   So music and SFX never steal channels from each other.
;   * A layer counts as active while its channel 0 is playing (MUSIC_UPDATE only
;     tests the first channel), so a layer stops when channel 0 ends.
;   * START_SONG loads the voices of all 6 channels straight into the chips, but a
;     frozen layer does not reload them when it resumes. $20 and $21 (sent one frame
;     apart by the main CPU) use the same voice set 1,1,1,2,2,6, so that's harmless;
;     after $2B 'killed' (voice 15 on all channels) the resumed theme keeps voice 15
;     on each channel until that channel's next VOICE command (inferred from the code,
;     worth confirming by ear in MAME). $21 re-sets its voices often in the stream.
;
; COMMANDS (latch value & $3F).  Slot / layer, data, length at 238.5Hz.
;   'Main label' = Mike's SFX_ routine in the main CPU program.
;   cmd  main label           target  slot/layer  data   length   notes
;   $00  SFX_STOP_SFX         $00E6  -           -      -           stop all SFX (clears slots $4500/$4600)
;   $01  -                    $0820  SFX $4620  $0EA7  stopper     stopper: silences slot $4620 (mortar slot)
;   $02  SFX_MORTAR           $082A  SFX $4620  $0EA8   0.58s      mortar launcher
;   $03  SFX_BLEEP            $0834  SFX $4520  $0F21   0.10s      short blip / intro notice text bleep
;   $04  SFX_BULLET           $083E  SFX $4600  $0F55   0.61s      fire gun
;   $05  SFX_BULLET_HIT       $0848  SFX $4500  $0FFC   0.10s      bullet hits object
;   $06  SFX_GRENADE          $0852  SFX $4500  $108C   0.74s      launch grenade (firework-like)
;   $07  SFX_EXPLODE          $085C  SFX $4520  $10D1   0.64s      explosion
;   $08  SFX_EXPLODE_VEHICLE  $0866  SFX $4640  $11D6   0.83s      truck/car/bike destroyed
;   $09  SFX_EXPLODE_HUT      $0870  SFX $4640  $1263   1.15s      grenade cracks/destroys concrete hut
;   $0A  SFX_CLUSTER          $087A  SFX $4640  $137C   3.70s      long explosion cluster
;   $0B  SFX_VEHICLE          $0884  SFX $4660  $1883   3.83s      vehicle coming down
;   $0C  (SFX_RETURN)         $088E  SFX $4660  $1B89   0.05s loop unused: main CPU stub is a RET; loops forever
;   $0D  SFX_BIKER_OFF        $0898  SFX $4660  $1BC9   2.09s      motorbike drives away from bridge
;   $0E  SFX_FLUSH            $08A2  SFX $4660  $1DA0  stopper     stopper: silences slot $4660 (vehicle/biker)
;   $0F  SFX_HELI_ARRIVE      $08AC  SFX $4560  $1DA1   4.94s      helicopter arrives
;   $10  SFX_HELI_LAND        $08B6  SFX $4560  $1FD9   0.14s loop helicopter landing, loops
;   $11  SFX_HELI_LIFT        $08C0  SFX $4560  $2019   4.72s      helicopter lifts off into the distance
;   $12  SFX_HELI_RIDE        $08CA  SFX $4560  $234D   0.09s loop helicopter ride, loops
;   $13  -                    $08D4  SFX $4660  $238D  stopper     stopper: silences slot $4660
;   $14  SFX_KILL             $08DE  SFX $4640  $238E   0.46s      enemy killed
;   $15  SFX_SIREN            $08E8  SFX $4540  $262E   0.62s loop alarm siren, loops until $16
;   $16  SFX_STOP_SIREN       $08F2  SFX $4540  $26AB  stopper     stopper: silences slot $4540 (siren)
;   $17  -                    $08FC  SFX $4560  $26AC  stopper     stopper: silences slot $4560 (heli/credit slot)
;   $18  SFX_AMMO             $0906  SFX $4560  $26AD   0.36s      pickup collected
;   $19  SFX_FLUSH1           $0910  SFX $4560  $277C  stopper     stopper: silences slot $4560 (cuts credit/extra life/heli)
;   $1A  SFX_CREDIT           $091A  SFX $4560  $277D   0.75s      coin inserted
;   $1B  SFX_EXTRALIFE        $0924  SFX $4560  $285C   0.74s      extra life
;   $1C  -                    $00E6  (unused: shares CMD00_STOP_SFX)
;   $1D  -                    $00E6  (unused: shares CMD00_STOP_SFX)
;   $1E  -                    $00E6  (unused: shares CMD00_STOP_SFX)
;   $1F  -                    $00E6  (unused: shares CMD00_STOP_SFX)
;   $20  SFX_INTRO            $2900  music L3  $2909    9.7s      start jingle (layer 3 over $21)
;   $21  SFX_GAMELOOP         $2AAB  music L1  $2AB4   29.0s loop main in-game theme, loops
;   $22  SFX_INTRO_ON         $2F62  music L2  $2F6B    3.2s      short jingle when continuing to next area
;   $23  SFX_RUMBLE           $3049  music L2  $3052    6.4s loop end-of-area gate battle, loops
;   $24  SFX_MISSION2         $32A3  music L2  $32AC   14.9s loop in-game theme 2, loops
;   $25  SFX_CLEARED          $3439  music L3  $3442    9.1s      area cleared
;   $26  SFX_HIGHSCORE        $3570  music L3  $3579   16.1s      Mike's sound list: area 4 helicopter ride music (one-shot, 16s)
;   $27  SFX_GAMEOVER         $3753  music L2  $375C    6.8s      game over / end of lives
;   $28  SFX_INTOHIGH         $37DE  music L1  $37E7   38.6s loop high score name entry, loops
;   $29  SFX_TOPSCORE         $3B69  music L2  $3B72    9.9s      top score jingle
;   $2A  SFX_AFTERHIGH        $3CC6  music L2  $3CCF    5.9s      after name entry 'you're great' jingle
;   $2B  SFX_KILLED           $3E2C  music L3  $3E35    2.0s      player killed (layer 3: in-game theme resumes after)
;   $2C  SFX_AREA4PLUS        $31F7  music L2  $3200    2.8s loop in-game theme for later areas; intro then shares $24's channel data
;   $2D  SFX_STOP_MUS         $0101  -           -      -           stop all music, key off every FM channel
;
; RAM
;   $4000        TICK_COUNT    incremented every IRQ
;   $4001        LAST_COMMAND  last latch value seen
;   $4100-$41BF  music layer 1  (6 x $20)       $4200 layer 2   $4300 layer 3   $4400 layer 4
;   $4500-$457F  SFX slots chip 1 (4 x $20, $4560 highest priority)
;   $4600-$467F  SFX slots chip 2 (4 x $20, $4660 highest priority)
;   $4700-$470B  SSG shadow registers chip 1   $4710-$471B  chip 2
;
; FM CHANNEL ($20 bytes, ix)                   SFX SLOT ($20 bytes, ix)
;   +00 status: 0 off, $FF on, bit7 note on      +00 status: 0 off, $FF on
;   +01/02 F-number low / block+F-number high    +01/02 tone A period x16  (lo/hi)
;   +03/04 ticks left of this note (hi/lo)       +03/04 tone B period x16
;   +06 key-on value for reg $28 (slots|ch)      +05/06 tone C period x16
;   +07 1 sounding / 2 resting (not read)        +07 noise period x8
;   +08 gate: key-off after n/16 of the length   +08 mixer (reg 7)
;   +09 channel 0-5 (0-2 chip 1, 3-5 chip 2)     +09/0A/0B volume A/B/C x16
;   +0A/0B ticks until key-off (hi/lo)           +0C/0D/0E tone sweep A/B/C (signed, per tick)
;   +0C/0D data pointer (hi/lo)                  +0F/10/11 volume slide A/B/C (every 4th tick)
;   +0E/0F loop start (hi/lo)                    +12 noise slide (every 4th tick)
;   +10 loop counter                             +13/14 WAIT ticks left (hi/lo)
;   +11 voice number                             +15/16 data pointer (hi/lo)
;   +13/14 octave base pointer into note table   +17/18 loop start (hi/lo)
;   +15 set by $5F, never read                   +19 loop counter
;   +16 current event byte                       +1A this byte, +1B peek at the next
;   +17 tempo (ticks per length unit)
;   +1E legato count   +1F triplet flag
;
; MUSIC FORMAT (one stream per FM channel)
;   $40-$FF  note: pitch = bits 0-4 (1-30) above the octave base,
;            length = bits 5-7: 2,3..7 -> 2,4,8,16,32,64 units (1/32 .. whole) x tempo ticks
;   $40/$60/../$E0 with pitch 0 = rest of that length
;   $01-$1E g  voice change: voice n, gate g (key-off at g/16 of each note)
;   $30      triplet: next note lasts 2/3 (counted down twice on odd ticks)
;   $20-$3F  (not $30) legato: no key-off for the next (n+1)&$1F notes
;   $1F n    octave base = note table entry n (next notes are n+pitch)
;   $3F n    tempo n            $5F n  stored in ix+$15 (unused)
;   $7F lo hi  jump             $9F  loop start         $BF n  repeat loop body n times
;   $DF b    dotted (x1.5) note/rest b                    $FF  end of channel
;
; SFX FORMAT (one stream per slot)
;   frame bytes (type = bits 2-4):
;     000 (e.g. $00) hi lo  WAIT: hold the current settings for ((b & $E3)<<8 | lo) ticks,
;                           followed by parameter bytes (top 3 bits non-zero):
;        $2x/$4x/$6x lo d   tone A/B/C period ((x&$F)<<8|lo), 0 = off, $FFF = keep;
;                           d = signed sweep added to period x16 every tick
;        $8x/$Ax/$Cx d      volume A/B/C = x&$1F ($1F keep); d = slide (x16) every 4th tick
;        $Ex m d            noise period = x&$1F ($1F keep); m bits 3-5 = noise OFF for A/B/C;
;                           d = slide (x8) every 4th tick
;     $04      loop start   $08 n  repeat n times   $0C lo hi  jump   $10-$1C  end
;   A stream that is just $1C (END) is a 'stopper': it replaces and silences a slot.
;
; VOICE BANK ($0AA7, 32 voices x 32 bytes)
;   bytes 0-23: registers $30.. in steps of 4 = DT/MUL, TL, KS/AR, AM/DR, SR, SL/RR
;               for operators in register order S1,S3,S2,S4; byte 24 = FB/ALG ($B0);
;   byte 25 = key-on slot mask ($F0 = all four); 26-30 unused; 31 = the voice number.
;================================================================================

TICK_COUNT	EQU	$4000
LAST_COMMAND	EQU	$4001
SOUND_LATCH	EQU	$6000
YM1_ADDR	EQU	$8000
YM1_DATA	EQU	$8001
YM2_ADDR	EQU	$8002
YM2_DATA	EQU	$8003

;================================================================================
; RESET and RST helpers
;================================================================================
RESET:
0000: ED 56        im   1                   ; interrupt mode 1: every IRQ goes to RST $38
0002: 31 00 48     ld   sp,$4800            ; stack at top of the 2K RAM
0005: C3 4D 00     jp   INIT
0008: FF           db   $FF                 ; (unused)
0009: FF           db   $FF                 ; (unused)
000A: FF           db   $FF                 ; (unused)
000B: FF           db   $FF                 ; (unused)
000C: FF           db   $FF                 ; (unused)
000D: FF           db   $FF                 ; (unused)
000E: FF           db   $FF                 ; (unused)
000F: FF           db   $FF                 ; (unused)
0010: FF           db   $FF                 ; (unused)
0011: FF           db   $FF                 ; (unused)
0012: FF           db   $FF                 ; (unused)
0013: FF           db   $FF                 ; (unused)
0014: FF           db   $FF                 ; (unused)
0015: FF           db   $FF                 ; (unused)
0016: FF           db   $FF                 ; (unused)
0017: FF           db   $FF                 ; (unused)
RST18_ADD_A_TO_HL:
0018: 85           add  a,l                 ; hl += a
0019: 6F           ld   l,a
001A: 30 01        jr   nc,L001D
001C: 24           inc  h
L001D:
001D: C9           ret
001E: FF           db   $FF                 ; (unused)
001F: FF           db   $FF                 ; (unused)
RST20_READ_HL_PLUS_A:
0020: 85           add  a,l                 ; a = (hl + a)
0021: 6F           ld   l,a
0022: 30 01        jr   nc,L0025
0024: 24           inc  h
L0025:
0025: 7E           ld   a,(hl)
0026: C9           ret
0027: FF           db   $FF                 ; (unused)
RST28_READ_WORD:
0028: 87           add  a,a                 ; a *= 2
0029: DF           rst  $18                 ; hl += a
002A: 5E           ld   e,(hl)              ; de = word at (hl)
002B: 23           inc  hl
002C: 56           ld   d,(hl)
002D: 23           inc  hl
002E: C9           ret
002F: FF           db   $FF                 ; (unused)
RST30_JUMP_TABLE:
0030: E1           pop  hl                  ; hl = address of the dw table after the RST $30
0031: EF           rst  $28                 ; de = table[a]
0032: EB           ex   de,hl               ; hl = de
0033: E9           jp   (hl)                ; jump to it (the RST's return address was popped)
0034: FF           db   $FF                 ; (unused)
0035: FF           db   $FF                 ; (unused)
0036: FF           db   $FF                 ; (unused)
0037: FF           db   $FF                 ; (unused)
IRQ_RST38:
0038: F3           di                       ; IRQ: 4 per frame (scanlines 44/109/175/240 from PROM vtb5.6l) = 238.5Hz
0039: C3 3C 00     jp   IRQ_HANDLER
IRQ_HANDLER:
003C: 21 00 40     ld   hl,$4000            ; TICK_COUNT
003F: 34           inc  (hl)                ; advance the tick counter (used for every 2nd / 4th tick work)
0040: CD 76 00     call READ_SOUND_LATCH    ; 1. new command from the main CPU?
0043: CD B3 02     call MUSIC_UPDATE        ; 2. FM music
0046: CD 30 05     call SFX_UPDATE          ; 3. SSG sound effects: run the byte-code
0049: CD 4E 09     call SSG_OUTPUT          ; 4. SSG sound effects: write the chips
004C: C9           ret                      ; IRQ stays disabled until the EI in the idle loop
INIT:
004D: F3           di
004E: 01 00 00     ld   bc,$0000            ; power-on delay: 256 x 256 DJNZ loops
L0051:
0051: 10 FE        djnz L0051
0053: F3           di
0054: 0D           dec  c
0055: 20 FA        jr   nz,L0051
0057: 21 00 40     ld   hl,$4000            ; clear all RAM $4000-$47FF
005A: 11 01 40     ld   de,$4001
005D: 01 FF 07     ld   bc,$07FF
0060: 36 00        ld   (hl),$00
0062: ED B0        ldir
0064: 3E 2D        ld   a,$2D               ; YM2203 prescaler: writing address $2D then $2E selects
0066: 32 00 80     ld   ($8000),a
0069: 32 02 80     ld   ($8002),a           ; FM /3 (41,667Hz output), SSG /2, compensating for the 1.5MHz clock
006C: 3C           inc  a
006D: 32 00 80     ld   ($8000),a
0070: 32 02 80     ld   ($8002),a
IDLE_LOOP:
0073: FB           ei                       ; everything else happens in the IRQ
0074: 18 FD        jr   IDLE_LOOP
;================================================================================
; READ_SOUND_LATCH: the handshake with the main CPU
;
; Main CPU side (commented_commando.asm): game code calls SFX_xxxx, which puts a
; code into the 32-byte ring AUDIO_BUFFER ($ED40) via INSERT_AUDIO_FX.
; PROCESS_BUFFER_SFX pops one code a frame into SOUND_CODE ($E03A) ($FF if empty),
; and HW_SCROLL_UPDATE writes SOUND_CODE to $C800 = this CPU's $6000 every frame.
; Here (4 times a frame) a value different from the last one is a new command.
; NB: two identical codes in consecutive frames would be seen as one, but the
; $FF sent for an empty buffer in between normally separates them.
;================================================================================
READ_SOUND_LATCH:
0076: 3A 01 40     ld   a,($4001)           ; LAST_COMMAND
0079: 4F           ld   c,a
007A: 3A 00 60     ld   a,($6000)           ; SOUND_LATCH: written by the main CPU once a frame at vblank ($C800)
007D: B9           cp   c                   ; same as last time? the game re-sends the latch every frame,
007E: C8           ret  z                   ; so only a change is a new command
007F: 32 01 40     ld   ($4001),a           ; remember it
0082: FE FF        cp   $FF                 ; $FF = main CPU's AUDIO_BUFFER was empty
0084: C8           ret  z
0085: E6 3F        and  $3F                 ; 6-bit command number
0087: F7           rst  $30                 ; dispatch through COMMAND_TABLE

; COMMAND_TABLE: RST $30 jump table, command & $3F (see the table in the header)
COMMAND_TABLE:
0088: E6 00        dw   CMD00_STOP_SFX      ; $00 SFX_STOP_SFX
008A: 20 08        dw   CMD01_STOPPER       ; $01 -
008C: 2A 08        dw   CMD02_MORTAR        ; $02 SFX_MORTAR
008E: 34 08        dw   CMD03_BLEEP         ; $03 SFX_BLEEP
0090: 3E 08        dw   CMD04_BULLET        ; $04 SFX_BULLET
0092: 48 08        dw   CMD05_BULLET_HIT    ; $05 SFX_BULLET_HIT
0094: 52 08        dw   CMD06_GRENADE       ; $06 SFX_GRENADE
0096: 5C 08        dw   CMD07_EXPLODE       ; $07 SFX_EXPLODE
0098: 66 08        dw   CMD08_EXPLODE_VEHICLE; $08 SFX_EXPLODE_VEHICLE
009A: 70 08        dw   CMD09_EXPLODE_HUT   ; $09 SFX_EXPLODE_HUT
009C: 7A 08        dw   CMD0A_CLUSTER       ; $0A SFX_CLUSTER
009E: 84 08        dw   CMD0B_VEHICLE       ; $0B SFX_VEHICLE
00A0: 8E 08        dw   CMD0C_RETURN        ; $0C (SFX_RETURN)
00A2: 98 08        dw   CMD0D_BIKER_OFF     ; $0D SFX_BIKER_OFF
00A4: A2 08        dw   CMD0E_FLUSH         ; $0E SFX_FLUSH
00A6: AC 08        dw   CMD0F_HELI_ARRIVE   ; $0F SFX_HELI_ARRIVE
00A8: B6 08        dw   CMD10_HELI_LAND     ; $10 SFX_HELI_LAND
00AA: C0 08        dw   CMD11_HELI_LIFT     ; $11 SFX_HELI_LIFT
00AC: CA 08        dw   CMD12_HELI_RIDE     ; $12 SFX_HELI_RIDE
00AE: D4 08        dw   CMD13_STOPPER       ; $13 -
00B0: DE 08        dw   CMD14_KILL          ; $14 SFX_KILL
00B2: E8 08        dw   CMD15_SIREN         ; $15 SFX_SIREN
00B4: F2 08        dw   CMD16_STOP_SIREN    ; $16 SFX_STOP_SIREN
00B6: FC 08        dw   CMD17_STOPPER       ; $17 -
00B8: 06 09        dw   CMD18_AMMO          ; $18 SFX_AMMO
00BA: 10 09        dw   CMD19_FLUSH1        ; $19 SFX_FLUSH1
00BC: 1A 09        dw   CMD1A_CREDIT        ; $1A SFX_CREDIT
00BE: 24 09        dw   CMD1B_EXTRALIFE     ; $1B SFX_EXTRALIFE
00C0: E6 00        dw   CMD00_STOP_SFX      ; $1C unused (same as $00)
00C2: E6 00        dw   CMD00_STOP_SFX      ; $1D unused (same as $00)
00C4: E6 00        dw   CMD00_STOP_SFX      ; $1E unused (same as $00)
00C6: E6 00        dw   CMD00_STOP_SFX      ; $1F unused (same as $00)
00C8: 00 29        dw   SONG20_INTRO        ; $20 SFX_INTRO
00CA: AB 2A        dw   SONG21_GAMELOOP     ; $21 SFX_GAMELOOP
00CC: 62 2F        dw   SONG22_INTRO_ON     ; $22 SFX_INTRO_ON
00CE: 49 30        dw   SONG23_RUMBLE       ; $23 SFX_RUMBLE
00D0: A3 32        dw   SONG24_MISSION2     ; $24 SFX_MISSION2
00D2: 39 34        dw   SONG25_CLEARED      ; $25 SFX_CLEARED
00D4: 70 35        dw   SONG26_HIGHSCORE    ; $26 SFX_HIGHSCORE
00D6: 53 37        dw   SONG27_GAMEOVER     ; $27 SFX_GAMEOVER
00D8: DE 37        dw   SONG28_INTOHIGH     ; $28 SFX_INTOHIGH
00DA: 69 3B        dw   SONG29_TOPSCORE     ; $29 SFX_TOPSCORE
00DC: C6 3C        dw   SONG2A_AFTERHIGH    ; $2A SFX_AFTERHIGH
00DE: 2C 3E        dw   SONG2B_KILLED       ; $2B SFX_KILLED
00E0: F7 31        dw   SONG2C_AREA4PLUS    ; $2C SFX_AREA4PLUS
00E2: 01 01        dw   CMD2D_STOP_MUSIC    ; $2D SFX_STOP_MUS
00E4: 01 01        dw   CMD2D_STOP_MUSIC    ; $2E duplicate of $2D; $2F-$3F would jump into code (never sent)

; Command $00: stop all sound effects
CMD00_STOP_SFX:
00E6: 21 00 45     ld   hl,$4500            ; SFX slots chip 1
00E9: 11 20 00     ld   de,$0020
00EC: 06 04        ld   b,$04               ; 4 slots x $20 bytes: status = 0
L00EE:
00EE: 36 00        ld   (hl),$00
00F0: 19           add  hl,de
00F1: 10 FB        djnz L00EE
00F3: 21 00 46     ld   hl,$4600            ; SFX slots chip 2
00F6: 11 20 00     ld   de,$0020
00F9: 06 04        ld   b,$04
L00FB:
00FB: 36 00        ld   (hl),$00
00FD: 19           add  hl,de
00FE: 10 FB        djnz L00FB
0100: C9           ret

; Command $2D: stop all music
CMD2D_STOP_MUSIC:
0101: 21 00 41     ld   hl,$4100            ; music layers 1-4
0104: 11 00 01     ld   de,$0100            ; each layer is $100 apart
0107: 06 04        ld   b,$04               ; first channel of each layer: status = 0 (layer inactive)
L0109:
0109: 36 00        ld   (hl),$00
010B: 19           add  hl,de
010C: 10 FB        djnz L0109
010E: 3E 28        ld   a,$28               ; YM2203 reg $28 = key on/off
0110: 32 00 80     ld   ($8000),a
0113: 32 02 80     ld   ($8002),a
0116: 3E 00        ld   a,$00               ; (both loads are left in the code)
0118: 3E 00        ld   a,$00
011A: 32 01 80     ld   ($8001),a           ; key off channel 0
011D: 32 03 80     ld   ($8003),a
0120: 3E 01        ld   a,$01
0122: 3E 01        ld   a,$01
0124: 32 01 80     ld   ($8001),a           ; key off channel 1
0127: 32 03 80     ld   ($8003),a
012A: 3E 02        ld   a,$02
012C: 3E 02        ld   a,$02
012E: 32 01 80     ld   ($8001),a           ; key off channel 2
0131: 32 03 80     ld   ($8003),a
0134: C9           ret

;================================================================================
; FM_NOTE_TABLE: 97 big-endian words, block<<11 | F-number. Entry n = MIDI note n+12
; (entry 0 = silence). Indexed as octave base ($1F n) + pitch (1-30).
;================================================================================
FM_NOTE_TABLE:
0135: 00 00        db   $00,$00             ; entry 0: no frequency (rest)
0137: 03 67        db   $03,$67             ;  1 C#0   block 0 fnum $367     17.31Hz
0139: 03 9B        db   $03,$9B             ;  2 D0   block 0 fnum $39B     18.34Hz
013B: 03 D2        db   $03,$D2             ;  3 D#0   block 0 fnum $3D2     19.43Hz
013D: 04 0C        db   $04,$0C             ;  4 E0   block 0 fnum $40C     20.58Hz
013F: 04 4A        db   $04,$4A             ;  5 F0   block 0 fnum $44A     21.82Hz
0141: 04 8B        db   $04,$8B             ;  6 F#0   block 0 fnum $48B     23.11Hz
0143: 04 D1        db   $04,$D1             ;  7 G0   block 0 fnum $4D1     24.50Hz
0145: 05 1A        db   $05,$1A             ;  8 G#0   block 0 fnum $51A     25.95Hz
0147: 05 68        db   $05,$68             ;  9 A0   block 0 fnum $568     27.50Hz
0149: 05 BA        db   $05,$BA             ; 10 A#0   block 0 fnum $5BA     29.13Hz
014B: 06 11        db   $06,$11             ; 11 B0   block 0 fnum $611     30.86Hz
014D: 06 6E        db   $06,$6E             ; 12 C1   block 0 fnum $66E     32.70Hz
014F: 0B 67        db   $0B,$67             ; 13 C#1   block 1 fnum $367     34.61Hz
0151: 0B 9B        db   $0B,$9B             ; 14 D1   block 1 fnum $39B     36.68Hz
0153: 0B D2        db   $0B,$D2             ; 15 D#1   block 1 fnum $3D2     38.86Hz
0155: 0C 0C        db   $0C,$0C             ; 16 E1   block 1 fnum $40C     41.17Hz
0157: 0C 4A        db   $0C,$4A             ; 17 F1   block 1 fnum $44A     43.63Hz
0159: 0C 8B        db   $0C,$8B             ; 18 F#1   block 1 fnum $48B     46.21Hz
015B: 0C D1        db   $0C,$D1             ; 19 G1   block 1 fnum $4D1     49.00Hz
015D: 0D 1A        db   $0D,$1A             ; 20 G#1   block 1 fnum $51A     51.90Hz
015F: 0D 68        db   $0D,$68             ; 21 A1   block 1 fnum $568     55.00Hz
0161: 0D BA        db   $0D,$BA             ; 22 A#1   block 1 fnum $5BA     58.25Hz
0163: 0E 11        db   $0E,$11             ; 23 B1   block 1 fnum $611     61.71Hz
0165: 0E 6E        db   $0E,$6E             ; 24 C2   block 1 fnum $66E     65.41Hz
0167: 13 67        db   $13,$67             ; 25 C#2   block 2 fnum $367     69.22Hz
0169: 13 9B        db   $13,$9B             ; 26 D2   block 2 fnum $39B     73.35Hz
016B: 13 D2        db   $13,$D2             ; 27 D#2   block 2 fnum $3D2     77.72Hz
016D: 14 0C        db   $14,$0C             ; 28 E2   block 2 fnum $40C     82.33Hz
016F: 14 4A        db   $14,$4A             ; 29 F2   block 2 fnum $44A     87.26Hz
0171: 14 8B        db   $14,$8B             ; 30 F#2   block 2 fnum $48B     92.43Hz
0173: 14 D1        db   $14,$D1             ; 31 G2   block 2 fnum $4D1     97.99Hz
0175: 15 1A        db   $15,$1A             ; 32 G#2   block 2 fnum $51A    103.79Hz
0177: 15 68        db   $15,$68             ; 33 A2   block 2 fnum $568    109.99Hz
0179: 15 BA        db   $15,$BA             ; 34 A#2   block 2 fnum $5BA    116.51Hz
017B: 16 11        db   $16,$11             ; 35 B2   block 2 fnum $611    123.42Hz
017D: 16 6E        db   $16,$6E             ; 36 C3   block 2 fnum $66E    130.81Hz
017F: 1B 67        db   $1B,$67             ; 37 C#3   block 3 fnum $367    138.44Hz
0181: 1B 9B        db   $1B,$9B             ; 38 D3   block 3 fnum $39B    146.71Hz
0183: 1B D2        db   $1B,$D2             ; 39 D#3   block 3 fnum $3D2    155.45Hz
0185: 1C 0C        db   $1C,$0C             ; 40 E3   block 3 fnum $40C    164.67Hz
0187: 1C 4A        db   $1C,$4A             ; 41 F3   block 3 fnum $44A    174.52Hz
0189: 1C 8B        db   $1C,$8B             ; 42 F#3   block 3 fnum $48B    184.85Hz
018B: 1C D1        db   $1C,$D1             ; 43 G3   block 3 fnum $4D1    195.98Hz
018D: 1D 1A        db   $1D,$1A             ; 44 G#3   block 3 fnum $51A    207.58Hz
018F: 1D 68        db   $1D,$68             ; 45 A3   block 3 fnum $568    219.98Hz
0191: 1D BA        db   $1D,$BA             ; 46 A#3   block 3 fnum $5BA    233.01Hz
0193: 1E 11        db   $1E,$11             ; 47 B3   block 3 fnum $611    246.84Hz
0195: 1E 6E        db   $1E,$6E             ; 48 C4   block 3 fnum $66E    261.62Hz
0197: 23 67        db   $23,$67             ; 49 C#4   block 4 fnum $367    276.88Hz
0199: 23 9B        db   $23,$9B             ; 50 D4   block 4 fnum $39B    293.41Hz
019B: 23 D2        db   $23,$D2             ; 51 D#4   block 4 fnum $3D2    310.90Hz
019D: 24 0C        db   $24,$0C             ; 52 E4   block 4 fnum $40C    329.34Hz
019F: 24 4A        db   $24,$4A             ; 53 F4   block 4 fnum $44A    349.04Hz
01A1: 24 8B        db   $24,$8B             ; 54 F#4   block 4 fnum $48B    369.71Hz
01A3: 24 D1        db   $24,$D1             ; 55 G4   block 4 fnum $4D1    391.96Hz
01A5: 25 1A        db   $25,$1A             ; 56 G#4   block 4 fnum $51A    415.17Hz
01A7: 25 68        db   $25,$68             ; 57 A4   block 4 fnum $568    439.96Hz
01A9: 25 BA        db   $25,$BA             ; 58 A#4   block 4 fnum $5BA    466.03Hz
01AB: 26 11        db   $26,$11             ; 59 B4   block 4 fnum $611    493.69Hz
01AD: 26 6E        db   $26,$6E             ; 60 C5   block 4 fnum $66E    523.25Hz
01AF: 2B 67        db   $2B,$67             ; 61 C#5   block 5 fnum $367    553.77Hz
01B1: 2B 9B        db   $2B,$9B             ; 62 D5   block 5 fnum $39B    586.83Hz
01B3: 2B D2        db   $2B,$D2             ; 63 D#5   block 5 fnum $3D2    621.80Hz
01B5: 2C 0C        db   $2C,$0C             ; 64 E5   block 5 fnum $40C    658.67Hz
01B7: 2C 4A        db   $2C,$4A             ; 65 F5   block 5 fnum $44A    698.09Hz
01B9: 2C 8B        db   $2C,$8B             ; 66 F#5   block 5 fnum $48B    739.42Hz
01BB: 2C D1        db   $2C,$D1             ; 67 G5   block 5 fnum $4D1    783.92Hz
01BD: 2D 1A        db   $2D,$1A             ; 68 G#5   block 5 fnum $51A    830.33Hz
01BF: 2D 68        db   $2D,$68             ; 69 A5   block 5 fnum $568    879.92Hz
01C1: 2D BA        db   $2D,$BA             ; 70 A#5   block 5 fnum $5BA    932.06Hz
01C3: 2E 11        db   $2E,$11             ; 71 B5   block 5 fnum $611    987.37Hz
01C5: 2E 6E        db   $2E,$6E             ; 72 C6   block 5 fnum $66E   1046.50Hz
01C7: 33 67        db   $33,$67             ; 73 C#6   block 6 fnum $367   1107.53Hz
01C9: 33 9B        db   $33,$9B             ; 74 D6   block 6 fnum $39B   1173.66Hz
01CB: 33 D2        db   $33,$D2             ; 75 D#6   block 6 fnum $3D2   1243.59Hz
01CD: 34 0C        db   $34,$0C             ; 76 E6   block 6 fnum $40C   1317.34Hz
01CF: 34 4A        db   $34,$4A             ; 77 F6   block 6 fnum $44A   1396.18Hz
01D1: 34 8B        db   $34,$8B             ; 78 F#6   block 6 fnum $48B   1478.83Hz
01D3: 34 D1        db   $34,$D1             ; 79 G6   block 6 fnum $4D1   1567.84Hz
01D5: 35 1A        db   $35,$1A             ; 80 G#6   block 6 fnum $51A   1660.66Hz
01D7: 35 68        db   $35,$68             ; 81 A6   block 6 fnum $568   1759.85Hz
01D9: 35 BA        db   $35,$BA             ; 82 A#6   block 6 fnum $5BA   1864.12Hz
01DB: 36 11        db   $36,$11             ; 83 B6   block 6 fnum $611   1974.74Hz
01DD: 36 6E        db   $36,$6E             ; 84 C7   block 6 fnum $66E   2093.00Hz
01DF: 3B 67        db   $3B,$67             ; 85 C#7   block 7 fnum $367   2215.07Hz
01E1: 3B 9B        db   $3B,$9B             ; 86 D7   block 7 fnum $39B   2347.31Hz
01E3: 3B D2        db   $3B,$D2             ; 87 D#7   block 7 fnum $3D2   2487.18Hz
01E5: 3C 0C        db   $3C,$0C             ; 88 E7   block 7 fnum $40C   2634.68Hz
01E7: 3C 4A        db   $3C,$4A             ; 89 F7   block 7 fnum $44A   2792.36Hz
01E9: 3C 8B        db   $3C,$8B             ; 90 F#7   block 7 fnum $48B   2957.66Hz
01EB: 3C D1        db   $3C,$D1             ; 91 G7   block 7 fnum $4D1   3135.68Hz
01ED: 3D 1A        db   $3D,$1A             ; 92 G#7   block 7 fnum $51A   3321.33Hz
01EF: 3D 68        db   $3D,$68             ; 93 A7   block 7 fnum $568   3519.69Hz
01F1: 3D BA        db   $3D,$BA             ; 94 A#7   block 7 fnum $5BA   3728.23Hz
01F3: 3E 11        db   $3E,$11             ; 95 B7   block 7 fnum $611   3949.48Hz
01F5: 3E 6E        db   $3E,$6E             ; 96 C8   block 7 fnum $66E   4185.99Hz

;================================================================================
; MUSIC: song start. A song command is   call CLEAR_MUSIC_LAYERn / ld hl,header /
; jp START_SONG.  Layers: 1 $4100, 2 $4200, 3 $4300, (4 $4400 unused).
; Each layer = 6 FM channel structures of $20 bytes (see FM CHANNEL in the header).
;================================================================================
CLEAR_MUSIC_LAYER1:
01F7: 21 00 41     ld   hl,$4100            ; layer 1: background tunes
01FA: DD 21 00 41  ld   ix,$4100
01FE: 18 19        jr   CLEAR_LAYER
CLEAR_MUSIC_LAYER2:
0200: 21 00 42     ld   hl,$4200            ; layer 2: in-game themes / jingles
0203: DD 21 00 42  ld   ix,$4200
0207: 18 10        jr   CLEAR_LAYER
CLEAR_MUSIC_LAYER3:
0209: 21 00 43     ld   hl,$4300            ; layer 3: jingles that interrupt
020C: DD 21 00 43  ld   ix,$4300
0210: 18 07        jr   CLEAR_LAYER
CLEAR_MUSIC_LAYER4:
0212: 21 00 44 DD 21 00 44 db   $21,$00,$44,$DD,$21,$00,$44; (not reached)
CLEAR_LAYER:
0219: 11 20 00     ld   de,$0020            ; channel structures are $20 bytes
021C: 06 06        ld   b,$06               ; 6 FM channels per layer
L021E:
021E: 36 00        ld   (hl),$00            ; status = 0
0220: 19           add  hl,de
0221: 10 FB        djnz L021E
0223: C9           ret

; START_SONG: hl = song header
;   db tempo
;   6 x { dw channel_data, db voice, db gate }
START_SONG:
0224: 7E           ld   a,(hl)              ; song header byte 0 = tempo
0225: 23           inc  hl
0226: 08           ex   af,af'              ; keep tempo in a'
0227: 06 06        ld   b,$06
L0229:
0229: DD 35 00     dec  (ix+$00)            ; status $00 -> $FF = active
022C: 3E 06        ld   a,$06               ; ix+$09 = FM channel 0..5
022E: 90           sub  b
022F: DD 77 09     ld   (ix+$09),a
0232: 7E           ld   a,(hl)              ; ix+$0D = data pointer low
0233: 23           inc  hl
0234: DD 77 0D     ld   (ix+$0D),a
0237: 7E           ld   a,(hl)              ; ix+$0C = data pointer high
0238: 23           inc  hl
0239: DD 77 0C     ld   (ix+$0C),a
023C: 7E           ld   a,(hl)              ; ix+$11 = voice number
023D: 23           inc  hl
023E: DD 77 11     ld   (ix+$11),a
0241: 7E           ld   a,(hl)              ; ix+$08 = gate (low nibble: key-off at n/16 of length)
0242: 23           inc  hl
0243: DD 77 08     ld   (ix+$08),a
0246: 08           ex   af,af'              ; ix+$17 = tempo
0247: DD 77 17     ld   (ix+$17),a
024A: 08           ex   af,af'
024B: AF           xor  a                   ; clear length counter, legato, triplet
024C: DD 77 03     ld   (ix+$03),a
024F: DD 77 04     ld   (ix+$04),a
0252: DD 77 1E     ld   (ix+$1E),a
0255: DD 77 1F     ld   (ix+$1F),a
0258: CD 63 02     call LOAD_FM_VOICE       ; program the channel's FM voice
025B: 11 20 00     ld   de,$0020            ; next channel structure
025E: DD 19        add  ix,de
0260: 10 C7        djnz L0229
0262: C9           ret

; LOAD_FM_VOICE: program voice ix+$11 into channel ix+$09
LOAD_FM_VOICE:
0263: D9           exx                      ; uses the alternate registers
0264: 21 00 80     ld   hl,$8000            ; chip 1 for channels 0-2
0267: DD 7E 09     ld   a,(ix+$09)
026A: FE 03        cp   $03
026C: DA 74 02     jp   c,L0274
026F: 21 02 80     ld   hl,$8002            ; chip 2 for channels 3-5
0272: D6 03        sub  $03
L0274:
0274: E5           push hl
0275: 4F           ld   c,a
0276: DD 7E 11     ld   a,(ix+$11)          ; voice number
0279: 6F           ld   l,a
027A: 26 00        ld   h,$00
027C: 29           add  hl,hl               ; x32
027D: 29           add  hl,hl
027E: 29           add  hl,hl
027F: 29           add  hl,hl
0280: 29           add  hl,hl
0281: 11 A7 0A     ld   de,$0AA7            ; + FM_VOICE_BANK
0284: 19           add  hl,de
0285: 06 18        ld   b,$18               ; 24 operator registers
0287: D1           pop  de
0288: 3E 30        ld   a,$30               ; first register $30 + channel
028A: 81           add  a,c
028B: 4F           ld   c,a
L028C:
028C: 79           ld   a,c                 ; register number
028D: 12           ld   (de),a
028E: C6 04        add  a,$04               ; next register is 4 higher (S1,S3,S2,S4 then next group)
0290: 4F           ld   c,a
0291: 1C           inc  e
0292: 7E           ld   a,(hl)              ; three reads: a delay for the YM2203's slow write cycle
0293: 7E           ld   a,(hl)
0294: 7E           ld   a,(hl)
0295: 23           inc  hl
0296: 12           ld   (de),a              ; data
0297: 1D           dec  e
0298: E5           push hl                  ; more delay
0299: E1           pop  hl
029A: E5           push hl
029B: E1           pop  hl
029C: E5           push hl
029D: E1           pop  hl
029E: E5           push hl
029F: E1           pop  hl
02A0: 10 EA        djnz L028C
02A2: 79           ld   a,c                 ; $B0 + channel = feedback / algorithm
02A3: C6 20        add  a,$20
02A5: 12           ld   (de),a
02A6: 1C           inc  e
02A7: 7E           ld   a,(hl)              ; voice byte 24
02A8: 23           inc  hl
02A9: 12           ld   (de),a
02AA: 79           ld   a,c                 ; channel within the chip (0-2)
02AB: E6 03        and  $03
02AD: 86           add  a,(hl)              ; + voice byte 25 = operator key-on mask
02AE: DD 77 06     ld   (ix+$06),a          ; ix+$06 = value for key-on register $28
02B1: D9           exx
02B2: C9           ret

;================================================================================
; MUSIC_UPDATE (every IRQ)
;================================================================================
MUSIC_UPDATE:
02B3: DD 21 00 44  ld   ix,$4400            ; Only the highest active layer plays. Lower layers are frozen
02B7: DD 7E 00     ld   a,(ix+$00)          ; where they are and resume when the upper layer ends.
02BA: A7           and  a
02BB: 20 1D        jr   nz,MUSIC_UPDATE_LAYER
02BD: DD 21 00 43  ld   ix,$4300
02C1: DD 7E 00     ld   a,(ix+$00)
02C4: A7           and  a
02C5: 20 13        jr   nz,MUSIC_UPDATE_LAYER
02C7: DD 21 00 42  ld   ix,$4200
02CB: DD 7E 00     ld   a,(ix+$00)
02CE: A7           and  a
02CF: 20 09        jr   nz,MUSIC_UPDATE_LAYER
02D1: DD 21 00 41  ld   ix,$4100
02D5: DD 7E 00     ld   a,(ix+$00)
02D8: A7           and  a
02D9: C8           ret  z
MUSIC_UPDATE_LAYER:
02DA: 06 06        ld   b,$06               ; 6 channels
L02DC:
02DC: C5           push bc
02DD: DD 7E 00     ld   a,(ix+$00)
02E0: A7           and  a
02E1: 28 03        jr   z,L02E6
02E3: CD EF 02     call MUSIC_CHANNEL_TICK  ; channel active?
L02E6:
02E6: C1           pop  bc
02E7: 11 20 00     ld   de,$0020
02EA: DD 19        add  ix,de
02EC: 10 EE        djnz L02DC
02EE: C9           ret
MUSIC_CHANNEL_TICK:
02EF: DD 7E 1F     ld   a,(ix+$1F)          ; triplet flag
02F2: E6 01        and  $01
02F4: 28 0A        jr   z,MUSIC_COUNTDOWN
02F6: 3A 00 40     ld   a,($4000)           ; and odd tick: count down twice = 2/3 length
02F9: E6 01        and  $01
02FB: 28 03        jr   z,MUSIC_COUNTDOWN
02FD: CD 00 03     call MUSIC_COUNTDOWN
MUSIC_COUNTDOWN:
0300: DD 66 03     ld   h,(ix+$03)          ; ix+$03/$04 = ticks left of this note
0303: DD 6E 04     ld   l,(ix+$04)
0306: 7C           ld   a,h                 ; already zero:
0307: B5           or   l
0308: 28 4A        jr   z,MUSIC_NEXT_EVENT
030A: 2B           dec  hl                  ; count down
030B: 7C           ld   a,h
030C: B5           or   l
030D: 28 45        jr   z,MUSIC_NEXT_EVENT  ; reached zero: next event
030F: DD 74 03     ld   (ix+$03),h
0312: DD 75 04     ld   (ix+$04),l
0315: DD 7E 1E     ld   a,(ix+$1E)          ; legato count running: no key-off
0318: A7           and  a
0319: C0           ret  nz
031A: DD 66 0A     ld   h,(ix+$0A)          ; ix+$0A/$0B = ticks until key-off (gate)
031D: DD 6E 0B     ld   l,(ix+$0B)
0320: 7D           ld   a,l
0321: B4           or   h
0322: C8           ret  z
0323: 2B           dec  hl
0324: DD 74 0A     ld   (ix+$0A),h
0327: DD 75 0B     ld   (ix+$0B),l
032A: 7D           ld   a,l
032B: B4           or   h
032C: C0           ret  nz
032D: DD 7E 06     ld   a,(ix+$06)          ; key-off: channel number without slot bits
0330: E6 03        and  $03
0332: 47           ld   b,a
0333: DD 7E 09     ld   a,(ix+$09)          ; chip 1 or chip 2?
0336: FE 03        cp   $03
0338: 30 0D        jr   nc,KEY_OFF_CHIP2
033A: 3E 28        ld   a,$28               ; reg $28 = key on/off
033C: 32 00 80     ld   ($8000),a
033F: 78           ld   a,b
0340: 00           nop                      ; (spare space for a delay)
0341: 00           nop
0342: 00           nop
0343: 32 01 80     ld   ($8001),a           ; slots off
0346: C9           ret
KEY_OFF_CHIP2:
0347: 3E 28        ld   a,$28
0349: 32 02 80     ld   ($8002),a
034C: 78           ld   a,b
034D: 00           nop
034E: 00           nop
034F: 00           nop
0350: 32 03 80     ld   ($8003),a
0353: C9           ret
MUSIC_NEXT_EVENT:
0354: DD 36 1F 00  ld   (ix+$1F),$00        ; note finished: clear the triplet flag

; MUSIC_READ_EVENT: FM music byte-code (see MUSIC FORMAT in the header)
MUSIC_READ_EVENT:
0358: CD 1E 05     call MUSIC_FETCH_BYTE    ; a = next byte
035B: 47           ld   b,a
035C: E6 1F        and  $1F                 ; low 5 bits: 0 = rest
035E: 28 41        jr   z,MUSIC_PLAY_REST
0360: FE 1F        cp   $1F                 ; $1F = command (top 3 bits)
0362: CA A4 04     jp   z,MUSIC_COMMAND
0365: 4F           ld   c,a                 ; c = pitch 1-30 above the octave base
0366: 78           ld   a,b
0367: E6 E0        and  $E0                 ; top 3 bits = length
0369: 28 28        jr   z,MUSIC_SET_VOICE   ; 0: $01-$1E = voice change
036B: 78           ld   a,b
036C: FE 40        cp   $40                 ; $20-$3F: legato/triplet, $40+: note
036E: 38 11        jr   c,MUSIC_LEGATO_TRIPLET
0370: DD 7E 1E     ld   a,(ix+$1E)          ; legato count running? one less
0373: A7           and  a
0374: 28 03        jr   z,MUSIC_PLAY_NOTE
0376: DD 35 1E     dec  (ix+$1E)
MUSIC_PLAY_NOTE:
0379: 79           ld   a,c                 ; pitch
037A: CD CD 03     call SET_NOTE_KEY_ON     ; frequency + key on
037D: CD 3C 04     call SET_LENGTH          ; length from the top 3 bits
0380: C9           ret
MUSIC_LEGATO_TRIPLET:
0381: FE 30        cp   $30                 ; $30 = triplet
0383: 28 08        jr   z,MUSIC_SET_TRIPLET
0385: 3C           inc  a                   ; $20-$3F except $30: legato for the next n notes
0386: E6 1F        and  $1F
0388: DD 77 1E     ld   (ix+$1E),a
038B: 18 CB        jr   MUSIC_READ_EVENT    ; commands and settings take no time: read on
MUSIC_SET_TRIPLET:
038D: DD 36 1F 01  ld   (ix+$1F),$01
0391: 18 C5        jr   MUSIC_READ_EVENT
MUSIC_SET_VOICE:
0393: DD 70 11     ld   (ix+$11),b          ; ix+$11 = voice
0396: CD 1E 05     call MUSIC_FETCH_BYTE    ; next byte = gate
0399: DD 77 08     ld   (ix+$08),a
039C: CD 63 02     call LOAD_FM_VOICE       ; load the voice into the chip
039F: 18 B7        jr   MUSIC_READ_EVENT
MUSIC_PLAY_REST:
03A1: CD C1 03     call SET_REST
03A4: CD 3C 04     call SET_LENGTH
03A7: C9           ret
MCMD6_DOTTED:
03A8: E1           pop  hl                  ; $DF: dotted note or rest (drop the return to MUSIC_COMMAND)
03A9: CD 1E 05     call MUSIC_FETCH_BYTE
03AC: E6 1F        and  $1F                 ; pitch 0 = dotted rest
03AE: 28 0B        jr   z,MUSIC_DOTTED_REST
03B0: CD CD 03     call SET_NOTE_KEY_ON
03B3: DD CB 00 F6  set  6,(ix+$00)          ; bit 6 of status (set but never tested)
03B7: CD 37 04     call SET_LENGTH_DOTTED   ; length x1.5
03BA: C9           ret
MUSIC_DOTTED_REST:
03BB: CD C1 03     call SET_REST
03BE: CD 37 04     call SET_LENGTH_DOTTED
SET_REST:
03C1: AF           xor  a                   ; frequency 0
03C2: DD 77 01     ld   (ix+$01),a
03C5: DD 77 02     ld   (ix+$02),a
03C8: DD 36 07 02  ld   (ix+$07),$02        ; ix+$07 = 2: resting (1 = sounding; not read elsewhere)
03CC: C9           ret
SET_NOTE_KEY_ON:
03CD: DD 66 13     ld   h,(ix+$13)          ; ix+$13/$14 = octave base pointer into FM_NOTE_TABLE
03D0: DD 6E 14     ld   l,(ix+$14)
03D3: DD 7E 16     ld   a,(ix+$16)          ; pitch
03D6: E6 1F        and  $1F
03D8: EF           rst  $28                 ; de = block/F-number
03D9: DD 73 01     ld   (ix+$01),e          ; ix+$01 = F-number low
03DC: DD 72 02     ld   (ix+$02),d          ; ix+$02 = block/F-number high
03DF: DD CB 00 FE  set  7,(ix+$00)          ; status bit 7 = note on
03E3: DD 36 07 01  ld   (ix+$07),$01
03E7: DD 7E 09     ld   a,(ix+$09)
03EA: 47           ld   b,a
03EB: FE 03        cp   $03
03ED: 30 24        jr   nc,SET_NOTE_CHIP2
03EF: 3E 28        ld   a,$28               ; key on (slot mask | channel); the frequency follows
03F1: 32 00 80     ld   ($8000),a
03F4: DD 7E 06     ld   a,(ix+$06)
03F7: 32 01 80     ld   ($8001),a
03FA: 3E A4        ld   a,$A4               ; reg $A4+ch: block / F-number high
03FC: 80           add  a,b
03FD: 32 00 80     ld   ($8000),a
0400: DD 7E 01     ld   a,(ix+$01)
0403: 32 01 80     ld   ($8001),a
0406: 3E A0        ld   a,$A0               ; reg $A0+ch: F-number low
0408: 80           add  a,b
0409: 32 00 80     ld   ($8000),a
040C: DD 7E 02     ld   a,(ix+$02)
040F: 32 01 80     ld   ($8001),a
0412: C9           ret
SET_NOTE_CHIP2:
0413: 3E 28        ld   a,$28               ; same for chip 2 (channels 3-5)
0415: 32 02 80     ld   ($8002),a
0418: DD 7E 06     ld   a,(ix+$06)
041B: 32 03 80     ld   ($8003),a
041E: 3E A1        ld   a,$A1               ; $A1 + (3..5) = $A4..$A6
0420: 80           add  a,b
0421: 32 02 80     ld   ($8002),a
0424: DD 7E 01     ld   a,(ix+$01)
0427: 32 03 80     ld   ($8003),a
042A: 3E 9D        ld   a,$9D               ; $9D + (3..5) = $A0..$A2
042C: 80           add  a,b
042D: 32 02 80     ld   ($8002),a
0430: DD 7E 02     ld   a,(ix+$02)
0433: 32 03 80     ld   ($8003),a
0436: C9           ret
SET_LENGTH_DOTTED:
0437: 21 8F 04     ld   hl,$048F            ; x1.5 lengths
043A: 18 03        jr   SET_LENGTH_FROM_TABLE
SET_LENGTH:
043C: 21 87 04     ld   hl,$0487            ; normal lengths
SET_LENGTH_FROM_TABLE:
043F: DD 7E 16     ld   a,(ix+$16)          ; top 3 bits of the event byte
0442: 07           rlca
0443: 07           rlca
0444: 07           rlca
0445: E6 07        and  $07
0447: 4F           ld   c,a
0448: E7           rst  $20                 ; table entry
0449: 5F           ld   e,a
044A: DD 66 17     ld   h,(ix+$17)          ; x tempo
044D: CD 97 04     call MULTIPLY_H_BY_E
0450: DD 74 03     ld   (ix+$03),h          ; ix+$03/$04 = note length in ticks
0453: DD 75 04     ld   (ix+$04),l
0456: DD 7E 08     ld   a,(ix+$08)          ; gate 1-15 (0 treated as 1)
0459: E6 0F        and  $0F
045B: 20 01        jr   nz,L045E
045D: 3C           inc  a
L045E:
045E: 54           ld   d,h                 ; length x gate
045F: 5D           ld   e,l
0460: 47           ld   b,a
0461: 3E 00        ld   a,$00
L0463:
0463: 19           add  hl,de
0464: CE 00        adc  a,$00
0466: 10 FB        djnz L0463
0468: CB 3F        srl  a                   ; /16
046A: CB 1C        rr   h
046C: CB 1D        rr   l
046E: CB 3F        srl  a
0470: CB 1C        rr   h
0472: CB 1D        rr   l
0474: CB 3F        srl  a
0476: CB 1C        rr   h
0478: CB 1D        rr   l
047A: CB 3F        srl  a
047C: CB 1C        rr   h
047E: CB 1D        rr   l
0480: DD 74 0A     ld   (ix+$0A),h          ; ix+$0A/$0B = ticks until key-off
0483: DD 75 0B     ld   (ix+$0B),l
0486: C9           ret
LENGTH_TABLE:
0487: 00 00 02 04 08 10 20 40 db   $00,$00,$02,$04,$08,$10,$20,$40; length units for top bits 0-7
DOTTED_LENGTH_TABLE:
048F: 00 00 03 06 0C 18 30 60 db   $00,$00,$03,$06,$0C,$18,$30,$60; dotted (x1.5) lengths
MULTIPLY_H_BY_E:
0497: 16 00        ld   d,$00               ; hl = h x e (8x8 bit multiply)
0499: 2E 00        ld   l,$00
049B: 06 08        ld   b,$08
L049D:
049D: 29           add  hl,hl
049E: 30 01        jr   nc,L04A1
04A0: 19           add  hl,de
L04A1:
04A1: 10 FA        djnz L049D
04A3: C9           ret
MUSIC_COMMAND:
04A4: CD AB 04     call MUSIC_COMMAND_DISPATCH; commands take no time: read the next byte
04A7: C3 58 03     jp   MUSIC_READ_EVENT
04AA: C9           db   $C9                 ; (not reached)

; Music commands ($xF bytes), dispatched on the top 3 bits
MUSIC_COMMAND_DISPATCH:
04AB: DD 7E 16     ld   a,(ix+$16)          ; top 3 bits of the $xF byte
04AE: 07           rlca
04AF: 07           rlca
04B0: 07           rlca
04B1: E6 07        and  $07
04B3: F7           rst  $30
04B4: C4 04        dw   MCMD0_OCTAVE
04B6: D3 04        dw   MCMD1_TEMPO
04B8: DA 04        dw   MCMD2_SET15
04BA: E1 04        dw   MCMD3_JUMP
04BC: EF 04        dw   MCMD4_LOOP_START
04BE: 00 05        dw   MCMD5_LOOP
04C0: A8 03        dw   MCMD6_DOTTED
04C2: 18 05        dw   MCMD7_END
MCMD0_OCTAVE:
04C4: CD 1E 05     call MUSIC_FETCH_BYTE    ; $1F n: octave base = FM_NOTE_TABLE + 2n
04C7: 21 35 01     ld   hl,$0135
04CA: 87           add  a,a
04CB: DF           rst  $18
04CC: DD 74 13     ld   (ix+$13),h
04CF: DD 75 14     ld   (ix+$14),l
04D2: C9           ret
MCMD1_TEMPO:
04D3: CD 1E 05     call MUSIC_FETCH_BYTE    ; $3F n: tempo
04D6: DD 77 17     ld   (ix+$17),a
04D9: C9           ret
MCMD2_SET15:
04DA: CD 1E 05     call MUSIC_FETCH_BYTE    ; $5F n: stored but never read
04DD: DD 77 15     ld   (ix+$15),a
04E0: C9           ret
MCMD3_JUMP:
04E1: CD 1E 05     call MUSIC_FETCH_BYTE    ; $7F lo hi: jump
04E4: 5F           ld   e,a
04E5: CD 1E 05     call MUSIC_FETCH_BYTE
04E8: DD 77 0C     ld   (ix+$0C),a
04EB: DD 73 0D     ld   (ix+$0D),e
04EE: C9           ret
MCMD4_LOOP_START:
04EF: DD 66 0C     ld   h,(ix+$0C)          ; $9F: loop start = current position
04F2: DD 6E 0D     ld   l,(ix+$0D)
04F5: DD 74 0E     ld   (ix+$0E),h
04F8: DD 75 0F     ld   (ix+$0F),l
04FB: DD 36 10 00  ld   (ix+$10),$00        ; loop counter = 0
04FF: C9           ret
MCMD5_LOOP:
0500: CD 1E 05     call MUSIC_FETCH_BYTE    ; $BF n: play the loop body n times
0503: DD 34 10     inc  (ix+$10)
0506: DD 46 10     ld   b,(ix+$10)
0509: B8           cp   b
050A: D8           ret  c
050B: DD 66 0E     ld   h,(ix+$0E)
050E: DD 6E 0F     ld   l,(ix+$0F)
0511: DD 74 0C     ld   (ix+$0C),h
0514: DD 75 0D     ld   (ix+$0D),l
0517: C9           ret
MCMD7_END:
0518: E1           pop  hl                  ; $FF: channel ends (status 0)
0519: DD 36 00 00  ld   (ix+$00),$00
051D: C9           ret
MUSIC_FETCH_BYTE:
051E: DD 66 0C     ld   h,(ix+$0C)          ; ix+$0C/$0D = data pointer
0521: DD 6E 0D     ld   l,(ix+$0D)
0524: 7E           ld   a,(hl)
0525: DD 77 16     ld   (ix+$16),a          ; ix+$16 = current event byte
0528: 23           inc  hl
0529: DD 74 0C     ld   (ix+$0C),h
052C: DD 75 0D     ld   (ix+$0D),l
052F: C9           ret

;================================================================================
; SSG SOUND EFFECTS (every IRQ): run the SFX byte-code
;================================================================================
SFX_UPDATE:
0530: CD 37 05     call SFX_UPDATE_CHIP1    ; SFX: 4 priority slots per chip; only the highest active slot plays
0533: CD 64 05     call SFX_UPDATE_CHIP2
0536: C9           ret
SFX_UPDATE_CHIP1:
0537: DD 21 60 45  ld   ix,$4560            ; chip 1 slots $4560 (highest) .. $4500 (lowest)
053B: DD 7E 00     ld   a,(ix+$00)
053E: A7           and  a
053F: C2 91 05     jp   nz,SFX_TICK
0542: DD 21 40 45  ld   ix,$4540
0546: DD 7E 00     ld   a,(ix+$00)
0549: A7           and  a
054A: C2 91 05     jp   nz,SFX_TICK
054D: DD 21 20 45  ld   ix,$4520
0551: DD 7E 00     ld   a,(ix+$00)
0554: A7           and  a
0555: C2 91 05     jp   nz,SFX_TICK
0558: DD 21 00 45  ld   ix,$4500
055C: DD 7E 00     ld   a,(ix+$00)
055F: A7           and  a
0560: C2 91 05     jp   nz,SFX_TICK
0563: C9           ret
SFX_UPDATE_CHIP2:
0564: DD 21 60 46  ld   ix,$4660            ; chip 2 slots $4660 .. $4600
0568: DD 7E 00     ld   a,(ix+$00)
056B: A7           and  a
056C: C2 91 05     jp   nz,SFX_TICK
056F: DD 21 40 46  ld   ix,$4640
0573: DD 7E 00     ld   a,(ix+$00)
0576: A7           and  a
0577: C2 91 05     jp   nz,SFX_TICK
057A: DD 21 20 46  ld   ix,$4620
057E: DD 7E 00     ld   a,(ix+$00)
0581: A7           and  a
0582: C2 91 05     jp   nz,SFX_TICK
0585: DD 21 00 46  ld   ix,$4600
0589: DD 7E 00     ld   a,(ix+$00)
058C: A7           and  a
058D: C2 91 05     jp   nz,SFX_TICK
0590: C9           ret
SFX_TICK:
0591: DD 66 13     ld   h,(ix+$13)          ; ix+$13/$14 = ticks left in this frame
0594: DD 6E 14     ld   l,(ix+$14)
0597: 7C           ld   a,h                 ; zero: read the next frame
0598: B5           or   l
0599: CA 47 06     jp   z,SFX_NEXT_FRAME
059C: 2B           dec  hl
059D: DD 74 13     ld   (ix+$13),h
05A0: DD 75 14     ld   (ix+$14),l
05A3: CD A7 05     call SFX_APPLY_SLIDES
05A6: C9           ret
SFX_APPLY_SLIDES:
05A7: DD 7E 0C     ld   a,(ix+$0C)          ; tone A sweep: ix+$0C (signed) added to period ix+$01/$02 every tick
05AA: A7           and  a
05AB: 28 15        jr   z,L05C2
05AD: DD 6E 01     ld   l,(ix+$01)
05B0: DD 66 02     ld   h,(ix+$02)
05B3: 16 00        ld   d,$00
05B5: CB 7F        bit  7,a
05B7: 28 01        jr   z,L05BA
05B9: 15           dec  d
L05BA:
05BA: 5F           ld   e,a
05BB: 19           add  hl,de
05BC: DD 75 01     ld   (ix+$01),l
05BF: DD 74 02     ld   (ix+$02),h
L05C2:
05C2: DD 7E 0D     ld   a,(ix+$0D)          ; tone B sweep
05C5: A7           and  a
05C6: 28 15        jr   z,L05DD
05C8: DD 6E 03     ld   l,(ix+$03)
05CB: DD 66 04     ld   h,(ix+$04)
05CE: 16 00        ld   d,$00
05D0: CB 7F        bit  7,a
05D2: 28 01        jr   z,L05D5
05D4: 15           dec  d
L05D5:
05D5: 5F           ld   e,a
05D6: 19           add  hl,de
05D7: DD 75 03     ld   (ix+$03),l
05DA: DD 74 04     ld   (ix+$04),h
L05DD:
05DD: DD 7E 0E     ld   a,(ix+$0E)          ; tone C sweep
05E0: A7           and  a
05E1: 28 15        jr   z,L05F8
05E3: DD 6E 05     ld   l,(ix+$05)
05E6: DD 66 06     ld   h,(ix+$06)
05E9: 16 00        ld   d,$00
05EB: CB 7F        bit  7,a
05ED: 28 01        jr   z,L05F0
05EF: 15           dec  d
L05F0:
05F0: 5F           ld   e,a
05F1: 19           add  hl,de
05F2: DD 75 05     ld   (ix+$05),l
05F5: DD 74 06     ld   (ix+$06),h
L05F8:
05F8: 3A 00 40     ld   a,($4000)           ; volume and noise slides only every 4th tick
05FB: E6 03        and  $03
05FD: C0           ret  nz
05FE: DD 7E 0F     ld   a,(ix+$0F)          ; volume A slide
0601: A7           and  a
0602: 28 07        jr   z,L060B
0604: DD 56 09     ld   d,(ix+$09)
0607: 82           add  a,d
0608: DD 77 09     ld   (ix+$09),a
L060B:
060B: DD 7E 10     ld   a,(ix+$10)          ; volume B slide
060E: A7           and  a
060F: 28 07        jr   z,L0618
0611: DD 56 0A     ld   d,(ix+$0A)
0614: 82           add  a,d
0615: DD 77 0A     ld   (ix+$0A),a
L0618:
0618: DD 7E 11     ld   a,(ix+$11)          ; volume C slide
061B: A7           and  a
061C: 28 07        jr   z,L0625
061E: DD 56 0B     ld   d,(ix+$0B)
0621: 82           add  a,d
0622: DD 77 0B     ld   (ix+$0B),a
L0625:
0625: DD 7E 12     ld   a,(ix+$12)          ; noise period slide
0628: A7           and  a
0629: C8           ret  z
062A: DD 56 07     ld   d,(ix+$07)
062D: 82           add  a,d
062E: DD 77 07     ld   (ix+$07),a
0631: C9           ret
SFX_DEC_WAIT:
0632: DD 66 13     ld   h,(ix+$13)          ; pushed as a return address by SFX_NEXT_FRAME: the first tick of a new frame
0635: DD 6E 14     ld   l,(ix+$14)
0638: 2B           dec  hl
0639: DD 74 13     ld   (ix+$13),h
063C: DD 75 14     ld   (ix+$14),l
063F: C9           ret
SPAR0_AS_FRAME:
0640: E1           pop  hl                  ; parameter 0 = treat as a frame byte (not reachable: SFX_READ_PARAMS stops on 0)
0641: DD 7E 1A     ld   a,(ix+$1A)
0644: C3 4E 06     jp   SFX_FRAME_DISPATCH

; SFX frame reader (see SFX FORMAT in the header)
SFX_NEXT_FRAME:
0647: 21 32 06     ld   hl,$0632            ; after the frame bytes run, count one tick of the new WAIT
064A: E5           push hl
SFX_READ_FRAME:
064B: CD 07 08     call SFX_FETCH_BYTE
SFX_FRAME_DISPATCH:
064E: 47           ld   b,a                 ; frame type = bits 2-4
064F: 0F           rrca
0650: 0F           rrca
0651: E6 07        and  $07
0653: F7           rst  $30
0654: 64 06        dw   SCMD0_WAIT
0656: 76 06        dw   SCMD1_LOOP_START
0658: 89 06        dw   SCMD2_LOOP
065A: A5 06        dw   SCMD3_JUMP
065C: B5 06        dw   SCMD_END
065E: B5 06        dw   SCMD_END
0660: B5 06        dw   SCMD_END
0662: B5 06        dw   SCMD_END
SCMD0_WAIT:
0664: DD 7E 1A     ld   a,(ix+$1A)          ; WAIT: bits 0,1,5-7 = high byte
0667: DD 77 13     ld   (ix+$13),a
066A: CD 07 08     call SFX_FETCH_BYTE      ; next byte = low byte
066D: DD 7E 1A     ld   a,(ix+$1A)
0670: DD 77 14     ld   (ix+$14),a
0673: C3 BB 06     jp   SFX_READ_PARAMS     ; parameter bytes follow
SCMD1_LOOP_START:
0676: DD 66 15     ld   h,(ix+$15)          ; loop start = current position
0679: DD 6E 16     ld   l,(ix+$16)
067C: DD 74 17     ld   (ix+$17),h
067F: DD 75 18     ld   (ix+$18),l
0682: DD 36 19 00  ld   (ix+$19),$00
0686: C3 4B 06     jp   SFX_READ_FRAME
SCMD2_LOOP:
0689: CD 07 08     call SFX_FETCH_BYTE      ; n
068C: DD 34 19     inc  (ix+$19)            ; count
068F: DD 46 19     ld   b,(ix+$19)
0692: B8           cp   b                   ; done n times?
0693: CA 4B 06     jp   z,SFX_READ_FRAME
0696: DD 66 17     ld   h,(ix+$17)          ; no: back to the loop start
0699: DD 6E 18     ld   l,(ix+$18)
069C: DD 74 15     ld   (ix+$15),h
069F: DD 75 16     ld   (ix+$16),l
06A2: C3 4B 06     jp   SFX_READ_FRAME
SCMD3_JUMP:
06A5: CD 07 08     call SFX_FETCH_BYTE      ; jump lo hi
06A8: 5F           ld   e,a
06A9: CD 07 08     call SFX_FETCH_BYTE
06AC: DD 73 16     ld   (ix+$16),e
06AF: DD 77 15     ld   (ix+$15),a
06B2: C3 4B 06     jp   SFX_READ_FRAME
SCMD_END:
06B5: E1           pop  hl                  ; END: drop SFX_DEC_WAIT return; slot off (status 0)
06B6: DD 36 00 00  ld   (ix+$00),$00
06BA: C9           ret

; SFX parameter bytes after a WAIT
SFX_READ_PARAMS:
06BB: DD 7E 1B     ld   a,(ix+$1B)          ; peek: is the next byte a parameter (top 3 bits non-zero)?
06BE: E6 E0        and  $E0
06C0: C8           ret  z
06C1: CD C7 06     call SFX_PARAM_DISPATCH
06C4: C3 BB 06     jp   SFX_READ_PARAMS
SFX_PARAM_DISPATCH:
06C7: CD 07 08     call SFX_FETCH_BYTE      ; parameter type = top 3 bits
06CA: 47           ld   b,a
06CB: 07           rlca
06CC: 07           rlca
06CD: 07           rlca
06CE: E6 07        and  $07
06D0: F7           rst  $30
06D1: 40 06        dw   SPAR0_AS_FRAME
06D3: E1 06        dw   SPAR1_TONE_A
06D5: 1D 07        dw   SPAR2_TONE_B
06D7: 59 07        dw   SPAR3_TONE_C
06D9: 95 07        dw   SPAR4_VOL_A
06DB: AE 07        dw   SPAR5_VOL_B
06DD: C7 07        dw   SPAR6_VOL_C
06DF: E0 07        dw   SPAR7_NOISE
SPAR1_TONE_A:
06E1: DD 7E 1A     ld   a,(ix+$1A)          ; tone A: period = (low nibble << 8) | next byte
06E4: E6 0F        and  $0F
06E6: 57           ld   d,a
06E7: CD 07 08     call SFX_FETCH_BYTE
06EA: 5F           ld   e,a
06EB: 62           ld   h,d
06EC: 6B           ld   l,e
06ED: 7C           ld   a,h
06EE: B5           or   l
06EF: 28 1E        jr   z,L070F             ; 0 = tone off
06F1: 01 FF 0F     ld   bc,$0FFF
06F4: A7           and  a
06F5: ED 42        sbc  hl,bc               ; $FFF = keep the current period
06F7: 28 0F        jr   z,L0708
06F9: DD CB 08 86  res  0,(ix+$08)          ; mixer: tone A on
06FD: EB           ex   de,hl               ; period x16: 4 bits of fraction for the sweep
06FE: 29           add  hl,hl
06FF: 29           add  hl,hl
0700: 29           add  hl,hl
0701: 29           add  hl,hl
0702: DD 74 02     ld   (ix+$02),h
0705: DD 75 01     ld   (ix+$01),l
L0708:
0708: CD 07 08     call SFX_FETCH_BYTE      ; next byte = sweep per tick
070B: DD 77 0C     ld   (ix+$0C),a
070E: C9           ret
L070F:
070F: DD 36 01 00  ld   (ix+$01),$00        ; tone A off
0713: DD 36 02 00  ld   (ix+$02),$00
0717: DD CB 08 C6  set  0,(ix+$08)          ; mixer: tone A off
071B: 18 EB        jr   L0708
SPAR2_TONE_B:
071D: DD 7E 1A     ld   a,(ix+$1A)          ; tone B (as tone A)
0720: E6 0F        and  $0F
0722: 57           ld   d,a
0723: CD 07 08     call SFX_FETCH_BYTE
0726: 5F           ld   e,a
0727: 62           ld   h,d
0728: 6B           ld   l,e
0729: 7C           ld   a,h
072A: B5           or   l
072B: 28 1E        jr   z,L074B
072D: 01 FF 0F     ld   bc,$0FFF
0730: A7           and  a
0731: ED 42        sbc  hl,bc
0733: 28 0F        jr   z,L0744
0735: DD CB 08 8E  res  1,(ix+$08)
0739: EB           ex   de,hl
073A: 29           add  hl,hl
073B: 29           add  hl,hl
073C: 29           add  hl,hl
073D: 29           add  hl,hl
073E: DD 74 04     ld   (ix+$04),h
0741: DD 75 03     ld   (ix+$03),l
L0744:
0744: CD 07 08     call SFX_FETCH_BYTE
0747: DD 77 0D     ld   (ix+$0D),a
074A: C9           ret
L074B:
074B: DD 36 03 00  ld   (ix+$03),$00
074F: DD 36 04 00  ld   (ix+$04),$00
0753: DD CB 08 CE  set  1,(ix+$08)
0757: 18 EB        jr   L0744
SPAR3_TONE_C:
0759: DD 7E 1A     ld   a,(ix+$1A)          ; tone C (as tone A)
075C: E6 0F        and  $0F
075E: 57           ld   d,a
075F: CD 07 08     call SFX_FETCH_BYTE
0762: 5F           ld   e,a
0763: 62           ld   h,d
0764: 6B           ld   l,e
0765: 7C           ld   a,h
0766: B5           or   l
0767: 28 1E        jr   z,L0787
0769: 01 FF 0F     ld   bc,$0FFF
076C: A7           and  a
076D: ED 42        sbc  hl,bc
076F: 28 0F        jr   z,L0780
0771: DD CB 08 96  res  2,(ix+$08)
0775: EB           ex   de,hl
0776: 29           add  hl,hl
0777: 29           add  hl,hl
0778: 29           add  hl,hl
0779: 29           add  hl,hl
077A: DD 74 06     ld   (ix+$06),h
077D: DD 75 05     ld   (ix+$05),l
L0780:
0780: CD 07 08     call SFX_FETCH_BYTE
0783: DD 77 0E     ld   (ix+$0E),a
0786: C9           ret
L0787:
0787: DD 36 05 00  ld   (ix+$05),$00
078B: DD 36 06 00  ld   (ix+$06),$00
078F: DD CB 08 D6  set  2,(ix+$08)
0793: 18 EB        jr   L0780
SPAR4_VOL_A:
0795: DD 7E 1A     ld   a,(ix+$1A)          ; volume A: low 5 bits, $1F = keep
0798: E6 1F        and  $1F
079A: 57           ld   d,a
079B: D6 1F        sub  $1F
079D: 28 08        jr   z,L07A7
079F: 7A           ld   a,d
07A0: 87           add  a,a                 ; x16: 4 bits of fraction
07A1: 87           add  a,a
07A2: 87           add  a,a
07A3: 87           add  a,a
07A4: DD 77 09     ld   (ix+$09),a
L07A7:
07A7: CD 07 08     call SFX_FETCH_BYTE      ; next byte = slide every 4th tick
07AA: DD 77 0F     ld   (ix+$0F),a
07AD: C9           ret
SPAR5_VOL_B:
07AE: DD 7E 1A     ld   a,(ix+$1A)          ; volume B
07B1: E6 1F        and  $1F
07B3: 57           ld   d,a
07B4: D6 1F        sub  $1F
07B6: 28 08        jr   z,L07C0
07B8: 7A           ld   a,d
07B9: 87           add  a,a
07BA: 87           add  a,a
07BB: 87           add  a,a
07BC: 87           add  a,a
07BD: DD 77 0A     ld   (ix+$0A),a
L07C0:
07C0: CD 07 08     call SFX_FETCH_BYTE
07C3: DD 77 10     ld   (ix+$10),a
07C6: C9           ret
SPAR6_VOL_C:
07C7: DD 7E 1A     ld   a,(ix+$1A)          ; volume C
07CA: E6 1F        and  $1F
07CC: 57           ld   d,a
07CD: D6 1F        sub  $1F
07CF: 28 08        jr   z,L07D9
07D1: 7A           ld   a,d
07D2: 87           add  a,a
07D3: 87           add  a,a
07D4: 87           add  a,a
07D5: 87           add  a,a
07D6: DD 77 0B     ld   (ix+$0B),a
L07D9:
07D9: CD 07 08     call SFX_FETCH_BYTE
07DC: DD 77 11     ld   (ix+$11),a
07DF: C9           ret
SPAR7_NOISE:
07E0: DD 7E 1A     ld   a,(ix+$1A)          ; noise period: low 5 bits, $1F = keep
07E3: E6 1F        and  $1F
07E5: 57           ld   d,a
07E6: D6 1F        sub  $1F
07E8: 28 07        jr   z,L07F1
07EA: 7A           ld   a,d                 ; x8: 3 bits of fraction
07EB: 87           add  a,a
07EC: 87           add  a,a
07ED: 87           add  a,a
07EE: DD 77 07     ld   (ix+$07),a
L07F1:
07F1: CD 07 08     call SFX_FETCH_BYTE      ; next byte: bits 3-5 = noise off for A/B/C (mixer)
07F4: E6 38        and  $38
07F6: 47           ld   b,a
07F7: DD 7E 08     ld   a,(ix+$08)
07FA: E6 C7        and  $C7
07FC: 80           add  a,b
07FD: DD 77 08     ld   (ix+$08),a
0800: CD 07 08     call SFX_FETCH_BYTE      ; next byte = noise slide
0803: DD 77 12     ld   (ix+$12),a
0806: C9           ret
SFX_FETCH_BYTE:
0807: DD 66 15     ld   h,(ix+$15)          ; ix+$15/$16 = data pointer
080A: DD 6E 16     ld   l,(ix+$16)
080D: 7E           ld   a,(hl)
080E: DD 77 1A     ld   (ix+$1A),a          ; ix+$1A = this byte
0811: 23           inc  hl
0812: 7E           ld   a,(hl)
0813: DD 77 1B     ld   (ix+$1B),a          ; ix+$1B = peek at the next
0816: DD 74 15     ld   (ix+$15),h
0819: DD 75 16     ld   (ix+$16),l
081C: DD 7E 1A     ld   a,(ix+$1A)
081F: C9           ret

;================================================================================
; SFX commands $01-$1B:  ld ix,slot / ld hl,data / jp START_SFX
;================================================================================
CMD01_STOPPER:
0820: DD 21 20 46  ld   ix,$4620
0824: 21 A7 0E     ld   hl,$0EA7
0827: C3 2E 09     jp   START_SFX
CMD02_MORTAR:
082A: DD 21 20 46  ld   ix,$4620
082E: 21 A8 0E     ld   hl,$0EA8
0831: C3 2E 09     jp   START_SFX
CMD03_BLEEP:
0834: DD 21 20 45  ld   ix,$4520
0838: 21 21 0F     ld   hl,$0F21
083B: C3 2E 09     jp   START_SFX
CMD04_BULLET:
083E: DD 21 00 46  ld   ix,$4600
0842: 21 55 0F     ld   hl,$0F55
0845: C3 2E 09     jp   START_SFX
CMD05_BULLET_HIT:
0848: DD 21 00 45  ld   ix,$4500
084C: 21 FC 0F     ld   hl,$0FFC
084F: C3 2E 09     jp   START_SFX
CMD06_GRENADE:
0852: DD 21 00 45  ld   ix,$4500
0856: 21 8C 10     ld   hl,$108C
0859: C3 2E 09     jp   START_SFX
CMD07_EXPLODE:
085C: DD 21 20 45  ld   ix,$4520
0860: 21 D1 10     ld   hl,$10D1
0863: C3 2E 09     jp   START_SFX
CMD08_EXPLODE_VEHICLE:
0866: DD 21 40 46  ld   ix,$4640
086A: 21 D6 11     ld   hl,$11D6
086D: C3 2E 09     jp   START_SFX
CMD09_EXPLODE_HUT:
0870: DD 21 40 46  ld   ix,$4640
0874: 21 63 12     ld   hl,$1263
0877: C3 2E 09     jp   START_SFX
CMD0A_CLUSTER:
087A: DD 21 40 46  ld   ix,$4640
087E: 21 7C 13     ld   hl,$137C
0881: C3 2E 09     jp   START_SFX
CMD0B_VEHICLE:
0884: DD 21 60 46  ld   ix,$4660
0888: 21 83 18     ld   hl,$1883
088B: C3 2E 09     jp   START_SFX
CMD0C_RETURN:
088E: DD 21 60 46  ld   ix,$4660
0892: 21 89 1B     ld   hl,$1B89
0895: C3 2E 09     jp   START_SFX
CMD0D_BIKER_OFF:
0898: DD 21 60 46  ld   ix,$4660
089C: 21 C9 1B     ld   hl,$1BC9
089F: C3 2E 09     jp   START_SFX
CMD0E_FLUSH:
08A2: DD 21 60 46  ld   ix,$4660
08A6: 21 A0 1D     ld   hl,$1DA0
08A9: C3 2E 09     jp   START_SFX
CMD0F_HELI_ARRIVE:
08AC: DD 21 60 45  ld   ix,$4560
08B0: 21 A1 1D     ld   hl,$1DA1
08B3: C3 2E 09     jp   START_SFX
CMD10_HELI_LAND:
08B6: DD 21 60 45  ld   ix,$4560
08BA: 21 D9 1F     ld   hl,$1FD9
08BD: C3 2E 09     jp   START_SFX
CMD11_HELI_LIFT:
08C0: DD 21 60 45  ld   ix,$4560
08C4: 21 19 20     ld   hl,$2019
08C7: C3 2E 09     jp   START_SFX
CMD12_HELI_RIDE:
08CA: DD 21 60 45  ld   ix,$4560
08CE: 21 4D 23     ld   hl,$234D
08D1: C3 2E 09     jp   START_SFX
CMD13_STOPPER:
08D4: DD 21 60 46  ld   ix,$4660
08D8: 21 8D 23     ld   hl,$238D
08DB: C3 2E 09     jp   START_SFX
CMD14_KILL:
08DE: DD 21 40 46  ld   ix,$4640
08E2: 21 8E 23     ld   hl,$238E
08E5: C3 2E 09     jp   START_SFX
CMD15_SIREN:
08E8: DD 21 40 45  ld   ix,$4540
08EC: 21 2E 26     ld   hl,$262E
08EF: C3 2E 09     jp   START_SFX
CMD16_STOP_SIREN:
08F2: DD 21 40 45  ld   ix,$4540
08F6: 21 AB 26     ld   hl,$26AB
08F9: C3 2E 09     jp   START_SFX
CMD17_STOPPER:
08FC: DD 21 60 45  ld   ix,$4560
0900: 21 AC 26     ld   hl,$26AC
0903: C3 2E 09     jp   START_SFX
CMD18_AMMO:
0906: DD 21 60 45  ld   ix,$4560
090A: 21 AD 26     ld   hl,$26AD
090D: C3 2E 09     jp   START_SFX
CMD19_FLUSH1:
0910: DD 21 60 45  ld   ix,$4560
0914: 21 7C 27     ld   hl,$277C
0917: C3 2E 09     jp   START_SFX
CMD1A_CREDIT:
091A: DD 21 60 45  ld   ix,$4560
091E: 21 7D 27     ld   hl,$277D
0921: C3 2E 09     jp   START_SFX
CMD1B_EXTRALIFE:
0924: DD 21 60 45  ld   ix,$4560
0928: 21 5C 28     ld   hl,$285C
092B: C3 2E 09     jp   START_SFX

; START_SFX: start the SFX at hl in slot ix (replaces whatever was in it)
START_SFX:
092E: DD 74 15     ld   (ix+$15),h          ; ix+$15/$16 = data pointer
0931: DD 75 16     ld   (ix+$16),l
0934: DD 74 17     ld   (ix+$17),h          ; ix+$17/$18 = loop start
0937: DD 75 18     ld   (ix+$18),l
093A: DD 35 00     dec  (ix+$00)            ; status $00 -> $FF = active
093D: DD 36 13 00  ld   (ix+$13),$00        ; WAIT = 0: read the first frame next tick
0941: DD 36 14 00  ld   (ix+$14),$00
0945: DD 36 19 00  ld   (ix+$19),$00        ; loop counter
0949: DD 36 08 FF  ld   (ix+$08),$FF        ; mixer: everything off
094D: C9           ret

;================================================================================
; SSG_OUTPUT (every IRQ): copy the highest SFX slot of each chip to the SSG
; registers. SFX slots $4500-$4560 drive YM2203 #1, $4600-$4660 drive #2.
;================================================================================
SSG_OUTPUT:
094E: CD 55 09     call SSG_OUTPUT_CHIP1
0951: CD 27 0A     call SSG_OUTPUT_CHIP2
0954: C9           ret
SSG_OUTPUT_CHIP1:
0955: DD 21 60 45  ld   ix,$4560            ; chip 1: find the highest active slot
0959: DD 7E 00     ld   a,(ix+$00)
095C: A7           and  a
095D: 20 24        jr   nz,SSG_CHIP1_ACTIVE
095F: DD 21 40 45  ld   ix,$4540
0963: DD 7E 00     ld   a,(ix+$00)
0966: A7           and  a
0967: 20 1A        jr   nz,SSG_CHIP1_ACTIVE
0969: DD 21 20 45  ld   ix,$4520
096D: DD 7E 00     ld   a,(ix+$00)
0970: A7           and  a
0971: 20 10        jr   nz,SSG_CHIP1_ACTIVE
0973: DD 21 00 45  ld   ix,$4500
0977: DD 7E 00     ld   a,(ix+$00)
097A: A7           and  a
097B: 20 06        jr   nz,SSG_CHIP1_ACTIVE
097D: 11 9B 0A     ld   de,$0A9B            ; none: write silence
0980: C3 8A 09     jp   SSG_CHIP1_WRITE
SSG_CHIP1_ACTIVE:
0983: FD 21 00 47  ld   iy,$4700            ; shadow registers chip 1
0987: CD 93 09     call SFX_TO_SHADOW
SSG_CHIP1_WRITE:
098A: 21 00 80     ld   hl,$8000            ; YM2203 #1 address / data
098D: 01 01 80     ld   bc,$8001
0990: C3 62 0A     jp   WRITE_SSG_REGS
SFX_TO_SHADOW:
0993: DD 6E 01     ld   l,(ix+$01)          ; periods /16 (drop the fraction)
0996: DD 66 02     ld   h,(ix+$02)
0999: CB 3C        srl  h
099B: CB 1D        rr   l
099D: CB 3C        srl  h
099F: CB 1D        rr   l
09A1: CB 3C        srl  h
09A3: CB 1D        rr   l
09A5: CB 3C        srl  h
09A7: CB 1D        rr   l
09A9: FD 75 01     ld   (iy+$01),l
09AC: FD 74 02     ld   (iy+$02),h
09AF: DD 6E 03     ld   l,(ix+$03)
09B2: DD 66 04     ld   h,(ix+$04)
09B5: CB 3C        srl  h
09B7: CB 1D        rr   l
09B9: CB 3C        srl  h
09BB: CB 1D        rr   l
09BD: CB 3C        srl  h
09BF: CB 1D        rr   l
09C1: CB 3C        srl  h
09C3: CB 1D        rr   l
09C5: FD 75 03     ld   (iy+$03),l
09C8: FD 74 04     ld   (iy+$04),h
09CB: DD 6E 05     ld   l,(ix+$05)
09CE: DD 66 06     ld   h,(ix+$06)
09D1: CB 3C        srl  h
09D3: CB 1D        rr   l
09D5: CB 3C        srl  h
09D7: CB 1D        rr   l
09D9: CB 3C        srl  h
09DB: CB 1D        rr   l
09DD: CB 3C        srl  h
09DF: CB 1D        rr   l
09E1: FD 75 05     ld   (iy+$05),l
09E4: FD 74 06     ld   (iy+$06),h
09E7: DD 7E 07     ld   a,(ix+$07)          ; noise /8
09EA: CB 3F        srl  a
09EC: CB 3F        srl  a
09EE: CB 3F        srl  a
09F0: FD 77 07     ld   (iy+$07),a
09F3: DD 7E 08     ld   a,(ix+$08)          ; mixer
09F6: FD 77 08     ld   (iy+$08),a
09F9: DD 7E 09     ld   a,(ix+$09)          ; volumes /16
09FC: CB 3F        srl  a
09FE: CB 3F        srl  a
0A00: CB 3F        srl  a
0A02: CB 3F        srl  a
0A04: FD 77 09     ld   (iy+$09),a
0A07: DD 7E 0A     ld   a,(ix+$0A)
0A0A: CB 3F        srl  a
0A0C: CB 3F        srl  a
0A0E: CB 3F        srl  a
0A10: CB 3F        srl  a
0A12: FD 77 0A     ld   (iy+$0A),a
0A15: DD 7E 0B     ld   a,(ix+$0B)
0A18: CB 3F        srl  a
0A1A: CB 3F        srl  a
0A1C: CB 3F        srl  a
0A1E: CB 3F        srl  a
0A20: FD 77 0B     ld   (iy+$0B),a
0A23: FD E5        push iy                  ; de = shadow block
0A25: D1           pop  de
0A26: C9           ret
SSG_OUTPUT_CHIP2:
0A27: DD 21 60 46  ld   ix,$4660
0A2B: DD 7E 00     ld   a,(ix+$00)
0A2E: A7           and  a
0A2F: 20 24        jr   nz,SSG_CHIP2_ACTIVE
0A31: DD 21 40 46  ld   ix,$4640
0A35: DD 7E 00     ld   a,(ix+$00)
0A38: A7           and  a
0A39: 20 1A        jr   nz,SSG_CHIP2_ACTIVE
0A3B: DD 21 20 46  ld   ix,$4620
0A3F: DD 7E 00     ld   a,(ix+$00)
0A42: A7           and  a
0A43: 20 10        jr   nz,SSG_CHIP2_ACTIVE
0A45: DD 21 00 46  ld   ix,$4600
0A49: DD 7E 00     ld   a,(ix+$00)
0A4C: A7           and  a
0A4D: 20 06        jr   nz,SSG_CHIP2_ACTIVE
0A4F: 11 9B 0A     ld   de,$0A9B
0A52: C3 5C 0A     jp   SSG_CHIP2_WRITE
SSG_CHIP2_ACTIVE:
0A55: FD 21 10 47  ld   iy,$4710            ; shadow registers chip 2
0A59: CD 93 09     call SFX_TO_SHADOW
SSG_CHIP2_WRITE:
0A5C: 21 02 80     ld   hl,$8002            ; YM2203 #2 address / data
0A5F: 01 03 80     ld   bc,$8003
WRITE_SSG_REGS:
0A62: 1C           inc  e                   ; registers 0-10 from the block at de+1: tone periods, noise, mixer, volumes
0A63: 36 00        ld   (hl),$00
0A65: 1A           ld   a,(de)
0A66: 1C           inc  e
0A67: 02           ld   (bc),a
0A68: 36 01        ld   (hl),$01
0A6A: 1A           ld   a,(de)
0A6B: 1C           inc  e
0A6C: 02           ld   (bc),a
0A6D: 36 02        ld   (hl),$02
0A6F: 1A           ld   a,(de)
0A70: 1C           inc  e
0A71: 02           ld   (bc),a
0A72: 36 03        ld   (hl),$03
0A74: 1A           ld   a,(de)
0A75: 1C           inc  e
0A76: 02           ld   (bc),a
0A77: 36 04        ld   (hl),$04
0A79: 1A           ld   a,(de)
0A7A: 1C           inc  e
0A7B: 02           ld   (bc),a
0A7C: 36 05        ld   (hl),$05
0A7E: 1A           ld   a,(de)
0A7F: 1C           inc  e
0A80: 02           ld   (bc),a
0A81: 36 06        ld   (hl),$06
0A83: 1A           ld   a,(de)
0A84: 1C           inc  e
0A85: 02           ld   (bc),a
0A86: 36 07        ld   (hl),$07
0A88: 1A           ld   a,(de)
0A89: 1C           inc  e
0A8A: 02           ld   (bc),a
0A8B: 36 08        ld   (hl),$08
0A8D: 1A           ld   a,(de)
0A8E: 1C           inc  e
0A8F: 02           ld   (bc),a
0A90: 36 09        ld   (hl),$09
0A92: 1A           ld   a,(de)
0A93: 1C           inc  e
0A94: 02           ld   (bc),a
0A95: 36 0A        ld   (hl),$0A
0A97: 1A           ld   a,(de)
0A98: 1C           inc  e
0A99: 02           ld   (bc),a
0A9A: C9           ret
SSG_SILENCE:
0A9B: 00 00 00 00 00 00 00 00 FF 00 00 00 db   $00,$00,$00,$00,$00,$00,$00,$00,$FF,$00,$00,$00; silence: periods 0, mixer $FF (all off), volumes 0

;================================================================================
; FM_VOICE_BANK: 32 x 32 bytes (see VOICE BANK in the header)
;================================================================================

; voice 0: algorithm 2, feedback 7, key-on mask $F0   used by songs: none
FM_VOICE_BANK:
0AA7: 31 31 53 41  db   $31,$31,$53,$41     ; DT/MUL  S1 dt3 mul1   S3 dt3 mul1   S2 dt5 mul3   S4 dt4 mul1 
0AAB: 18 12 21 00  db   $18,$12,$21,$00     ; TL      S1 tl24   S3 tl18   S2 tl33   S4 tl0  
0AAF: 8C 11 4F 52  db   $8C,$11,$4F,$52     ; KS/AR   S1 ks2 ar12  S3 ks0 ar17  S2 ks1 ar15  S4 ks1 ar18
0AB3: 06 15 08 03  db   $06,$15,$08,$03     ; AM/DR   S1 dr6   S3 dr21  S2 dr8   S4 dr3 
0AB7: 03 00 00 00  db   $03,$00,$00,$00     ; SR      S1 sr3   S3 sr0   S2 sr0   S4 sr0 
0ABB: F7 D8 E8 D7  db   $F7,$D8,$E8,$D7     ; SL/RR   S1 sl15 rr7   S3 sl13 rr8   S2 sl14 rr8   S4 sl13 rr7 
0ABF: 3A           db   $3A                 ; FB 7 / ALG 2
0AC0: F0           db   $F0                 ; key-on operator mask
0AC1: 8D F8 AA F9 C8 db   $8D,$F8,$AA,$F9,$C8; unused
0AC6: 00           db   $00                 ; voice number

; voice 1: algorithm 2, feedback 7, key-on mask $F0   used by songs: $20,$21,$22,$24,$25,$26,$27,$28,$29,$2A,$2C
0AC7: 31 31 37 31  db   $31,$31,$37,$31     ; DT/MUL  S1 dt3 mul1   S3 dt3 mul1   S2 dt3 mul7   S4 dt3 mul1 
0ACB: 19 19 38 00  db   $19,$19,$38,$00     ; TL      S1 tl25   S3 tl25   S2 tl56   S4 tl0  
0ACF: 91 8F 8F 55  db   $91,$8F,$8F,$55     ; KS/AR   S1 ks2 ar17  S3 ks2 ar15  S2 ks2 ar15  S4 ks1 ar21
0AD3: 10 05 05 05  db   $10,$05,$05,$05     ; AM/DR   S1 dr16  S3 dr5   S2 dr5   S4 dr5 
0AD7: 00 00 00 00  db   $00,$00,$00,$00     ; SR      S1 sr0   S3 sr0   S2 sr0   S4 sr0 
0ADB: 12 24 C4 F4  db   $12,$24,$C4,$F4     ; SL/RR   S1 sl1  rr2   S3 sl2  rr4   S2 sl12 rr4   S4 sl15 rr4 
0ADF: 3A           db   $3A                 ; FB 7 / ALG 2
0AE0: F0           db   $F0                 ; key-on operator mask
0AE1: 23 57 EB 40 D6 db   $23,$57,$EB,$40,$D6; unused
0AE6: 01           db   $01                 ; voice number

; voice 2: algorithm 2, feedback 7, key-on mask $F0   used by songs: $20,$21,$22,$25,$26,$27,$28,$2A,$2C
0AE7: 40 30 45 40  db   $40,$30,$45,$40     ; DT/MUL  S1 dt4 mul0   S3 dt3 mul0   S2 dt4 mul5   S4 dt4 mul0 
0AEB: 18 1E 2C 00  db   $18,$1E,$2C,$00     ; TL      S1 tl24   S3 tl30   S2 tl44   S4 tl0  
0AEF: 50 57 59 5F  db   $50,$57,$59,$5F     ; KS/AR   S1 ks1 ar16  S3 ks1 ar23  S2 ks1 ar25  S4 ks1 ar31
0AF3: 0A 0D 0B 04  db   $0A,$0D,$0B,$04     ; AM/DR   S1 dr10  S3 dr13  S2 dr11  S4 dr4 
0AF7: 00 00 00 00  db   $00,$00,$00,$00     ; SR      S1 sr0   S3 sr0   S2 sr0   S4 sr0 
0AFB: E3 94 A6 F6  db   $E3,$94,$A6,$F6     ; SL/RR   S1 sl14 rr3   S3 sl9  rr4   S2 sl10 rr6   S4 sl15 rr6 
0AFF: 3A           db   $3A                 ; FB 7 / ALG 2
0B00: F0           db   $F0                 ; key-on operator mask
0B01: E0 CF C0 00 08 db   $E0,$CF,$C0,$00,$08; unused
0B06: 02           db   $02                 ; voice number

; voice 3: algorithm 1, feedback 7, key-on mask $F0   used by songs: none
0B07: 0F 00 00 00  db   $0F,$00,$00,$00     ; DT/MUL  S1 dt0 mul15  S3 dt0 mul0   S2 dt0 mul0   S4 dt0 mul0 
0B0B: 0F 01 03 00  db   $0F,$01,$03,$00     ; TL      S1 tl15   S3 tl1    S2 tl3    S4 tl0  
0B0F: CD 0D 11 11  db   $CD,$0D,$11,$11     ; KS/AR   S1 ks3 ar13  S3 ks0 ar13  S2 ks0 ar17  S4 ks0 ar17
0B13: 13 0F 0E 0B  db   $13,$0F,$0E,$0B     ; AM/DR   S1 dr19  S3 dr15  S2 dr14  S4 dr11
0B17: 1D 1D 10 07  db   $1D,$1D,$10,$07     ; SR      S1 sr29  S3 sr29  S2 sr16  S4 sr7 
0B1B: F2 F8 F6 08  db   $F2,$F8,$F6,$08     ; SL/RR   S1 sl15 rr2   S3 sl15 rr8   S2 sl15 rr6   S4 sl0  rr8 
0B1F: 39           db   $39                 ; FB 7 / ALG 1
0B20: F0           db   $F0                 ; key-on operator mask
0B21: AF 00 CF 00 08 db   $AF,$00,$CF,$00,$08; unused
0B26: 03           db   $03                 ; voice number

; voice 4: algorithm 1, feedback 7, key-on mask $F0   used by songs: $27,$29
0B27: 00 00 20 30  db   $00,$00,$20,$30     ; DT/MUL  S1 dt0 mul0   S3 dt0 mul0   S2 dt2 mul0   S4 dt3 mul0 
0B2B: 20 1B 20 00  db   $20,$1B,$20,$00     ; TL      S1 tl32   S3 tl27   S2 tl32   S4 tl0  
0B2F: 1D 1D 1D 1F  db   $1D,$1D,$1D,$1F     ; KS/AR   S1 ks0 ar29  S3 ks0 ar29  S2 ks0 ar29  S4 ks0 ar31
0B33: 06 0D 00 00  db   $06,$0D,$00,$00     ; AM/DR   S1 dr6   S3 dr13  S2 dr0   S4 dr0 
0B37: 00 06 06 07  db   $00,$06,$06,$07     ; SR      S1 sr0   S3 sr6   S2 sr6   S4 sr7 
0B3B: 04 D4 F4 F5  db   $04,$D4,$F4,$F5     ; SL/RR   S1 sl0  rr4   S3 sl13 rr4   S2 sl15 rr4   S4 sl15 rr5 
0B3F: 39           db   $39                 ; FB 7 / ALG 1
0B40: F0           db   $F0                 ; key-on operator mask
0B41: 00 00 40 00 00 db   $00,$00,$40,$00,$00; unused
0B46: 04           db   $04                 ; voice number

; voice 5: algorithm 2, feedback 7, key-on mask $F0   used by songs: $28,$29
0B47: 40 30 45 40  db   $40,$30,$45,$40     ; DT/MUL  S1 dt4 mul0   S3 dt3 mul0   S2 dt4 mul5   S4 dt4 mul0 
0B4B: 18 1E 2C 00  db   $18,$1E,$2C,$00     ; TL      S1 tl24   S3 tl30   S2 tl44   S4 tl0  
0B4F: 50 57 59 5F  db   $50,$57,$59,$5F     ; KS/AR   S1 ks1 ar16  S3 ks1 ar23  S2 ks1 ar25  S4 ks1 ar31
0B53: 0A 0D 0B 04  db   $0A,$0D,$0B,$04     ; AM/DR   S1 dr10  S3 dr13  S2 dr11  S4 dr4 
0B57: 00 00 00 00  db   $00,$00,$00,$00     ; SR      S1 sr0   S3 sr0   S2 sr0   S4 sr0 
0B5B: E3 94 A6 F4  db   $E3,$94,$A6,$F4     ; SL/RR   S1 sl14 rr3   S3 sl9  rr4   S2 sl10 rr6   S4 sl15 rr4 
0B5F: 3A           db   $3A                 ; FB 7 / ALG 2
0B60: F0           db   $F0                 ; key-on operator mask
0B61: 00 CF 00 08 04 db   $00,$CF,$00,$08,$04; unused
0B66: 05           db   $05                 ; voice number

; voice 6: algorithm 4, feedback 7, key-on mask $F0   used by songs: $20,$21,$22,$24,$25,$28,$29,$2C
0B67: 3F 32 30 32  db   $3F,$32,$30,$32     ; DT/MUL  S1 dt3 mul15  S3 dt3 mul2   S2 dt3 mul0   S4 dt3 mul2 
0B6B: 0C 0C 00 00  db   $0C,$0C,$00,$00     ; TL      S1 tl12   S3 tl12   S2 tl0    S4 tl0  
0B6F: 9F 1F 1F 1F  db   $9F,$1F,$1F,$1F     ; KS/AR   S1 ks2 ar31  S3 ks0 ar31  S2 ks0 ar31  S4 ks0 ar31
0B73: 00 19 13 0C  db   $00,$19,$13,$0C     ; AM/DR   S1 dr0   S3 dr25  S2 dr19  S4 dr12
0B77: 00 00 1F 0D  db   $00,$00,$1F,$0D     ; SR      S1 sr0   S3 sr0   S2 sr31  S4 sr13
0B7B: F1 F8 AA D8  db   $F1,$F8,$AA,$D8     ; SL/RR   S1 sl15 rr1   S3 sl15 rr8   S2 sl10 rr10  S4 sl13 rr8 
0B7F: 3C           db   $3C                 ; FB 7 / ALG 4
0B80: F0           db   $F0                 ; key-on operator mask
0B81: 70 43 C0 70 64 db   $70,$43,$C0,$70,$64; unused
0B86: 06           db   $06                 ; voice number

; voice 7: algorithm 4, feedback 7, key-on mask $F0   used by songs: $26
0B87: 3F 33 30 33  db   $3F,$33,$30,$33     ; DT/MUL  S1 dt3 mul15  S3 dt3 mul3   S2 dt3 mul0   S4 dt3 mul3 
0B8B: 0A 04 00 00  db   $0A,$04,$00,$00     ; TL      S1 tl10   S3 tl4    S2 tl0    S4 tl0  
0B8F: 9F 1F 1F 1F  db   $9F,$1F,$1F,$1F     ; KS/AR   S1 ks2 ar31  S3 ks0 ar31  S2 ks0 ar31  S4 ks0 ar31
0B93: 00 1D 13 0C  db   $00,$1D,$13,$0C     ; AM/DR   S1 dr0   S3 dr29  S2 dr19  S4 dr12
0B97: 00 00 1F 0D  db   $00,$00,$1F,$0D     ; SR      S1 sr0   S3 sr0   S2 sr31  S4 sr13
0B9B: F8 FD AA D8  db   $F8,$FD,$AA,$D8     ; SL/RR   S1 sl15 rr8   S3 sl15 rr13  S2 sl10 rr10  S4 sl13 rr8 
0B9F: 3C           db   $3C                 ; FB 7 / ALG 4
0BA0: F0           db   $F0                 ; key-on operator mask
0BA1: F9 00 25 EA F7 db   $F9,$00,$25,$EA,$F7; unused
0BA6: 07           db   $07                 ; voice number

; voice 8: algorithm 1, feedback 7, key-on mask $F0   used by songs: none
0BA7: 01 00 00 00  db   $01,$00,$00,$00     ; DT/MUL  S1 dt0 mul1   S3 dt0 mul0   S2 dt0 mul0   S4 dt0 mul0 
0BAB: 0D 06 06 00  db   $0D,$06,$06,$00     ; TL      S1 tl13   S3 tl6    S2 tl6    S4 tl0  
0BAF: DF 1F 1F 1F  db   $DF,$1F,$1F,$1F     ; KS/AR   S1 ks3 ar31  S3 ks0 ar31  S2 ks0 ar31  S4 ks0 ar31
0BB3: 03 0F 0F 0F  db   $03,$0F,$0F,$0F     ; AM/DR   S1 dr3   S3 dr15  S2 dr15  S4 dr15
0BB7: 00 02 02 02  db   $00,$02,$02,$02     ; SR      S1 sr0   S3 sr2   S2 sr2   S4 sr2 
0BBB: 04 F4 F5 F5  db   $04,$F4,$F5,$F5     ; SL/RR   S1 sl0  rr4   S3 sl15 rr4   S2 sl15 rr5   S4 sl15 rr5 
0BBF: 39           db   $39                 ; FB 7 / ALG 1
0BC0: F0           db   $F0                 ; key-on operator mask
0BC1: FF 70 40 B0 70 db   $FF,$70,$40,$B0,$70; unused
0BC6: 08           db   $08                 ; voice number

; voice 9: algorithm 6, feedback 7, key-on mask $F0   used by songs: $26,$28,$2A
0BC7: 34 34 34 34  db   $34,$34,$34,$34     ; DT/MUL  S1 dt3 mul4   S3 dt3 mul4   S2 dt3 mul4   S4 dt3 mul4 
0BCB: 21 02 16 00  db   $21,$02,$16,$00     ; TL      S1 tl33   S3 tl2    S2 tl22   S4 tl0  
0BCF: 1F 12 11 11  db   $1F,$12,$11,$11     ; KS/AR   S1 ks0 ar31  S3 ks0 ar18  S2 ks0 ar17  S4 ks0 ar17
0BD3: 0A 0B 06 16  db   $0A,$0B,$06,$16     ; AM/DR   S1 dr10  S3 dr11  S2 dr6   S4 dr22
0BD7: 0F 00 00 00  db   $0F,$00,$00,$00     ; SR      S1 sr15  S3 sr0   S2 sr0   S4 sr0 
0BDB: A8 E6 06 F6  db   $A8,$E6,$06,$F6     ; SL/RR   S1 sl10 rr8   S3 sl14 rr6   S2 sl0  rr6   S4 sl15 rr6 
0BDF: 3E           db   $3E                 ; FB 7 / ALG 6
0BE0: F0           db   $F0                 ; key-on operator mask
0BE1: FF 70 6F FF 70 db   $FF,$70,$6F,$FF,$70; unused
0BE6: 09           db   $09                 ; voice number

; voice 10: algorithm 3, feedback 7, key-on mask $F0   used by songs: $28
0BE7: 31 34 32 31  db   $31,$34,$32,$31     ; DT/MUL  S1 dt3 mul1   S3 dt3 mul4   S2 dt3 mul2   S4 dt3 mul1 
0BEB: 20 34 2A 00  db   $20,$34,$2A,$00     ; TL      S1 tl32   S3 tl52   S2 tl42   S4 tl0  
0BEF: 5F 5F 13 51  db   $5F,$5F,$13,$51     ; KS/AR   S1 ks1 ar31  S3 ks1 ar31  S2 ks0 ar19  S4 ks1 ar17
0BF3: 00 0F 0B 04  db   $00,$0F,$0B,$04     ; AM/DR   S1 dr0   S3 dr15  S2 dr11  S4 dr4 
0BF7: 00 00 00 00  db   $00,$00,$00,$00     ; SR      S1 sr0   S3 sr0   S2 sr0   S4 sr0 
0BFB: F0 F5 B7 F6  db   $F0,$F5,$B7,$F6     ; SL/RR   S1 sl15 rr0   S3 sl15 rr5   S2 sl11 rr7   S4 sl15 rr6 
0BFF: 3B           db   $3B                 ; FB 7 / ALG 3
0C00: F0           db   $F0                 ; key-on operator mask
0C01: 30 8F 00 00 03 db   $30,$8F,$00,$00,$03; unused
0C06: 0A           db   $0A                 ; voice number

; voice 11: algorithm 3, feedback 7, key-on mask $F0   used by songs: $23
0C07: 6C 60 69 61  db   $6C,$60,$69,$61     ; DT/MUL  S1 dt6 mul12  S3 dt6 mul0   S2 dt6 mul9   S4 dt6 mul1 
0C0B: 22 23 2B 00  db   $22,$23,$2B,$00     ; TL      S1 tl34   S3 tl35   S2 tl43   S4 tl0  
0C0F: DF 1F 1F DF  db   $DF,$1F,$1F,$DF     ; KS/AR   S1 ks3 ar31  S3 ks0 ar31  S2 ks0 ar31  S4 ks3 ar31
0C13: 04 04 05 01  db   $04,$04,$05,$01     ; AM/DR   S1 dr4   S3 dr4   S2 dr5   S4 dr1 
0C17: 04 04 04 02  db   $04,$04,$04,$02     ; SR      S1 sr4   S3 sr4   S2 sr4   S4 sr2 
0C1B: 04 E4 F4 54  db   $04,$E4,$F4,$54     ; SL/RR   S1 sl0  rr4   S3 sl14 rr4   S2 sl15 rr4   S4 sl5  rr4 
0C1F: 3B           db   $3B                 ; FB 7 / ALG 3
0C20: F0           db   $F0                 ; key-on operator mask
0C21: 00 03 21 68 30 db   $00,$03,$21,$68,$30; unused
0C26: 0B           db   $0B                 ; voice number

; voice 12: algorithm 0, feedback 4, key-on mask $F0   used by songs: $24,$2C
0C27: 64 60 65 61  db   $64,$60,$65,$61     ; DT/MUL  S1 dt6 mul4   S3 dt6 mul0   S2 dt6 mul5   S4 dt6 mul1 
0C2B: 2A 1D 39 00  db   $2A,$1D,$39,$00     ; TL      S1 tl42   S3 tl29   S2 tl57   S4 tl0  
0C2F: DF 9F DF 9F  db   $DF,$9F,$DF,$9F     ; KS/AR   S1 ks3 ar31  S3 ks2 ar31  S2 ks3 ar31  S4 ks2 ar31
0C33: 07 09 06 06  db   $07,$09,$06,$06     ; AM/DR   S1 dr7   S3 dr9   S2 dr6   S4 dr6 
0C37: 07 06 06 08  db   $07,$06,$06,$08     ; SR      S1 sr7   S3 sr6   S2 sr6   S4 sr8 
0C3B: C7 E6 E6 06  db   $C7,$E6,$E6,$06     ; SL/RR   S1 sl12 rr7   S3 sl14 rr6   S2 sl14 rr6   S4 sl0  rr6 
0C3F: 20           db   $20                 ; FB 4 / ALG 0
0C40: F0           db   $F0                 ; key-on operator mask
0C41: CF 00 00 03 2F db   $CF,$00,$00,$03,$2F; unused
0C46: 0C           db   $0C                 ; voice number

; voice 13: algorithm 2, feedback 7, key-on mask $C0   used by songs: $23
0C47: 3C 31 4F 21  db   $3C,$31,$4F,$21     ; DT/MUL  S1 dt3 mul12  S3 dt3 mul1   S2 dt4 mul15  S4 dt2 mul1 
0C4B: 25 09 39 00  db   $25,$09,$39,$00     ; TL      S1 tl37   S3 tl9    S2 tl57   S4 tl0  
0C4F: 1F 1F DF 9F  db   $1F,$1F,$DF,$9F     ; KS/AR   S1 ks0 ar31  S3 ks0 ar31  S2 ks3 ar31  S4 ks2 ar31
0C53: 0C 0C 02 05  db   $0C,$0C,$02,$05     ; AM/DR   S1 dr12  S3 dr12  S2 dr2   S4 dr5 
0C57: 04 00 04 07  db   $04,$00,$04,$07     ; SR      S1 sr4   S3 sr0   S2 sr4   S4 sr7 
0C5B: E6 F7 02 D5  db   $E6,$F7,$02,$D5     ; SL/RR   S1 sl14 rr6   S3 sl15 rr7   S2 sl0  rr2   S4 sl13 rr5 
0C5F: 3A           db   $3A                 ; FB 7 / ALG 2
0C60: C0           db   $C0                 ; key-on operator mask
0C61: AF 00 CF 00 00 db   $AF,$00,$CF,$00,$00; unused
0C66: 0D           db   $0D                 ; voice number

; voice 14: algorithm 4, feedback 0, key-on mask $F0   used by songs: none
0C67: 08 10 04 40  db   $08,$10,$04,$40     ; DT/MUL  S1 dt0 mul8   S3 dt1 mul0   S2 dt0 mul4   S4 dt4 mul0 
0C6B: 2E 22 11 00  db   $2E,$22,$11,$00     ; TL      S1 tl46   S3 tl34   S2 tl17   S4 tl0  
0C6F: 94 9F 8E 8F  db   $94,$9F,$8E,$8F     ; KS/AR   S1 ks2 ar20  S3 ks2 ar31  S2 ks2 ar14  S4 ks2 ar15
0C73: 12 02 02 02  db   $12,$02,$02,$02     ; AM/DR   S1 dr18  S3 dr2   S2 dr2   S4 dr2 
0C77: 00 00 00 00  db   $00,$00,$00,$00     ; SR      S1 sr0   S3 sr0   S2 sr0   S4 sr0 
0C7B: F3 F1 F3 F3  db   $F3,$F1,$F3,$F3     ; SL/RR   S1 sl15 rr3   S3 sl15 rr1   S2 sl15 rr3   S4 sl15 rr3 
0C7F: 04           db   $04                 ; FB 0 / ALG 4
0C80: F0           db   $F0                 ; key-on operator mask
0C81: 8F 00 AF 00 CF db   $8F,$00,$AF,$00,$CF; unused
0C86: 0E           db   $0E                 ; voice number

; voice 15: algorithm 4, feedback 3, key-on mask $F0   used by songs: $2B
0C87: 42 3A 41 34  db   $42,$3A,$41,$34     ; DT/MUL  S1 dt4 mul2   S3 dt3 mul10  S2 dt4 mul1   S4 dt3 mul4 
0C8B: 21 27 00 00  db   $21,$27,$00,$00     ; TL      S1 tl33   S3 tl39   S2 tl0    S4 tl0  
0C8F: 92 5E 0E 4F  db   $92,$5E,$0E,$4F     ; KS/AR   S1 ks2 ar18  S3 ks1 ar30  S2 ks0 ar14  S4 ks1 ar15
0C93: 0A 06 04 05  db   $0A,$06,$04,$05     ; AM/DR   S1 dr10  S3 dr6   S2 dr4   S4 dr5 
0C97: 03 03 00 1F  db   $03,$03,$00,$1F     ; SR      S1 sr3   S3 sr3   S2 sr0   S4 sr31
0C9B: B7 E9 F4 F5  db   $B7,$E9,$F4,$F5     ; SL/RR   S1 sl11 rr7   S3 sl14 rr9   S2 sl15 rr4   S4 sl15 rr5 
0C9F: 1C           db   $1C                 ; FB 3 / ALG 4
0CA0: F0           db   $F0                 ; key-on operator mask
0CA1: 20 B4 CB 40 50 db   $20,$B4,$CB,$40,$50; unused
0CA6: 0F           db   $0F                 ; voice number

; voice 16: algorithm 6, feedback 7, key-on mask $F0   used by songs: none
0CA7: 34 34 34 34  db   $34,$34,$34,$34     ; DT/MUL  S1 dt3 mul4   S3 dt3 mul4   S2 dt3 mul4   S4 dt3 mul4 
0CAB: 21 02 16 00  db   $21,$02,$16,$00     ; TL      S1 tl33   S3 tl2    S2 tl22   S4 tl0  
0CAF: 1F 12 11 11  db   $1F,$12,$11,$11     ; KS/AR   S1 ks0 ar31  S3 ks0 ar18  S2 ks0 ar17  S4 ks0 ar17
0CB3: 0A 0B 06 16  db   $0A,$0B,$06,$16     ; AM/DR   S1 dr10  S3 dr11  S2 dr6   S4 dr22
0CB7: 0F 00 00 00  db   $0F,$00,$00,$00     ; SR      S1 sr15  S3 sr0   S2 sr0   S4 sr0 
0CBB: A8 E6 06 F6  db   $A8,$E6,$06,$F6     ; SL/RR   S1 sl10 rr8   S3 sl14 rr6   S2 sl0  rr6   S4 sl15 rr6 
0CBF: 3E           db   $3E                 ; FB 7 / ALG 6
0CC0: F0           db   $F0                 ; key-on operator mask
0CC1: 00 C5 00 00 03 db   $00,$C5,$00,$00,$03; unused
0CC6: 10           db   $10                 ; voice number

; voice 17: algorithm 2, feedback 7, key-on mask $F0   used by songs: none
0CC7: 61 62 69 64  db   $61,$62,$69,$64     ; DT/MUL  S1 dt6 mul1   S3 dt6 mul2   S2 dt6 mul9   S4 dt6 mul4 
0CCB: 24 2A 2F 00  db   $24,$2A,$2F,$00     ; TL      S1 tl36   S3 tl42   S2 tl47   S4 tl0  
0CCF: DA 4E DD 54  db   $DA,$4E,$DD,$54     ; KS/AR   S1 ks3 ar26  S3 ks1 ar14  S2 ks3 ar29  S4 ks1 ar20
0CD3: 02 00 0C 06  db   $02,$00,$0C,$06     ; AM/DR   S1 dr2   S3 dr0   S2 dr12  S4 dr6 
0CD7: 00 00 0A 00  db   $00,$00,$0A,$00     ; SR      S1 sr0   S3 sr0   S2 sr10  S4 sr0 
0CDB: E1 E2 A6 F6  db   $E1,$E2,$A6,$F6     ; SL/RR   S1 sl14 rr1   S3 sl14 rr2   S2 sl10 rr6   S4 sl15 rr6 
0CDF: 3A           db   $3A                 ; FB 7 / ALG 2
0CE0: F0           db   $F0                 ; key-on operator mask
0CE1: 30 CB 40 16 AB db   $30,$CB,$40,$16,$AB; unused
0CE6: 11           db   $11                 ; voice number

; voice 18: algorithm 3, feedback 7, key-on mask $F0   used by songs: none
0CE7: 31 34 32 31  db   $31,$34,$32,$31     ; DT/MUL  S1 dt3 mul1   S3 dt3 mul4   S2 dt3 mul2   S4 dt3 mul1 
0CEB: 20 34 2A 00  db   $20,$34,$2A,$00     ; TL      S1 tl32   S3 tl52   S2 tl42   S4 tl0  
0CEF: 5F 5F 13 51  db   $5F,$5F,$13,$51     ; KS/AR   S1 ks1 ar31  S3 ks1 ar31  S2 ks0 ar19  S4 ks1 ar17
0CF3: 00 0F 0B 04  db   $00,$0F,$0B,$04     ; AM/DR   S1 dr0   S3 dr15  S2 dr11  S4 dr4 
0CF7: 00 00 00 00  db   $00,$00,$00,$00     ; SR      S1 sr0   S3 sr0   S2 sr0   S4 sr0 
0CFB: F0 F5 B7 F6  db   $F0,$F5,$B7,$F6     ; SL/RR   S1 sl15 rr0   S3 sl15 rr5   S2 sl11 rr7   S4 sl15 rr6 
0CFF: 3B           db   $3B                 ; FB 7 / ALG 3
0D00: F0           db   $F0                 ; key-on operator mask
0D01: CB 00 00 04 EF db   $CB,$00,$00,$04,$EF; unused
0D06: 12           db   $12                 ; voice number

; voice 19: algorithm 4, feedback 3, key-on mask $F0   used by songs: none
0D07: 6B 37 31 01  db   $6B,$37,$31,$01     ; DT/MUL  S1 dt6 mul11  S3 dt3 mul7   S2 dt3 mul1   S4 dt0 mul1 
0D0B: 17 0D 0B 00  db   $17,$0D,$0B,$00     ; TL      S1 tl23   S3 tl13   S2 tl11   S4 tl0  
0D0F: DF 5F DE DE  db   $DF,$5F,$DE,$DE     ; KS/AR   S1 ks3 ar31  S3 ks1 ar31  S2 ks3 ar30  S4 ks3 ar30
0D13: 0E 10 09 07  db   $0E,$10,$09,$07     ; AM/DR   S1 dr14  S3 dr16  S2 dr9   S4 dr7 
0D17: 00 05 07 04  db   $00,$05,$07,$04     ; SR      S1 sr0   S3 sr5   S2 sr7   S4 sr4 
0D1B: 0F 50 E6 E7  db   $0F,$50,$E6,$E7     ; SL/RR   S1 sl0  rr15  S3 sl5  rr0   S2 sl14 rr6   S4 sl14 rr7 
0D1F: 1C           db   $1C                 ; FB 3 / ALG 4
0D20: F0           db   $F0                 ; key-on operator mask
0D21: 1C 04 81 0C A1 db   $1C,$04,$81,$0C,$A1; unused
0D26: 13           db   $13                 ; voice number

; voice 20: algorithm 4, feedback 4, key-on mask $F0   used by songs: none
0D27: 69 35 31 31  db   $69,$35,$31,$31     ; DT/MUL  S1 dt6 mul9   S3 dt3 mul5   S2 dt3 mul1   S4 dt3 mul1 
0D2B: 14 37 00 00  db   $14,$37,$00,$00     ; TL      S1 tl20   S3 tl55   S2 tl0    S4 tl0  
0D2F: 5F 9E 9E 9E  db   $5F,$9E,$9E,$9E     ; KS/AR   S1 ks1 ar31  S3 ks2 ar30  S2 ks2 ar30  S4 ks2 ar30
0D33: 10 0C 05 05  db   $10,$0C,$05,$05     ; AM/DR   S1 dr16  S3 dr12  S2 dr5   S4 dr5 
0D37: 00 0B 0A 0A  db   $00,$0B,$0A,$0A     ; SR      S1 sr0   S3 sr11  S2 sr10  S4 sr10
0D3B: 4A 06 05 05  db   $4A,$06,$05,$05     ; SL/RR   S1 sl4  rr10  S3 sl0  rr6   S2 sl0  rr5   S4 sl0  rr5 
0D3F: 24           db   $24                 ; FB 4 / ALG 4
0D40: F0           db   $F0                 ; key-on operator mask
0D41: 01 6F FF 01 8F db   $01,$6F,$FF,$01,$8F; unused
0D46: 14           db   $14                 ; voice number

; voice 21: algorithm 4, feedback 7, key-on mask $F0   used by songs: none
0D47: 65 63 51 61  db   $65,$63,$51,$61     ; DT/MUL  S1 dt6 mul5   S3 dt6 mul3   S2 dt5 mul1   S4 dt6 mul1 
0D4B: 19 1B 0C 00  db   $19,$1B,$0C,$00     ; TL      S1 tl25   S3 tl27   S2 tl12   S4 tl0  
0D4F: 59 59 59 59  db   $59,$59,$59,$59     ; KS/AR   S1 ks1 ar25  S3 ks1 ar25  S2 ks1 ar25  S4 ks1 ar25
0D53: 17 14 0E 0E  db   $17,$14,$0E,$0E     ; AM/DR   S1 dr23  S3 dr20  S2 dr14  S4 dr14
0D57: 0A 0B 0B 0C  db   $0A,$0B,$0B,$0C     ; SR      S1 sr10  S3 sr11  S2 sr11  S4 sr12
0D5B: 18 18 08 08  db   $18,$18,$08,$08     ; SL/RR   S1 sl1  rr8   S3 sl1  rr8   S2 sl0  rr8   S4 sl0  rr8 
0D5F: 3C           db   $3C                 ; FB 7 / ALG 4
0D60: F0           db   $F0                 ; key-on operator mask
0D61: 1E 22 FA 70 42 db   $1E,$22,$FA,$70,$42; unused
0D66: 15           db   $15                 ; voice number

; voice 22: algorithm 0, feedback 7, key-on mask $F0   used by songs: none
0D67: 63 61 64 61  db   $63,$61,$64,$61     ; DT/MUL  S1 dt6 mul3   S3 dt6 mul1   S2 dt6 mul4   S4 dt6 mul1 
0D6B: 18 17 18 00  db   $18,$17,$18,$00     ; TL      S1 tl24   S3 tl23   S2 tl24   S4 tl0  
0D6F: DA DC DD DF  db   $DA,$DC,$DD,$DF     ; KS/AR   S1 ks3 ar26  S3 ks3 ar28  S2 ks3 ar29  S4 ks3 ar31
0D73: 08 04 05 0A  db   $08,$04,$05,$0A     ; AM/DR   S1 dr8   S3 dr4   S2 dr5   S4 dr10
0D77: 05 02 04 03  db   $05,$02,$04,$03     ; SR      S1 sr5   S3 sr2   S2 sr4   S4 sr3 
0D7B: D7 C6 E4 E5  db   $D7,$C6,$E4,$E5     ; SL/RR   S1 sl13 rr7   S3 sl12 rr6   S2 sl14 rr4   S4 sl14 rr5 
0D7F: 38           db   $38                 ; FB 7 / ALG 0
0D80: F0           db   $F0                 ; key-on operator mask
0D81: AF 00 CF 00 00 db   $AF,$00,$CF,$00,$00; unused
0D86: 16           db   $16                 ; voice number

; voice 23: algorithm 2, feedback 0, key-on mask $F0   used by songs: none
0D87: 67 51 69 61  db   $67,$51,$69,$61     ; DT/MUL  S1 dt6 mul7   S3 dt5 mul1   S2 dt6 mul9   S4 dt6 mul1 
0D8B: 16 17 3F 00  db   $16,$17,$3F,$00     ; TL      S1 tl22   S3 tl23   S2 tl63   S4 tl0  
0D8F: 9F 9F 9F 9F  db   $9F,$9F,$9F,$9F     ; KS/AR   S1 ks2 ar31  S3 ks2 ar31  S2 ks2 ar31  S4 ks2 ar31
0D93: 06 0C 06 0C  db   $06,$0C,$06,$0C     ; AM/DR   S1 dr6   S3 dr12  S2 dr6   S4 dr12
0D97: 06 06 06 06  db   $06,$06,$06,$06     ; SR      S1 sr6   S3 sr6   S2 sr6   S4 sr6 
0D9B: F1 F1 F1 F5  db   $F1,$F1,$F1,$F5     ; SL/RR   S1 sl15 rr1   S3 sl15 rr1   S2 sl15 rr1   S4 sl15 rr5 
0D9F: 02           db   $02                 ; FB 0 / ALG 2
0DA0: F0           db   $F0                 ; key-on operator mask
0DA1: 42 81 70 61 E0 db   $42,$81,$70,$61,$E0; unused
0DA6: 17           db   $17                 ; voice number

; voice 24: algorithm 3, feedback 7, key-on mask $F0   used by songs: none
0DA7: 6C 60 69 61  db   $6C,$60,$69,$61     ; DT/MUL  S1 dt6 mul12  S3 dt6 mul0   S2 dt6 mul9   S4 dt6 mul1 
0DAB: 22 23 2B 00  db   $22,$23,$2B,$00     ; TL      S1 tl34   S3 tl35   S2 tl43   S4 tl0  
0DAF: DF 1F 1F DF  db   $DF,$1F,$1F,$DF     ; KS/AR   S1 ks3 ar31  S3 ks0 ar31  S2 ks0 ar31  S4 ks3 ar31
0DB3: 04 04 05 01  db   $04,$04,$05,$01     ; AM/DR   S1 dr4   S3 dr4   S2 dr5   S4 dr1 
0DB7: 04 04 04 02  db   $04,$04,$04,$02     ; SR      S1 sr4   S3 sr4   S2 sr4   S4 sr2 
0DBB: 04 E4 F4 54  db   $04,$E4,$F4,$54     ; SL/RR   S1 sl0  rr4   S3 sl14 rr4   S2 sl15 rr4   S4 sl5  rr4 
0DBF: 3B           db   $3B                 ; FB 7 / ALG 3
0DC0: F0           db   $F0                 ; key-on operator mask
0DC1: 00 09 F1 CF 03 db   $00,$09,$F1,$CF,$03; unused
0DC6: 18           db   $18                 ; voice number

; voice 25: algorithm 2, feedback 7, key-on mask $F0   used by songs: none
0DC7: 3C 31 4F 23  db   $3C,$31,$4F,$23     ; DT/MUL  S1 dt3 mul12  S3 dt3 mul1   S2 dt4 mul15  S4 dt2 mul3 
0DCB: 25 1B 39 00  db   $25,$1B,$39,$00     ; TL      S1 tl37   S3 tl27   S2 tl57   S4 tl0  
0DCF: 1F 1F DF 9F  db   $1F,$1F,$DF,$9F     ; KS/AR   S1 ks0 ar31  S3 ks0 ar31  S2 ks3 ar31  S4 ks2 ar31
0DD3: 0C 0C 02 05  db   $0C,$0C,$02,$05     ; AM/DR   S1 dr12  S3 dr12  S2 dr2   S4 dr5 
0DD7: 04 04 04 07  db   $04,$04,$04,$07     ; SR      S1 sr4   S3 sr4   S2 sr4   S4 sr7 
0DDB: E6 F2 02 D7  db   $E6,$F2,$02,$D7     ; SL/RR   S1 sl14 rr6   S3 sl15 rr2   S2 sl0  rr2   S4 sl13 rr7 
0DDF: 3A           db   $3A                 ; FB 7 / ALG 2
0DE0: F0           db   $F0                 ; key-on operator mask
0DE1: 01 90 8F F8 AF db   $01,$90,$8F,$F8,$AF; unused
0DE6: 19           db   $19                 ; voice number

; voice 26: algorithm 2, feedback 7, key-on mask $C0   used by songs: none
0DE7: 3C 31 4F 21  db   $3C,$31,$4F,$21     ; DT/MUL  S1 dt3 mul12  S3 dt3 mul1   S2 dt4 mul15  S4 dt2 mul1 
0DEB: 25 09 39 00  db   $25,$09,$39,$00     ; TL      S1 tl37   S3 tl9    S2 tl57   S4 tl0  
0DEF: 1F 1F DF 9F  db   $1F,$1F,$DF,$9F     ; KS/AR   S1 ks0 ar31  S3 ks0 ar31  S2 ks3 ar31  S4 ks2 ar31
0DF3: 0C 0C 02 05  db   $0C,$0C,$02,$05     ; AM/DR   S1 dr12  S3 dr12  S2 dr2   S4 dr5 
0DF7: 04 00 04 07  db   $04,$00,$04,$07     ; SR      S1 sr4   S3 sr0   S2 sr4   S4 sr7 
0DFB: E6 F7 02 D5  db   $E6,$F7,$02,$D5     ; SL/RR   S1 sl14 rr6   S3 sl15 rr7   S2 sl0  rr2   S4 sl13 rr5 
0DFF: 3A           db   $3A                 ; FB 7 / ALG 2
0E00: C0           db   $C0                 ; key-on operator mask
0E01: 00 21 7D 90 41 db   $00,$21,$7D,$90,$41; unused
0E06: 1A           db   $1A                 ; voice number

; voice 27: algorithm 1, feedback 7, key-on mask $F0   used by songs: none
0E07: 32 32 31 31  db   $32,$32,$31,$31     ; DT/MUL  S1 dt3 mul2   S3 dt3 mul2   S2 dt3 mul1   S4 dt3 mul1 
0E0B: 0B 1E 18 01  db   $0B,$1E,$18,$01     ; TL      S1 tl11   S3 tl30   S2 tl24   S4 tl1  
0E0F: 5F 1F 5F 9F  db   $5F,$1F,$5F,$9F     ; KS/AR   S1 ks1 ar31  S3 ks0 ar31  S2 ks1 ar31  S4 ks2 ar31
0E13: 0C 06 0D 0C  db   $0C,$06,$0D,$0C     ; AM/DR   S1 dr12  S3 dr6   S2 dr13  S4 dr12
0E17: 00 05 06 07  db   $00,$05,$06,$07     ; SR      S1 sr0   S3 sr5   S2 sr6   S4 sr7 
0E1B: 04 E5 E5 E4  db   $04,$E5,$E5,$E4     ; SL/RR   S1 sl0  rr4   S3 sl14 rr5   S2 sl14 rr5   S4 sl14 rr4 
0E1F: 39           db   $39                 ; FB 7 / ALG 1
0E20: F0           db   $F0                 ; key-on operator mask
0E21: A6 E8 C5 E8 00 db   $A6,$E8,$C5,$E8,$00; unused
0E26: 1B           db   $1B                 ; voice number

; voice 28: algorithm 4, feedback 7, key-on mask $F0   used by songs: none
0E27: 61 6B 61 61  db   $61,$6B,$61,$61     ; DT/MUL  S1 dt6 mul1   S3 dt6 mul11  S2 dt6 mul1   S4 dt6 mul1 
0E2B: 10 1A 00 07  db   $10,$1A,$00,$07     ; TL      S1 tl16   S3 tl26   S2 tl0    S4 tl7  
0E2F: 10 1F 12 1F  db   $10,$1F,$12,$1F     ; KS/AR   S1 ks0 ar16  S3 ks0 ar31  S2 ks0 ar18  S4 ks0 ar31
0E33: 06 0F 03 0F  db   $06,$0F,$03,$0F     ; AM/DR   S1 dr6   S3 dr15  S2 dr3   S4 dr15
0E37: 01 06 06 04  db   $01,$06,$06,$04     ; SR      S1 sr1   S3 sr6   S2 sr6   S4 sr4 
0E3B: F3 02 FC 02  db   $F3,$02,$FC,$02     ; SL/RR   S1 sl15 rr3   S3 sl0  rr2   S2 sl15 rr12  S4 sl0  rr2 
0E3F: 3C           db   $3C                 ; FB 7 / ALG 4
0E40: F0           db   $F0                 ; key-on operator mask
0E41: 42 38 90 65 01 db   $42,$38,$90,$65,$01; unused
0E46: 1C           db   $1C                 ; voice number

; voice 29: algorithm 0, feedback 7, key-on mask $F0   used by songs: none
0E47: 65 40 35 31  db   $65,$40,$35,$31     ; DT/MUL  S1 dt6 mul5   S3 dt4 mul0   S2 dt3 mul5   S4 dt3 mul1 
0E4B: 1E 13 29 00  db   $1E,$13,$29,$00     ; TL      S1 tl30   S3 tl19   S2 tl41   S4 tl0  
0E4F: 14 10 14 0E  db   $14,$10,$14,$0E     ; KS/AR   S1 ks0 ar20  S3 ks0 ar16  S2 ks0 ar20  S4 ks0 ar14
0E53: 05 02 08 08  db   $05,$02,$08,$08     ; AM/DR   S1 dr5   S3 dr2   S2 dr8   S4 dr8 
0E57: 00 00 00 00  db   $00,$00,$00,$00     ; SR      S1 sr0   S3 sr0   S2 sr0   S4 sr0 
0E5B: 69 F9 F9 E9  db   $69,$F9,$F9,$E9     ; SL/RR   S1 sl6  rr9   S3 sl15 rr9   S2 sl15 rr9   S4 sl14 rr9 
0E5F: 38           db   $38                 ; FB 7 / ALG 0
0E60: F0           db   $F0                 ; key-on operator mask
0E61: 1C 00 04 E5 E7 db   $1C,$00,$04,$E5,$E7; unused
0E66: 1D           db   $1D                 ; voice number

; voice 30: algorithm 4, feedback 0, key-on mask $F0   used by songs: none
0E67: 01 32 31 61  db   $01,$32,$31,$61     ; DT/MUL  S1 dt0 mul1   S3 dt3 mul2   S2 dt3 mul1   S4 dt6 mul1 
0E6B: 19 12 00 07  db   $19,$12,$00,$07     ; TL      S1 tl25   S3 tl18   S2 tl0    S4 tl7  
0E6F: 56 54 99 99  db   $56,$54,$99,$99     ; KS/AR   S1 ks1 ar22  S3 ks1 ar20  S2 ks2 ar25  S4 ks2 ar25
0E73: 05 07 0C 0C  db   $05,$07,$0C,$0C     ; AM/DR   S1 dr5   S3 dr7   S2 dr12  S4 dr12
0E77: 06 06 06 06  db   $06,$06,$06,$06     ; SR      S1 sr6   S3 sr6   S2 sr6   S4 sr6 
0E7B: 94 94 E5 95  db   $94,$94,$E5,$95     ; SL/RR   S1 sl9  rr4   S3 sl9  rr4   S2 sl14 rr5   S4 sl9  rr5 
0E7F: 04           db   $04                 ; FB 0 / ALG 4
0E80: F0           db   $F0                 ; key-on operator mask
0E81: 45 9E 70 8F 00 db   $45,$9E,$70,$8F,$00; unused
0E86: 1E           db   $1E                 ; voice number

; voice 31: algorithm 4, feedback 2, key-on mask $F0   used by songs: none
0E87: 41 3A 51 41  db   $41,$3A,$51,$41     ; DT/MUL  S1 dt4 mul1   S3 dt3 mul10  S2 dt5 mul1   S4 dt4 mul1 
0E8B: 0B 43 00 00  db   $0B,$43,$00,$00     ; TL      S1 tl11   S3 tl67   S2 tl0    S4 tl0  
0E8F: 9F DA 98 D8  db   $9F,$DA,$98,$D8     ; KS/AR   S1 ks2 ar31  S3 ks3 ar26  S2 ks2 ar24  S4 ks3 ar24
0E93: 1A 07 08 05  db   $1A,$07,$08,$05     ; AM/DR   S1 dr26  S3 dr7   S2 dr8   S4 dr5 
0E97: 00 03 03 05  db   $00,$03,$03,$05     ; SR      S1 sr0   S3 sr3   S2 sr3   S4 sr5 
0E9B: 67 A6 D7 D7  db   $67,$A6,$D7,$D7     ; SL/RR   S1 sl6  rr7   S3 sl10 rr6   S2 sl13 rr7   S4 sl13 rr7 
0E9F: 14           db   $14                 ; FB 2 / ALG 4
0EA0: F0           db   $F0                 ; key-on operator mask
0EA1: E7 01 22 1B 70 db   $E7,$01,$22,$1B,$70; unused
0EA6: 1F           db   $1F                 ; voice number

;================================================================================
; SFX DATA (SSG byte-code, see SFX FORMAT)
;================================================================================

SFX01_STOPPER:
; command $01, slot $4620: stopper: silences slot $4620 (mortar slot)
0EA7: 1C           db   $1C                 ; END

SFX02_MORTAR:
; command $02, slot $4620: mortar launcher
0EA8: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
0EAA: E1 DF 04     db   $E1,$DF,$04         ; NOISE   1          on:C   slide +4/8 every 4 ticks
0EAD: 23 57 70     db   $23,$57,$70         ; TONE_A   855      sweep +112/16 per tick  ; 110 Hz
0EB0: 43 C0 70     db   $43,$C0,$70         ; TONE_B   960      sweep +112/16 per tick  ; 98 Hz
0EB3: 62 CF 70     db   $62,$CF,$70         ; TONE_C   719      sweep +112/16 per tick  ; 130 Hz
0EB6: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
0EB8: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
0EBA: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
0EBC: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
0EBE: E3 DF 03     db   $E3,$DF,$03         ; NOISE   3          on:C   slide +3/8 every 4 ticks
0EC1: 21 A5 70     db   $21,$A5,$70         ; TONE_A   421      sweep +112/16 per tick  ; 223 Hz
0EC4: 41 E0 70     db   $41,$E0,$70         ; TONE_B   480      sweep +112/16 per tick  ; 195 Hz
0EC7: 65 9E 70     db   $65,$9E,$70         ; TONE_C  1438      sweep +112/16 per tick  ; 65 Hz
0ECA: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
0ECC: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
0ECE: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
0ED0: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
0ED2: E6 CF 00     db   $E6,$CF,$00         ; NOISE   6          on:BC  slide +0/8 every 4 ticks
0ED5: 22 38 70     db   $22,$38,$70         ; TONE_A   568      sweep +112/16 per tick  ; 165 Hz
0ED8: 42 81 70     db   $42,$81,$70         ; TONE_B   641      sweep +112/16 per tick  ; 146 Hz
0EDB: 65 9E 70     db   $65,$9E,$70         ; TONE_C  1438      sweep +112/16 per tick  ; 65 Hz
0EDE: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
0EE0: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
0EE2: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
0EE4: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
0EE6: E8 CF 00     db   $E8,$CF,$00         ; NOISE   8          on:BC  slide +0/8 every 4 ticks
0EE9: 22 1B 70     db   $22,$1B,$70         ; TONE_A   539      sweep +112/16 per tick  ; 174 Hz
0EEC: 42 38 70     db   $42,$38,$70         ; TONE_B   568      sweep +112/16 per tick  ; 165 Hz
0EEF: 65 01 70     db   $65,$01,$70         ; TONE_C  1281      sweep +112/16 per tick  ; 73 Hz
0EF2: 8F FC        db   $8F,$FC             ; VOL_A   15         slide -4/16 every 4 ticks
0EF4: AF F6        db   $AF,$F6             ; VOL_B   15         slide -10/16 every 4 ticks
0EF6: CF F2        db   $CF,$F2             ; VOL_C   15         slide -14/16 every 4 ticks
0EF8: 00 25        db   $00,$25             ; WAIT    37          ; 155 ms
0EFA: E8 CF 00     db   $E8,$CF,$00         ; NOISE   8          on:BC  slide +0/8 every 4 ticks
0EFD: 22 1B 70     db   $22,$1B,$70         ; TONE_A   539      sweep +112/16 per tick  ; 174 Hz
0F00: 42 38 70     db   $42,$38,$70         ; TONE_B   568      sweep +112/16 per tick  ; 165 Hz
0F03: 65 01 70     db   $65,$01,$70         ; TONE_C  1281      sweep +112/16 per tick  ; 73 Hz
0F06: 8D F8        db   $8D,$F8             ; VOL_A   13         slide -8/16 every 4 ticks
0F08: AA F9        db   $AA,$F9             ; VOL_B   10         slide -7/16 every 4 ticks
0F0A: C8 F9        db   $C8,$F9             ; VOL_C   8          slide -7/16 every 4 ticks
0F0C: 00 28        db   $00,$28             ; WAIT    40          ; 168 ms
0F0E: EB C7 00     db   $EB,$C7,$00         ; NOISE   11         on:ABC slide +0/8 every 4 ticks
0F11: 22 1B 70     db   $22,$1B,$70         ; TONE_A   539      sweep +112/16 per tick  ; 174 Hz
0F14: 42 38 70     db   $42,$38,$70         ; TONE_B   568      sweep +112/16 per tick  ; 165 Hz
0F17: 65 01 70     db   $65,$01,$70         ; TONE_C  1281      sweep +112/16 per tick  ; 73 Hz
0F1A: 88 F8        db   $88,$F8             ; VOL_A   8          slide -8/16 every 4 ticks
0F1C: A6 FA        db   $A6,$FA             ; VOL_B   6          slide -6/16 every 4 ticks
0F1E: C4 FC        db   $C4,$FC             ; VOL_C   4          slide -4/16 every 4 ticks
0F20: 1C           db   $1C                 ; END

SFX03_BLEEP:
; command $03, slot $4520: short blip / intro notice text bleep
0F21: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
0F23: FE C7 F7     db   $FE,$C7,$F7         ; NOISE   30         on:ABC slide -9/8 every 4 ticks
0F26: 23 57 EB     db   $23,$57,$EB         ; TONE_A   855      sweep -21/16 per tick  ; 110 Hz
0F29: 40 D6 EB     db   $40,$D6,$EB         ; TONE_B   214      sweep -21/16 per tick  ; 438 Hz
0F2C: 60 A0 EB     db   $60,$A0,$EB         ; TONE_C   160      sweep -21/16 per tick  ; 586 Hz
0F2F: 8F E0        db   $8F,$E0             ; VOL_A   15         slide -32/16 every 4 ticks
0F31: AF E0        db   $AF,$E0             ; VOL_B   15         slide -32/16 every 4 ticks
0F33: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
0F35: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
0F37: F4 C7 F8     db   $F4,$C7,$F8         ; NOISE   20         on:ABC slide -8/8 every 4 ticks
0F3A: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
0F3D: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
0F40: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
0F43: 8B E0        db   $8B,$E0             ; VOL_A   11         slide -32/16 every 4 ticks
0F45: AB E0        db   $AB,$E0             ; VOL_B   11         slide -32/16 every 4 ticks
0F47: CF C0        db   $CF,$C0             ; VOL_C   15         slide -64/16 every 4 ticks
0F49: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
0F4B: EB C7 FC     db   $EB,$C7,$FC         ; NOISE   11         on:ABC slide -4/8 every 4 ticks
0F4E: 87 D0        db   $87,$D0             ; VOL_A   7          slide -48/16 every 4 ticks
0F50: A7 D0        db   $A7,$D0             ; VOL_B   7          slide -48/16 every 4 ticks
0F52: C7 D0        db   $C7,$D0             ; VOL_C   7          slide -48/16 every 4 ticks
0F54: 1C           db   $1C                 ; END

SFX04_BULLET:
; command $04, slot $4600: fire gun
0F55: 04           db   $04                 ; LOOP_START
0F56: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
0F58: F8 E7 EC     db   $F8,$E7,$EC         ; NOISE   24         on:AB  slide -20/8 every 4 ticks
0F5B: 21 7D 90     db   $21,$7D,$90         ; TONE_A   381      sweep -112/16 per tick  ; 246 Hz
0F5E: 40 BE 90     db   $40,$BE,$90         ; TONE_B   190      sweep -112/16 per tick  ; 493 Hz
0F61: 63 C0 90     db   $63,$C0,$90         ; TONE_C   960      sweep -112/16 per tick  ; 98 Hz
0F64: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
0F66: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
0F68: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
0F6A: 08 03        db   $08,$03             ; LOOP    3
0F6C: 00 07        db   $00,$07             ; WAIT    7           ; 29 ms
0F6E: F3 E7 FC     db   $F3,$E7,$FC         ; NOISE   19         on:AB  slide -4/8 every 4 ticks
0F71: 21 7D 90     db   $21,$7D,$90         ; TONE_A   381      sweep -112/16 per tick  ; 246 Hz
0F74: 40 BE 90     db   $40,$BE,$90         ; TONE_B   190      sweep -112/16 per tick  ; 493 Hz
0F77: 63 C0 90     db   $63,$C0,$90         ; TONE_C   960      sweep -112/16 per tick  ; 98 Hz
0F7A: 8F C0        db   $8F,$C0             ; VOL_A   15         slide -64/16 every 4 ticks
0F7C: AF C0        db   $AF,$C0             ; VOL_B   15         slide -64/16 every 4 ticks
0F7E: CF C0        db   $CF,$C0             ; VOL_C   15         slide -64/16 every 4 ticks
0F80: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
0F82: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
0F85: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
0F88: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
0F8B: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
0F8E: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
0F90: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
0F92: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
0F94: 04           db   $04                 ; LOOP_START
0F95: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
0F97: E5 E7 28     db   $E5,$E7,$28         ; NOISE   5          on:AB  slide +40/8 every 4 ticks
0F9A: 21 7D 70     db   $21,$7D,$70         ; TONE_A   381      sweep +112/16 per tick  ; 246 Hz
0F9D: 42 FA 70     db   $42,$FA,$70         ; TONE_B   762      sweep +112/16 per tick  ; 123 Hz
0FA0: 63 57 30     db   $63,$57,$30         ; TONE_C   855      sweep +48/16 per tick  ; 110 Hz
0FA3: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
0FA5: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
0FA7: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
0FA9: 08 04        db   $08,$04             ; LOOP    4
0FAB: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
0FAD: F8 E7 FE     db   $F8,$E7,$FE         ; NOISE   24         on:AB  slide -2/8 every 4 ticks
0FB0: 21 A5 70     db   $21,$A5,$70         ; TONE_A   421      sweep +112/16 per tick  ; 223 Hz
0FB3: 43 57 70     db   $43,$57,$70         ; TONE_B   855      sweep +112/16 per tick  ; 110 Hz
0FB6: 63 C0 30     db   $63,$C0,$30         ; TONE_C   960      sweep +48/16 per tick  ; 98 Hz
0FB9: 8E F8        db   $8E,$F8             ; VOL_A   14         slide -8/16 every 4 ticks
0FBB: AE F8        db   $AE,$F8             ; VOL_B   14         slide -8/16 every 4 ticks
0FBD: CE F8        db   $CE,$F8             ; VOL_C   14         slide -8/16 every 4 ticks
0FBF: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
0FC1: F3 E7 FF     db   $F3,$E7,$FF         ; NOISE   19         on:AB  slide -1/8 every 4 ticks
0FC4: 21 E0 70     db   $21,$E0,$70         ; TONE_A   480      sweep +112/16 per tick  ; 195 Hz
0FC7: 43 C0 70     db   $43,$C0,$70         ; TONE_B   960      sweep +112/16 per tick  ; 98 Hz
0FCA: 64 35 30     db   $64,$35,$30         ; TONE_C  1077      sweep +48/16 per tick  ; 87 Hz
0FCD: 8C FC        db   $8C,$FC             ; VOL_A   12         slide -4/16 every 4 ticks
0FCF: AC FC        db   $AC,$FC             ; VOL_B   12         slide -4/16 every 4 ticks
0FD1: CC FC        db   $CC,$FC             ; VOL_C   12         slide -4/16 every 4 ticks
0FD3: 00 25        db   $00,$25             ; WAIT    37          ; 155 ms
0FD5: EE F7 00     db   $EE,$F7,$00         ; NOISE   14         on:A   slide +0/8 every 4 ticks
0FD8: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
0FDB: 44 35 70     db   $44,$35,$70         ; TONE_B  1077      sweep +112/16 per tick  ; 87 Hz
0FDE: 64 75 30     db   $64,$75,$30         ; TONE_C  1141      sweep +48/16 per tick  ; 82 Hz
0FE1: 8A F9        db   $8A,$F9             ; VOL_A   10         slide -7/16 every 4 ticks
0FE3: AA F9        db   $AA,$F9             ; VOL_B   10         slide -7/16 every 4 ticks
0FE5: CA F9        db   $CA,$F9             ; VOL_C   10         slide -7/16 every 4 ticks
0FE7: 00 25        db   $00,$25             ; WAIT    37          ; 155 ms
0FE9: EA F7 00     db   $EA,$F7,$00         ; NOISE   10         on:A   slide +0/8 every 4 ticks
0FEC: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
0FEF: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
0FF2: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
0FF5: 86 F8        db   $86,$F8             ; VOL_A   6          slide -8/16 every 4 ticks
0FF7: A6 F8        db   $A6,$F8             ; VOL_B   6          slide -8/16 every 4 ticks
0FF9: C6 F8        db   $C6,$F8             ; VOL_C   6          slide -8/16 every 4 ticks
0FFB: 1C           db   $1C                 ; END

SFX05_BULLET_HIT:
; command $05, slot $4500: bullet hits object
0FFC: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
0FFE: E1 E7 25     db   $E1,$E7,$25         ; NOISE   1          on:AB  slide +37/8 every 4 ticks
1001: 20 5F CB     db   $20,$5F,$CB         ; TONE_A    95      sweep -53/16 per tick  ; 987 Hz
1004: 40 5A AB     db   $40,$5A,$AB         ; TONE_B    90      sweep -85/16 per tick  ; 1042 Hz
1007: 60 16 90     db   $60,$16,$90         ; TONE_C    22      sweep -112/16 per tick  ; 4261 Hz
100A: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
100C: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
100E: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1010: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1012: E5 E7 35     db   $E5,$E7,$35         ; NOISE   5          on:AB  slide +53/8 every 4 ticks
1015: 20 B4 CB     db   $20,$B4,$CB         ; TONE_A   180      sweep -53/16 per tick  ; 521 Hz
1018: 40 50 AB     db   $40,$50,$AB         ; TONE_B    80      sweep -85/16 per tick  ; 1172 Hz
101B: 60 2D 90     db   $60,$2D,$90         ; TONE_C    45      sweep -112/16 per tick  ; 2083 Hz
101E: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1020: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1022: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1024: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1026: E5 E7 45     db   $E5,$E7,$45         ; NOISE   5          on:AB  slide +69/8 every 4 ticks
1029: 20 50 CB     db   $20,$50,$CB         ; TONE_A    80      sweep -53/16 per tick  ; 1172 Hz
102C: 40 24 AB     db   $40,$24,$AB         ; TONE_B    36      sweep -85/16 per tick  ; 2604 Hz
102F: 60 11 90     db   $60,$11,$90         ; TONE_C    17      sweep -112/16 per tick  ; 5515 Hz
1032: 89 00        db   $89,$00             ; VOL_A   9          slide +0/16 every 4 ticks
1034: A5 00        db   $A5,$00             ; VOL_B   5          slide +0/16 every 4 ticks
1036: C5 00        db   $C5,$00             ; VOL_C   5          slide +0/16 every 4 ticks
1038: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
103A: E1 E7 0A     db   $E1,$E7,$0A         ; NOISE   1          on:AB  slide +10/8 every 4 ticks
103D: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1040: 20 5A CB     db   $20,$5A,$CB         ; TONE_A    90      sweep -53/16 per tick  ; 1042 Hz
1043: 40 1A AB     db   $40,$1A,$AB         ; TONE_B    26      sweep -85/16 per tick  ; 3606 Hz
1046: 60 14 90     db   $60,$14,$90         ; TONE_C    20      sweep -112/16 per tick  ; 4688 Hz
1049: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
104B: A7 00        db   $A7,$00             ; VOL_B   7          slide +0/16 every 4 ticks
104D: C7 00        db   $C7,$00             ; VOL_C   7          slide +0/16 every 4 ticks
104F: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1051: E5 F7 0D     db   $E5,$F7,$0D         ; NOISE   5          on:A   slide +13/8 every 4 ticks
1054: 20 30 CB     db   $20,$30,$CB         ; TONE_A    48      sweep -53/16 per tick  ; 1953 Hz
1057: 40 16 AB     db   $40,$16,$AB         ; TONE_B    22      sweep -85/16 per tick  ; 4261 Hz
105A: 60 07 90     db   $60,$07,$90         ; TONE_C     7      sweep -112/16 per tick  ; 13393 Hz
105D: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
105F: A9 00        db   $A9,$00             ; VOL_B   9          slide +0/16 every 4 ticks
1061: C9 00        db   $C9,$00             ; VOL_C   9          slide +0/16 every 4 ticks
1063: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1065: EA F7 0A     db   $EA,$F7,$0A         ; NOISE   10         on:A   slide +10/8 every 4 ticks
1068: 20 35 CB     db   $20,$35,$CB         ; TONE_A    53      sweep -53/16 per tick  ; 1769 Hz
106B: 40 1A AB     db   $40,$1A,$AB         ; TONE_B    26      sweep -85/16 per tick  ; 3606 Hz
106E: 60 14 90     db   $60,$14,$90         ; TONE_C    20      sweep -112/16 per tick  ; 4688 Hz
1071: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
1073: AB 00        db   $AB,$00             ; VOL_B   11         slide +0/16 every 4 ticks
1075: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
1077: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1079: EF F7 0E     db   $EF,$F7,$0E         ; NOISE   15         on:A   slide +14/8 every 4 ticks
107C: 20 30 CB     db   $20,$30,$CB         ; TONE_A    48      sweep -53/16 per tick  ; 1953 Hz
107F: 40 16 AB     db   $40,$16,$AB         ; TONE_B    22      sweep -85/16 per tick  ; 4261 Hz
1082: 60 07 90     db   $60,$07,$90         ; TONE_C     7      sweep -112/16 per tick  ; 13393 Hz
1085: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1087: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1089: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
108B: 1C           db   $1C                 ; END

SFX06_GRENADE:
; command $06, slot $4500: launch grenade (firework-like)
108C: 00 22        db   $00,$22             ; WAIT    34          ; 143 ms
108E: 20 1E 04     db   $20,$1E,$04         ; TONE_A    30      sweep +4/16 per tick  ; 3125 Hz
1091: 40 2B FC     db   $40,$2B,$FC         ; TONE_B    43      sweep -4/16 per tick  ; 2180 Hz
1094: 60 1C 04     db   $60,$1C,$04         ; TONE_C    28      sweep +4/16 per tick  ; 3348 Hz
1097: 81 0C        db   $81,$0C             ; VOL_A   1          slide +12/16 every 4 ticks
1099: A1 06        db   $A1,$06             ; VOL_B   1          slide +6/16 every 4 ticks
109B: C1 04        db   $C1,$04             ; VOL_C   1          slide +4/16 every 4 ticks
109D: 00 24        db   $00,$24             ; WAIT    36          ; 151 ms
109F: 20 24 02     db   $20,$24,$02         ; TONE_A    36      sweep +2/16 per tick  ; 2604 Hz
10A2: 40 27 FE     db   $40,$27,$FE         ; TONE_B    39      sweep -2/16 per tick  ; 2404 Hz
10A5: 60 28 02     db   $60,$28,$02         ; TONE_C    40      sweep +2/16 per tick  ; 2344 Hz
10A8: 88 0C        db   $88,$0C             ; VOL_A   8          slide +12/16 every 4 ticks
10AA: A5 0C        db   $A5,$0C             ; VOL_B   5          slide +12/16 every 4 ticks
10AC: C4 0A        db   $C4,$0A             ; VOL_C   4          slide +10/16 every 4 ticks
10AE: 00 35        db   $00,$35             ; WAIT    53          ; 222 ms
10B0: 2F FF 01     db   $2F,$FF,$01         ; TONE_A  (keep)     sweep +1/16 per tick
10B3: 4F FF 01     db   $4F,$FF,$01         ; TONE_B  (keep)     sweep +1/16 per tick
10B6: 6F FF 01     db   $6F,$FF,$01         ; TONE_C  (keep)     sweep +1/16 per tick
10B9: 8F FA        db   $8F,$FA             ; VOL_A   15         slide -6/16 every 4 ticks
10BB: AC FA        db   $AC,$FA             ; VOL_B   12         slide -6/16 every 4 ticks
10BD: CA FA        db   $CA,$FA             ; VOL_C   10         slide -6/16 every 4 ticks
10BF: 00 35        db   $00,$35             ; WAIT    53          ; 222 ms
10C1: 2F FF 01     db   $2F,$FF,$01         ; TONE_A  (keep)     sweep +1/16 per tick
10C4: 4F FF 01     db   $4F,$FF,$01         ; TONE_B  (keep)     sweep +1/16 per tick
10C7: 6F FF 01     db   $6F,$FF,$01         ; TONE_C  (keep)     sweep +1/16 per tick
10CA: 89 F7        db   $89,$F7             ; VOL_A   9          slide -9/16 every 4 ticks
10CC: A6 FA        db   $A6,$FA             ; VOL_B   6          slide -6/16 every 4 ticks
10CE: C4 FD        db   $C4,$FD             ; VOL_C   4          slide -3/16 every 4 ticks
10D0: 1C           db   $1C                 ; END

SFX07_EXPLODE:
; command $07, slot $4520: explosion
10D1: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
10D3: FC DF 1E     db   $FC,$DF,$1E         ; NOISE   28         on:C   slide +30/8 every 4 ticks
10D6: 22 FA 70     db   $22,$FA,$70         ; TONE_A   762      sweep +112/16 per tick  ; 123 Hz
10D9: 42 81 70     db   $42,$81,$70         ; TONE_B   641      sweep +112/16 per tick  ; 146 Hz
10DC: 61 E0 70     db   $61,$E0,$70         ; TONE_C   480      sweep +112/16 per tick  ; 195 Hz
10DF: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
10E1: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
10E3: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
10E5: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
10E7: ED CF 05     db   $ED,$CF,$05         ; NOISE   13         on:BC  slide +5/8 every 4 ticks
10EA: 23 57 70     db   $23,$57,$70         ; TONE_A   855      sweep +112/16 per tick  ; 110 Hz
10ED: 42 CF 70     db   $42,$CF,$70         ; TONE_B   719      sweep +112/16 per tick  ; 130 Hz
10F0: 62 1B 70     db   $62,$1B,$70         ; TONE_C   539      sweep +112/16 per tick  ; 174 Hz
10F3: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
10F5: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
10F7: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
10F9: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
10FB: F1 CF 03     db   $F1,$CF,$03         ; NOISE   17         on:BC  slide +3/8 every 4 ticks
10FE: 22 38 90     db   $22,$38,$90         ; TONE_A   568      sweep -112/16 per tick  ; 165 Hz
1101: 42 81 90     db   $42,$81,$90         ; TONE_B   641      sweep -112/16 per tick  ; 146 Hz
1104: 65 9E 90     db   $65,$9E,$90         ; TONE_C  1438      sweep -112/16 per tick  ; 65 Hz
1107: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1109: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
110B: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
110D: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
110F: FC DF 1E     db   $FC,$DF,$1E         ; NOISE   28         on:C   slide +30/8 every 4 ticks
1112: 22 FA 70     db   $22,$FA,$70         ; TONE_A   762      sweep +112/16 per tick  ; 123 Hz
1115: 42 81 70     db   $42,$81,$70         ; TONE_B   641      sweep +112/16 per tick  ; 146 Hz
1118: 61 E0 70     db   $61,$E0,$70         ; TONE_C   480      sweep +112/16 per tick  ; 195 Hz
111B: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
111D: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
111F: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1121: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
1123: ED CF 05     db   $ED,$CF,$05         ; NOISE   13         on:BC  slide +5/8 every 4 ticks
1126: 23 57 70     db   $23,$57,$70         ; TONE_A   855      sweep +112/16 per tick  ; 110 Hz
1129: 42 CF 70     db   $42,$CF,$70         ; TONE_B   719      sweep +112/16 per tick  ; 130 Hz
112C: 62 1B 70     db   $62,$1B,$70         ; TONE_C   539      sweep +112/16 per tick  ; 174 Hz
112F: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1131: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1133: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1135: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
1137: F1 CF 03     db   $F1,$CF,$03         ; NOISE   17         on:BC  slide +3/8 every 4 ticks
113A: 22 38 90     db   $22,$38,$90         ; TONE_A   568      sweep -112/16 per tick  ; 165 Hz
113D: 42 81 90     db   $42,$81,$90         ; TONE_B   641      sweep -112/16 per tick  ; 146 Hz
1140: 65 9E 90     db   $65,$9E,$90         ; TONE_C  1438      sweep -112/16 per tick  ; 65 Hz
1143: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1145: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1147: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1149: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
114B: EC C7 02     db   $EC,$C7,$02         ; NOISE   12         on:ABC slide +2/8 every 4 ticks
114E: 22 1B 90     db   $22,$1B,$90         ; TONE_A   539      sweep -112/16 per tick  ; 174 Hz
1151: 42 38 90     db   $42,$38,$90         ; TONE_B   568      sweep -112/16 per tick  ; 165 Hz
1154: 65 01 90     db   $65,$01,$90         ; TONE_C  1281      sweep -112/16 per tick  ; 73 Hz
1157: 8F F8        db   $8F,$F8             ; VOL_A   15         slide -8/16 every 4 ticks
1159: AF EC        db   $AF,$EC             ; VOL_B   15         slide -20/16 every 4 ticks
115B: CF E4        db   $CF,$E4             ; VOL_C   15         slide -28/16 every 4 ticks
115D: 00 11        db   $00,$11             ; WAIT    17          ; 71 ms
115F: E8 C7 00     db   $E8,$C7,$00         ; NOISE   8          on:ABC slide +0/8 every 4 ticks
1162: 22 1B 90     db   $22,$1B,$90         ; TONE_A   539      sweep -112/16 per tick  ; 174 Hz
1165: 42 38 90     db   $42,$38,$90         ; TONE_B   568      sweep -112/16 per tick  ; 165 Hz
1168: 65 01 90     db   $65,$01,$90         ; TONE_C  1281      sweep -112/16 per tick  ; 73 Hz
116B: 8D EC        db   $8D,$EC             ; VOL_A   13         slide -20/16 every 4 ticks
116D: AA F0        db   $AA,$F0             ; VOL_B   10         slide -16/16 every 4 ticks
116F: C8 F0        db   $C8,$F0             ; VOL_C   8          slide -16/16 every 4 ticks
1171: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
1173: EB C7 00     db   $EB,$C7,$00         ; NOISE   11         on:ABC slide +0/8 every 4 ticks
1176: 21 7D 90     db   $21,$7D,$90         ; TONE_A   381      sweep -112/16 per tick  ; 246 Hz
1179: 41 A5 90     db   $41,$A5,$90         ; TONE_B   421      sweep -112/16 per tick  ; 223 Hz
117C: 63 C0 90     db   $63,$C0,$90         ; TONE_C   960      sweep -112/16 per tick  ; 98 Hz
117F: 88 F4        db   $88,$F4             ; VOL_A   8          slide -12/16 every 4 ticks
1181: A6 F8        db   $A6,$F8             ; VOL_B   6          slide -8/16 every 4 ticks
1183: C4 FC        db   $C4,$FC             ; VOL_C   4          slide -4/16 every 4 ticks
1185: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
1187: EA CF 1B     db   $EA,$CF,$1B         ; NOISE   10         on:BC  slide +27/8 every 4 ticks
118A: 22 38 90     db   $22,$38,$90         ; TONE_A   568      sweep -112/16 per tick  ; 165 Hz
118D: 42 81 90     db   $42,$81,$90         ; TONE_B   641      sweep -112/16 per tick  ; 146 Hz
1190: 65 9E 90     db   $65,$9E,$90         ; TONE_C  1438      sweep -112/16 per tick  ; 65 Hz
1193: 87 E0        db   $87,$E0             ; VOL_A   7          slide -32/16 every 4 ticks
1195: A6 E8        db   $A6,$E8             ; VOL_B   6          slide -24/16 every 4 ticks
1197: C5 E8        db   $C5,$E8             ; VOL_C   5          slide -24/16 every 4 ticks
1199: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
119B: EC C7 02     db   $EC,$C7,$02         ; NOISE   12         on:ABC slide +2/8 every 4 ticks
119E: 22 1B 90     db   $22,$1B,$90         ; TONE_A   539      sweep -112/16 per tick  ; 174 Hz
11A1: 42 38 90     db   $42,$38,$90         ; TONE_B   568      sweep -112/16 per tick  ; 165 Hz
11A4: 65 01 90     db   $65,$01,$90         ; TONE_C  1281      sweep -112/16 per tick  ; 73 Hz
11A7: 8B F8        db   $8B,$F8             ; VOL_A   11         slide -8/16 every 4 ticks
11A9: A9 EC        db   $A9,$EC             ; VOL_B   9          slide -20/16 every 4 ticks
11AB: C8 E4        db   $C8,$E4             ; VOL_C   8          slide -28/16 every 4 ticks
11AD: 00 11        db   $00,$11             ; WAIT    17          ; 71 ms
11AF: E8 C7 00     db   $E8,$C7,$00         ; NOISE   8          on:ABC slide +0/8 every 4 ticks
11B2: 22 1B 90     db   $22,$1B,$90         ; TONE_A   539      sweep -112/16 per tick  ; 174 Hz
11B5: 42 38 90     db   $42,$38,$90         ; TONE_B   568      sweep -112/16 per tick  ; 165 Hz
11B8: 65 01 90     db   $65,$01,$90         ; TONE_C  1281      sweep -112/16 per tick  ; 73 Hz
11BB: 8A EC        db   $8A,$EC             ; VOL_A   10         slide -20/16 every 4 ticks
11BD: A7 F4        db   $A7,$F4             ; VOL_B   7          slide -12/16 every 4 ticks
11BF: C6 F0        db   $C6,$F0             ; VOL_C   6          slide -16/16 every 4 ticks
11C1: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
11C3: EB C7 03     db   $EB,$C7,$03         ; NOISE   11         on:ABC slide +3/8 every 4 ticks
11C6: 21 7D 90     db   $21,$7D,$90         ; TONE_A   381      sweep -112/16 per tick  ; 246 Hz
11C9: 41 A5 90     db   $41,$A5,$90         ; TONE_B   421      sweep -112/16 per tick  ; 223 Hz
11CC: 63 C0 90     db   $63,$C0,$90         ; TONE_C   960      sweep -112/16 per tick  ; 98 Hz
11CF: 85 F8        db   $85,$F8             ; VOL_A   5          slide -8/16 every 4 ticks
11D1: A4 F8        db   $A4,$F8             ; VOL_B   4          slide -8/16 every 4 ticks
11D3: C2 FC        db   $C2,$FC             ; VOL_C   2          slide -4/16 every 4 ticks
11D5: 1C           db   $1C                 ; END

SFX08_EXPLODE_VEHICLE:
; command $08, slot $4640: truck/car/bike destroyed
11D6: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
11D8: E5 E7 08     db   $E5,$E7,$08         ; NOISE   5          on:AB  slide +8/8 every 4 ticks
11DB: 20 07 90     db   $20,$07,$90         ; TONE_A     7      sweep -112/16 per tick  ; 13393 Hz
11DE: 40 1E 90     db   $40,$1E,$90         ; TONE_B    30      sweep -112/16 per tick  ; 3125 Hz
11E1: 62 CF 70     db   $62,$CF,$70         ; TONE_C   719      sweep +112/16 per tick  ; 130 Hz
11E4: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
11E6: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
11E8: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
11EA: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
11EC: E9 E7 03     db   $E9,$E7,$03         ; NOISE   9          on:AB  slide +3/8 every 4 ticks
11EF: 20 0B 90     db   $20,$0B,$90         ; TONE_A    11      sweep -112/16 per tick  ; 8523 Hz
11F2: 20 22 90     db   $20,$22,$90         ; TONE_A    34      sweep -112/16 per tick  ; 2757 Hz
11F5: 45 9E 70     db   $45,$9E,$70         ; TONE_B  1438      sweep +112/16 per tick  ; 65 Hz
11F8: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
11FA: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
11FC: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
11FE: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
1200: EC E7 02     db   $EC,$E7,$02         ; NOISE   12         on:AB  slide +2/8 every 4 ticks
1203: 20 11 90     db   $20,$11,$90         ; TONE_A    17      sweep -112/16 per tick  ; 5515 Hz
1206: 42 38 70     db   $42,$38,$70         ; TONE_B   568      sweep +112/16 per tick  ; 165 Hz
1209: 65 9E 70     db   $65,$9E,$70         ; TONE_C  1438      sweep +112/16 per tick  ; 65 Hz
120C: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
120E: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1210: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1212: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
1214: F2 E7 01     db   $F2,$E7,$01         ; NOISE   18         on:AB  slide +1/8 every 4 ticks
1217: 22 1B 70     db   $22,$1B,$70         ; TONE_A   539      sweep +112/16 per tick  ; 174 Hz
121A: 42 38 70     db   $42,$38,$70         ; TONE_B   568      sweep +112/16 per tick  ; 165 Hz
121D: 65 01 70     db   $65,$01,$70         ; TONE_C  1281      sweep +112/16 per tick  ; 73 Hz
1220: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
1222: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1224: CA 00        db   $CA,$00             ; VOL_C   10         slide +0/16 every 4 ticks
1226: 00 25        db   $00,$25             ; WAIT    37          ; 155 ms
1228: F8 E7 00     db   $F8,$E7,$00         ; NOISE   24         on:AB  slide +0/8 every 4 ticks
122B: 22 1B 70     db   $22,$1B,$70         ; TONE_A   539      sweep +112/16 per tick  ; 174 Hz
122E: 42 38 70     db   $42,$38,$70         ; TONE_B   568      sweep +112/16 per tick  ; 165 Hz
1231: 65 01 70     db   $65,$01,$70         ; TONE_C  1281      sweep +112/16 per tick  ; 73 Hz
1234: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1236: AB 00        db   $AB,$00             ; VOL_B   11         slide +0/16 every 4 ticks
1238: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
123A: 00 2A        db   $00,$2A             ; WAIT    42          ; 176 ms
123C: FB E7 02     db   $FB,$E7,$02         ; NOISE   27         on:AB  slide +2/8 every 4 ticks
123F: 20 0B 70     db   $20,$0B,$70         ; TONE_A    11      sweep +112/16 per tick  ; 8523 Hz
1242: 40 28 70     db   $40,$28,$70         ; TONE_B    40      sweep +112/16 per tick  ; 2344 Hz
1245: 65 9E 70     db   $65,$9E,$70         ; TONE_C  1438      sweep +112/16 per tick  ; 65 Hz
1248: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
124A: A9 00        db   $A9,$00             ; VOL_B   9          slide +0/16 every 4 ticks
124C: C6 00        db   $C6,$00             ; VOL_C   6          slide +0/16 every 4 ticks
124E: 00 3A        db   $00,$3A             ; WAIT    58          ; 243 ms
1250: FD E7 00     db   $FD,$E7,$00         ; NOISE   29         on:AB  slide +0/8 every 4 ticks
1253: 20 3C FB     db   $20,$3C,$FB         ; TONE_A    60      sweep -5/16 per tick  ; 1562 Hz
1256: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1259: 60 1E 10     db   $60,$1E,$10         ; TONE_C    30      sweep +16/16 per tick  ; 3125 Hz
125C: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
125E: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1260: C4 00        db   $C4,$00             ; VOL_C   4          slide +0/16 every 4 ticks
1262: 1C           db   $1C                 ; END

SFX09_EXPLODE_HUT:
; command $09, slot $4640: grenade cracks/destroys concrete hut
1263: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1265: F7 E7 E6     db   $F7,$E7,$E6         ; NOISE   23         on:AB  slide -26/8 every 4 ticks
1268: 20 43 16     db   $20,$43,$16         ; TONE_A    67      sweep +22/16 per tick  ; 1399 Hz
126B: 40 4E 16     db   $40,$4E,$16         ; TONE_B    78      sweep +22/16 per tick  ; 1202 Hz
126E: 60 47 16     db   $60,$47,$16         ; TONE_C    71      sweep +22/16 per tick  ; 1320 Hz
1271: 87 15        db   $87,$15             ; VOL_A   7          slide +21/16 every 4 ticks
1273: A6 25        db   $A6,$25             ; VOL_B   6          slide +37/16 every 4 ticks
1275: C5 10        db   $C5,$10             ; VOL_C   5          slide +16/16 every 4 ticks
1277: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1279: ED E7 04     db   $ED,$E7,$04         ; NOISE   13         on:AB  slide +4/8 every 4 ticks
127C: 2F FF ED     db   $2F,$FF,$ED         ; TONE_A  (keep)     sweep -19/16 per tick
127F: 4F FF F6     db   $4F,$FF,$F6         ; TONE_B  (keep)     sweep -10/16 per tick
1282: 6F FF F1     db   $6F,$FF,$F1         ; TONE_C  (keep)     sweep -15/16 per tick
1285: 8B 0A        db   $8B,$0A             ; VOL_A   11         slide +10/16 every 4 ticks
1287: AF 0A        db   $AF,$0A             ; VOL_B   15         slide +10/16 every 4 ticks
1289: CB 10        db   $CB,$10             ; VOL_C   11         slide +16/16 every 4 ticks
128B: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
128D: F0 E7 04     db   $F0,$E7,$04         ; NOISE   16         on:AB  slide +4/8 every 4 ticks
1290: 2F FF ED     db   $2F,$FF,$ED         ; TONE_A  (keep)     sweep -19/16 per tick
1293: 4F FF F1     db   $4F,$FF,$F1         ; TONE_B  (keep)     sweep -15/16 per tick
1296: 6F FF EE     db   $6F,$FF,$EE         ; TONE_C  (keep)     sweep -18/16 per tick
1299: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
129B: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
129D: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
129F: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
12A1: F3 E7 04     db   $F3,$E7,$04         ; NOISE   19         on:AB  slide +4/8 every 4 ticks
12A4: 2F FF ED     db   $2F,$FF,$ED         ; TONE_A  (keep)     sweep -19/16 per tick
12A7: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
12AA: 6F FF EC     db   $6F,$FF,$EC         ; TONE_C  (keep)     sweep -20/16 per tick
12AD: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
12AF: AB 00        db   $AB,$00             ; VOL_B   11         slide +0/16 every 4 ticks
12B1: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
12B3: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
12B5: F7 E7 04     db   $F7,$E7,$04         ; NOISE   23         on:AB  slide +4/8 every 4 ticks
12B8: 2F FF ED     db   $2F,$FF,$ED         ; TONE_A  (keep)     sweep -19/16 per tick
12BB: 4F FF EB     db   $4F,$FF,$EB         ; TONE_B  (keep)     sweep -21/16 per tick
12BE: 6F FF EA     db   $6F,$FF,$EA         ; TONE_C  (keep)     sweep -22/16 per tick
12C1: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
12C3: AA 00        db   $AA,$00             ; VOL_B   10         slide +0/16 every 4 ticks
12C5: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
12C7: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
12C9: FB F7 04     db   $FB,$F7,$04         ; NOISE   27         on:A   slide +4/8 every 4 ticks
12CC: 23 57 70     db   $23,$57,$70         ; TONE_A   855      sweep +112/16 per tick  ; 110 Hz
12CF: 43 C0 70     db   $43,$C0,$70         ; TONE_B   960      sweep +112/16 per tick  ; 98 Hz
12D2: 62 CF 70     db   $62,$CF,$70         ; TONE_C   719      sweep +112/16 per tick  ; 130 Hz
12D5: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
12D7: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
12D9: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
12DB: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
12DD: FB F7 04     db   $FB,$F7,$04         ; NOISE   27         on:A   slide +4/8 every 4 ticks
12E0: 21 A5 70     db   $21,$A5,$70         ; TONE_A   421      sweep +112/16 per tick  ; 223 Hz
12E3: 21 E0 70     db   $21,$E0,$70         ; TONE_A   480      sweep +112/16 per tick  ; 195 Hz
12E6: 45 9E 70     db   $45,$9E,$70         ; TONE_B  1438      sweep +112/16 per tick  ; 65 Hz
12E9: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
12EB: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
12ED: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
12EF: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
12F1: FF F7 FF     db   $FF,$F7,$FF         ; NOISE   (keep)     on:A   slide -1/8 every 4 ticks
12F4: 22 38 70     db   $22,$38,$70         ; TONE_A   568      sweep +112/16 per tick  ; 165 Hz
12F7: 42 81 70     db   $42,$81,$70         ; TONE_B   641      sweep +112/16 per tick  ; 146 Hz
12FA: 65 9E 70     db   $65,$9E,$70         ; TONE_C  1438      sweep +112/16 per tick  ; 65 Hz
12FD: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
12FF: AB 00        db   $AB,$00             ; VOL_B   11         slide +0/16 every 4 ticks
1301: CA 00        db   $CA,$00             ; VOL_C   10         slide +0/16 every 4 ticks
1303: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
1305: FB F7 01     db   $FB,$F7,$01         ; NOISE   27         on:A   slide +1/8 every 4 ticks
1308: 22 1B 70     db   $22,$1B,$70         ; TONE_A   539      sweep +112/16 per tick  ; 174 Hz
130B: 42 38 70     db   $42,$38,$70         ; TONE_B   568      sweep +112/16 per tick  ; 165 Hz
130E: 65 01 70     db   $65,$01,$70         ; TONE_C  1281      sweep +112/16 per tick  ; 73 Hz
1311: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1313: AA 00        db   $AA,$00             ; VOL_B   10         slide +0/16 every 4 ticks
1315: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1317: 00 18        db   $00,$18             ; WAIT    24          ; 101 ms
1319: FF E7 F2     db   $FF,$E7,$F2         ; NOISE   (keep)     on:AB  slide -14/8 every 4 ticks
131C: 24 75 70     db   $24,$75,$70         ; TONE_A  1141      sweep +112/16 per tick  ; 82 Hz
131F: 44 10 70     db   $44,$10,$70         ; TONE_B  1040      sweep +112/16 per tick  ; 90 Hz
1322: 63 8A 70     db   $63,$8A,$70         ; TONE_C   906      sweep +112/16 per tick  ; 103 Hz
1325: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1327: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
1329: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
132B: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
132D: EE E7 FF     db   $EE,$E7,$FF         ; NOISE   14         on:AB  slide -1/8 every 4 ticks
1330: 22 CF 70     db   $22,$CF,$70         ; TONE_A   719      sweep +112/16 per tick  ; 130 Hz
1333: 42 FA 70     db   $42,$FA,$70         ; TONE_B   762      sweep +112/16 per tick  ; 123 Hz
1336: 63 09 70     db   $63,$09,$70         ; TONE_C   777      sweep +112/16 per tick  ; 121 Hz
1339: 8D FA        db   $8D,$FA             ; VOL_A   13         slide -6/16 every 4 ticks
133B: AD FC        db   $AD,$FC             ; VOL_B   13         slide -4/16 every 4 ticks
133D: CD FA        db   $CD,$FA             ; VOL_C   13         slide -6/16 every 4 ticks
133F: 00 25        db   $00,$25             ; WAIT    37          ; 155 ms
1341: E9 E7 00     db   $E9,$E7,$00         ; NOISE   9          on:AB  slide +0/8 every 4 ticks
1344: 23 57 70     db   $23,$57,$70         ; TONE_A   855      sweep +112/16 per tick  ; 110 Hz
1347: 43 C0 70     db   $43,$C0,$70         ; TONE_B   960      sweep +112/16 per tick  ; 98 Hz
134A: 64 4D 70     db   $64,$4D,$70         ; TONE_C  1101      sweep +112/16 per tick  ; 85 Hz
134D: 89 FB        db   $89,$FB             ; VOL_A   9          slide -5/16 every 4 ticks
134F: AA FD        db   $AA,$FD             ; VOL_B   10         slide -3/16 every 4 ticks
1351: C9 FD        db   $C9,$FD             ; VOL_C   9          slide -3/16 every 4 ticks
1353: 00 34        db   $00,$34             ; WAIT    52          ; 218 ms
1355: E5 E7 C1     db   $E5,$E7,$C1         ; NOISE   5          on:AB  slide -63/8 every 4 ticks
1358: 24 35 70     db   $24,$35,$70         ; TONE_A  1077      sweep +112/16 per tick  ; 87 Hz
135B: 45 9E 70     db   $45,$9E,$70         ; TONE_B  1438      sweep +112/16 per tick  ; 65 Hz
135E: 66 1D 70     db   $66,$1D,$70         ; TONE_C  1565      sweep +112/16 per tick  ; 60 Hz
1361: 86 FD        db   $86,$FD             ; VOL_A   6          slide -3/16 every 4 ticks
1363: A7 FE        db   $A7,$FE             ; VOL_B   7          slide -2/16 every 4 ticks
1365: C7 FD        db   $C7,$FD             ; VOL_C   7          slide -3/16 every 4 ticks
1367: 00 34        db   $00,$34             ; WAIT    52          ; 218 ms
1369: FB C7 FD     db   $FB,$C7,$FD         ; NOISE   27         on:ABC slide -3/8 every 4 ticks
136C: 24 75 70     db   $24,$75,$70         ; TONE_A  1141      sweep +112/16 per tick  ; 82 Hz
136F: 45 F4 70     db   $45,$F4,$70         ; TONE_B  1524      sweep +112/16 per tick  ; 62 Hz
1372: 66 E0 70     db   $66,$E0,$70         ; TONE_C  1760      sweep +112/16 per tick  ; 53 Hz
1375: 83 FE        db   $83,$FE             ; VOL_A   3          slide -2/16 every 4 ticks
1377: A5 FE        db   $A5,$FE             ; VOL_B   5          slide -2/16 every 4 ticks
1379: C4 FE        db   $C4,$FE             ; VOL_C   4          slide -2/16 every 4 ticks
137B: 1C           db   $1C                 ; END

SFX0A_CLUSTER:
; command $0A, slot $4640: long explosion cluster
137C: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
137E: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
1381: 20 6B 90     db   $20,$6B,$90         ; TONE_A   107      sweep -112/16 per tick  ; 876 Hz
1384: 40 3C 90     db   $40,$3C,$90         ; TONE_B    60      sweep -112/16 per tick  ; 1562 Hz
1387: 60 5A 90     db   $60,$5A,$90         ; TONE_C    90      sweep -112/16 per tick  ; 1042 Hz
138A: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
138C: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
138E: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1390: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1392: E9 EF 01     db   $E9,$EF,$01         ; NOISE   9          on:B   slide +1/8 every 4 ticks
1395: 20 BE 90     db   $20,$BE,$90         ; TONE_A   190      sweep -112/16 per tick  ; 493 Hz
1398: 40 6B 90     db   $40,$6B,$90         ; TONE_B   107      sweep -112/16 per tick  ; 876 Hz
139B: 60 A0 90     db   $60,$A0,$90         ; TONE_C   160      sweep -112/16 per tick  ; 586 Hz
139E: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
13A0: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
13A2: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
13A4: 00 0A        db   $00,$0A             ; WAIT    10          ; 42 ms
13A6: EA CF 00     db   $EA,$CF,$00         ; NOISE   10         on:BC  slide +0/8 every 4 ticks
13A9: 21 68 90     db   $21,$68,$90         ; TONE_A   360      sweep -112/16 per tick  ; 260 Hz
13AC: 40 BE 90     db   $40,$BE,$90         ; TONE_B   190      sweep -112/16 per tick  ; 493 Hz
13AF: 61 1D 90     db   $61,$1D,$90         ; TONE_C   285      sweep -112/16 per tick  ; 329 Hz
13B2: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
13B4: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
13B6: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
13B8: 00 0C        db   $00,$0C             ; WAIT    12          ; 50 ms
13BA: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
13BD: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
13C0: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
13C3: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
13C6: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
13C8: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
13CA: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
13CC: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
13CE: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
13D1: 21 A5 90     db   $21,$A5,$90         ; TONE_A   421      sweep -112/16 per tick  ; 223 Hz
13D4: 40 F0 90     db   $40,$F0,$90         ; TONE_B   240      sweep -112/16 per tick  ; 391 Hz
13D7: 62 CF 90     db   $62,$CF,$90         ; TONE_C   719      sweep -112/16 per tick  ; 130 Hz
13DA: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
13DC: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
13DE: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
13E0: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
13E2: E9 EF 01     db   $E9,$EF,$01         ; NOISE   9          on:B   slide +1/8 every 4 ticks
13E5: 21 7D 90     db   $21,$7D,$90         ; TONE_A   381      sweep -112/16 per tick  ; 246 Hz
13E8: 41 A5 90     db   $41,$A5,$90         ; TONE_B   421      sweep -112/16 per tick  ; 223 Hz
13EB: 62 81 90     db   $62,$81,$90         ; TONE_C   641      sweep -112/16 per tick  ; 146 Hz
13EE: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
13F0: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
13F2: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
13F4: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
13F6: EA CF 00     db   $EA,$CF,$00         ; NOISE   10         on:BC  slide +0/8 every 4 ticks
13F9: 22 CF 90     db   $22,$CF,$90         ; TONE_A   719      sweep -112/16 per tick  ; 130 Hz
13FC: 41 7D 90     db   $41,$7D,$90         ; TONE_B   381      sweep -112/16 per tick  ; 246 Hz
13FF: 62 38 90     db   $62,$38,$90         ; TONE_C   568      sweep -112/16 per tick  ; 165 Hz
1402: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1404: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1406: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1408: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
140A: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
140D: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
1410: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
1413: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
1416: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
1418: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
141A: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
141C: 00 28        db   $00,$28             ; WAIT    40          ; 168 ms
141E: EC CF 00     db   $EC,$CF,$00         ; NOISE   12         on:BC  slide +0/8 every 4 ticks
1421: 22 38 90     db   $22,$38,$90         ; TONE_A   568      sweep -112/16 per tick  ; 165 Hz
1424: 41 40 90     db   $41,$40,$90         ; TONE_B   320      sweep -112/16 per tick  ; 293 Hz
1427: 61 E0 90     db   $61,$E0,$90         ; TONE_C   480      sweep -112/16 per tick  ; 195 Hz
142A: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
142C: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
142E: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1430: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
1432: FC CF 0F     db   $FC,$CF,$0F         ; NOISE   28         on:BC  slide +15/8 every 4 ticks
1435: 22 1B 90     db   $22,$1B,$90         ; TONE_A   539      sweep -112/16 per tick  ; 174 Hz
1438: 41 1D 90     db   $41,$1D,$90         ; TONE_B   285      sweep -112/16 per tick  ; 329 Hz
143B: 61 A5 90     db   $61,$A5,$90         ; TONE_C   421      sweep -112/16 per tick  ; 223 Hz
143E: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1440: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
1442: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1444: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
1446: EF E3 00     db   $EF,$E3,$00         ; NOISE   15         on:AB  slide +0/8 every 4 ticks
1449: 23 57 00     db   $23,$57,$00         ; TONE_A   855      sweep +0/16 per tick  ; 110 Hz
144C: 41 9D 00     db   $41,$9D,$00         ; TONE_B   413      sweep +0/16 per tick  ; 227 Hz
144F: 63 21 46     db   $63,$21,$46         ; TONE_C   801      sweep +70/16 per tick  ; 117 Hz
1452: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1454: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1456: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1458: 00 1A        db   $00,$1A             ; WAIT    26          ; 109 ms
145A: EA E3 00     db   $EA,$E3,$00         ; NOISE   10         on:AB  slide +0/8 every 4 ticks
145D: 26 AE 00     db   $26,$AE,$00         ; TONE_A  1710      sweep +0/16 per tick  ; 55 Hz
1460: 43 47 00     db   $43,$47,$00         ; TONE_B   839      sweep +0/16 per tick  ; 112 Hz
1463: 66 4E 46     db   $66,$4E,$46         ; TONE_C  1614      sweep +70/16 per tick  ; 58 Hz
1466: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1468: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
146A: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
146C: 04           db   $04                 ; LOOP_START
146D: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
146F: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
1472: 20 6B 90     db   $20,$6B,$90         ; TONE_A   107      sweep -112/16 per tick  ; 876 Hz
1475: 40 3C 90     db   $40,$3C,$90         ; TONE_B    60      sweep -112/16 per tick  ; 1562 Hz
1478: 60 5A 90     db   $60,$5A,$90         ; TONE_C    90      sweep -112/16 per tick  ; 1042 Hz
147B: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
147D: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
147F: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1481: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1483: E9 EF 02     db   $E9,$EF,$02         ; NOISE   9          on:B   slide +2/8 every 4 ticks
1486: 20 BE 90     db   $20,$BE,$90         ; TONE_A   190      sweep -112/16 per tick  ; 493 Hz
1489: 40 6B 90     db   $40,$6B,$90         ; TONE_B   107      sweep -112/16 per tick  ; 876 Hz
148C: 60 A0 90     db   $60,$A0,$90         ; TONE_C   160      sweep -112/16 per tick  ; 586 Hz
148F: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1491: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1493: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1495: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1497: EA CF 01     db   $EA,$CF,$01         ; NOISE   10         on:BC  slide +1/8 every 4 ticks
149A: 21 68 90     db   $21,$68,$90         ; TONE_A   360      sweep -112/16 per tick  ; 260 Hz
149D: 40 BE 90     db   $40,$BE,$90         ; TONE_B   190      sweep -112/16 per tick  ; 493 Hz
14A0: 61 1D 90     db   $61,$1D,$90         ; TONE_C   285      sweep -112/16 per tick  ; 329 Hz
14A3: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
14A5: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
14A7: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
14A9: 00 07        db   $00,$07             ; WAIT    7           ; 29 ms
14AB: EB CF 01     db   $EB,$CF,$01         ; NOISE   11         on:BC  slide +1/8 every 4 ticks
14AE: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
14B1: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
14B4: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
14B7: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
14B9: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
14BB: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
14BD: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
14BF: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
14C2: 21 A5 90     db   $21,$A5,$90         ; TONE_A   421      sweep -112/16 per tick  ; 223 Hz
14C5: 40 F0 90     db   $40,$F0,$90         ; TONE_B   240      sweep -112/16 per tick  ; 391 Hz
14C8: 62 CF 90     db   $62,$CF,$90         ; TONE_C   719      sweep -112/16 per tick  ; 130 Hz
14CB: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
14CD: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
14CF: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
14D1: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
14D3: E9 EF 02     db   $E9,$EF,$02         ; NOISE   9          on:B   slide +2/8 every 4 ticks
14D6: 21 7D 90     db   $21,$7D,$90         ; TONE_A   381      sweep -112/16 per tick  ; 246 Hz
14D9: 41 A5 90     db   $41,$A5,$90         ; TONE_B   421      sweep -112/16 per tick  ; 223 Hz
14DC: 62 81 90     db   $62,$81,$90         ; TONE_C   641      sweep -112/16 per tick  ; 146 Hz
14DF: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
14E1: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
14E3: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
14E5: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
14E7: EA CF 01     db   $EA,$CF,$01         ; NOISE   10         on:BC  slide +1/8 every 4 ticks
14EA: 22 CF 90     db   $22,$CF,$90         ; TONE_A   719      sweep -112/16 per tick  ; 130 Hz
14ED: 41 7D 90     db   $41,$7D,$90         ; TONE_B   381      sweep -112/16 per tick  ; 246 Hz
14F0: 62 38 90     db   $62,$38,$90         ; TONE_C   568      sweep -112/16 per tick  ; 165 Hz
14F3: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
14F5: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
14F7: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
14F9: 00 07        db   $00,$07             ; WAIT    7           ; 29 ms
14FB: EB CF 01     db   $EB,$CF,$01         ; NOISE   11         on:BC  slide +1/8 every 4 ticks
14FE: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
1501: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
1504: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
1507: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
1509: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
150B: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
150D: 08 02        db   $08,$02             ; LOOP    2
150F: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1511: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
1514: 20 6B 90     db   $20,$6B,$90         ; TONE_A   107      sweep -112/16 per tick  ; 876 Hz
1517: 40 3C 90     db   $40,$3C,$90         ; TONE_B    60      sweep -112/16 per tick  ; 1562 Hz
151A: 60 5A 90     db   $60,$5A,$90         ; TONE_C    90      sweep -112/16 per tick  ; 1042 Hz
151D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
151F: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1521: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1523: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1525: E9 EF 01     db   $E9,$EF,$01         ; NOISE   9          on:B   slide +1/8 every 4 ticks
1528: 20 BE 90     db   $20,$BE,$90         ; TONE_A   190      sweep -112/16 per tick  ; 493 Hz
152B: 40 6B 90     db   $40,$6B,$90         ; TONE_B   107      sweep -112/16 per tick  ; 876 Hz
152E: 60 A0 90     db   $60,$A0,$90         ; TONE_C   160      sweep -112/16 per tick  ; 586 Hz
1531: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1533: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1535: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1537: 00 0A        db   $00,$0A             ; WAIT    10          ; 42 ms
1539: EA CF 00     db   $EA,$CF,$00         ; NOISE   10         on:BC  slide +0/8 every 4 ticks
153C: 21 68 90     db   $21,$68,$90         ; TONE_A   360      sweep -112/16 per tick  ; 260 Hz
153F: 40 BE 90     db   $40,$BE,$90         ; TONE_B   190      sweep -112/16 per tick  ; 493 Hz
1542: 61 1D 90     db   $61,$1D,$90         ; TONE_C   285      sweep -112/16 per tick  ; 329 Hz
1545: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1547: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1549: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
154B: 00 0C        db   $00,$0C             ; WAIT    12          ; 50 ms
154D: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
1550: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
1553: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
1556: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
1559: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
155B: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
155D: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
155F: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1561: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
1564: 21 A5 90     db   $21,$A5,$90         ; TONE_A   421      sweep -112/16 per tick  ; 223 Hz
1567: 40 F0 90     db   $40,$F0,$90         ; TONE_B   240      sweep -112/16 per tick  ; 391 Hz
156A: 62 CF 90     db   $62,$CF,$90         ; TONE_C   719      sweep -112/16 per tick  ; 130 Hz
156D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
156F: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1571: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1573: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
1575: E9 EF 01     db   $E9,$EF,$01         ; NOISE   9          on:B   slide +1/8 every 4 ticks
1578: 21 7D 90     db   $21,$7D,$90         ; TONE_A   381      sweep -112/16 per tick  ; 246 Hz
157B: 41 A5 90     db   $41,$A5,$90         ; TONE_B   421      sweep -112/16 per tick  ; 223 Hz
157E: 62 81 90     db   $62,$81,$90         ; TONE_C   641      sweep -112/16 per tick  ; 146 Hz
1581: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1583: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1585: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1587: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
1589: EA CF 00     db   $EA,$CF,$00         ; NOISE   10         on:BC  slide +0/8 every 4 ticks
158C: 22 CF 90     db   $22,$CF,$90         ; TONE_A   719      sweep -112/16 per tick  ; 130 Hz
158F: 41 7D 90     db   $41,$7D,$90         ; TONE_B   381      sweep -112/16 per tick  ; 246 Hz
1592: 62 38 90     db   $62,$38,$90         ; TONE_C   568      sweep -112/16 per tick  ; 165 Hz
1595: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1597: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1599: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
159B: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
159D: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
15A0: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
15A3: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
15A6: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
15A9: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
15AB: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
15AD: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
15AF: 00 28        db   $00,$28             ; WAIT    40          ; 168 ms
15B1: EC CF 00     db   $EC,$CF,$00         ; NOISE   12         on:BC  slide +0/8 every 4 ticks
15B4: 22 38 90     db   $22,$38,$90         ; TONE_A   568      sweep -112/16 per tick  ; 165 Hz
15B7: 41 40 90     db   $41,$40,$90         ; TONE_B   320      sweep -112/16 per tick  ; 293 Hz
15BA: 61 E0 90     db   $61,$E0,$90         ; TONE_C   480      sweep -112/16 per tick  ; 195 Hz
15BD: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
15BF: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
15C1: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
15C3: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
15C5: FC CF 0F     db   $FC,$CF,$0F         ; NOISE   28         on:BC  slide +15/8 every 4 ticks
15C8: 22 1B 90     db   $22,$1B,$90         ; TONE_A   539      sweep -112/16 per tick  ; 174 Hz
15CB: 41 1D 90     db   $41,$1D,$90         ; TONE_B   285      sweep -112/16 per tick  ; 329 Hz
15CE: 61 A5 90     db   $61,$A5,$90         ; TONE_C   421      sweep -112/16 per tick  ; 223 Hz
15D1: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
15D3: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
15D5: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
15D7: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
15D9: EF E3 00     db   $EF,$E3,$00         ; NOISE   15         on:AB  slide +0/8 every 4 ticks
15DC: 23 57 00     db   $23,$57,$00         ; TONE_A   855      sweep +0/16 per tick  ; 110 Hz
15DF: 41 9D 00     db   $41,$9D,$00         ; TONE_B   413      sweep +0/16 per tick  ; 227 Hz
15E2: 63 21 46     db   $63,$21,$46         ; TONE_C   801      sweep +70/16 per tick  ; 117 Hz
15E5: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
15E7: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
15E9: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
15EB: 00 1A        db   $00,$1A             ; WAIT    26          ; 109 ms
15ED: EA E3 00     db   $EA,$E3,$00         ; NOISE   10         on:AB  slide +0/8 every 4 ticks
15F0: 26 AE 00     db   $26,$AE,$00         ; TONE_A  1710      sweep +0/16 per tick  ; 55 Hz
15F3: 43 47 00     db   $43,$47,$00         ; TONE_B   839      sweep +0/16 per tick  ; 112 Hz
15F6: 66 4E 46     db   $66,$4E,$46         ; TONE_C  1614      sweep +70/16 per tick  ; 58 Hz
15F9: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
15FB: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
15FD: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
15FF: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1601: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
1604: 20 6B 90     db   $20,$6B,$90         ; TONE_A   107      sweep -112/16 per tick  ; 876 Hz
1607: 40 3C 90     db   $40,$3C,$90         ; TONE_B    60      sweep -112/16 per tick  ; 1562 Hz
160A: 60 5A 90     db   $60,$5A,$90         ; TONE_C    90      sweep -112/16 per tick  ; 1042 Hz
160D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
160F: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1611: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1613: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1615: E9 EF 01     db   $E9,$EF,$01         ; NOISE   9          on:B   slide +1/8 every 4 ticks
1618: 20 BE 90     db   $20,$BE,$90         ; TONE_A   190      sweep -112/16 per tick  ; 493 Hz
161B: 40 6B 90     db   $40,$6B,$90         ; TONE_B   107      sweep -112/16 per tick  ; 876 Hz
161E: 60 A0 90     db   $60,$A0,$90         ; TONE_C   160      sweep -112/16 per tick  ; 586 Hz
1621: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1623: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1625: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1627: 00 0A        db   $00,$0A             ; WAIT    10          ; 42 ms
1629: EA CF 00     db   $EA,$CF,$00         ; NOISE   10         on:BC  slide +0/8 every 4 ticks
162C: 21 68 90     db   $21,$68,$90         ; TONE_A   360      sweep -112/16 per tick  ; 260 Hz
162F: 40 BE 90     db   $40,$BE,$90         ; TONE_B   190      sweep -112/16 per tick  ; 493 Hz
1632: 61 1D 90     db   $61,$1D,$90         ; TONE_C   285      sweep -112/16 per tick  ; 329 Hz
1635: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1637: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1639: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
163B: 00 0C        db   $00,$0C             ; WAIT    12          ; 50 ms
163D: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
1640: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
1643: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
1646: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
1649: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
164B: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
164D: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
164F: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1651: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
1654: 21 A5 90     db   $21,$A5,$90         ; TONE_A   421      sweep -112/16 per tick  ; 223 Hz
1657: 40 F0 90     db   $40,$F0,$90         ; TONE_B   240      sweep -112/16 per tick  ; 391 Hz
165A: 62 CF 90     db   $62,$CF,$90         ; TONE_C   719      sweep -112/16 per tick  ; 130 Hz
165D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
165F: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1661: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1663: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
1665: E9 EF 01     db   $E9,$EF,$01         ; NOISE   9          on:B   slide +1/8 every 4 ticks
1668: 21 7D 90     db   $21,$7D,$90         ; TONE_A   381      sweep -112/16 per tick  ; 246 Hz
166B: 41 A5 90     db   $41,$A5,$90         ; TONE_B   421      sweep -112/16 per tick  ; 223 Hz
166E: 62 81 90     db   $62,$81,$90         ; TONE_C   641      sweep -112/16 per tick  ; 146 Hz
1671: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1673: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1675: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1677: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
1679: EA CF 00     db   $EA,$CF,$00         ; NOISE   10         on:BC  slide +0/8 every 4 ticks
167C: 22 CF 90     db   $22,$CF,$90         ; TONE_A   719      sweep -112/16 per tick  ; 130 Hz
167F: 41 7D 90     db   $41,$7D,$90         ; TONE_B   381      sweep -112/16 per tick  ; 246 Hz
1682: 62 38 90     db   $62,$38,$90         ; TONE_C   568      sweep -112/16 per tick  ; 165 Hz
1685: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1687: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1689: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
168B: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
168D: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
1690: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
1693: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
1696: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
1699: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
169B: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
169D: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
169F: 04           db   $04                 ; LOOP_START
16A0: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
16A2: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
16A5: 20 6B 90     db   $20,$6B,$90         ; TONE_A   107      sweep -112/16 per tick  ; 876 Hz
16A8: 40 3C 90     db   $40,$3C,$90         ; TONE_B    60      sweep -112/16 per tick  ; 1562 Hz
16AB: 60 5A 90     db   $60,$5A,$90         ; TONE_C    90      sweep -112/16 per tick  ; 1042 Hz
16AE: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
16B0: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
16B2: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
16B4: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
16B6: E9 EF 02     db   $E9,$EF,$02         ; NOISE   9          on:B   slide +2/8 every 4 ticks
16B9: 20 BE 90     db   $20,$BE,$90         ; TONE_A   190      sweep -112/16 per tick  ; 493 Hz
16BC: 40 6B 90     db   $40,$6B,$90         ; TONE_B   107      sweep -112/16 per tick  ; 876 Hz
16BF: 60 A0 90     db   $60,$A0,$90         ; TONE_C   160      sweep -112/16 per tick  ; 586 Hz
16C2: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
16C4: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
16C6: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
16C8: 00 07        db   $00,$07             ; WAIT    7           ; 29 ms
16CA: EA CF 01     db   $EA,$CF,$01         ; NOISE   10         on:BC  slide +1/8 every 4 ticks
16CD: 21 68 90     db   $21,$68,$90         ; TONE_A   360      sweep -112/16 per tick  ; 260 Hz
16D0: 40 BE 90     db   $40,$BE,$90         ; TONE_B   190      sweep -112/16 per tick  ; 493 Hz
16D3: 61 1D 90     db   $61,$1D,$90         ; TONE_C   285      sweep -112/16 per tick  ; 329 Hz
16D6: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
16D8: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
16DA: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
16DC: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
16DE: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
16E1: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
16E4: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
16E7: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
16EA: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
16EC: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
16EE: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
16F0: 08 03        db   $08,$03             ; LOOP    3
16F2: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
16F4: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
16F7: 20 1A 70     db   $20,$1A,$70         ; TONE_A    26      sweep +112/16 per tick  ; 3606 Hz
16FA: 40 1E 70     db   $40,$1E,$70         ; TONE_B    30      sweep +112/16 per tick  ; 3125 Hz
16FD: 60 5A 90     db   $60,$5A,$90         ; TONE_C    90      sweep -112/16 per tick  ; 1042 Hz
1700: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1702: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1704: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1706: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1708: E9 EF 02     db   $E9,$EF,$02         ; NOISE   9          on:B   slide +2/8 every 4 ticks
170B: 20 16 70     db   $20,$16,$70         ; TONE_A    22      sweep +112/16 per tick  ; 4261 Hz
170E: 40 35 90     db   $40,$35,$90         ; TONE_B    53      sweep -112/16 per tick  ; 1769 Hz
1711: 60 50 90     db   $60,$50,$90         ; TONE_C    80      sweep -112/16 per tick  ; 1172 Hz
1714: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1716: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1718: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
171A: 00 07        db   $00,$07             ; WAIT    7           ; 29 ms
171C: EA CF 01     db   $EA,$CF,$01         ; NOISE   10         on:BC  slide +1/8 every 4 ticks
171F: 20 5A 90     db   $20,$5A,$90         ; TONE_A    90      sweep -112/16 per tick  ; 1042 Hz
1722: 40 30 70     db   $40,$30,$70         ; TONE_B    48      sweep +112/16 per tick  ; 1953 Hz
1725: 60 47 90     db   $60,$47,$90         ; TONE_C    71      sweep -112/16 per tick  ; 1320 Hz
1728: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
172A: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
172C: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
172E: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
1730: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
1733: 20 50 70     db   $20,$50,$70         ; TONE_A    80      sweep +112/16 per tick  ; 1172 Hz
1736: 40 B4 90     db   $40,$B4,$90         ; TONE_B   180      sweep -112/16 per tick  ; 521 Hz
1739: 60 87 90     db   $60,$87,$90         ; TONE_C   135      sweep -112/16 per tick  ; 694 Hz
173C: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
173E: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
1740: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1742: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1744: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
1747: 20 35 70     db   $20,$35,$70         ; TONE_A    53      sweep +112/16 per tick  ; 1769 Hz
174A: 40 F0 90     db   $40,$F0,$90         ; TONE_B   240      sweep -112/16 per tick  ; 391 Hz
174D: 61 68 90     db   $61,$68,$90         ; TONE_C   360      sweep -112/16 per tick  ; 260 Hz
1750: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1752: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1754: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1756: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
1758: E9 EF 01     db   $E9,$EF,$01         ; NOISE   9          on:B   slide +1/8 every 4 ticks
175B: 20 5F 70     db   $20,$5F,$70         ; TONE_A    95      sweep +112/16 per tick  ; 987 Hz
175E: 40 6B 90     db   $40,$6B,$90         ; TONE_B   107      sweep -112/16 per tick  ; 876 Hz
1761: 60 A0 90     db   $60,$A0,$90         ; TONE_C   160      sweep -112/16 per tick  ; 586 Hz
1764: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1766: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1768: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
176A: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
176C: EA CF 00     db   $EA,$CF,$00         ; NOISE   10         on:BC  slide +0/8 every 4 ticks
176F: 20 B4 70     db   $20,$B4,$70         ; TONE_A   180      sweep +112/16 per tick  ; 521 Hz
1772: 40 BE 90     db   $40,$BE,$90         ; TONE_B   190      sweep -112/16 per tick  ; 493 Hz
1775: 61 1D 90     db   $61,$1D,$90         ; TONE_C   285      sweep -112/16 per tick  ; 329 Hz
1778: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
177A: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
177C: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
177E: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
1780: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
1783: 21 40 70     db   $21,$40,$70         ; TONE_A   320      sweep +112/16 per tick  ; 293 Hz
1786: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
1789: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
178C: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
178E: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
1790: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1792: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1794: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
1797: 20 6B 90     db   $20,$6B,$90         ; TONE_A   107      sweep -112/16 per tick  ; 876 Hz
179A: 40 3C 90     db   $40,$3C,$90         ; TONE_B    60      sweep -112/16 per tick  ; 1562 Hz
179D: 60 5A 90     db   $60,$5A,$90         ; TONE_C    90      sweep -112/16 per tick  ; 1042 Hz
17A0: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
17A2: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
17A4: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
17A6: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
17A8: E9 EF 01     db   $E9,$EF,$01         ; NOISE   9          on:B   slide +1/8 every 4 ticks
17AB: 20 BE 90     db   $20,$BE,$90         ; TONE_A   190      sweep -112/16 per tick  ; 493 Hz
17AE: 40 6B 90     db   $40,$6B,$90         ; TONE_B   107      sweep -112/16 per tick  ; 876 Hz
17B1: 60 A0 90     db   $60,$A0,$90         ; TONE_C   160      sweep -112/16 per tick  ; 586 Hz
17B4: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
17B6: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
17B8: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
17BA: 00 0A        db   $00,$0A             ; WAIT    10          ; 42 ms
17BC: EA CF 00     db   $EA,$CF,$00         ; NOISE   10         on:BC  slide +0/8 every 4 ticks
17BF: 21 68 90     db   $21,$68,$90         ; TONE_A   360      sweep -112/16 per tick  ; 260 Hz
17C2: 40 BE 90     db   $40,$BE,$90         ; TONE_B   190      sweep -112/16 per tick  ; 493 Hz
17C5: 61 1D 90     db   $61,$1D,$90         ; TONE_C   285      sweep -112/16 per tick  ; 329 Hz
17C8: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
17CA: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
17CC: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
17CE: 00 0C        db   $00,$0C             ; WAIT    12          ; 50 ms
17D0: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
17D3: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
17D6: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
17D9: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
17DC: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
17DE: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
17E0: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
17E2: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
17E4: E8 EF 02     db   $E8,$EF,$02         ; NOISE   8          on:B   slide +2/8 every 4 ticks
17E7: 21 A5 90     db   $21,$A5,$90         ; TONE_A   421      sweep -112/16 per tick  ; 223 Hz
17EA: 40 F0 90     db   $40,$F0,$90         ; TONE_B   240      sweep -112/16 per tick  ; 391 Hz
17ED: 62 CF 90     db   $62,$CF,$90         ; TONE_C   719      sweep -112/16 per tick  ; 130 Hz
17F0: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
17F2: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
17F4: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
17F6: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
17F8: E9 EF 01     db   $E9,$EF,$01         ; NOISE   9          on:B   slide +1/8 every 4 ticks
17FB: 21 7D 90     db   $21,$7D,$90         ; TONE_A   381      sweep -112/16 per tick  ; 246 Hz
17FE: 41 A5 90     db   $41,$A5,$90         ; TONE_B   421      sweep -112/16 per tick  ; 223 Hz
1801: 62 81 90     db   $62,$81,$90         ; TONE_C   641      sweep -112/16 per tick  ; 146 Hz
1804: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1806: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1808: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
180A: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
180C: EA CF 00     db   $EA,$CF,$00         ; NOISE   10         on:BC  slide +0/8 every 4 ticks
180F: 22 CF 90     db   $22,$CF,$90         ; TONE_A   719      sweep -112/16 per tick  ; 130 Hz
1812: 41 7D 90     db   $41,$7D,$90         ; TONE_B   381      sweep -112/16 per tick  ; 246 Hz
1815: 62 38 90     db   $62,$38,$90         ; TONE_C   568      sweep -112/16 per tick  ; 165 Hz
1818: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
181A: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
181C: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
181E: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
1820: EB CF 00     db   $EB,$CF,$00         ; NOISE   11         on:BC  slide +0/8 every 4 ticks
1823: 22 81 90     db   $22,$81,$90         ; TONE_A   641      sweep -112/16 per tick  ; 146 Hz
1826: 41 68 90     db   $41,$68,$90         ; TONE_B   360      sweep -112/16 per tick  ; 260 Hz
1829: 62 1B 90     db   $62,$1B,$90         ; TONE_C   539      sweep -112/16 per tick  ; 174 Hz
182C: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
182E: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
1830: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1832: 00 28        db   $00,$28             ; WAIT    40          ; 168 ms
1834: EC CF 00     db   $EC,$CF,$00         ; NOISE   12         on:BC  slide +0/8 every 4 ticks
1837: 22 38 90     db   $22,$38,$90         ; TONE_A   568      sweep -112/16 per tick  ; 165 Hz
183A: 41 40 90     db   $41,$40,$90         ; TONE_B   320      sweep -112/16 per tick  ; 293 Hz
183D: 61 E0 90     db   $61,$E0,$90         ; TONE_C   480      sweep -112/16 per tick  ; 195 Hz
1840: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1842: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
1844: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1846: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
1848: FC CF 0F     db   $FC,$CF,$0F         ; NOISE   28         on:BC  slide +15/8 every 4 ticks
184B: 22 1B 90     db   $22,$1B,$90         ; TONE_A   539      sweep -112/16 per tick  ; 174 Hz
184E: 41 1D 90     db   $41,$1D,$90         ; TONE_B   285      sweep -112/16 per tick  ; 329 Hz
1851: 61 A5 90     db   $61,$A5,$90         ; TONE_C   421      sweep -112/16 per tick  ; 223 Hz
1854: 89 00        db   $89,$00             ; VOL_A   9          slide +0/16 every 4 ticks
1856: AB 00        db   $AB,$00             ; VOL_B   11         slide +0/16 every 4 ticks
1858: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
185A: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
185C: EF E3 00     db   $EF,$E3,$00         ; NOISE   15         on:AB  slide +0/8 every 4 ticks
185F: 23 57 00     db   $23,$57,$00         ; TONE_A   855      sweep +0/16 per tick  ; 110 Hz
1862: 41 9D 00     db   $41,$9D,$00         ; TONE_B   413      sweep +0/16 per tick  ; 227 Hz
1865: 63 21 46     db   $63,$21,$46         ; TONE_C   801      sweep +70/16 per tick  ; 117 Hz
1868: 87 00        db   $87,$00             ; VOL_A   7          slide +0/16 every 4 ticks
186A: A9 00        db   $A9,$00             ; VOL_B   9          slide +0/16 every 4 ticks
186C: CA 00        db   $CA,$00             ; VOL_C   10         slide +0/16 every 4 ticks
186E: 00 1A        db   $00,$1A             ; WAIT    26          ; 109 ms
1870: EA E3 00     db   $EA,$E3,$00         ; NOISE   10         on:AB  slide +0/8 every 4 ticks
1873: 26 AE 00     db   $26,$AE,$00         ; TONE_A  1710      sweep +0/16 per tick  ; 55 Hz
1876: 43 47 00     db   $43,$47,$00         ; TONE_B   839      sweep +0/16 per tick  ; 112 Hz
1879: 66 4E 46     db   $66,$4E,$46         ; TONE_C  1614      sweep +70/16 per tick  ; 58 Hz
187C: 84 00        db   $84,$00             ; VOL_A   4          slide +0/16 every 4 ticks
187E: A6 00        db   $A6,$00             ; VOL_B   6          slide +0/16 every 4 ticks
1880: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1882: 1C           db   $1C                 ; END

SFX0B_VEHICLE:
; command $0B, slot $4660: vehicle coming down
1883: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1885: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1888: 22 38 05     db   $22,$38,$05         ; TONE_A   568      sweep +5/16 per tick  ; 165 Hz
188B: 41 1D 05     db   $41,$1D,$05         ; TONE_B   285      sweep +5/16 per tick  ; 329 Hz
188E: 60 D6 05     db   $60,$D6,$05         ; TONE_C   214      sweep +5/16 per tick  ; 438 Hz
1891: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1893: A8 00        db   $A8,$00             ; VOL_B   8          slide +0/16 every 4 ticks
1895: C3 00        db   $C3,$00             ; VOL_C   3          slide +0/16 every 4 ticks
1897: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
1899: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
189C: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
189F: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
18A2: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
18A5: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
18A7: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
18A9: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
18AB: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
18AD: E7 E7 00     db   $E7,$E7,$00         ; NOISE   7          on:AB  slide +0/8 every 4 ticks
18B0: 22 81 05     db   $22,$81,$05         ; TONE_A   641      sweep +5/16 per tick  ; 146 Hz
18B3: 41 40 05     db   $41,$40,$05         ; TONE_B   320      sweep +5/16 per tick  ; 293 Hz
18B6: 60 F0 05     db   $60,$F0,$05         ; TONE_C   240      sweep +5/16 per tick  ; 391 Hz
18B9: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
18BB: A9 00        db   $A9,$00             ; VOL_B   9          slide +0/16 every 4 ticks
18BD: C4 00        db   $C4,$00             ; VOL_C   4          slide +0/16 every 4 ticks
18BF: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
18C1: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
18C4: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
18C7: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
18CA: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
18CD: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
18CF: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
18D1: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
18D3: 04           db   $04                 ; LOOP_START
18D4: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
18D6: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
18D9: 22 CF FB     db   $22,$CF,$FB         ; TONE_A   719      sweep -5/16 per tick  ; 130 Hz
18DC: 41 68 FB     db   $41,$68,$FB         ; TONE_B   360      sweep -5/16 per tick  ; 260 Hz
18DF: 61 0D FB     db   $61,$0D,$FB         ; TONE_C   269      sweep -5/16 per tick  ; 349 Hz
18E2: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
18E4: AA 00        db   $AA,$00             ; VOL_B   10         slide +0/16 every 4 ticks
18E6: C5 00        db   $C5,$00             ; VOL_C   5          slide +0/16 every 4 ticks
18E8: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
18EA: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
18ED: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
18F0: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
18F3: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
18F6: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
18F8: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
18FA: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
18FC: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
18FE: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1901: 22 CF FB     db   $22,$CF,$FB         ; TONE_A   719      sweep -5/16 per tick  ; 130 Hz
1904: 41 68 FB     db   $41,$68,$FB         ; TONE_B   360      sweep -5/16 per tick  ; 260 Hz
1907: 61 0D FB     db   $61,$0D,$FB         ; TONE_C   269      sweep -5/16 per tick  ; 349 Hz
190A: 85 00        db   $85,$00             ; VOL_A   5          slide +0/16 every 4 ticks
190C: AA 00        db   $AA,$00             ; VOL_B   10         slide +0/16 every 4 ticks
190E: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1910: 08 01        db   $08,$01             ; LOOP    1
1912: 04           db   $04                 ; LOOP_START
1913: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1915: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1918: 22 FA FB     db   $22,$FA,$FB         ; TONE_A   762      sweep -5/16 per tick  ; 123 Hz
191B: 41 7D FB     db   $41,$7D,$FB         ; TONE_B   381      sweep -5/16 per tick  ; 246 Hz
191E: 61 1D FB     db   $61,$1D,$FB         ; TONE_C   285      sweep -5/16 per tick  ; 329 Hz
1921: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
1923: AB 00        db   $AB,$00             ; VOL_B   11         slide +0/16 every 4 ticks
1925: C6 00        db   $C6,$00             ; VOL_C   6          slide +0/16 every 4 ticks
1927: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1929: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
192C: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
192F: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1932: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1935: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1937: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1939: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
193B: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
193D: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1940: 22 FA FB     db   $22,$FA,$FB         ; TONE_A   762      sweep -5/16 per tick  ; 123 Hz
1943: 41 7D FB     db   $41,$7D,$FB         ; TONE_B   381      sweep -5/16 per tick  ; 246 Hz
1946: 61 1D FB     db   $61,$1D,$FB         ; TONE_C   285      sweep -5/16 per tick  ; 329 Hz
1949: 86 00        db   $86,$00             ; VOL_A   6          slide +0/16 every 4 ticks
194B: AB 00        db   $AB,$00             ; VOL_B   11         slide +0/16 every 4 ticks
194D: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
194F: 08 02        db   $08,$02             ; LOOP    2
1951: 04           db   $04                 ; LOOP_START
1952: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1954: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1957: 23 57 FB     db   $23,$57,$FB         ; TONE_A   855      sweep -5/16 per tick  ; 110 Hz
195A: 41 A5 FB     db   $41,$A5,$FB         ; TONE_B   421      sweep -5/16 per tick  ; 223 Hz
195D: 61 40 FB     db   $61,$40,$FB         ; TONE_C   320      sweep -5/16 per tick  ; 293 Hz
1960: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
1962: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
1964: C7 00        db   $C7,$00             ; VOL_C   7          slide +0/16 every 4 ticks
1966: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1968: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
196B: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
196E: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1971: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1974: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1976: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1978: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
197A: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
197C: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
197F: 23 57 FB     db   $23,$57,$FB         ; TONE_A   855      sweep -5/16 per tick  ; 110 Hz
1982: 41 A5 FB     db   $41,$A5,$FB         ; TONE_B   421      sweep -5/16 per tick  ; 223 Hz
1985: 61 40 FB     db   $61,$40,$FB         ; TONE_C   320      sweep -5/16 per tick  ; 293 Hz
1988: 87 00        db   $87,$00             ; VOL_A   7          slide +0/16 every 4 ticks
198A: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
198C: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
198E: 08 03        db   $08,$03             ; LOOP    3
1990: 04           db   $04                 ; LOOP_START
1991: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1993: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1996: 23 C0 FB     db   $23,$C0,$FB         ; TONE_A   960      sweep -5/16 per tick  ; 98 Hz
1999: 41 E0 FB     db   $41,$E0,$FB         ; TONE_B   480      sweep -5/16 per tick  ; 195 Hz
199C: 61 68 FB     db   $61,$68,$FB         ; TONE_C   360      sweep -5/16 per tick  ; 260 Hz
199F: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
19A1: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
19A3: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
19A5: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
19A7: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
19AA: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
19AD: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
19B0: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
19B3: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
19B5: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
19B7: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
19B9: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
19BB: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
19BE: 23 C0 FB     db   $23,$C0,$FB         ; TONE_A   960      sweep -5/16 per tick  ; 98 Hz
19C1: 41 E0 FB     db   $41,$E0,$FB         ; TONE_B   480      sweep -5/16 per tick  ; 195 Hz
19C4: 61 68 FB     db   $61,$68,$FB         ; TONE_C   360      sweep -5/16 per tick  ; 260 Hz
19C7: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
19C9: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
19CB: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
19CD: 08 04        db   $08,$04             ; LOOP    4
19CF: 04           db   $04                 ; LOOP_START
19D0: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
19D2: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
19D5: 24 35 FB     db   $24,$35,$FB         ; TONE_A  1077      sweep -5/16 per tick  ; 87 Hz
19D8: 42 1B FB     db   $42,$1B,$FB         ; TONE_B   539      sweep -5/16 per tick  ; 174 Hz
19DB: 61 7D FB     db   $61,$7D,$FB         ; TONE_C   381      sweep -5/16 per tick  ; 246 Hz
19DE: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
19E0: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
19E2: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
19E4: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
19E6: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
19E9: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
19EC: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
19EF: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
19F2: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
19F4: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
19F6: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
19F8: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
19FA: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
19FD: 24 35 FB     db   $24,$35,$FB         ; TONE_A  1077      sweep -5/16 per tick  ; 87 Hz
1A00: 42 1B FB     db   $42,$1B,$FB         ; TONE_B   539      sweep -5/16 per tick  ; 174 Hz
1A03: 61 7D FB     db   $61,$7D,$FB         ; TONE_C   381      sweep -5/16 per tick  ; 246 Hz
1A06: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
1A08: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1A0A: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1A0C: 08 05        db   $08,$05             ; LOOP    5
1A0E: 04           db   $04                 ; LOOP_START
1A0F: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1A11: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1A14: 24 75 FB     db   $24,$75,$FB         ; TONE_A  1141      sweep -5/16 per tick  ; 82 Hz
1A17: 42 38 FB     db   $42,$38,$FB         ; TONE_B   568      sweep -5/16 per tick  ; 165 Hz
1A1A: 61 A5 FB     db   $61,$A5,$FB         ; TONE_C   421      sweep -5/16 per tick  ; 223 Hz
1A1D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1A1F: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1A21: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1A23: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1A25: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1A28: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
1A2B: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1A2E: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1A31: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1A33: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1A35: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1A37: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1A39: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1A3C: 24 75 FB     db   $24,$75,$FB         ; TONE_A  1141      sweep -5/16 per tick  ; 82 Hz
1A3F: 42 38 FB     db   $42,$38,$FB         ; TONE_B   568      sweep -5/16 per tick  ; 165 Hz
1A42: 61 A5 FB     db   $61,$A5,$FB         ; TONE_C   421      sweep -5/16 per tick  ; 223 Hz
1A45: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
1A47: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1A49: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1A4B: 08 06        db   $08,$06             ; LOOP    6
1A4D: 04           db   $04                 ; LOOP_START
1A4E: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1A50: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1A53: 25 01 FB     db   $25,$01,$FB         ; TONE_A  1281      sweep -5/16 per tick  ; 73 Hz
1A56: 42 81 FB     db   $42,$81,$FB         ; TONE_B   641      sweep -5/16 per tick  ; 146 Hz
1A59: 61 E0 FB     db   $61,$E0,$FB         ; TONE_C   480      sweep -5/16 per tick  ; 195 Hz
1A5C: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1A5E: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1A60: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1A62: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1A64: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1A67: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
1A6A: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1A6D: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1A70: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1A72: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1A74: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1A76: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1A78: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1A7B: 25 01 FB     db   $25,$01,$FB         ; TONE_A  1281      sweep -5/16 per tick  ; 73 Hz
1A7E: 42 81 FB     db   $42,$81,$FB         ; TONE_B   641      sweep -5/16 per tick  ; 146 Hz
1A81: 61 E0 FB     db   $61,$E0,$FB         ; TONE_C   480      sweep -5/16 per tick  ; 195 Hz
1A84: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
1A86: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1A88: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1A8A: 08 07        db   $08,$07             ; LOOP    7
1A8C: 04           db   $04                 ; LOOP_START
1A8D: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1A8F: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1A92: 25 9E FB     db   $25,$9E,$FB         ; TONE_A  1438      sweep -5/16 per tick  ; 65 Hz
1A95: 42 CF FB     db   $42,$CF,$FB         ; TONE_B   719      sweep -5/16 per tick  ; 130 Hz
1A98: 62 1B FB     db   $62,$1B,$FB         ; TONE_C   539      sweep -5/16 per tick  ; 174 Hz
1A9B: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1A9D: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1A9F: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1AA1: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1AA3: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1AA6: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
1AA9: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1AAC: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1AAF: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1AB1: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1AB3: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1AB5: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1AB7: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1ABA: 25 9E FB     db   $25,$9E,$FB         ; TONE_A  1438      sweep -5/16 per tick  ; 65 Hz
1ABD: 42 CF FB     db   $42,$CF,$FB         ; TONE_B   719      sweep -5/16 per tick  ; 130 Hz
1AC0: 62 1B FB     db   $62,$1B,$FB         ; TONE_C   539      sweep -5/16 per tick  ; 174 Hz
1AC3: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
1AC5: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1AC7: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1AC9: 08 08        db   $08,$08             ; LOOP    8
1ACB: 04           db   $04                 ; LOOP_START
1ACC: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1ACE: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1AD1: 25 F4 FB     db   $25,$F4,$FB         ; TONE_A  1524      sweep -5/16 per tick  ; 62 Hz
1AD4: 42 FA FB     db   $42,$FA,$FB         ; TONE_B   762      sweep -5/16 per tick  ; 123 Hz
1AD7: 62 38 FB     db   $62,$38,$FB         ; TONE_C   568      sweep -5/16 per tick  ; 165 Hz
1ADA: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1ADC: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1ADE: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1AE0: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1AE2: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1AE5: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
1AE8: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1AEB: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1AEE: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1AF0: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1AF2: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1AF4: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1AF6: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1AF9: 25 F4 FB     db   $25,$F4,$FB         ; TONE_A  1524      sweep -5/16 per tick  ; 62 Hz
1AFC: 42 FA FB     db   $42,$FA,$FB         ; TONE_B   762      sweep -5/16 per tick  ; 123 Hz
1AFF: 62 38 FB     db   $62,$38,$FB         ; TONE_C   568      sweep -5/16 per tick  ; 165 Hz
1B02: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
1B04: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1B06: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1B08: 08 09        db   $08,$09             ; LOOP    9
1B0A: 04           db   $04                 ; LOOP_START
1B0B: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1B0D: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1B10: 26 AE FB     db   $26,$AE,$FB         ; TONE_A  1710      sweep -5/16 per tick  ; 55 Hz
1B13: 43 57 FB     db   $43,$57,$FB         ; TONE_B   855      sweep -5/16 per tick  ; 110 Hz
1B16: 62 81 FB     db   $62,$81,$FB         ; TONE_C   641      sweep -5/16 per tick  ; 146 Hz
1B19: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1B1B: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1B1D: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1B1F: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1B21: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1B24: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
1B27: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1B2A: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1B2D: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1B2F: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1B31: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1B33: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1B35: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1B38: 26 AE FB     db   $26,$AE,$FB         ; TONE_A  1710      sweep -5/16 per tick  ; 55 Hz
1B3B: 43 57 FB     db   $43,$57,$FB         ; TONE_B   855      sweep -5/16 per tick  ; 110 Hz
1B3E: 62 81 FB     db   $62,$81,$FB         ; TONE_C   641      sweep -5/16 per tick  ; 146 Hz
1B41: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
1B43: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1B45: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1B47: 08 0A        db   $08,$0A             ; LOOP    10
1B49: 04           db   $04                 ; LOOP_START
1B4A: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1B4C: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1B4F: 26 AE FB     db   $26,$AE,$FB         ; TONE_A  1710      sweep -5/16 per tick  ; 55 Hz
1B52: 43 57 FB     db   $43,$57,$FB         ; TONE_B   855      sweep -5/16 per tick  ; 110 Hz
1B55: 62 81 FB     db   $62,$81,$FB         ; TONE_C   641      sweep -5/16 per tick  ; 146 Hz
1B58: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1B5A: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
1B5C: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1B5E: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1B60: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1B63: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
1B66: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1B69: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1B6C: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1B6E: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1B70: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1B72: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1B74: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1B77: 26 AE FB     db   $26,$AE,$FB         ; TONE_A  1710      sweep -5/16 per tick  ; 55 Hz
1B7A: 43 57 FB     db   $43,$57,$FB         ; TONE_B   855      sweep -5/16 per tick  ; 110 Hz
1B7D: 62 81 FB     db   $62,$81,$FB         ; TONE_C   641      sweep -5/16 per tick  ; 146 Hz
1B80: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
1B82: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
1B84: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1B86: 08 14        db   $08,$14             ; LOOP    20
1B88: 1C           db   $1C                 ; END

SFX0C_RETURN:
; command $0C, slot $4660: unused: main CPU stub is a RET; loops forever
L1B89:
1B89: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1B8B: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1B8E: 26 AE FB     db   $26,$AE,$FB         ; TONE_A  1710      sweep -5/16 per tick  ; 55 Hz
1B91: 43 57 FB     db   $43,$57,$FB         ; TONE_B   855      sweep -5/16 per tick  ; 110 Hz
1B94: 62 81 FB     db   $62,$81,$FB         ; TONE_C   641      sweep -5/16 per tick  ; 146 Hz
1B97: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1B99: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
1B9B: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1B9D: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1B9F: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1BA2: 26 AE 90     db   $26,$AE,$90         ; TONE_A  1710      sweep -112/16 per tick  ; 55 Hz
1BA5: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1BA8: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1BAB: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1BAD: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1BAF: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1BB1: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1BB3: E5 E7 00     db   $E5,$E7,$00         ; NOISE   5          on:AB  slide +0/8 every 4 ticks
1BB6: 26 AE FB     db   $26,$AE,$FB         ; TONE_A  1710      sweep -5/16 per tick  ; 55 Hz
1BB9: 43 57 FB     db   $43,$57,$FB         ; TONE_B   855      sweep -5/16 per tick  ; 110 Hz
1BBC: 62 81 FB     db   $62,$81,$FB         ; TONE_C   641      sweep -5/16 per tick  ; 146 Hz
1BBF: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
1BC1: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
1BC3: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1BC5: 0C 89 1B     db   $0C,$89,$1B         ; JUMP    L1B89
1BC8: 1C           db   $1C                 ; END never reached (after a jump)

SFX0D_BIKER_OFF:
; command $0D, slot $4660: motorbike drives away from bridge
1BC9: 04           db   $04                 ; LOOP_START
1BCA: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1BCC: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
1BCF: 26 AE FB     db   $26,$AE,$FB         ; TONE_A  1710      sweep -5/16 per tick  ; 55 Hz
1BD2: 43 57 FB     db   $43,$57,$FB         ; TONE_B   855      sweep -5/16 per tick  ; 110 Hz
1BD5: 62 81 FB     db   $62,$81,$FB         ; TONE_C   641      sweep -5/16 per tick  ; 146 Hz
1BD8: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1BDA: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1BDC: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
1BDE: 00 0A        db   $00,$0A             ; WAIT    10          ; 42 ms
1BE0: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1BE3: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1BE6: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1BE9: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1BEC: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1BEE: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1BF0: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1BF2: 08 03        db   $08,$03             ; LOOP    3
1BF4: 04           db   $04                 ; LOOP_START
1BF5: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1BF7: F1 E7 00     db   $F1,$E7,$00         ; NOISE   17         on:AB  slide +0/8 every 4 ticks
1BFA: 25 F4 FB     db   $25,$F4,$FB         ; TONE_A  1524      sweep -5/16 per tick  ; 62 Hz
1BFD: 42 FA FB     db   $42,$FA,$FB         ; TONE_B   762      sweep -5/16 per tick  ; 123 Hz
1C00: 62 38 FB     db   $62,$38,$FB         ; TONE_C   568      sweep -5/16 per tick  ; 165 Hz
1C03: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
1C05: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
1C07: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1C09: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
1C0B: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1C0E: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1C11: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1C14: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1C17: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1C19: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1C1B: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1C1D: 08 05        db   $08,$05             ; LOOP    5
1C1F: 04           db   $04                 ; LOOP_START
1C20: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1C22: F0 E7 00     db   $F0,$E7,$00         ; NOISE   16         on:AB  slide +0/8 every 4 ticks
1C25: 25 9E FB     db   $25,$9E,$FB         ; TONE_A  1438      sweep -5/16 per tick  ; 65 Hz
1C28: 42 CF FB     db   $42,$CF,$FB         ; TONE_B   719      sweep -5/16 per tick  ; 130 Hz
1C2B: 62 1B FB     db   $62,$1B,$FB         ; TONE_C   539      sweep -5/16 per tick  ; 174 Hz
1C2E: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
1C30: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
1C32: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
1C34: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
1C36: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1C39: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1C3C: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1C3F: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1C42: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1C44: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1C46: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1C48: 08 05        db   $08,$05             ; LOOP    5
1C4A: 04           db   $04                 ; LOOP_START
1C4B: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1C4D: EF E7 00     db   $EF,$E7,$00         ; NOISE   15         on:AB  slide +0/8 every 4 ticks
1C50: 25 01 FB     db   $25,$01,$FB         ; TONE_A  1281      sweep -5/16 per tick  ; 73 Hz
1C53: 42 81 FB     db   $42,$81,$FB         ; TONE_B   641      sweep -5/16 per tick  ; 146 Hz
1C56: 61 E0 FB     db   $61,$E0,$FB         ; TONE_C   480      sweep -5/16 per tick  ; 195 Hz
1C59: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1C5B: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
1C5D: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1C5F: 00 07        db   $00,$07             ; WAIT    7           ; 29 ms
1C61: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1C64: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1C67: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1C6A: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1C6D: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1C6F: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1C71: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1C73: 08 07        db   $08,$07             ; LOOP    7
1C75: 04           db   $04                 ; LOOP_START
1C76: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1C78: EE E7 00     db   $EE,$E7,$00         ; NOISE   14         on:AB  slide +0/8 every 4 ticks
1C7B: 24 75 FB     db   $24,$75,$FB         ; TONE_A  1141      sweep -5/16 per tick  ; 82 Hz
1C7E: 42 38 FB     db   $42,$38,$FB         ; TONE_B   568      sweep -5/16 per tick  ; 165 Hz
1C81: 61 A5 FB     db   $61,$A5,$FB         ; TONE_C   421      sweep -5/16 per tick  ; 223 Hz
1C84: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
1C86: AB 00        db   $AB,$00             ; VOL_B   11         slide +0/16 every 4 ticks
1C88: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
1C8A: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1C8C: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1C8F: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1C92: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1C95: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1C98: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1C9A: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1C9C: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1C9E: 08 07        db   $08,$07             ; LOOP    7
1CA0: 04           db   $04                 ; LOOP_START
1CA1: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1CA3: ED E7 00     db   $ED,$E7,$00         ; NOISE   13         on:AB  slide +0/8 every 4 ticks
1CA6: 24 35 FB     db   $24,$35,$FB         ; TONE_A  1077      sweep -5/16 per tick  ; 87 Hz
1CA9: 42 1B FB     db   $42,$1B,$FB         ; TONE_B   539      sweep -5/16 per tick  ; 174 Hz
1CAC: 61 7D FB     db   $61,$7D,$FB         ; TONE_C   381      sweep -5/16 per tick  ; 246 Hz
1CAF: 8A 00        db   $8A,$00             ; VOL_A   10         slide +0/16 every 4 ticks
1CB1: AA 00        db   $AA,$00             ; VOL_B   10         slide +0/16 every 4 ticks
1CB3: CA 00        db   $CA,$00             ; VOL_C   10         slide +0/16 every 4 ticks
1CB5: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1CB7: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1CBA: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1CBD: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1CC0: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1CC3: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1CC5: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1CC7: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1CC9: 08 05        db   $08,$05             ; LOOP    5
1CCB: 04           db   $04                 ; LOOP_START
1CCC: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1CCE: EC E7 00     db   $EC,$E7,$00         ; NOISE   12         on:AB  slide +0/8 every 4 ticks
1CD1: 23 C0 FB     db   $23,$C0,$FB         ; TONE_A   960      sweep -5/16 per tick  ; 98 Hz
1CD4: 41 E0 FB     db   $41,$E0,$FB         ; TONE_B   480      sweep -5/16 per tick  ; 195 Hz
1CD7: 61 68 FB     db   $61,$68,$FB         ; TONE_C   360      sweep -5/16 per tick  ; 260 Hz
1CDA: 89 00        db   $89,$00             ; VOL_A   9          slide +0/16 every 4 ticks
1CDC: A9 00        db   $A9,$00             ; VOL_B   9          slide +0/16 every 4 ticks
1CDE: C9 00        db   $C9,$00             ; VOL_C   9          slide +0/16 every 4 ticks
1CE0: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1CE2: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1CE5: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1CE8: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1CEB: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1CEE: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1CF0: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1CF2: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1CF4: 08 04        db   $08,$04             ; LOOP    4
1CF6: 04           db   $04                 ; LOOP_START
1CF7: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1CF9: EB E7 00     db   $EB,$E7,$00         ; NOISE   11         on:AB  slide +0/8 every 4 ticks
1CFC: 23 57 FB     db   $23,$57,$FB         ; TONE_A   855      sweep -5/16 per tick  ; 110 Hz
1CFF: 41 A5 FB     db   $41,$A5,$FB         ; TONE_B   421      sweep -5/16 per tick  ; 223 Hz
1D02: 61 40 FB     db   $61,$40,$FB         ; TONE_C   320      sweep -5/16 per tick  ; 293 Hz
1D05: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
1D07: A8 00        db   $A8,$00             ; VOL_B   8          slide +0/16 every 4 ticks
1D09: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
1D0B: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1D0D: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1D10: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1D13: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1D16: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1D19: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1D1B: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1D1D: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1D1F: 08 03        db   $08,$03             ; LOOP    3
1D21: 04           db   $04                 ; LOOP_START
1D22: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
1D24: EA E7 00     db   $EA,$E7,$00         ; NOISE   10         on:AB  slide +0/8 every 4 ticks
1D27: 22 FA FB     db   $22,$FA,$FB         ; TONE_A   762      sweep -5/16 per tick  ; 123 Hz
1D2A: 41 7D FB     db   $41,$7D,$FB         ; TONE_B   381      sweep -5/16 per tick  ; 246 Hz
1D2D: 61 1D FB     db   $61,$1D,$FB         ; TONE_C   285      sweep -5/16 per tick  ; 329 Hz
1D30: 87 00        db   $87,$00             ; VOL_A   7          slide +0/16 every 4 ticks
1D32: A7 00        db   $A7,$00             ; VOL_B   7          slide +0/16 every 4 ticks
1D34: C7 00        db   $C7,$00             ; VOL_C   7          slide +0/16 every 4 ticks
1D36: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1D38: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1D3B: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1D3E: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1D41: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1D44: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1D46: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1D48: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1D4A: 08 02        db   $08,$02             ; LOOP    2
1D4C: 04           db   $04                 ; LOOP_START
1D4D: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1D4F: E9 E7 00     db   $E9,$E7,$00         ; NOISE   9          on:AB  slide +0/8 every 4 ticks
1D52: 22 CF FB     db   $22,$CF,$FB         ; TONE_A   719      sweep -5/16 per tick  ; 130 Hz
1D55: 41 68 FB     db   $41,$68,$FB         ; TONE_B   360      sweep -5/16 per tick  ; 260 Hz
1D58: 61 0D FB     db   $61,$0D,$FB         ; TONE_C   269      sweep -5/16 per tick  ; 349 Hz
1D5B: 86 00        db   $86,$00             ; VOL_A   6          slide +0/16 every 4 ticks
1D5D: A6 00        db   $A6,$00             ; VOL_B   6          slide +0/16 every 4 ticks
1D5F: C6 00        db   $C6,$00             ; VOL_C   6          slide +0/16 every 4 ticks
1D61: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1D63: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1D66: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1D69: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1D6C: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1D6F: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1D71: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1D73: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1D75: 08 01        db   $08,$01             ; LOOP    1
1D77: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
1D79: E8 E7 00     db   $E8,$E7,$00         ; NOISE   8          on:AB  slide +0/8 every 4 ticks
1D7C: 22 81 FB     db   $22,$81,$FB         ; TONE_A   641      sweep -5/16 per tick  ; 146 Hz
1D7F: 41 40 FB     db   $41,$40,$FB         ; TONE_B   320      sweep -5/16 per tick  ; 293 Hz
1D82: 60 F0 FB     db   $60,$F0,$FB         ; TONE_C   240      sweep -5/16 per tick  ; 391 Hz
1D85: 85 00        db   $85,$00             ; VOL_A   5          slide +0/16 every 4 ticks
1D87: A5 00        db   $A5,$00             ; VOL_B   5          slide +0/16 every 4 ticks
1D89: C5 00        db   $C5,$00             ; VOL_C   5          slide +0/16 every 4 ticks
1D8B: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
1D8D: E0 FF 00     db   $E0,$FF,$00         ; NOISE   0          on:-   slide +0/8 every 4 ticks
1D90: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
1D93: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1D96: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
1D99: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
1D9B: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1D9D: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
1D9F: 1C           db   $1C                 ; END

SFX0E_FLUSH:
; command $0E, slot $4660: stopper: silences slot $4660 (vehicle/biker)
1DA0: 1C           db   $1C                 ; END

SFX0F_HELI_ARRIVE:
; command $0F, slot $4560: helicopter arrives
1DA1: 04           db   $04                 ; LOOP_START
1DA2: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1DA4: F1 E7 00     db   $F1,$E7,$00         ; NOISE   17         on:AB  slide +0/8 every 4 ticks
1DA7: 25 01 00     db   $25,$01,$00         ; TONE_A  1281      sweep +0/16 per tick  ; 73 Hz
1DAA: 45 C0 00     db   $45,$C0,$00         ; TONE_B  1472      sweep +0/16 per tick  ; 64 Hz
1DAD: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
1DB0: 84 A0        db   $84,$A0             ; VOL_A   4          slide -96/16 every 4 ticks
1DB2: A4 A0        db   $A4,$A0             ; VOL_B   4          slide -96/16 every 4 ticks
1DB4: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
1DB6: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
1DB8: E1 F7 00     db   $E1,$F7,$00         ; NOISE   1          on:A   slide +0/8 every 4 ticks
1DBB: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
1DBE: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1DC1: 64 E6 00     db   $64,$E6,$00         ; TONE_C  1254      sweep +0/16 per tick  ; 75 Hz
1DC4: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
1DC6: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1DC8: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1DCA: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1DCC: F1 E7 00     db   $F1,$E7,$00         ; NOISE   17         on:AB  slide +0/8 every 4 ticks
1DCF: 25 01 00     db   $25,$01,$00         ; TONE_A  1281      sweep +0/16 per tick  ; 73 Hz
1DD2: 45 C0 00     db   $45,$C0,$00         ; TONE_B  1472      sweep +0/16 per tick  ; 64 Hz
1DD5: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
1DD8: 84 A0        db   $84,$A0             ; VOL_A   4          slide -96/16 every 4 ticks
1DDA: A4 A0        db   $A4,$A0             ; VOL_B   4          slide -96/16 every 4 ticks
1DDC: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
1DDE: 08 02        db   $08,$02             ; LOOP    2
1DE0: 04           db   $04                 ; LOOP_START
1DE1: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1DE3: F1 E7 00     db   $F1,$E7,$00         ; NOISE   17         on:AB  slide +0/8 every 4 ticks
1DE6: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1DE9: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1DEC: 65 01 00     db   $65,$01,$00         ; TONE_C  1281      sweep +0/16 per tick  ; 73 Hz
1DEF: 85 90        db   $85,$90             ; VOL_A   5          slide -112/16 every 4 ticks
1DF1: A5 90        db   $A5,$90             ; VOL_B   5          slide -112/16 every 4 ticks
1DF3: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1DF5: 00 07        db   $00,$07             ; WAIT    7           ; 29 ms
1DF7: E2 F7 00     db   $E2,$F7,$00         ; NOISE   2          on:A   slide +0/8 every 4 ticks
1DFA: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
1DFD: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1E00: 64 E6 00     db   $64,$E6,$00         ; TONE_C  1254      sweep +0/16 per tick  ; 75 Hz
1E03: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
1E05: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1E07: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
1E09: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1E0B: F1 E7 00     db   $F1,$E7,$00         ; NOISE   17         on:AB  slide +0/8 every 4 ticks
1E0E: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1E11: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1E14: 65 01 00     db   $65,$01,$00         ; TONE_C  1281      sweep +0/16 per tick  ; 73 Hz
1E17: 85 90        db   $85,$90             ; VOL_A   5          slide -112/16 every 4 ticks
1E19: A5 90        db   $A5,$90             ; VOL_B   5          slide -112/16 every 4 ticks
1E1B: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
1E1D: 08 03        db   $08,$03             ; LOOP    3
1E1F: 04           db   $04                 ; LOOP_START
1E20: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1E22: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
1E25: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1E28: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1E2B: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
1E2E: 86 90        db   $86,$90             ; VOL_A   6          slide -112/16 every 4 ticks
1E30: A6 90        db   $A6,$90             ; VOL_B   6          slide -112/16 every 4 ticks
1E32: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1E34: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
1E36: E3 F7 00     db   $E3,$F7,$00         ; NOISE   3          on:A   slide +0/8 every 4 ticks
1E39: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
1E3C: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1E3F: 65 01 00     db   $65,$01,$00         ; TONE_C  1281      sweep +0/16 per tick  ; 73 Hz
1E42: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
1E44: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1E46: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1E48: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1E4A: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
1E4D: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1E50: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1E53: 65 4D 00     db   $65,$4D,$00         ; TONE_C  1357      sweep +0/16 per tick  ; 69 Hz
1E56: 86 90        db   $86,$90             ; VOL_A   6          slide -112/16 every 4 ticks
1E58: A6 90        db   $A6,$90             ; VOL_B   6          slide -112/16 every 4 ticks
1E5A: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
1E5C: 08 04        db   $08,$04             ; LOOP    4
1E5E: 04           db   $04                 ; LOOP_START
1E5F: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1E61: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1E64: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1E67: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1E6A: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
1E6D: 87 80        db   $87,$80             ; VOL_A   7          slide -128/16 every 4 ticks
1E6F: A7 80        db   $A7,$80             ; VOL_B   7          slide -128/16 every 4 ticks
1E71: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1E73: 00 0A        db   $00,$0A             ; WAIT    10          ; 42 ms
1E75: E4 F7 00     db   $E4,$F7,$00         ; NOISE   4          on:A   slide +0/8 every 4 ticks
1E78: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
1E7B: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1E7E: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
1E81: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1E83: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1E85: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1E87: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1E89: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
1E8C: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1E8F: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1E92: 65 4D 00     db   $65,$4D,$00         ; TONE_C  1357      sweep +0/16 per tick  ; 69 Hz
1E95: 87 80        db   $87,$80             ; VOL_A   7          slide -128/16 every 4 ticks
1E97: A7 80        db   $A7,$80             ; VOL_B   7          slide -128/16 every 4 ticks
1E99: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1E9B: 08 05        db   $08,$05             ; LOOP    5
1E9D: 04           db   $04                 ; LOOP_START
1E9E: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1EA0: F4 E7 00     db   $F4,$E7,$00         ; NOISE   20         on:AB  slide +0/8 every 4 ticks
1EA3: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1EA6: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1EA9: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
1EAC: 87 80        db   $87,$80             ; VOL_A   7          slide -128/16 every 4 ticks
1EAE: A7 80        db   $A7,$80             ; VOL_B   7          slide -128/16 every 4 ticks
1EB0: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
1EB2: 00 0C        db   $00,$0C             ; WAIT    12          ; 50 ms
1EB4: E5 F7 00     db   $E5,$F7,$00         ; NOISE   5          on:A   slide +0/8 every 4 ticks
1EB7: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
1EBA: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1EBD: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
1EC0: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
1EC2: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1EC4: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1EC6: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1EC8: F4 E7 00     db   $F4,$E7,$00         ; NOISE   20         on:AB  slide +0/8 every 4 ticks
1ECB: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1ECE: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1ED1: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
1ED4: 87 80        db   $87,$80             ; VOL_A   7          slide -128/16 every 4 ticks
1ED6: A7 80        db   $A7,$80             ; VOL_B   7          slide -128/16 every 4 ticks
1ED8: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
1EDA: 08 05        db   $08,$05             ; LOOP    5
1EDC: 04           db   $04                 ; LOOP_START
1EDD: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1EDF: F5 E7 00     db   $F5,$E7,$00         ; NOISE   21         on:AB  slide +0/8 every 4 ticks
1EE2: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1EE5: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1EE8: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
1EEB: 88 70        db   $88,$70             ; VOL_A   8          slide +112/16 every 4 ticks
1EED: A8 70        db   $A8,$70             ; VOL_B   8          slide +112/16 every 4 ticks
1EEF: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
1EF1: 00 0E        db   $00,$0E             ; WAIT    14          ; 59 ms
1EF3: E6 F7 00     db   $E6,$F7,$00         ; NOISE   6          on:A   slide +0/8 every 4 ticks
1EF6: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
1EF9: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1EFC: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
1EFF: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1F01: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1F03: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
1F05: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1F07: F5 E7 00     db   $F5,$E7,$00         ; NOISE   21         on:AB  slide +0/8 every 4 ticks
1F0A: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1F0D: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1F10: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
1F13: 88 70        db   $88,$70             ; VOL_A   8          slide +112/16 every 4 ticks
1F15: A8 70        db   $A8,$70             ; VOL_B   8          slide +112/16 every 4 ticks
1F17: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
1F19: 08 06        db   $08,$06             ; LOOP    6
1F1B: 04           db   $04                 ; LOOP_START
1F1C: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1F1E: F6 E7 00     db   $F6,$E7,$00         ; NOISE   22         on:AB  slide +0/8 every 4 ticks
1F21: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1F24: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1F27: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
1F2A: 88 70        db   $88,$70             ; VOL_A   8          slide +112/16 every 4 ticks
1F2C: A8 70        db   $A8,$70             ; VOL_B   8          slide +112/16 every 4 ticks
1F2E: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1F30: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
1F32: E7 F7 00     db   $E7,$F7,$00         ; NOISE   7          on:A   slide +0/8 every 4 ticks
1F35: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
1F38: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1F3B: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
1F3E: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1F40: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1F42: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
1F44: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1F46: F6 E7 00     db   $F6,$E7,$00         ; NOISE   22         on:AB  slide +0/8 every 4 ticks
1F49: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1F4C: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1F4F: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
1F52: 88 70        db   $88,$70             ; VOL_A   8          slide +112/16 every 4 ticks
1F54: A8 70        db   $A8,$70             ; VOL_B   8          slide +112/16 every 4 ticks
1F56: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
1F58: 08 06        db   $08,$06             ; LOOP    6
1F5A: 04           db   $04                 ; LOOP_START
1F5B: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1F5D: F7 E7 00     db   $F7,$E7,$00         ; NOISE   23         on:AB  slide +0/8 every 4 ticks
1F60: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1F63: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1F66: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
1F69: 89 60        db   $89,$60             ; VOL_A   9          slide +96/16 every 4 ticks
1F6B: A9 60        db   $A9,$60             ; VOL_B   9          slide +96/16 every 4 ticks
1F6D: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1F6F: 00 13        db   $00,$13             ; WAIT    19          ; 80 ms
1F71: E8 F7 00     db   $E8,$F7,$00         ; NOISE   8          on:A   slide +0/8 every 4 ticks
1F74: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
1F77: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1F7A: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
1F7D: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1F7F: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1F81: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
1F83: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1F85: F7 E7 00     db   $F7,$E7,$00         ; NOISE   23         on:AB  slide +0/8 every 4 ticks
1F88: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1F8B: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1F8E: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
1F91: 89 60        db   $89,$60             ; VOL_A   9          slide +96/16 every 4 ticks
1F93: A9 60        db   $A9,$60             ; VOL_B   9          slide +96/16 every 4 ticks
1F95: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1F97: 08 07        db   $08,$07             ; LOOP    7
1F99: 04           db   $04                 ; LOOP_START
1F9A: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1F9C: F7 E7 00     db   $F7,$E7,$00         ; NOISE   23         on:AB  slide +0/8 every 4 ticks
1F9F: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1FA2: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1FA5: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
1FA8: 89 60        db   $89,$60             ; VOL_A   9          slide +96/16 every 4 ticks
1FAA: A9 60        db   $A9,$60             ; VOL_B   9          slide +96/16 every 4 ticks
1FAC: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1FAE: 00 14        db   $00,$14             ; WAIT    20          ; 84 ms
1FB0: E9 F7 00     db   $E9,$F7,$00         ; NOISE   9          on:A   slide +0/8 every 4 ticks
1FB3: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
1FB6: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1FB9: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
1FBC: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
1FBE: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1FC0: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1FC2: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1FC4: F7 E7 00     db   $F7,$E7,$00         ; NOISE   23         on:AB  slide +0/8 every 4 ticks
1FC7: 2F FF 10     db   $2F,$FF,$10         ; TONE_A  (keep)     sweep +16/16 per tick
1FCA: 4F FF 10     db   $4F,$FF,$10         ; TONE_B  (keep)     sweep +16/16 per tick
1FCD: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
1FD0: 89 60        db   $89,$60             ; VOL_A   9          slide +96/16 every 4 ticks
1FD2: A9 60        db   $A9,$60             ; VOL_B   9          slide +96/16 every 4 ticks
1FD4: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1FD6: 08 07        db   $08,$07             ; LOOP    7
1FD8: 1C           db   $1C                 ; END

SFX10_HELI_LAND:
; command $10, slot $4560: helicopter landing, loops
L1FD9:
1FD9: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
1FDB: F8 E7 00     db   $F8,$E7,$00         ; NOISE   24         on:AB  slide +0/8 every 4 ticks
1FDE: 25 F4 00     db   $25,$F4,$00         ; TONE_A  1524      sweep +0/16 per tick  ; 62 Hz
1FE1: 47 4A 00     db   $47,$4A,$00         ; TONE_B  1866      sweep +0/16 per tick  ; 50 Hz
1FE4: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
1FE7: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
1FE9: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
1FEB: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
1FED: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
1FEF: EA F7 00     db   $EA,$F7,$00         ; NOISE   10         on:A   slide +0/8 every 4 ticks
1FF2: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
1FF5: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
1FF8: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
1FFB: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
1FFD: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
1FFF: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
2001: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2003: F8 E7 00     db   $F8,$E7,$00         ; NOISE   24         on:AB  slide +0/8 every 4 ticks
2006: 25 F4 00     db   $25,$F4,$00         ; TONE_A  1524      sweep +0/16 per tick  ; 62 Hz
2009: 47 4A 00     db   $47,$4A,$00         ; TONE_B  1866      sweep +0/16 per tick  ; 50 Hz
200C: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
200F: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
2011: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
2013: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
2015: 0C D9 1F     db   $0C,$D9,$1F         ; JUMP    L1FD9
2018: 1C           db   $1C                 ; END never reached (after a jump)

SFX11_HELI_LIFT:
; command $11, slot $4560: helicopter lifts off into the distance
2019: 04           db   $04                 ; LOOP_START
201A: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
201C: F8 E7 00     db   $F8,$E7,$00         ; NOISE   24         on:AB  slide +0/8 every 4 ticks
201F: 25 F4 00     db   $25,$F4,$00         ; TONE_A  1524      sweep +0/16 per tick  ; 62 Hz
2022: 47 4A 00     db   $47,$4A,$00         ; TONE_B  1866      sweep +0/16 per tick  ; 50 Hz
2025: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
2028: 8A 50        db   $8A,$50             ; VOL_A   10         slide +80/16 every 4 ticks
202A: AA 50        db   $AA,$50             ; VOL_B   10         slide +80/16 every 4 ticks
202C: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
202E: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
2030: EA F7 00     db   $EA,$F7,$00         ; NOISE   10         on:A   slide +0/8 every 4 ticks
2033: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
2036: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2039: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
203C: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
203E: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
2040: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
2042: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2044: F8 E7 00     db   $F8,$E7,$00         ; NOISE   24         on:AB  slide +0/8 every 4 ticks
2047: 25 F4 00     db   $25,$F4,$00         ; TONE_A  1524      sweep +0/16 per tick  ; 62 Hz
204A: 47 4A 00     db   $47,$4A,$00         ; TONE_B  1866      sweep +0/16 per tick  ; 50 Hz
204D: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
2050: 8A 50        db   $8A,$50             ; VOL_A   10         slide +80/16 every 4 ticks
2052: AA 50        db   $AA,$50             ; VOL_B   10         slide +80/16 every 4 ticks
2054: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
2056: 08 01        db   $08,$01             ; LOOP    1
2058: 04           db   $04                 ; LOOP_START
2059: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
205B: F7 E7 00     db   $F7,$E7,$00         ; NOISE   23         on:AB  slide +0/8 every 4 ticks
205E: 25 F4 F0     db   $25,$F4,$F0         ; TONE_A  1524      sweep -16/16 per tick  ; 62 Hz
2061: 47 4A F0     db   $47,$4A,$F0         ; TONE_B  1866      sweep -16/16 per tick  ; 50 Hz
2064: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
2067: 89 60        db   $89,$60             ; VOL_A   9          slide +96/16 every 4 ticks
2069: A9 60        db   $A9,$60             ; VOL_B   9          slide +96/16 every 4 ticks
206B: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
206D: 00 14        db   $00,$14             ; WAIT    20          ; 84 ms
206F: E9 F7 00     db   $E9,$F7,$00         ; NOISE   9          on:A   slide +0/8 every 4 ticks
2072: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
2075: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2078: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
207B: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
207D: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
207F: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
2081: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2083: F7 E7 00     db   $F7,$E7,$00         ; NOISE   23         on:AB  slide +0/8 every 4 ticks
2086: 25 F4 F0     db   $25,$F4,$F0         ; TONE_A  1524      sweep -16/16 per tick  ; 62 Hz
2089: 47 4A F0     db   $47,$4A,$F0         ; TONE_B  1866      sweep -16/16 per tick  ; 50 Hz
208C: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
208F: 89 60        db   $89,$60             ; VOL_A   9          slide +96/16 every 4 ticks
2091: A9 60        db   $A9,$60             ; VOL_B   9          slide +96/16 every 4 ticks
2093: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
2095: 08 02        db   $08,$02             ; LOOP    2
2097: 04           db   $04                 ; LOOP_START
2098: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
209A: F7 E7 00     db   $F7,$E7,$00         ; NOISE   23         on:AB  slide +0/8 every 4 ticks
209D: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
20A0: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
20A3: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
20A6: 89 60        db   $89,$60             ; VOL_A   9          slide +96/16 every 4 ticks
20A8: A9 60        db   $A9,$60             ; VOL_B   9          slide +96/16 every 4 ticks
20AA: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
20AC: 00 13        db   $00,$13             ; WAIT    19          ; 80 ms
20AE: E8 F7 00     db   $E8,$F7,$00         ; NOISE   8          on:A   slide +0/8 every 4 ticks
20B1: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
20B4: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
20B7: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
20BA: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
20BC: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
20BE: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
20C0: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
20C2: F7 E7 00     db   $F7,$E7,$00         ; NOISE   23         on:AB  slide +0/8 every 4 ticks
20C5: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
20C8: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
20CB: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
20CE: 89 60        db   $89,$60             ; VOL_A   9          slide +96/16 every 4 ticks
20D0: A9 60        db   $A9,$60             ; VOL_B   9          slide +96/16 every 4 ticks
20D2: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
20D4: 08 02        db   $08,$02             ; LOOP    2
20D6: 04           db   $04                 ; LOOP_START
20D7: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
20D9: F6 E7 00     db   $F6,$E7,$00         ; NOISE   22         on:AB  slide +0/8 every 4 ticks
20DC: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
20DF: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
20E2: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
20E5: 88 70        db   $88,$70             ; VOL_A   8          slide +112/16 every 4 ticks
20E7: A8 70        db   $A8,$70             ; VOL_B   8          slide +112/16 every 4 ticks
20E9: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
20EB: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
20ED: E7 F7 00     db   $E7,$F7,$00         ; NOISE   7          on:A   slide +0/8 every 4 ticks
20F0: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
20F3: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
20F6: 65 F4 00     db   $65,$F4,$00         ; TONE_C  1524      sweep +0/16 per tick  ; 62 Hz
20F9: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
20FB: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
20FD: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
20FF: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2101: F6 E7 00     db   $F6,$E7,$00         ; NOISE   22         on:AB  slide +0/8 every 4 ticks
2104: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
2107: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
210A: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
210D: 88 70        db   $88,$70             ; VOL_A   8          slide +112/16 every 4 ticks
210F: A8 70        db   $A8,$70             ; VOL_B   8          slide +112/16 every 4 ticks
2111: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
2113: 08 03        db   $08,$03             ; LOOP    3
2115: 04           db   $04                 ; LOOP_START
2116: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2118: F5 E7 00     db   $F5,$E7,$00         ; NOISE   21         on:AB  slide +0/8 every 4 ticks
211B: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
211E: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
2121: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
2124: 88 70        db   $88,$70             ; VOL_A   8          slide +112/16 every 4 ticks
2126: A8 70        db   $A8,$70             ; VOL_B   8          slide +112/16 every 4 ticks
2128: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
212A: 00 0E        db   $00,$0E             ; WAIT    14          ; 59 ms
212C: E6 F7 00     db   $E6,$F7,$00         ; NOISE   6          on:A   slide +0/8 every 4 ticks
212F: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
2132: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2135: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
2138: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
213A: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
213C: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
213E: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2140: F5 E7 00     db   $F5,$E7,$00         ; NOISE   21         on:AB  slide +0/8 every 4 ticks
2143: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
2146: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
2149: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
214C: 88 70        db   $88,$70             ; VOL_A   8          slide +112/16 every 4 ticks
214E: A8 70        db   $A8,$70             ; VOL_B   8          slide +112/16 every 4 ticks
2150: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
2152: 08 03        db   $08,$03             ; LOOP    3
2154: 04           db   $04                 ; LOOP_START
2155: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2157: F4 E7 00     db   $F4,$E7,$00         ; NOISE   20         on:AB  slide +0/8 every 4 ticks
215A: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
215D: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
2160: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
2163: 87 80        db   $87,$80             ; VOL_A   7          slide -128/16 every 4 ticks
2165: A7 80        db   $A7,$80             ; VOL_B   7          slide -128/16 every 4 ticks
2167: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
2169: 00 0C        db   $00,$0C             ; WAIT    12          ; 50 ms
216B: E5 F7 00     db   $E5,$F7,$00         ; NOISE   5          on:A   slide +0/8 every 4 ticks
216E: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
2171: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2174: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
2177: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
2179: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
217B: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
217D: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
217F: F4 E7 00     db   $F4,$E7,$00         ; NOISE   20         on:AB  slide +0/8 every 4 ticks
2182: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
2185: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
2188: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
218B: 87 80        db   $87,$80             ; VOL_A   7          slide -128/16 every 4 ticks
218D: A7 80        db   $A7,$80             ; VOL_B   7          slide -128/16 every 4 ticks
218F: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
2191: 08 04        db   $08,$04             ; LOOP    4
2193: 04           db   $04                 ; LOOP_START
2194: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2196: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
2199: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
219C: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
219F: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
21A2: 87 80        db   $87,$80             ; VOL_A   7          slide -128/16 every 4 ticks
21A4: A7 80        db   $A7,$80             ; VOL_B   7          slide -128/16 every 4 ticks
21A6: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
21A8: 00 0A        db   $00,$0A             ; WAIT    10          ; 42 ms
21AA: E4 F7 00     db   $E4,$F7,$00         ; NOISE   4          on:A   slide +0/8 every 4 ticks
21AD: 20 14 00     db   $20,$14,$00         ; TONE_A    20      sweep +0/16 per tick  ; 4688 Hz
21B0: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
21B3: 65 9E 00     db   $65,$9E,$00         ; TONE_C  1438      sweep +0/16 per tick  ; 65 Hz
21B6: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
21B8: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
21BA: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
21BC: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
21BE: F3 E7 00     db   $F3,$E7,$00         ; NOISE   19         on:AB  slide +0/8 every 4 ticks
21C1: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
21C4: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
21C7: 65 4D 00     db   $65,$4D,$00         ; TONE_C  1357      sweep +0/16 per tick  ; 69 Hz
21CA: 87 80        db   $87,$80             ; VOL_A   7          slide -128/16 every 4 ticks
21CC: A7 80        db   $A7,$80             ; VOL_B   7          slide -128/16 every 4 ticks
21CE: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
21D0: 08 04        db   $08,$04             ; LOOP    4
21D2: 04           db   $04                 ; LOOP_START
21D3: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
21D5: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
21D8: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
21DB: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
21DE: 65 7D 00     db   $65,$7D,$00         ; TONE_C  1405      sweep +0/16 per tick  ; 67 Hz
21E1: 86 90        db   $86,$90             ; VOL_A   6          slide -112/16 every 4 ticks
21E3: A6 90        db   $A6,$90             ; VOL_B   6          slide -112/16 every 4 ticks
21E5: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
21E7: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
21E9: E3 F7 00     db   $E3,$F7,$00         ; NOISE   3          on:A   slide +0/8 every 4 ticks
21EC: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
21EF: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
21F2: 65 01 00     db   $65,$01,$00         ; TONE_C  1281      sweep +0/16 per tick  ; 73 Hz
21F5: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
21F7: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
21F9: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
21FB: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
21FD: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
2200: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
2203: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
2206: 65 4D 00     db   $65,$4D,$00         ; TONE_C  1357      sweep +0/16 per tick  ; 69 Hz
2209: 86 90        db   $86,$90             ; VOL_A   6          slide -112/16 every 4 ticks
220B: A6 90        db   $A6,$90             ; VOL_B   6          slide -112/16 every 4 ticks
220D: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
220F: 08 05        db   $08,$05             ; LOOP    5
2211: 04           db   $04                 ; LOOP_START
2212: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2214: F1 E7 00     db   $F1,$E7,$00         ; NOISE   17         on:AB  slide +0/8 every 4 ticks
2217: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
221A: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
221D: 65 01 00     db   $65,$01,$00         ; TONE_C  1281      sweep +0/16 per tick  ; 73 Hz
2220: 85 90        db   $85,$90             ; VOL_A   5          slide -112/16 every 4 ticks
2222: A5 90        db   $A5,$90             ; VOL_B   5          slide -112/16 every 4 ticks
2224: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
2226: 00 07        db   $00,$07             ; WAIT    7           ; 29 ms
2228: E2 F7 00     db   $E2,$F7,$00         ; NOISE   2          on:A   slide +0/8 every 4 ticks
222B: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
222E: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2231: 64 E6 00     db   $64,$E6,$00         ; TONE_C  1254      sweep +0/16 per tick  ; 75 Hz
2234: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
2236: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
2238: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
223A: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
223C: F1 E7 00     db   $F1,$E7,$00         ; NOISE   17         on:AB  slide +0/8 every 4 ticks
223F: 2F FF F0     db   $2F,$FF,$F0         ; TONE_A  (keep)     sweep -16/16 per tick
2242: 4F FF F0     db   $4F,$FF,$F0         ; TONE_B  (keep)     sweep -16/16 per tick
2245: 65 01 00     db   $65,$01,$00         ; TONE_C  1281      sweep +0/16 per tick  ; 73 Hz
2248: 85 90        db   $85,$90             ; VOL_A   5          slide -112/16 every 4 ticks
224A: A5 90        db   $A5,$90             ; VOL_B   5          slide -112/16 every 4 ticks
224C: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
224E: 08 05        db   $08,$05             ; LOOP    5
2250: 04           db   $04                 ; LOOP_START
2251: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2253: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
2256: 2F FF FB     db   $2F,$FF,$FB         ; TONE_A  (keep)     sweep -5/16 per tick
2259: 4F FF FB     db   $4F,$FF,$FB         ; TONE_B  (keep)     sweep -5/16 per tick
225C: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
225F: 84 A0        db   $84,$A0             ; VOL_A   4          slide -96/16 every 4 ticks
2261: A4 A0        db   $A4,$A0             ; VOL_B   4          slide -96/16 every 4 ticks
2263: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
2265: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
2267: E1 F7 00     db   $E1,$F7,$00         ; NOISE   1          on:A   slide +0/8 every 4 ticks
226A: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
226D: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2270: 64 E6 00     db   $64,$E6,$00         ; TONE_C  1254      sweep +0/16 per tick  ; 75 Hz
2273: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
2275: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
2277: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
2279: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
227B: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
227E: 2F FF FB     db   $2F,$FF,$FB         ; TONE_A  (keep)     sweep -5/16 per tick
2281: 4F FF FB     db   $4F,$FF,$FB         ; TONE_B  (keep)     sweep -5/16 per tick
2284: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
2287: 84 A0        db   $84,$A0             ; VOL_A   4          slide -96/16 every 4 ticks
2289: A4 A0        db   $A4,$A0             ; VOL_B   4          slide -96/16 every 4 ticks
228B: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
228D: 08 05        db   $08,$05             ; LOOP    5
228F: 04           db   $04                 ; LOOP_START
2290: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2292: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
2295: 2F FF FB     db   $2F,$FF,$FB         ; TONE_A  (keep)     sweep -5/16 per tick
2298: 4F FF FB     db   $4F,$FF,$FB         ; TONE_B  (keep)     sweep -5/16 per tick
229B: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
229E: 83 A0        db   $83,$A0             ; VOL_A   3          slide -96/16 every 4 ticks
22A0: A3 A0        db   $A3,$A0             ; VOL_B   3          slide -96/16 every 4 ticks
22A2: C9 00        db   $C9,$00             ; VOL_C   9          slide +0/16 every 4 ticks
22A4: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
22A6: E1 F7 00     db   $E1,$F7,$00         ; NOISE   1          on:A   slide +0/8 every 4 ticks
22A9: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
22AC: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
22AF: 64 E6 00     db   $64,$E6,$00         ; TONE_C  1254      sweep +0/16 per tick  ; 75 Hz
22B2: 89 00        db   $89,$00             ; VOL_A   9          slide +0/16 every 4 ticks
22B4: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
22B6: C9 00        db   $C9,$00             ; VOL_C   9          slide +0/16 every 4 ticks
22B8: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
22BA: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
22BD: 2F FF FB     db   $2F,$FF,$FB         ; TONE_A  (keep)     sweep -5/16 per tick
22C0: 4F FF FB     db   $4F,$FF,$FB         ; TONE_B  (keep)     sweep -5/16 per tick
22C3: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
22C6: 83 A0        db   $83,$A0             ; VOL_A   3          slide -96/16 every 4 ticks
22C8: A3 A0        db   $A3,$A0             ; VOL_B   3          slide -96/16 every 4 ticks
22CA: C9 00        db   $C9,$00             ; VOL_C   9          slide +0/16 every 4 ticks
22CC: 08 05        db   $08,$05             ; LOOP    5
22CE: 04           db   $04                 ; LOOP_START
22CF: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
22D1: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
22D4: 2F FF FB     db   $2F,$FF,$FB         ; TONE_A  (keep)     sweep -5/16 per tick
22D7: 4F FF FB     db   $4F,$FF,$FB         ; TONE_B  (keep)     sweep -5/16 per tick
22DA: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
22DD: 82 A0        db   $82,$A0             ; VOL_A   2          slide -96/16 every 4 ticks
22DF: A2 A0        db   $A2,$A0             ; VOL_B   2          slide -96/16 every 4 ticks
22E1: C7 00        db   $C7,$00             ; VOL_C   7          slide +0/16 every 4 ticks
22E3: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
22E5: E1 F7 00     db   $E1,$F7,$00         ; NOISE   1          on:A   slide +0/8 every 4 ticks
22E8: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
22EB: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
22EE: 64 E6 00     db   $64,$E6,$00         ; TONE_C  1254      sweep +0/16 per tick  ; 75 Hz
22F1: 87 00        db   $87,$00             ; VOL_A   7          slide +0/16 every 4 ticks
22F3: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
22F5: C7 00        db   $C7,$00             ; VOL_C   7          slide +0/16 every 4 ticks
22F7: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
22F9: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
22FC: 2F FF FB     db   $2F,$FF,$FB         ; TONE_A  (keep)     sweep -5/16 per tick
22FF: 4F FF FB     db   $4F,$FF,$FB         ; TONE_B  (keep)     sweep -5/16 per tick
2302: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
2305: 82 A0        db   $82,$A0             ; VOL_A   2          slide -96/16 every 4 ticks
2307: A2 A0        db   $A2,$A0             ; VOL_B   2          slide -96/16 every 4 ticks
2309: C7 00        db   $C7,$00             ; VOL_C   7          slide +0/16 every 4 ticks
230B: 08 05        db   $08,$05             ; LOOP    5
230D: 04           db   $04                 ; LOOP_START
230E: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2310: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
2313: 2F FF FB     db   $2F,$FF,$FB         ; TONE_A  (keep)     sweep -5/16 per tick
2316: 4F FF FB     db   $4F,$FF,$FB         ; TONE_B  (keep)     sweep -5/16 per tick
2319: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
231C: 81 A0        db   $81,$A0             ; VOL_A   1          slide -96/16 every 4 ticks
231E: A1 A0        db   $A1,$A0             ; VOL_B   1          slide -96/16 every 4 ticks
2320: C5 00        db   $C5,$00             ; VOL_C   5          slide +0/16 every 4 ticks
2322: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
2324: E1 F7 00     db   $E1,$F7,$00         ; NOISE   1          on:A   slide +0/8 every 4 ticks
2327: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
232A: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
232D: 64 E6 00     db   $64,$E6,$00         ; TONE_C  1254      sweep +0/16 per tick  ; 75 Hz
2330: 85 00        db   $85,$00             ; VOL_A   5          slide +0/16 every 4 ticks
2332: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
2334: C5 00        db   $C5,$00             ; VOL_C   5          slide +0/16 every 4 ticks
2336: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2338: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
233B: 2F FF FB     db   $2F,$FF,$FB         ; TONE_A  (keep)     sweep -5/16 per tick
233E: 4F FF FB     db   $4F,$FF,$FB         ; TONE_B  (keep)     sweep -5/16 per tick
2341: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
2344: 81 A0        db   $81,$A0             ; VOL_A   1          slide -96/16 every 4 ticks
2346: A1 A0        db   $A1,$A0             ; VOL_B   1          slide -96/16 every 4 ticks
2348: C5 00        db   $C5,$00             ; VOL_C   5          slide +0/16 every 4 ticks
234A: 08 05        db   $08,$05             ; LOOP    5
234C: 1C           db   $1C                 ; END

SFX12_HELI_RIDE:
; command $12, slot $4560: helicopter ride, loops
L234D:
234D: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
234F: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
2352: 25 01 00     db   $25,$01,$00         ; TONE_A  1281      sweep +0/16 per tick  ; 73 Hz
2355: 45 C0 00     db   $45,$C0,$00         ; TONE_B  1472      sweep +0/16 per tick  ; 64 Hz
2358: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
235B: 84 A0        db   $84,$A0             ; VOL_A   4          slide -96/16 every 4 ticks
235D: A4 A0        db   $A4,$A0             ; VOL_B   4          slide -96/16 every 4 ticks
235F: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
2361: 00 09        db   $00,$09             ; WAIT    9           ; 38 ms
2363: E1 F7 00     db   $E1,$F7,$00         ; NOISE   1          on:A   slide +0/8 every 4 ticks
2366: 20 11 00     db   $20,$11,$00         ; TONE_A    17      sweep +0/16 per tick  ; 5515 Hz
2369: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
236C: 64 E6 00     db   $64,$E6,$00         ; TONE_C  1254      sweep +0/16 per tick  ; 75 Hz
236F: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
2371: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
2373: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
2375: 00 06        db   $00,$06             ; WAIT    6           ; 25 ms
2377: F2 E7 00     db   $F2,$E7,$00         ; NOISE   18         on:AB  slide +0/8 every 4 ticks
237A: 25 01 00     db   $25,$01,$00         ; TONE_A  1281      sweep +0/16 per tick  ; 73 Hz
237D: 45 C0 00     db   $45,$C0,$00         ; TONE_B  1472      sweep +0/16 per tick  ; 64 Hz
2380: 64 B9 00     db   $64,$B9,$00         ; TONE_C  1209      sweep +0/16 per tick  ; 78 Hz
2383: 84 A0        db   $84,$A0             ; VOL_A   4          slide -96/16 every 4 ticks
2385: A4 A0        db   $A4,$A0             ; VOL_B   4          slide -96/16 every 4 ticks
2387: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
2389: 0C 4D 23     db   $0C,$4D,$23         ; JUMP    L234D
238C: 1C           db   $1C                 ; END never reached (after a jump)

SFX13_STOPPER:
; command $13, slot $4660: stopper: silences slot $4660
238D: 1C           db   $1C                 ; END

SFX14_KILL:
; command $14, slot $4640: enemy killed
238E: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
2390: 22 CF 90     db   $22,$CF,$90         ; TONE_A   719      sweep -112/16 per tick  ; 130 Hz
2393: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2395: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
2397: 2F FF 90     db   $2F,$FF,$90         ; TONE_A  (keep)     sweep -112/16 per tick
239A: 42 38 90     db   $42,$38,$90         ; TONE_B   568      sweep -112/16 per tick  ; 165 Hz
239D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
239F: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
23A1: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
23A3: 2F FF 90     db   $2F,$FF,$90         ; TONE_A  (keep)     sweep -112/16 per tick
23A6: 4F FF 90     db   $4F,$FF,$90         ; TONE_B  (keep)     sweep -112/16 per tick
23A9: 61 E0 90     db   $61,$E0,$90         ; TONE_C   480      sweep -112/16 per tick  ; 195 Hz
23AC: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
23AE: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
23B0: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
23B2: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
23B4: 2F FF 90     db   $2F,$FF,$90         ; TONE_A  (keep)     sweep -112/16 per tick
23B7: 4F FF 90     db   $4F,$FF,$90         ; TONE_B  (keep)     sweep -112/16 per tick
23BA: 6F FF 90     db   $6F,$FF,$90         ; TONE_C  (keep)     sweep -112/16 per tick
23BD: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
23BF: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
23C1: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
23C3: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
23C5: 2F FF 90     db   $2F,$FF,$90         ; TONE_A  (keep)     sweep -112/16 per tick
23C8: 4F FF 90     db   $4F,$FF,$90         ; TONE_B  (keep)     sweep -112/16 per tick
23CB: 6F FF 90     db   $6F,$FF,$90         ; TONE_C  (keep)     sweep -112/16 per tick
23CE: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
23D0: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
23D2: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
23D4: 00 01        db   $00,$01             ; WAIT    1           ; 4 ms
23D6: 21 68 D0     db   $21,$68,$D0         ; TONE_A   360      sweep -48/16 per tick  ; 260 Hz
23D9: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
23DB: 00 01        db   $00,$01             ; WAIT    1           ; 4 ms
23DD: 2F FF D0     db   $2F,$FF,$D0         ; TONE_A  (keep)     sweep -48/16 per tick
23E0: 41 1D D0     db   $41,$1D,$D0         ; TONE_B   285      sweep -48/16 per tick  ; 329 Hz
23E3: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
23E5: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
23E7: 00 01        db   $00,$01             ; WAIT    1           ; 4 ms
23E9: 2F FF D0     db   $2F,$FF,$D0         ; TONE_A  (keep)     sweep -48/16 per tick
23EC: 4F FF D0     db   $4F,$FF,$D0         ; TONE_B  (keep)     sweep -48/16 per tick
23EF: 60 F0 D0     db   $60,$F0,$D0         ; TONE_C   240      sweep -48/16 per tick  ; 391 Hz
23F2: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
23F4: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
23F6: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
23F8: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
23FA: 20 B4 D0     db   $20,$B4,$D0         ; TONE_A   180      sweep -48/16 per tick  ; 521 Hz
23FD: 4F FF D0     db   $4F,$FF,$D0         ; TONE_B  (keep)     sweep -48/16 per tick
2400: 6F FF 30     db   $6F,$FF,$30         ; TONE_C  (keep)     sweep +48/16 per tick
2403: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2405: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2407: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2409: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
240B: 2F FF D0     db   $2F,$FF,$D0         ; TONE_A  (keep)     sweep -48/16 per tick
240E: 40 8F D0     db   $40,$8F,$D0         ; TONE_B   143      sweep -48/16 per tick  ; 656 Hz
2411: 6F FF D0     db   $6F,$FF,$D0         ; TONE_C  (keep)     sweep -48/16 per tick
2414: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2416: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2418: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
241A: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
241C: 2F FF D0     db   $2F,$FF,$D0         ; TONE_A  (keep)     sweep -48/16 per tick
241F: 4F FF D0     db   $4F,$FF,$D0         ; TONE_B  (keep)     sweep -48/16 per tick
2422: 60 78 30     db   $60,$78,$30         ; TONE_C   120      sweep +48/16 per tick  ; 781 Hz
2425: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2427: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2429: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
242B: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
242D: 2F FF D0     db   $2F,$FF,$D0         ; TONE_A  (keep)     sweep -48/16 per tick
2430: 4F FF D0     db   $4F,$FF,$D0         ; TONE_B  (keep)     sweep -48/16 per tick
2433: 6F FF D0     db   $6F,$FF,$D0         ; TONE_C  (keep)     sweep -48/16 per tick
2436: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2438: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
243A: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
243C: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
243E: 2F FF D0     db   $2F,$FF,$D0         ; TONE_A  (keep)     sweep -48/16 per tick
2441: 4F FF D0     db   $4F,$FF,$D0         ; TONE_B  (keep)     sweep -48/16 per tick
2444: 6F FF 30     db   $6F,$FF,$30         ; TONE_C  (keep)     sweep +48/16 per tick
2447: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2449: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
244B: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
244D: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
244F: 2F FF D0     db   $2F,$FF,$D0         ; TONE_A  (keep)     sweep -48/16 per tick
2452: 4F FF D0     db   $4F,$FF,$D0         ; TONE_B  (keep)     sweep -48/16 per tick
2455: 6F FF D0     db   $6F,$FF,$D0         ; TONE_C  (keep)     sweep -48/16 per tick
2458: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
245A: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
245C: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
245E: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
2460: 20 2D B0     db   $20,$2D,$B0         ; TONE_A    45      sweep -80/16 per tick  ; 2083 Hz
2463: 40 1E B0     db   $40,$1E,$B0         ; TONE_B    30      sweep -80/16 per tick  ; 3125 Hz
2466: 60 3C B0     db   $60,$3C,$B0         ; TONE_C    60      sweep -80/16 per tick  ; 1562 Hz
2469: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
246B: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
246D: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
246F: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
2471: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
2474: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2477: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
247A: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
247C: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
247E: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
2480: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
2482: 20 2D 50     db   $20,$2D,$50         ; TONE_A    45      sweep +80/16 per tick  ; 2083 Hz
2485: 40 1E 50     db   $40,$1E,$50         ; TONE_B    30      sweep +80/16 per tick  ; 3125 Hz
2488: 60 3C 50     db   $60,$3C,$50         ; TONE_C    60      sweep +80/16 per tick  ; 1562 Hz
248B: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
248D: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
248F: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2491: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
2493: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
2496: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2499: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
249C: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
249E: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
24A0: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
24A2: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
24A4: 20 24 B0     db   $20,$24,$B0         ; TONE_A    36      sweep -80/16 per tick  ; 2604 Hz
24A7: 40 2D B0     db   $40,$2D,$B0         ; TONE_B    45      sweep -80/16 per tick  ; 2083 Hz
24AA: 60 3C B0     db   $60,$3C,$B0         ; TONE_C    60      sweep -80/16 per tick  ; 1562 Hz
24AD: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
24AF: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
24B1: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
24B3: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
24B5: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
24B8: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
24BB: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
24BE: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
24C0: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
24C2: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
24C4: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
24C6: 20 1E 50     db   $20,$1E,$50         ; TONE_A    30      sweep +80/16 per tick  ; 3125 Hz
24C9: 40 24 50     db   $40,$24,$50         ; TONE_B    36      sweep +80/16 per tick  ; 2604 Hz
24CC: 60 5A 50     db   $60,$5A,$50         ; TONE_C    90      sweep +80/16 per tick  ; 1042 Hz
24CF: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
24D1: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
24D3: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
24D5: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
24D7: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
24DA: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
24DD: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
24E0: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
24E2: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
24E4: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
24E6: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
24E8: 20 2D B0     db   $20,$2D,$B0         ; TONE_A    45      sweep -80/16 per tick  ; 2083 Hz
24EB: 40 1E B0     db   $40,$1E,$B0         ; TONE_B    30      sweep -80/16 per tick  ; 3125 Hz
24EE: 60 3C B0     db   $60,$3C,$B0         ; TONE_C    60      sweep -80/16 per tick  ; 1562 Hz
24F1: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
24F3: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
24F5: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
24F7: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
24F9: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
24FC: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
24FF: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
2502: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
2504: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
2506: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
2508: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
250A: 20 2D 50     db   $20,$2D,$50         ; TONE_A    45      sweep +80/16 per tick  ; 2083 Hz
250D: 40 1E 50     db   $40,$1E,$50         ; TONE_B    30      sweep +80/16 per tick  ; 3125 Hz
2510: 60 3C 50     db   $60,$3C,$50         ; TONE_C    60      sweep +80/16 per tick  ; 1562 Hz
2513: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2515: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2517: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2519: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
251B: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
251E: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2521: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
2524: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
2526: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
2528: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
252A: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
252C: 20 24 B0     db   $20,$24,$B0         ; TONE_A    36      sweep -80/16 per tick  ; 2604 Hz
252F: 40 2D B0     db   $40,$2D,$B0         ; TONE_B    45      sweep -80/16 per tick  ; 2083 Hz
2532: 60 3C B0     db   $60,$3C,$B0         ; TONE_C    60      sweep -80/16 per tick  ; 1562 Hz
2535: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
2537: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
2539: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
253B: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
253D: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
2540: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2543: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
2546: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
2548: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
254A: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
254C: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
254E: 20 1E 50     db   $20,$1E,$50         ; TONE_A    30      sweep +80/16 per tick  ; 3125 Hz
2551: 40 24 50     db   $40,$24,$50         ; TONE_B    36      sweep +80/16 per tick  ; 2604 Hz
2554: 60 5A 50     db   $60,$5A,$50         ; TONE_C    90      sweep +80/16 per tick  ; 1042 Hz
2557: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
2559: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
255B: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
255D: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
255F: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
2562: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2565: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
2568: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
256A: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
256C: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
256E: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
2570: 20 2D B0     db   $20,$2D,$B0         ; TONE_A    45      sweep -80/16 per tick  ; 2083 Hz
2573: 40 1E B0     db   $40,$1E,$B0         ; TONE_B    30      sweep -80/16 per tick  ; 3125 Hz
2576: 60 3C B0     db   $60,$3C,$B0         ; TONE_C    60      sweep -80/16 per tick  ; 1562 Hz
2579: 8C 00        db   $8C,$00             ; VOL_A   12         slide +0/16 every 4 ticks
257B: AC 00        db   $AC,$00             ; VOL_B   12         slide +0/16 every 4 ticks
257D: CC 00        db   $CC,$00             ; VOL_C   12         slide +0/16 every 4 ticks
257F: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
2581: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
2584: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
2587: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
258A: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
258C: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
258E: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
2590: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
2592: 20 2D 50     db   $20,$2D,$50         ; TONE_A    45      sweep +80/16 per tick  ; 2083 Hz
2595: 40 1E 50     db   $40,$1E,$50         ; TONE_B    30      sweep +80/16 per tick  ; 3125 Hz
2598: 60 3C 50     db   $60,$3C,$50         ; TONE_C    60      sweep +80/16 per tick  ; 1562 Hz
259B: 8B 00        db   $8B,$00             ; VOL_A   11         slide +0/16 every 4 ticks
259D: AB 00        db   $AB,$00             ; VOL_B   11         slide +0/16 every 4 ticks
259F: CB 00        db   $CB,$00             ; VOL_C   11         slide +0/16 every 4 ticks
25A1: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
25A3: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
25A6: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
25A9: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
25AC: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
25AE: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
25B0: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
25B2: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
25B4: 20 24 B0     db   $20,$24,$B0         ; TONE_A    36      sweep -80/16 per tick  ; 2604 Hz
25B7: 40 2D B0     db   $40,$2D,$B0         ; TONE_B    45      sweep -80/16 per tick  ; 2083 Hz
25BA: 60 3C B0     db   $60,$3C,$B0         ; TONE_C    60      sweep -80/16 per tick  ; 1562 Hz
25BD: 89 00        db   $89,$00             ; VOL_A   9          slide +0/16 every 4 ticks
25BF: A9 00        db   $A9,$00             ; VOL_B   9          slide +0/16 every 4 ticks
25C1: C9 00        db   $C9,$00             ; VOL_C   9          slide +0/16 every 4 ticks
25C3: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
25C5: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
25C8: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
25CB: 60 00 00     db   $60,$00,$00         ; TONE_C  OFF        sweep +0
25CE: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
25D0: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
25D2: C0 00        db   $C0,$00             ; VOL_C   0          slide +0/16 every 4 ticks
25D4: 00 05        db   $00,$05             ; WAIT    5           ; 21 ms
25D6: 20 1E 50     db   $20,$1E,$50         ; TONE_A    30      sweep +80/16 per tick  ; 3125 Hz
25D9: 40 24 50     db   $40,$24,$50         ; TONE_B    36      sweep +80/16 per tick  ; 2604 Hz
25DC: 60 5A 50     db   $60,$5A,$50         ; TONE_C    90      sweep +80/16 per tick  ; 1042 Hz
25DF: 88 00        db   $88,$00             ; VOL_A   8          slide +0/16 every 4 ticks
25E1: A8 00        db   $A8,$00             ; VOL_B   8          slide +0/16 every 4 ticks
25E3: C8 00        db   $C8,$00             ; VOL_C   8          slide +0/16 every 4 ticks
25E5: 1C           db   $1C                 ; END

; $25E6-$262D: not referenced by any command (leftover data)
25E6: 04 01 01 6F 73 1B 07 1A db   $04,$01,$01,$6F,$73,$1B,$07,$1A
25EE: 1D 01 07 19 16 61 6B 02 db   $1D,$01,$07,$19,$16,$61,$6B,$02
25F6: 1D 15 61 61 0C 08 17 1B db   $1D,$15,$61,$61,$0C,$08,$17,$1B
25FE: 0A 02 61 6E 01 02 04 69 db   $0A,$02,$61,$6E,$01,$02,$04,$69
2606: 79 0C 1E 04 1A 75 64 01 db   $79,$0C,$1E,$04,$1A,$75,$64,$01
260E: 16 06 75 63 0C 1F 09 0B db   $16,$06,$75,$63,$0C,$1F,$09,$0B
2616: 1B 0E 0F 1C 74 08 4B 4A db   $1B,$0E,$0F,$1C,$74,$08,$4B,$4A
261E: 09 11 08 01 0D 15 62 1B db   $09,$11,$08,$01,$0D,$15,$62,$1B
2626: 79 63 02 11 13 0C 02 06 db   $79,$63,$02,$11,$13,$0C,$02,$06

SFX15_SIREN:
; command $15, slot $4540: alarm siren, loops until $16
L262E:
262E: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
2630: 21 1D E7     db   $21,$1D,$E7         ; TONE_A   285      sweep -25/16 per tick  ; 329 Hz
2633: 81 09        db   $81,$09             ; VOL_A   1          slide +9/16 every 4 ticks
2635: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
2637: 2F FF E7     db   $2F,$FF,$E7         ; TONE_A  (keep)     sweep -25/16 per tick
263A: 41 1B E7     db   $41,$1B,$E7         ; TONE_B   283      sweep -25/16 per tick  ; 331 Hz
263D: 84 09        db   $84,$09             ; VOL_A   4          slide +9/16 every 4 ticks
263F: A1 09        db   $A1,$09             ; VOL_B   1          slide +9/16 every 4 ticks
2641: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
2643: 2F FF E7     db   $2F,$FF,$E7         ; TONE_A  (keep)     sweep -25/16 per tick
2646: 4F FF E7     db   $4F,$FF,$E7         ; TONE_B  (keep)     sweep -25/16 per tick
2649: 61 1D E7     db   $61,$1D,$E7         ; TONE_C   285      sweep -25/16 per tick  ; 329 Hz
264C: 87 09        db   $87,$09             ; VOL_A   7          slide +9/16 every 4 ticks
264E: A4 09        db   $A4,$09             ; VOL_B   4          slide +9/16 every 4 ticks
2650: C1 09        db   $C1,$09             ; VOL_C   1          slide +9/16 every 4 ticks
2652: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
2654: 2F FF E7     db   $2F,$FF,$E7         ; TONE_A  (keep)     sweep -25/16 per tick
2657: 4F FF E7     db   $4F,$FF,$E7         ; TONE_B  (keep)     sweep -25/16 per tick
265A: 6F FF E7     db   $6F,$FF,$E7         ; TONE_C  (keep)     sweep -25/16 per tick
265D: 8A 09        db   $8A,$09             ; VOL_A   10         slide +9/16 every 4 ticks
265F: A7 09        db   $A7,$09             ; VOL_B   7          slide +9/16 every 4 ticks
2661: C2 10        db   $C2,$10             ; VOL_C   2          slide +16/16 every 4 ticks
2663: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
2665: 2F FF E7     db   $2F,$FF,$E7         ; TONE_A  (keep)     sweep -25/16 per tick
2668: 4F FF E7     db   $4F,$FF,$E7         ; TONE_B  (keep)     sweep -25/16 per tick
266B: 6F FF E7     db   $6F,$FF,$E7         ; TONE_C  (keep)     sweep -25/16 per tick
266E: 8D 06        db   $8D,$06             ; VOL_A   13         slide +6/16 every 4 ticks
2670: AA 09        db   $AA,$09             ; VOL_B   10         slide +9/16 every 4 ticks
2672: C5 10        db   $C5,$10             ; VOL_C   5          slide +16/16 every 4 ticks
2674: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
2676: 2F FF 00     db   $2F,$FF,$00         ; TONE_A  (keep)     sweep +0/16 per tick
2679: 4F FF E7     db   $4F,$FF,$E7         ; TONE_B  (keep)     sweep -25/16 per tick
267C: 6F FF E7     db   $6F,$FF,$E7         ; TONE_C  (keep)     sweep -25/16 per tick
267F: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2681: AD 06        db   $AD,$06             ; VOL_B   13         slide +6/16 every 4 ticks
2683: C8 10        db   $C8,$10             ; VOL_C   8          slide +16/16 every 4 ticks
2685: 00 15        db   $00,$15             ; WAIT    21          ; 88 ms
2687: 2F FF 00     db   $2F,$FF,$00         ; TONE_A  (keep)     sweep +0/16 per tick
268A: 4F FF 00     db   $4F,$FF,$00         ; TONE_B  (keep)     sweep +0/16 per tick
268D: 6F FF E7     db   $6F,$FF,$E7         ; TONE_C  (keep)     sweep -25/16 per tick
2690: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2692: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2694: CB 0C        db   $CB,$0C             ; VOL_C   11         slide +12/16 every 4 ticks
2696: 00 01        db   $00,$01             ; WAIT    1           ; 4 ms
2698: 2F FF 00     db   $2F,$FF,$00         ; TONE_A  (keep)     sweep +0/16 per tick
269B: 4F FF 01     db   $4F,$FF,$01         ; TONE_B  (keep)     sweep +1/16 per tick
269E: 6F FF 01     db   $6F,$FF,$01         ; TONE_C  (keep)     sweep +1/16 per tick
26A1: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
26A3: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
26A5: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
26A7: 0C 2E 26     db   $0C,$2E,$26         ; JUMP    L262E
26AA: 1C           db   $1C                 ; END never reached (after a jump)

SFX16_STOP_SIREN:
; command $16, slot $4540: stopper: silences slot $4540 (siren)
26AB: 1C           db   $1C                 ; END

SFX17_STOPPER:
; command $17, slot $4560: stopper: silences slot $4560 (heli/credit slot)
26AC: 1C           db   $1C                 ; END

SFX18_AMMO:
; command $18, slot $4560: pickup collected
26AD: 04           db   $04                 ; LOOP_START
26AE: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
26B0: E1 E7 10     db   $E1,$E7,$10         ; NOISE   1          on:AB  slide +16/8 every 4 ticks
26B3: 20 16 EB     db   $20,$16,$EB         ; TONE_A    22      sweep -21/16 per tick  ; 4261 Hz
26B6: 40 2D EB     db   $40,$2D,$EB         ; TONE_B    45      sweep -21/16 per tick  ; 2083 Hz
26B9: 60 3C EB     db   $60,$3C,$EB         ; TONE_C    60      sweep -21/16 per tick  ; 1562 Hz
26BC: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
26BE: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
26C0: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
26C2: 08 06        db   $08,$06             ; LOOP    6
26C4: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
26C6: E5 F7 05     db   $E5,$F7,$05         ; NOISE   5          on:A   slide +5/8 every 4 ticks
26C9: 20 16 CB     db   $20,$16,$CB         ; TONE_A    22      sweep -53/16 per tick  ; 4261 Hz
26CC: 40 2D CB     db   $40,$2D,$CB         ; TONE_B    45      sweep -53/16 per tick  ; 2083 Hz
26CF: 60 3C CB     db   $60,$3C,$CB         ; TONE_C    60      sweep -53/16 per tick  ; 1562 Hz
26D2: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
26D4: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
26D6: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
26D8: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
26DA: E7 F7 04     db   $E7,$F7,$04         ; NOISE   7          on:A   slide +4/8 every 4 ticks
26DD: 20 16 EB     db   $20,$16,$EB         ; TONE_A    22      sweep -21/16 per tick  ; 4261 Hz
26E0: 40 2D EB     db   $40,$2D,$EB         ; TONE_B    45      sweep -21/16 per tick  ; 2083 Hz
26E3: 60 3C EB     db   $60,$3C,$EB         ; TONE_C    60      sweep -21/16 per tick  ; 1562 Hz
26E6: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
26E8: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
26EA: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
26EC: 00 03        db   $00,$03             ; WAIT    3           ; 13 ms
26EE: E9 F7 FB     db   $E9,$F7,$FB         ; NOISE   9          on:A   slide -5/8 every 4 ticks
26F1: 20 1A EB     db   $20,$1A,$EB         ; TONE_A    26      sweep -21/16 per tick  ; 3606 Hz
26F4: 40 16 EB     db   $40,$16,$EB         ; TONE_B    22      sweep -21/16 per tick  ; 4261 Hz
26F7: 60 14 EB     db   $60,$14,$EB         ; TONE_C    20      sweep -21/16 per tick  ; 4688 Hz
26FA: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
26FC: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
26FE: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2700: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
2702: EB F7 FC     db   $EB,$F7,$FC         ; NOISE   11         on:A   slide -4/8 every 4 ticks
2705: 20 1A EB     db   $20,$1A,$EB         ; TONE_A    26      sweep -21/16 per tick  ; 3606 Hz
2708: 40 16 EB     db   $40,$16,$EB         ; TONE_B    22      sweep -21/16 per tick  ; 4261 Hz
270B: 60 14 EB     db   $60,$14,$EB         ; TONE_C    20      sweep -21/16 per tick  ; 4688 Hz
270E: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2710: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2712: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2714: 04           db   $04                 ; LOOP_START
2715: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
2717: F7 F7 00     db   $F7,$F7,$00         ; NOISE   23         on:A   slide +0/8 every 4 ticks
271A: 20 5A EB     db   $20,$5A,$EB         ; TONE_A    90      sweep -21/16 per tick  ; 1042 Hz
271D: 40 35 EB     db   $40,$35,$EB         ; TONE_B    53      sweep -21/16 per tick  ; 1769 Hz
2720: 60 16 EB     db   $60,$16,$EB         ; TONE_C    22      sweep -21/16 per tick  ; 4261 Hz
2723: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2725: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2727: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2729: 08 04        db   $08,$04             ; LOOP    4
272B: 00 0A        db   $00,$0A             ; WAIT    10          ; 42 ms
272D: F7 E7 06     db   $F7,$E7,$06         ; NOISE   23         on:AB  slide +6/8 every 4 ticks
2730: 20 35 FB     db   $20,$35,$FB         ; TONE_A    53      sweep -5/16 per tick  ; 1769 Hz
2733: 40 1A FB     db   $40,$1A,$FB         ; TONE_B    26      sweep -5/16 per tick  ; 3606 Hz
2736: 60 07 FB     db   $60,$07,$FB         ; TONE_C     7      sweep -5/16 per tick  ; 13393 Hz
2739: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
273B: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
273D: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
273F: 00 0C        db   $00,$0C             ; WAIT    12          ; 50 ms
2741: EF F7 FE     db   $EF,$F7,$FE         ; NOISE   15         on:A   slide -2/8 every 4 ticks
2744: 20 3C FB     db   $20,$3C,$FB         ; TONE_A    60      sweep -5/16 per tick  ; 1562 Hz
2747: 40 1E FB     db   $40,$1E,$FB         ; TONE_B    30      sweep -5/16 per tick  ; 3125 Hz
274A: 60 0D FB     db   $60,$0D,$FB         ; TONE_C    13      sweep -5/16 per tick  ; 7212 Hz
274D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
274F: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2751: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2753: 00 0E        db   $00,$0E             ; WAIT    14          ; 59 ms
2755: EB F7 FE     db   $EB,$F7,$FE         ; NOISE   11         on:A   slide -2/8 every 4 ticks
2758: 20 30 FB     db   $20,$30,$FB         ; TONE_A    48      sweep -5/16 per tick  ; 1953 Hz
275B: 40 16 FB     db   $40,$16,$FB         ; TONE_B    22      sweep -5/16 per tick  ; 4261 Hz
275E: 60 0D FB     db   $60,$0D,$FB         ; TONE_C    13      sweep -5/16 per tick  ; 7212 Hz
2761: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2763: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2765: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2767: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
2769: E7 F7 FE     db   $E7,$F7,$FE         ; NOISE   7          on:A   slide -2/8 every 4 ticks
276C: 20 30 FB     db   $20,$30,$FB         ; TONE_A    48      sweep -5/16 per tick  ; 1953 Hz
276F: 40 16 FB     db   $40,$16,$FB         ; TONE_B    22      sweep -5/16 per tick  ; 4261 Hz
2772: 60 0D FB     db   $60,$0D,$FB         ; TONE_C    13      sweep -5/16 per tick  ; 7212 Hz
2775: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2777: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2779: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
277B: 1C           db   $1C                 ; END

SFX19_FLUSH1:
; command $19, slot $4560: stopper: silences slot $4560 (cuts credit/extra life/heli)
277C: 1C           db   $1C                 ; END

SFX1A_CREDIT:
; command $1A, slot $4560: coin inserted
277D: 04           db   $04                 ; LOOP_START
277E: 00 02        db   $00,$02             ; WAIT    2           ; 8 ms
2780: 20 07 70     db   $20,$07,$70         ; TONE_A     7      sweep +112/16 per tick  ; 13393 Hz
2783: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2785: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
2787: 20 1E 70     db   $20,$1E,$70         ; TONE_A    30      sweep +112/16 per tick  ; 3125 Hz
278A: 40 07 70     db   $40,$07,$70         ; TONE_B     7      sweep +112/16 per tick  ; 13393 Hz
278D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
278F: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
2791: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
2793: E1 EF 12     db   $E1,$EF,$12         ; NOISE   1          on:B   slide +18/8 every 4 ticks
2796: 20 2D FB     db   $20,$2D,$FB         ; TONE_A    45      sweep -5/16 per tick  ; 2083 Hz
2799: 40 1E 70     db   $40,$1E,$70         ; TONE_B    30      sweep +112/16 per tick  ; 3125 Hz
279C: 60 07 70     db   $60,$07,$70         ; TONE_C     7      sweep +112/16 per tick  ; 13393 Hz
279F: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
27A1: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
27A3: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
27A5: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
27A7: E1 EF 12     db   $E1,$EF,$12         ; NOISE   1          on:B   slide +18/8 every 4 ticks
27AA: 20 24 FB     db   $20,$24,$FB         ; TONE_A    36      sweep -5/16 per tick  ; 2604 Hz
27AD: 40 2D FB     db   $40,$2D,$FB         ; TONE_B    45      sweep -5/16 per tick  ; 2083 Hz
27B0: 60 1E 70     db   $60,$1E,$70         ; TONE_C    30      sweep +112/16 per tick  ; 3125 Hz
27B3: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
27B5: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
27B7: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
27B9: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
27BB: E1 EF 12     db   $E1,$EF,$12         ; NOISE   1          on:B   slide +18/8 every 4 ticks
27BE: 20 1E FB     db   $20,$1E,$FB         ; TONE_A    30      sweep -5/16 per tick  ; 3125 Hz
27C1: 40 24 FB     db   $40,$24,$FB         ; TONE_B    36      sweep -5/16 per tick  ; 2604 Hz
27C4: 60 2D FB     db   $60,$2D,$FB         ; TONE_C    45      sweep -5/16 per tick  ; 2083 Hz
27C7: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
27C9: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
27CB: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
27CD: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
27CF: E1 EF 12     db   $E1,$EF,$12         ; NOISE   1          on:B   slide +18/8 every 4 ticks
27D2: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
27D5: 40 1E FB     db   $40,$1E,$FB         ; TONE_B    30      sweep -5/16 per tick  ; 3125 Hz
27D8: 60 24 FB     db   $60,$24,$FB         ; TONE_C    36      sweep -5/16 per tick  ; 2604 Hz
27DB: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
27DD: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
27DF: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
27E1: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
27E3: E1 DF 12     db   $E1,$DF,$12         ; NOISE   1          on:C   slide +18/8 every 4 ticks
27E6: 20 00 00     db   $20,$00,$00         ; TONE_A  OFF        sweep +0
27E9: 40 00 00     db   $40,$00,$00         ; TONE_B  OFF        sweep +0
27EC: 60 1E FB     db   $60,$1E,$FB         ; TONE_C    30      sweep -5/16 per tick  ; 3125 Hz
27EF: 80 00        db   $80,$00             ; VOL_A   0          slide +0/16 every 4 ticks
27F1: A0 00        db   $A0,$00             ; VOL_B   0          slide +0/16 every 4 ticks
27F3: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
27F5: 08 03        db   $08,$03             ; LOOP    3
27F7: 00 04        db   $00,$04             ; WAIT    4           ; 17 ms
27F9: E1 DF 04     db   $E1,$DF,$04         ; NOISE   1          on:C   slide +4/8 every 4 ticks
27FC: 23 57 90     db   $23,$57,$90         ; TONE_A   855      sweep -112/16 per tick  ; 110 Hz
27FF: 43 C0 90     db   $43,$C0,$90         ; TONE_B   960      sweep -112/16 per tick  ; 98 Hz
2802: 62 CF 90     db   $62,$CF,$90         ; TONE_C   719      sweep -112/16 per tick  ; 130 Hz
2805: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
2807: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2809: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
280B: 00 08        db   $00,$08             ; WAIT    8           ; 34 ms
280D: E3 DF 03     db   $E3,$DF,$03         ; NOISE   3          on:C   slide +3/8 every 4 ticks
2810: 21 A5 B0     db   $21,$A5,$B0         ; TONE_A   421      sweep -80/16 per tick  ; 223 Hz
2813: 41 E0 B0     db   $41,$E0,$B0         ; TONE_B   480      sweep -80/16 per tick  ; 195 Hz
2816: 65 9E B0     db   $65,$9E,$B0         ; TONE_C  1438      sweep -80/16 per tick  ; 65 Hz
2819: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
281B: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
281D: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
281F: 00 12        db   $00,$12             ; WAIT    18          ; 75 ms
2821: E6 CF 00     db   $E6,$CF,$00         ; NOISE   6          on:BC  slide +0/8 every 4 ticks
2824: 20 8F 70     db   $20,$8F,$70         ; TONE_A   143      sweep +112/16 per tick  ; 656 Hz
2827: 40 50 70     db   $40,$50,$70         ; TONE_B    80      sweep +112/16 per tick  ; 1172 Hz
282A: 65 9E 70     db   $65,$9E,$70         ; TONE_C  1438      sweep +112/16 per tick  ; 65 Hz
282D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
282F: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2831: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2833: 00 20        db   $00,$20             ; WAIT    32          ; 134 ms
2835: E8 CF 00     db   $E8,$CF,$00         ; NOISE   8          on:BC  slide +0/8 every 4 ticks
2838: 20 87 70     db   $20,$87,$70         ; TONE_A   135      sweep +112/16 per tick  ; 694 Hz
283B: 40 47 70     db   $40,$47,$70         ; TONE_B    71      sweep +112/16 per tick  ; 1320 Hz
283E: 65 01 70     db   $65,$01,$70         ; TONE_C  1281      sweep +112/16 per tick  ; 73 Hz
2841: 8E 00        db   $8E,$00             ; VOL_A   14         slide +0/16 every 4 ticks
2843: AE 00        db   $AE,$00             ; VOL_B   14         slide +0/16 every 4 ticks
2845: CE 00        db   $CE,$00             ; VOL_C   14         slide +0/16 every 4 ticks
2847: 00 28        db   $00,$28             ; WAIT    40          ; 168 ms
2849: EB C7 00     db   $EB,$C7,$00         ; NOISE   11         on:ABC slide +0/8 every 4 ticks
284C: 20 8F 70     db   $20,$8F,$70         ; TONE_A   143      sweep +112/16 per tick  ; 656 Hz
284F: 40 50 70     db   $40,$50,$70         ; TONE_B    80      sweep +112/16 per tick  ; 1172 Hz
2852: 64 75 70     db   $64,$75,$70         ; TONE_C  1141      sweep +112/16 per tick  ; 82 Hz
2855: 8D 00        db   $8D,$00             ; VOL_A   13         slide +0/16 every 4 ticks
2857: AD 00        db   $AD,$00             ; VOL_B   13         slide +0/16 every 4 ticks
2859: CD 00        db   $CD,$00             ; VOL_C   13         slide +0/16 every 4 ticks
285B: 1C           db   $1C                 ; END

SFX1B_EXTRALIFE:
; command $1B, slot $4560: extra life
285C: 04           db   $04                 ; LOOP_START
285D: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
285F: 20 B4 00     db   $20,$B4,$00         ; TONE_A   180      sweep +0/16 per tick  ; 521 Hz
2862: 40 8F 00     db   $40,$8F,$00         ; TONE_B   143      sweep +0/16 per tick  ; 656 Hz
2865: 60 78 00     db   $60,$78,$00         ; TONE_C   120      sweep +0/16 per tick  ; 781 Hz
2868: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
286A: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
286C: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
286E: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
2870: 20 8F 00     db   $20,$8F,$00         ; TONE_A   143      sweep +0/16 per tick  ; 656 Hz
2873: 40 78 00     db   $40,$78,$00         ; TONE_B   120      sweep +0/16 per tick  ; 781 Hz
2876: 60 5C 00     db   $60,$5C,$00         ; TONE_C    92      sweep +0/16 per tick  ; 1019 Hz
2879: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
287B: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
287D: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
287F: 08 02        db   $08,$02             ; LOOP    2
2881: 04           db   $04                 ; LOOP_START
2882: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
2884: 20 B4 00     db   $20,$B4,$00         ; TONE_A   180      sweep +0/16 per tick  ; 521 Hz
2887: 40 8F 00     db   $40,$8F,$00         ; TONE_B   143      sweep +0/16 per tick  ; 656 Hz
288A: 60 78 00     db   $60,$78,$00         ; TONE_C   120      sweep +0/16 per tick  ; 781 Hz
288D: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
288F: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
2891: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
2893: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
2895: 20 87 00     db   $20,$87,$00         ; TONE_A   135      sweep +0/16 per tick  ; 694 Hz
2898: 40 6B 00     db   $40,$6B,$00         ; TONE_B   107      sweep +0/16 per tick  ; 876 Hz
289B: 60 5A 00     db   $60,$5A,$00         ; TONE_C    90      sweep +0/16 per tick  ; 1042 Hz
289E: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
28A0: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
28A2: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
28A4: 08 02        db   $08,$02             ; LOOP    2
28A6: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
28A8: 20 B4 00     db   $20,$B4,$00         ; TONE_A   180      sweep +0/16 per tick  ; 521 Hz
28AB: 40 8F 00     db   $40,$8F,$00         ; TONE_B   143      sweep +0/16 per tick  ; 656 Hz
28AE: 60 78 00     db   $60,$78,$00         ; TONE_C   120      sweep +0/16 per tick  ; 781 Hz
28B1: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
28B3: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
28B5: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
28B7: 04           db   $04                 ; LOOP_START
28B8: 00 10        db   $00,$10             ; WAIT    16          ; 67 ms
28BA: 2F FF E6     db   $2F,$FF,$E6         ; TONE_A  (keep)     sweep -26/16 per tick
28BD: 4F FF E6     db   $4F,$FF,$E6         ; TONE_B  (keep)     sweep -26/16 per tick
28C0: 6F FF E6     db   $6F,$FF,$E6         ; TONE_C  (keep)     sweep -26/16 per tick
28C3: 8F 00        db   $8F,$00             ; VOL_A   15         slide +0/16 every 4 ticks
28C5: AF 00        db   $AF,$00             ; VOL_B   15         slide +0/16 every 4 ticks
28C7: CF 00        db   $CF,$00             ; VOL_C   15         slide +0/16 every 4 ticks
28C9: 08 02        db   $08,$02             ; LOOP    2
28CB: 1C           db   $1C                 ; END

; $28CC-$28FF: unused ROM ($FF)
28CC: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
28DC: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
28EC: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
28FC: FF FF FF FF  db   $FF,$FF,$FF,$FF

;--------------------------------------------------------------------------------
; SONG $20 SFX_INTRO: start jingle (layer 3 over $21)
;--------------------------------------------------------------------------------

;================================================================================
; MUSIC: each song = 9 bytes of code + header + channel streams
;================================================================================
SONG20_INTRO:
2900: CD 09 02     call CLEAR_MUSIC_LAYER3
2903: 21 09 29     ld   hl,L2909
2906: C3 24 02     jp   START_SONG
L2909:
2909: 06           db   $06                 ; tempo 6
290A: 22 29 01 06  db   $22,$29,$01,$06     ; channel 0 (chip 1): data L2922, voice 1, gate 6/16
290E: 55 29 01 03  db   $55,$29,$01,$03     ; channel 1 (chip 1): data L2955, voice 1, gate 3/16
2912: 8A 29 01 03  db   $8A,$29,$01,$03     ; channel 2 (chip 1): data L298A, voice 1, gate 3/16
2916: C2 29 02 03  db   $C2,$29,$02,$03     ; channel 3 (chip 2): data L29C2, voice 2, gate 3/16
291A: 02 2A 02 03  db   $02,$2A,$02,$03     ; channel 4 (chip 2): data L2A02, voice 2, gate 3/16
291E: 42 2A 06 03  db   $42,$2A,$06,$03     ; channel 5 (chip 2): data L2A42, voice 6, gate 3/16
; song $20 channel 0
2922: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
2924: A5           db   $A5                 ; NOTE    E4   1/4
2925: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2926: 8A           db   $8A                 ; NOTE    A4   1/8
2927: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2928: 8A           db   $8A                 ; NOTE    A4   1/8
2929: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
292A: 8A           db   $8A                 ; NOTE    A4   1/8
292B: C7           db   $C7                 ; NOTE    F#4  1/2
292C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
292D: A5           db   $A5                 ; NOTE    E4   1/4
292E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
292F: 85           db   $85                 ; NOTE    E4   1/8
2930: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2931: 8D           db   $8D                 ; NOTE    C5   1/8
2932: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2933: 8A           db   $8A                 ; NOTE    A4   1/8
2934: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2935: 8D           db   $8D                 ; NOTE    C5   1/8
2936: CF           db   $CF                 ; NOTE    D5   1/2
2937: DF B1        db   $DF,$B1             ; NOTE    E5   1/4.     ; dotted
2939: 71           db   $71                 ; NOTE    E5   1/16
293A: 71           db   $71                 ; NOTE    E5   1/16
293B: DF B1        db   $DF,$B1             ; NOTE    E5   1/4.     ; dotted
293D: 71           db   $71                 ; NOTE    E5   1/16
293E: 71           db   $71                 ; NOTE    E5   1/16
293F: 91           db   $91                 ; NOTE    E5   1/8
2940: 60           db   $60                 ; REST    1/16
2941: 6F           db   $6F                 ; NOTE    D5   1/16
2942: D1           db   $D1                 ; NOTE    E5   1/2
2943: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2944: 91           db   $91                 ; NOTE    E5   1/8
2945: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2946: 91           db   $91                 ; NOTE    E5   1/8
2947: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2948: 91           db   $91                 ; NOTE    E5   1/8
2949: DF D1        db   $DF,$D1             ; NOTE    E5   1/2.     ; dotted
294B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
294C: 88           db   $88                 ; NOTE    G4   1/8
294D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
294E: 87           db   $87                 ; NOTE    F#4  1/8
294F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2950: 83           db   $83                 ; NOTE    D4   1/8
2951: DF C5        db   $DF,$C5             ; NOTE    E4   1/2.     ; dotted
2953: A0           db   $A0                 ; REST    1/4
2954: FF           db   $FF                 ; END
; song $20 channel 1
2955: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
2957: A1           db   $A1                 ; NOTE    C4   1/4
2958: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2959: 85           db   $85                 ; NOTE    E4   1/8
295A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
295B: 85           db   $85                 ; NOTE    E4   1/8
295C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
295D: 85           db   $85                 ; NOTE    E4   1/8
295E: C4           db   $C4                 ; NOTE    D#4  1/2
295F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2960: A1           db   $A1                 ; NOTE    C4   1/4
2961: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2962: 81           db   $81                 ; NOTE    C4   1/8
2963: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2964: 8A           db   $8A                 ; NOTE    A4   1/8
2965: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2966: 85           db   $85                 ; NOTE    E4   1/8
2967: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2968: 8A           db   $8A                 ; NOTE    A4   1/8
2969: C7           db   $C7                 ; NOTE    F#4  1/2
296A: DF AC        db   $DF,$AC             ; NOTE    B4   1/4.     ; dotted
296C: 6C           db   $6C                 ; NOTE    B4   1/16
296D: 6C           db   $6C                 ; NOTE    B4   1/16
296E: DF AC        db   $DF,$AC             ; NOTE    B4   1/4.     ; dotted
2970: 6C           db   $6C                 ; NOTE    B4   1/16
2971: 6C           db   $6C                 ; NOTE    B4   1/16
2972: 8C           db   $8C                 ; NOTE    B4   1/8
2973: 60           db   $60                 ; REST    1/16
2974: 6A           db   $6A                 ; NOTE    A4   1/16
2975: CC           db   $CC                 ; NOTE    B4   1/2
2976: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2977: 8C           db   $8C                 ; NOTE    B4   1/8
2978: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2979: 8C           db   $8C                 ; NOTE    B4   1/8
297A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
297B: 8C           db   $8C                 ; NOTE    B4   1/8
297C: DF CD        db   $DF,$CD             ; NOTE    C5   1/2.     ; dotted
297E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
297F: 85           db   $85                 ; NOTE    E4   1/8
2980: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2981: 85           db   $85                 ; NOTE    E4   1/8
2982: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2983: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2985: 8C           db   $8C                 ; NOTE    B3   1/8
2986: DF CD        db   $DF,$CD             ; NOTE    C4   1/2.     ; dotted
2988: A0           db   $A0                 ; REST    1/4
2989: FF           db   $FF                 ; END
; song $20 channel 2
298A: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
298C: C8           db   $C8                 ; NOTE    G3   1/2
298D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
298E: A0           db   $A0                 ; REST    1/4
298F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2990: 87           db   $87                 ; NOTE    F#3  1/8
2991: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2992: 87           db   $87                 ; NOTE    F#3  1/8
2993: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2994: 87           db   $87                 ; NOTE    F#3  1/8
2995: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2996: 87           db   $87                 ; NOTE    F#3  1/8
2997: C8           db   $C8                 ; NOTE    G3   1/2
2998: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2999: 8A           db   $8A                 ; NOTE    A3   1/8
299A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
299B: 87           db   $87                 ; NOTE    F#3  1/8
299C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
299D: 8A           db   $8A                 ; NOTE    A3   1/8
299E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
299F: 87           db   $87                 ; NOTE    F#3  1/8
29A0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29A1: 8A           db   $8A                 ; NOTE    A3   1/8
29A2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29A3: 87           db   $87                 ; NOTE    F#3  1/8
29A4: DF B6        db   $DF,$B6             ; NOTE    A4   1/4.     ; dotted
29A6: 76           db   $76                 ; NOTE    A4   1/16
29A7: 76           db   $76                 ; NOTE    A4   1/16
29A8: DF B6        db   $DF,$B6             ; NOTE    A4   1/4.     ; dotted
29AA: 76           db   $76                 ; NOTE    A4   1/16
29AB: 76           db   $76                 ; NOTE    A4   1/16
29AC: 95           db   $95                 ; NOTE    G#4  1/8
29AD: 60           db   $60                 ; REST    1/16
29AE: 73           db   $73                 ; NOTE    F#4  1/16
29AF: D5           db   $D5                 ; NOTE    G#4  1/2
29B0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29B1: 95           db   $95                 ; NOTE    G#4  1/8
29B2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29B3: 95           db   $95                 ; NOTE    G#4  1/8
29B4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29B5: 95           db   $95                 ; NOTE    G#4  1/8
29B6: DF D4        db   $DF,$D4             ; NOTE    G4   1/2.     ; dotted
29B8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29B9: 8D           db   $8D                 ; NOTE    C4   1/8
29BA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29BB: 8D           db   $8D                 ; NOTE    C4   1/8
29BC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29BD: 8A           db   $8A                 ; NOTE    A3   1/8
29BE: DF C8        db   $DF,$C8             ; NOTE    G3   1/2.     ; dotted
29C0: A0           db   $A0                 ; REST    1/4
29C1: FF           db   $FF                 ; END
; song $20 channel 3
29C2: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
29C4: CA           db   $CA                 ; NOTE    A2   1/2
29C5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29C6: 80           db   $80                 ; REST    1/8
29C7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29C8: 80           db   $80                 ; REST    1/8
29C9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29CA: 8A           db   $8A                 ; NOTE    A2   1/8
29CB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29CC: 8A           db   $8A                 ; NOTE    A2   1/8
29CD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29CE: 8A           db   $8A                 ; NOTE    A2   1/8
29CF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29D0: 8A           db   $8A                 ; NOTE    A2   1/8
29D1: CA           db   $CA                 ; NOTE    A2   1/2
29D2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29D3: 8F           db   $8F                 ; NOTE    D3   1/8
29D4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29D5: 8A           db   $8A                 ; NOTE    A2   1/8
29D6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29D7: 8F           db   $8F                 ; NOTE    D3   1/8
29D8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29D9: 8A           db   $8A                 ; NOTE    A2   1/8
29DA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29DB: 8F           db   $8F                 ; NOTE    D3   1/8
29DC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29DD: 8A           db   $8A                 ; NOTE    A2   1/8
29DE: DF A5        db   $DF,$A5             ; NOTE    E2   1/4.     ; dotted
29E0: 65           db   $65                 ; NOTE    E2   1/16
29E1: 65           db   $65                 ; NOTE    E2   1/16
29E2: DF A5        db   $DF,$A5             ; NOTE    E2   1/4.     ; dotted
29E4: 65           db   $65                 ; NOTE    E2   1/16
29E5: 65           db   $65                 ; NOTE    E2   1/16
29E6: 85           db   $85                 ; NOTE    E2   1/8
29E7: 60           db   $60                 ; REST    1/16
29E8: 63           db   $63                 ; NOTE    D2   1/16
29E9: B1           db   $B1                 ; NOTE    E3   1/4
29EA: B3           db   $B3                 ; NOTE    F#3  1/4
29EB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29EC: 95           db   $95                 ; NOTE    G#3  1/8
29ED: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29EE: 95           db   $95                 ; NOTE    G#3  1/8
29EF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
29F0: 95           db   $95                 ; NOTE    G#3  1/8
29F1: 96           db   $96                 ; NOTE    A3   1/8
29F2: 80           db   $80                 ; REST    1/8
29F3: 94           db   $94                 ; NOTE    G3   1/8
29F4: 80           db   $80                 ; REST    1/8
29F5: 92           db   $92                 ; NOTE    F3   1/8
29F6: 80           db   $80                 ; REST    1/8
29F7: 91           db   $91                 ; NOTE    E3   1/8
29F8: 80           db   $80                 ; REST    1/8
29F9: 96           db   $96                 ; NOTE    A3   1/8
29FA: 80           db   $80                 ; REST    1/8
29FB: 94           db   $94                 ; NOTE    G3   1/8
29FC: 80           db   $80                 ; REST    1/8
29FD: 92           db   $92                 ; NOTE    F3   1/8
29FE: 80           db   $80                 ; REST    1/8
29FF: 91           db   $91                 ; NOTE    E3   1/8
2A00: 80           db   $80                 ; REST    1/8
2A01: FF           db   $FF                 ; END
; song $20 channel 4
2A02: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2A04: CA           db   $CA                 ; NOTE    A3   1/2
2A05: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A06: 80           db   $80                 ; REST    1/8
2A07: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A08: 80           db   $80                 ; REST    1/8
2A09: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A0A: 8A           db   $8A                 ; NOTE    A3   1/8
2A0B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A0C: 8A           db   $8A                 ; NOTE    A3   1/8
2A0D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A0E: 8A           db   $8A                 ; NOTE    A3   1/8
2A0F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A10: 8A           db   $8A                 ; NOTE    A3   1/8
2A11: CA           db   $CA                 ; NOTE    A3   1/2
2A12: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A13: 8F           db   $8F                 ; NOTE    D4   1/8
2A14: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A15: 8A           db   $8A                 ; NOTE    A3   1/8
2A16: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A17: 8F           db   $8F                 ; NOTE    D4   1/8
2A18: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A19: 8A           db   $8A                 ; NOTE    A3   1/8
2A1A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A1B: 8F           db   $8F                 ; NOTE    D4   1/8
2A1C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A1D: 8A           db   $8A                 ; NOTE    A3   1/8
2A1E: DF A5        db   $DF,$A5             ; NOTE    E3   1/4.     ; dotted
2A20: 65           db   $65                 ; NOTE    E3   1/16
2A21: 65           db   $65                 ; NOTE    E3   1/16
2A22: DF A5        db   $DF,$A5             ; NOTE    E3   1/4.     ; dotted
2A24: 65           db   $65                 ; NOTE    E3   1/16
2A25: 65           db   $65                 ; NOTE    E3   1/16
2A26: 85           db   $85                 ; NOTE    E3   1/8
2A27: 60           db   $60                 ; REST    1/16
2A28: 63           db   $63                 ; NOTE    D3   1/16
2A29: B1           db   $B1                 ; NOTE    E4   1/4
2A2A: B3           db   $B3                 ; NOTE    F#4  1/4
2A2B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A2C: 95           db   $95                 ; NOTE    G#4  1/8
2A2D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A2E: 95           db   $95                 ; NOTE    G#4  1/8
2A2F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2A30: 95           db   $95                 ; NOTE    G#4  1/8
2A31: 96           db   $96                 ; NOTE    A4   1/8
2A32: 80           db   $80                 ; REST    1/8
2A33: 94           db   $94                 ; NOTE    G4   1/8
2A34: 80           db   $80                 ; REST    1/8
2A35: 92           db   $92                 ; NOTE    F4   1/8
2A36: 80           db   $80                 ; REST    1/8
2A37: 91           db   $91                 ; NOTE    E4   1/8
2A38: 80           db   $80                 ; REST    1/8
2A39: 96           db   $96                 ; NOTE    A4   1/8
2A3A: 80           db   $80                 ; REST    1/8
2A3B: 94           db   $94                 ; NOTE    G4   1/8
2A3C: 80           db   $80                 ; REST    1/8
2A3D: 92           db   $92                 ; NOTE    F4   1/8
2A3E: 80           db   $80                 ; REST    1/8
2A3F: 91           db   $91                 ; NOTE    E4   1/8
2A40: 80           db   $80                 ; REST    1/8
2A41: FF           db   $FF                 ; END
; song $20 channel 5
2A42: 1F 0B        db   $1F,$0B             ; OCTAVE  11          ; pitch 1 = C1
2A44: 4A           db   $4A                 ; NOTE    A1   1/32
2A45: 4A           db   $4A                 ; NOTE    A1   1/32
2A46: 4A           db   $4A                 ; NOTE    A1   1/32
2A47: 4A           db   $4A                 ; NOTE    A1   1/32
2A48: 4A           db   $4A                 ; NOTE    A1   1/32
2A49: 4A           db   $4A                 ; NOTE    A1   1/32
2A4A: 4A           db   $4A                 ; NOTE    A1   1/32
2A4B: 4A           db   $4A                 ; NOTE    A1   1/32
2A4C: 4A           db   $4A                 ; NOTE    A1   1/32
2A4D: 4A           db   $4A                 ; NOTE    A1   1/32
2A4E: 4A           db   $4A                 ; NOTE    A1   1/32
2A4F: 4A           db   $4A                 ; NOTE    A1   1/32
2A50: 4A           db   $4A                 ; NOTE    A1   1/32
2A51: 4A           db   $4A                 ; NOTE    A1   1/32
2A52: 4A           db   $4A                 ; NOTE    A1   1/32
2A53: 4A           db   $4A                 ; NOTE    A1   1/32
2A54: 8A           db   $8A                 ; NOTE    A1   1/8
2A55: 8A           db   $8A                 ; NOTE    A1   1/8
2A56: A0           db   $A0                 ; REST    1/4
2A57: 4A           db   $4A                 ; NOTE    A1   1/32
2A58: 4A           db   $4A                 ; NOTE    A1   1/32
2A59: 4A           db   $4A                 ; NOTE    A1   1/32
2A5A: 4A           db   $4A                 ; NOTE    A1   1/32
2A5B: 4A           db   $4A                 ; NOTE    A1   1/32
2A5C: 4A           db   $4A                 ; NOTE    A1   1/32
2A5D: 4A           db   $4A                 ; NOTE    A1   1/32
2A5E: 4A           db   $4A                 ; NOTE    A1   1/32
2A5F: 4A           db   $4A                 ; NOTE    A1   1/32
2A60: 4A           db   $4A                 ; NOTE    A1   1/32
2A61: 4A           db   $4A                 ; NOTE    A1   1/32
2A62: 4A           db   $4A                 ; NOTE    A1   1/32
2A63: 4A           db   $4A                 ; NOTE    A1   1/32
2A64: 4A           db   $4A                 ; NOTE    A1   1/32
2A65: 4A           db   $4A                 ; NOTE    A1   1/32
2A66: 4A           db   $4A                 ; NOTE    A1   1/32
2A67: 8A           db   $8A                 ; NOTE    A1   1/8
2A68: 8A           db   $8A                 ; NOTE    A1   1/8
2A69: A0           db   $A0                 ; REST    1/4
2A6A: 4A           db   $4A                 ; NOTE    A1   1/32
2A6B: 4A           db   $4A                 ; NOTE    A1   1/32
2A6C: 4A           db   $4A                 ; NOTE    A1   1/32
2A6D: 4A           db   $4A                 ; NOTE    A1   1/32
2A6E: 4A           db   $4A                 ; NOTE    A1   1/32
2A6F: 4A           db   $4A                 ; NOTE    A1   1/32
2A70: 4A           db   $4A                 ; NOTE    A1   1/32
2A71: 4A           db   $4A                 ; NOTE    A1   1/32
2A72: 8A           db   $8A                 ; NOTE    A1   1/8
2A73: 8A           db   $8A                 ; NOTE    A1   1/8
2A74: 4A           db   $4A                 ; NOTE    A1   1/32
2A75: 4A           db   $4A                 ; NOTE    A1   1/32
2A76: 4A           db   $4A                 ; NOTE    A1   1/32
2A77: 4A           db   $4A                 ; NOTE    A1   1/32
2A78: 4A           db   $4A                 ; NOTE    A1   1/32
2A79: 4A           db   $4A                 ; NOTE    A1   1/32
2A7A: 4A           db   $4A                 ; NOTE    A1   1/32
2A7B: 4A           db   $4A                 ; NOTE    A1   1/32
2A7C: 8A           db   $8A                 ; NOTE    A1   1/8
2A7D: 8A           db   $8A                 ; NOTE    A1   1/8
2A7E: 4A           db   $4A                 ; NOTE    A1   1/32
2A7F: 4A           db   $4A                 ; NOTE    A1   1/32
2A80: 4A           db   $4A                 ; NOTE    A1   1/32
2A81: 4A           db   $4A                 ; NOTE    A1   1/32
2A82: 4A           db   $4A                 ; NOTE    A1   1/32
2A83: 4A           db   $4A                 ; NOTE    A1   1/32
2A84: 4A           db   $4A                 ; NOTE    A1   1/32
2A85: 4A           db   $4A                 ; NOTE    A1   1/32
2A86: 4A           db   $4A                 ; NOTE    A1   1/32
2A87: 4A           db   $4A                 ; NOTE    A1   1/32
2A88: 4A           db   $4A                 ; NOTE    A1   1/32
2A89: 4A           db   $4A                 ; NOTE    A1   1/32
2A8A: 4A           db   $4A                 ; NOTE    A1   1/32
2A8B: 4A           db   $4A                 ; NOTE    A1   1/32
2A8C: 4A           db   $4A                 ; NOTE    A1   1/32
2A8D: 4A           db   $4A                 ; NOTE    A1   1/32
2A8E: 8A           db   $8A                 ; NOTE    A1   1/8
2A8F: 8A           db   $8A                 ; NOTE    A1   1/8
2A90: A0           db   $A0                 ; REST    1/4
2A91: 8A           db   $8A                 ; NOTE    A1   1/8
2A92: 6A           db   $6A                 ; NOTE    A1   1/16
2A93: 6A           db   $6A                 ; NOTE    A1   1/16
2A94: 8A           db   $8A                 ; NOTE    A1   1/8
2A95: 6A           db   $6A                 ; NOTE    A1   1/16
2A96: 6A           db   $6A                 ; NOTE    A1   1/16
2A97: 8A           db   $8A                 ; NOTE    A1   1/8
2A98: 6A           db   $6A                 ; NOTE    A1   1/16
2A99: 6A           db   $6A                 ; NOTE    A1   1/16
2A9A: 8A           db   $8A                 ; NOTE    A1   1/8
2A9B: 6A           db   $6A                 ; NOTE    A1   1/16
2A9C: 6A           db   $6A                 ; NOTE    A1   1/16
2A9D: 8A           db   $8A                 ; NOTE    A1   1/8
2A9E: 6A           db   $6A                 ; NOTE    A1   1/16
2A9F: 6A           db   $6A                 ; NOTE    A1   1/16
2AA0: 8A           db   $8A                 ; NOTE    A1   1/8
2AA1: 6A           db   $6A                 ; NOTE    A1   1/16
2AA2: 6A           db   $6A                 ; NOTE    A1   1/16
2AA3: 8A           db   $8A                 ; NOTE    A1   1/8
2AA4: 6A           db   $6A                 ; NOTE    A1   1/16
2AA5: 6A           db   $6A                 ; NOTE    A1   1/16
2AA6: 6A           db   $6A                 ; NOTE    A1   1/16
2AA7: 6A           db   $6A                 ; NOTE    A1   1/16
2AA8: 6A           db   $6A                 ; NOTE    A1   1/16
2AA9: 6A           db   $6A                 ; NOTE    A1   1/16
2AAA: FF           db   $FF                 ; END

;--------------------------------------------------------------------------------
; SONG $21 SFX_GAMELOOP: main in-game theme, loops
;--------------------------------------------------------------------------------
SONG21_GAMELOOP:
2AAB: CD F7 01     call CLEAR_MUSIC_LAYER1
2AAE: 21 B4 2A     ld   hl,L2AB4
2AB1: C3 24 02     jp   START_SONG
L2AB4:
2AB4: 06           db   $06                 ; tempo 6
2AB5: CD 2A 01 06  db   $CD,$2A,$01,$06     ; channel 0 (chip 1): data L2ACD, voice 1, gate 6/16
2AB9: 9A 2B 01 03  db   $9A,$2B,$01,$03     ; channel 1 (chip 1): data L2B9A, voice 1, gate 3/16
2ABD: 62 2C 01 03  db   $62,$2C,$01,$03     ; channel 2 (chip 1): data L2C62, voice 1, gate 3/16
2AC1: 2A 2D 02 03  db   $2A,$2D,$02,$03     ; channel 3 (chip 2): data L2D2A, voice 2, gate 3/16
2AC5: E4 2D 02 03  db   $E4,$2D,$02,$03     ; channel 4 (chip 2): data L2DE4, voice 2, gate 3/16
2AC9: A2 2E 06 03  db   $A2,$2E,$06,$03     ; channel 5 (chip 2): data L2EA2, voice 6, gate 3/16
; song $21 channel 0
L2ACD:
2ACD: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
2ACF: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
2AD1: DF 8A        db   $DF,$8A             ; NOTE    A4   1/8.     ; dotted
2AD3: 6A           db   $6A                 ; NOTE    A4   1/16
2AD4: 6A           db   $6A                 ; NOTE    A4   1/16
2AD5: 60           db   $60                 ; REST    1/16
2AD6: 6A           db   $6A                 ; NOTE    A4   1/16
2AD7: 60           db   $60                 ; REST    1/16
2AD8: AA           db   $AA                 ; NOTE    A4   1/4
2AD9: 6A           db   $6A                 ; NOTE    A4   1/16
2ADA: 60           db   $60                 ; REST    1/16
2ADB: 6A           db   $6A                 ; NOTE    A4   1/16
2ADC: 60           db   $60                 ; REST    1/16
2ADD: DF 8A        db   $DF,$8A             ; NOTE    A4   1/8.     ; dotted
2ADF: 71           db   $71                 ; NOTE    E5   1/16
2AE0: 71           db   $71                 ; NOTE    E5   1/16
2AE1: 60           db   $60                 ; REST    1/16
2AE2: 71           db   $71                 ; NOTE    E5   1/16
2AE3: 60           db   $60                 ; REST    1/16
2AE4: D1           db   $D1                 ; NOTE    E5   1/2
2AE5: B2           db   $B2                 ; NOTE    F5   1/4
2AE6: 71           db   $71                 ; NOTE    E5   1/16
2AE7: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2AE9: B2           db   $B2                 ; NOTE    F5   1/4
2AEA: 71           db   $71                 ; NOTE    E5   1/16
2AEB: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2AED: 71           db   $71                 ; NOTE    E5   1/16
2AEE: 60           db   $60                 ; REST    1/16
2AEF: 6C           db   $6C                 ; NOTE    B4   1/16
2AF0: 6C           db   $6C                 ; NOTE    B4   1/16
2AF1: 6C           db   $6C                 ; NOTE    B4   1/16
2AF2: 60           db   $60                 ; REST    1/16
2AF3: 6C           db   $6C                 ; NOTE    B4   1/16
2AF4: 60           db   $60                 ; REST    1/16
2AF5: CC           db   $CC                 ; NOTE    B4   1/2
2AF6: DF 8D        db   $DF,$8D             ; NOTE    C5   1/8.     ; dotted
2AF8: 6D           db   $6D                 ; NOTE    C5   1/16
2AF9: 6D           db   $6D                 ; NOTE    C5   1/16
2AFA: 60           db   $60                 ; REST    1/16
2AFB: 6D           db   $6D                 ; NOTE    C5   1/16
2AFC: 60           db   $60                 ; REST    1/16
2AFD: AD           db   $AD                 ; NOTE    C5   1/4
2AFE: 6D           db   $6D                 ; NOTE    C5   1/16
2AFF: 60           db   $60                 ; REST    1/16
2B00: 6D           db   $6D                 ; NOTE    C5   1/16
2B01: 60           db   $60                 ; REST    1/16
2B02: DF 8D        db   $DF,$8D             ; NOTE    C5   1/8.     ; dotted
2B04: 74           db   $74                 ; NOTE    G5   1/16
2B05: 74           db   $74                 ; NOTE    G5   1/16
2B06: 60           db   $60                 ; REST    1/16
2B07: 74           db   $74                 ; NOTE    G5   1/16
2B08: 60           db   $60                 ; REST    1/16
2B09: D4           db   $D4                 ; NOTE    G5   1/2
2B0A: B5           db   $B5                 ; NOTE    G#5  1/4
2B0B: 74           db   $74                 ; NOTE    G5   1/16
2B0C: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2B0E: B5           db   $B5                 ; NOTE    G#5  1/4
2B0F: 74           db   $74                 ; NOTE    G5   1/16
2B10: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2B12: 74           db   $74                 ; NOTE    G5   1/16
2B13: 60           db   $60                 ; REST    1/16
2B14: 6F           db   $6F                 ; NOTE    D5   1/16
2B15: 6F           db   $6F                 ; NOTE    D5   1/16
2B16: 6F           db   $6F                 ; NOTE    D5   1/16
2B17: 60           db   $60                 ; REST    1/16
2B18: 6F           db   $6F                 ; NOTE    D5   1/16
2B19: 60           db   $60                 ; REST    1/16
2B1A: AF           db   $AF                 ; NOTE    D5   1/4
2B1B: B1           db   $B1                 ; NOTE    E5   1/4
2B1C: DF 8A        db   $DF,$8A             ; NOTE    A4   1/8.     ; dotted
2B1E: 6A           db   $6A                 ; NOTE    A4   1/16
2B1F: 6A           db   $6A                 ; NOTE    A4   1/16
2B20: 60           db   $60                 ; REST    1/16
2B21: 6A           db   $6A                 ; NOTE    A4   1/16
2B22: 60           db   $60                 ; REST    1/16
2B23: 6A           db   $6A                 ; NOTE    A4   1/16
2B24: 60           db   $60                 ; REST    1/16
2B25: 6A           db   $6A                 ; NOTE    A4   1/16
2B26: 60           db   $60                 ; REST    1/16
2B27: 6C           db   $6C                 ; NOTE    B4   1/16
2B28: 60           db   $60                 ; REST    1/16
2B29: 6D           db   $6D                 ; NOTE    C5   1/16
2B2A: 60           db   $60                 ; REST    1/16
2B2B: DF 8F        db   $DF,$8F             ; NOTE    D5   1/8.     ; dotted
2B2D: 6F           db   $6F                 ; NOTE    D5   1/16
2B2E: 6F           db   $6F                 ; NOTE    D5   1/16
2B2F: 60           db   $60                 ; REST    1/16
2B30: 6F           db   $6F                 ; NOTE    D5   1/16
2B31: 60           db   $60                 ; REST    1/16
2B32: AF           db   $AF                 ; NOTE    D5   1/4
2B33: 6F           db   $6F                 ; NOTE    D5   1/16
2B34: 60           db   $60                 ; REST    1/16
2B35: 71           db   $71                 ; NOTE    E5   1/16
2B36: 60           db   $60                 ; REST    1/16
2B37: DF 92        db   $DF,$92             ; NOTE    F5   1/8.     ; dotted
2B39: 71           db   $71                 ; NOTE    E5   1/16
2B3A: 6F           db   $6F                 ; NOTE    D5   1/16
2B3B: 60           db   $60                 ; REST    1/16
2B3C: 6D           db   $6D                 ; NOTE    C5   1/16
2B3D: 60           db   $60                 ; REST    1/16
2B3E: 6C           db   $6C                 ; NOTE    B4   1/16
2B3F: 60           db   $60                 ; REST    1/16
2B40: 6A           db   $6A                 ; NOTE    A4   1/16
2B41: 60           db   $60                 ; REST    1/16
2B42: 69           db   $69                 ; NOTE    G#4  1/16
2B43: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2B45: 65           db   $65                 ; NOTE    E4   1/16
2B46: 64           db   $64                 ; NOTE    D#4  1/16
2B47: 65           db   $65                 ; NOTE    E4   1/16
2B48: 67           db   $67                 ; NOTE    F#4  1/16
2B49: 69           db   $69                 ; NOTE    G#4  1/16
2B4A: 60           db   $60                 ; REST    1/16
2B4B: 65           db   $65                 ; NOTE    E4   1/16
2B4C: 60           db   $60                 ; REST    1/16
2B4D: AC           db   $AC                 ; NOTE    B4   1/4
2B4E: 6A           db   $6A                 ; NOTE    A4   1/16
2B4F: 60           db   $60                 ; REST    1/16
2B50: 06 03        db   $06,$03             ; VOICE   6, $03       ; instrument 6, gate 3/16
2B52: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2B54: 61           db   $61                 ; NOTE    C3   1/16
2B55: 61           db   $61                 ; NOTE    C3   1/16
2B56: 81           db   $81                 ; NOTE    C3   1/8
2B57: 81           db   $81                 ; NOTE    C3   1/8
2B58: 81           db   $81                 ; NOTE    C3   1/8
2B59: 61           db   $61                 ; NOTE    C3   1/16
2B5A: 61           db   $61                 ; NOTE    C3   1/16
2B5B: 61           db   $61                 ; NOTE    C3   1/16
2B5C: 61           db   $61                 ; NOTE    C3   1/16
2B5D: 61           db   $61                 ; NOTE    C3   1/16
2B5E: 61           db   $61                 ; NOTE    C3   1/16
2B5F: 81           db   $81                 ; NOTE    C3   1/8
2B60: 61           db   $61                 ; NOTE    C3   1/16
2B61: 61           db   $61                 ; NOTE    C3   1/16
2B62: 81           db   $81                 ; NOTE    C3   1/8
2B63: 61           db   $61                 ; NOTE    C3   1/16
2B64: 61           db   $61                 ; NOTE    C3   1/16
2B65: 81           db   $81                 ; NOTE    C3   1/8
2B66: 61           db   $61                 ; NOTE    C3   1/16
2B67: 61           db   $61                 ; NOTE    C3   1/16
2B68: 81           db   $81                 ; NOTE    C3   1/8
2B69: 81           db   $81                 ; NOTE    C3   1/8
2B6A: 80           db   $80                 ; REST    1/8
2B6B: 61           db   $61                 ; NOTE    C3   1/16
2B6C: 61           db   $61                 ; NOTE    C3   1/16
2B6D: 81           db   $81                 ; NOTE    C3   1/8
2B6E: 81           db   $81                 ; NOTE    C3   1/8
2B6F: 81           db   $81                 ; NOTE    C3   1/8
2B70: 61           db   $61                 ; NOTE    C3   1/16
2B71: 61           db   $61                 ; NOTE    C3   1/16
2B72: 61           db   $61                 ; NOTE    C3   1/16
2B73: 61           db   $61                 ; NOTE    C3   1/16
2B74: 61           db   $61                 ; NOTE    C3   1/16
2B75: 61           db   $61                 ; NOTE    C3   1/16
2B76: 81           db   $81                 ; NOTE    C3   1/8
2B77: 61           db   $61                 ; NOTE    C3   1/16
2B78: 61           db   $61                 ; NOTE    C3   1/16
2B79: 81           db   $81                 ; NOTE    C3   1/8
2B7A: 61           db   $61                 ; NOTE    C3   1/16
2B7B: 61           db   $61                 ; NOTE    C3   1/16
2B7C: 81           db   $81                 ; NOTE    C3   1/8
2B7D: 61           db   $61                 ; NOTE    C3   1/16
2B7E: 61           db   $61                 ; NOTE    C3   1/16
2B7F: A1           db   $A1                 ; NOTE    C3   1/4
2B80: A0           db   $A0                 ; REST    1/4
2B81: 81           db   $81                 ; NOTE    C3   1/8
2B82: 81           db   $81                 ; NOTE    C3   1/8
2B83: A0           db   $A0                 ; REST    1/4
2B84: 81           db   $81                 ; NOTE    C3   1/8
2B85: 81           db   $81                 ; NOTE    C3   1/8
2B86: A0           db   $A0                 ; REST    1/4
2B87: 61           db   $61                 ; NOTE    C3   1/16
2B88: 61           db   $61                 ; NOTE    C3   1/16
2B89: 61           db   $61                 ; NOTE    C3   1/16
2B8A: 61           db   $61                 ; NOTE    C3   1/16
2B8B: 61           db   $61                 ; NOTE    C3   1/16
2B8C: 61           db   $61                 ; NOTE    C3   1/16
2B8D: 61           db   $61                 ; NOTE    C3   1/16
2B8E: 61           db   $61                 ; NOTE    C3   1/16
2B8F: 81           db   $81                 ; NOTE    C3   1/8
2B90: 81           db   $81                 ; NOTE    C3   1/8
2B91: A0           db   $A0                 ; REST    1/4
2B92: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
2B94: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
2B96: 7F CD 2A     db   $7F,$CD,$2A         ; JUMP    L2ACD
2B99: FF           db   $FF                 ; END never reached (after a jump)
; song $21 channel 1
L2B9A:
2B9A: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
2B9C: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2B9E: DF 91        db   $DF,$91             ; NOTE    E4   1/8.     ; dotted
2BA0: 71           db   $71                 ; NOTE    E4   1/16
2BA1: 71           db   $71                 ; NOTE    E4   1/16
2BA2: 60           db   $60                 ; REST    1/16
2BA3: 71           db   $71                 ; NOTE    E4   1/16
2BA4: 60           db   $60                 ; REST    1/16
2BA5: B1           db   $B1                 ; NOTE    E4   1/4
2BA6: 71           db   $71                 ; NOTE    E4   1/16
2BA7: 60           db   $60                 ; REST    1/16
2BA8: 71           db   $71                 ; NOTE    E4   1/16
2BA9: 60           db   $60                 ; REST    1/16
2BAA: DF 91        db   $DF,$91             ; NOTE    E4   1/8.     ; dotted
2BAC: 79           db   $79                 ; NOTE    C5   1/16
2BAD: 79           db   $79                 ; NOTE    C5   1/16
2BAE: 60           db   $60                 ; REST    1/16
2BAF: 79           db   $79                 ; NOTE    C5   1/16
2BB0: 60           db   $60                 ; REST    1/16
2BB1: D9           db   $D9                 ; NOTE    C5   1/2
2BB2: BB           db   $BB                 ; NOTE    D5   1/4
2BB3: 79           db   $79                 ; NOTE    C5   1/16
2BB4: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2BB6: BB           db   $BB                 ; NOTE    D5   1/4
2BB7: 79           db   $79                 ; NOTE    C5   1/16
2BB8: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2BBA: 78           db   $78                 ; NOTE    B4   1/16
2BBB: 60           db   $60                 ; REST    1/16
2BBC: 75           db   $75                 ; NOTE    G#4  1/16
2BBD: 75           db   $75                 ; NOTE    G#4  1/16
2BBE: 75           db   $75                 ; NOTE    G#4  1/16
2BBF: 60           db   $60                 ; REST    1/16
2BC0: 75           db   $75                 ; NOTE    G#4  1/16
2BC1: 60           db   $60                 ; REST    1/16
2BC2: D5           db   $D5                 ; NOTE    G#4  1/2
2BC3: DF 94        db   $DF,$94             ; NOTE    G4   1/8.     ; dotted
2BC5: 74           db   $74                 ; NOTE    G4   1/16
2BC6: 74           db   $74                 ; NOTE    G4   1/16
2BC7: 60           db   $60                 ; REST    1/16
2BC8: 74           db   $74                 ; NOTE    G4   1/16
2BC9: 60           db   $60                 ; REST    1/16
2BCA: B4           db   $B4                 ; NOTE    G4   1/4
2BCB: 74           db   $74                 ; NOTE    G4   1/16
2BCC: 60           db   $60                 ; REST    1/16
2BCD: 74           db   $74                 ; NOTE    G4   1/16
2BCE: 60           db   $60                 ; REST    1/16
2BCF: DF 94        db   $DF,$94             ; NOTE    G4   1/8.     ; dotted
2BD1: 7C           db   $7C                 ; NOTE    D#5  1/16
2BD2: 7C           db   $7C                 ; NOTE    D#5  1/16
2BD3: 60           db   $60                 ; REST    1/16
2BD4: 7C           db   $7C                 ; NOTE    D#5  1/16
2BD5: 60           db   $60                 ; REST    1/16
2BD6: DC           db   $DC                 ; NOTE    D#5  1/2
2BD7: BE           db   $BE                 ; NOTE    F5   1/4
2BD8: 7C           db   $7C                 ; NOTE    D#5  1/16
2BD9: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2BDB: BE           db   $BE                 ; NOTE    F5   1/4
2BDC: 7C           db   $7C                 ; NOTE    D#5  1/16
2BDD: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2BDF: 7B           db   $7B                 ; NOTE    D5   1/16
2BE0: 60           db   $60                 ; REST    1/16
2BE1: 78           db   $78                 ; NOTE    B4   1/16
2BE2: 78           db   $78                 ; NOTE    B4   1/16
2BE3: 78           db   $78                 ; NOTE    B4   1/16
2BE4: 60           db   $60                 ; REST    1/16
2BE5: 78           db   $78                 ; NOTE    B4   1/16
2BE6: 60           db   $60                 ; REST    1/16
2BE7: B8           db   $B8                 ; NOTE    B4   1/4
2BE8: B8           db   $B8                 ; NOTE    B4   1/4
2BE9: DF 91        db   $DF,$91             ; NOTE    E4   1/8.     ; dotted
2BEB: 71           db   $71                 ; NOTE    E4   1/16
2BEC: 71           db   $71                 ; NOTE    E4   1/16
2BED: 60           db   $60                 ; REST    1/16
2BEE: 71           db   $71                 ; NOTE    E4   1/16
2BEF: 60           db   $60                 ; REST    1/16
2BF0: 71           db   $71                 ; NOTE    E4   1/16
2BF1: 60           db   $60                 ; REST    1/16
2BF2: 71           db   $71                 ; NOTE    E4   1/16
2BF3: 60           db   $60                 ; REST    1/16
2BF4: 74           db   $74                 ; NOTE    G4   1/16
2BF5: 60           db   $60                 ; REST    1/16
2BF6: 76           db   $76                 ; NOTE    A4   1/16
2BF7: 60           db   $60                 ; REST    1/16
2BF8: DF 96        db   $DF,$96             ; NOTE    A4   1/8.     ; dotted
2BFA: 76           db   $76                 ; NOTE    A4   1/16
2BFB: 76           db   $76                 ; NOTE    A4   1/16
2BFC: 60           db   $60                 ; REST    1/16
2BFD: 76           db   $76                 ; NOTE    A4   1/16
2BFE: 60           db   $60                 ; REST    1/16
2BFF: B6           db   $B6                 ; NOTE    A4   1/4
2C00: 76           db   $76                 ; NOTE    A4   1/16
2C01: 60           db   $60                 ; REST    1/16
2C02: 76           db   $76                 ; NOTE    A4   1/16
2C03: 60           db   $60                 ; REST    1/16
2C04: DF 9B        db   $DF,$9B             ; NOTE    D5   1/8.     ; dotted
2C06: 79           db   $79                 ; NOTE    C5   1/16
2C07: 78           db   $78                 ; NOTE    B4   1/16
2C08: 60           db   $60                 ; REST    1/16
2C09: 76           db   $76                 ; NOTE    A4   1/16
2C0A: 60           db   $60                 ; REST    1/16
2C0B: 72           db   $72                 ; NOTE    F4   1/16
2C0C: 60           db   $60                 ; REST    1/16
2C0D: 72           db   $72                 ; NOTE    F4   1/16
2C0E: 60           db   $60                 ; REST    1/16
2C0F: 71           db   $71                 ; NOTE    E4   1/16
2C10: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2C12: 98           db   $98                 ; NOTE    B4   1/8
2C13: C0           db   $C0                 ; REST    1/2
2C14: 7D           db   $7D                 ; NOTE    E5   1/16
2C15: 7D           db   $7D                 ; NOTE    E5   1/16
2C16: 7D           db   $7D                 ; NOTE    E5   1/16
2C17: 60           db   $60                 ; REST    1/16
2C18: 06 03        db   $06,$03             ; VOICE   6, $03       ; instrument 6, gate 3/16
2C1A: 1F 21        db   $1F,$21             ; OCTAVE  33          ; pitch 1 = A#2
2C1C: 65           db   $65                 ; NOTE    D3   1/16
2C1D: 65           db   $65                 ; NOTE    D3   1/16
2C1E: 85           db   $85                 ; NOTE    D3   1/8
2C1F: 85           db   $85                 ; NOTE    D3   1/8
2C20: 85           db   $85                 ; NOTE    D3   1/8
2C21: 65           db   $65                 ; NOTE    D3   1/16
2C22: 65           db   $65                 ; NOTE    D3   1/16
2C23: 65           db   $65                 ; NOTE    D3   1/16
2C24: 65           db   $65                 ; NOTE    D3   1/16
2C25: 65           db   $65                 ; NOTE    D3   1/16
2C26: 65           db   $65                 ; NOTE    D3   1/16
2C27: 85           db   $85                 ; NOTE    D3   1/8
2C28: 65           db   $65                 ; NOTE    D3   1/16
2C29: 65           db   $65                 ; NOTE    D3   1/16
2C2A: 85           db   $85                 ; NOTE    D3   1/8
2C2B: 65           db   $65                 ; NOTE    D3   1/16
2C2C: 65           db   $65                 ; NOTE    D3   1/16
2C2D: 85           db   $85                 ; NOTE    D3   1/8
2C2E: 65           db   $65                 ; NOTE    D3   1/16
2C2F: 65           db   $65                 ; NOTE    D3   1/16
2C30: 85           db   $85                 ; NOTE    D3   1/8
2C31: 85           db   $85                 ; NOTE    D3   1/8
2C32: 80           db   $80                 ; REST    1/8
2C33: 65           db   $65                 ; NOTE    D3   1/16
2C34: 65           db   $65                 ; NOTE    D3   1/16
2C35: 85           db   $85                 ; NOTE    D3   1/8
2C36: 85           db   $85                 ; NOTE    D3   1/8
2C37: 85           db   $85                 ; NOTE    D3   1/8
2C38: 65           db   $65                 ; NOTE    D3   1/16
2C39: 65           db   $65                 ; NOTE    D3   1/16
2C3A: 65           db   $65                 ; NOTE    D3   1/16
2C3B: 65           db   $65                 ; NOTE    D3   1/16
2C3C: 65           db   $65                 ; NOTE    D3   1/16
2C3D: 65           db   $65                 ; NOTE    D3   1/16
2C3E: 85           db   $85                 ; NOTE    D3   1/8
2C3F: 65           db   $65                 ; NOTE    D3   1/16
2C40: 65           db   $65                 ; NOTE    D3   1/16
2C41: 85           db   $85                 ; NOTE    D3   1/8
2C42: 65           db   $65                 ; NOTE    D3   1/16
2C43: 65           db   $65                 ; NOTE    D3   1/16
2C44: 85           db   $85                 ; NOTE    D3   1/8
2C45: 65           db   $65                 ; NOTE    D3   1/16
2C46: 65           db   $65                 ; NOTE    D3   1/16
2C47: A5           db   $A5                 ; NOTE    D3   1/4
2C48: A0           db   $A0                 ; REST    1/4
2C49: 85           db   $85                 ; NOTE    D3   1/8
2C4A: 85           db   $85                 ; NOTE    D3   1/8
2C4B: A0           db   $A0                 ; REST    1/4
2C4C: 85           db   $85                 ; NOTE    D3   1/8
2C4D: 85           db   $85                 ; NOTE    D3   1/8
2C4E: A0           db   $A0                 ; REST    1/4
2C4F: 65           db   $65                 ; NOTE    D3   1/16
2C50: 65           db   $65                 ; NOTE    D3   1/16
2C51: 65           db   $65                 ; NOTE    D3   1/16
2C52: 65           db   $65                 ; NOTE    D3   1/16
2C53: 65           db   $65                 ; NOTE    D3   1/16
2C54: 65           db   $65                 ; NOTE    D3   1/16
2C55: 65           db   $65                 ; NOTE    D3   1/16
2C56: 65           db   $65                 ; NOTE    D3   1/16
2C57: 85           db   $85                 ; NOTE    D3   1/8
2C58: 85           db   $85                 ; NOTE    D3   1/8
2C59: A0           db   $A0                 ; REST    1/4
2C5A: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
2C5C: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2C5E: 7F 9A 2B     db   $7F,$9A,$2B         ; JUMP    L2B9A
2C61: FF           db   $FF                 ; END never reached (after a jump)
; song $21 channel 2
L2C62:
2C62: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
2C64: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2C66: DF 8D        db   $DF,$8D             ; NOTE    C4   1/8.     ; dotted
2C68: 6D           db   $6D                 ; NOTE    C4   1/16
2C69: 6D           db   $6D                 ; NOTE    C4   1/16
2C6A: 60           db   $60                 ; REST    1/16
2C6B: 6D           db   $6D                 ; NOTE    C4   1/16
2C6C: 60           db   $60                 ; REST    1/16
2C6D: AD           db   $AD                 ; NOTE    C4   1/4
2C6E: 6D           db   $6D                 ; NOTE    C4   1/16
2C6F: 60           db   $60                 ; REST    1/16
2C70: 6D           db   $6D                 ; NOTE    C4   1/16
2C71: 60           db   $60                 ; REST    1/16
2C72: DF 8D        db   $DF,$8D             ; NOTE    C4   1/8.     ; dotted
2C74: 76           db   $76                 ; NOTE    A4   1/16
2C75: 76           db   $76                 ; NOTE    A4   1/16
2C76: 60           db   $60                 ; REST    1/16
2C77: 76           db   $76                 ; NOTE    A4   1/16
2C78: 60           db   $60                 ; REST    1/16
2C79: D6           db   $D6                 ; NOTE    A4   1/2
2C7A: B7           db   $B7                 ; NOTE    A#4  1/4
2C7B: 76           db   $76                 ; NOTE    A4   1/16
2C7C: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2C7E: B7           db   $B7                 ; NOTE    A#4  1/4
2C7F: 76           db   $76                 ; NOTE    A4   1/16
2C80: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2C82: 75           db   $75                 ; NOTE    G#4  1/16
2C83: 60           db   $60                 ; REST    1/16
2C84: 71           db   $71                 ; NOTE    E4   1/16
2C85: 71           db   $71                 ; NOTE    E4   1/16
2C86: 71           db   $71                 ; NOTE    E4   1/16
2C87: 60           db   $60                 ; REST    1/16
2C88: 71           db   $71                 ; NOTE    E4   1/16
2C89: 60           db   $60                 ; REST    1/16
2C8A: D1           db   $D1                 ; NOTE    E4   1/2
2C8B: DF 91        db   $DF,$91             ; NOTE    E4   1/8.     ; dotted
2C8D: 71           db   $71                 ; NOTE    E4   1/16
2C8E: 71           db   $71                 ; NOTE    E4   1/16
2C8F: 60           db   $60                 ; REST    1/16
2C90: 71           db   $71                 ; NOTE    E4   1/16
2C91: 60           db   $60                 ; REST    1/16
2C92: B1           db   $B1                 ; NOTE    E4   1/4
2C93: 71           db   $71                 ; NOTE    E4   1/16
2C94: 60           db   $60                 ; REST    1/16
2C95: 71           db   $71                 ; NOTE    E4   1/16
2C96: 60           db   $60                 ; REST    1/16
2C97: DF 91        db   $DF,$91             ; NOTE    E4   1/8.     ; dotted
2C99: 79           db   $79                 ; NOTE    C5   1/16
2C9A: 79           db   $79                 ; NOTE    C5   1/16
2C9B: 60           db   $60                 ; REST    1/16
2C9C: 79           db   $79                 ; NOTE    C5   1/16
2C9D: 60           db   $60                 ; REST    1/16
2C9E: D9           db   $D9                 ; NOTE    C5   1/2
2C9F: BA           db   $BA                 ; NOTE    C#5  1/4
2CA0: 79           db   $79                 ; NOTE    C5   1/16
2CA1: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2CA3: BA           db   $BA                 ; NOTE    C#5  1/4
2CA4: 79           db   $79                 ; NOTE    C5   1/16
2CA5: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2CA7: 78           db   $78                 ; NOTE    B4   1/16
2CA8: 60           db   $60                 ; REST    1/16
2CA9: 74           db   $74                 ; NOTE    G4   1/16
2CAA: 74           db   $74                 ; NOTE    G4   1/16
2CAB: 74           db   $74                 ; NOTE    G4   1/16
2CAC: 60           db   $60                 ; REST    1/16
2CAD: 74           db   $74                 ; NOTE    G4   1/16
2CAE: 60           db   $60                 ; REST    1/16
2CAF: B4           db   $B4                 ; NOTE    G4   1/4
2CB0: B5           db   $B5                 ; NOTE    G#4  1/4
2CB1: DF 8D        db   $DF,$8D             ; NOTE    C4   1/8.     ; dotted
2CB3: 6D           db   $6D                 ; NOTE    C4   1/16
2CB4: 6D           db   $6D                 ; NOTE    C4   1/16
2CB5: 60           db   $60                 ; REST    1/16
2CB6: 6D           db   $6D                 ; NOTE    C4   1/16
2CB7: 60           db   $60                 ; REST    1/16
2CB8: 6D           db   $6D                 ; NOTE    C4   1/16
2CB9: 60           db   $60                 ; REST    1/16
2CBA: 6D           db   $6D                 ; NOTE    C4   1/16
2CBB: 60           db   $60                 ; REST    1/16
2CBC: 6F           db   $6F                 ; NOTE    D4   1/16
2CBD: 60           db   $60                 ; REST    1/16
2CBE: 71           db   $71                 ; NOTE    E4   1/16
2CBF: 60           db   $60                 ; REST    1/16
2CC0: DF 92        db   $DF,$92             ; NOTE    F4   1/8.     ; dotted
2CC2: 72           db   $72                 ; NOTE    F4   1/16
2CC3: 72           db   $72                 ; NOTE    F4   1/16
2CC4: 60           db   $60                 ; REST    1/16
2CC5: 72           db   $72                 ; NOTE    F4   1/16
2CC6: 60           db   $60                 ; REST    1/16
2CC7: B2           db   $B2                 ; NOTE    F4   1/4
2CC8: 72           db   $72                 ; NOTE    F4   1/16
2CC9: 60           db   $60                 ; REST    1/16
2CCA: 72           db   $72                 ; NOTE    F4   1/16
2CCB: 60           db   $60                 ; REST    1/16
2CCC: DF 98        db   $DF,$98             ; NOTE    B4   1/8.     ; dotted
2CCE: 78           db   $78                 ; NOTE    B4   1/16
2CCF: 75           db   $75                 ; NOTE    G#4  1/16
2CD0: 60           db   $60                 ; REST    1/16
2CD1: 72           db   $72                 ; NOTE    F4   1/16
2CD2: 60           db   $60                 ; REST    1/16
2CD3: 6F           db   $6F                 ; NOTE    D4   1/16
2CD4: 60           db   $60                 ; REST    1/16
2CD5: 6D           db   $6D                 ; NOTE    C4   1/16
2CD6: 60           db   $60                 ; REST    1/16
2CD7: 6C           db   $6C                 ; NOTE    B3   1/16
2CD8: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2CDA: 95           db   $95                 ; NOTE    G#4  1/8
2CDB: C0           db   $C0                 ; REST    1/2
2CDC: 7B           db   $7B                 ; NOTE    D5   1/16
2CDD: 7B           db   $7B                 ; NOTE    D5   1/16
2CDE: 79           db   $79                 ; NOTE    C5   1/16
2CDF: 60           db   $60                 ; REST    1/16
2CE0: 06 03        db   $06,$03             ; VOICE   6, $03       ; instrument 6, gate 3/16
2CE2: 1F 1F        db   $1F,$1F             ; OCTAVE  31          ; pitch 1 = G#2
2CE4: 68           db   $68                 ; NOTE    D#3  1/16
2CE5: 68           db   $68                 ; NOTE    D#3  1/16
2CE6: 88           db   $88                 ; NOTE    D#3  1/8
2CE7: 88           db   $88                 ; NOTE    D#3  1/8
2CE8: 88           db   $88                 ; NOTE    D#3  1/8
2CE9: 68           db   $68                 ; NOTE    D#3  1/16
2CEA: 68           db   $68                 ; NOTE    D#3  1/16
2CEB: 68           db   $68                 ; NOTE    D#3  1/16
2CEC: 68           db   $68                 ; NOTE    D#3  1/16
2CED: 68           db   $68                 ; NOTE    D#3  1/16
2CEE: 68           db   $68                 ; NOTE    D#3  1/16
2CEF: 88           db   $88                 ; NOTE    D#3  1/8
2CF0: 68           db   $68                 ; NOTE    D#3  1/16
2CF1: 68           db   $68                 ; NOTE    D#3  1/16
2CF2: 88           db   $88                 ; NOTE    D#3  1/8
2CF3: 68           db   $68                 ; NOTE    D#3  1/16
2CF4: 68           db   $68                 ; NOTE    D#3  1/16
2CF5: 88           db   $88                 ; NOTE    D#3  1/8
2CF6: 68           db   $68                 ; NOTE    D#3  1/16
2CF7: 68           db   $68                 ; NOTE    D#3  1/16
2CF8: 88           db   $88                 ; NOTE    D#3  1/8
2CF9: 88           db   $88                 ; NOTE    D#3  1/8
2CFA: 80           db   $80                 ; REST    1/8
2CFB: 68           db   $68                 ; NOTE    D#3  1/16
2CFC: 68           db   $68                 ; NOTE    D#3  1/16
2CFD: 88           db   $88                 ; NOTE    D#3  1/8
2CFE: 88           db   $88                 ; NOTE    D#3  1/8
2CFF: 88           db   $88                 ; NOTE    D#3  1/8
2D00: 68           db   $68                 ; NOTE    D#3  1/16
2D01: 68           db   $68                 ; NOTE    D#3  1/16
2D02: 68           db   $68                 ; NOTE    D#3  1/16
2D03: 68           db   $68                 ; NOTE    D#3  1/16
2D04: 68           db   $68                 ; NOTE    D#3  1/16
2D05: 68           db   $68                 ; NOTE    D#3  1/16
2D06: 88           db   $88                 ; NOTE    D#3  1/8
2D07: 68           db   $68                 ; NOTE    D#3  1/16
2D08: 68           db   $68                 ; NOTE    D#3  1/16
2D09: 88           db   $88                 ; NOTE    D#3  1/8
2D0A: 68           db   $68                 ; NOTE    D#3  1/16
2D0B: 68           db   $68                 ; NOTE    D#3  1/16
2D0C: 88           db   $88                 ; NOTE    D#3  1/8
2D0D: 68           db   $68                 ; NOTE    D#3  1/16
2D0E: 68           db   $68                 ; NOTE    D#3  1/16
2D0F: A8           db   $A8                 ; NOTE    D#3  1/4
2D10: A0           db   $A0                 ; REST    1/4
2D11: 88           db   $88                 ; NOTE    D#3  1/8
2D12: 88           db   $88                 ; NOTE    D#3  1/8
2D13: A0           db   $A0                 ; REST    1/4
2D14: 88           db   $88                 ; NOTE    D#3  1/8
2D15: 88           db   $88                 ; NOTE    D#3  1/8
2D16: A0           db   $A0                 ; REST    1/4
2D17: 68           db   $68                 ; NOTE    D#3  1/16
2D18: 68           db   $68                 ; NOTE    D#3  1/16
2D19: 68           db   $68                 ; NOTE    D#3  1/16
2D1A: 68           db   $68                 ; NOTE    D#3  1/16
2D1B: 68           db   $68                 ; NOTE    D#3  1/16
2D1C: 68           db   $68                 ; NOTE    D#3  1/16
2D1D: 68           db   $68                 ; NOTE    D#3  1/16
2D1E: 68           db   $68                 ; NOTE    D#3  1/16
2D1F: 88           db   $88                 ; NOTE    D#3  1/8
2D20: 88           db   $88                 ; NOTE    D#3  1/8
2D21: A0           db   $A0                 ; REST    1/4
2D22: 01 02        db   $01,$02             ; VOICE   1, $02       ; instrument 1, gate 2/16
2D24: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2D26: 7F 62 2C     db   $7F,$62,$2C         ; JUMP    L2C62
2D29: FF           db   $FF                 ; END never reached (after a jump)
; song $21 channel 3
L2D2A:
2D2A: 02 03        db   $02,$03             ; VOICE   2, $03       ; instrument 2, gate 3/16
2D2C: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2D2E: 96           db   $96                 ; NOTE    A4   1/8
2D2F: 80           db   $80                 ; REST    1/8
2D30: 94           db   $94                 ; NOTE    G4   1/8
2D31: 80           db   $80                 ; REST    1/8
2D32: 92           db   $92                 ; NOTE    F4   1/8
2D33: 80           db   $80                 ; REST    1/8
2D34: 91           db   $91                 ; NOTE    E4   1/8
2D35: 80           db   $80                 ; REST    1/8
2D36: 96           db   $96                 ; NOTE    A4   1/8
2D37: 80           db   $80                 ; REST    1/8
2D38: 94           db   $94                 ; NOTE    G4   1/8
2D39: 80           db   $80                 ; REST    1/8
2D3A: 92           db   $92                 ; NOTE    F4   1/8
2D3B: 80           db   $80                 ; REST    1/8
2D3C: 91           db   $91                 ; NOTE    E4   1/8
2D3D: 80           db   $80                 ; REST    1/8
2D3E: 77           db   $77                 ; NOTE    A#4  1/16
2D3F: 77           db   $77                 ; NOTE    A#4  1/16
2D40: 77           db   $77                 ; NOTE    A#4  1/16
2D41: 77           db   $77                 ; NOTE    A#4  1/16
2D42: 96           db   $96                 ; NOTE    A4   1/8
2D43: 80           db   $80                 ; REST    1/8
2D44: 77           db   $77                 ; NOTE    A#4  1/16
2D45: 77           db   $77                 ; NOTE    A#4  1/16
2D46: 77           db   $77                 ; NOTE    A#4  1/16
2D47: 77           db   $77                 ; NOTE    A#4  1/16
2D48: 96           db   $96                 ; NOTE    A4   1/8
2D49: 80           db   $80                 ; REST    1/8
2D4A: B1           db   $B1                 ; NOTE    E4   1/4
2D4B: A0           db   $A0                 ; REST    1/4
2D4C: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2D4E: 71           db   $71                 ; NOTE    E4   1/16
2D4F: 71           db   $71                 ; NOTE    E4   1/16
2D50: 60           db   $60                 ; REST    1/16
2D51: 71           db   $71                 ; NOTE    E4   1/16
2D52: 60           db   $60                 ; REST    1/16
2D53: 99           db   $99                 ; NOTE    C5   1/8
2D54: 80           db   $80                 ; REST    1/8
2D55: 97           db   $97                 ; NOTE    A#4  1/8
2D56: 80           db   $80                 ; REST    1/8
2D57: 95           db   $95                 ; NOTE    G#4  1/8
2D58: 80           db   $80                 ; REST    1/8
2D59: 94           db   $94                 ; NOTE    G4   1/8
2D5A: 80           db   $80                 ; REST    1/8
2D5B: 99           db   $99                 ; NOTE    C5   1/8
2D5C: 80           db   $80                 ; REST    1/8
2D5D: 97           db   $97                 ; NOTE    A#4  1/8
2D5E: 80           db   $80                 ; REST    1/8
2D5F: 95           db   $95                 ; NOTE    G#4  1/8
2D60: 80           db   $80                 ; REST    1/8
2D61: 94           db   $94                 ; NOTE    G4   1/8
2D62: 80           db   $80                 ; REST    1/8
2D63: 7A           db   $7A                 ; NOTE    C#5  1/16
2D64: 7A           db   $7A                 ; NOTE    C#5  1/16
2D65: 7A           db   $7A                 ; NOTE    C#5  1/16
2D66: 7A           db   $7A                 ; NOTE    C#5  1/16
2D67: 99           db   $99                 ; NOTE    C5   1/8
2D68: 80           db   $80                 ; REST    1/8
2D69: 7A           db   $7A                 ; NOTE    C#5  1/16
2D6A: 7A           db   $7A                 ; NOTE    C#5  1/16
2D6B: 7A           db   $7A                 ; NOTE    C#5  1/16
2D6C: 7A           db   $7A                 ; NOTE    C#5  1/16
2D6D: 99           db   $99                 ; NOTE    C5   1/8
2D6E: 80           db   $80                 ; REST    1/8
2D6F: B4           db   $B4                 ; NOTE    G4   1/4
2D70: C0           db   $C0                 ; REST    1/2
2D71: 71           db   $71                 ; NOTE    E4   1/16
2D72: 73           db   $73                 ; NOTE    F#4  1/16
2D73: 74           db   $74                 ; NOTE    G4   1/16
2D74: 75           db   $75                 ; NOTE    G#4  1/16
2D75: 96           db   $96                 ; NOTE    A4   1/8
2D76: 80           db   $80                 ; REST    1/8
2D77: 94           db   $94                 ; NOTE    G4   1/8
2D78: 80           db   $80                 ; REST    1/8
2D79: 92           db   $92                 ; NOTE    F4   1/8
2D7A: 80           db   $80                 ; REST    1/8
2D7B: 91           db   $91                 ; NOTE    E4   1/8
2D7C: 80           db   $80                 ; REST    1/8
2D7D: 9B           db   $9B                 ; NOTE    D5   1/8
2D7E: 80           db   $80                 ; REST    1/8
2D7F: 99           db   $99                 ; NOTE    C5   1/8
2D80: 80           db   $80                 ; REST    1/8
2D81: 98           db   $98                 ; NOTE    B4   1/8
2D82: 80           db   $80                 ; REST    1/8
2D83: 96           db   $96                 ; NOTE    A4   1/8
2D84: 80           db   $80                 ; REST    1/8
2D85: DF 92        db   $DF,$92             ; NOTE    F4   1/8.     ; dotted
2D87: 71           db   $71                 ; NOTE    E4   1/16
2D88: 6F           db   $6F                 ; NOTE    D4   1/16
2D89: 60           db   $60                 ; REST    1/16
2D8A: 6D           db   $6D                 ; NOTE    C4   1/16
2D8B: 60           db   $60                 ; REST    1/16
2D8C: 6C           db   $6C                 ; NOTE    B3   1/16
2D8D: 60           db   $60                 ; REST    1/16
2D8E: 6A           db   $6A                 ; NOTE    A3   1/16
2D8F: 60           db   $60                 ; REST    1/16
2D90: 69           db   $69                 ; NOTE    G#3  1/16
2D91: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2D93: 91           db   $91                 ; NOTE    E4   1/8
2D94: C0           db   $C0                 ; REST    1/2
2D95: 71           db   $71                 ; NOTE    E4   1/16
2D96: 71           db   $71                 ; NOTE    E4   1/16
2D97: 76           db   $76                 ; NOTE    A4   1/16
2D98: 60           db   $60                 ; REST    1/16
2D99: 06 03        db   $06,$03             ; VOICE   6, $03       ; instrument 6, gate 3/16
2D9B: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
2D9D: 61           db   $61                 ; NOTE    C2   1/16
2D9E: 61           db   $61                 ; NOTE    C2   1/16
2D9F: 81           db   $81                 ; NOTE    C2   1/8
2DA0: 81           db   $81                 ; NOTE    C2   1/8
2DA1: 81           db   $81                 ; NOTE    C2   1/8
2DA2: 61           db   $61                 ; NOTE    C2   1/16
2DA3: 61           db   $61                 ; NOTE    C2   1/16
2DA4: 61           db   $61                 ; NOTE    C2   1/16
2DA5: 61           db   $61                 ; NOTE    C2   1/16
2DA6: 61           db   $61                 ; NOTE    C2   1/16
2DA7: 61           db   $61                 ; NOTE    C2   1/16
2DA8: 81           db   $81                 ; NOTE    C2   1/8
2DA9: 61           db   $61                 ; NOTE    C2   1/16
2DAA: 61           db   $61                 ; NOTE    C2   1/16
2DAB: 81           db   $81                 ; NOTE    C2   1/8
2DAC: 61           db   $61                 ; NOTE    C2   1/16
2DAD: 61           db   $61                 ; NOTE    C2   1/16
2DAE: 81           db   $81                 ; NOTE    C2   1/8
2DAF: 61           db   $61                 ; NOTE    C2   1/16
2DB0: 61           db   $61                 ; NOTE    C2   1/16
2DB1: 81           db   $81                 ; NOTE    C2   1/8
2DB2: 81           db   $81                 ; NOTE    C2   1/8
2DB3: 80           db   $80                 ; REST    1/8
2DB4: 61           db   $61                 ; NOTE    C2   1/16
2DB5: 61           db   $61                 ; NOTE    C2   1/16
2DB6: 81           db   $81                 ; NOTE    C2   1/8
2DB7: 81           db   $81                 ; NOTE    C2   1/8
2DB8: 81           db   $81                 ; NOTE    C2   1/8
2DB9: 61           db   $61                 ; NOTE    C2   1/16
2DBA: 61           db   $61                 ; NOTE    C2   1/16
2DBB: 61           db   $61                 ; NOTE    C2   1/16
2DBC: 61           db   $61                 ; NOTE    C2   1/16
2DBD: 61           db   $61                 ; NOTE    C2   1/16
2DBE: 61           db   $61                 ; NOTE    C2   1/16
2DBF: 81           db   $81                 ; NOTE    C2   1/8
2DC0: 61           db   $61                 ; NOTE    C2   1/16
2DC1: 61           db   $61                 ; NOTE    C2   1/16
2DC2: 81           db   $81                 ; NOTE    C2   1/8
2DC3: 61           db   $61                 ; NOTE    C2   1/16
2DC4: 61           db   $61                 ; NOTE    C2   1/16
2DC5: 81           db   $81                 ; NOTE    C2   1/8
2DC6: 61           db   $61                 ; NOTE    C2   1/16
2DC7: 61           db   $61                 ; NOTE    C2   1/16
2DC8: A1           db   $A1                 ; NOTE    C2   1/4
2DC9: A0           db   $A0                 ; REST    1/4
2DCA: 81           db   $81                 ; NOTE    C2   1/8
2DCB: 81           db   $81                 ; NOTE    C2   1/8
2DCC: A0           db   $A0                 ; REST    1/4
2DCD: 81           db   $81                 ; NOTE    C2   1/8
2DCE: 81           db   $81                 ; NOTE    C2   1/8
2DCF: A0           db   $A0                 ; REST    1/4
2DD0: 40           db   $40                 ; REST    1/32
2DD1: 61           db   $61                 ; NOTE    C2   1/16
2DD2: 61           db   $61                 ; NOTE    C2   1/16
2DD3: 61           db   $61                 ; NOTE    C2   1/16
2DD4: 61           db   $61                 ; NOTE    C2   1/16
2DD5: 61           db   $61                 ; NOTE    C2   1/16
2DD6: 61           db   $61                 ; NOTE    C2   1/16
2DD7: 61           db   $61                 ; NOTE    C2   1/16
2DD8: 41           db   $41                 ; NOTE    C2   1/32
2DD9: 81           db   $81                 ; NOTE    C2   1/8
2DDA: 81           db   $81                 ; NOTE    C2   1/8
2DDB: A0           db   $A0                 ; REST    1/4
2DDC: 02 03        db   $02,$03             ; VOICE   2, $03       ; instrument 2, gate 3/16
2DDE: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2DE0: 7F 2A 2D     db   $7F,$2A,$2D         ; JUMP    L2D2A
2DE3: FF           db   $FF                 ; END never reached (after a jump)
; song $21 channel 4
L2DE4:
2DE4: 02 03        db   $02,$03             ; VOICE   2, $03       ; instrument 2, gate 3/16
2DE6: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
2DE8: 96           db   $96                 ; NOTE    A3   1/8
2DE9: 80           db   $80                 ; REST    1/8
2DEA: 94           db   $94                 ; NOTE    G3   1/8
2DEB: 80           db   $80                 ; REST    1/8
2DEC: 92           db   $92                 ; NOTE    F3   1/8
2DED: 80           db   $80                 ; REST    1/8
2DEE: 91           db   $91                 ; NOTE    E3   1/8
2DEF: 80           db   $80                 ; REST    1/8
2DF0: 96           db   $96                 ; NOTE    A3   1/8
2DF1: 80           db   $80                 ; REST    1/8
2DF2: 94           db   $94                 ; NOTE    G3   1/8
2DF3: 80           db   $80                 ; REST    1/8
2DF4: 92           db   $92                 ; NOTE    F3   1/8
2DF5: 80           db   $80                 ; REST    1/8
2DF6: 91           db   $91                 ; NOTE    E3   1/8
2DF7: 80           db   $80                 ; REST    1/8
2DF8: 40           db   $40                 ; REST    1/32
2DF9: 77           db   $77                 ; NOTE    A#3  1/16
2DFA: 77           db   $77                 ; NOTE    A#3  1/16
2DFB: 77           db   $77                 ; NOTE    A#3  1/16
2DFC: 57           db   $57                 ; NOTE    A#3  1/32
2DFD: 96           db   $96                 ; NOTE    A3   1/8
2DFE: 80           db   $80                 ; REST    1/8
2DFF: 40           db   $40                 ; REST    1/32
2E00: 77           db   $77                 ; NOTE    A#3  1/16
2E01: 77           db   $77                 ; NOTE    A#3  1/16
2E02: 77           db   $77                 ; NOTE    A#3  1/16
2E03: 57           db   $57                 ; NOTE    A#3  1/32
2E04: 96           db   $96                 ; NOTE    A3   1/8
2E05: 80           db   $80                 ; REST    1/8
2E06: B1           db   $B1                 ; NOTE    E3   1/4
2E07: A0           db   $A0                 ; REST    1/4
2E08: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2E0A: 71           db   $71                 ; NOTE    E3   1/16
2E0B: 71           db   $71                 ; NOTE    E3   1/16
2E0C: 60           db   $60                 ; REST    1/16
2E0D: 71           db   $71                 ; NOTE    E3   1/16
2E0E: 60           db   $60                 ; REST    1/16
2E0F: 99           db   $99                 ; NOTE    C4   1/8
2E10: 80           db   $80                 ; REST    1/8
2E11: 97           db   $97                 ; NOTE    A#3  1/8
2E12: 80           db   $80                 ; REST    1/8
2E13: 95           db   $95                 ; NOTE    G#3  1/8
2E14: 80           db   $80                 ; REST    1/8
2E15: 94           db   $94                 ; NOTE    G3   1/8
2E16: 80           db   $80                 ; REST    1/8
2E17: 99           db   $99                 ; NOTE    C4   1/8
2E18: 80           db   $80                 ; REST    1/8
2E19: 97           db   $97                 ; NOTE    A#3  1/8
2E1A: 80           db   $80                 ; REST    1/8
2E1B: 95           db   $95                 ; NOTE    G#3  1/8
2E1C: 80           db   $80                 ; REST    1/8
2E1D: 94           db   $94                 ; NOTE    G3   1/8
2E1E: 80           db   $80                 ; REST    1/8
2E1F: 40           db   $40                 ; REST    1/32
2E20: 7A           db   $7A                 ; NOTE    C#4  1/16
2E21: 7A           db   $7A                 ; NOTE    C#4  1/16
2E22: 7A           db   $7A                 ; NOTE    C#4  1/16
2E23: 5A           db   $5A                 ; NOTE    C#4  1/32
2E24: 99           db   $99                 ; NOTE    C4   1/8
2E25: 80           db   $80                 ; REST    1/8
2E26: 40           db   $40                 ; REST    1/32
2E27: 7A           db   $7A                 ; NOTE    C#4  1/16
2E28: 7A           db   $7A                 ; NOTE    C#4  1/16
2E29: 7A           db   $7A                 ; NOTE    C#4  1/16
2E2A: 5A           db   $5A                 ; NOTE    C#4  1/32
2E2B: 99           db   $99                 ; NOTE    C4   1/8
2E2C: 80           db   $80                 ; REST    1/8
2E2D: B4           db   $B4                 ; NOTE    G3   1/4
2E2E: C0           db   $C0                 ; REST    1/2
2E2F: 71           db   $71                 ; NOTE    E3   1/16
2E30: 73           db   $73                 ; NOTE    F#3  1/16
2E31: 74           db   $74                 ; NOTE    G3   1/16
2E32: 75           db   $75                 ; NOTE    G#3  1/16
2E33: 96           db   $96                 ; NOTE    A3   1/8
2E34: 80           db   $80                 ; REST    1/8
2E35: 94           db   $94                 ; NOTE    G3   1/8
2E36: 80           db   $80                 ; REST    1/8
2E37: 92           db   $92                 ; NOTE    F3   1/8
2E38: 80           db   $80                 ; REST    1/8
2E39: 91           db   $91                 ; NOTE    E3   1/8
2E3A: 80           db   $80                 ; REST    1/8
2E3B: 9B           db   $9B                 ; NOTE    D4   1/8
2E3C: 80           db   $80                 ; REST    1/8
2E3D: 99           db   $99                 ; NOTE    C4   1/8
2E3E: 80           db   $80                 ; REST    1/8
2E3F: 98           db   $98                 ; NOTE    B3   1/8
2E40: 80           db   $80                 ; REST    1/8
2E41: 96           db   $96                 ; NOTE    A3   1/8
2E42: 80           db   $80                 ; REST    1/8
2E43: DF 92        db   $DF,$92             ; NOTE    F3   1/8.     ; dotted
2E45: 71           db   $71                 ; NOTE    E3   1/16
2E46: 6F           db   $6F                 ; NOTE    D3   1/16
2E47: 60           db   $60                 ; REST    1/16
2E48: 6D           db   $6D                 ; NOTE    C3   1/16
2E49: 60           db   $60                 ; REST    1/16
2E4A: 6C           db   $6C                 ; NOTE    B2   1/16
2E4B: 60           db   $60                 ; REST    1/16
2E4C: 6A           db   $6A                 ; NOTE    A2   1/16
2E4D: 60           db   $60                 ; REST    1/16
2E4E: 69           db   $69                 ; NOTE    G#2  1/16
2E4F: DF 80        db   $DF,$80             ; REST    1/8.          ; dotted
2E51: 91           db   $91                 ; NOTE    E3   1/8
2E52: C0           db   $C0                 ; REST    1/2
2E53: 71           db   $71                 ; NOTE    E3   1/16
2E54: 71           db   $71                 ; NOTE    E3   1/16
2E55: 76           db   $76                 ; NOTE    A3   1/16
2E56: 60           db   $60                 ; REST    1/16
2E57: 06 03        db   $06,$03             ; VOICE   6, $03       ; instrument 6, gate 3/16
2E59: 1F 15        db   $1F,$15             ; OCTAVE  21          ; pitch 1 = A#1
2E5B: 65           db   $65                 ; NOTE    D2   1/16
2E5C: 65           db   $65                 ; NOTE    D2   1/16
2E5D: 85           db   $85                 ; NOTE    D2   1/8
2E5E: 85           db   $85                 ; NOTE    D2   1/8
2E5F: 85           db   $85                 ; NOTE    D2   1/8
2E60: 65           db   $65                 ; NOTE    D2   1/16
2E61: 65           db   $65                 ; NOTE    D2   1/16
2E62: 65           db   $65                 ; NOTE    D2   1/16
2E63: 65           db   $65                 ; NOTE    D2   1/16
2E64: 65           db   $65                 ; NOTE    D2   1/16
2E65: 65           db   $65                 ; NOTE    D2   1/16
2E66: 85           db   $85                 ; NOTE    D2   1/8
2E67: 65           db   $65                 ; NOTE    D2   1/16
2E68: 65           db   $65                 ; NOTE    D2   1/16
2E69: 85           db   $85                 ; NOTE    D2   1/8
2E6A: 65           db   $65                 ; NOTE    D2   1/16
2E6B: 65           db   $65                 ; NOTE    D2   1/16
2E6C: 85           db   $85                 ; NOTE    D2   1/8
2E6D: 65           db   $65                 ; NOTE    D2   1/16
2E6E: 65           db   $65                 ; NOTE    D2   1/16
2E6F: 85           db   $85                 ; NOTE    D2   1/8
2E70: 85           db   $85                 ; NOTE    D2   1/8
2E71: 80           db   $80                 ; REST    1/8
2E72: 65           db   $65                 ; NOTE    D2   1/16
2E73: 65           db   $65                 ; NOTE    D2   1/16
2E74: 85           db   $85                 ; NOTE    D2   1/8
2E75: 85           db   $85                 ; NOTE    D2   1/8
2E76: 85           db   $85                 ; NOTE    D2   1/8
2E77: 65           db   $65                 ; NOTE    D2   1/16
2E78: 65           db   $65                 ; NOTE    D2   1/16
2E79: 65           db   $65                 ; NOTE    D2   1/16
2E7A: 65           db   $65                 ; NOTE    D2   1/16
2E7B: 65           db   $65                 ; NOTE    D2   1/16
2E7C: 65           db   $65                 ; NOTE    D2   1/16
2E7D: 85           db   $85                 ; NOTE    D2   1/8
2E7E: 65           db   $65                 ; NOTE    D2   1/16
2E7F: 65           db   $65                 ; NOTE    D2   1/16
2E80: 85           db   $85                 ; NOTE    D2   1/8
2E81: 65           db   $65                 ; NOTE    D2   1/16
2E82: 65           db   $65                 ; NOTE    D2   1/16
2E83: 85           db   $85                 ; NOTE    D2   1/8
2E84: 65           db   $65                 ; NOTE    D2   1/16
2E85: 65           db   $65                 ; NOTE    D2   1/16
2E86: A5           db   $A5                 ; NOTE    D2   1/4
2E87: A0           db   $A0                 ; REST    1/4
2E88: 85           db   $85                 ; NOTE    D2   1/8
2E89: 85           db   $85                 ; NOTE    D2   1/8
2E8A: A0           db   $A0                 ; REST    1/4
2E8B: 85           db   $85                 ; NOTE    D2   1/8
2E8C: 85           db   $85                 ; NOTE    D2   1/8
2E8D: A0           db   $A0                 ; REST    1/4
2E8E: 40           db   $40                 ; REST    1/32
2E8F: 65           db   $65                 ; NOTE    D2   1/16
2E90: 65           db   $65                 ; NOTE    D2   1/16
2E91: 65           db   $65                 ; NOTE    D2   1/16
2E92: 65           db   $65                 ; NOTE    D2   1/16
2E93: 65           db   $65                 ; NOTE    D2   1/16
2E94: 65           db   $65                 ; NOTE    D2   1/16
2E95: 65           db   $65                 ; NOTE    D2   1/16
2E96: 45           db   $45                 ; NOTE    D2   1/32
2E97: 85           db   $85                 ; NOTE    D2   1/8
2E98: 85           db   $85                 ; NOTE    D2   1/8
2E99: A0           db   $A0                 ; REST    1/4
2E9A: 02 03        db   $02,$03             ; VOICE   2, $03       ; instrument 2, gate 3/16
2E9C: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
2E9E: 7F E4 2D     db   $7F,$E4,$2D         ; JUMP    L2DE4
2EA1: FF           db   $FF                 ; END never reached (after a jump)
; song $21 channel 5
L2EA2:
2EA2: 06 03        db   $06,$03             ; VOICE   6, $03       ; instrument 6, gate 3/16
2EA4: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
2EA6: 9F           db   $9F                 ; LOOP_START
2EA7: 81           db   $81                 ; NOTE    C2   1/8
2EA8: 61           db   $61                 ; NOTE    C2   1/16
2EA9: 61           db   $61                 ; NOTE    C2   1/16
2EAA: 81           db   $81                 ; NOTE    C2   1/8
2EAB: 61           db   $61                 ; NOTE    C2   1/16
2EAC: 61           db   $61                 ; NOTE    C2   1/16
2EAD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2EAE: 61           db   $61                 ; NOTE    C2   1/16
2EAF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2EB0: 61           db   $61                 ; NOTE    C2   1/16
2EB1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2EB2: 61           db   $61                 ; NOTE    C2   1/16
2EB3: 61           db   $61                 ; NOTE    C2   1/16
2EB4: 61           db   $61                 ; NOTE    C2   1/16
2EB5: 81           db   $81                 ; NOTE    C2   1/8
2EB6: 61           db   $61                 ; NOTE    C2   1/16
2EB7: 61           db   $61                 ; NOTE    C2   1/16
2EB8: 81           db   $81                 ; NOTE    C2   1/8
2EB9: 61           db   $61                 ; NOTE    C2   1/16
2EBA: 61           db   $61                 ; NOTE    C2   1/16
2EBB: 81           db   $81                 ; NOTE    C2   1/8
2EBC: 61           db   $61                 ; NOTE    C2   1/16
2EBD: 61           db   $61                 ; NOTE    C2   1/16
2EBE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2EBF: 61           db   $61                 ; NOTE    C2   1/16
2EC0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2EC1: 61           db   $61                 ; NOTE    C2   1/16
2EC2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2EC3: 61           db   $61                 ; NOTE    C2   1/16
2EC4: 61           db   $61                 ; NOTE    C2   1/16
2EC5: 61           db   $61                 ; NOTE    C2   1/16
2EC6: 81           db   $81                 ; NOTE    C2   1/8
2EC7: 61           db   $61                 ; NOTE    C2   1/16
2EC8: 61           db   $61                 ; NOTE    C2   1/16
2EC9: 41           db   $41                 ; NOTE    C2   1/32
2ECA: 41           db   $41                 ; NOTE    C2   1/32
2ECB: 41           db   $41                 ; NOTE    C2   1/32
2ECC: 41           db   $41                 ; NOTE    C2   1/32
2ECD: 41           db   $41                 ; NOTE    C2   1/32
2ECE: 41           db   $41                 ; NOTE    C2   1/32
2ECF: 61           db   $61                 ; NOTE    C2   1/16
2ED0: 81           db   $81                 ; NOTE    C2   1/8
2ED1: 81           db   $81                 ; NOTE    C2   1/8
2ED2: 41           db   $41                 ; NOTE    C2   1/32
2ED3: 41           db   $41                 ; NOTE    C2   1/32
2ED4: 41           db   $41                 ; NOTE    C2   1/32
2ED5: 41           db   $41                 ; NOTE    C2   1/32
2ED6: 41           db   $41                 ; NOTE    C2   1/32
2ED7: 41           db   $41                 ; NOTE    C2   1/32
2ED8: 61           db   $61                 ; NOTE    C2   1/16
2ED9: 81           db   $81                 ; NOTE    C2   1/8
2EDA: 81           db   $81                 ; NOTE    C2   1/8
2EDB: 81           db   $81                 ; NOTE    C2   1/8
2EDC: 61           db   $61                 ; NOTE    C2   1/16
2EDD: 61           db   $61                 ; NOTE    C2   1/16
2EDE: 61           db   $61                 ; NOTE    C2   1/16
2EDF: 61           db   $61                 ; NOTE    C2   1/16
2EE0: 61           db   $61                 ; NOTE    C2   1/16
2EE1: 61           db   $61                 ; NOTE    C2   1/16
2EE2: 81           db   $81                 ; NOTE    C2   1/8
2EE3: 81           db   $81                 ; NOTE    C2   1/8
2EE4: 41           db   $41                 ; NOTE    C2   1/32
2EE5: 41           db   $41                 ; NOTE    C2   1/32
2EE6: 41           db   $41                 ; NOTE    C2   1/32
2EE7: 41           db   $41                 ; NOTE    C2   1/32
2EE8: 41           db   $41                 ; NOTE    C2   1/32
2EE9: 41           db   $41                 ; NOTE    C2   1/32
2EEA: 61           db   $61                 ; NOTE    C2   1/16
2EEB: BF 01        db   $BF,$01             ; LOOP    1           ; play section 1 times
2EED: 81           db   $81                 ; NOTE    C2   1/8
2EEE: 61           db   $61                 ; NOTE    C2   1/16
2EEF: 61           db   $61                 ; NOTE    C2   1/16
2EF0: 81           db   $81                 ; NOTE    C2   1/8
2EF1: 61           db   $61                 ; NOTE    C2   1/16
2EF2: 61           db   $61                 ; NOTE    C2   1/16
2EF3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2EF4: 61           db   $61                 ; NOTE    C2   1/16
2EF5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2EF6: 61           db   $61                 ; NOTE    C2   1/16
2EF7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2EF8: 61           db   $61                 ; NOTE    C2   1/16
2EF9: 61           db   $61                 ; NOTE    C2   1/16
2EFA: 61           db   $61                 ; NOTE    C2   1/16
2EFB: 81           db   $81                 ; NOTE    C2   1/8
2EFC: 61           db   $61                 ; NOTE    C2   1/16
2EFD: 61           db   $61                 ; NOTE    C2   1/16
2EFE: 81           db   $81                 ; NOTE    C2   1/8
2EFF: 61           db   $61                 ; NOTE    C2   1/16
2F00: 61           db   $61                 ; NOTE    C2   1/16
2F01: 81           db   $81                 ; NOTE    C2   1/8
2F02: 61           db   $61                 ; NOTE    C2   1/16
2F03: 61           db   $61                 ; NOTE    C2   1/16
2F04: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F05: 61           db   $61                 ; NOTE    C2   1/16
2F06: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F07: 61           db   $61                 ; NOTE    C2   1/16
2F08: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F09: 61           db   $61                 ; NOTE    C2   1/16
2F0A: 61           db   $61                 ; NOTE    C2   1/16
2F0B: 61           db   $61                 ; NOTE    C2   1/16
2F0C: 81           db   $81                 ; NOTE    C2   1/8
2F0D: 61           db   $61                 ; NOTE    C2   1/16
2F0E: 61           db   $61                 ; NOTE    C2   1/16
2F0F: 9F           db   $9F                 ; LOOP_START
2F10: 41           db   $41                 ; NOTE    C2   1/32
2F11: 41           db   $41                 ; NOTE    C2   1/32
2F12: 41           db   $41                 ; NOTE    C2   1/32
2F13: 41           db   $41                 ; NOTE    C2   1/32
2F14: BF 07        db   $BF,$07             ; LOOP    7           ; play section 7 times
2F16: C0           db   $C0                 ; REST    1/2
2F17: 41           db   $41                 ; NOTE    C2   1/32
2F18: 41           db   $41                 ; NOTE    C2   1/32
2F19: 41           db   $41                 ; NOTE    C2   1/32
2F1A: 41           db   $41                 ; NOTE    C2   1/32
2F1B: 41           db   $41                 ; NOTE    C2   1/32
2F1C: 41           db   $41                 ; NOTE    C2   1/32
2F1D: 61           db   $61                 ; NOTE    C2   1/16
2F1E: 81           db   $81                 ; NOTE    C2   1/8
2F1F: 68           db   $68                 ; NOTE    G2   1/16
2F20: 68           db   $68                 ; NOTE    G2   1/16
2F21: 88           db   $88                 ; NOTE    G2   1/8
2F22: 88           db   $88                 ; NOTE    G2   1/8
2F23: 88           db   $88                 ; NOTE    G2   1/8
2F24: 68           db   $68                 ; NOTE    G2   1/16
2F25: 68           db   $68                 ; NOTE    G2   1/16
2F26: 68           db   $68                 ; NOTE    G2   1/16
2F27: 68           db   $68                 ; NOTE    G2   1/16
2F28: 68           db   $68                 ; NOTE    G2   1/16
2F29: 68           db   $68                 ; NOTE    G2   1/16
2F2A: 88           db   $88                 ; NOTE    G2   1/8
2F2B: 68           db   $68                 ; NOTE    G2   1/16
2F2C: 68           db   $68                 ; NOTE    G2   1/16
2F2D: 88           db   $88                 ; NOTE    G2   1/8
2F2E: 68           db   $68                 ; NOTE    G2   1/16
2F2F: 68           db   $68                 ; NOTE    G2   1/16
2F30: 88           db   $88                 ; NOTE    G2   1/8
2F31: 68           db   $68                 ; NOTE    G2   1/16
2F32: 68           db   $68                 ; NOTE    G2   1/16
2F33: 88           db   $88                 ; NOTE    G2   1/8
2F34: 88           db   $88                 ; NOTE    G2   1/8
2F35: 80           db   $80                 ; REST    1/8
2F36: 68           db   $68                 ; NOTE    G2   1/16
2F37: 68           db   $68                 ; NOTE    G2   1/16
2F38: 88           db   $88                 ; NOTE    G2   1/8
2F39: 88           db   $88                 ; NOTE    G2   1/8
2F3A: 88           db   $88                 ; NOTE    G2   1/8
2F3B: 68           db   $68                 ; NOTE    G2   1/16
2F3C: 68           db   $68                 ; NOTE    G2   1/16
2F3D: 68           db   $68                 ; NOTE    G2   1/16
2F3E: 68           db   $68                 ; NOTE    G2   1/16
2F3F: 68           db   $68                 ; NOTE    G2   1/16
2F40: 68           db   $68                 ; NOTE    G2   1/16
2F41: 88           db   $88                 ; NOTE    G2   1/8
2F42: 68           db   $68                 ; NOTE    G2   1/16
2F43: 68           db   $68                 ; NOTE    G2   1/16
2F44: 88           db   $88                 ; NOTE    G2   1/8
2F45: 68           db   $68                 ; NOTE    G2   1/16
2F46: 68           db   $68                 ; NOTE    G2   1/16
2F47: 88           db   $88                 ; NOTE    G2   1/8
2F48: 68           db   $68                 ; NOTE    G2   1/16
2F49: 68           db   $68                 ; NOTE    G2   1/16
2F4A: A8           db   $A8                 ; NOTE    G2   1/4
2F4B: A0           db   $A0                 ; REST    1/4
2F4C: 88           db   $88                 ; NOTE    G2   1/8
2F4D: 88           db   $88                 ; NOTE    G2   1/8
2F4E: A0           db   $A0                 ; REST    1/4
2F4F: 88           db   $88                 ; NOTE    G2   1/8
2F50: 88           db   $88                 ; NOTE    G2   1/8
2F51: A0           db   $A0                 ; REST    1/4
2F52: 40           db   $40                 ; REST    1/32
2F53: 68           db   $68                 ; NOTE    G2   1/16
2F54: 68           db   $68                 ; NOTE    G2   1/16
2F55: 68           db   $68                 ; NOTE    G2   1/16
2F56: 68           db   $68                 ; NOTE    G2   1/16
2F57: 68           db   $68                 ; NOTE    G2   1/16
2F58: 68           db   $68                 ; NOTE    G2   1/16
2F59: 68           db   $68                 ; NOTE    G2   1/16
2F5A: 48           db   $48                 ; NOTE    G2   1/32
2F5B: 88           db   $88                 ; NOTE    G2   1/8
2F5C: 88           db   $88                 ; NOTE    G2   1/8
2F5D: A0           db   $A0                 ; REST    1/4
2F5E: 7F A2 2E     db   $7F,$A2,$2E         ; JUMP    L2EA2
2F61: FF           db   $FF                 ; END never reached (after a jump)

;--------------------------------------------------------------------------------
; SONG $22 SFX_INTRO_ON: short jingle when continuing to next area
;--------------------------------------------------------------------------------
SONG22_INTRO_ON:
2F62: CD 00 02     call CLEAR_MUSIC_LAYER2
2F65: 21 6B 2F     ld   hl,L2F6B
2F68: C3 24 02     jp   START_SONG
L2F6B:
2F6B: 06           db   $06                 ; tempo 6
2F6C: 84 2F 01 06  db   $84,$2F,$01,$06     ; channel 0 (chip 1): data L2F84, voice 1, gate 6/16
2F70: A2 2F 01 03  db   $A2,$2F,$01,$03     ; channel 1 (chip 1): data L2FA2, voice 1, gate 3/16
2F74: C0 2F 01 03  db   $C0,$2F,$01,$03     ; channel 2 (chip 1): data L2FC0, voice 1, gate 3/16
2F78: DE 2F 02 03  db   $DE,$2F,$02,$03     ; channel 3 (chip 2): data L2FDE, voice 2, gate 3/16
2F7C: 01 30 02 03  db   $01,$30,$02,$03     ; channel 4 (chip 2): data L3001, voice 2, gate 3/16
2F80: 24 30 06 03  db   $24,$30,$06,$03     ; channel 5 (chip 2): data L3024, voice 6, gate 3/16
; song $22 channel 0
2F84: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2F86: AA           db   $AA                 ; NOTE    A3   1/4
2F87: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F88: 91           db   $91                 ; NOTE    E4   1/8
2F89: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F8A: 91           db   $91                 ; NOTE    E4   1/8
2F8B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F8C: 91           db   $91                 ; NOTE    E4   1/8
2F8D: B0           db   $B0                 ; NOTE    D#4  1/4
2F8E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F8F: 98           db   $98                 ; NOTE    B4   1/8
2F90: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F91: 98           db   $98                 ; NOTE    B4   1/8
2F92: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F93: 98           db   $98                 ; NOTE    B4   1/8
2F94: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F95: 96           db   $96                 ; NOTE    A4   1/8
2F96: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F97: 95           db   $95                 ; NOTE    G#4  1/8
2F98: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F99: 93           db   $93                 ; NOTE    F#4  1/8
2F9A: D5           db   $D5                 ; NOTE    G#4  1/2
2F9B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F9C: 95           db   $95                 ; NOTE    G#4  1/8
2F9D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2F9E: 95           db   $95                 ; NOTE    G#4  1/8
2F9F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FA0: 95           db   $95                 ; NOTE    G#4  1/8
2FA1: FF           db   $FF                 ; END
; song $22 channel 1
2FA2: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2FA4: A5           db   $A5                 ; NOTE    E3   1/4
2FA5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FA6: 8D           db   $8D                 ; NOTE    C4   1/8
2FA7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FA8: 8D           db   $8D                 ; NOTE    C4   1/8
2FA9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FAA: 8D           db   $8D                 ; NOTE    C4   1/8
2FAB: AC           db   $AC                 ; NOTE    B3   1/4
2FAC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FAD: 93           db   $93                 ; NOTE    F#4  1/8
2FAE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FAF: 93           db   $93                 ; NOTE    F#4  1/8
2FB0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FB1: 93           db   $93                 ; NOTE    F#4  1/8
2FB2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FB3: 91           db   $91                 ; NOTE    E4   1/8
2FB4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FB5: 91           db   $91                 ; NOTE    E4   1/8
2FB6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FB7: 91           db   $91                 ; NOTE    E4   1/8
2FB8: D1           db   $D1                 ; NOTE    E4   1/2
2FB9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FBA: 91           db   $91                 ; NOTE    E4   1/8
2FBB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FBC: 91           db   $91                 ; NOTE    E4   1/8
2FBD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FBE: 91           db   $91                 ; NOTE    E4   1/8
2FBF: FF           db   $FF                 ; END
; song $22 channel 2
2FC0: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2FC2: A1           db   $A1                 ; NOTE    C3   1/4
2FC3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FC4: 8A           db   $8A                 ; NOTE    A3   1/8
2FC5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FC6: 8A           db   $8A                 ; NOTE    A3   1/8
2FC7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FC8: 8A           db   $8A                 ; NOTE    A3   1/8
2FC9: AA           db   $AA                 ; NOTE    A3   1/4
2FCA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FCB: 90           db   $90                 ; NOTE    D#4  1/8
2FCC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FCD: 90           db   $90                 ; NOTE    D#4  1/8
2FCE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FCF: 90           db   $90                 ; NOTE    D#4  1/8
2FD0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FD1: 8C           db   $8C                 ; NOTE    B3   1/8
2FD2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FD3: 8C           db   $8C                 ; NOTE    B3   1/8
2FD4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FD5: 8C           db   $8C                 ; NOTE    B3   1/8
2FD6: CC           db   $CC                 ; NOTE    B3   1/2
2FD7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FD8: 8F           db   $8F                 ; NOTE    D4   1/8
2FD9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FDA: 8F           db   $8F                 ; NOTE    D4   1/8
2FDB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FDC: 8F           db   $8F                 ; NOTE    D4   1/8
2FDD: FF           db   $FF                 ; END
; song $22 channel 3
2FDE: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
2FE0: AA           db   $AA                 ; NOTE    A3   1/4
2FE1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FE2: 8A           db   $8A                 ; NOTE    A3   1/8
2FE3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FE4: 8A           db   $8A                 ; NOTE    A3   1/8
2FE5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FE6: 8A           db   $8A                 ; NOTE    A3   1/8
2FE7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FE8: 8A           db   $8A                 ; NOTE    A3   1/8
2FE9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FEA: 8A           db   $8A                 ; NOTE    A3   1/8
2FEB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FEC: 8A           db   $8A                 ; NOTE    A3   1/8
2FED: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FEE: 8A           db   $8A                 ; NOTE    A3   1/8
2FEF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FF0: 8A           db   $8A                 ; NOTE    A3   1/8
2FF1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FF2: 8A           db   $8A                 ; NOTE    A3   1/8
2FF3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FF4: 85           db   $85                 ; NOTE    E3   1/8
2FF5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FF6: 85           db   $85                 ; NOTE    E3   1/8
2FF7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FF8: 85           db   $85                 ; NOTE    E3   1/8
2FF9: C5           db   $C5                 ; NOTE    E3   1/2
2FFA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FFB: 85           db   $85                 ; NOTE    E3   1/8
2FFC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FFD: 85           db   $85                 ; NOTE    E3   1/8
2FFE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
2FFF: 85           db   $85                 ; NOTE    E3   1/8
3000: FF           db   $FF                 ; END
; song $22 channel 4
3001: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
3003: AA           db   $AA                 ; NOTE    A2   1/4
3004: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3005: 8A           db   $8A                 ; NOTE    A2   1/8
3006: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3007: 8A           db   $8A                 ; NOTE    A2   1/8
3008: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3009: 8A           db   $8A                 ; NOTE    A2   1/8
300A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
300B: 8A           db   $8A                 ; NOTE    A2   1/8
300C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
300D: 8A           db   $8A                 ; NOTE    A2   1/8
300E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
300F: 8A           db   $8A                 ; NOTE    A2   1/8
3010: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3011: 8A           db   $8A                 ; NOTE    A2   1/8
3012: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3013: 8A           db   $8A                 ; NOTE    A2   1/8
3014: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3015: 8A           db   $8A                 ; NOTE    A2   1/8
3016: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3017: 85           db   $85                 ; NOTE    E2   1/8
3018: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3019: 85           db   $85                 ; NOTE    E2   1/8
301A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
301B: 85           db   $85                 ; NOTE    E2   1/8
301C: C5           db   $C5                 ; NOTE    E2   1/2
301D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
301E: 85           db   $85                 ; NOTE    E2   1/8
301F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3020: 85           db   $85                 ; NOTE    E2   1/8
3021: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3022: 85           db   $85                 ; NOTE    E2   1/8
3023: FF           db   $FF                 ; END
; song $22 channel 5
3024: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
3026: 6A           db   $6A                 ; NOTE    A2   1/16
3027: 6A           db   $6A                 ; NOTE    A2   1/16
3028: 6A           db   $6A                 ; NOTE    A2   1/16
3029: 6A           db   $6A                 ; NOTE    A2   1/16
302A: 8A           db   $8A                 ; NOTE    A2   1/8
302B: 8A           db   $8A                 ; NOTE    A2   1/8
302C: 6A           db   $6A                 ; NOTE    A2   1/16
302D: 6A           db   $6A                 ; NOTE    A2   1/16
302E: 6A           db   $6A                 ; NOTE    A2   1/16
302F: 6A           db   $6A                 ; NOTE    A2   1/16
3030: 8A           db   $8A                 ; NOTE    A2   1/8
3031: 8A           db   $8A                 ; NOTE    A2   1/8
3032: 4A           db   $4A                 ; NOTE    A2   1/32
3033: 4A           db   $4A                 ; NOTE    A2   1/32
3034: 4A           db   $4A                 ; NOTE    A2   1/32
3035: 4A           db   $4A                 ; NOTE    A2   1/32
3036: 4A           db   $4A                 ; NOTE    A2   1/32
3037: 4A           db   $4A                 ; NOTE    A2   1/32
3038: 4A           db   $4A                 ; NOTE    A2   1/32
3039: 4A           db   $4A                 ; NOTE    A2   1/32
303A: 4A           db   $4A                 ; NOTE    A2   1/32
303B: 4A           db   $4A                 ; NOTE    A2   1/32
303C: 4A           db   $4A                 ; NOTE    A2   1/32
303D: 4A           db   $4A                 ; NOTE    A2   1/32
303E: 4A           db   $4A                 ; NOTE    A2   1/32
303F: 4A           db   $4A                 ; NOTE    A2   1/32
3040: 4A           db   $4A                 ; NOTE    A2   1/32
3041: 4A           db   $4A                 ; NOTE    A2   1/32
3042: 8A           db   $8A                 ; NOTE    A2   1/8
3043: 8A           db   $8A                 ; NOTE    A2   1/8
3044: 6A           db   $6A                 ; NOTE    A2   1/16
3045: 6A           db   $6A                 ; NOTE    A2   1/16
3046: 6A           db   $6A                 ; NOTE    A2   1/16
3047: 6A           db   $6A                 ; NOTE    A2   1/16
3048: FF           db   $FF                 ; END

;--------------------------------------------------------------------------------
; SONG $23 SFX_RUMBLE: end-of-area gate battle, loops
;--------------------------------------------------------------------------------
SONG23_RUMBLE:
3049: CD 00 02     call CLEAR_MUSIC_LAYER2
304C: 21 52 30     ld   hl,L3052
304F: C3 24 02     jp   START_SONG
L3052:
3052: 06           db   $06                 ; tempo 6
3053: 6B 30 0D 03  db   $6B,$30,$0D,$03     ; channel 0 (chip 1): data L306B, voice 13, gate 3/16
3057: AD 30 0D 03  db   $AD,$30,$0D,$03     ; channel 1 (chip 1): data L30AD, voice 13, gate 3/16
305B: EF 30 0D 03  db   $EF,$30,$0D,$03     ; channel 2 (chip 1): data L30EF, voice 13, gate 3/16
305F: 31 31 0D 03  db   $31,$31,$0D,$03     ; channel 3 (chip 2): data L3131, voice 13, gate 3/16
3063: 73 31 0B 03  db   $73,$31,$0B,$03     ; channel 4 (chip 2): data L3173, voice 11, gate 3/16
3067: B5 31 0B 03  db   $B5,$31,$0B,$03     ; channel 5 (chip 2): data L31B5, voice 11, gate 3/16
; song $23 channel 0
L306B:
306B: 1F 30        db   $1F,$30             ; OCTAVE  48          ; pitch 1 = C#4
306D: 76           db   $76                 ; NOTE    A#5  1/16
306E: 75           db   $75                 ; NOTE    A5   1/16
306F: 60           db   $60                 ; REST    1/16
3070: 74           db   $74                 ; NOTE    G#5  1/16
3071: 93           db   $93                 ; NOTE    G5   1/8
3072: 76           db   $76                 ; NOTE    A#5  1/16
3073: 75           db   $75                 ; NOTE    A5   1/16
3074: 60           db   $60                 ; REST    1/16
3075: 74           db   $74                 ; NOTE    G#5  1/16
3076: 93           db   $93                 ; NOTE    G5   1/8
3077: 99           db   $99                 ; NOTE    C#6  1/8
3078: 99           db   $99                 ; NOTE    C#6  1/8
3079: 76           db   $76                 ; NOTE    A#5  1/16
307A: 75           db   $75                 ; NOTE    A5   1/16
307B: 60           db   $60                 ; REST    1/16
307C: 74           db   $74                 ; NOTE    G#5  1/16
307D: 93           db   $93                 ; NOTE    G5   1/8
307E: 76           db   $76                 ; NOTE    A#5  1/16
307F: 75           db   $75                 ; NOTE    A5   1/16
3080: 60           db   $60                 ; REST    1/16
3081: 74           db   $74                 ; NOTE    G#5  1/16
3082: 93           db   $93                 ; NOTE    G5   1/8
3083: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3084: 99           db   $99                 ; NOTE    C#6  1/8
3085: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3086: 99           db   $99                 ; NOTE    C#6  1/8
3087: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3088: 99           db   $99                 ; NOTE    C#6  1/8
3089: 1F 35        db   $1F,$35             ; OCTAVE  53          ; pitch 1 = F#4
308B: 76           db   $76                 ; NOTE    D#6  1/16
308C: 75           db   $75                 ; NOTE    D6   1/16
308D: 60           db   $60                 ; REST    1/16
308E: 74           db   $74                 ; NOTE    C#6  1/16
308F: 93           db   $93                 ; NOTE    C6   1/8
3090: 76           db   $76                 ; NOTE    D#6  1/16
3091: 75           db   $75                 ; NOTE    D6   1/16
3092: 60           db   $60                 ; REST    1/16
3093: 74           db   $74                 ; NOTE    C#6  1/16
3094: 93           db   $93                 ; NOTE    C6   1/8
3095: 99           db   $99                 ; NOTE    F#6  1/8
3096: 99           db   $99                 ; NOTE    F#6  1/8
3097: 76           db   $76                 ; NOTE    D#6  1/16
3098: 75           db   $75                 ; NOTE    D6   1/16
3099: 60           db   $60                 ; REST    1/16
309A: 74           db   $74                 ; NOTE    C#6  1/16
309B: 93           db   $93                 ; NOTE    C6   1/8
309C: 76           db   $76                 ; NOTE    D#6  1/16
309D: 75           db   $75                 ; NOTE    D6   1/16
309E: 60           db   $60                 ; REST    1/16
309F: 74           db   $74                 ; NOTE    C#6  1/16
30A0: 93           db   $93                 ; NOTE    C6   1/8
30A1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
30A2: 99           db   $99                 ; NOTE    F#6  1/8
30A3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
30A4: 99           db   $99                 ; NOTE    F#6  1/8
30A5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
30A6: 99           db   $99                 ; NOTE    F#6  1/8
30A7: 1F 30        db   $1F,$30             ; OCTAVE  48          ; pitch 1 = C#4
30A9: 7F 6B 30     db   $7F,$6B,$30         ; JUMP    L306B
30AC: FF           db   $FF                 ; END never reached (after a jump)
; song $23 channel 1
L30AD:
30AD: 1F 30        db   $1F,$30             ; OCTAVE  48          ; pitch 1 = C#4
30AF: 71           db   $71                 ; NOTE    F5   1/16
30B0: 71           db   $71                 ; NOTE    F5   1/16
30B1: 60           db   $60                 ; REST    1/16
30B2: 71           db   $71                 ; NOTE    F5   1/16
30B3: 91           db   $91                 ; NOTE    F5   1/8
30B4: 71           db   $71                 ; NOTE    F5   1/16
30B5: 71           db   $71                 ; NOTE    F5   1/16
30B6: 60           db   $60                 ; REST    1/16
30B7: 71           db   $71                 ; NOTE    F5   1/16
30B8: 91           db   $91                 ; NOTE    F5   1/8
30B9: 93           db   $93                 ; NOTE    G5   1/8
30BA: 93           db   $93                 ; NOTE    G5   1/8
30BB: 71           db   $71                 ; NOTE    F5   1/16
30BC: 71           db   $71                 ; NOTE    F5   1/16
30BD: 60           db   $60                 ; REST    1/16
30BE: 71           db   $71                 ; NOTE    F5   1/16
30BF: 91           db   $91                 ; NOTE    F5   1/8
30C0: 71           db   $71                 ; NOTE    F5   1/16
30C1: 71           db   $71                 ; NOTE    F5   1/16
30C2: 60           db   $60                 ; REST    1/16
30C3: 71           db   $71                 ; NOTE    F5   1/16
30C4: 91           db   $91                 ; NOTE    F5   1/8
30C5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
30C6: 93           db   $93                 ; NOTE    G5   1/8
30C7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
30C8: 93           db   $93                 ; NOTE    G5   1/8
30C9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
30CA: 93           db   $93                 ; NOTE    G5   1/8
30CB: 1F 35        db   $1F,$35             ; OCTAVE  53          ; pitch 1 = F#4
30CD: 71           db   $71                 ; NOTE    A#5  1/16
30CE: 71           db   $71                 ; NOTE    A#5  1/16
30CF: 60           db   $60                 ; REST    1/16
30D0: 71           db   $71                 ; NOTE    A#5  1/16
30D1: 91           db   $91                 ; NOTE    A#5  1/8
30D2: 71           db   $71                 ; NOTE    A#5  1/16
30D3: 71           db   $71                 ; NOTE    A#5  1/16
30D4: 60           db   $60                 ; REST    1/16
30D5: 71           db   $71                 ; NOTE    A#5  1/16
30D6: 91           db   $91                 ; NOTE    A#5  1/8
30D7: 93           db   $93                 ; NOTE    C6   1/8
30D8: 93           db   $93                 ; NOTE    C6   1/8
30D9: 71           db   $71                 ; NOTE    A#5  1/16
30DA: 71           db   $71                 ; NOTE    A#5  1/16
30DB: 60           db   $60                 ; REST    1/16
30DC: 71           db   $71                 ; NOTE    A#5  1/16
30DD: 91           db   $91                 ; NOTE    A#5  1/8
30DE: 71           db   $71                 ; NOTE    A#5  1/16
30DF: 71           db   $71                 ; NOTE    A#5  1/16
30E0: 60           db   $60                 ; REST    1/16
30E1: 71           db   $71                 ; NOTE    A#5  1/16
30E2: 91           db   $91                 ; NOTE    A#5  1/8
30E3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
30E4: 93           db   $93                 ; NOTE    C6   1/8
30E5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
30E6: 93           db   $93                 ; NOTE    C6   1/8
30E7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
30E8: 93           db   $93                 ; NOTE    C6   1/8
30E9: 1F 30        db   $1F,$30             ; OCTAVE  48          ; pitch 1 = C#4
30EB: 7F AD 30     db   $7F,$AD,$30         ; JUMP    L30AD
30EE: FF           db   $FF                 ; END never reached (after a jump)
; song $23 channel 2
L30EF:
30EF: 1F 30        db   $1F,$30             ; OCTAVE  48          ; pitch 1 = C#4
30F1: 6D           db   $6D                 ; NOTE    C#5  1/16
30F2: 6D           db   $6D                 ; NOTE    C#5  1/16
30F3: 60           db   $60                 ; REST    1/16
30F4: 6D           db   $6D                 ; NOTE    C#5  1/16
30F5: 8D           db   $8D                 ; NOTE    C#5  1/8
30F6: 6D           db   $6D                 ; NOTE    C#5  1/16
30F7: 6D           db   $6D                 ; NOTE    C#5  1/16
30F8: 60           db   $60                 ; REST    1/16
30F9: 6D           db   $6D                 ; NOTE    C#5  1/16
30FA: 8D           db   $8D                 ; NOTE    C#5  1/8
30FB: 8F           db   $8F                 ; NOTE    D#5  1/8
30FC: 8F           db   $8F                 ; NOTE    D#5  1/8
30FD: 6D           db   $6D                 ; NOTE    C#5  1/16
30FE: 6D           db   $6D                 ; NOTE    C#5  1/16
30FF: 60           db   $60                 ; REST    1/16
3100: 6D           db   $6D                 ; NOTE    C#5  1/16
3101: 8D           db   $8D                 ; NOTE    C#5  1/8
3102: 6D           db   $6D                 ; NOTE    C#5  1/16
3103: 6D           db   $6D                 ; NOTE    C#5  1/16
3104: 60           db   $60                 ; REST    1/16
3105: 6D           db   $6D                 ; NOTE    C#5  1/16
3106: 8D           db   $8D                 ; NOTE    C#5  1/8
3107: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3108: 8F           db   $8F                 ; NOTE    D#5  1/8
3109: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
310A: 8F           db   $8F                 ; NOTE    D#5  1/8
310B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
310C: 8F           db   $8F                 ; NOTE    D#5  1/8
310D: 1F 35        db   $1F,$35             ; OCTAVE  53          ; pitch 1 = F#4
310F: 6D           db   $6D                 ; NOTE    F#5  1/16
3110: 6D           db   $6D                 ; NOTE    F#5  1/16
3111: 60           db   $60                 ; REST    1/16
3112: 6D           db   $6D                 ; NOTE    F#5  1/16
3113: 8D           db   $8D                 ; NOTE    F#5  1/8
3114: 6D           db   $6D                 ; NOTE    F#5  1/16
3115: 6D           db   $6D                 ; NOTE    F#5  1/16
3116: 60           db   $60                 ; REST    1/16
3117: 6D           db   $6D                 ; NOTE    F#5  1/16
3118: 8D           db   $8D                 ; NOTE    F#5  1/8
3119: 8F           db   $8F                 ; NOTE    G#5  1/8
311A: 8F           db   $8F                 ; NOTE    G#5  1/8
311B: 6D           db   $6D                 ; NOTE    F#5  1/16
311C: 6D           db   $6D                 ; NOTE    F#5  1/16
311D: 60           db   $60                 ; REST    1/16
311E: 6D           db   $6D                 ; NOTE    F#5  1/16
311F: 8D           db   $8D                 ; NOTE    F#5  1/8
3120: 6D           db   $6D                 ; NOTE    F#5  1/16
3121: 6D           db   $6D                 ; NOTE    F#5  1/16
3122: 60           db   $60                 ; REST    1/16
3123: 6D           db   $6D                 ; NOTE    F#5  1/16
3124: 8D           db   $8D                 ; NOTE    F#5  1/8
3125: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3126: 8F           db   $8F                 ; NOTE    G#5  1/8
3127: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3128: 8F           db   $8F                 ; NOTE    G#5  1/8
3129: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
312A: 8F           db   $8F                 ; NOTE    G#5  1/8
312B: 1F 30        db   $1F,$30             ; OCTAVE  48          ; pitch 1 = C#4
312D: 7F EF 30     db   $7F,$EF,$30         ; JUMP    L30EF
3130: FF           db   $FF                 ; END never reached (after a jump)
; song $23 channel 3
L3131:
3131: 1F 30        db   $1F,$30             ; OCTAVE  48          ; pitch 1 = C#4
3133: 6A           db   $6A                 ; NOTE    A#4  1/16
3134: 69           db   $69                 ; NOTE    A4   1/16
3135: 60           db   $60                 ; REST    1/16
3136: 68           db   $68                 ; NOTE    G#4  1/16
3137: 87           db   $87                 ; NOTE    G4   1/8
3138: 6A           db   $6A                 ; NOTE    A#4  1/16
3139: 69           db   $69                 ; NOTE    A4   1/16
313A: 60           db   $60                 ; REST    1/16
313B: 68           db   $68                 ; NOTE    G#4  1/16
313C: 87           db   $87                 ; NOTE    G4   1/8
313D: 83           db   $83                 ; NOTE    D#4  1/8
313E: 83           db   $83                 ; NOTE    D#4  1/8
313F: 6A           db   $6A                 ; NOTE    A#4  1/16
3140: 69           db   $69                 ; NOTE    A4   1/16
3141: 60           db   $60                 ; REST    1/16
3142: 68           db   $68                 ; NOTE    G#4  1/16
3143: 87           db   $87                 ; NOTE    G4   1/8
3144: 6A           db   $6A                 ; NOTE    A#4  1/16
3145: 69           db   $69                 ; NOTE    A4   1/16
3146: 60           db   $60                 ; REST    1/16
3147: 68           db   $68                 ; NOTE    G#4  1/16
3148: 87           db   $87                 ; NOTE    G4   1/8
3149: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
314A: 83           db   $83                 ; NOTE    D#4  1/8
314B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
314C: 83           db   $83                 ; NOTE    D#4  1/8
314D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
314E: 83           db   $83                 ; NOTE    D#4  1/8
314F: 1F 35        db   $1F,$35             ; OCTAVE  53          ; pitch 1 = F#4
3151: 6A           db   $6A                 ; NOTE    D#5  1/16
3152: 69           db   $69                 ; NOTE    D5   1/16
3153: 60           db   $60                 ; REST    1/16
3154: 68           db   $68                 ; NOTE    C#5  1/16
3155: 87           db   $87                 ; NOTE    C5   1/8
3156: 6A           db   $6A                 ; NOTE    D#5  1/16
3157: 69           db   $69                 ; NOTE    D5   1/16
3158: 60           db   $60                 ; REST    1/16
3159: 68           db   $68                 ; NOTE    C#5  1/16
315A: 87           db   $87                 ; NOTE    C5   1/8
315B: 83           db   $83                 ; NOTE    G#4  1/8
315C: 83           db   $83                 ; NOTE    G#4  1/8
315D: 6A           db   $6A                 ; NOTE    D#5  1/16
315E: 69           db   $69                 ; NOTE    D5   1/16
315F: 60           db   $60                 ; REST    1/16
3160: 68           db   $68                 ; NOTE    C#5  1/16
3161: 87           db   $87                 ; NOTE    C5   1/8
3162: 6A           db   $6A                 ; NOTE    D#5  1/16
3163: 69           db   $69                 ; NOTE    D5   1/16
3164: 60           db   $60                 ; REST    1/16
3165: 68           db   $68                 ; NOTE    C#5  1/16
3166: 87           db   $87                 ; NOTE    C5   1/8
3167: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3168: 83           db   $83                 ; NOTE    G#4  1/8
3169: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
316A: 83           db   $83                 ; NOTE    G#4  1/8
316B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
316C: 83           db   $83                 ; NOTE    G#4  1/8
316D: 1F 30        db   $1F,$30             ; OCTAVE  48          ; pitch 1 = C#4
316F: 7F 31 31     db   $7F,$31,$31         ; JUMP    L3131
3172: FF           db   $FF                 ; END never reached (after a jump)
; song $23 channel 4
L3173:
3173: 1F 24        db   $1F,$24             ; OCTAVE  36          ; pitch 1 = C#3
3175: 6A           db   $6A                 ; NOTE    A#3  1/16
3176: 69           db   $69                 ; NOTE    A3   1/16
3177: 60           db   $60                 ; REST    1/16
3178: 68           db   $68                 ; NOTE    G#3  1/16
3179: 87           db   $87                 ; NOTE    G3   1/8
317A: 6A           db   $6A                 ; NOTE    A#3  1/16
317B: 69           db   $69                 ; NOTE    A3   1/16
317C: 60           db   $60                 ; REST    1/16
317D: 68           db   $68                 ; NOTE    G#3  1/16
317E: 87           db   $87                 ; NOTE    G3   1/8
317F: 83           db   $83                 ; NOTE    D#3  1/8
3180: 83           db   $83                 ; NOTE    D#3  1/8
3181: 6A           db   $6A                 ; NOTE    A#3  1/16
3182: 69           db   $69                 ; NOTE    A3   1/16
3183: 60           db   $60                 ; REST    1/16
3184: 68           db   $68                 ; NOTE    G#3  1/16
3185: 87           db   $87                 ; NOTE    G3   1/8
3186: 6A           db   $6A                 ; NOTE    A#3  1/16
3187: 69           db   $69                 ; NOTE    A3   1/16
3188: 60           db   $60                 ; REST    1/16
3189: 68           db   $68                 ; NOTE    G#3  1/16
318A: 87           db   $87                 ; NOTE    G3   1/8
318B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
318C: 83           db   $83                 ; NOTE    D#3  1/8
318D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
318E: 83           db   $83                 ; NOTE    D#3  1/8
318F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3190: 83           db   $83                 ; NOTE    D#3  1/8
3191: 1F 29        db   $1F,$29             ; OCTAVE  41          ; pitch 1 = F#3
3193: 6A           db   $6A                 ; NOTE    D#4  1/16
3194: 69           db   $69                 ; NOTE    D4   1/16
3195: 60           db   $60                 ; REST    1/16
3196: 68           db   $68                 ; NOTE    C#4  1/16
3197: 87           db   $87                 ; NOTE    C4   1/8
3198: 6A           db   $6A                 ; NOTE    D#4  1/16
3199: 69           db   $69                 ; NOTE    D4   1/16
319A: 60           db   $60                 ; REST    1/16
319B: 68           db   $68                 ; NOTE    C#4  1/16
319C: 87           db   $87                 ; NOTE    C4   1/8
319D: 83           db   $83                 ; NOTE    G#3  1/8
319E: 83           db   $83                 ; NOTE    G#3  1/8
319F: 6A           db   $6A                 ; NOTE    D#4  1/16
31A0: 69           db   $69                 ; NOTE    D4   1/16
31A1: 60           db   $60                 ; REST    1/16
31A2: 68           db   $68                 ; NOTE    C#4  1/16
31A3: 87           db   $87                 ; NOTE    C4   1/8
31A4: 6A           db   $6A                 ; NOTE    D#4  1/16
31A5: 69           db   $69                 ; NOTE    D4   1/16
31A6: 60           db   $60                 ; REST    1/16
31A7: 68           db   $68                 ; NOTE    C#4  1/16
31A8: 87           db   $87                 ; NOTE    C4   1/8
31A9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
31AA: 83           db   $83                 ; NOTE    G#3  1/8
31AB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
31AC: 83           db   $83                 ; NOTE    G#3  1/8
31AD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
31AE: 83           db   $83                 ; NOTE    G#3  1/8
31AF: 1F 24        db   $1F,$24             ; OCTAVE  36          ; pitch 1 = C#3
31B1: 7F 73 31     db   $7F,$73,$31         ; JUMP    L3173
31B4: FF           db   $FF                 ; END never reached (after a jump)
; song $23 channel 5
L31B5:
31B5: 1F 18        db   $1F,$18             ; OCTAVE  24          ; pitch 1 = C#2
31B7: 6A           db   $6A                 ; NOTE    A#2  1/16
31B8: 69           db   $69                 ; NOTE    A2   1/16
31B9: 60           db   $60                 ; REST    1/16
31BA: 68           db   $68                 ; NOTE    G#2  1/16
31BB: 87           db   $87                 ; NOTE    G2   1/8
31BC: 6A           db   $6A                 ; NOTE    A#2  1/16
31BD: 69           db   $69                 ; NOTE    A2   1/16
31BE: 60           db   $60                 ; REST    1/16
31BF: 68           db   $68                 ; NOTE    G#2  1/16
31C0: 87           db   $87                 ; NOTE    G2   1/8
31C1: 83           db   $83                 ; NOTE    D#2  1/8
31C2: 83           db   $83                 ; NOTE    D#2  1/8
31C3: 6A           db   $6A                 ; NOTE    A#2  1/16
31C4: 69           db   $69                 ; NOTE    A2   1/16
31C5: 60           db   $60                 ; REST    1/16
31C6: 68           db   $68                 ; NOTE    G#2  1/16
31C7: 87           db   $87                 ; NOTE    G2   1/8
31C8: 6A           db   $6A                 ; NOTE    A#2  1/16
31C9: 69           db   $69                 ; NOTE    A2   1/16
31CA: 60           db   $60                 ; REST    1/16
31CB: 68           db   $68                 ; NOTE    G#2  1/16
31CC: 87           db   $87                 ; NOTE    G2   1/8
31CD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
31CE: 83           db   $83                 ; NOTE    D#2  1/8
31CF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
31D0: 83           db   $83                 ; NOTE    D#2  1/8
31D1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
31D2: 83           db   $83                 ; NOTE    D#2  1/8
31D3: 1F 1D        db   $1F,$1D             ; OCTAVE  29          ; pitch 1 = F#2
31D5: 6A           db   $6A                 ; NOTE    D#3  1/16
31D6: 69           db   $69                 ; NOTE    D3   1/16
31D7: 60           db   $60                 ; REST    1/16
31D8: 68           db   $68                 ; NOTE    C#3  1/16
31D9: 87           db   $87                 ; NOTE    C3   1/8
31DA: 6A           db   $6A                 ; NOTE    D#3  1/16
31DB: 69           db   $69                 ; NOTE    D3   1/16
31DC: 60           db   $60                 ; REST    1/16
31DD: 68           db   $68                 ; NOTE    C#3  1/16
31DE: 87           db   $87                 ; NOTE    C3   1/8
31DF: 83           db   $83                 ; NOTE    G#2  1/8
31E0: 83           db   $83                 ; NOTE    G#2  1/8
31E1: 6A           db   $6A                 ; NOTE    D#3  1/16
31E2: 69           db   $69                 ; NOTE    D3   1/16
31E3: 60           db   $60                 ; REST    1/16
31E4: 68           db   $68                 ; NOTE    C#3  1/16
31E5: 87           db   $87                 ; NOTE    C3   1/8
31E6: 6A           db   $6A                 ; NOTE    D#3  1/16
31E7: 69           db   $69                 ; NOTE    D3   1/16
31E8: 60           db   $60                 ; REST    1/16
31E9: 68           db   $68                 ; NOTE    C#3  1/16
31EA: 87           db   $87                 ; NOTE    C3   1/8
31EB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
31EC: 83           db   $83                 ; NOTE    G#2  1/8
31ED: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
31EE: 83           db   $83                 ; NOTE    G#2  1/8
31EF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
31F0: 83           db   $83                 ; NOTE    G#2  1/8
31F1: 1F 18        db   $1F,$18             ; OCTAVE  24          ; pitch 1 = C#2
31F3: 7F B5 31     db   $7F,$B5,$31         ; JUMP    L31B5
31F6: FF           db   $FF                 ; END never reached (after a jump)

;--------------------------------------------------------------------------------
; SONG $2C SFX_AREA4PLUS: in-game theme for later areas; intro then shares $24's channel data
;--------------------------------------------------------------------------------
SONG2C_AREA4PLUS:
31F7: CD 00 02     call CLEAR_MUSIC_LAYER2
31FA: 21 00 32     ld   hl,L3200
31FD: C3 24 02     jp   START_SONG
L3200:
3200: 06           db   $06                 ; tempo 6
3201: 19 32 01 06  db   $19,$32,$01,$06     ; channel 0 (chip 1): data L3219, voice 1, gate 6/16
3205: 33 32 01 03  db   $33,$32,$01,$03     ; channel 1 (chip 1): data L3233, voice 1, gate 3/16
3209: 4D 32 01 03  db   $4D,$32,$01,$03     ; channel 2 (chip 1): data L324D, voice 1, gate 3/16
320D: 67 32 02 03  db   $67,$32,$02,$03     ; channel 3 (chip 2): data L3267, voice 2, gate 3/16
3211: 7B 32 02 03  db   $7B,$32,$02,$03     ; channel 4 (chip 2): data L327B, voice 2, gate 3/16
3215: 8F 32 06 03  db   $8F,$32,$06,$03     ; channel 5 (chip 2): data L328F, voice 6, gate 3/16
; song $2C channel 0
3219: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
321B: AA           db   $AA                 ; NOTE    A3   1/4
321C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
321D: 91           db   $91                 ; NOTE    E4   1/8
321E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
321F: 91           db   $91                 ; NOTE    E4   1/8
3220: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3221: 91           db   $91                 ; NOTE    E4   1/8
3222: B0           db   $B0                 ; NOTE    D#4  1/4
3223: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3224: 98           db   $98                 ; NOTE    B4   1/8
3225: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3226: 98           db   $98                 ; NOTE    B4   1/8
3227: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3228: 98           db   $98                 ; NOTE    B4   1/8
3229: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
322A: 96           db   $96                 ; NOTE    A4   1/8
322B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
322C: 95           db   $95                 ; NOTE    G#4  1/8
322D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
322E: 93           db   $93                 ; NOTE    F#4  1/8
322F: D5           db   $D5                 ; NOTE    G#4  1/2
3230: 7F C5 32     db   $7F,$C5,$32         ; JUMP    L32C5
; song $2C channel 1
3233: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3235: A5           db   $A5                 ; NOTE    E3   1/4
3236: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3237: 8D           db   $8D                 ; NOTE    C4   1/8
3238: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3239: 8D           db   $8D                 ; NOTE    C4   1/8
323A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
323B: 8D           db   $8D                 ; NOTE    C4   1/8
323C: AC           db   $AC                 ; NOTE    B3   1/4
323D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
323E: 93           db   $93                 ; NOTE    F#4  1/8
323F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3240: 93           db   $93                 ; NOTE    F#4  1/8
3241: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3242: 93           db   $93                 ; NOTE    F#4  1/8
3243: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3244: 91           db   $91                 ; NOTE    E4   1/8
3245: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3246: 91           db   $91                 ; NOTE    E4   1/8
3247: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3248: 91           db   $91                 ; NOTE    E4   1/8
3249: D1           db   $D1                 ; NOTE    E4   1/2
324A: 7F FE 32     db   $7F,$FE,$32         ; JUMP    L32FE
; song $2C channel 2
324D: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
324F: A1           db   $A1                 ; NOTE    C3   1/4
3250: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3251: 8A           db   $8A                 ; NOTE    A3   1/8
3252: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3253: 8A           db   $8A                 ; NOTE    A3   1/8
3254: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3255: 8A           db   $8A                 ; NOTE    A3   1/8
3256: AA           db   $AA                 ; NOTE    A3   1/4
3257: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3258: 90           db   $90                 ; NOTE    D#4  1/8
3259: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
325A: 90           db   $90                 ; NOTE    D#4  1/8
325B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
325C: 90           db   $90                 ; NOTE    D#4  1/8
325D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
325E: 8C           db   $8C                 ; NOTE    B3   1/8
325F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3260: 8C           db   $8C                 ; NOTE    B3   1/8
3261: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3262: 8C           db   $8C                 ; NOTE    B3   1/8
3263: CC           db   $CC                 ; NOTE    B3   1/2
3264: 7F 37 33     db   $7F,$37,$33         ; JUMP    L3337
; song $2C channel 3
3267: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3269: AA           db   $AA                 ; NOTE    A3   1/4
326A: 9F           db   $9F                 ; LOOP_START
326B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
326C: 8A           db   $8A                 ; NOTE    A3   1/8
326D: BF 08        db   $BF,$08             ; LOOP    8           ; play section 8 times
326F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3270: 85           db   $85                 ; NOTE    E3   1/8
3271: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3272: 85           db   $85                 ; NOTE    E3   1/8
3273: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3274: 85           db   $85                 ; NOTE    E3   1/8
3275: C5           db   $C5                 ; NOTE    E3   1/2
3276: 0C 03        db   $0C,$03             ; VOICE   12, $03       ; instrument 12, gate 3/16
3278: 7F 70 33     db   $7F,$70,$33         ; JUMP    L3370
; song $2C channel 4
327B: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
327D: AA           db   $AA                 ; NOTE    A2   1/4
327E: 9F           db   $9F                 ; LOOP_START
327F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3280: 8A           db   $8A                 ; NOTE    A2   1/8
3281: BF 08        db   $BF,$08             ; LOOP    8           ; play section 8 times
3283: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3284: 85           db   $85                 ; NOTE    E2   1/8
3285: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3286: 85           db   $85                 ; NOTE    E2   1/8
3287: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3288: 85           db   $85                 ; NOTE    E2   1/8
3289: C5           db   $C5                 ; NOTE    E2   1/2
328A: 0C 03        db   $0C,$03             ; VOICE   12, $03       ; instrument 12, gate 3/16
328C: 7F A0 33     db   $7F,$A0,$33         ; JUMP    L33A0
; song $2C channel 5
328F: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
3291: 9F           db   $9F                 ; LOOP_START
3292: 6A           db   $6A                 ; NOTE    A2   1/16
3293: 6A           db   $6A                 ; NOTE    A2   1/16
3294: 6A           db   $6A                 ; NOTE    A2   1/16
3295: 6A           db   $6A                 ; NOTE    A2   1/16
3296: 8A           db   $8A                 ; NOTE    A2   1/8
3297: 8A           db   $8A                 ; NOTE    A2   1/8
3298: BF 01        db   $BF,$01             ; LOOP    1           ; play section 1 times
329A: 9F           db   $9F                 ; LOOP_START
329B: 4A           db   $4A                 ; NOTE    A2   1/32
329C: BF 0F        db   $BF,$0F             ; LOOP    15           ; play section 15 times
329E: 8A           db   $8A                 ; NOTE    A2   1/8
329F: 8A           db   $8A                 ; NOTE    A2   1/8
32A0: 7F D0 33     db   $7F,$D0,$33         ; JUMP    L33D0

;--------------------------------------------------------------------------------
; SONG $24 SFX_MISSION2: in-game theme 2, loops
;--------------------------------------------------------------------------------
SONG24_MISSION2:
32A3: CD 00 02     call CLEAR_MUSIC_LAYER2
32A6: 21 AC 32     ld   hl,L32AC
32A9: C3 24 02     jp   START_SONG
L32AC:
32AC: 06           db   $06                 ; tempo 6
32AD: C5 32 01 03  db   $C5,$32,$01,$03     ; channel 0 (chip 1): data L32C5, voice 1, gate 3/16
32B1: FE 32 01 03  db   $FE,$32,$01,$03     ; channel 1 (chip 1): data L32FE, voice 1, gate 3/16
32B5: 37 33 01 03  db   $37,$33,$01,$03     ; channel 2 (chip 1): data L3337, voice 1, gate 3/16
32B9: 70 33 0C 03  db   $70,$33,$0C,$03     ; channel 3 (chip 2): data L3370, voice 12, gate 3/16
32BD: A0 33 0C 03  db   $A0,$33,$0C,$03     ; channel 4 (chip 2): data L33A0, voice 12, gate 3/16
32C1: D0 33 06 03  db   $D0,$33,$06,$03     ; channel 5 (chip 2): data L33D0, voice 6, gate 3/16
; song $24 channel 0
L32C5:
32C5: 1F 27        db   $1F,$27             ; OCTAVE  39          ; pitch 1 = E3
32C7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32C8: 94           db   $94                 ; NOTE    B4   1/8
32C9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32CA: 94           db   $94                 ; NOTE    B4   1/8
32CB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32CC: 94           db   $94                 ; NOTE    B4   1/8
L32CD:
32CD: DF D9        db   $DF,$D9             ; NOTE    E5   1/2.     ; dotted
32CF: 94           db   $94                 ; NOTE    B4   1/8
32D0: 94           db   $94                 ; NOTE    B4   1/8
32D1: F6           db   $F6                 ; NOTE    C#5  1
32D2: D9           db   $D9                 ; NOTE    E5   1/2
32D3: DF 99        db   $DF,$99             ; NOTE    E5   1/8.     ; dotted
32D5: DF 94        db   $DF,$94             ; NOTE    B4   1/8.     ; dotted
32D7: 97           db   $97                 ; NOTE    D5   1/8
32D8: DF D6        db   $DF,$D6             ; NOTE    C#5  1/2.     ; dotted
32DA: 96           db   $96                 ; NOTE    C#5  1/8
32DB: 96           db   $96                 ; NOTE    C#5  1/8
32DC: DF B7        db   $DF,$B7             ; NOTE    D5   1/4.     ; dotted
32DE: 97           db   $97                 ; NOTE    D5   1/8
32DF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32E0: B5           db   $B5                 ; NOTE    C5   1/4
32E1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32E2: B7           db   $B7                 ; NOTE    D5   1/4
32E3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32E4: B5           db   $B5                 ; NOTE    C5   1/4
32E5: 54           db   $54                 ; NOTE    B4   1/32
32E6: 40           db   $40                 ; REST    1/32
32E7: 80           db   $80                 ; REST    1/8
32E8: 72           db   $72                 ; NOTE    A4   1/16
32E9: D4           db   $D4                 ; NOTE    B4   1/2
32EA: 94           db   $94                 ; NOTE    B4   1/8
32EB: 94           db   $94                 ; NOTE    B4   1/8
32EC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32ED: B2           db   $B2                 ; NOTE    A4   1/4
32EE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32EF: AE           db   $AE                 ; NOTE    F4   1/4
32F0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32F1: B2           db   $B2                 ; NOTE    A4   1/4
32F2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32F3: B4           db   $B4                 ; NOTE    B4   1/4
32F4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32F5: B2           db   $B2                 ; NOTE    A4   1/4
32F6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
32F7: B4           db   $B4                 ; NOTE    B4   1/4
32F8: F1           db   $F1                 ; NOTE    G#4  1
32F9: E0           db   $E0                 ; REST    1
32FA: 7F CD 32     db   $7F,$CD,$32         ; JUMP    L32CD
32FD: FF           db   $FF                 ; END never reached (after a jump)
; song $24 channel 1
L32FE:
32FE: 1F 27        db   $1F,$27             ; OCTAVE  39          ; pitch 1 = E3
3300: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3301: 92           db   $92                 ; NOTE    A4   1/8
3302: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3303: 92           db   $92                 ; NOTE    A4   1/8
3304: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3305: 92           db   $92                 ; NOTE    A4   1/8
L3306:
3306: DF D4        db   $DF,$D4             ; NOTE    B4   1/2.     ; dotted
3308: 90           db   $90                 ; NOTE    G4   1/8
3309: 90           db   $90                 ; NOTE    G4   1/8
330A: F2           db   $F2                 ; NOTE    A4   1
330B: D4           db   $D4                 ; NOTE    B4   1/2
330C: DF 94        db   $DF,$94             ; NOTE    B4   1/8.     ; dotted
330E: DF 90        db   $DF,$90             ; NOTE    G4   1/8.     ; dotted
3310: 94           db   $94                 ; NOTE    B4   1/8
3311: DF D2        db   $DF,$D2             ; NOTE    A4   1/2.     ; dotted
3313: 92           db   $92                 ; NOTE    A4   1/8
3314: 92           db   $92                 ; NOTE    A4   1/8
3315: DF B2        db   $DF,$B2             ; NOTE    A4   1/4.     ; dotted
3317: 92           db   $92                 ; NOTE    A4   1/8
3318: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3319: B2           db   $B2                 ; NOTE    A4   1/4
331A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
331B: B2           db   $B2                 ; NOTE    A4   1/4
331C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
331D: B2           db   $B2                 ; NOTE    A4   1/4
331E: 51           db   $51                 ; NOTE    G#4  1/32
331F: 40           db   $40                 ; REST    1/32
3320: 80           db   $80                 ; REST    1/8
3321: 6F           db   $6F                 ; NOTE    F#4  1/16
3322: D1           db   $D1                 ; NOTE    G#4  1/2
3323: 91           db   $91                 ; NOTE    G#4  1/8
3324: 91           db   $91                 ; NOTE    G#4  1/8
3325: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3326: AE           db   $AE                 ; NOTE    F4   1/4
3327: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3328: AB           db   $AB                 ; NOTE    D4   1/4
3329: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
332A: AE           db   $AE                 ; NOTE    F4   1/4
332B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
332C: AE           db   $AE                 ; NOTE    F4   1/4
332D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
332E: AE           db   $AE                 ; NOTE    F4   1/4
332F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3330: AE           db   $AE                 ; NOTE    F4   1/4
3331: ED           db   $ED                 ; NOTE    E4   1
3332: E0           db   $E0                 ; REST    1
3333: 7F 06 33     db   $7F,$06,$33         ; JUMP    L3306
3336: FF           db   $FF                 ; END never reached (after a jump)
; song $24 channel 2
L3337:
3337: 1F 27        db   $1F,$27             ; OCTAVE  39          ; pitch 1 = E3
3339: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
333A: 8F           db   $8F                 ; NOTE    F#4  1/8
333B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
333C: 8F           db   $8F                 ; NOTE    F#4  1/8
333D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
333E: 8F           db   $8F                 ; NOTE    F#4  1/8
L333F:
333F: DF D0        db   $DF,$D0             ; NOTE    G4   1/2.     ; dotted
3341: 8D           db   $8D                 ; NOTE    E4   1/8
3342: 8D           db   $8D                 ; NOTE    E4   1/8
3343: ED           db   $ED                 ; NOTE    E4   1
3344: D0           db   $D0                 ; NOTE    G4   1/2
3345: DF 90        db   $DF,$90             ; NOTE    G4   1/8.     ; dotted
3347: DF 8D        db   $DF,$8D             ; NOTE    E4   1/8.     ; dotted
3349: 90           db   $90                 ; NOTE    G4   1/8
334A: DF CD        db   $DF,$CD             ; NOTE    E4   1/2.     ; dotted
334C: 8D           db   $8D                 ; NOTE    E4   1/8
334D: 8D           db   $8D                 ; NOTE    E4   1/8
334E: DF AE        db   $DF,$AE             ; NOTE    F4   1/4.     ; dotted
3350: 8E           db   $8E                 ; NOTE    F4   1/8
3351: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3352: AE           db   $AE                 ; NOTE    F4   1/4
3353: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3354: AE           db   $AE                 ; NOTE    F4   1/4
3355: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3356: AE           db   $AE                 ; NOTE    F4   1/4
3357: 4D           db   $4D                 ; NOTE    E4   1/32
3358: 40           db   $40                 ; REST    1/32
3359: 80           db   $80                 ; REST    1/8
335A: 6B           db   $6B                 ; NOTE    D4   1/16
335B: CD           db   $CD                 ; NOTE    E4   1/2
335C: 8D           db   $8D                 ; NOTE    E4   1/8
335D: 8D           db   $8D                 ; NOTE    E4   1/8
335E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
335F: AB           db   $AB                 ; NOTE    D4   1/4
3360: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3361: A6           db   $A6                 ; NOTE    A3   1/4
3362: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3363: AB           db   $AB                 ; NOTE    D4   1/4
3364: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3365: AB           db   $AB                 ; NOTE    D4   1/4
3366: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3367: AB           db   $AB                 ; NOTE    D4   1/4
3368: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3369: AB           db   $AB                 ; NOTE    D4   1/4
336A: E8           db   $E8                 ; NOTE    B3   1
336B: E0           db   $E0                 ; REST    1
336C: 7F 3F 33     db   $7F,$3F,$33         ; JUMP    L333F
336F: FF           db   $FF                 ; END never reached (after a jump)
; song $24 channel 3
L3370:
3370: 1F 1B        db   $1F,$1B             ; OCTAVE  27          ; pitch 1 = E2
3372: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3373: 88           db   $88                 ; NOTE    B2   1/8
3374: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3375: 88           db   $88                 ; NOTE    B2   1/8
3376: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3377: 88           db   $88                 ; NOTE    B2   1/8
L3378:
3378: AD           db   $AD                 ; NOTE    E3   1/4
3379: A8           db   $A8                 ; NOTE    B2   1/4
337A: AD           db   $AD                 ; NOTE    E3   1/4
337B: A8           db   $A8                 ; NOTE    B2   1/4
337C: B2           db   $B2                 ; NOTE    A3   1/4
337D: AD           db   $AD                 ; NOTE    E3   1/4
337E: B2           db   $B2                 ; NOTE    A3   1/4
337F: AD           db   $AD                 ; NOTE    E3   1/4
3380: AD           db   $AD                 ; NOTE    E3   1/4
3381: A8           db   $A8                 ; NOTE    B2   1/4
3382: AD           db   $AD                 ; NOTE    E3   1/4
3383: A8           db   $A8                 ; NOTE    B2   1/4
3384: B2           db   $B2                 ; NOTE    A3   1/4
3385: AD           db   $AD                 ; NOTE    E3   1/4
3386: B2           db   $B2                 ; NOTE    A3   1/4
3387: AD           db   $AD                 ; NOTE    E3   1/4
3388: AE           db   $AE                 ; NOTE    F3   1/4
3389: A9           db   $A9                 ; NOTE    C3   1/4
338A: AE           db   $AE                 ; NOTE    F3   1/4
338B: A9           db   $A9                 ; NOTE    C3   1/4
338C: AD           db   $AD                 ; NOTE    E3   1/4
338D: A8           db   $A8                 ; NOTE    B2   1/4
338E: AD           db   $AD                 ; NOTE    E3   1/4
338F: A8           db   $A8                 ; NOTE    B2   1/4
3390: AB           db   $AB                 ; NOTE    D3   1/4
3391: A6           db   $A6                 ; NOTE    A2   1/4
3392: AB           db   $AB                 ; NOTE    D3   1/4
3393: A6           db   $A6                 ; NOTE    A2   1/4
3394: AD           db   $AD                 ; NOTE    E3   1/4
3395: A8           db   $A8                 ; NOTE    B2   1/4
3396: AD           db   $AD                 ; NOTE    E3   1/4
3397: A8           db   $A8                 ; NOTE    B2   1/4
3398: AD           db   $AD                 ; NOTE    E3   1/4
3399: A8           db   $A8                 ; NOTE    B2   1/4
339A: AD           db   $AD                 ; NOTE    E3   1/4
339B: A8           db   $A8                 ; NOTE    B2   1/4
339C: 7F 78 33     db   $7F,$78,$33         ; JUMP    L3378
339F: FF           db   $FF                 ; END never reached (after a jump)
; song $24 channel 4
L33A0:
33A0: 1F 0F        db   $1F,$0F             ; OCTAVE  15          ; pitch 1 = E1
33A2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33A3: 88           db   $88                 ; NOTE    B1   1/8
33A4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33A5: 88           db   $88                 ; NOTE    B1   1/8
33A6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33A7: 88           db   $88                 ; NOTE    B1   1/8
L33A8:
33A8: AD           db   $AD                 ; NOTE    E2   1/4
33A9: A8           db   $A8                 ; NOTE    B1   1/4
33AA: AD           db   $AD                 ; NOTE    E2   1/4
33AB: A8           db   $A8                 ; NOTE    B1   1/4
33AC: B2           db   $B2                 ; NOTE    A2   1/4
33AD: AD           db   $AD                 ; NOTE    E2   1/4
33AE: B2           db   $B2                 ; NOTE    A2   1/4
33AF: AD           db   $AD                 ; NOTE    E2   1/4
33B0: AD           db   $AD                 ; NOTE    E2   1/4
33B1: A8           db   $A8                 ; NOTE    B1   1/4
33B2: AD           db   $AD                 ; NOTE    E2   1/4
33B3: A8           db   $A8                 ; NOTE    B1   1/4
33B4: B2           db   $B2                 ; NOTE    A2   1/4
33B5: AD           db   $AD                 ; NOTE    E2   1/4
33B6: B2           db   $B2                 ; NOTE    A2   1/4
33B7: AD           db   $AD                 ; NOTE    E2   1/4
33B8: AE           db   $AE                 ; NOTE    F2   1/4
33B9: A9           db   $A9                 ; NOTE    C2   1/4
33BA: AE           db   $AE                 ; NOTE    F2   1/4
33BB: A9           db   $A9                 ; NOTE    C2   1/4
33BC: AD           db   $AD                 ; NOTE    E2   1/4
33BD: A8           db   $A8                 ; NOTE    B1   1/4
33BE: AD           db   $AD                 ; NOTE    E2   1/4
33BF: A8           db   $A8                 ; NOTE    B1   1/4
33C0: AB           db   $AB                 ; NOTE    D2   1/4
33C1: A6           db   $A6                 ; NOTE    A1   1/4
33C2: AB           db   $AB                 ; NOTE    D2   1/4
33C3: A6           db   $A6                 ; NOTE    A1   1/4
33C4: AD           db   $AD                 ; NOTE    E2   1/4
33C5: A8           db   $A8                 ; NOTE    B1   1/4
33C6: AD           db   $AD                 ; NOTE    E2   1/4
33C7: A8           db   $A8                 ; NOTE    B1   1/4
33C8: AD           db   $AD                 ; NOTE    E2   1/4
33C9: A8           db   $A8                 ; NOTE    B1   1/4
33CA: AD           db   $AD                 ; NOTE    E2   1/4
33CB: A8           db   $A8                 ; NOTE    B1   1/4
33CC: 7F A8 33     db   $7F,$A8,$33         ; JUMP    L33A8
33CF: FF           db   $FF                 ; END never reached (after a jump)
; song $24 channel 5
L33D0:
33D0: 1F 1B        db   $1F,$1B             ; OCTAVE  27          ; pitch 1 = E2
33D2: 41           db   $41                 ; NOTE    E2   1/32
33D3: 41           db   $41                 ; NOTE    E2   1/32
33D4: 41           db   $41                 ; NOTE    E2   1/32
33D5: 41           db   $41                 ; NOTE    E2   1/32
33D6: 41           db   $41                 ; NOTE    E2   1/32
33D7: 41           db   $41                 ; NOTE    E2   1/32
33D8: 41           db   $41                 ; NOTE    E2   1/32
33D9: 41           db   $41                 ; NOTE    E2   1/32
L33DA:
33DA: 9F           db   $9F                 ; LOOP_START
33DB: A1           db   $A1                 ; NOTE    E2   1/4
33DC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33DD: 81           db   $81                 ; NOTE    E2   1/8
33DE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33DF: 81           db   $81                 ; NOTE    E2   1/8
33E0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33E1: 81           db   $81                 ; NOTE    E2   1/8
33E2: BF 02        db   $BF,$02             ; LOOP    2           ; play section 2 times
33E4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33E5: 81           db   $81                 ; NOTE    E2   1/8
33E6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33E7: 81           db   $81                 ; NOTE    E2   1/8
33E8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33E9: 81           db   $81                 ; NOTE    E2   1/8
33EA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33EB: 81           db   $81                 ; NOTE    E2   1/8
33EC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33ED: 81           db   $81                 ; NOTE    E2   1/8
33EE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33EF: 81           db   $81                 ; NOTE    E2   1/8
33F0: 9F           db   $9F                 ; LOOP_START
33F1: A1           db   $A1                 ; NOTE    E2   1/4
33F2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33F3: 81           db   $81                 ; NOTE    E2   1/8
33F4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33F5: 81           db   $81                 ; NOTE    E2   1/8
33F6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
33F7: 81           db   $81                 ; NOTE    E2   1/8
33F8: BF 02        db   $BF,$02             ; LOOP    2           ; play section 2 times
33FA: 81           db   $81                 ; NOTE    E2   1/8
33FB: 81           db   $81                 ; NOTE    E2   1/8
33FC: 81           db   $81                 ; NOTE    E2   1/8
33FD: 81           db   $81                 ; NOTE    E2   1/8
33FE: 9F           db   $9F                 ; LOOP_START
33FF: A1           db   $A1                 ; NOTE    E2   1/4
3400: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3401: 81           db   $81                 ; NOTE    E2   1/8
3402: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3403: 81           db   $81                 ; NOTE    E2   1/8
3404: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3405: 81           db   $81                 ; NOTE    E2   1/8
3406: BF 02        db   $BF,$02             ; LOOP    2           ; play section 2 times
3408: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3409: 81           db   $81                 ; NOTE    E2   1/8
340A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
340B: 81           db   $81                 ; NOTE    E2   1/8
340C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
340D: 81           db   $81                 ; NOTE    E2   1/8
340E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
340F: 81           db   $81                 ; NOTE    E2   1/8
3410: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3411: 81           db   $81                 ; NOTE    E2   1/8
3412: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3413: 81           db   $81                 ; NOTE    E2   1/8
3414: 9F           db   $9F                 ; LOOP_START
3415: A1           db   $A1                 ; NOTE    E2   1/4
3416: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3417: 81           db   $81                 ; NOTE    E2   1/8
3418: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3419: 81           db   $81                 ; NOTE    E2   1/8
341A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
341B: 81           db   $81                 ; NOTE    E2   1/8
341C: BF 02        db   $BF,$02             ; LOOP    2           ; play section 2 times
341E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
341F: 81           db   $81                 ; NOTE    E2   1/8
3420: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3421: 81           db   $81                 ; NOTE    E2   1/8
3422: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3423: 81           db   $81                 ; NOTE    E2   1/8
3424: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3425: 81           db   $81                 ; NOTE    E2   1/8
3426: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3427: 81           db   $81                 ; NOTE    E2   1/8
3428: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3429: 81           db   $81                 ; NOTE    E2   1/8
342A: A1           db   $A1                 ; NOTE    E2   1/4
342B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
342C: 81           db   $81                 ; NOTE    E2   1/8
342D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
342E: 81           db   $81                 ; NOTE    E2   1/8
342F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3430: 81           db   $81                 ; NOTE    E2   1/8
3431: 81           db   $81                 ; NOTE    E2   1/8
3432: 81           db   $81                 ; NOTE    E2   1/8
3433: 81           db   $81                 ; NOTE    E2   1/8
3434: 81           db   $81                 ; NOTE    E2   1/8
3435: 7F DA 33     db   $7F,$DA,$33         ; JUMP    L33DA
3438: FF           db   $FF                 ; END never reached (after a jump)

;--------------------------------------------------------------------------------
; SONG $25 SFX_CLEARED: area cleared
;--------------------------------------------------------------------------------
SONG25_CLEARED:
3439: CD 09 02     call CLEAR_MUSIC_LAYER3
343C: 21 42 34     ld   hl,L3442
343F: C3 24 02     jp   START_SONG
L3442:
3442: 07           db   $07                 ; tempo 7
3443: 5B 34 01 06  db   $5B,$34,$01,$06     ; channel 0 (chip 1): data L345B, voice 1, gate 6/16
3447: 8A 34 01 03  db   $8A,$34,$01,$03     ; channel 1 (chip 1): data L348A, voice 1, gate 3/16
344B: B8 34 01 03  db   $B8,$34,$01,$03     ; channel 2 (chip 1): data L34B8, voice 1, gate 3/16
344F: E6 34 02 03  db   $E6,$34,$02,$03     ; channel 3 (chip 2): data L34E6, voice 2, gate 3/16
3453: 18 35 02 03  db   $18,$35,$02,$03     ; channel 4 (chip 2): data L3518, voice 2, gate 3/16
3457: 4A 35 06 03  db   $4A,$35,$06,$03     ; channel 5 (chip 2): data L354A, voice 6, gate 3/16
; song $25 channel 0
345B: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
345D: B6           db   $B6                 ; NOTE    A4   1/4
345E: 96           db   $96                 ; NOTE    A4   1/8
345F: 96           db   $96                 ; NOTE    A4   1/8
3460: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3461: 99           db   $99                 ; NOTE    C5   1/8
3462: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3463: 96           db   $96                 ; NOTE    A4   1/8
3464: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3465: 99           db   $99                 ; NOTE    C5   1/8
3466: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3467: 9B           db   $9B                 ; NOTE    D5   1/8
3468: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3469: 96           db   $96                 ; NOTE    A4   1/8
346A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
346B: 9B           db   $9B                 ; NOTE    D5   1/8
346C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
346D: 9D           db   $9D                 ; NOTE    E5   1/8
346E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
346F: 80           db   $80                 ; REST    1/8
3470: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3471: 9B           db   $9B                 ; NOTE    D5   1/8
3472: DD           db   $DD                 ; NOTE    E5   1/2
3473: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
3475: 1F 29        db   $1F,$29             ; OCTAVE  41          ; pitch 1 = F#3
3477: DF B9        db   $DF,$B9             ; NOTE    F#5  1/4.     ; dotted
3479: 99           db   $99                 ; NOTE    F#5  1/8
347A: B7           db   $B7                 ; NOTE    E5   1/4
347B: 94           db   $94                 ; NOTE    C#5  1/8
347C: 92           db   $92                 ; NOTE    B4   1/8
347D: 74           db   $74                 ; NOTE    C#5  1/16
347E: 72           db   $72                 ; NOTE    B4   1/16
347F: B1           db   $B1                 ; NOTE    A#4  1/4
3480: 94           db   $94                 ; NOTE    C#5  1/8
3481: B7           db   $B7                 ; NOTE    E5   1/4
3482: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3483: 9B           db   $9B                 ; NOTE    G#5  1/8
3484: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3485: 99           db   $99                 ; NOTE    F#5  1/8
3486: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3487: 9B           db   $9B                 ; NOTE    G#5  1/8
3488: FD           db   $FD                 ; NOTE    A#5  1
3489: FF           db   $FF                 ; END
; song $25 channel 1
348A: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
348C: B1           db   $B1                 ; NOTE    E4   1/4
348D: 91           db   $91                 ; NOTE    E4   1/8
348E: 91           db   $91                 ; NOTE    E4   1/8
348F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3490: 94           db   $94                 ; NOTE    G4   1/8
3491: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3492: 91           db   $91                 ; NOTE    E4   1/8
3493: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3494: 94           db   $94                 ; NOTE    G4   1/8
3495: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3496: 96           db   $96                 ; NOTE    A4   1/8
3497: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3498: 93           db   $93                 ; NOTE    F#4  1/8
3499: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
349A: 96           db   $96                 ; NOTE    A4   1/8
349B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
349C: 98           db   $98                 ; NOTE    B4   1/8
349D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
349E: 80           db   $80                 ; REST    1/8
349F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34A0: 96           db   $96                 ; NOTE    A4   1/8
34A1: D8           db   $D8                 ; NOTE    B4   1/2
34A2: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
34A4: 1F 29        db   $1F,$29             ; OCTAVE  41          ; pitch 1 = F#3
34A6: DF B4        db   $DF,$B4             ; NOTE    C#5  1/4.     ; dotted
34A8: 94           db   $94                 ; NOTE    C#5  1/8
34A9: B2           db   $B2                 ; NOTE    B4   1/4
34AA: 8F           db   $8F                 ; NOTE    G#4  1/8
34AB: 8F           db   $8F                 ; NOTE    G#4  1/8
34AC: DF AD        db   $DF,$AD             ; NOTE    F#4  1/4.     ; dotted
34AE: 91           db   $91                 ; NOTE    A#4  1/8
34AF: B2           db   $B2                 ; NOTE    B4   1/4
34B0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34B1: 97           db   $97                 ; NOTE    E5   1/8
34B2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34B3: 97           db   $97                 ; NOTE    E5   1/8
34B4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34B5: 97           db   $97                 ; NOTE    E5   1/8
34B6: FA           db   $FA                 ; NOTE    G5   1
34B7: FF           db   $FF                 ; END
; song $25 channel 2
34B8: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
34BA: AE           db   $AE                 ; NOTE    C#4  1/4
34BB: 8E           db   $8E                 ; NOTE    C#4  1/8
34BC: 8E           db   $8E                 ; NOTE    C#4  1/8
34BD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34BE: 91           db   $91                 ; NOTE    E4   1/8
34BF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34C0: 8E           db   $8E                 ; NOTE    C#4  1/8
34C1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34C2: 91           db   $91                 ; NOTE    E4   1/8
34C3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34C4: 94           db   $94                 ; NOTE    G4   1/8
34C5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34C6: 8F           db   $8F                 ; NOTE    D4   1/8
34C7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34C8: 94           db   $94                 ; NOTE    G4   1/8
34C9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34CA: 95           db   $95                 ; NOTE    G#4  1/8
34CB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34CC: 80           db   $80                 ; REST    1/8
34CD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34CE: 94           db   $94                 ; NOTE    G4   1/8
34CF: D5           db   $D5                 ; NOTE    G#4  1/2
34D0: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
34D2: 1F 29        db   $1F,$29             ; OCTAVE  41          ; pitch 1 = F#3
34D4: DF B1        db   $DF,$B1             ; NOTE    A#4  1/4.     ; dotted
34D6: 91           db   $91                 ; NOTE    A#4  1/8
34D7: AF           db   $AF                 ; NOTE    G#4  1/4
34D8: 8B           db   $8B                 ; NOTE    E4   1/8
34D9: 8B           db   $8B                 ; NOTE    E4   1/8
34DA: DF A8        db   $DF,$A8             ; NOTE    C#4  1/4.     ; dotted
34DC: 8D           db   $8D                 ; NOTE    F#4  1/8
34DD: AF           db   $AF                 ; NOTE    G#4  1/4
34DE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34DF: 92           db   $92                 ; NOTE    B4   1/8
34E0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34E1: 92           db   $92                 ; NOTE    B4   1/8
34E2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34E3: 92           db   $92                 ; NOTE    B4   1/8
34E4: F6           db   $F6                 ; NOTE    D#5  1
34E5: FF           db   $FF                 ; END
; song $25 channel 3
34E6: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
34E8: AA           db   $AA                 ; NOTE    A4   1/4
34E9: 8A           db   $8A                 ; NOTE    A4   1/8
34EA: 8A           db   $8A                 ; NOTE    A4   1/8
34EB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34EC: 8D           db   $8D                 ; NOTE    C5   1/8
34ED: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34EE: 8A           db   $8A                 ; NOTE    A4   1/8
34EF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34F0: 8D           db   $8D                 ; NOTE    C5   1/8
34F1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34F2: 8F           db   $8F                 ; NOTE    D5   1/8
34F3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34F4: 8A           db   $8A                 ; NOTE    A4   1/8
34F5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34F6: 8F           db   $8F                 ; NOTE    D5   1/8
34F7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34F8: 91           db   $91                 ; NOTE    E5   1/8
34F9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34FA: 80           db   $80                 ; REST    1/8
34FB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
34FC: 8F           db   $8F                 ; NOTE    D5   1/8
34FD: D1           db   $D1                 ; NOTE    E5   1/2
34FE: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
3500: 1F 1D        db   $1F,$1D             ; OCTAVE  29          ; pitch 1 = F#2
3502: A0           db   $A0                 ; REST    1/4
3503: AD           db   $AD                 ; NOTE    F#3  1/4
3504: DF A8        db   $DF,$A8             ; NOTE    C#3  1/4.     ; dotted
3506: 88           db   $88                 ; NOTE    C#3  1/8
3507: 8D           db   $8D                 ; NOTE    F#3  1/8
3508: 8D           db   $8D                 ; NOTE    F#3  1/8
3509: 91           db   $91                 ; NOTE    A#3  1/8
350A: 8D           db   $8D                 ; NOTE    F#3  1/8
350B: AB           db   $AB                 ; NOTE    E3   1/4
350C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
350D: 8B           db   $8B                 ; NOTE    E3   1/8
350E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
350F: 8B           db   $8B                 ; NOTE    E3   1/8
3510: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3511: 8B           db   $8B                 ; NOTE    E3   1/8
3512: 8A           db   $8A                 ; NOTE    D#3  1/8
3513: 85           db   $85                 ; NOTE    A#2  1/8
3514: 8A           db   $8A                 ; NOTE    D#3  1/8
3515: 85           db   $85                 ; NOTE    A#2  1/8
3516: CA           db   $CA                 ; NOTE    D#3  1/2
3517: FF           db   $FF                 ; END
; song $25 channel 4
3518: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
351A: AA           db   $AA                 ; NOTE    A3   1/4
351B: 8A           db   $8A                 ; NOTE    A3   1/8
351C: 8A           db   $8A                 ; NOTE    A3   1/8
351D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
351E: 8D           db   $8D                 ; NOTE    C4   1/8
351F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3520: 8A           db   $8A                 ; NOTE    A3   1/8
3521: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3522: 8D           db   $8D                 ; NOTE    C4   1/8
3523: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3524: 8F           db   $8F                 ; NOTE    D4   1/8
3525: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3526: 8A           db   $8A                 ; NOTE    A3   1/8
3527: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3528: 8F           db   $8F                 ; NOTE    D4   1/8
3529: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
352A: 91           db   $91                 ; NOTE    E4   1/8
352B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
352C: 80           db   $80                 ; REST    1/8
352D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
352E: 8F           db   $8F                 ; NOTE    D4   1/8
352F: D1           db   $D1                 ; NOTE    E4   1/2
3530: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
3532: 1F 11        db   $1F,$11             ; OCTAVE  17          ; pitch 1 = F#1
3534: A0           db   $A0                 ; REST    1/4
3535: AD           db   $AD                 ; NOTE    F#2  1/4
3536: DF A8        db   $DF,$A8             ; NOTE    C#2  1/4.     ; dotted
3538: 88           db   $88                 ; NOTE    C#2  1/8
3539: 8D           db   $8D                 ; NOTE    F#2  1/8
353A: 8D           db   $8D                 ; NOTE    F#2  1/8
353B: 91           db   $91                 ; NOTE    A#2  1/8
353C: 8D           db   $8D                 ; NOTE    F#2  1/8
353D: AB           db   $AB                 ; NOTE    E2   1/4
353E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
353F: 8B           db   $8B                 ; NOTE    E2   1/8
3540: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3541: 8B           db   $8B                 ; NOTE    E2   1/8
3542: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3543: 8B           db   $8B                 ; NOTE    E2   1/8
3544: 8A           db   $8A                 ; NOTE    D#2  1/8
3545: 85           db   $85                 ; NOTE    A#1  1/8
3546: 8A           db   $8A                 ; NOTE    D#2  1/8
3547: 85           db   $85                 ; NOTE    A#1  1/8
3548: CA           db   $CA                 ; NOTE    D#2  1/2
3549: FF           db   $FF                 ; END
; song $25 channel 5
354A: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
354C: 9F           db   $9F                 ; LOOP_START
354D: 41           db   $41                 ; NOTE    C3   1/32
354E: BF 0F        db   $BF,$0F             ; LOOP    15           ; play section 15 times
3550: 9F           db   $9F                 ; LOOP_START
3551: 61           db   $61                 ; NOTE    C3   1/16
3552: BF 0B        db   $BF,$0B             ; LOOP    11           ; play section 11 times
3554: 9F           db   $9F                 ; LOOP_START
3555: 41           db   $41                 ; NOTE    C3   1/32
3556: BF 11        db   $BF,$11             ; LOOP    17           ; play section 17 times
3558: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
355A: 1F 29        db   $1F,$29             ; OCTAVE  41          ; pitch 1 = F#3
355C: 40           db   $40                 ; REST    1/32
355D: DF B9        db   $DF,$B9             ; NOTE    F#5  1/4.     ; dotted
355F: 99           db   $99                 ; NOTE    F#5  1/8
3560: B7           db   $B7                 ; NOTE    E5   1/4
3561: 94           db   $94                 ; NOTE    C#5  1/8
3562: 92           db   $92                 ; NOTE    B4   1/8
3563: 74           db   $74                 ; NOTE    C#5  1/16
3564: 72           db   $72                 ; NOTE    B4   1/16
3565: B1           db   $B1                 ; NOTE    A#4  1/4
3566: 94           db   $94                 ; NOTE    C#5  1/8
3567: B7           db   $B7                 ; NOTE    E5   1/4
3568: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3569: 9B           db   $9B                 ; NOTE    G#5  1/8
356A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
356B: 99           db   $99                 ; NOTE    F#5  1/8
356C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
356D: 9B           db   $9B                 ; NOTE    G#5  1/8
356E: FD           db   $FD                 ; NOTE    A#5  1
356F: FF           db   $FF                 ; END

;--------------------------------------------------------------------------------
; SONG $26 SFX_HIGHSCORE: Mike's sound list: area 4 helicopter ride music (one-shot, 16s)
;--------------------------------------------------------------------------------
SONG26_HIGHSCORE:
3570: CD 09 02     call CLEAR_MUSIC_LAYER3
3573: 21 79 35     ld   hl,L3579
3576: C3 24 02     jp   START_SONG
L3579:
3579: 06           db   $06                 ; tempo 6
357A: 92 35 01 06  db   $92,$35,$01,$06     ; channel 0 (chip 1): data L3592, voice 1, gate 6/16
357E: CC 35 01 03  db   $CC,$35,$01,$03     ; channel 1 (chip 1): data L35CC, voice 1, gate 3/16
3582: 06 36 01 03  db   $06,$36,$01,$03     ; channel 2 (chip 1): data L3606, voice 1, gate 3/16
3586: 3F 36 09 03  db   $3F,$36,$09,$03     ; channel 3 (chip 2): data L363F, voice 9, gate 3/16
358A: BF 36 02 03  db   $BF,$36,$02,$03     ; channel 4 (chip 2): data L36BF, voice 2, gate 3/16
358E: F2 36 07 03  db   $F2,$36,$07,$03     ; channel 5 (chip 2): data L36F2, voice 7, gate 3/16
; song $26 channel 0
3592: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3594: DF 85        db   $DF,$85             ; NOTE    E4   1/8.     ; dotted
3596: 65           db   $65                 ; NOTE    E4   1/16
3597: CA           db   $CA                 ; NOTE    A4   1/2
3598: 80           db   $80                 ; REST    1/8
3599: 85           db   $85                 ; NOTE    E4   1/8
359A: 8A           db   $8A                 ; NOTE    A4   1/8
359B: 8E           db   $8E                 ; NOTE    C#5  1/8
359C: F1           db   $F1                 ; NOTE    E5   1
359D: B3           db   $B3                 ; NOTE    F#5  1/4
359E: 91           db   $91                 ; NOTE    E5   1/8
359F: 8F           db   $8F                 ; NOTE    D5   1/8
35A0: 8E           db   $8E                 ; NOTE    C#5  1/8
35A1: 8A           db   $8A                 ; NOTE    A4   1/8
35A2: 87           db   $87                 ; NOTE    F#4  1/8
35A3: 8A           db   $8A                 ; NOTE    A4   1/8
35A4: DF CC        db   $DF,$CC             ; NOTE    B4   1/2.     ; dotted
35A6: DF 8F        db   $DF,$8F             ; NOTE    D5   1/8.     ; dotted
35A8: 6F           db   $6F                 ; NOTE    D5   1/16
35A9: AE           db   $AE                 ; NOTE    C#5  1/4
35AA: DF 8E        db   $DF,$8E             ; NOTE    C#5  1/8.     ; dotted
35AC: 6E           db   $6E                 ; NOTE    C#5  1/16
35AD: 93           db   $93                 ; NOTE    F#5  1/8
35AE: 91           db   $91                 ; NOTE    E5   1/8
35AF: 8E           db   $8E                 ; NOTE    C#5  1/8
35B0: 8C           db   $8C                 ; NOTE    B4   1/8
35B1: CA           db   $CA                 ; NOTE    A4   1/2
35B2: AF           db   $AF                 ; NOTE    D5   1/4
35B3: 8E           db   $8E                 ; NOTE    C#5  1/8
35B4: 8C           db   $8C                 ; NOTE    B4   1/8
35B5: AE           db   $AE                 ; NOTE    C#5  1/4
35B6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35B7: 85           db   $85                 ; NOTE    E4   1/8
35B8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35B9: 8A           db   $8A                 ; NOTE    A4   1/8
35BA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35BB: 8E           db   $8E                 ; NOTE    C#5  1/8
35BC: B1           db   $B1                 ; NOTE    E5   1/4
35BD: 8F           db   $8F                 ; NOTE    D5   1/8
35BE: 8F           db   $8F                 ; NOTE    D5   1/8
35BF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35C0: AD           db   $AD                 ; NOTE    C5   1/4
35C1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35C2: AF           db   $AF                 ; NOTE    D5   1/4
35C3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35C4: B1           db   $B1                 ; NOTE    E5   1/4
35C5: B2           db   $B2                 ; NOTE    F5   1/4
35C6: B4           db   $B4                 ; NOTE    G5   1/4
35C7: 21           db   $21                 ; LEGATO  2           ; no key-off for next 2 notes
35C8: F6           db   $F6                 ; NOTE    A5   1
35C9: DF D6        db   $DF,$D6             ; NOTE    A5   1/2.     ; dotted
35CB: FF           db   $FF                 ; END
; song $26 channel 1
35CC: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
35CE: DF 8F        db   $DF,$8F             ; NOTE    D4   1/8.     ; dotted
35D0: 6F           db   $6F                 ; NOTE    D4   1/16
35D1: D1           db   $D1                 ; NOTE    E4   1/2
35D2: 80           db   $80                 ; REST    1/8
35D3: 8E           db   $8E                 ; NOTE    C#4  1/8
35D4: 91           db   $91                 ; NOTE    E4   1/8
35D5: 96           db   $96                 ; NOTE    A4   1/8
35D6: FA           db   $FA                 ; NOTE    C#5  1
35D7: BB           db   $BB                 ; NOTE    D5   1/4
35D8: 9A           db   $9A                 ; NOTE    C#5  1/8
35D9: 96           db   $96                 ; NOTE    A4   1/8
35DA: 96           db   $96                 ; NOTE    A4   1/8
35DB: 93           db   $93                 ; NOTE    F#4  1/8
35DC: 8E           db   $8E                 ; NOTE    C#4  1/8
35DD: 93           db   $93                 ; NOTE    F#4  1/8
35DE: D6           db   $D6                 ; NOTE    A4   1/2
35DF: B5           db   $B5                 ; NOTE    G#4  1/4
35E0: DF 96        db   $DF,$96             ; NOTE    A4   1/8.     ; dotted
35E2: 76           db   $76                 ; NOTE    A4   1/16
35E3: B6           db   $B6                 ; NOTE    A4   1/4
35E4: DF 96        db   $DF,$96             ; NOTE    A4   1/8.     ; dotted
35E6: 76           db   $76                 ; NOTE    A4   1/16
35E7: 9A           db   $9A                 ; NOTE    C#5  1/8
35E8: 9A           db   $9A                 ; NOTE    C#5  1/8
35E9: 94           db   $94                 ; NOTE    G4   1/8
35EA: 94           db   $94                 ; NOTE    G4   1/8
35EB: D3           db   $D3                 ; NOTE    F#4  1/2
35EC: B6           db   $B6                 ; NOTE    A4   1/4
35ED: 96           db   $96                 ; NOTE    A4   1/8
35EE: 96           db   $96                 ; NOTE    A4   1/8
35EF: B6           db   $B6                 ; NOTE    A4   1/4
35F0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35F1: 8E           db   $8E                 ; NOTE    C#4  1/8
35F2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35F3: 91           db   $91                 ; NOTE    E4   1/8
35F4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35F5: 96           db   $96                 ; NOTE    A4   1/8
35F6: BA           db   $BA                 ; NOTE    C#5  1/4
35F7: 95           db   $95                 ; NOTE    G#4  1/8
35F8: 95           db   $95                 ; NOTE    G#4  1/8
35F9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35FA: B6           db   $B6                 ; NOTE    A4   1/4
35FB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35FC: B6           db   $B6                 ; NOTE    A4   1/4
35FD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
35FE: B6           db   $B6                 ; NOTE    A4   1/4
35FF: B8           db   $B8                 ; NOTE    B4   1/4
3600: BD           db   $BD                 ; NOTE    E5   1/4
3601: 21           db   $21                 ; LEGATO  2           ; no key-off for next 2 notes
3602: FD           db   $FD                 ; NOTE    E5   1
3603: DF DD        db   $DF,$DD             ; NOTE    E5   1/2.     ; dotted
3605: FF           db   $FF                 ; END
; song $26 channel 2
3606: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3608: DF 8C        db   $DF,$8C             ; NOTE    B3   1/8.     ; dotted
360A: 6C           db   $6C                 ; NOTE    B3   1/16
360B: CE           db   $CE                 ; NOTE    C#4  1/2
360C: 80           db   $80                 ; REST    1/8
360D: 8A           db   $8A                 ; NOTE    A3   1/8
360E: 8E           db   $8E                 ; NOTE    C#4  1/8
360F: 91           db   $91                 ; NOTE    E4   1/8
3610: F6           db   $F6                 ; NOTE    A4   1
3611: B6           db   $B6                 ; NOTE    A4   1/4
3612: 95           db   $95                 ; NOTE    G#4  1/8
3613: 93           db   $93                 ; NOTE    F#4  1/8
3614: 93           db   $93                 ; NOTE    F#4  1/8
3615: 8E           db   $8E                 ; NOTE    C#4  1/8
3616: 8A           db   $8A                 ; NOTE    A3   1/8
3617: 8E           db   $8E                 ; NOTE    C#4  1/8
3618: DF D1        db   $DF,$D1             ; NOTE    E4   1/2.     ; dotted
361A: DF 92        db   $DF,$92             ; NOTE    F4   1/8.     ; dotted
361C: 72           db   $72                 ; NOTE    F4   1/16
361D: B3           db   $B3                 ; NOTE    F#4  1/4
361E: DF 93        db   $DF,$93             ; NOTE    F#4  1/8.     ; dotted
3620: 73           db   $73                 ; NOTE    F#4  1/16
3621: 94           db   $94                 ; NOTE    G4   1/8
3622: 94           db   $94                 ; NOTE    G4   1/8
3623: 91           db   $91                 ; NOTE    E4   1/8
3624: 8F           db   $8F                 ; NOTE    D4   1/8
3625: CF           db   $CF                 ; NOTE    D4   1/2
3626: B2           db   $B2                 ; NOTE    F4   1/4
3627: 92           db   $92                 ; NOTE    F4   1/8
3628: 92           db   $92                 ; NOTE    F4   1/8
3629: B1           db   $B1                 ; NOTE    E4   1/4
362A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
362B: 8A           db   $8A                 ; NOTE    A3   1/8
362C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
362D: 8E           db   $8E                 ; NOTE    C#4  1/8
362E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
362F: 91           db   $91                 ; NOTE    E4   1/8
3630: B6           db   $B6                 ; NOTE    A4   1/4
3631: 91           db   $91                 ; NOTE    E4   1/8
3632: 91           db   $91                 ; NOTE    E4   1/8
3633: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3634: B2           db   $B2                 ; NOTE    F4   1/4
3635: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3636: B2           db   $B2                 ; NOTE    F4   1/4
3637: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3638: B2           db   $B2                 ; NOTE    F4   1/4
3639: B6           db   $B6                 ; NOTE    A4   1/4
363A: B8           db   $B8                 ; NOTE    B4   1/4
363B: FB           db   $FB                 ; NOTE    D5   1
363C: DF DA        db   $DF,$DA             ; NOTE    C#5  1/2.     ; dotted
363E: FF           db   $FF                 ; END
; song $26 channel 3
363F: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3641: C0           db   $C0                 ; REST    1/2
3642: DF 8A        db   $DF,$8A             ; NOTE    A4   1/8.     ; dotted
3644: 6A           db   $6A                 ; NOTE    A4   1/16
3645: 51           db   $51                 ; NOTE    E5   1/32
3646: 53           db   $53                 ; NOTE    F#5  1/32
3647: 51           db   $51                 ; NOTE    E5   1/32
3648: 53           db   $53                 ; NOTE    F#5  1/32
3649: 51           db   $51                 ; NOTE    E5   1/32
364A: 53           db   $53                 ; NOTE    F#5  1/32
364B: 51           db   $51                 ; NOTE    E5   1/32
364C: 53           db   $53                 ; NOTE    F#5  1/32
364D: 51           db   $51                 ; NOTE    E5   1/32
364E: 53           db   $53                 ; NOTE    F#5  1/32
364F: 51           db   $51                 ; NOTE    E5   1/32
3650: 53           db   $53                 ; NOTE    F#5  1/32
3651: 51           db   $51                 ; NOTE    E5   1/32
3652: 53           db   $53                 ; NOTE    F#5  1/32
3653: 71           db   $71                 ; NOTE    E5   1/16
3654: A0           db   $A0                 ; REST    1/4
3655: DF 8A        db   $DF,$8A             ; NOTE    A4   1/8.     ; dotted
3657: 6A           db   $6A                 ; NOTE    A4   1/16
3658: 51           db   $51                 ; NOTE    E5   1/32
3659: 53           db   $53                 ; NOTE    F#5  1/32
365A: 51           db   $51                 ; NOTE    E5   1/32
365B: 53           db   $53                 ; NOTE    F#5  1/32
365C: 51           db   $51                 ; NOTE    E5   1/32
365D: 53           db   $53                 ; NOTE    F#5  1/32
365E: 51           db   $51                 ; NOTE    E5   1/32
365F: 53           db   $53                 ; NOTE    F#5  1/32
3660: 51           db   $51                 ; NOTE    E5   1/32
3661: 53           db   $53                 ; NOTE    F#5  1/32
3662: 51           db   $51                 ; NOTE    E5   1/32
3663: 53           db   $53                 ; NOTE    F#5  1/32
3664: 51           db   $51                 ; NOTE    E5   1/32
3665: 53           db   $53                 ; NOTE    F#5  1/32
3666: 71           db   $71                 ; NOTE    E5   1/16
3667: E0           db   $E0                 ; REST    1
3668: A0           db   $A0                 ; REST    1/4
3669: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
366A: 85           db   $85                 ; NOTE    E4   1/8
366B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
366C: 85           db   $85                 ; NOTE    E4   1/8
366D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
366E: 85           db   $85                 ; NOTE    E4   1/8
366F: A5           db   $A5                 ; NOTE    E4   1/4
3670: 86           db   $86                 ; NOTE    F4   1/8
3671: 86           db   $86                 ; NOTE    F4   1/8
3672: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3673: 87           db   $87                 ; NOTE    F#4  1/8
3674: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3675: 8A           db   $8A                 ; NOTE    A4   1/8
3676: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3677: 8E           db   $8E                 ; NOTE    C#5  1/8
3678: C7           db   $C7                 ; NOTE    F#4  1/2
3679: C0           db   $C0                 ; REST    1/2
367A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
367B: 8F           db   $8F                 ; NOTE    D5   1/8
367C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
367D: 8F           db   $8F                 ; NOTE    D5   1/8
367E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
367F: 8F           db   $8F                 ; NOTE    D5   1/8
3680: AF           db   $AF                 ; NOTE    D5   1/4
3681: 8E           db   $8E                 ; NOTE    C#5  1/8
3682: 8C           db   $8C                 ; NOTE    B4   1/8
3683: 6A           db   $6A                 ; NOTE    A4   1/16
3684: 65           db   $65                 ; NOTE    E4   1/16
3685: 6A           db   $6A                 ; NOTE    A4   1/16
3686: 6E           db   $6E                 ; NOTE    C#5  1/16
3687: 51           db   $51                 ; NOTE    E5   1/32
3688: 53           db   $53                 ; NOTE    F#5  1/32
3689: 51           db   $51                 ; NOTE    E5   1/32
368A: 53           db   $53                 ; NOTE    F#5  1/32
368B: 51           db   $51                 ; NOTE    E5   1/32
368C: 53           db   $53                 ; NOTE    F#5  1/32
368D: 71           db   $71                 ; NOTE    E5   1/16
368E: 6C           db   $6C                 ; NOTE    B4   1/16
368F: 65           db   $65                 ; NOTE    E4   1/16
3690: 69           db   $69                 ; NOTE    G#4  1/16
3691: 6C           db   $6C                 ; NOTE    B4   1/16
3692: 91           db   $91                 ; NOTE    E5   1/8
3693: 91           db   $91                 ; NOTE    E5   1/8
3694: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3695: 92           db   $92                 ; NOTE    F5   1/8
3696: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3697: 8D           db   $8D                 ; NOTE    C5   1/8
3698: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3699: 8A           db   $8A                 ; NOTE    A4   1/8
369A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
369B: 86           db   $86                 ; NOTE    F4   1/8
369C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
369D: 8A           db   $8A                 ; NOTE    A4   1/8
369E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
369F: 8D           db   $8D                 ; NOTE    C5   1/8
36A0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36A1: 94           db   $94                 ; NOTE    G5   1/8
36A2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36A3: 8F           db   $8F                 ; NOTE    D5   1/8
36A4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36A5: 8C           db   $8C                 ; NOTE    B4   1/8
36A6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36A7: 88           db   $88                 ; NOTE    G4   1/8
36A8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36A9: 8C           db   $8C                 ; NOTE    B4   1/8
36AA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36AB: 8F           db   $8F                 ; NOTE    D5   1/8
36AC: 9F           db   $9F                 ; LOOP_START
36AD: 4E           db   $4E                 ; NOTE    C#5  1/32
36AE: 4F           db   $4F                 ; NOTE    D5   1/32
36AF: 4E           db   $4E                 ; NOTE    C#5  1/32
36B0: 4F           db   $4F                 ; NOTE    D5   1/32
36B1: 4E           db   $4E                 ; NOTE    C#5  1/32
36B2: 4F           db   $4F                 ; NOTE    D5   1/32
36B3: 4E           db   $4E                 ; NOTE    C#5  1/32
36B4: 4F           db   $4F                 ; NOTE    D5   1/32
36B5: BF 03        db   $BF,$03             ; LOOP    3           ; play section 3 times
36B7: 4E           db   $4E                 ; NOTE    C#5  1/32
36B8: 4F           db   $4F                 ; NOTE    D5   1/32
36B9: 4E           db   $4E                 ; NOTE    C#5  1/32
36BA: 4F           db   $4F                 ; NOTE    D5   1/32
36BB: 4E           db   $4E                 ; NOTE    C#5  1/32
36BC: 4F           db   $4F                 ; NOTE    D5   1/32
36BD: 6E           db   $6E                 ; NOTE    C#5  1/16
36BE: FF           db   $FF                 ; END
; song $26 channel 4
36BF: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
36C1: A0           db   $A0                 ; REST    1/4
36C2: B6           db   $B6                 ; NOTE    A4   1/4
36C3: B6           db   $B6                 ; NOTE    A4   1/4
36C4: B5           db   $B5                 ; NOTE    G#4  1/4
36C5: B5           db   $B5                 ; NOTE    G#4  1/4
36C6: B3           db   $B3                 ; NOTE    F#4  1/4
36C7: B3           db   $B3                 ; NOTE    F#4  1/4
36C8: B1           db   $B1                 ; NOTE    E4   1/4
36C9: B1           db   $B1                 ; NOTE    E4   1/4
36CA: AF           db   $AF                 ; NOTE    D4   1/4
36CB: AF           db   $AF                 ; NOTE    D4   1/4
36CC: B0           db   $B0                 ; NOTE    D#4  1/4
36CD: B0           db   $B0                 ; NOTE    D#4  1/4
36CE: B1           db   $B1                 ; NOTE    E4   1/4
36CF: B1           db   $B1                 ; NOTE    E4   1/4
36D0: B1           db   $B1                 ; NOTE    E4   1/4
36D1: B2           db   $B2                 ; NOTE    F4   1/4
36D2: B3           db   $B3                 ; NOTE    F#4  1/4
36D3: B3           db   $B3                 ; NOTE    F#4  1/4
36D4: B6           db   $B6                 ; NOTE    A4   1/4
36D5: B6           db   $B6                 ; NOTE    A4   1/4
36D6: AF           db   $AF                 ; NOTE    D4   1/4
36D7: 8F           db   $8F                 ; NOTE    D4   1/8
36D8: 91           db   $91                 ; NOTE    E4   1/8
36D9: B2           db   $B2                 ; NOTE    F4   1/4
36DA: B2           db   $B2                 ; NOTE    F4   1/4
36DB: DF D1        db   $DF,$D1             ; NOTE    E4   1/2.     ; dotted
36DD: 91           db   $91                 ; NOTE    E4   1/8
36DE: 91           db   $91                 ; NOTE    E4   1/8
36DF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36E0: AF           db   $AF                 ; NOTE    D4   1/4
36E1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36E2: B1           db   $B1                 ; NOTE    E4   1/4
36E3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36E4: B2           db   $B2                 ; NOTE    F4   1/4
36E5: B4           db   $B4                 ; NOTE    G4   1/4
36E6: B1           db   $B1                 ; NOTE    E4   1/4
36E7: 96           db   $96                 ; NOTE    A4   1/8
36E8: 91           db   $91                 ; NOTE    E4   1/8
36E9: 96           db   $96                 ; NOTE    A4   1/8
36EA: 91           db   $91                 ; NOTE    E4   1/8
36EB: 96           db   $96                 ; NOTE    A4   1/8
36EC: 91           db   $91                 ; NOTE    E4   1/8
36ED: 96           db   $96                 ; NOTE    A4   1/8
36EE: 91           db   $91                 ; NOTE    E4   1/8
36EF: DF D6        db   $DF,$D6             ; NOTE    A4   1/2.     ; dotted
36F1: FF           db   $FF                 ; END
; song $26 channel 5
36F2: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
36F4: A0           db   $A0                 ; REST    1/4
36F5: 9F           db   $9F                 ; LOOP_START
36F6: 81           db   $81                 ; NOTE    C3   1/8
36F7: 61           db   $61                 ; NOTE    C3   1/16
36F8: 61           db   $61                 ; NOTE    C3   1/16
36F9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36FA: 61           db   $61                 ; NOTE    C3   1/16
36FB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36FC: 61           db   $61                 ; NOTE    C3   1/16
36FD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
36FE: 61           db   $61                 ; NOTE    C3   1/16
36FF: 61           db   $61                 ; NOTE    C3   1/16
3700: 61           db   $61                 ; NOTE    C3   1/16
3701: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3702: 61           db   $61                 ; NOTE    C3   1/16
3703: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3704: 61           db   $61                 ; NOTE    C3   1/16
3705: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3706: 61           db   $61                 ; NOTE    C3   1/16
3707: 61           db   $61                 ; NOTE    C3   1/16
3708: 61           db   $61                 ; NOTE    C3   1/16
3709: 81           db   $81                 ; NOTE    C3   1/8
370A: 61           db   $61                 ; NOTE    C3   1/16
370B: 61           db   $61                 ; NOTE    C3   1/16
370C: BF 05        db   $BF,$05             ; LOOP    5           ; play section 5 times
370E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
370F: 61           db   $61                 ; NOTE    C3   1/16
3710: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3711: 61           db   $61                 ; NOTE    C3   1/16
3712: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3713: 61           db   $61                 ; NOTE    C3   1/16
3714: 61           db   $61                 ; NOTE    C3   1/16
3715: 61           db   $61                 ; NOTE    C3   1/16
3716: 81           db   $81                 ; NOTE    C3   1/8
3717: 61           db   $61                 ; NOTE    C3   1/16
3718: 61           db   $61                 ; NOTE    C3   1/16
3719: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
371A: 61           db   $61                 ; NOTE    C3   1/16
371B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
371C: 61           db   $61                 ; NOTE    C3   1/16
371D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
371E: 61           db   $61                 ; NOTE    C3   1/16
371F: 61           db   $61                 ; NOTE    C3   1/16
3720: 61           db   $61                 ; NOTE    C3   1/16
3721: 81           db   $81                 ; NOTE    C3   1/8
3722: 61           db   $61                 ; NOTE    C3   1/16
3723: 61           db   $61                 ; NOTE    C3   1/16
3724: 81           db   $81                 ; NOTE    C3   1/8
3725: 61           db   $61                 ; NOTE    C3   1/16
3726: 61           db   $61                 ; NOTE    C3   1/16
3727: 81           db   $81                 ; NOTE    C3   1/8
3728: 61           db   $61                 ; NOTE    C3   1/16
3729: 61           db   $61                 ; NOTE    C3   1/16
372A: 81           db   $81                 ; NOTE    C3   1/8
372B: 61           db   $61                 ; NOTE    C3   1/16
372C: 61           db   $61                 ; NOTE    C3   1/16
372D: 61           db   $61                 ; NOTE    C3   1/16
372E: 61           db   $61                 ; NOTE    C3   1/16
372F: 61           db   $61                 ; NOTE    C3   1/16
3730: 61           db   $61                 ; NOTE    C3   1/16
3731: 81           db   $81                 ; NOTE    C3   1/8
3732: 61           db   $61                 ; NOTE    C3   1/16
3733: 61           db   $61                 ; NOTE    C3   1/16
3734: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3735: 61           db   $61                 ; NOTE    C3   1/16
3736: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3737: 61           db   $61                 ; NOTE    C3   1/16
3738: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3739: 61           db   $61                 ; NOTE    C3   1/16
373A: 61           db   $61                 ; NOTE    C3   1/16
373B: 61           db   $61                 ; NOTE    C3   1/16
373C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
373D: 61           db   $61                 ; NOTE    C3   1/16
373E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
373F: 61           db   $61                 ; NOTE    C3   1/16
3740: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3741: 61           db   $61                 ; NOTE    C3   1/16
3742: 61           db   $61                 ; NOTE    C3   1/16
3743: 61           db   $61                 ; NOTE    C3   1/16
3744: 81           db   $81                 ; NOTE    C3   1/8
3745: 61           db   $61                 ; NOTE    C3   1/16
3746: 61           db   $61                 ; NOTE    C3   1/16
3747: 9F           db   $9F                 ; LOOP_START
3748: 41           db   $41                 ; NOTE    C3   1/32
3749: 41           db   $41                 ; NOTE    C3   1/32
374A: 41           db   $41                 ; NOTE    C3   1/32
374B: 41           db   $41                 ; NOTE    C3   1/32
374C: 41           db   $41                 ; NOTE    C3   1/32
374D: 41           db   $41                 ; NOTE    C3   1/32
374E: 41           db   $41                 ; NOTE    C3   1/32
374F: 41           db   $41                 ; NOTE    C3   1/32
3750: BF 02        db   $BF,$02             ; LOOP    2           ; play section 2 times
3752: FF           db   $FF                 ; END

;--------------------------------------------------------------------------------
; SONG $27 SFX_GAMEOVER: game over / end of lives
;--------------------------------------------------------------------------------
SONG27_GAMEOVER:
3753: CD 00 02     call CLEAR_MUSIC_LAYER2
3756: 21 5C 37     ld   hl,L375C
3759: C3 24 02     jp   START_SONG
L375C:
375C: 07           db   $07                 ; tempo 7
375D: 75 37 01 06  db   $75,$37,$01,$06     ; channel 0 (chip 1): data L3775, voice 1, gate 6/16
3761: 86 37 01 03  db   $86,$37,$01,$03     ; channel 1 (chip 1): data L3786, voice 1, gate 3/16
3765: 97 37 01 03  db   $97,$37,$01,$03     ; channel 2 (chip 1): data L3797, voice 1, gate 3/16
3769: A8 37 01 06  db   $A8,$37,$01,$06     ; channel 3 (chip 2): data L37A8, voice 1, gate 6/16
376D: B9 37 02 03  db   $B9,$37,$02,$03     ; channel 4 (chip 2): data L37B9, voice 2, gate 3/16
3771: C4 37 04 03  db   $C4,$37,$04,$03     ; channel 5 (chip 2): data L37C4, voice 4, gate 3/16
; song $27 channel 0
3775: 1F 33        db   $1F,$33             ; OCTAVE  51          ; pitch 1 = E4
3777: DF AD        db   $DF,$AD             ; NOTE    E5   1/4.     ; dotted
3779: 88           db   $88                 ; NOTE    B4   1/8
377A: 8D           db   $8D                 ; NOTE    E5   1/8
377B: 8F           db   $8F                 ; NOTE    F#5  1/8
377C: 90           db   $90                 ; NOTE    G5   1/8
377D: 94           db   $94                 ; NOTE    B5   1/8
377E: D2           db   $D2                 ; NOTE    A5   1/2
377F: AF           db   $AF                 ; NOTE    F#5  1/4
3780: DF 8B        db   $DF,$8B             ; NOTE    D5   1/8.     ; dotted
3782: DF 8B        db   $DF,$8B             ; NOTE    D5   1/8.     ; dotted
3784: ED           db   $ED                 ; NOTE    E5   1
3785: FF           db   $FF                 ; END
; song $27 channel 1
3786: 1F 27        db   $1F,$27             ; OCTAVE  39          ; pitch 1 = E3
3788: DF B4        db   $DF,$B4             ; NOTE    B4   1/4.     ; dotted
378A: 90           db   $90                 ; NOTE    G4   1/8
378B: 94           db   $94                 ; NOTE    B4   1/8
378C: 97           db   $97                 ; NOTE    D5   1/8
378D: 99           db   $99                 ; NOTE    E5   1/8
378E: 9C           db   $9C                 ; NOTE    G5   1/8
378F: DB           db   $DB                 ; NOTE    F#5  1/2
3790: B7           db   $B7                 ; NOTE    D5   1/4
3791: DF 92        db   $DF,$92             ; NOTE    A4   1/8.     ; dotted
3793: DF 92        db   $DF,$92             ; NOTE    A4   1/8.     ; dotted
3795: F4           db   $F4                 ; NOTE    B4   1
3796: FF           db   $FF                 ; END
; song $27 channel 2
3797: 1F 27        db   $1F,$27             ; OCTAVE  39          ; pitch 1 = E3
3799: DF B0        db   $DF,$B0             ; NOTE    G4   1/4.     ; dotted
379B: 8D           db   $8D                 ; NOTE    E4   1/8
379C: 90           db   $90                 ; NOTE    G4   1/8
379D: 92           db   $92                 ; NOTE    A4   1/8
379E: 94           db   $94                 ; NOTE    B4   1/8
379F: 99           db   $99                 ; NOTE    E5   1/8
37A0: D7           db   $D7                 ; NOTE    D5   1/2
37A1: B2           db   $B2                 ; NOTE    A4   1/4
37A2: DF 8F        db   $DF,$8F             ; NOTE    F#4  1/8.     ; dotted
37A4: DF 8F        db   $DF,$8F             ; NOTE    F#4  1/8.     ; dotted
37A6: F1           db   $F1                 ; NOTE    G#4  1
37A7: FF           db   $FF                 ; END
; song $27 channel 3
37A8: 1F 27        db   $1F,$27             ; OCTAVE  39          ; pitch 1 = E3
37AA: C0           db   $C0                 ; REST    1/2
37AB: DF AD        db   $DF,$AD             ; NOTE    E4   1/4.     ; dotted
37AD: 88           db   $88                 ; NOTE    B3   1/8
37AE: 83           db   $83                 ; NOTE    F#3  1/8
37AF: 84           db   $84                 ; NOTE    G3   1/8
37B0: 86           db   $86                 ; NOTE    A3   1/8
37B1: 8B           db   $8B                 ; NOTE    D4   1/8
37B2: A0           db   $A0                 ; REST    1/4
37B3: DF 88        db   $DF,$88             ; NOTE    B3   1/8.     ; dotted
37B5: DF 88        db   $DF,$88             ; NOTE    B3   1/8.     ; dotted
37B7: E8           db   $E8                 ; NOTE    B3   1
37B8: FF           db   $FF                 ; END
; song $27 channel 4
37B9: 1F 27        db   $1F,$27             ; OCTAVE  39          ; pitch 1 = E3
37BB: ED           db   $ED                 ; NOTE    E4   1
37BC: CB           db   $CB                 ; NOTE    D4   1/2
37BD: A8           db   $A8                 ; NOTE    B3   1/4
37BE: DF 88        db   $DF,$88             ; NOTE    B3   1/8.     ; dotted
37C0: DF 88        db   $DF,$88             ; NOTE    B3   1/8.     ; dotted
37C2: E1           db   $E1                 ; NOTE    E3   1
37C3: FF           db   $FF                 ; END
; song $27 channel 5
37C4: 1F 27        db   $1F,$27             ; OCTAVE  39          ; pitch 1 = E3
37C6: B9           db   $B9                 ; NOTE    E5   1/4
37C7: B4           db   $B4                 ; NOTE    B4   1/4
37C8: B9           db   $B9                 ; NOTE    E5   1/4
37C9: B4           db   $B4                 ; NOTE    B4   1/4
37CA: 97           db   $97                 ; NOTE    D5   1/8
37CB: 92           db   $92                 ; NOTE    A4   1/8
37CC: 97           db   $97                 ; NOTE    D5   1/8
37CD: 92           db   $92                 ; NOTE    A4   1/8
37CE: 97           db   $97                 ; NOTE    D5   1/8
37CF: 92           db   $92                 ; NOTE    A4   1/8
37D0: DF 97        db   $DF,$97             ; NOTE    D5   1/8.     ; dotted
37D2: DF 92        db   $DF,$92             ; NOTE    A4   1/8.     ; dotted
37D4: 6D           db   $6D                 ; NOTE    E4   1/16
37D5: 68           db   $68                 ; NOTE    B3   1/16
37D6: 6D           db   $6D                 ; NOTE    E4   1/16
37D7: 68           db   $68                 ; NOTE    B3   1/16
37D8: 6D           db   $6D                 ; NOTE    E4   1/16
37D9: 68           db   $68                 ; NOTE    B3   1/16
37DA: 6D           db   $6D                 ; NOTE    E4   1/16
37DB: 68           db   $68                 ; NOTE    B3   1/16
37DC: ED           db   $ED                 ; NOTE    E4   1
37DD: FF           db   $FF                 ; END

;--------------------------------------------------------------------------------
; SONG $28 SFX_INTOHIGH: high score name entry, loops
;--------------------------------------------------------------------------------
SONG28_INTOHIGH:
37DE: CD F7 01     call CLEAR_MUSIC_LAYER1
37E1: 21 E7 37     ld   hl,L37E7
37E4: C3 24 02     jp   START_SONG
L37E7:
37E7: 06           db   $06                 ; tempo 6
37E8: 00 38 01 06  db   $00,$38,$01,$06     ; channel 0 (chip 1): data L3800, voice 1, gate 6/16
37EC: 98 38 01 03  db   $98,$38,$01,$03     ; channel 1 (chip 1): data L3898, voice 1, gate 3/16
37F0: 30 39 01 03  db   $30,$39,$01,$03     ; channel 2 (chip 1): data L3930, voice 1, gate 3/16
37F4: C4 39 05 0E  db   $C4,$39,$05,$0E     ; channel 3 (chip 2): data L39C4, voice 5, gate 14/16
37F8: 77 3A 05 0E  db   $77,$3A,$05,$0E     ; channel 4 (chip 2): data L3A77, voice 5, gate 14/16
37FC: 39 3B 06 03  db   $39,$3B,$06,$03     ; channel 5 (chip 2): data L3B39, voice 6, gate 3/16
; song $28 channel 0
3800: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3802: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
L3804:
3804: DF B2        db   $DF,$B2             ; NOTE    F5   1/4.     ; dotted
3806: 91           db   $91                 ; NOTE    E5   1/8
3807: DF D1        db   $DF,$D1             ; NOTE    E5   1/2.     ; dotted
3809: 88           db   $88                 ; NOTE    G4   1/8
380A: 8D           db   $8D                 ; NOTE    C5   1/8
380B: 92           db   $92                 ; NOTE    F5   1/8
380C: 91           db   $91                 ; NOTE    E5   1/8
380D: 8F           db   $8F                 ; NOTE    D5   1/8
380E: 8D           db   $8D                 ; NOTE    C5   1/8
380F: DF B2        db   $DF,$B2             ; NOTE    F5   1/4.     ; dotted
3811: 91           db   $91                 ; NOTE    E5   1/8
3812: DF D1        db   $DF,$D1             ; NOTE    E5   1/2.     ; dotted
3814: 8A           db   $8A                 ; NOTE    A4   1/8
3815: 8D           db   $8D                 ; NOTE    C5   1/8
3816: 92           db   $92                 ; NOTE    F5   1/8
3817: 91           db   $91                 ; NOTE    E5   1/8
3818: 8F           db   $8F                 ; NOTE    D5   1/8
3819: 91           db   $91                 ; NOTE    E5   1/8
381A: DF B4        db   $DF,$B4             ; NOTE    G5   1/4.     ; dotted
381C: 92           db   $92                 ; NOTE    F5   1/8
381D: DF D2        db   $DF,$D2             ; NOTE    F5   1/2.     ; dotted
381F: B2           db   $B2                 ; NOTE    F5   1/4
3820: B4           db   $B4                 ; NOTE    G5   1/4
3821: B6           db   $B6                 ; NOTE    A5   1/4
3822: D1           db   $D1                 ; NOTE    E5   1/2
3823: CF           db   $CF                 ; NOTE    D5   1/2
3824: AD           db   $AD                 ; NOTE    C5   1/4
3825: AC           db   $AC                 ; NOTE    B4   1/4
3826: AA           db   $AA                 ; NOTE    A4   1/4
3827: AC           db   $AC                 ; NOTE    B4   1/4
3828: DF B2        db   $DF,$B2             ; NOTE    F5   1/4.     ; dotted
382A: 91           db   $91                 ; NOTE    E5   1/8
382B: DF D1        db   $DF,$D1             ; NOTE    E5   1/2.     ; dotted
382D: 88           db   $88                 ; NOTE    G4   1/8
382E: 8D           db   $8D                 ; NOTE    C5   1/8
382F: 92           db   $92                 ; NOTE    F5   1/8
3830: 91           db   $91                 ; NOTE    E5   1/8
3831: 8F           db   $8F                 ; NOTE    D5   1/8
3832: 8D           db   $8D                 ; NOTE    C5   1/8
3833: DF B8        db   $DF,$B8             ; NOTE    B5   1/4.     ; dotted
3835: 96           db   $96                 ; NOTE    A5   1/8
3836: 21           db   $21                 ; LEGATO  2           ; no key-off for next 2 notes
3837: DF D6        db   $DF,$D6             ; NOTE    A5   1/2.     ; dotted
3839: 96           db   $96                 ; NOTE    A5   1/8
383A: 96           db   $96                 ; NOTE    A5   1/8
383B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
383C: B6           db   $B6                 ; NOTE    A5   1/4
383D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
383E: B8           db   $B8                 ; NOTE    B5   1/4
383F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3840: B9           db   $B9                 ; NOTE    C6   1/4
3841: DF B9        db   $DF,$B9             ; NOTE    C6   1/4.     ; dotted
3843: 96           db   $96                 ; NOTE    A5   1/8
3844: D9           db   $D9                 ; NOTE    C6   1/2
3845: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3846: A0           db   $A0                 ; REST    1/4
3847: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3848: B6           db   $B6                 ; NOTE    A5   1/4
3849: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
384A: B6           db   $B6                 ; NOTE    A5   1/4
384B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
384C: B6           db   $B6                 ; NOTE    A5   1/4
384D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
384E: B8           db   $B8                 ; NOTE    B5   1/4
384F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3850: B9           db   $B9                 ; NOTE    C6   1/4
3851: DF DB        db   $DF,$DB             ; NOTE    D6   1/2.     ; dotted
3853: B9           db   $B9                 ; NOTE    C6   1/4
3854: F8           db   $F8                 ; NOTE    B5   1
3855: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3857: 09 06        db   $09,$06             ; VOICE   9, $06       ; instrument 9, gate 6/16
3859: DF AD        db   $DF,$AD             ; NOTE    C5   1/4.     ; dotted
385B: 8D           db   $8D                 ; NOTE    C5   1/8
385C: 8E           db   $8E                 ; NOTE    C#5  1/8
385D: 8D           db   $8D                 ; NOTE    C5   1/8
385E: 8B           db   $8B                 ; NOTE    A#4  1/8
385F: 89           db   $89                 ; NOTE    G#4  1/8
3860: AD           db   $AD                 ; NOTE    C5   1/4
3861: CB           db   $CB                 ; NOTE    A#4  1/2
3862: A6           db   $A6                 ; NOTE    F4   1/4
3863: DF AB        db   $DF,$AB             ; NOTE    A#4  1/4.     ; dotted
3865: 8B           db   $8B                 ; NOTE    A#4  1/8
3866: 8D           db   $8D                 ; NOTE    C5   1/8
3867: 8B           db   $8B                 ; NOTE    A#4  1/8
3868: 89           db   $89                 ; NOTE    G#4  1/8
3869: 88           db   $88                 ; NOTE    G4   1/8
386A: 21           db   $21                 ; LEGATO  2           ; no key-off for next 2 notes
386B: C9           db   $C9                 ; NOTE    G#4  1/2
386C: 89           db   $89                 ; NOTE    G#4  1/8
386D: 89           db   $89                 ; NOTE    G#4  1/8
386E: 88           db   $88                 ; NOTE    G4   1/8
386F: 89           db   $89                 ; NOTE    G#4  1/8
3870: 21           db   $21                 ; LEGATO  2           ; no key-off for next 2 notes
3871: C9           db   $C9                 ; NOTE    G#4  1/2
3872: 89           db   $89                 ; NOTE    G#4  1/8
3873: 89           db   $89                 ; NOTE    G#4  1/8
3874: 8B           db   $8B                 ; NOTE    A#4  1/8
3875: 8D           db   $8D                 ; NOTE    C5   1/8
3876: B0           db   $B0                 ; NOTE    D#5  1/4
3877: DF AF        db   $DF,$AF             ; NOTE    D5   1/4.     ; dotted
3879: 8D           db   $8D                 ; NOTE    C5   1/8
387A: 8B           db   $8B                 ; NOTE    A#4  1/8
387B: 8A           db   $8A                 ; NOTE    A4   1/8
387C: DF A8        db   $DF,$A8             ; NOTE    G4   1/4.     ; dotted
387E: 86           db   $86                 ; NOTE    F4   1/8
387F: A5           db   $A5                 ; NOTE    E4   1/4
3880: 86           db   $86                 ; NOTE    F4   1/8
3881: 88           db   $88                 ; NOTE    G4   1/8
3882: DF AA        db   $DF,$AA             ; NOTE    A4   1/4.     ; dotted
3884: 6C           db   $6C                 ; NOTE    B4   1/16
3885: 6A           db   $6A                 ; NOTE    A4   1/16
3886: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3887: 88           db   $88                 ; NOTE    G4   1/8
3888: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
388A: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
388C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
388D: 88           db   $88                 ; NOTE    G4   1/8
388E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
388F: 8A           db   $8A                 ; NOTE    A4   1/8
3890: 6C           db   $6C                 ; NOTE    B4   1/16
3891: 6D           db   $6D                 ; NOTE    C5   1/16
3892: 6F           db   $6F                 ; NOTE    D5   1/16
3893: 71           db   $71                 ; NOTE    E5   1/16
3894: 7F 04 38     db   $7F,$04,$38         ; JUMP    L3804
3897: FF           db   $FF                 ; END never reached (after a jump)
; song $28 channel 1
3898: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
389A: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
L389C:
389C: DF AD        db   $DF,$AD             ; NOTE    C5   1/4.     ; dotted
389E: 8D           db   $8D                 ; NOTE    C5   1/8
389F: DF CD        db   $DF,$CD             ; NOTE    C5   1/2.     ; dotted
38A1: 85           db   $85                 ; NOTE    E4   1/8
38A2: 88           db   $88                 ; NOTE    G4   1/8
38A3: 8D           db   $8D                 ; NOTE    C5   1/8
38A4: 8D           db   $8D                 ; NOTE    C5   1/8
38A5: 8A           db   $8A                 ; NOTE    A4   1/8
38A6: 88           db   $88                 ; NOTE    G4   1/8
38A7: DF AD        db   $DF,$AD             ; NOTE    C5   1/4.     ; dotted
38A9: 8D           db   $8D                 ; NOTE    C5   1/8
38AA: DF CD        db   $DF,$CD             ; NOTE    C5   1/2.     ; dotted
38AC: 85           db   $85                 ; NOTE    E4   1/8
38AD: 88           db   $88                 ; NOTE    G4   1/8
38AE: 8D           db   $8D                 ; NOTE    C5   1/8
38AF: 8C           db   $8C                 ; NOTE    B4   1/8
38B0: 8A           db   $8A                 ; NOTE    A4   1/8
38B1: 8C           db   $8C                 ; NOTE    B4   1/8
38B2: DF AD        db   $DF,$AD             ; NOTE    C5   1/4.     ; dotted
38B4: 8D           db   $8D                 ; NOTE    C5   1/8
38B5: DF CD        db   $DF,$CD             ; NOTE    C5   1/2.     ; dotted
38B7: AD           db   $AD                 ; NOTE    C5   1/4
38B8: AF           db   $AF                 ; NOTE    D5   1/4
38B9: B1           db   $B1                 ; NOTE    E5   1/4
38BA: CC           db   $CC                 ; NOTE    B4   1/2
38BB: CA           db   $CA                 ; NOTE    A4   1/2
38BC: A8           db   $A8                 ; NOTE    G4   1/4
38BD: A6           db   $A6                 ; NOTE    F4   1/4
38BE: A6           db   $A6                 ; NOTE    F4   1/4
38BF: A6           db   $A6                 ; NOTE    F4   1/4
38C0: DF AD        db   $DF,$AD             ; NOTE    C5   1/4.     ; dotted
38C2: 8D           db   $8D                 ; NOTE    C5   1/8
38C3: DF CD        db   $DF,$CD             ; NOTE    C5   1/2.     ; dotted
38C5: 85           db   $85                 ; NOTE    E4   1/8
38C6: 88           db   $88                 ; NOTE    G4   1/8
38C7: 8D           db   $8D                 ; NOTE    C5   1/8
38C8: 8D           db   $8D                 ; NOTE    C5   1/8
38C9: 8A           db   $8A                 ; NOTE    A4   1/8
38CA: 88           db   $88                 ; NOTE    G4   1/8
38CB: DF B1        db   $DF,$B1             ; NOTE    E5   1/4.     ; dotted
38CD: 91           db   $91                 ; NOTE    E5   1/8
38CE: 21           db   $21                 ; LEGATO  2           ; no key-off for next 2 notes
38CF: DF D1        db   $DF,$D1             ; NOTE    E5   1/2.     ; dotted
38D1: 91           db   $91                 ; NOTE    E5   1/8
38D2: 91           db   $91                 ; NOTE    E5   1/8
38D3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
38D4: B1           db   $B1                 ; NOTE    E5   1/4
38D5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
38D6: B1           db   $B1                 ; NOTE    E5   1/4
38D7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
38D8: B1           db   $B1                 ; NOTE    E5   1/4
38D9: DF B6        db   $DF,$B6             ; NOTE    A5   1/4.     ; dotted
38DB: 92           db   $92                 ; NOTE    F5   1/8
38DC: D6           db   $D6                 ; NOTE    A5   1/2
38DD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
38DE: A0           db   $A0                 ; REST    1/4
38DF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
38E0: B2           db   $B2                 ; NOTE    F5   1/4
38E1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
38E2: B2           db   $B2                 ; NOTE    F5   1/4
38E3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
38E4: B2           db   $B2                 ; NOTE    F5   1/4
38E5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
38E6: B4           db   $B4                 ; NOTE    G5   1/4
38E7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
38E8: B6           db   $B6                 ; NOTE    A5   1/4
38E9: DF D7        db   $DF,$D7             ; NOTE    A#5  1/2.     ; dotted
38EB: B7           db   $B7                 ; NOTE    A#5  1/4
38EC: F4           db   $F4                 ; NOTE    G5   1
38ED: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
38EF: 02 01        db   $02,$01             ; VOICE   2, $01       ; instrument 2, gate 1/16
38F1: 8D           db   $8D                 ; NOTE    C5   1/8
38F2: A0           db   $A0                 ; REST    1/4
38F3: 8D           db   $8D                 ; NOTE    C5   1/8
38F4: A0           db   $A0                 ; REST    1/4
38F5: 8D           db   $8D                 ; NOTE    C5   1/8
38F6: 80           db   $80                 ; REST    1/8
38F7: 8F           db   $8F                 ; NOTE    D5   1/8
38F8: A0           db   $A0                 ; REST    1/4
38F9: 8F           db   $8F                 ; NOTE    D5   1/8
38FA: A0           db   $A0                 ; REST    1/4
38FB: 8F           db   $8F                 ; NOTE    D5   1/8
38FC: 80           db   $80                 ; REST    1/8
38FD: 8F           db   $8F                 ; NOTE    D5   1/8
38FE: A0           db   $A0                 ; REST    1/4
38FF: 8D           db   $8D                 ; NOTE    C5   1/8
3900: A0           db   $A0                 ; REST    1/4
3901: 8D           db   $8D                 ; NOTE    C5   1/8
3902: 80           db   $80                 ; REST    1/8
3903: 8D           db   $8D                 ; NOTE    C5   1/8
3904: A0           db   $A0                 ; REST    1/4
3905: 8D           db   $8D                 ; NOTE    C5   1/8
3906: A0           db   $A0                 ; REST    1/4
3907: 8D           db   $8D                 ; NOTE    C5   1/8
3908: 80           db   $80                 ; REST    1/8
3909: 8D           db   $8D                 ; NOTE    C5   1/8
390A: A0           db   $A0                 ; REST    1/4
390B: 8D           db   $8D                 ; NOTE    C5   1/8
390C: A0           db   $A0                 ; REST    1/4
390D: 8D           db   $8D                 ; NOTE    C5   1/8
390E: 80           db   $80                 ; REST    1/8
390F: 8D           db   $8D                 ; NOTE    C5   1/8
3910: A0           db   $A0                 ; REST    1/4
3911: 8F           db   $8F                 ; NOTE    D5   1/8
3912: A0           db   $A0                 ; REST    1/4
3913: 8F           db   $8F                 ; NOTE    D5   1/8
3914: 80           db   $80                 ; REST    1/8
3915: 8B           db   $8B                 ; NOTE    A#4  1/8
3916: A0           db   $A0                 ; REST    1/4
3917: 8B           db   $8B                 ; NOTE    A#4  1/8
3918: A0           db   $A0                 ; REST    1/4
3919: 8B           db   $8B                 ; NOTE    A#4  1/8
391A: 80           db   $80                 ; REST    1/8
391B: DF A7        db   $DF,$A7             ; NOTE    F#4  1/4.     ; dotted
391D: 87           db   $87                 ; NOTE    F#4  1/8
391E: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3920: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
3922: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3923: 94           db   $94                 ; NOTE    G5   1/8
3924: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3925: 8F           db   $8F                 ; NOTE    D5   1/8
3926: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3927: 91           db   $91                 ; NOTE    E5   1/8
3928: 72           db   $72                 ; NOTE    F5   1/16
3929: 74           db   $74                 ; NOTE    G5   1/16
392A: 76           db   $76                 ; NOTE    A5   1/16
392B: 78           db   $78                 ; NOTE    B5   1/16
392C: 7F 9C 38     db   $7F,$9C,$38         ; JUMP    L389C
392F: FF           db   $FF                 ; END never reached (after a jump)
; song $28 channel 2
3930: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3932: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
L3934:
3934: DF B6        db   $DF,$B6             ; NOTE    A4   1/4.     ; dotted
3936: 94           db   $94                 ; NOTE    G4   1/8
3937: DF D4        db   $DF,$D4             ; NOTE    G4   1/2.     ; dotted
3939: 8D           db   $8D                 ; NOTE    C4   1/8
393A: 91           db   $91                 ; NOTE    E4   1/8
393B: 96           db   $96                 ; NOTE    A4   1/8
393C: 94           db   $94                 ; NOTE    G4   1/8
393D: 92           db   $92                 ; NOTE    F4   1/8
393E: 91           db   $91                 ; NOTE    E4   1/8
393F: DF B6        db   $DF,$B6             ; NOTE    A4   1/4.     ; dotted
3941: 94           db   $94                 ; NOTE    G4   1/8
3942: DF D4        db   $DF,$D4             ; NOTE    G4   1/2.     ; dotted
3944: 8D           db   $8D                 ; NOTE    C4   1/8
3945: 91           db   $91                 ; NOTE    E4   1/8
3946: 96           db   $96                 ; NOTE    A4   1/8
3947: 94           db   $94                 ; NOTE    G4   1/8
3948: 92           db   $92                 ; NOTE    F4   1/8
3949: 94           db   $94                 ; NOTE    G4   1/8
394A: DF B6        db   $DF,$B6             ; NOTE    A4   1/4.     ; dotted
394C: 96           db   $96                 ; NOTE    A4   1/8
394D: DF D6        db   $DF,$D6             ; NOTE    A4   1/2.     ; dotted
394F: B6           db   $B6                 ; NOTE    A4   1/4
3950: B8           db   $B8                 ; NOTE    B4   1/4
3951: B9           db   $B9                 ; NOTE    C5   1/4
3952: D4           db   $D4                 ; NOTE    G4   1/2
3953: D2           db   $D2                 ; NOTE    F4   1/2
3954: B1           db   $B1                 ; NOTE    E4   1/4
3955: AF           db   $AF                 ; NOTE    D4   1/4
3956: AE           db   $AE                 ; NOTE    C#4  1/4
3957: AF           db   $AF                 ; NOTE    D4   1/4
3958: DF B6        db   $DF,$B6             ; NOTE    A4   1/4.     ; dotted
395A: 94           db   $94                 ; NOTE    G4   1/8
395B: DF D4        db   $DF,$D4             ; NOTE    G4   1/2.     ; dotted
395D: 8D           db   $8D                 ; NOTE    C4   1/8
395E: 91           db   $91                 ; NOTE    E4   1/8
395F: 96           db   $96                 ; NOTE    A4   1/8
3960: 94           db   $94                 ; NOTE    G4   1/8
3961: 92           db   $92                 ; NOTE    F4   1/8
3962: 91           db   $91                 ; NOTE    E4   1/8
3963: DF B9        db   $DF,$B9             ; NOTE    C5   1/4.     ; dotted
3965: 99           db   $99                 ; NOTE    C5   1/8
3966: 21           db   $21                 ; LEGATO  2           ; no key-off for next 2 notes
3967: DF D9        db   $DF,$D9             ; NOTE    C5   1/2.     ; dotted
3969: 99           db   $99                 ; NOTE    C5   1/8
396A: 99           db   $99                 ; NOTE    C5   1/8
396B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
396C: B9           db   $B9                 ; NOTE    C5   1/4
396D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
396E: B9           db   $B9                 ; NOTE    C5   1/4
396F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3970: B9           db   $B9                 ; NOTE    C5   1/4
3971: DF BE        db   $DF,$BE             ; NOTE    F5   1/4.     ; dotted
3973: 99           db   $99                 ; NOTE    C5   1/8
3974: DE           db   $DE                 ; NOTE    F5   1/2
3975: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3976: A0           db   $A0                 ; REST    1/4
3977: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3978: B9           db   $B9                 ; NOTE    C5   1/4
3979: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
397A: B9           db   $B9                 ; NOTE    C5   1/4
397B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
397C: B9           db   $B9                 ; NOTE    C5   1/4
397D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
397E: BB           db   $BB                 ; NOTE    D5   1/4
397F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3980: BD           db   $BD                 ; NOTE    E5   1/4
3981: DF DE        db   $DF,$DE             ; NOTE    F5   1/2.     ; dotted
3983: BE           db   $BE                 ; NOTE    F5   1/4
3984: FB           db   $FB                 ; NOTE    D5   1
3985: 02 01        db   $02,$01             ; VOICE   2, $01       ; instrument 2, gate 1/16
3987: 89           db   $89                 ; NOTE    G#3  1/8
3988: A0           db   $A0                 ; REST    1/4
3989: 89           db   $89                 ; NOTE    G#3  1/8
398A: A0           db   $A0                 ; REST    1/4
398B: 89           db   $89                 ; NOTE    G#3  1/8
398C: 80           db   $80                 ; REST    1/8
398D: 8B           db   $8B                 ; NOTE    A#3  1/8
398E: A0           db   $A0                 ; REST    1/4
398F: 8B           db   $8B                 ; NOTE    A#3  1/8
3990: A0           db   $A0                 ; REST    1/4
3991: 8B           db   $8B                 ; NOTE    A#3  1/8
3992: 80           db   $80                 ; REST    1/8
3993: 8B           db   $8B                 ; NOTE    A#3  1/8
3994: A0           db   $A0                 ; REST    1/4
3995: 88           db   $88                 ; NOTE    G3   1/8
3996: A0           db   $A0                 ; REST    1/4
3997: 88           db   $88                 ; NOTE    G3   1/8
3998: 80           db   $80                 ; REST    1/8
3999: 89           db   $89                 ; NOTE    G#3  1/8
399A: A0           db   $A0                 ; REST    1/4
399B: 89           db   $89                 ; NOTE    G#3  1/8
399C: A0           db   $A0                 ; REST    1/4
399D: 89           db   $89                 ; NOTE    G#3  1/8
399E: 80           db   $80                 ; REST    1/8
399F: 8A           db   $8A                 ; NOTE    A3   1/8
39A0: A0           db   $A0                 ; REST    1/4
39A1: 89           db   $89                 ; NOTE    G#3  1/8
39A2: A0           db   $A0                 ; REST    1/4
39A3: 89           db   $89                 ; NOTE    G#3  1/8
39A4: 80           db   $80                 ; REST    1/8
39A5: 89           db   $89                 ; NOTE    G#3  1/8
39A6: A0           db   $A0                 ; REST    1/4
39A7: 8B           db   $8B                 ; NOTE    A#3  1/8
39A8: A0           db   $A0                 ; REST    1/4
39A9: 8B           db   $8B                 ; NOTE    A#3  1/8
39AA: 80           db   $80                 ; REST    1/8
39AB: 88           db   $88                 ; NOTE    G3   1/8
39AC: A0           db   $A0                 ; REST    1/4
39AD: 88           db   $88                 ; NOTE    G3   1/8
39AE: A0           db   $A0                 ; REST    1/4
39AF: 88           db   $88                 ; NOTE    G3   1/8
39B0: 80           db   $80                 ; REST    1/8
39B1: DF A4        db   $DF,$A4             ; NOTE    D#3  1/4.     ; dotted
39B3: 84           db   $84                 ; NOTE    D#3  1/8
39B4: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
39B6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39B7: 88           db   $88                 ; NOTE    G3   1/8
39B8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39B9: 8C           db   $8C                 ; NOTE    B3   1/8
39BA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39BB: 8D           db   $8D                 ; NOTE    C4   1/8
39BC: 6F           db   $6F                 ; NOTE    D4   1/16
39BD: 71           db   $71                 ; NOTE    E4   1/16
39BE: 72           db   $72                 ; NOTE    F4   1/16
39BF: 74           db   $74                 ; NOTE    G4   1/16
39C0: 7F 34 39     db   $7F,$34,$39         ; JUMP    L3934
39C3: FF           db   $FF                 ; END never reached (after a jump)
; song $28 channel 3
39C4: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
39C6: 05 0E        db   $05,$0E             ; VOICE   5, $0E       ; instrument 5, gate 14/16
L39C8:
39C8: DF D9        db   $DF,$D9             ; NOTE    C5   1/2.     ; dotted
39CA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39CB: 94           db   $94                 ; NOTE    G4   1/8
39CC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39CD: 94           db   $94                 ; NOTE    G4   1/8
39CE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39CF: 94           db   $94                 ; NOTE    G4   1/8
39D0: CD           db   $CD                 ; NOTE    C4   1/2
39D1: B9           db   $B9                 ; NOTE    C5   1/4
39D2: B8           db   $B8                 ; NOTE    B4   1/4
39D3: DF D6        db   $DF,$D6             ; NOTE    A4   1/2.     ; dotted
39D5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39D6: 91           db   $91                 ; NOTE    E4   1/8
39D7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39D8: 91           db   $91                 ; NOTE    E4   1/8
39D9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39DA: 91           db   $91                 ; NOTE    E4   1/8
39DB: CA           db   $CA                 ; NOTE    A3   1/2
39DC: B6           db   $B6                 ; NOTE    A4   1/4
39DD: B4           db   $B4                 ; NOTE    G4   1/4
39DE: DF D2        db   $DF,$D2             ; NOTE    F4   1/2.     ; dotted
39E0: B1           db   $B1                 ; NOTE    E4   1/4
39E1: CF           db   $CF                 ; NOTE    D4   1/2
39E2: B1           db   $B1                 ; NOTE    E4   1/4
39E3: B2           db   $B2                 ; NOTE    F4   1/4
39E4: 00           db   $00                 ; REST    0
39E5: B4           db   $B4                 ; NOTE    G4   1/4
39E6: B5           db   $B5                 ; NOTE    G#4  1/4
39E7: B6           db   $B6                 ; NOTE    A4   1/4
39E8: B2           db   $B2                 ; NOTE    F4   1/4
39E9: B1           db   $B1                 ; NOTE    E4   1/4
39EA: B0           db   $B0                 ; NOTE    D#4  1/4
39EB: AF           db   $AF                 ; NOTE    D4   1/4
39EC: B4           db   $B4                 ; NOTE    G4   1/4
39ED: DF D9        db   $DF,$D9             ; NOTE    C5   1/2.     ; dotted
39EF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39F0: 94           db   $94                 ; NOTE    G4   1/8
39F1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39F2: 94           db   $94                 ; NOTE    G4   1/8
39F3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39F4: 94           db   $94                 ; NOTE    G4   1/8
39F5: CD           db   $CD                 ; NOTE    C4   1/2
39F6: B9           db   $B9                 ; NOTE    C5   1/4
39F7: B8           db   $B8                 ; NOTE    B4   1/4
39F8: DF D6        db   $DF,$D6             ; NOTE    A4   1/2.     ; dotted
39FA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39FB: 91           db   $91                 ; NOTE    E4   1/8
39FC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39FD: 91           db   $91                 ; NOTE    E4   1/8
39FE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
39FF: 91           db   $91                 ; NOTE    E4   1/8
3A00: D6           db   $D6                 ; NOTE    A4   1/2
3A01: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A02: B4           db   $B4                 ; NOTE    G4   1/4
3A03: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A04: B4           db   $B4                 ; NOTE    G4   1/4
3A05: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A06: B4           db   $B4                 ; NOTE    G4   1/4
3A07: DF D2        db   $DF,$D2             ; NOTE    F4   1/2.     ; dotted
3A09: B1           db   $B1                 ; NOTE    E4   1/4
3A0A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A0B: AF           db   $AF                 ; NOTE    D4   1/4
3A0C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A0D: AF           db   $AF                 ; NOTE    D4   1/4
3A0E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A0F: AF           db   $AF                 ; NOTE    D4   1/4
3A10: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A11: AF           db   $AF                 ; NOTE    D4   1/4
3A12: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A13: B1           db   $B1                 ; NOTE    E4   1/4
3A14: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A15: B2           db   $B2                 ; NOTE    F4   1/4
3A16: DF B7        db   $DF,$B7             ; NOTE    A#4  1/4.     ; dotted
3A18: 92           db   $92                 ; NOTE    F4   1/8
3A19: B7           db   $B7                 ; NOTE    A#4  1/4
3A1A: 97           db   $97                 ; NOTE    A#4  1/8
3A1B: 96           db   $96                 ; NOTE    A4   1/8
3A1C: DF 94        db   $DF,$94             ; NOTE    G4   1/8.     ; dotted
3A1E: 6F           db   $6F                 ; NOTE    D4   1/16
3A1F: B4           db   $B4                 ; NOTE    G4   1/4
3A20: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A21: 80           db   $80                 ; REST    1/8
3A22: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A23: 94           db   $94                 ; NOTE    G4   1/8
3A24: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A25: 94           db   $94                 ; NOTE    G4   1/8
3A26: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A27: 94           db   $94                 ; NOTE    G4   1/8
3A28: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A29: 94           db   $94                 ; NOTE    G4   1/8
3A2A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A2B: 94           db   $94                 ; NOTE    G4   1/8
3A2C: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3A2E: 02 01        db   $02,$01             ; VOICE   2, $01       ; instrument 2, gate 1/16
3A30: 84           db   $84                 ; NOTE    D#4  1/8
3A31: A0           db   $A0                 ; REST    1/4
3A32: 84           db   $84                 ; NOTE    D#4  1/8
3A33: A0           db   $A0                 ; REST    1/4
3A34: 84           db   $84                 ; NOTE    D#4  1/8
3A35: 80           db   $80                 ; REST    1/8
3A36: 86           db   $86                 ; NOTE    F4   1/8
3A37: A0           db   $A0                 ; REST    1/4
3A38: 86           db   $86                 ; NOTE    F4   1/8
3A39: A0           db   $A0                 ; REST    1/4
3A3A: 86           db   $86                 ; NOTE    F4   1/8
3A3B: 80           db   $80                 ; REST    1/8
3A3C: 86           db   $86                 ; NOTE    F4   1/8
3A3D: A0           db   $A0                 ; REST    1/4
3A3E: 85           db   $85                 ; NOTE    E4   1/8
3A3F: A0           db   $A0                 ; REST    1/4
3A40: 85           db   $85                 ; NOTE    E4   1/8
3A41: 80           db   $80                 ; REST    1/8
3A42: 86           db   $86                 ; NOTE    F4   1/8
3A43: A0           db   $A0                 ; REST    1/4
3A44: 86           db   $86                 ; NOTE    F4   1/8
3A45: A0           db   $A0                 ; REST    1/4
3A46: 86           db   $86                 ; NOTE    F4   1/8
3A47: 80           db   $80                 ; REST    1/8
3A48: 86           db   $86                 ; NOTE    F4   1/8
3A49: A0           db   $A0                 ; REST    1/4
3A4A: 84           db   $84                 ; NOTE    D#4  1/8
3A4B: A0           db   $A0                 ; REST    1/4
3A4C: 84           db   $84                 ; NOTE    D#4  1/8
3A4D: 80           db   $80                 ; REST    1/8
3A4E: 86           db   $86                 ; NOTE    F4   1/8
3A4F: A0           db   $A0                 ; REST    1/4
3A50: 86           db   $86                 ; NOTE    F4   1/8
3A51: A0           db   $A0                 ; REST    1/4
3A52: 86           db   $86                 ; NOTE    F4   1/8
3A53: 80           db   $80                 ; REST    1/8
3A54: 85           db   $85                 ; NOTE    E4   1/8
3A55: A0           db   $A0                 ; REST    1/4
3A56: 85           db   $85                 ; NOTE    E4   1/8
3A57: A0           db   $A0                 ; REST    1/4
3A58: 85           db   $85                 ; NOTE    E4   1/8
3A59: 80           db   $80                 ; REST    1/8
3A5A: DF A1        db   $DF,$A1             ; NOTE    C4   1/4.     ; dotted
3A5C: 81           db   $81                 ; NOTE    C4   1/8
3A5D: 05 0E        db   $05,$0E             ; VOICE   5, $0E       ; instrument 5, gate 14/16
3A5F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A60: 88           db   $88                 ; NOTE    G4   1/8
3A61: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A62: 94           db   $94                 ; NOTE    G5   1/8
3A63: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A64: 93           db   $93                 ; NOTE    F#5  1/8
3A65: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A66: 72           db   $72                 ; NOTE    F5   1/16
3A67: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A68: 71           db   $71                 ; NOTE    E5   1/16
3A69: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A6A: 6F           db   $6F                 ; NOTE    D5   1/16
3A6B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A6C: 6D           db   $6D                 ; NOTE    C5   1/16
3A6D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A6E: 6C           db   $6C                 ; NOTE    B4   1/16
3A6F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A70: 68           db   $68                 ; NOTE    G4   1/16
3A71: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3A73: 7F C8 39     db   $7F,$C8,$39         ; JUMP    L39C8
3A76: FF           db   $FF                 ; END never reached (after a jump)
; song $28 channel 4
3A77: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
3A79: 05 0E        db   $05,$0E             ; VOICE   5, $0E       ; instrument 5, gate 14/16
L3A7B:
3A7B: DF D9        db   $DF,$D9             ; NOTE    C4   1/2.     ; dotted
3A7D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A7E: 94           db   $94                 ; NOTE    G3   1/8
3A7F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A80: 94           db   $94                 ; NOTE    G3   1/8
3A81: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A82: 94           db   $94                 ; NOTE    G3   1/8
3A83: CD           db   $CD                 ; NOTE    C3   1/2
3A84: B9           db   $B9                 ; NOTE    C4   1/4
3A85: B8           db   $B8                 ; NOTE    B3   1/4
3A86: DF D6        db   $DF,$D6             ; NOTE    A3   1/2.     ; dotted
3A88: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A89: 91           db   $91                 ; NOTE    E3   1/8
3A8A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A8B: 91           db   $91                 ; NOTE    E3   1/8
3A8C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3A8D: 91           db   $91                 ; NOTE    E3   1/8
3A8E: CA           db   $CA                 ; NOTE    A2   1/2
3A8F: B6           db   $B6                 ; NOTE    A3   1/4
3A90: B4           db   $B4                 ; NOTE    G3   1/4
3A91: DF D2        db   $DF,$D2             ; NOTE    F3   1/2.     ; dotted
3A93: B1           db   $B1                 ; NOTE    E3   1/4
3A94: CF           db   $CF                 ; NOTE    D3   1/2
3A95: B1           db   $B1                 ; NOTE    E3   1/4
3A96: B2           db   $B2                 ; NOTE    F3   1/4
3A97: 00           db   $00                 ; REST    0
3A98: B4           db   $B4                 ; NOTE    G3   1/4
3A99: B5           db   $B5                 ; NOTE    G#3  1/4
3A9A: B6           db   $B6                 ; NOTE    A3   1/4
3A9B: B2           db   $B2                 ; NOTE    F3   1/4
3A9C: B1           db   $B1                 ; NOTE    E3   1/4
3A9D: B0           db   $B0                 ; NOTE    D#3  1/4
3A9E: AF           db   $AF                 ; NOTE    D3   1/4
3A9F: B4           db   $B4                 ; NOTE    G3   1/4
3AA0: DF D9        db   $DF,$D9             ; NOTE    C4   1/2.     ; dotted
3AA2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AA3: 94           db   $94                 ; NOTE    G3   1/8
3AA4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AA5: 94           db   $94                 ; NOTE    G3   1/8
3AA6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AA7: 94           db   $94                 ; NOTE    G3   1/8
3AA8: CD           db   $CD                 ; NOTE    C3   1/2
3AA9: B9           db   $B9                 ; NOTE    C4   1/4
3AAA: B8           db   $B8                 ; NOTE    B3   1/4
3AAB: DF D6        db   $DF,$D6             ; NOTE    A3   1/2.     ; dotted
3AAD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AAE: 91           db   $91                 ; NOTE    E3   1/8
3AAF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AB0: 91           db   $91                 ; NOTE    E3   1/8
3AB1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AB2: 91           db   $91                 ; NOTE    E3   1/8
3AB3: D6           db   $D6                 ; NOTE    A3   1/2
3AB4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AB5: B4           db   $B4                 ; NOTE    G3   1/4
3AB6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AB7: B4           db   $B4                 ; NOTE    G3   1/4
3AB8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AB9: B4           db   $B4                 ; NOTE    G3   1/4
3ABA: DF D2        db   $DF,$D2             ; NOTE    F3   1/2.     ; dotted
3ABC: B1           db   $B1                 ; NOTE    E3   1/4
3ABD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3ABE: AF           db   $AF                 ; NOTE    D3   1/4
3ABF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AC0: AF           db   $AF                 ; NOTE    D3   1/4
3AC1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AC2: AF           db   $AF                 ; NOTE    D3   1/4
3AC3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AC4: AF           db   $AF                 ; NOTE    D3   1/4
3AC5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AC6: B1           db   $B1                 ; NOTE    E3   1/4
3AC7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AC8: B2           db   $B2                 ; NOTE    F3   1/4
3AC9: DF B7        db   $DF,$B7             ; NOTE    A#3  1/4.     ; dotted
3ACB: 92           db   $92                 ; NOTE    F3   1/8
3ACC: B7           db   $B7                 ; NOTE    A#3  1/4
3ACD: 97           db   $97                 ; NOTE    A#3  1/8
3ACE: 96           db   $96                 ; NOTE    A3   1/8
3ACF: DF 94        db   $DF,$94             ; NOTE    G3   1/8.     ; dotted
3AD1: 6F           db   $6F                 ; NOTE    D3   1/16
3AD2: B4           db   $B4                 ; NOTE    G3   1/4
3AD3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AD4: 80           db   $80                 ; REST    1/8
3AD5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AD6: 94           db   $94                 ; NOTE    G3   1/8
3AD7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3AD8: 94           db   $94                 ; NOTE    G3   1/8
3AD9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3ADA: 94           db   $94                 ; NOTE    G3   1/8
3ADB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3ADC: 94           db   $94                 ; NOTE    G3   1/8
3ADD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3ADE: 94           db   $94                 ; NOTE    G3   1/8
3ADF: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3AE1: 0A 0E        db   $0A,$0E             ; VOICE   10, $0E       ; instrument 10, gate 14/16
3AE3: 89           db   $89                 ; NOTE    G#4  1/8
3AE4: 8D           db   $8D                 ; NOTE    C5   1/8
3AE5: 90           db   $90                 ; NOTE    D#5  1/8
3AE6: 8D           db   $8D                 ; NOTE    C5   1/8
3AE7: 95           db   $95                 ; NOTE    G#5  1/8
3AE8: 90           db   $90                 ; NOTE    D#5  1/8
3AE9: 8D           db   $8D                 ; NOTE    C5   1/8
3AEA: 90           db   $90                 ; NOTE    D#5  1/8
3AEB: 89           db   $89                 ; NOTE    G#4  1/8
3AEC: 8B           db   $8B                 ; NOTE    A#4  1/8
3AED: 8F           db   $8F                 ; NOTE    D5   1/8
3AEE: 8B           db   $8B                 ; NOTE    A#4  1/8
3AEF: 92           db   $92                 ; NOTE    F5   1/8
3AF0: 8F           db   $8F                 ; NOTE    D5   1/8
3AF1: 8B           db   $8B                 ; NOTE    A#4  1/8
3AF2: 8F           db   $8F                 ; NOTE    D5   1/8
3AF3: 88           db   $88                 ; NOTE    G4   1/8
3AF4: 8B           db   $8B                 ; NOTE    A#4  1/8
3AF5: 8E           db   $8E                 ; NOTE    C#5  1/8
3AF6: 92           db   $92                 ; NOTE    F5   1/8
3AF7: 81           db   $81                 ; NOTE    C4   1/8
3AF8: 88           db   $88                 ; NOTE    G4   1/8
3AF9: 85           db   $85                 ; NOTE    E4   1/8
3AFA: 8D           db   $8D                 ; NOTE    C5   1/8
3AFB: 86           db   $86                 ; NOTE    F4   1/8
3AFC: 89           db   $89                 ; NOTE    G#4  1/8
3AFD: 8D           db   $8D                 ; NOTE    C5   1/8
3AFE: 89           db   $89                 ; NOTE    G#4  1/8
3AFF: 85           db   $85                 ; NOTE    E4   1/8
3B00: 89           db   $89                 ; NOTE    G#4  1/8
3B01: 8D           db   $8D                 ; NOTE    C5   1/8
3B02: 89           db   $89                 ; NOTE    G#4  1/8
3B03: 84           db   $84                 ; NOTE    D#4  1/8
3B04: 8A           db   $8A                 ; NOTE    A4   1/8
3B05: 87           db   $87                 ; NOTE    F#4  1/8
3B06: 8D           db   $8D                 ; NOTE    C5   1/8
3B07: 84           db   $84                 ; NOTE    D#4  1/8
3B08: 87           db   $87                 ; NOTE    F#4  1/8
3B09: 89           db   $89                 ; NOTE    G#4  1/8
3B0A: 8D           db   $8D                 ; NOTE    C5   1/8
3B0B: 83           db   $83                 ; NOTE    D4   1/8
3B0C: 86           db   $86                 ; NOTE    F4   1/8
3B0D: 89           db   $89                 ; NOTE    G#4  1/8
3B0E: 8D           db   $8D                 ; NOTE    C5   1/8
3B0F: 88           db   $88                 ; NOTE    G4   1/8
3B10: 8B           db   $8B                 ; NOTE    A#4  1/8
3B11: 8F           db   $8F                 ; NOTE    D5   1/8
3B12: 86           db   $86                 ; NOTE    F4   1/8
3B13: 85           db   $85                 ; NOTE    E4   1/8
3B14: 88           db   $88                 ; NOTE    G4   1/8
3B15: 8B           db   $8B                 ; NOTE    A#4  1/8
3B16: 83           db   $83                 ; NOTE    D4   1/8
3B17: 82           db   $82                 ; NOTE    C#4  1/8
3B18: 85           db   $85                 ; NOTE    E4   1/8
3B19: 88           db   $88                 ; NOTE    G4   1/8
3B1A: 8B           db   $8B                 ; NOTE    A#4  1/8
3B1B: 83           db   $83                 ; NOTE    D4   1/8
3B1C: 86           db   $86                 ; NOTE    F4   1/8
3B1D: 89           db   $89                 ; NOTE    G#4  1/8
3B1E: 8D           db   $8D                 ; NOTE    C5   1/8
3B1F: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
3B21: 05 0E        db   $05,$0E             ; VOICE   5, $0E       ; instrument 5, gate 14/16
3B23: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B24: 88           db   $88                 ; NOTE    G2   1/8
3B25: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B26: 94           db   $94                 ; NOTE    G3   1/8
3B27: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B28: 93           db   $93                 ; NOTE    F#3  1/8
3B29: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B2A: 72           db   $72                 ; NOTE    F3   1/16
3B2B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B2C: 71           db   $71                 ; NOTE    E3   1/16
3B2D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B2E: 6F           db   $6F                 ; NOTE    D3   1/16
3B2F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B30: 6D           db   $6D                 ; NOTE    C3   1/16
3B31: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B32: 6C           db   $6C                 ; NOTE    B2   1/16
3B33: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B34: 68           db   $68                 ; NOTE    G2   1/16
3B35: 7F 7B 3A     db   $7F,$7B,$3A         ; JUMP    L3A7B
3B38: FF           db   $FF                 ; END never reached (after a jump)
; song $28 channel 5
3B39: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
L3B3B:
3B3B: 9F           db   $9F                 ; LOOP_START
3B3C: 81           db   $81                 ; NOTE    C3   1/8
3B3D: 61           db   $61                 ; NOTE    C3   1/16
3B3E: 61           db   $61                 ; NOTE    C3   1/16
3B3F: 81           db   $81                 ; NOTE    C3   1/8
3B40: 61           db   $61                 ; NOTE    C3   1/16
3B41: 61           db   $61                 ; NOTE    C3   1/16
3B42: 81           db   $81                 ; NOTE    C3   1/8
3B43: 61           db   $61                 ; NOTE    C3   1/16
3B44: 61           db   $61                 ; NOTE    C3   1/16
3B45: 61           db   $61                 ; NOTE    C3   1/16
3B46: 61           db   $61                 ; NOTE    C3   1/16
3B47: 61           db   $61                 ; NOTE    C3   1/16
3B48: 61           db   $61                 ; NOTE    C3   1/16
3B49: 81           db   $81                 ; NOTE    C3   1/8
3B4A: 61           db   $61                 ; NOTE    C3   1/16
3B4B: 61           db   $61                 ; NOTE    C3   1/16
3B4C: 81           db   $81                 ; NOTE    C3   1/8
3B4D: 61           db   $61                 ; NOTE    C3   1/16
3B4E: 61           db   $61                 ; NOTE    C3   1/16
3B4F: 81           db   $81                 ; NOTE    C3   1/8
3B50: 61           db   $61                 ; NOTE    C3   1/16
3B51: 61           db   $61                 ; NOTE    C3   1/16
3B52: 81           db   $81                 ; NOTE    C3   1/8
3B53: 61           db   $61                 ; NOTE    C3   1/16
3B54: 61           db   $61                 ; NOTE    C3   1/16
3B55: BF 07        db   $BF,$07             ; LOOP    7           ; play section 7 times
3B57: 9F           db   $9F                 ; LOOP_START
3B58: 61           db   $61                 ; NOTE    C3   1/16
3B59: 61           db   $61                 ; NOTE    C3   1/16
3B5A: 81           db   $81                 ; NOTE    C3   1/8
3B5B: 80           db   $80                 ; REST    1/8
3B5C: 61           db   $61                 ; NOTE    C3   1/16
3B5D: 61           db   $61                 ; NOTE    C3   1/16
3B5E: 81           db   $81                 ; NOTE    C3   1/8
3B5F: 80           db   $80                 ; REST    1/8
3B60: 61           db   $61                 ; NOTE    C3   1/16
3B61: 61           db   $61                 ; NOTE    C3   1/16
3B62: 81           db   $81                 ; NOTE    C3   1/8
3B63: BF 07        db   $BF,$07             ; LOOP    7           ; play section 7 times
3B65: 7F 3B 3B     db   $7F,$3B,$3B         ; JUMP    L3B3B
3B68: FF           db   $FF                 ; END never reached (after a jump)

;--------------------------------------------------------------------------------
; SONG $29 SFX_TOPSCORE: top score jingle
;--------------------------------------------------------------------------------
SONG29_TOPSCORE:
3B69: CD 00 02     call CLEAR_MUSIC_LAYER2
3B6C: 21 72 3B     ld   hl,L3B72
3B6F: C3 24 02     jp   START_SONG
L3B72:
3B72: 06           db   $06                 ; tempo 6
3B73: 8B 3B 01 06  db   $8B,$3B,$01,$06     ; channel 0 (chip 1): data L3B8B, voice 1, gate 6/16
3B77: BA 3B 01 03  db   $BA,$3B,$01,$03     ; channel 1 (chip 1): data L3BBA, voice 1, gate 3/16
3B7B: E9 3B 01 03  db   $E9,$3B,$01,$03     ; channel 2 (chip 1): data L3BE9, voice 1, gate 3/16
3B7F: 2A 3C 05 0E  db   $2A,$3C,$05,$0E     ; channel 3 (chip 2): data L3C2A, voice 5, gate 14/16
3B83: 54 3C 05 0E  db   $54,$3C,$05,$0E     ; channel 4 (chip 2): data L3C54, voice 5, gate 14/16
3B87: 8D 3C 06 03  db   $8D,$3C,$06,$03     ; channel 5 (chip 2): data L3C8D, voice 6, gate 3/16
; song $29 channel 0
3B8B: 1F 3B        db   $1F,$3B             ; OCTAVE  59          ; pitch 1 = C5
3B8D: DF C9        db   $DF,$C9             ; NOTE    G#5  1/2.     ; dotted
3B8F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B90: 89           db   $89                 ; NOTE    G#5  1/8
3B91: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B92: 89           db   $89                 ; NOTE    G#5  1/8
3B93: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B94: 89           db   $89                 ; NOTE    G#5  1/8
3B95: A9           db   $A9                 ; NOTE    G#5  1/4
3B96: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B97: 89           db   $89                 ; NOTE    G#5  1/8
3B98: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B99: 89           db   $89                 ; NOTE    G#5  1/8
3B9A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B9B: 89           db   $89                 ; NOTE    G#5  1/8
3B9C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B9D: 89           db   $89                 ; NOTE    G#5  1/8
3B9E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3B9F: 8B           db   $8B                 ; NOTE    A#5  1/8
3BA0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BA1: 8D           db   $8D                 ; NOTE    C6   1/8
3BA2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BA3: 89           db   $89                 ; NOTE    G#5  1/8
3BA4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BA5: 8B           db   $8B                 ; NOTE    A#5  1/8
3BA6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BA7: 8D           db   $8D                 ; NOTE    C6   1/8
3BA8: AE           db   $AE                 ; NOTE    C#6  1/4
3BA9: B0           db   $B0                 ; NOTE    D#6  1/4
3BAA: B2           db   $B2                 ; NOTE    F6   1/4
3BAB: B4           db   $B4                 ; NOTE    G6   1/4
3BAC: DF B5        db   $DF,$B5             ; NOTE    G#6  1/4.     ; dotted
3BAE: 75           db   $75                 ; NOTE    G#6  1/16
3BAF: 75           db   $75                 ; NOTE    G#6  1/16
3BB0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BB1: B7           db   $B7                 ; NOTE    A#6  1/4
3BB2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BB3: B5           db   $B5                 ; NOTE    G#6  1/4
3BB4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BB5: B7           db   $B7                 ; NOTE    A#6  1/4
3BB6: 22           db   $22                 ; LEGATO  3           ; no key-off for next 3 notes
3BB7: F9           db   $F9                 ; NOTE    C7   1
3BB8: F9           db   $F9                 ; NOTE    C7   1
3BB9: FF           db   $FF                 ; END
; song $29 channel 1
3BBA: 1F 3B        db   $1F,$3B             ; OCTAVE  59          ; pitch 1 = C5
3BBC: DF C4        db   $DF,$C4             ; NOTE    D#5  1/2.     ; dotted
3BBE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BBF: 84           db   $84                 ; NOTE    D#5  1/8
3BC0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BC1: 84           db   $84                 ; NOTE    D#5  1/8
3BC2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BC3: 84           db   $84                 ; NOTE    D#5  1/8
3BC4: A4           db   $A4                 ; NOTE    D#5  1/4
3BC5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BC6: 84           db   $84                 ; NOTE    D#5  1/8
3BC7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BC8: 84           db   $84                 ; NOTE    D#5  1/8
3BC9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BCA: 84           db   $84                 ; NOTE    D#5  1/8
3BCB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BCC: 84           db   $84                 ; NOTE    D#5  1/8
3BCD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BCE: 89           db   $89                 ; NOTE    G#5  1/8
3BCF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BD0: 8B           db   $8B                 ; NOTE    A#5  1/8
3BD1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BD2: 84           db   $84                 ; NOTE    D#5  1/8
3BD3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BD4: 89           db   $89                 ; NOTE    G#5  1/8
3BD5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BD6: 8B           db   $8B                 ; NOTE    A#5  1/8
3BD7: A9           db   $A9                 ; NOTE    G#5  1/4
3BD8: AB           db   $AB                 ; NOTE    A#5  1/4
3BD9: AE           db   $AE                 ; NOTE    C#6  1/4
3BDA: B0           db   $B0                 ; NOTE    D#6  1/4
3BDB: DF B2        db   $DF,$B2             ; NOTE    F6   1/4.     ; dotted
3BDD: 72           db   $72                 ; NOTE    F6   1/16
3BDE: 72           db   $72                 ; NOTE    F6   1/16
3BDF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BE0: B1           db   $B1                 ; NOTE    E6   1/4
3BE1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BE2: B1           db   $B1                 ; NOTE    E6   1/4
3BE3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BE4: B1           db   $B1                 ; NOTE    E6   1/4
3BE5: 22           db   $22                 ; LEGATO  3           ; no key-off for next 3 notes
3BE6: F5           db   $F5                 ; NOTE    G#6  1
3BE7: F5           db   $F5                 ; NOTE    G#6  1
3BE8: FF           db   $FF                 ; END
; song $29 channel 2
3BE9: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3BEB: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
3BED: DF CD        db   $DF,$CD             ; NOTE    C5   1/2.     ; dotted
3BEF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BF0: 8D           db   $8D                 ; NOTE    C5   1/8
3BF1: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BF2: 8D           db   $8D                 ; NOTE    C5   1/8
3BF3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BF4: 8D           db   $8D                 ; NOTE    C5   1/8
3BF5: AD           db   $AD                 ; NOTE    C5   1/4
3BF6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BF7: 8D           db   $8D                 ; NOTE    C5   1/8
3BF8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BF9: 8D           db   $8D                 ; NOTE    C5   1/8
3BFA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BFB: 8D           db   $8D                 ; NOTE    C5   1/8
3BFC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BFD: 8D           db   $8D                 ; NOTE    C5   1/8
3BFE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3BFF: 90           db   $90                 ; NOTE    D#5  1/8
3C00: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C01: 90           db   $90                 ; NOTE    D#5  1/8
3C02: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C03: 8D           db   $8D                 ; NOTE    C5   1/8
3C04: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C05: 90           db   $90                 ; NOTE    D#5  1/8
3C06: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C07: 90           db   $90                 ; NOTE    D#5  1/8
3C08: B2           db   $B2                 ; NOTE    F5   1/4
3C09: B5           db   $B5                 ; NOTE    G#5  1/4
3C0A: B5           db   $B5                 ; NOTE    G#5  1/4
3C0B: B9           db   $B9                 ; NOTE    C6   1/4
3C0C: DF BA        db   $DF,$BA             ; NOTE    C#6  1/4.     ; dotted
3C0E: 7A           db   $7A                 ; NOTE    C#6  1/16
3C0F: 7A           db   $7A                 ; NOTE    C#6  1/16
3C10: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C11: BA           db   $BA                 ; NOTE    C#6  1/4
3C12: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C13: BA           db   $BA                 ; NOTE    C#6  1/4
3C14: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C15: BA           db   $BA                 ; NOTE    C#6  1/4
3C16: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
3C18: B5           db   $B5                 ; NOTE    G#5  1/4
3C19: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C1A: 95           db   $95                 ; NOTE    G#5  1/8
3C1B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C1C: 95           db   $95                 ; NOTE    G#5  1/8
3C1D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C1E: 95           db   $95                 ; NOTE    G#5  1/8
3C1F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C20: 95           db   $95                 ; NOTE    G#5  1/8
3C21: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C22: 97           db   $97                 ; NOTE    A#5  1/8
3C23: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C24: 99           db   $99                 ; NOTE    C6   1/8
3C25: 95           db   $95                 ; NOTE    G#5  1/8
3C26: 97           db   $97                 ; NOTE    A#5  1/8
3C27: 99           db   $99                 ; NOTE    C6   1/8
3C28: F5           db   $F5                 ; NOTE    G#5  1
3C29: FF           db   $FF                 ; END
; song $29 channel 3
3C2A: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3C2C: C9           db   $C9                 ; NOTE    G#4  1/2
3C2D: C8           db   $C8                 ; NOTE    G4   1/2
3C2E: C6           db   $C6                 ; NOTE    F4   1/2
3C2F: A4           db   $A4                 ; NOTE    D#4  1/4
3C30: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C31: 84           db   $84                 ; NOTE    D#4  1/8
3C32: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C33: 84           db   $84                 ; NOTE    D#4  1/8
3C34: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C35: 84           db   $84                 ; NOTE    D#4  1/8
3C36: 82           db   $82                 ; NOTE    C#4  1/8
3C37: 8E           db   $8E                 ; NOTE    C#5  1/8
3C38: 8D           db   $8D                 ; NOTE    C5   1/8
3C39: 8B           db   $8B                 ; NOTE    A#4  1/8
3C3A: 89           db   $89                 ; NOTE    G#4  1/8
3C3B: 88           db   $88                 ; NOTE    G4   1/8
3C3C: 86           db   $86                 ; NOTE    F4   1/8
3C3D: 84           db   $84                 ; NOTE    D#4  1/8
3C3E: C2           db   $C2                 ; NOTE    C#4  1/2
3C3F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C40: 82           db   $82                 ; NOTE    C#4  1/8
3C41: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C42: 8E           db   $8E                 ; NOTE    C#5  1/8
3C43: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C44: 82           db   $82                 ; NOTE    C#4  1/8
3C45: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C46: 8E           db   $8E                 ; NOTE    C#5  1/8
3C47: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C48: 82           db   $82                 ; NOTE    C#4  1/8
3C49: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C4A: 8E           db   $8E                 ; NOTE    C#5  1/8
3C4B: A9           db   $A9                 ; NOTE    G#4  1/4
3C4C: A8           db   $A8                 ; NOTE    G4   1/4
3C4D: A6           db   $A6                 ; NOTE    F4   1/4
3C4E: DF A4        db   $DF,$A4             ; NOTE    D#4  1/4.     ; dotted
3C50: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3C52: E9           db   $E9                 ; NOTE    G#3  1
3C53: FF           db   $FF                 ; END
; song $29 channel 4
3C54: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3C56: 05 0E        db   $05,$0E             ; VOICE   5, $0E       ; instrument 5, gate 14/16
3C58: C9           db   $C9                 ; NOTE    G#3  1/2
3C59: C8           db   $C8                 ; NOTE    G3   1/2
3C5A: C6           db   $C6                 ; NOTE    F3   1/2
3C5B: A4           db   $A4                 ; NOTE    D#3  1/4
3C5C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C5D: 84           db   $84                 ; NOTE    D#3  1/8
3C5E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C5F: 84           db   $84                 ; NOTE    D#3  1/8
3C60: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C61: 84           db   $84                 ; NOTE    D#3  1/8
3C62: 82           db   $82                 ; NOTE    C#3  1/8
3C63: 8E           db   $8E                 ; NOTE    C#4  1/8
3C64: 8D           db   $8D                 ; NOTE    C4   1/8
3C65: 8B           db   $8B                 ; NOTE    A#3  1/8
3C66: 89           db   $89                 ; NOTE    G#3  1/8
3C67: 88           db   $88                 ; NOTE    G3   1/8
3C68: 86           db   $86                 ; NOTE    F3   1/8
3C69: 84           db   $84                 ; NOTE    D#3  1/8
3C6A: C2           db   $C2                 ; NOTE    C#3  1/2
3C6B: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C6C: 82           db   $82                 ; NOTE    C#3  1/8
3C6D: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C6E: 8E           db   $8E                 ; NOTE    C#4  1/8
3C6F: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C70: 82           db   $82                 ; NOTE    C#3  1/8
3C71: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C72: 8E           db   $8E                 ; NOTE    C#4  1/8
3C73: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C74: 82           db   $82                 ; NOTE    C#3  1/8
3C75: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C76: 8E           db   $8E                 ; NOTE    C#4  1/8
3C77: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3C79: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
3C7B: B0           db   $B0                 ; NOTE    D#5  1/4
3C7C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C7D: 90           db   $90                 ; NOTE    D#5  1/8
3C7E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C7F: 90           db   $90                 ; NOTE    D#5  1/8
3C80: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C81: 90           db   $90                 ; NOTE    D#5  1/8
3C82: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C83: 90           db   $90                 ; NOTE    D#5  1/8
3C84: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C85: 95           db   $95                 ; NOTE    G#5  1/8
3C86: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3C87: 97           db   $97                 ; NOTE    A#5  1/8
3C88: 90           db   $90                 ; NOTE    D#5  1/8
3C89: 95           db   $95                 ; NOTE    G#5  1/8
3C8A: 97           db   $97                 ; NOTE    A#5  1/8
3C8B: F0           db   $F0                 ; NOTE    D#5  1
3C8C: FF           db   $FF                 ; END
; song $29 channel 5
3C8D: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3C8F: 06 03        db   $06,$03             ; VOICE   6, $03       ; instrument 6, gate 3/16
3C91: 9F           db   $9F                 ; LOOP_START
3C92: 49           db   $49                 ; NOTE    G#3  1/32
3C93: 49           db   $49                 ; NOTE    G#3  1/32
3C94: 49           db   $49                 ; NOTE    G#3  1/32
3C95: 49           db   $49                 ; NOTE    G#3  1/32
3C96: BF 0F        db   $BF,$0F             ; LOOP    15           ; play section 15 times
3C98: 04 03        db   $04,$03             ; VOICE   4, $03       ; instrument 4, gate 3/16
3C9A: 8E           db   $8E                 ; NOTE    C#4  1/8
3C9B: 89           db   $89                 ; NOTE    G#3  1/8
3C9C: 8E           db   $8E                 ; NOTE    C#4  1/8
3C9D: 89           db   $89                 ; NOTE    G#3  1/8
3C9E: 8E           db   $8E                 ; NOTE    C#4  1/8
3C9F: 89           db   $89                 ; NOTE    G#3  1/8
3CA0: 8E           db   $8E                 ; NOTE    C#4  1/8
3CA1: 89           db   $89                 ; NOTE    G#3  1/8
3CA2: 8E           db   $8E                 ; NOTE    C#4  1/8
3CA3: 89           db   $89                 ; NOTE    G#3  1/8
3CA4: 8E           db   $8E                 ; NOTE    C#4  1/8
3CA5: 89           db   $89                 ; NOTE    G#3  1/8
3CA6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CA7: 8E           db   $8E                 ; NOTE    C#4  1/8
3CA8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CA9: 89           db   $89                 ; NOTE    G#3  1/8
3CAA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CAB: 8E           db   $8E                 ; NOTE    C#4  1/8
3CAC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CAD: 89           db   $89                 ; NOTE    G#3  1/8
3CAE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CAF: 8E           db   $8E                 ; NOTE    C#4  1/8
3CB0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CB1: 89           db   $89                 ; NOTE    G#3  1/8
3CB2: B0           db   $B0                 ; NOTE    D#4  1/4
3CB3: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CB4: 8D           db   $8D                 ; NOTE    C4   1/8
3CB5: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CB6: 8D           db   $8D                 ; NOTE    C4   1/8
3CB7: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CB8: 8D           db   $8D                 ; NOTE    C4   1/8
3CB9: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
3CBB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CBC: 8D           db   $8D                 ; NOTE    C4   1/8
3CBD: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CBE: 90           db   $90                 ; NOTE    D#4  1/8
3CBF: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CC0: 90           db   $90                 ; NOTE    D#4  1/8
3CC1: 8D           db   $8D                 ; NOTE    C4   1/8
3CC2: 90           db   $90                 ; NOTE    D#4  1/8
3CC3: 90           db   $90                 ; NOTE    D#4  1/8
3CC4: ED           db   $ED                 ; NOTE    C4   1
3CC5: FF           db   $FF                 ; END

;--------------------------------------------------------------------------------
; SONG $2A SFX_AFTERHIGH: after name entry 'you're great' jingle
;--------------------------------------------------------------------------------
SONG2A_AFTERHIGH:
3CC6: CD 00 02     call CLEAR_MUSIC_LAYER2
3CC9: 21 CF 3C     ld   hl,L3CCF
3CCC: C3 24 02     jp   START_SONG
L3CCF:
3CCF: 06           db   $06                 ; tempo 6
3CD0: E8 3C 01 06  db   $E8,$3C,$01,$06     ; channel 0 (chip 1): data L3CE8, voice 1, gate 6/16
3CD4: 0E 3D 01 03  db   $0E,$3D,$01,$03     ; channel 1 (chip 1): data L3D0E, voice 1, gate 3/16
3CD8: 34 3D 01 03  db   $34,$3D,$01,$03     ; channel 2 (chip 1): data L3D34, voice 1, gate 3/16
3CDC: 5A 3D 09 03  db   $5A,$3D,$09,$03     ; channel 3 (chip 2): data L3D5A, voice 9, gate 3/16
3CE0: D8 3D 02 03  db   $D8,$3D,$02,$03     ; channel 4 (chip 2): data L3DD8, voice 2, gate 3/16
3CE4: 02 3E 02 03  db   $02,$3E,$02,$03     ; channel 5 (chip 2): data L3E02, voice 2, gate 3/16
; song $2A channel 0
3CE8: 1F 3B        db   $1F,$3B             ; OCTAVE  59          ; pitch 1 = C5
3CEA: 01 06        db   $01,$06             ; VOICE   1, $06       ; instrument 1, gate 6/16
3CEC: DF A9        db   $DF,$A9             ; NOTE    G#5  1/4.     ; dotted
3CEE: 84           db   $84                 ; NOTE    D#5  1/8
3CEF: A9           db   $A9                 ; NOTE    G#5  1/4
3CF0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CF1: 84           db   $84                 ; NOTE    D#5  1/8
3CF2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CF3: 89           db   $89                 ; NOTE    G#5  1/8
3CF4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3CF5: 8B           db   $8B                 ; NOTE    A#5  1/8
3CF6: DF 8D        db   $DF,$8D             ; NOTE    C6   1/8.     ; dotted
3CF8: 6D           db   $6D                 ; NOTE    C6   1/16
3CF9: DF AF        db   $DF,$AF             ; NOTE    D6   1/4.     ; dotted
3CFB: 8F           db   $8F                 ; NOTE    D6   1/8
3CFC: 66           db   $66                 ; NOTE    F5   1/16
3CFD: 6B           db   $6B                 ; NOTE    A#5  1/16
3CFE: 6F           db   $6F                 ; NOTE    D6   1/16
3CFF: 72           db   $72                 ; NOTE    F6   1/16
3D00: F4           db   $F4                 ; NOTE    G6   1
3D01: 94           db   $94                 ; NOTE    G6   1/8
3D02: 80           db   $80                 ; REST    1/8
3D03: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3D05: 02 03        db   $02,$03             ; VOICE   2, $03       ; instrument 2, gate 3/16
3D07: 79           db   $79                 ; NOTE    C6   1/16
3D08: 79           db   $79                 ; NOTE    C6   1/16
3D09: 79           db   $79                 ; NOTE    C6   1/16
3D0A: 79           db   $79                 ; NOTE    C6   1/16
3D0B: DF 99        db   $DF,$99             ; NOTE    C6   1/8.     ; dotted
3D0D: FF           db   $FF                 ; END
; song $2A channel 1
3D0E: 1F 3B        db   $1F,$3B             ; OCTAVE  59          ; pitch 1 = C5
3D10: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
3D12: DF A4        db   $DF,$A4             ; NOTE    D#5  1/4.     ; dotted
3D14: 81           db   $81                 ; NOTE    C5   1/8
3D15: A4           db   $A4                 ; NOTE    D#5  1/4
3D16: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D17: 81           db   $81                 ; NOTE    C5   1/8
3D18: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D19: 84           db   $84                 ; NOTE    D#5  1/8
3D1A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D1B: 89           db   $89                 ; NOTE    G#5  1/8
3D1C: DF 8B        db   $DF,$8B             ; NOTE    A#5  1/8.     ; dotted
3D1E: 6B           db   $6B                 ; NOTE    A#5  1/16
3D1F: DF AB        db   $DF,$AB             ; NOTE    A#5  1/4.     ; dotted
3D21: 8B           db   $8B                 ; NOTE    A#5  1/8
3D22: 63           db   $63                 ; NOTE    D5   1/16
3D23: 66           db   $66                 ; NOTE    F5   1/16
3D24: 6B           db   $6B                 ; NOTE    A#5  1/16
3D25: 6F           db   $6F                 ; NOTE    D6   1/16
3D26: F1           db   $F1                 ; NOTE    E6   1
3D27: 91           db   $91                 ; NOTE    E6   1/8
3D28: 80           db   $80                 ; REST    1/8
3D29: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3D2B: 02 03        db   $02,$03             ; VOICE   2, $03       ; instrument 2, gate 3/16
3D2D: 74           db   $74                 ; NOTE    G5   1/16
3D2E: 74           db   $74                 ; NOTE    G5   1/16
3D2F: 74           db   $74                 ; NOTE    G5   1/16
3D30: 74           db   $74                 ; NOTE    G5   1/16
3D31: DF 94        db   $DF,$94             ; NOTE    G5   1/8.     ; dotted
3D33: FF           db   $FF                 ; END
; song $2A channel 2
3D34: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3D36: 01 03        db   $01,$03             ; VOICE   1, $03       ; instrument 1, gate 3/16
3D38: DF AD        db   $DF,$AD             ; NOTE    C5   1/4.     ; dotted
3D3A: 89           db   $89                 ; NOTE    G#4  1/8
3D3B: AD           db   $AD                 ; NOTE    C5   1/4
3D3C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D3D: 89           db   $89                 ; NOTE    G#4  1/8
3D3E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D3F: 8D           db   $8D                 ; NOTE    C5   1/8
3D40: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D41: 90           db   $90                 ; NOTE    D#5  1/8
3D42: DF 92        db   $DF,$92             ; NOTE    F5   1/8.     ; dotted
3D44: 72           db   $72                 ; NOTE    F5   1/16
3D45: DF B2        db   $DF,$B2             ; NOTE    F5   1/4.     ; dotted
3D47: 92           db   $92                 ; NOTE    F5   1/8
3D48: 6B           db   $6B                 ; NOTE    A#4  1/16
3D49: 6F           db   $6F                 ; NOTE    D5   1/16
3D4A: 72           db   $72                 ; NOTE    F5   1/16
3D4B: 77           db   $77                 ; NOTE    A#5  1/16
3D4C: F9           db   $F9                 ; NOTE    C6   1
3D4D: 99           db   $99                 ; NOTE    C6   1/8
3D4E: 80           db   $80                 ; REST    1/8
3D4F: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3D51: 02 03        db   $02,$03             ; VOICE   2, $03       ; instrument 2, gate 3/16
3D53: 7D           db   $7D                 ; NOTE    E5   1/16
3D54: 7D           db   $7D                 ; NOTE    E5   1/16
3D55: 7D           db   $7D                 ; NOTE    E5   1/16
3D56: 7D           db   $7D                 ; NOTE    E5   1/16
3D57: DF 9D        db   $DF,$9D             ; NOTE    E5   1/8.     ; dotted
3D59: FF           db   $FF                 ; END
; song $2A channel 3
3D5A: 1F 3B        db   $1F,$3B             ; OCTAVE  59          ; pitch 1 = C5
3D5C: 09 03        db   $09,$03             ; VOICE   9, $03       ; instrument 9, gate 3/16
3D5E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D5F: 75           db   $75                 ; NOTE    G#6  1/16
3D60: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D61: 70           db   $70                 ; NOTE    D#6  1/16
3D62: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D63: 6D           db   $6D                 ; NOTE    C6   1/16
3D64: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D65: 70           db   $70                 ; NOTE    D#6  1/16
3D66: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D67: 6D           db   $6D                 ; NOTE    C6   1/16
3D68: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D69: 69           db   $69                 ; NOTE    G#5  1/16
3D6A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D6B: 6D           db   $6D                 ; NOTE    C6   1/16
3D6C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D6D: 69           db   $69                 ; NOTE    G#5  1/16
3D6E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D6F: 64           db   $64                 ; NOTE    D#5  1/16
3D70: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D71: 69           db   $69                 ; NOTE    G#5  1/16
3D72: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D73: 64           db   $64                 ; NOTE    D#5  1/16
3D74: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D75: 61           db   $61                 ; NOTE    C5   1/16
3D76: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3D78: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D79: 70           db   $70                 ; NOTE    D#5  1/16
3D7A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D7B: 6D           db   $6D                 ; NOTE    C5   1/16
3D7C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D7D: 69           db   $69                 ; NOTE    G#4  1/16
3D7E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D7F: 64           db   $64                 ; NOTE    D#4  1/16
3D80: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D81: 69           db   $69                 ; NOTE    G#4  1/16
3D82: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D83: 6D           db   $6D                 ; NOTE    C5   1/16
3D84: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D85: 70           db   $70                 ; NOTE    D#5  1/16
3D86: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D87: 75           db   $75                 ; NOTE    G#5  1/16
3D88: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D89: 79           db   $79                 ; NOTE    C6   1/16
3D8A: 1F 3B        db   $1F,$3B             ; OCTAVE  59          ; pitch 1 = C5
3D8C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D8D: 70           db   $70                 ; NOTE    D#6  1/16
3D8E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D8F: 75           db   $75                 ; NOTE    G#6  1/16
3D90: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D91: 70           db   $70                 ; NOTE    D#6  1/16
3D92: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D93: 77           db   $77                 ; NOTE    A#6  1/16
3D94: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D95: 72           db   $72                 ; NOTE    F6   1/16
3D96: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D97: 6F           db   $6F                 ; NOTE    D6   1/16
3D98: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D99: 72           db   $72                 ; NOTE    F6   1/16
3D9A: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D9B: 6F           db   $6F                 ; NOTE    D6   1/16
3D9C: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D9D: 6B           db   $6B                 ; NOTE    A#5  1/16
3D9E: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3D9F: 6F           db   $6F                 ; NOTE    D6   1/16
3DA0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DA1: 6B           db   $6B                 ; NOTE    A#5  1/16
3DA2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DA3: 66           db   $66                 ; NOTE    F5   1/16
3DA4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DA5: 6B           db   $6B                 ; NOTE    A#5  1/16
3DA6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DA7: 66           db   $66                 ; NOTE    F5   1/16
3DA8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DA9: 63           db   $63                 ; NOTE    D5   1/16
3DAA: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3DAC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DAD: 72           db   $72                 ; NOTE    F5   1/16
3DAE: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DAF: 6F           db   $6F                 ; NOTE    D5   1/16
3DB0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DB1: 6B           db   $6B                 ; NOTE    A#4  1/16
3DB2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DB3: 6F           db   $6F                 ; NOTE    D5   1/16
3DB4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DB5: 6B           db   $6B                 ; NOTE    A#4  1/16
3DB6: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DB7: 6F           db   $6F                 ; NOTE    D5   1/16
3DB8: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DB9: 72           db   $72                 ; NOTE    F5   1/16
3DBA: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DBB: 77           db   $77                 ; NOTE    A#5  1/16
3DBC: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DBD: 7B           db   $7B                 ; NOTE    D6   1/16
3DBE: 1F 3B        db   $1F,$3B             ; OCTAVE  59          ; pitch 1 = C5
3DC0: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DC1: 72           db   $72                 ; NOTE    F6   1/16
3DC2: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DC3: 77           db   $77                 ; NOTE    A#6  1/16
3DC4: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DC5: 72           db   $72                 ; NOTE    F6   1/16
3DC6: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3DC8: 9F           db   $9F                 ; LOOP_START
3DC9: 54           db   $54                 ; NOTE    G5   1/32
3DCA: 56           db   $56                 ; NOTE    A5   1/32
3DCB: BF 0F        db   $BF,$0F             ; LOOP    15           ; play section 15 times
3DCD: 94           db   $94                 ; NOTE    G5   1/8
3DCE: 80           db   $80                 ; REST    1/8
3DCF: 02 03        db   $02,$03             ; VOICE   2, $03       ; instrument 2, gate 3/16
3DD1: 6D           db   $6D                 ; NOTE    C5   1/16
3DD2: 6D           db   $6D                 ; NOTE    C5   1/16
3DD3: 6D           db   $6D                 ; NOTE    C5   1/16
3DD4: 6D           db   $6D                 ; NOTE    C5   1/16
3DD5: DF 8D        db   $DF,$8D             ; NOTE    C5   1/8.     ; dotted
3DD7: FF           db   $FF                 ; END
; song $2A channel 4
3DD8: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3DDA: 95           db   $95                 ; NOTE    G#5  1/8
3DDB: 94           db   $94                 ; NOTE    G5   1/8
3DDC: 92           db   $92                 ; NOTE    F5   1/8
3DDD: 90           db   $90                 ; NOTE    D#5  1/8
3DDE: 8F           db   $8F                 ; NOTE    D5   1/8
3DDF: 92           db   $92                 ; NOTE    F5   1/8
3DE0: 90           db   $90                 ; NOTE    D#5  1/8
3DE1: 95           db   $95                 ; NOTE    G#5  1/8
3DE2: 97           db   $97                 ; NOTE    A#5  1/8
3DE3: 92           db   $92                 ; NOTE    F5   1/8
3DE4: 8F           db   $8F                 ; NOTE    D5   1/8
3DE5: 92           db   $92                 ; NOTE    F5   1/8
3DE6: 8B           db   $8B                 ; NOTE    A#4  1/8
3DE7: 6F           db   $6F                 ; NOTE    D5   1/16
3DE8: 72           db   $72                 ; NOTE    F5   1/16
3DE9: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DEA: 97           db   $97                 ; NOTE    A#5  1/8
3DEB: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DEC: 97           db   $97                 ; NOTE    A#5  1/8
3DED: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3DEE: 97           db   $97                 ; NOTE    A#5  1/8
3DEF: 99           db   $99                 ; NOTE    C6   1/8
3DF0: 94           db   $94                 ; NOTE    G5   1/8
3DF1: 8D           db   $8D                 ; NOTE    C5   1/8
3DF2: 94           db   $94                 ; NOTE    G5   1/8
3DF3: 8D           db   $8D                 ; NOTE    C5   1/8
3DF4: 88           db   $88                 ; NOTE    G4   1/8
3DF5: 81           db   $81                 ; NOTE    C4   1/8
3DF6: 88           db   $88                 ; NOTE    G4   1/8
3DF7: 81           db   $81                 ; NOTE    C4   1/8
3DF8: 80           db   $80                 ; REST    1/8
3DF9: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3DFB: 61           db   $61                 ; NOTE    C3   1/16
3DFC: 61           db   $61                 ; NOTE    C3   1/16
3DFD: 61           db   $61                 ; NOTE    C3   1/16
3DFE: 61           db   $61                 ; NOTE    C3   1/16
3DFF: DF 81        db   $DF,$81             ; NOTE    C3   1/8.     ; dotted
3E01: FF           db   $FF                 ; END
; song $2A channel 5
3E02: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3E04: 95           db   $95                 ; NOTE    G#4  1/8
3E05: 94           db   $94                 ; NOTE    G4   1/8
3E06: 92           db   $92                 ; NOTE    F4   1/8
3E07: 90           db   $90                 ; NOTE    D#4  1/8
3E08: 8F           db   $8F                 ; NOTE    D4   1/8
3E09: 92           db   $92                 ; NOTE    F4   1/8
3E0A: 90           db   $90                 ; NOTE    D#4  1/8
3E0B: 95           db   $95                 ; NOTE    G#4  1/8
3E0C: 97           db   $97                 ; NOTE    A#4  1/8
3E0D: 92           db   $92                 ; NOTE    F4   1/8
3E0E: 8F           db   $8F                 ; NOTE    D4   1/8
3E0F: 92           db   $92                 ; NOTE    F4   1/8
3E10: 8B           db   $8B                 ; NOTE    A#3  1/8
3E11: 6F           db   $6F                 ; NOTE    D4   1/16
3E12: 72           db   $72                 ; NOTE    F4   1/16
3E13: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3E14: 97           db   $97                 ; NOTE    A#4  1/8
3E15: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3E16: 97           db   $97                 ; NOTE    A#4  1/8
3E17: 30           db   $30                 ; TRIPLET         ; next note lasts 2/3
3E18: 97           db   $97                 ; NOTE    A#4  1/8
3E19: 99           db   $99                 ; NOTE    C5   1/8
3E1A: 94           db   $94                 ; NOTE    G4   1/8
3E1B: 8D           db   $8D                 ; NOTE    C4   1/8
3E1C: 94           db   $94                 ; NOTE    G4   1/8
3E1D: 8D           db   $8D                 ; NOTE    C4   1/8
3E1E: 88           db   $88                 ; NOTE    G3   1/8
3E1F: 81           db   $81                 ; NOTE    C3   1/8
3E20: 88           db   $88                 ; NOTE    G3   1/8
3E21: 81           db   $81                 ; NOTE    C3   1/8
3E22: 80           db   $80                 ; REST    1/8
3E23: 1F 17        db   $1F,$17             ; OCTAVE  23          ; pitch 1 = C2
3E25: 61           db   $61                 ; NOTE    C2   1/16
3E26: 61           db   $61                 ; NOTE    C2   1/16
3E27: 61           db   $61                 ; NOTE    C2   1/16
3E28: 61           db   $61                 ; NOTE    C2   1/16
3E29: DF 81        db   $DF,$81             ; NOTE    C2   1/8.     ; dotted
3E2B: FF           db   $FF                 ; END

;--------------------------------------------------------------------------------
; SONG $2B SFX_KILLED: player killed (layer 3: in-game theme resumes after)
;--------------------------------------------------------------------------------
SONG2B_KILLED:
3E2C: CD 09 02     call CLEAR_MUSIC_LAYER3
3E2F: 21 35 3E     ld   hl,L3E35
3E32: C3 24 02     jp   START_SONG
L3E35:
3E35: 03           db   $03                 ; tempo 3
3E36: 4E 3E 0F 06  db   $4E,$3E,$0F,$06     ; channel 0 (chip 1): data L3E4E, voice 15, gate 6/16
3E3A: 60 3E 0F 06  db   $60,$3E,$0F,$06     ; channel 1 (chip 1): data L3E60, voice 15, gate 6/16
3E3E: 6F 3E 0F 06  db   $6F,$3E,$0F,$06     ; channel 2 (chip 1): data L3E6F, voice 15, gate 6/16
3E42: 7C 3E 0F 06  db   $7C,$3E,$0F,$06     ; channel 3 (chip 2): data L3E7C, voice 15, gate 6/16
3E46: 8F 3E 0F 06  db   $8F,$3E,$0F,$06     ; channel 4 (chip 2): data L3E8F, voice 15, gate 6/16
3E4A: 9F 3E 0F 06  db   $9F,$3E,$0F,$06     ; channel 5 (chip 2): data L3E9F, voice 15, gate 6/16
; song $2B channel 0
3E4E: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3E50: 99           db   $99                 ; NOTE    C6   1/8
3E51: 96           db   $96                 ; NOTE    A5   1/8
3E52: 93           db   $93                 ; NOTE    F#5  1/8
3E53: 90           db   $90                 ; NOTE    D#5  1/8
3E54: 8D           db   $8D                 ; NOTE    C5   1/8
3E55: 8A           db   $8A                 ; NOTE    A4   1/8
3E56: 87           db   $87                 ; NOTE    F#4  1/8
3E57: 84           db   $84                 ; NOTE    D#4  1/8
3E58: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3E5A: 8D           db   $8D                 ; NOTE    C4   1/8
3E5B: 8A           db   $8A                 ; NOTE    A3   1/8
3E5C: 87           db   $87                 ; NOTE    F#3  1/8
3E5D: 84           db   $84                 ; NOTE    D#3  1/8
3E5E: E1           db   $E1                 ; NOTE    C3   1
3E5F: FF           db   $FF                 ; END
; song $2B channel 1
3E60: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3E62: 80           db   $80                 ; REST    1/8
3E63: 93           db   $93                 ; NOTE    F#5  1/8
3E64: 90           db   $90                 ; NOTE    D#5  1/8
3E65: 8D           db   $8D                 ; NOTE    C5   1/8
3E66: 8A           db   $8A                 ; NOTE    A4   1/8
3E67: 87           db   $87                 ; NOTE    F#4  1/8
3E68: 84           db   $84                 ; NOTE    D#4  1/8
3E69: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3E6B: 8D           db   $8D                 ; NOTE    C4   1/8
3E6C: 8A           db   $8A                 ; NOTE    A3   1/8
3E6D: E7           db   $E7                 ; NOTE    F#3  1
3E6E: FF           db   $FF                 ; END
; song $2B channel 2
3E6F: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3E71: A0           db   $A0                 ; REST    1/4
3E72: 99           db   $99                 ; NOTE    C6   1/8
3E73: 96           db   $96                 ; NOTE    A5   1/8
3E74: 93           db   $93                 ; NOTE    F#5  1/8
3E75: 90           db   $90                 ; NOTE    D#5  1/8
3E76: 8D           db   $8D                 ; NOTE    C5   1/8
3E77: 8A           db   $8A                 ; NOTE    A4   1/8
3E78: 87           db   $87                 ; NOTE    F#4  1/8
3E79: 84           db   $84                 ; NOTE    D#4  1/8
3E7A: E1           db   $E1                 ; NOTE    C4   1
3E7B: FF           db   $FF                 ; END
; song $2B channel 3
3E7C: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3E7E: 40           db   $40                 ; REST    1/32
3E7F: 99           db   $99                 ; NOTE    C6   1/8
3E80: 96           db   $96                 ; NOTE    A5   1/8
3E81: 93           db   $93                 ; NOTE    F#5  1/8
3E82: 90           db   $90                 ; NOTE    D#5  1/8
3E83: 8D           db   $8D                 ; NOTE    C5   1/8
3E84: 8A           db   $8A                 ; NOTE    A4   1/8
3E85: 87           db   $87                 ; NOTE    F#4  1/8
3E86: 84           db   $84                 ; NOTE    D#4  1/8
3E87: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3E89: 8D           db   $8D                 ; NOTE    C4   1/8
3E8A: 8A           db   $8A                 ; NOTE    A3   1/8
3E8B: 87           db   $87                 ; NOTE    F#3  1/8
3E8C: 84           db   $84                 ; NOTE    D#3  1/8
3E8D: E1           db   $E1                 ; NOTE    C3   1
3E8E: FF           db   $FF                 ; END
; song $2B channel 4
3E8F: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3E91: 40           db   $40                 ; REST    1/32
3E92: 80           db   $80                 ; REST    1/8
3E93: 93           db   $93                 ; NOTE    F#5  1/8
3E94: 90           db   $90                 ; NOTE    D#5  1/8
3E95: 8D           db   $8D                 ; NOTE    C5   1/8
3E96: 8A           db   $8A                 ; NOTE    A4   1/8
3E97: 87           db   $87                 ; NOTE    F#4  1/8
3E98: 84           db   $84                 ; NOTE    D#4  1/8
3E99: 1F 23        db   $1F,$23             ; OCTAVE  35          ; pitch 1 = C3
3E9B: 8D           db   $8D                 ; NOTE    C4   1/8
3E9C: 8A           db   $8A                 ; NOTE    A3   1/8
3E9D: E7           db   $E7                 ; NOTE    F#3  1
3E9E: FF           db   $FF                 ; END
; song $2B channel 5
3E9F: 1F 2F        db   $1F,$2F             ; OCTAVE  47          ; pitch 1 = C4
3EA1: 40           db   $40                 ; REST    1/32
3EA2: A0           db   $A0                 ; REST    1/4
3EA3: 99           db   $99                 ; NOTE    C6   1/8
3EA4: 96           db   $96                 ; NOTE    A5   1/8
3EA5: 93           db   $93                 ; NOTE    F#5  1/8
3EA6: 90           db   $90                 ; NOTE    D#5  1/8
3EA7: 8D           db   $8D                 ; NOTE    C5   1/8
3EA8: 8A           db   $8A                 ; NOTE    A4   1/8
3EA9: 87           db   $87                 ; NOTE    F#4  1/8
3EAA: 84           db   $84                 ; NOTE    D#4  1/8
3EAB: E1           db   $E1                 ; NOTE    C4   1
3EAC: FF           db   $FF                 ; END

; $3EAD-$3FFF: unused ROM ($FF)
3EAD: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3EBD: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3ECD: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3EDD: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3EED: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3EFD: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F0D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F1D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F2D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F3D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F4D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F5D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F6D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F7D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F8D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3F9D: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3FAD: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3FBD: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3FCD: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3FDD: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3FED: FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF FF db   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
3FFD: FF FF FF     db   $FF,$FF,$FF

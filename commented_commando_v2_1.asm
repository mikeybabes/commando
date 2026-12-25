; COMMANDO / World main CPU   |   v2.1 annotated reading edition   |   25 December 2026
; Based on the Tunstall / Archer v2.0 listing below. Historical introduction retained.
; Read as an address listing. It contains hardware notes and is not assembler input.
; Code columns show opcode fetches with ordinary operand bytes. $0000 is the plain first opcode.
; Data reads use the unmodified bytes in cm04.9m ($0000) and cm03.8m ($8000).
; Example $0000 = 3E 04. Applying opcode wiring to the immediate too would print 3E 40.
; Rebuilt rows have explicit addresses. DW stores the low byte first. Unmarked numbers in prose are decimal.
;
; Start here
; $08FC restart points    $09B5 clear pictures    $0BDD actor pointers  $0E95 text
; $150E infantry jump     $16C6 walking poses     $17B6 death flags     $1CC1 escape
; $4000 scenery           $4134/$4374 maps        $45C4 blocks          $6064/$6464 collision
; $6E12 speed curves      $71AE map events        $8047 bonus display   $8832 window fires
; $892B Joe seed          $8A08/$8A25/$8A7B deaths    $8D02 Joe poses   $9411 gun gate
; $94FA route admission   $9776 group admission   $9FD7 area loader     $A04B/$A18B settings
; $A2CB rotor wash        $ADE8 jump out          $AFB1 routes          $B7C8 group pointers
;
; Revised notes supersede early guesses. Hidden map edges are cropped.
; Spawn triggers have their own streams. The palette uses weighted PROM levels.
; Optional sprite priority and gunner smoothing in the Python version are presentation choices.
;

;
; Commando (C) 1985 CAPCOM.
;
; ORIGINAL Reverse engineering work by Scott Tunstall, Paisley, Scotland.
; Tools used: MAME debugger & Visual Studio Code text editor.
; Date: 23 Feb 2020. Keep checking for updates.
; Please send any questions, corrections and updates to scott.tunstall@ntlworld.com
;
; Be sure to check out my reverse engineering work for Robotron 2084, Galaxian and Scramble too,
; at http://seanriddle.com/robomame.asm, http://seanriddle.com/galaxian.asm and http://seanriddle.com/scramble.asm respectively.


; v2.0 Updated: 4th July 2024. by Michael J Archer
; Mame Debugger was mostly used, a zillion utilities to extract all data were all done in Python
; Kudos to ChatGPT used to make almost all the python code tools needed, it even understands Mame stuff pretty cool!
; A future for someone else to make a version which can be assembled.
; However, there is so many tables inside, and tables of tables, it's almost at a point where it's not worth doing.
; If you have any questions, you can email me mikeybabes@gmail.com
; And I don't know Z80 but I was close to writing a version of Commando on 8-bit systems, but someone ended up buying the license, and so was scrapped
; I always felt this was a cool playable intense game, maybe not a classic like Defender, but interesting to see how much hardware
; was in use during the early days, and if I'm honest how quite odd a lot of the logic and coding seems to be here.
; I can only assume several people were doing different parts, as it's quite jumpy in many places.
; Normally you would try keep things neat like tables in one place. You'll find if you tried to move stuff about it might break.
; Several key tables are in specific locations like $4000. Some unused locations referenced but unable to clarify the use.
; I created the tables inside via python scripts, and also references the original binary rom image (decoded)
; There are several PSD images I've created, which I produced again in Python. These are all the maps in the game.
; Additionally, I use photoshop layers to show the background character map including the unseen left-right sides, which look like it's broken.
; But these parts are trigger points for the enemies to spawn in the game. I did also find the image in Mame of the bridge seem to have incorrect RGBs
; I was unable to re-create the RGB colours Mame gives the game, as it should be a standard 444 RGB palette from the ROMS
; But Mame generates what looks like some random shit in some of the bits, which when you look at the same, the bridge part does not match up with the background
; So, I have a giant photoshop file, which shows all levels/Areas, and has the tree/rock layer, and the picks as a layer with bridges.
; I didn't see point show the map where the enemies come from, as this doesn't offer much to someone.
;
; With so many hardware sprites (luxury in the day) they should used a better y sort allocation system, and put the sprites in a Y soft priority
; There are bags of RAM so plenty of space to do this with no complex coding would be needed.
; The sprite handler for the enemies is over complex, I have a feeling this was written for other titles, and just adapted for this title.
; The game status is also a bit of a weird way to handle events and triggers, but then if someone is taught a method, they tend to keep too it.
; Just working out how to the games flows is a nightmare, the game status stuff is really strange, no idea who would come up with such a strange method. But I guess it works.
; It's a bit strange they have a character plot for background, they could of equally been used for the trees and rocks sprites to be triggered with this data
; Plenty of unused tile slots could of used extra bits for events.
; The memory pointers are a bit weird, but maybe because they were using in a ROM, but I'm use to doing ROM coding so it's no big deal.

; The sound function is a strange system, I didn't even look at the sound code, as this is not my area I know much about.
; I used the demo mode to work out what most sounds were, and where inside the code. (if I bothered to comment them all)
; There is a lot from the original disassembly, so I have left most of it about, but I tried to rename some things because this is a better way of showing inside the code
; I didn't bother into some bits as it's already a lot of effort to work out this lot, and I want to look at other titles which are also close to my heart.


COORDINATES
===========

X,Y refer to the X and Y axis in a 2D coordinate system, where X is horizontal and Y is vertical.

*/

Memory map taken from https://github.com/mamedev/mame/blob/master/src/mame/drivers/commando.cpp

MAIN CPU
0000-bfff ROM
d000-d3ff Video RAM
d400-d7ff Color RAM
d800-dbff background video RAM
dc00-dfff background color RAM
e000-ffff RAM
fe00-ff7f Sprites
read:
c000      IN0
c001      IN1
c002      IN2
c003      DSW1
c004      DSW2
write:

c808-c809 background scroll x position
c80a-c80b background scroll y position

SOUND CPU
0000-3fff ROM
4000-47ff RAM
write:
8000      YM2203 #1 control
8001      YM2203 #1 write
8002      YM2203 #2 control
8003      YM2203 #2 write


CHARACTER_RAM	EQU	$D000
CHARACHER_COL	EQU	$D400
VIDEO_RAM		EQU	$D800
VIDEO_COLOUR	EQU	$DC00
HARDWARE_SPRITES	EQU $FE00				; Sprite base

; Port bits taken from https://github.com/RetroPie/mame4all-pi/blob/master/src/drivers/commando.cpp

PORT_START	/* IN0 */
PORT_BIT( 0x01, IP_ACTIVE_LOW, IPT_START1 )
PORT_BIT( 0x02, IP_ACTIVE_LOW, IPT_START2 )
PORT_BIT( 0x04, IP_ACTIVE_LOW, IPT_UNUSED )
PORT_BIT( 0x08, IP_ACTIVE_LOW, IPT_UNUSED )
PORT_BIT( 0x10, IP_ACTIVE_LOW, IPT_UNKNOWN )
PORT_BIT( 0x20, IP_ACTIVE_LOW, IPT_UNKNOWN )
PORT_BIT( 0x40, IP_ACTIVE_LOW, IPT_COIN1 )
PORT_BIT( 0x80, IP_ACTIVE_LOW, IPT_COIN2 )

PORT_START	/* IN1 */
PORT_BIT( 0x01, IP_ACTIVE_LOW, IPT_JOYSTICK_RIGHT | IPF_8WAY )
PORT_BIT( 0x02, IP_ACTIVE_LOW, IPT_JOYSTICK_LEFT | IPF_8WAY )
PORT_BIT( 0x04, IP_ACTIVE_LOW, IPT_JOYSTICK_DOWN | IPF_8WAY )
PORT_BIT( 0x08, IP_ACTIVE_LOW, IPT_JOYSTICK_UP | IPF_8WAY )
PORT_BIT( 0x10, IP_ACTIVE_LOW, IPT_BUTTON1 )
PORT_BIT( 0x20, IP_ACTIVE_LOW, IPT_BUTTON2 )
PORT_BIT( 0x40, IP_ACTIVE_LOW, IPT_UNUSED )
PORT_BIT( 0x80, IP_ACTIVE_LOW, IPT_UNUSED )

PORT_START	/* IN2 */
PORT_BIT( 0x01, IP_ACTIVE_LOW, IPT_JOYSTICK_RIGHT | IPF_8WAY | IPF_COCKTAIL )
PORT_BIT( 0x02, IP_ACTIVE_LOW, IPT_JOYSTICK_LEFT | IPF_8WAY | IPF_COCKTAIL )
PORT_BIT( 0x04, IP_ACTIVE_LOW, IPT_JOYSTICK_DOWN | IPF_8WAY | IPF_COCKTAIL )
PORT_BIT( 0x08, IP_ACTIVE_LOW, IPT_JOYSTICK_UP | IPF_8WAY | IPF_COCKTAIL )
PORT_BIT( 0x10, IP_ACTIVE_LOW, IPT_BUTTON1 | IPF_COCKTAIL )
PORT_BIT( 0x20, IP_ACTIVE_LOW, IPT_BUTTON2 | IPF_COCKTAIL )
PORT_BIT( 0x40, IP_ACTIVE_LOW, IPT_UNUSED )
PORT_BIT( 0x80, IP_ACTIVE_LOW, IPT_UNUSED )


; And these mappings are taken from https://github.com/mamedev/mame/blob/master/src/mame/drivers/commando.cpp

PORT_START("DSW1")
PORT_DIPNAME( 0x03, 0x03, "Starting Area" ) PORT_DIPLOCATION("SW1:8,7")
PORT_DIPSETTING(    0x03, "0 (Forest 1)" )
PORT_DIPSETTING(    0x01, "2 (Desert 1)" )
PORT_DIPSETTING(    0x02, "4 (Forest 2)" )
PORT_DIPSETTING(    0x00, "6 (Desert 2)" )
PORT_DIPNAME( 0x0c, 0x0c, DEF_STR( Lives ) ) PORT_DIPLOCATION("SW1:6,5")
PORT_DIPSETTING(    0x04, "2" )
PORT_DIPSETTING(    0x0c, "3" )
PORT_DIPSETTING(    0x08, "4" )
PORT_DIPSETTING(    0x00, "5" )
PORT_DIPNAME( 0x30, 0x30, DEF_STR( Coin_B ) ) PORT_DIPLOCATION("SW1:4,3")
PORT_DIPSETTING(    0x00, DEF_STR( 4C_1C ) )
PORT_DIPSETTING(    0x20, DEF_STR( 3C_1C ) )
PORT_DIPSETTING(    0x10, DEF_STR( 2C_1C ) )
PORT_DIPSETTING(    0x30, DEF_STR( 1C_1C ) )
PORT_DIPNAME( 0xc0, 0xc0, DEF_STR( Coin_A ) ) PORT_DIPLOCATION("SW1:1,2")
PORT_DIPSETTING(    0x00, DEF_STR( 2C_1C ) )
PORT_DIPSETTING(    0xc0, DEF_STR( 1C_1C ) )
PORT_DIPSETTING(    0x40, DEF_STR( 1C_2C ) )
PORT_DIPSETTING(    0x80, DEF_STR( 1C_3C ) )

PORT_START("DSW2")
PORT_DIPNAME( 0x07, 0x07, DEF_STR( Bonus_Life ) ) PORT_DIPLOCATION("SW2:8,7,6")
PORT_DIPSETTING(    0x07, "10K 50K+" )
PORT_DIPSETTING(    0x03, "10K 60K+" )
PORT_DIPSETTING(    0x05, "20K 60K+" )
PORT_DIPSETTING(    0x01, "20K 70K+" )
PORT_DIPSETTING(    0x06, "30K 70K+" )
PORT_DIPSETTING(    0x02, "30K 80K+" )
PORT_DIPSETTING(    0x04, "40K 100K+" )
PORT_DIPSETTING(    0x00, DEF_STR( None ) )
PORT_DIPNAME( 0x08, 0x08, DEF_STR( Demo_Sounds ) ) PORT_DIPLOCATION("SW2:5")
PORT_DIPSETTING(    0x00, DEF_STR( Off ) )
PORT_DIPSETTING(    0x08, DEF_STR( On ) )
PORT_DIPNAME( 0x10, 0x10, DEF_STR( Difficulty ) ) PORT_DIPLOCATION("SW2:4")
PORT_DIPSETTING(    0x10, DEF_STR( Normal ) )
PORT_DIPSETTING(    0x00, DEF_STR( Difficult ) )
PORT_DIPNAME( 0x20, 0x00, DEF_STR( Flip_Screen ) ) PORT_DIPLOCATION("SW2:3")
PORT_DIPSETTING(    0x00, DEF_STR( Off ) )
PORT_DIPSETTING(    0x20, DEF_STR( On ) )
PORT_DIPNAME( 0xc0, 0x00, DEF_STR( Cabinet ) ) PORT_DIPLOCATION("SW2:2,1")
PORT_DIPSETTING(    0x00, DEF_STR( Upright ) )
PORT_DIPSETTING(    0x40, "Upright Two Players" )
PORT_DIPSETTING(    0xc0, DEF_STR( Cocktail ) )

DSW1			EQU	$C003
DSW2			EQU	$C004
GROUP_INDEX             EQU	$E0BA
GROUP_REMAINING         EQU	$E0BB
SAFE_DISTANCE           EQU	$E0F1
STAND_RELOAD            EQU	$E0F7
SHOT_SPEED_INDEX        EQU	$E0F9
ENTRY_MODE              EQU	$E0FA
SPECIAL_PENDING         EQU	$E0FC
COIN_B_ACCUM            EQU	$E032
ROM_HI_SCORE_TABLE	EQU	$018F
VULGUS_HI_SCORE		EQU	ROM_HI_SCORE_TABLE
SON_SON_HI_SCORE	EQU	$019C
HIGEMARU_HI_SCORE	EQU	$01A9
CAPCOM_HI_SCORE		EQU	$01B6
EXED_EXES_HI_SCORE	EQU	$01C3
COMANDO_HI_SCORE	EQU	$01D0
EMPTY_HI_SCORE		EQU	$01DD

X-SCROLL		EQU	$C808	; $C809	Background scroll x position
X-SCROLL-HI		EQU	$C809
Y-SCROLL		EQU	$C80A	; $C80B Background scroll y position
Y-SCROLL-HI		EQU	$C80B	; High y position y scroll (technically X) is 0-1ff wraps around the memory map

GAME_STATUS1		EQU	$E000	; What the game is actually doing is set with two status values
GAME_STATUS2		EQU	$E001	;	STATUS1	STATUS2
					;	00	00	Intro Copyright Notice Text displaying
					;	00	01	Controller and DIP screen with sound test
					;	01	01	Player sprite intro with Insert Coin
					;	01	02	Commando Graphic
					;	01	03	High Score Table display
					;	02	01	Credits ready to play game
					;	03	03	Intro Helicopter main game display
					;	03	04	Now playing the game
					;	03	06	Level complete having a smoke etc
					;	03	09	Enter initials into high-score table
					;	03	0A	Show your high score entry like a champion!
FRAME_SYNC		EQU	$E002	; This is just a counter which ticks over every frame sync, used for animations and timing
START_BUTTONS		EQU	$E003	; Bits %1 Player1,%10 Player2,%1000000 Coin1,%10000000 Coin2
CONTROLLER_1		EQU	$E004	; Bits %1 Right, %10 Left, %100(4) Down, %1000 Up , Bits %10000 Fire1, %100000 Fire2
CONTROLLER_2		EQU	$E005	; Bits %1 Right, %10 Left, %100(4) Down, %1000 Up , Bits %10000 Fire1, %100000 Fire2

PORT_STATE_C000_IN0	EQU	START_BUTTONS ; PORT_STATE_C001_IN1 holds the state of IN1 after a bit flip (2's complement) - see $0328
PORT_STATE_DSW1		EQU	$E006
PORT_STATE_DSW2		EQU	$E007
					; Represents  joystick 1 and 2 (if it's a dual cabinet)
					; When you press the values count, and get quickly to $ff if held down
					; $E008 and $E010 MOVE RIGHT $FF when HELD DOWN LEFT
					; $E009 $E011 $FF MOVE LEFT
					; JOYSTICK1_LEFT $E012 MOVE DOWN $FF
					; JOYSTICK1_UP $E013 MOVE UP $FF
					; JOYSTICK1_FIRE1 $E014 $FF IF HOLD DOWN FIRE1
					; JOYSTICK1_FIRE2 $E015 $FF IF HOLD DOWN FIRE2

JOYSTICK1_RIGHT		EQU	$E008	; Joystick 1 Right with accumulator
JOYSTICK1_LEFT		EQU	$E009	; Joystick 1 left with accumulator
JOYSTICK1_DOWN		EQU	$E00A	; Joystick 1 Down with accumulator
JOYSTICK1_UP		EQU	$E00B	; Joystick 1 Up with accumulator
JOYSTICK1_FIRE1		EQU	$E00C	; Joystick 1 Fire 1 (gun) with accumulator
JOYSTICK1_FIRE2		EQU	$E00D	; Joystick 1 Fire 2 (grenade) with accumulator

JOYSTICK2_RIGHT		EQU	$E010	; Joystick 2 Right with accumulator
JOYSTICK2_LEFT		EQU	$E011	; Joystick 2 left with accumulator
JOYSTICK2_DOWN		EQU	$E012	; Joystick 2 Down with accumulator
JOYSTICK2_UP		EQU	$E013	; Joystick 2 Up with accumulator
JOYSTICK2_FIRE1		EQU	$E014	; Joystick 2 Fire 1 (gun) with accumulator
JOYSTICK2_FIRE2		EQU	$E015	; Joystick 2 Fire 2 (grenade) with accumulator

PLAYER_UP		EQU	$E019	; 0 if one player, otherwise just increased + 1 for each player turn
TWO_PLAYER_FLAG		EQU	$E01A	; 0 One player game or 1 if a 2player game
CREDITS_PER_COIN	EQU	$E020	; Coin A How many credits per coin
COINS_PER_CREDIT	EQU	$E022	; Coin A How many Coin(s) you need per game Credit(s)
COINS_PER_CREDIT_B	EQU	$E023	; Coin B How many Coin(s) you need per game Credit
CREDITS_PER_COIN_B	EQU	$E021	; Coin B How many credits for the Coins (only 1 ever)

NUM_LIVES		EQU	$E024	; dip Setting number of lives given 2 3 4 5
IS_CABINET_UPRIGHT	EQU	$E025   ; set to 1 if dip switches report an upright cabinet
DIFFICULTY_LEVEL        EQU	$E026 ; first bonus field (legacy name). Actual difficulty switch is IS_DIFFICULT
STARTING_AREA		EQU	$E027	; 0 - 3 area starts stage in game

IS_BONUS_BITS           EQU	$E028 ; repeat bonus field
IS_SINGLE_STICK_SETUP	EQU	$E029	; set to 2 if dip switches report upright cabinet with one stick (see $012D)
IS_DEMO_SOUNDS_ON	EQU	$E02A	; set to 16 if dip switches report demo sounds should be OFF (see $0133)
IS_DIFFICULT		EQU	$E02C	; set to 8 if Difficult difficulty in dip switches, 0 = Normal (see $0139)
NUM_CREDITS		EQU	$E030	; number of credits inserted
IS_SCREEN_YFLIPPED	EQU	$E039	; set to 1 if screen is flipped on vertical axis
SOUND_CODE		EQU	$E03A	; Audio hardware Sound Code, poked to hardware via the IRQ handler
START_BUTTON_MIRROR	EQU	$E03B	; Copy of the start button key press bits pl1 pl2 and also screen flip
TEST_MODE_SFX_NUMBER	EQU 	$E044	; During Test mode this is the sound code SFX, or Tune.
					; The sounds are injected into to circular buffer which wraps around, and it's processes like the display text system.

	; Sound Codes which I could work out, it's same value poked into the SOUND_CODE byte
	; $02
	; $03 short blip
	; $04 Fire Gun
	; $05 $06 grenade (like firework)
	; $07
	; $0F like helicopter landing
	; $10 long helicopter sound fly repeating
	; $11 distance helicopter flying off into distance
	; $12 another helicopter same level repeating
	; $14 kill enemy
	; $15 alarm siren repeating
	; $16
	; $18 Some kind of screaming sound
	; $1A Coin Inserted
	; $1B Extra Life
	; $20 Starting level jingle
	; $21 Carry on from starting level jungle. (repeats)
	; $22 Seems like intro jingle with odd bits
	; $23 Final part of each stage to kill all enemies at gates
	; $24 Completed Level
	; $25 Completed Area
	; $26 Area 4 ride in helicopter
	; $27 End of Lives
	; $28
	; $2A completed game I think
	; $2B just been killed end a life
	; $2C like 22 repeats


COUNTDOWN_TIMER		EQU	$E047	; A general purpose countdown number which is use to trigger events
					; Example the attract mode counts down on zero will change the display
					; to the next attract mode, high score or the player sprite and so on.
ENEMY_SPRITE_COUNT      EQU	$E055 ; admission census, includes contributions from selected objects

MAP_OFFSET              EQU	$E05B ; high scroll byte
MAP_OFFSET_H            EQU	$E05C ; low integer scroll byte (legacy name)
TREE_ROCK_TABLE		EQU	$E05E	; The table from $4000 inside ROM for the trees & rock sprites scroll up.
					; These are fixed positions and just give the dimension look when behind
					; I expect if the hardware had more than one plane this entire table could of been replaced

SCREEN_SCROLLING	EQU	$E062	; 0 means screen is stationary, 1 if the display is scrolling
					; this is used in many routines for moving addition y offsets for sprites etc.
DO_EXPLOSION		EQU	$E080	; When explosion is gone bang, starts from $10 and counts down
					; Only one of these is actually possible at once.
BG_EVENT_POINTER	EQU	$E08F	; This points to the table inside ROM for background control items
					; As screen scrolls items like pickups, and timed events are triggered once
					; The table is process along each scroll of y to match any upcoming events
SPAWN_POSITION		EQU	$E096	; This points to the table which spawns enemies as you move throught the play area
AREA_END		EQU	$E09F	; Player has reached the end of Area/Level when = 1. Stop scrolling etc.
ENDING_ENEMIES		EQU	$E0A0	; Spawn all these enemies until exhaused then Area is completed.
COMPLETED_AREA_TIMER	EQU	$E0A1	; Countdown timer for the Area complete intermission screen.
MESSAGE_VIDEO_RAM	EQU	$E0B1	; Message display Pointer screen character memory stored
MESSAGE_TODISPLAY	EQU	$E0B3	; Message pointer in ROM what to display on screen


MAX_BULLETS		EQU	$E0F0	; Maximum of bullets which can be active. Dynamic
BULLET_TIMER_RESET	EQU	$E0F2	; Countdown timers reset for a new bullet spawn
BULLET_TIMER		EQU	$E0F3	; Countdown timer when reaches 0 can spawn another bullet
MAX_ENEMY               EQU	$E0F4 ; comparison threshold, equality admitted
ENEMY_TIMER_RESET	EQU	$E0F5	; Countdown timer reset for new enemy spawn
ENEMY_TIMER		EQU	$E0F6	; Countdown timer for new enemy spawn

STANDING_TIMER		EQU	$E0F8	; Countdown when player stands still and doesn't scroll play area
					; When reaches 0 the system will auto-spawn more enemies from sides.
PLAYER_DATA		EQU	$E100	; FF for when player is on screen, 00 when not.

PLAYER_X		EQU	$E103	; Current player x position
PLAYER_Y		EQU	$E105	; Current player y position

GRENADE_LUNCHED		EQU	$E116	; Animation count of player befor grenade lunched

grenade_TABLE		EQU	$E140	; table+$14 0 not active, $ff is active and been thrown.

grenade_X_coordinate	EQU	$E143	; Screen X position
grenade_Y_coordinate	EQU	$E145	; Screen Y position

HELICOPTER_DATA		EQU	$E160	; Helicopter data table, it acts like normal object type but has just one table entry.

PLAYER_BULLETS		EQU	$E200	; Player has max of 6 Bullets on screen allocated is 32 bytes for each:
					; Byte 0 Value 0 for disabled, FF enabled or active, or a countdown until disabled
					; Byte 01 bullet direction. $00 Right $40 Up, $80 Left, $c0 Down
					; Now unusual directions have different values $20 Right Up,Left Up $60, Left down $A0, Right Down
					; There is an entire clock of directions for the bullets to travel, it's tricky to get the right value
					;
					; Byte 02 unknown always zer0
					; Byte 03 sprite X position on screen
					; Byte 04
					; Byte 05 Sprite Y coordinate on screen
					; Bytes 7,8,9,$a always appear at 0
					; Bytes $0b value to add to X coordinate for each update
					; Bytes $0d value to add to Y coordinate for each update
					; Byte $12 set to $13 is distance counter by default (assume you not enabled the cheats!)

					; Byte $14 01 means been fired, 02 is slot available to fire if $00 is 0
					; Byte $15 a count down for bullet exploding or until starts to fire
					; When it reaches 0 the Byte 0 is set to $3f then 07,6,5,4,3,2,1,0
					; Seems bullet activating is $15 = 2, $14 = 0
					; $15 counts to 0, then sets $14 = 2 then enables sprite at byte 0 to $ff

					; sprites moves along until explodes. setting status $14 = 2 then $15 countdown to = 6
					; countdown of $15 to 0, then sets $00 to $3f

					; Sequence is as follows
					; byte0,	byte14,		byte15
					; 0,		01 or 02	00	; Free bullet to fire
					; $ff,		00,		02	; Fired and counting down
					; $00,		00,		01	; counting down
					; $ff,		01,		00	; Fired and moving

					; $ff,		02,		06	; Bullet stopped and exploding
					; $ff,		02,		05	; Bullet counting down
					; $ff,		02,		04	; Bullet counting down
					; $ff,		02,		03	; Bullet counting down
					; $ff,		02,		02	; Bullet counting down
					; $ff,		02,		01	; Bullet counting down
					; $3f,		02,		00	; Bullet counting down
					; $07,		02,		00	; Bullet counting down
					; $06,		02,		00	; Bullet counting down
					; $05,		02,		00	; Bullet counting down
					; $04,		02,		00	; Bullet counting down
					; $03,		02,		00	; Bullet counting down
					; $02,		02,		00	; Bullet counting down
					; $01,		02,		00	; Bullet counting down
					; $00,		02,		00	; Bullet counting down

					; $35,7-1,1	02,		00	; exploding countdown

ENEMY_BULLETS		EQU	$E2C0	; The enemies have max of 8 Bullets on screen allocated is 32 bytes for each same as player data
					; Bullet data has a few data bytes / bullet
					; Byte 0 00 for disabled, FF enabled or active, other values are count down until disabled
					; Byte 1 bullet direction. $00 Right $40 Up, $80 Left, $c0 Down
					; Now unusual directions have different values $20 Right Up,Left Up $60, Left down $A0, Right Down
					; There is an entire clock of directions for the bullets to travel, it's tricky to get the right value
					; if you look close you can
					; Byte 2 unknown
					; Byte 3 sprite X position MSB
					; Byte 4 sprite X position fractional LSB
					; Byte 5 Sprite Y coordinate on screen MSB
					; Byte 6 Sprite Y position fractional LSB
					; Bytes $b,c value to add to X coordinate
					; So it's 34+bc in effect, but it's saved before updated to 34
					; Bytes $d,e value to add to Y coordinate
					; Again we have 56+de and again saved to

					; Byte $14 01 means moving, 02 is in explosion state
					; Byte $15 a count down for bullet exploding starts at 6 and goes to 0
					; When it reaches 0 the Byte 0 is set to $3f then 07,6,5,4,3,2,1,0

BACKGROUND_ITEMS	EQU	$E500	; Items which scroll down with game 32 bytes / item
					; This is pickups, and also enemies behind sandbags
					; And also enemies in water and trenches timed sprites like the guards captured your friend
					; The bridge elements are also here (I would of suspected with other items but whatever.
					; Doors for small bunkers also here
					; Vehicles up down bikes left and right
					; concrete huts you can bomb
ENEMY_SPRITES		EQU	$E600	; Start of enemy tableset each with 32 bytes / enemy

TREE_ROCK_SPRITES	EQU	$E800	; The items which scroll in background which are only trees and the rocks
					; Data is 16 bytes / sprite. not this will be one or more physical sprites
					; Byte 0 = 0 for no sprite, and $FF if active
					; Byte 3 = Screen X coordinate
					; Byte 5 = Screen Y coordinate
					; Byte 7 & 8 This is the physical sprite data value
					; 	looking at screen it's bottom left +1 right
					;	Then top left -8 and top right is +1
					; Byte 9&10 are type
					; 9,10 = 04,$18 is palm trees with 10
					;	 0c,$25 twin rocks

TABLE_STATUS		EQU	$00	; Most tables first byte represents either 0 or -1 for it's active status, also can be other value as about to be removed from slot.
TABLE_X_coord		EQU	$03	; All data tables share same offset positions
TABLE_X_low		EQU	$04	; fractional add for X for movements
TABLE_Y_coord		EQU	$05	; We create these variables to clearer elements in disassembly
TABLE_Y_low		EQU	$06
TABLE_new_X_high	EQU	$07	; When X is updated it uses a temp set of registers for new update to happen
TABLE_new_X_low		EQU	$08	; fractional add for X for movements new position
TABLE_new_Y_high	EQU	$09	; When X is updated it uses a temp set of registers for new update to happen
TABLE_new_Y_low		EQU	$0A	; fractional add for X for movements new position
TABLE_X_Add_low		EQU	$0B	; this is addition to the X coordinates it can be a fractional value with low byte being a division of a pixel
TABLE_X_Add_high	EQU	$0C	; The high whole pixel value addition or the msb of low byte addition if you like to call it that for the X
TABLE_Y_Add_low		EQU	$0D	; this is addition to the Y coordinates it can be a fractional value with low byte being a division of a pixel
TABLE_Y_Add_high	EQU	$0E	; The high whole pixel value addition or the msb of low byte addition if you like to call it that for the Y


ITEM_TYPE		EQU	$13	; This inside tables represent what type is
TABLE_COUNTDOWN		EQU	$15	; All tables use this as a generic countdown clock for events to trigger updates or animations
TABLE_SPRITE_QTY        EQU	$1A ; associated hardware sprite count


ACTION_NUMBER		EQU	$ED84


EVENT_BUFFER		EQU	$ED00	; Circular buffer for Events to handle, which are stacked up.
					; The buffer can have several entries which stack up, and each is activated
					; The buffer pointer is updated, until it find no more data $ff to indicate this

AUDIO_BUFFER		EQU	$ED40	; Seems a circular buffer area full of $ff but audio sounds get injected
					; And the buffer moves on one, but stays withing $ED40 - $ED5F
					; A large bunch of calls to the buffer fill with a sound effect.
					; One can only guess this is just a simple rotating list of sounds to blast off.

EVENT_HANDLER_NEXT	EQU	$ED80	; Next free slot inside the buffer
EVENT_NOW		EQU	$ED82	; Current Event location inside the buffer
AUDIO_POINTER_NEXT	EQU	$ED86	; Pointer to buffer for current
AUDIO_POINTER_NOW	EQU	$ED88	; Pointer to buffer for current

CURRENT_SCORE		EQU	$E0A6	; Pointer to the current player score, will change if P1 or P2
					; Score values increased reads from this pointer to change value
PLAYER_LIVES		EQU	$EDA0	; Current player lives

MAP_OFFSET_HIGH         EQU	$EDA2 ; legacy name for the little-endian shadow word. High byte at $EDA3
					; Stage 1 00 - 07
					; Stage 2 08 - 0F
					; Stage 3 10 - 16
					; Stage 4 18 - 18
					; Stage 4 19 - 1F After this stage is a fly in helicopter from 20 - 3f
					; Stage 5 48 - 4f
					; Stage 6 50 - 57
					; Stage 7 58 - 5f
					; Stage 8 60 - 6f
GAME_LEVEL		EQU	$EDA4	; Area level number 0 - 7 for basically all stages above (binary! 0 = 1 and 1=2 lol)

NUM_GRENADES		EQU	$EDA8
AREAS_COMPLETED 	EQU	$EDA9	; Numbers of areas/levels player has completed.


					; Player data is copied from here into the parameters as when players swap
					; this way the system is working on one set of values for positions lives etc.

PLAYER1_DATA		EQU	$EDC0	; First bytes is number of lives

PLAYER1_LIVES		EQU	$EDC0
PLAYER2_LIVES		EQU	$EDC1


PLAYER2_DATA		EQU	$EDE0


HI_SCORE_TABLE		EQU	$EE00
HI_SCORE_1ST		EQU	$EE00
HI_SCORE_2ND		EQU	$EE0D
HI_SCORE_3RD		EQU	$EE1A
HI_SCORE_4TH		EQU	$EE27
HI_SCORE_5TH		EQU	$EE34
HI_SCORE_6TH		EQU	$EE41
HI_SCORE_7TH		EQU	$EE4E

PLAYER1_SCORE		EQU	$EE91	; Score 00 00 00 ( decimal left to right )
PLAYER2_SCORE		EQU	$EE94	; each player has own kept value

HI_SCORE		EQU	$EE97	; the hi score seen on screen

TILE_POINTERS_RAM	EQU	$EF00	; Base memory for all pointers for decoding
TILE_DECODE_RAM		EQU	$F000	; This is the memory where the background character maps are decoded


					; Let's define the sprite offset so it makes for easier reading of some routines.
					; As the system uses single or dual and 2x2 sizes the most it looks better to show here as offsets
					; The tables which are used to point for each sprite are larger, so didn't use.
					; sometimes they also use IX+ for working table sprite positions and data.
					; This offset is different for enemies / sprites / background sprite tables.

					; Mostly index via (IX+) inside the code
sprite_number		EQU	$00	; BYTE 0 is sprite number as per data layout in Mame F4 iy+$00 normally in code
sprite2_number		EQU	$04	; +4 define what's 2nd sprite when used in 2x1 and 2x2 sprites
sprite3_number		EQU	$08	; +4
sprite4_number		EQU	$0C	; +4 more

sprite_flags		EQU	$01	; iy+sprite_flags
sprite2_flags		EQU	$05	; iy+sprite2_flags		; 4 bytes on
sprite3_flags		EQU	$09	; +4 for next
sprite4_flags		EQU	$0d	; +4 for last
					; Bit 1: unused
					; Bit 0: if set, negative X coord (visually it's the Y) so -$ffff is this bit high
					; Bit 2: if set, flip sprite horizontally
					; Bit 3: if set, flip sprite vertically
					; Bits 4 & 5: sprite colour select (shift right 4 times to get real value) Palette values are $80 $90 $A0 $B0
					; Sprites are 4bit / colour so there is 16 colours, the colour 15 $f represents transparency.
					; Bits 6 & 7: sprite bank select ; this makes sprites like $1ff or $2ff
sprite_x		EQU	$02	; Technically Y but visually it is X position normally ix+$02
sprite2_x		EQU	$06	; This is offset always in form of ix+TABLE_Y_low  inside code
sprite3_x		EQU	$0a	; + 4
sprite4_x		EQU	$0e	; + 4 again
sprite_y		EQU	$03	; Again this is X position but visually it's Y on screen normally iy+$03
sprite2_y		EQU	$07	; This is offset always in form of ix+TABLE_new_X_high inside code for 2nd sprite inside a large size
sprite3_y		EQU	$0b
sprite4_y		EQU	$0f
					; Sprites x visually is actually Y from $08 left side & $df X is 8 for bottom of display $2f for scrolling

HW_SPRITE_1		EQU	$FE04	; Explosion 2 x 2 size
HW_SPRITE_2		EQU	$FE08	; Actually if you check there is only one explosion technically at same time
HW_SPRITE_3		EQU	$FE0C	; if you try and use cheat mode it's possible to get two to happen, but it actually glitches
HW_SPRITE_4		EQU	$FE10	; the explosion sprites are shared between your own Grenade and any others which are fired by enemies
HW_SPRITE_5		EQU	$FE14	; Grenades from enemies max of 5 can be thrown at same time E Grenade 1
ENEMY_GRENADES_SP	EQU	HW_SPRITE_5
HW_SPRITE_6		EQU	$FE18	; E Grenade 2
HW_SPRITE_7		EQU	$FE1C	; E Grenade 3
HW_SPRITE_8		EQU	$FE20	; E Grenade 4
HW_SPRITE_9		EQU	$FE24	; E Grenade 5
HW_SPRITE_10		EQU	$FE28	; In game pickup grenade box (single or double $267 or double $26E)
HW_SPRITE_11		EQU	$FE2C	; Grenade box double width box $26F
HW_SPRITE_12		EQU	$FE30	; Large sprite(1) 2x2 most are with background data
HW_SPRITE_13		EQU	$FE34
HW_SPRITE_14		EQU	$FE38
HW_SPRITE_15		EQU	$FE3C
HW_SPRITE_16		EQU	$FE40	; Large sprite(2) 2x2 also 2x1 for rocks on Area1
HW_SPRITE_17		EQU	$FE44
HW_SPRITE_18		EQU	$FE48	; seems as rocks 2 x 1
HW_SPRITE_19		EQU	$FE4C
HW_SPRITE_20		EQU	$FE50	; Large sprite(3) 2x2 and 2 x 1 for rocks
HW_SPRITE_21		EQU	$FE54
HW_SPRITE_22		EQU	$FE58	; rocks 2 x 1
HW_SPRITE_23		EQU	$FE5C
HW_SPRITE_24		EQU	$FE60	; Large sprite(4) 2 x 2 (example Palm tree 202) bottom left
HW_SPRITE_25		EQU	$FE64	; bottom right
HW_SPRITE_26		EQU	$FE68	; top left
HW_SPRITE_27		EQU	$FE6C	; top tight
HW_SPRITE_28		EQU	$FE70	; Large sprite(5) 2 x 2
HW_SPRITE_29		EQU	$FE74
HW_SPRITE_30		EQU	$FE78
HW_SPRITE_31		EQU	$FE7C
HW_SPRITE_32		EQU	$FE80	; Large sprite(6) 2 x 2
HW_SPRITE_33		EQU	$FE84
HW_SPRITE_34		EQU	$FE88
HW_SPRITE_35		EQU	$FE8C
HW_SPRITE_36		EQU	$FE90	; Large sprite(7) 2 x 2
HW_SPRITE_37		EQU	$FE94
HW_SPRITE_38		EQU	$FE98
HW_SPRITE_39		EQU	$FE9C
HW_SPRITE_40		EQU	$FEA0	; large sprite(8) 2 x 2 ( also 2 x 1 like part of bridge
HW_SPRITE_41		EQU	$FEA4
HW_SPRITE_42		EQU	$FEA8
HW_SPRITE_43		EQU	$FEAC
HW_SPRITE_44		EQU	$FEB0	; Large sprite(9) 2 x 2
HW_SPRITE_45		EQU	$FEB4
HW_SPRITE_46		EQU	$FEB8
HW_SPRITE_47		EQU	$FEBC
HW_SPRITE_48		EQU	$FEC0
HW_SPRITE_49		EQU	$FEC4
HW_SPRITE_50		EQU	$FEC8	; Enemy rocket launcher on ground
HW_SPRITE_51		EQU	$FECC
HW_SPRITE_52		EQU	$FED0	; Enemy (seems as single behind rocks)
HW_SPRITE_53		EQU	$FED4	; Enemy (seems as single behind rocks)
HW_SPRITE_54		EQU	$FED8	; Enemy 1 head
HW_SPRITE_55		EQU	$FEDC	; Enemy 1 body
HW_SPRITE_56		EQU	$FEE0	; Enemy 1 wide body
HW_SPRITE_57		EQU	$FEE4	; Enemy 2 head
HW_SPRITE_58		EQU	$FEE8	; Enemy 2 Legs
HW_SPRITE_59		EQU	$FEEC	; Enemy 2 wide body
HW_SPRITE_60		EQU	$FEF0	; Enemy 3 head
HW_SPRITE_61		EQU	$FEF4	; Enemy 3 body
HW_SPRITE_62		EQU	$FEF8	; Enemy 3 wide body
HW_SPRITE_63		EQU	$FEFC	; Enemy 4 head
HW_SPRITE_64		EQU	$FF00	; Enemy 4 body
HW_SPRITE_65		EQU	$FF04	; Enemy 4 wide body
HW_SPRITE_66		EQU	$FF08	; Enemy 5 head
HW_SPRITE_67		EQU	$FF0C	; Enemy 5 body
HW_SPRITE_68		EQU	$FF10	; Enemy 5 wide body
HW_SPRITE_69		EQU	$FF14	; Enemy 6 head
HW_SPRITE_70		EQU	$FF18	; Enemy 7 body
HW_SPRITE_71		EQU	$FF1C	; Enemy 7 wide body
HW_SPRITE_72		EQU	$FF20	; Enemy 7 head
HW_SPRITE_73		EQU	$FF24	; Enemy 7 body
HW_SPRITE_74		EQU	$FF28	; Enemy 7 wide body
HW_SPRITE_75		EQU	$FF2C	; Enemy 8 head
HW_SPRITE_76		EQU	$FF30	; Enemy 8 body
HW_SPRITE_77		EQU	$FF34	; Enemy 8 wide body
HW_SPRITE_78		EQU	$FF38	; Player sprite 1
PLAYER_SPRITE		EQU	HW_SPRITE_78
HW_SPRITE_79		EQU	$FF3C	; Player sprite 2 (when move up and down only two sprites used)
HW_SPRITE_80		EQU	$FF40	; Player sprite 3 (left/right angles)
HW_SPRITE_81		EQU	$FF44	; Hand Grenade but not the explosion part, as that's 2 x 2 sprites
HW_SPRITE_82		EQU	$FF48	; Player bullet 1
BULLET_SPRITES		EQU	HW_SPRITE_82
HW_SPRITE_83		EQU	$FF4C	; Player bullet 2
HW_SPRITE_84		EQU	$FF50	; Player bullet 3
HW_SPRITE_85		EQU	$FF54	; Player bullet 4
HW_SPRITE_86		EQU	$FF58	; Player bullet 5
HW_SPRITE_87		EQU	$FF5C	; Player bullet 6
HW_SPRITE_88		EQU	$FF60	; Enemy bullet 1
ENEMY_BULLET_SPRITES    EQU	HW_SPRITE_88
HW_SPRITE_89		EQU	$FF64	; Enemy bullet 2
HW_SPRITE_90		EQU	$FF68	; Enemy bullet 3
HW_SPRITE_91		EQU	$FF6C	; Enemy bullet 4
HW_SPRITE_92		EQU	$FF70	; Enemy bullet 5
HW_SPRITE_93		EQU	$FF74	; Enemy bullet 6
HW_SPRITE_94		EQU	$FF78	; Enemy bullet 7
HW_SPRITE_95		EQU	$FF7C	; Enemy bullet 8


0000: 3E 04       ld   a,$04	; power on status, which don't last long.
0002: 32 00 E0    ld   (GAME_STATUS1),a
0005: C3 4A 00    jp   START_UP	; lets get going.
0008: C9          ret
0009: FF          rst  $38
000A: FF          rst  $38
000B: FF          rst  $38
000C: FF          rst  $38
000D: FF          rst  $38
000E: FF          rst  $38
000F: FF          rst  $38

; RST $10
; Vertical Blank interrupt according to commando.cpp from Mame
0010: F3          di	; disable anymore, prevents double calling into same request
0011: C3 B7 02    jp   IRQ_HANDLER	; jump to handler code.

0014: FF          rst  $38
0015: FF          rst  $38
0016: FF          rst  $38
0017: FF          rst  $38


; RST $18
; Add an 8-bit value to HL
; A = 8 bit value to add to HL
;
ADD_A_TO_HL:
0018: 85          add  a,l
0019: 6F          ld   l,a
001A: 30 01       jr   nc,$001D
001C: 24          inc  h
001D: C9          ret


001E: FF          rst  $38
001F: FF          rst  $38

; RST $20
; Return the byte at HL + A.
; i.e: in BASIC this would be akin to: result = PEEK (HL + A)
;
; expects:
; A = offset
; HL = pointer
;
; returns:
; A = the contents of (HL + A)
; HL = HL + A

INDEX_A_PLUS_HL:
0020: 85          add  a,l
0021: 6F          ld   l,a
0022: 30 01       jr   nc,$0025
0024: 24          inc  h
0025: 7E          ld   a,(hl)
0026: C9          ret

0027: FF          rst  $38

; RST $28
INDEX_ED_AT_2A_PLUS_HL:
0028: 87          add  a,a	; multiply a by 2
0029: DF          rst  ADD_A_TO_HL
002A: 5E          ld   e,(hl)
002B: 23          inc  hl
002C: 56          ld   d,(hl)
002D: 23          inc  hl
002E: C9          ret

002F: FF          rst  $38

; RST $30
JUMP_TABLE:
0030: E1          pop  hl
0031: EF          rst	INDEX_ED_AT_2A_PLUS_HL

0032: EB          ex   de,hl
0033: E9          jp   (hl)
0034: FF          rst  $0038
0035: FF          rst  $38
0036: FF          rst  $38
0037: FF          rst  $38

		; Save passed DE to the circular buffer area pointed to by EVENT_HANDLER_NEXT
; RST $38
ADD_DE_TO_EVENT:
0038: 2A 80 ED    ld   hl,(EVENT_HANDLER_NEXT)	; Circular buffer pointer
003B: 72          ld   (hl),d	; save passed d
003C: 2C          inc  l	; pointer +1
003D: 73          ld   (hl),e	; save e
003E: 2C          inc  l
003F: 7D          ld   a,l	; increase pointer
0040: FE 40       cp   $40	; circular from $ED00 - $ED3F
0042: 38 02       jr   c,$0046
0044: 2E 00       ld   l,$00	; Reset back
0046: 22 80 ED    ld   (EVENT_HANDLER_NEXT),hl	; update pointer
0049: C9          ret

		; The main start of the game code
START_UP:
004A: 31 00 F0    ld   sp,TILE_DECODE_RAM	; setup initial stack pointer
004D: F3          di
004E: 3E 10       ld   a,$10	; bit 4 for hardware initialize of the Sound CPU
0050: 32 04 C8    ld   ($C804),a
0053: AF          xor  a	; a=0 that old chestnut of la a,0 save a byte.
0054: 32 08 C8    ld   (X-SCROLL),a	; set background scroll X
0057: 32 0B C8    ld   (Y-SCROLL-HI),a	; set background scroll Y
005A: 32 09 C8    ld   (X-SCROLL-HI),a	; set background scroll X
005D: 32 0A C8    ld   (Y-SCROLL),a	; set background scroll Y
0060: 21 00 E0    ld   hl,$E000	; clear all RAM
0063: 11 01 E0    ld   de,$E001
0066: 36 00       ld   (hl),$00
0068: 01 FF 1F    ld   bc,$1FFF
006B: ED B0       ldir
006D: 21 00 D0    ld   hl,CHARACTER_RAM	; clear Video RAM
0070: 11 01 D0    ld   de,CHARACTER_RAM+1
0073: 36 20       ld   (hl),$20	; Clear with Spaces 32chr
0075: 01 FF 03    ld   bc,$03FF
0078: ED B0       ldir
007A: 21 00 D4    ld   hl,CHARACHER_COL	; clear colour RAM
007D: 11 01 D4    ld   de,CHARACHER_COL+1
0080: 36 00       ld   (hl),$00
0082: 01 FF 03    ld   bc,$03FF
0085: ED B0       ldir
0087: 21 00 D8    ld   hl,VIDEO_RAM	; clear background video RAM
008A: 11 01 D8    ld   de,VIDEO_RAM+1
008D: 01 FF 03    ld   bc,$03FF
0090: 36 F8       ld   (hl),$F8
0092: ED B0       ldir
0094: 21 00 DC    ld   hl,VIDEO_COLOUR	; clear background colour RAM
0097: 11 01 DC    ld   de,VIDEO_COLOUR+1
009A: 01 FF 03    ld   bc,$03FF
009D: 36 00       ld   (hl),$00
009F: ED B0       ldir
00A1: 21 8F 01    ld   hl,ROM_HI_SCORE_TABLE	; Copy hi score to RAM
00A4: E5          push hl	; load HL with address of ROM_HI_SCORE_TABLE
00A5: 11 97 EE    ld   de,HI_SCORE	; load DE with address of HI_SCORE
00A8: ED A0       ldi	; copy top score from ROM...
00AA: ED A0       ldi
00AC: ED A0       ldi	; ..to current high score in RAM.
00AE: E1          pop  hl
00AF: 11 00 EE    ld   de,HI_SCORE_TABLE	; Copy high score table from ROM to RAM
00B2: 01 82 00    ld   bc,$0082
00B5: ED B0       ldir
00B7: 21 00 ED    ld   hl,EVENT_BUFFER	; Set Print display buffer to defaults
00BA: 22 82 ED    ld   (EVENT_NOW),hl	; Now is current pointer, which has to activate and catch up with Next
00BD: 22 80 ED    ld   (EVENT_HANDLER_NEXT),hl	; Next is the next free slot.
00C0: 11 01 ED    ld   de,$ED01
00C3: 36 FF       ld   (hl),$FF	; clear as not active
00C5: 01 3F 00    ld   bc,$003F
00C8: ED B0       ldir
00CA: 21 40 ED    ld   hl,AUDIO_BUFFER	; $ED40 - $ED5F
00CD: 22 88 ED    ld   (AUDIO_POINTER_NOW),hl	; Current pointer
00D0: 22 86 ED    ld   (AUDIO_POINTER_NEXT),hl	; Next pointer
00D3: 11 41 ED    ld   de,AUDIO_BUFFER+1
00D6: 36 FF       ld   (hl),$FF	; clear as not active
00D8: 01 1F 00    ld   bc,$001F	; wipe all out
00DB: ED B0       ldir
00DD: CD B7 03    call CLEAR_SPRITES
00E0: 3E 00       ld   a,$00
00E2: 32 39 E0    ld   (IS_SCREEN_YFLIPPED),a
00E5: CD 76 02    call READ_SW2_SETTINGS	; Get SW2 inverted and saved.

00E8: 3A 06 E0    ld   a,(PORT_STATE_DSW1)	; Get DIP Switches 1
00EB: 47          ld   b,a	; Save setting for all other setups
00EC: E6 03       and  $03	; first two bits
00EE: 21 67 01    ld   hl,COIN_A_TABLE	; Offset table
00F1: 87          add  a,a	; double the value
00F2: E7          rst	INDEX_A_PLUS_HL	; call RETURN_BYTE_AT_HL_PLUS_A
00F3: 32 22 E0    ld   (COINS_PER_CREDIT),a	; Coin A ( coins per credit )
00F6: 23          inc  hl	; Next byte also
00F7: 7E          ld   a,(hl)	; read table 2nd byte
00F8: 32 20 E0    ld   (CREDITS_PER_COIN),a	; Credits for the Coin(s)
00FB: 78          ld   a,b	; Get back original setting
00FC: 0F          rrca	; The number of lives in SW1 bits 2&3
00FD: 0F          rrca
00FE: E6 03       and  $03	; Mask out rest
0100: 21 6F 01    ld   hl,COIN_B_TABLE
0103: 87          add  a,a
0104: E7          rst	INDEX_A_PLUS_HL	; call RETURN_BYTE_AT_HL_PLUS_A
0105: 32 23 E0    ld   (COINS_PER_CREDIT_B),a	; Coin B ( Coins per Credit )
0108: 23          inc  hl
0109: 7E          ld   a,(hl)
010A: 32 21 E0    ld   (CREDITS_PER_COIN_B),a	; Credit for the Coins(s) in Slot B
010D: 78          ld   a,b	; get back SW1
010E: 07          rlca
010F: 07          rlca
0110: 07          rlca
0111: 07          rlca
0112: 21 77 01    ld   hl,LIVES_TABLE
0115: E6 03       and  $03	; Get lives lookup from bits 2&3
0117: E7          rst	INDEX_A_PLUS_HL	; call RETURN_BYTE_AT_HL_PLUS_A
0118: 32 24 E0    ld   (NUM_LIVES),a
011B: 78          ld   a,b
011C: 07          rlca
011D: 07          rlca
011E: E6 03       and  $03
0120: 32 27 E0    ld   (STARTING_AREA),a	; Save Area Start 0 1 2 3
0123: 3A 07 E0    ld   a,(PORT_STATE_DSW2)	; read PORT_STATE_DSW2
0126: 47          ld   b,a
0127: E6 01       and  $01
0129: 32 25 E0    ld   (IS_CABINET_UPRIGHT),a	; set IS_CABINET_UPRIGHT
012C: 78          ld   a,b
012D: E6 02       and  $02
012F: 32 29 E0    ld   (IS_SINGLE_STICK_SETUP),a	; set IS_SINGLE_STICK_SETUP
0132: 78          ld   a,b
0133: E6 10       and  $10
0135: 32 2A E0    ld   (IS_DEMO_SOUNDS_ON),a	; set DEMO_SOUNDS_ON
0138: 78          ld   a,b
0139: E6 08       and  $08
013B: 32 2C E0    ld   (IS_DIFFICULT),a	; 0 normal, 8 difficult
013E: 78          ld   a,b

; Extract the bonus selector. $E02C already holds the independent difficulty switch.
013F: 07          rlca	; rotate bonus bits
0140: 07          rlca
0141: 07          rlca
0142: E6 07       and  $07	; only count 0 - 7
0144: 87          add  a,a	; double is for two values / level
0145: 21 7F 01    ld   hl,LEVEL_TABLE	; Bonus table
0148: E7          rst	INDEX_A_PLUS_HL	; call RETURN_BYTE_AT_HL_PLUS_A
0149: 32 26 E0    ld   (DIFFICULTY_LEVEL),a
014C: 23          inc  hl
014D: 7E          ld   a,(hl)	; next table entry value
014E: 32 28 E0    ld   (IS_BONUS_BITS),a	; repeat bonus field
0151: 21 EA 01    ld   hl,VIOLATION_TEXT	; Startup export violation text
0154: 22 B3 E0    ld   (MESSAGE_TODISPLAY),hl
0157: 21 58 D0    ld   hl,$D058	; Screen RAM x=02, y=07
015A: 22 B1 E0    ld   (MESSAGE_VIDEO_RAM),hl
015D: 3E A0       ld   a,$A0
015F: 32 47 E0    ld   (COUNTDOWN_TIMER),a
0162: 00          nop
0163: FB          ei
0164: C3 00 80    jp   EVENT_LOOP	; Endless loop for events handler

COIN_A_TABLE:	db	01,01			; 1 coin / 1 credit
		db	01,02			; 1 coin / 2 credits
		db	01,03			; 1 coin / 3 credits
		db	02,01			; 2 coins / 1 credit

COIN_B_TABLE:	db	01,01			; 1 coin / 1 credit
		db	02,01			; 2 coins / 1 credit
		db	03,01			; 3 coins / 1 credit
		db	04,01			; 4 coins / 1 credit

LIVES_TABLE:	db	3,2,4,5			; bits 2&3 in SW1 lookup for lives value.
						; The defaults they keep all off gives standard 3 lives

LEVEL_AREA_TABLE:	db	$00		; Start Area Desert 1 (default)
		db	$10			; Start Area Desert 2
		db	$80			; Start Area Forest 1
		db	$90			; Start Area Forest 2


; Bonus fields from $0145. Packed digits. Zero suppresses the bonus display.
LEVEL_TABLE:
017F:   db  $01,$05   ; 10K / 50K
0181:   db  $01,$06   ; 10K / 60K
0183:   db  $02,$06   ; 20K / 60K
0185:   db  $02,$07   ; 20K / 70K
0187:   db  $03,$07   ; 30K / 70K
0189:   db  $03,$08   ; 30K / 80K
018B:   db  $04,$10   ; 40K / 100K
018D:   db  $00,$00   ; none


; Seven records. Three packed score bytes and ten glyphs per name. $19 $42 is present in the CAPCOM score.
DEFAULT_SCORES:
018F:   db  $00,$50,$00,$56,$55,$4C,$47,$55,$53,$2E,$2E,$2E,$2E   ; VULGUS....
019C:   db  $00,$30,$00,$53,$4F,$4E,$2E,$53,$4F,$4E,$2E,$2E,$2E   ; SON.SON...
01A9:   db  $00,$20,$00,$48,$49,$47,$45,$4D,$41,$52,$55,$2E,$2E   ; HIGEMARU..
01B6:   db  $00,$19,$42,$43,$41,$50,$43,$4F,$4D,$2E,$2E,$2E,$2E   ; CAPCOM....
01C3:   db  $00,$12,$00,$45,$58,$45,$44,$2E,$45,$58,$45,$53,$2E   ; EXED.EXES.
01D0:   db  $00,$10,$00,$43,$4F,$4D,$41,$4E,$44,$4F,$2E,$2E,$2E   ; COMANDO...
01DD:   db  $00,$08,$00,$2E,$2E,$2E,$2E,$2E,$2E,$2E,$2E,$2E,$2E   ; ..........

VIOLATION_TEXT:	db	"USE AND EXPORT OF THIS GAME#"
		dw	$d056			;  Screen RAM x=02, y=09
		db	"WITH IN THE #"
		dw	$d054			;  Screen RAM x=02, y=11
		db	"COUNTRY OF THE JAPAN#"
		dw	$d052			;  Screen RAM x=02, y=13
		db	"IS IN VIOLATION OF #"
		dw	$d050			;  Screen RAM x=02, y=15
		db	"COPYRIGHT LAW#"
		dw	$d04e			;  Screen RAM x=02, y=17
		db	"AND CONSTITUTES #"
		dw	$d04c			;  Screen RAM x=02, y=19
		db	"A CRIMINAL ACT@"

READ_SW2_SETTINGS:
0276: 3A 03 C0    ld   a,(DSW1)	; read DSW1
0279: 2F          cpl
027A: 17          rla
027B: CB 18       rr   b
027D: 17          rla
027E: CB 18       rr   b
0280: 17          rla
0281: CB 18       rr   b
0283: 17          rla
0284: CB 18       rr   b
0286: 17          rla
0287: CB 18       rr   b
0289: 17          rla
028A: CB 18       rr   b
028C: 17          rla
028D: CB 18       rr   b
028F: 17          rla
0290: CB 18       rr   b
0292: 78          ld   a,b
0293: 32 06 E0    ld   (PORT_STATE_DSW1),a	; write to PORT_STATE_DSW1
0296: 3A 04 C0    ld   a,(DSW2)	; read DSW2
0299: 2F          cpl
029A: 17          rla
029B: CB 18       rr   b
029D: 17          rla
029E: CB 18       rr   b
02A0: 17          rla
02A1: CB 18       rr   b
02A3: 17          rla
02A4: CB 18       rr   b
02A6: 17          rla
02A7: CB 18       rr   b
02A9: 17          rla
02AA: CB 18       rr   b
02AC: 17          rla
02AD: CB 18       rr   b
02AF: 17          rla
02B0: CB 18       rr   b
02B2: 78          ld   a,b
02B3: 32 07 E0    ld   (PORT_STATE_DSW2),a	; write to PORT_STATE_DSW2
02B6: C9          ret

						; Vertical Interupt handler
IRQ_HANDLER:
02B7: F5          push af	; Save every single register known to man
02B8: C5          push bc
02B9: D5          push de
02BA: E5          push hl
02BB: D9          exx
02BC: 08          ex   af,af'
02BD: F5          push af
02BE: C5          push bc
02BF: D5          push de
02C0: E5          push hl
02C1: DD E5       push ix
02C3: FD E5       push iy
02C5: CD 96 03    call HW_SCROLL_UPDATE	; hw scroll match game position pointers also audio stuff!
02C8: CD 27 87    call PROCESS_BUFFER_SFX	; Dispatch SFX to Audio hardware
02CB: CD FA 02    call UPDATE_BUTTONS	; Update all Inputs
02CE: FD E1       pop  iy	; restore everything back
02D0: DD E1       pop  ix
02D2: E1          pop  hl
02D3: D1          pop  de
02D4: C1          pop  bc
02D5: F1          pop  af
02D6: 08          ex   af,af'
02D7: D9          exx
02D8: E1          pop  hl
02D9: D1          pop  de
02DA: C1          pop  bc
02DB: F1          pop  af
02DC: FB          ei	; re-enable interupts so this don't enter itself (ouch!)
02DD: C9          ret

02DE: 21 40 D0    ld   hl,$D040	; x=02, y=31
02E1: 06 1C       ld   b,$1C
02E3: 0E 11       ld   c,$11	; "C"
02E5: C3 F2 02    jp   $02F2	; x=02, y=31
02E8: 21 40 D0    ld   hl,$D040    ; second display entry
02EB: 06 1C       ld   b,$1C
02ED: 0E 10       ld   c,$10	; "o"
02EF: C3 F2 02    jp   $02F2	; That's right ladies and gentleman it's the next bit of code!

02F2: 71          ld   (hl),c
02F3: 3E 20       ld   a,$20
02F5: DF          rst	ADD_A_TO_HL
02F6: 10 FA       djnz $02F2
02F8: C9          ret
02F9: C9          ret

UPDATE_BUTTONS:
02FA: 21 02 E0    ld   hl,FRAME_SYNC	; load HL with address of TIMING_VARIABLE
02FD: 34          inc  (hl)	; increment TIMING_VARIABLE
02FE: 21 3B E0    ld   hl,START_BUTTON_MIRROR
0301: 3A 04 C0    ld   a,(DSW2)	; read DSW2
0304: 07          rlca
0305: 07          rlca
0306: E6 80       and  $80
0308: 4F          ld   c,a
0309: 3A 39 E0    ld   a,(IS_SCREEN_YFLIPPED)
030C: E6 01       and  $01
030E: 28 04       jr   z,$0314
0310: 79          ld   a,c
0311: C6 80       add  a,$80
0313: 4F          ld   c,a
0314: 3A 3B E0    ld   a,(START_BUTTON_MIRROR)
0317: E6 7F       and  $7F
0319: 81          add  a,c
031A: 32 3B E0    ld   (START_BUTTON_MIRROR),a	; Flip screen, will do this on the fly! class
031D: 3A 00 C0    ld   a,($C000)	; read IN0
0320: 2F          cpl
0321: 32 03 E0    ld   (START_BUTTONS),a	; save in PORT_STATE_C000_IN0
0324: 3A 01 C0    ld   a,($C001)	; read IN1
0327: 2F          cpl
0328: 32 04 E0    ld   (CONTROLLER_1),a	; save in PORT_STATE_C001_IN1
032B: 3A 02 C0    ld   a,($C002)	; read IN2
032E: 2F          cpl
032F: 32 05 E0    ld   (CONTROLLER_2),a	; save in PORT_STATE_C005

; Expand PORT_STATE_C001_IN1 bits to flags
0332: 11 04 E0    ld   de,CONTROLLER_1	; load DE with address of PORT_STATE_C001_IN1
0335: 21 08 E0    ld   hl,JOYSTICK1_RIGHT
0338: 1A          ld   a,(de)	; read PORT_STATE_C001_IN1
0339: 0F          rrca	; move IPT_JOYSTICK_RIGHT bit into carry
033A: CB 16       rl   (hl)	; shift into PORT_STATE_C001_BIT0_BITS
033C: 2C          inc  l
033D: 0F          rrca	; move IPT_JOYSTICK_LEFT bit into carry
033E: CB 16       rl   (hl)	; shift into PORT_STATE_C001_BIT1_BITS
0340: 2C          inc  l
0341: 0F          rrca	; move IPT_JOYSTICK_DOWN bit into carry
0342: CB 16       rl   (hl)	; shift into PORT_STATE_C001_BIT2_BITS
0344: 2C          inc  l
0345: 0F          rrca	; move IPT_JOYSTICK_UP bit into carry
0346: CB 16       rl   (hl)	; shift into PORT_STATE_C001_BIT3_BITS
0348: 2C          inc  l
0349: 0F          rrca	; move IPT_BUTTON1 (shoot) bit into carry
034A: CB 16       rl   (hl)	; shift into PORT_STATE_C001_BIT4_BITS
034C: 2C          inc  l
034D: 0F          rrca	; move IPT_BUTTON2 (grenade) bit into carry
034E: CB 16       rl   (hl)	; shift into PORT_STATE_C001_BIT5_BITS


0350: 11 04 E0    ld   de,CONTROLLER_1	; load DE with address of PORT_STATE_C001_IN1
0353: 3A 39 E0    ld   a,(IS_SCREEN_YFLIPPED)	; read IS_SCREEN_YFLIPPED flag
0356: E6 01       and  $01	; test if flag is set
0358: 20 06       jr   nz,$0360	; if flag is set, goto $03600

035A: 3A 29 E0    ld   a,(IS_SINGLE_STICK_SETUP)
035D: A7          and  a
035E: 20 01       jr   nz,$0361
0360: 1C          inc  e	; bump DE to point to PORT_STATE_C002_IN2
0361: 21 10 E0    ld   hl,JOYSTICK2_RIGHT
0364: 1A          ld   a,(de)
0365: 0F          rrca
0366: CB 16       rl   (hl)
0368: 2C          inc  l
0369: 0F          rrca
036A: CB 16       rl   (hl)
036C: 2C          inc  l
036D: 0F          rrca
036E: CB 16       rl   (hl)
0370: 2C          inc  l
0371: 0F          rrca
0372: CB 16       rl   (hl)
0374: 2C          inc  l
0375: 0F          rrca
0376: CB 16       rl   (hl)
0378: 2C          inc  l
0379: 0F          rrca
037A: CB 16       rl   (hl)


037C: 3A 03 E0    ld   a,(START_BUTTONS)	; read PORT_STATE_C000_IN0 bits
037F: 21 78 E0    ld   hl,$E078	; Can't find any reference to this yet. Go Figure
0382: 0F          rrca
0383: CB 16       rl   (hl)	; Very unusual instruction to use here
0385: CD 37 9E    call $9E37

0388: 3A 00 E0    ld   a,(GAME_STATUS1)	; jump relative to this value
038B: E6 03       and  $03
038D: F7          rst  JUMP_TABLE	; Jump table from count a

		dw      JUMP_START0		;$03c9 Status Jump Table 0
		dw      JUMP_START1		;$0400 Status Jump Table 1
		dw      JUMP_START2   		;$0562 Status Jump Table 2
		dw      JUMP_START3		;$0621 Status Jump Table 3

		; put HW scroll registers from the offsets as needed.
HW_SCROLL_UPDATE:
0396: 3A 3A E0    ld   a,(SOUND_CODE)	; Read dispatched sound code
0399: 32 00 C8    ld   ($C800),a	; wack it into the audio hardware address
039C: 3A 5B E0    ld   a,(MAP_OFFSET)	; take high bit of scroll offset wrap to fit into $1ff
039F: E6 01       and  $01	; 0 or 1 for high bit
03A1: 32 09 C8    ld   (X-SCROLL+1),a
03A4: 3A 5C E0    ld   a,(MAP_OFFSET_H)
03A7: 32 08 C8    ld   (X-SCROLL),a
03AA: 3A 3B E0    ld   a,(START_BUTTON_MIRROR)	; reading this must be latch this side.
03AD: 32 04 C8    ld   ($C804),a	; I think must be audio latch trigger
03B0: 32 06 C8    ld   ($C806),a	; and another part for the audio? NO!
03B3: 00          nop	; Checking MAME debugger this generates a unmapped program memory log output!
03B4: 00          nop
03B5: 00          nop
03B6: C9          ret

CLEAR_SPRITES:
03B7: DD 21 04 FE ld   ix,HW_SPRITE_1	; 1st Sprite data
03BB: 06 5F       ld   b,$5F	; 95 hardware sprites ( luxuary in 1985, compared to home computers)
03BD: 11 04 00    ld   de,$0004	; each sprite is 4 bytes of data
03C0: AF          xor  a	; zero a
03C1: DD 77 02    ld   (ix+sprite_x),a	; wipe all data X positions out makes them invisible from display.
03C4: DD 19       add  ix,de	; next sprite
03C6: 10 F9       djnz $03C1	; loop to wipe all
03C8: C9          ret

JUMP_START0:
03C9: 3A 01 E0    ld   a,(GAME_STATUS2)	; Sub call function
03CC: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	INTRO_MESSAGE  		; Intro Copyright Notice
		dw	$03fd   		; Game Jump 1
INTRO_MESSAGE:
03D1: 3A 0C E0    ld   a,(JOYSTICK1_FIRE1)	; Press fire?
03D4: A7          and  a
03D5: C2 FC 05    jp   nz,ADVANCE_STATUS2	; yes
03D8: CD 60 0E    call MESSAGE_UPDATE
03DB: 3A 02 E0    ld   a,(FRAME_SYNC)	; So here we're using Frame Sync
03DE: E6 03       and  $03	; this 60Hz so every 4th sync
03E0: C0          ret  nz
03E1: 21 47 E0    ld   hl,COUNTDOWN_TIMER	; we will do a countdown timer
03E4: 35          dec  (hl)
03E5: C0          ret  nz	; and exit

03E6: 16 09       ld   d,$09
03E8: FF          rst  ADD_DE_TO_EVENT
03E9: 11 01 00    ld   de,$0001
03EC: FF          rst  ADD_DE_TO_EVENT
03ED: 11 03 00    ld   de,$0003
03F0: FF          rst  ADD_DE_TO_EVENT
03F1: 16 02       ld   d,$02
03F3: FF          rst  ADD_DE_TO_EVENT
03F4: 16 03       ld   d,$03
03F6: FF          rst  ADD_DE_TO_EVENT
03F7: 16 04       ld   d,$04
03F9: FF          rst  ADD_DE_TO_EVENT

03FA: C3 01 06    jp   END_STARTUP_SCREEN	; End of export text display.

03FD: C3 BA 3A    jp   DIAGNOSTICS_MENU

JUMP_START1:
0400: 21 14 04    ld   hl,$0414	; return addres
0403: E5          push hl
0404: 3A 01 E0    ld   a,(GAME_STATUS2)
0407: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$0426   		; Game Status2 0
		dw	$045e   		; Game Status2 1
		dw	$048e   		; Game Status2 2
		dw	$04bb   		; Game Status2 3
		dw	$04d4   		; Game Status2 4
		dw	$04eb   		; Game Status2 5

0414: 3A 18 E0    ld   a,($E018)
0417: A7          and  a
0418: C2 70 05    jp   nz,$0570
041B: 3A 30 E0    ld   a,(NUM_CREDITS)
041E: A7          and  a
041F: C8          ret  z
0420: 16 09       ld   d,$09
0422: FF          rst  ADD_DE_TO_EVENT
0423: C3 01 06    jp   END_STARTUP_SCREEN



; Page dwell starts at zero and wraps on decrement. Three views use $0800, $1800 and $1F00. See $04C4.
0426: 16 02       ld   d,$02
0428: FF          rst  ADD_DE_TO_EVENT
0429: 16 03       ld   d,$03
042B: FF          rst  ADD_DE_TO_EVENT
042C: 11 03 00    ld   de,$0003	; Display "TOP SCORE"
042F: FF          rst  ADD_DE_TO_EVENT
0430: 11 15 00    ld   de,$0015	; Display "
0433: FF          rst  ADD_DE_TO_EVENT
0434: 16 0E       ld   d,$0E
0436: FF          rst  ADD_DE_TO_EVENT
0437: CD 39 05    call COPYRIGHT_TEXT
043A: FD 21 38 FF ld   iy,PLAYER_SPRITE	; Intro screen with player sprite
043E: FD 36 02 58 ld   (iy+sprite_x),$58	; somewhere on screen
0442: FD 36 06 58 ld   (iy+sprite2_x),$58
0446: FD 36 03 B0 ld   (iy+sprite_y),$B0	; sprites are 16 apart. (derrr the hight of them is 16 pixels!)
044A: FD 36 07 A0 ld   (iy+sprite2_y),$A0	; 160 down for his head
044E: AF          xor  a
044F: 32 47 E0    ld   (COUNTDOWN_TIMER),a	; clear timer
0452: 21 00 08    ld   hl,$0800	; Demo display area
0455: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl
0458: CD 8E A5    call UPDATE_OVERLAY_OBJECTS
045B: C3 FC 05    jp   ADVANCE_STATUS2


045E: CD 1D 05    call $051D
0461: CD F8 04    call ANIMATE_ATTRACT_PLAYER
0464: 21 47 E0    ld   hl,COUNTDOWN_TIMER
0467: 35          dec  (hl)
0468: C0          ret  nz

0469: FD 21 38 FF ld   iy,PLAYER_SPRITE
046D: FD 36 02 00 ld   (iy+sprite_x),$00
0471: FD 36 06 00 ld   (iy+sprite2_x),$00
0475: FD 36 0A 00 ld   (iy+sprite3_x),$00
0479: CD 09 06    call CLEAR_INFO_DISPLAY
047C: 16 08       ld   d,$08
047E: FF          rst  ADD_DE_TO_EVENT
047F: CD 39 05    call COPYRIGHT_TEXT
0482: 21 00 18    ld   hl,$1800
0485: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl
0488: CD 8E A5    call UPDATE_OVERLAY_OBJECTS
048B: C3 FC 05    jp   ADVANCE_STATUS2

048E: 21 47 E0    ld   hl,COUNTDOWN_TIMER
0491: 35          dec  (hl)
0492: C0          ret  nz

0493: 21 00 48    ld   hl,$4800
0496: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl
0499: CD 8E A5    call UPDATE_OVERLAY_OBJECTS
049C: CD 09 06    call CLEAR_INFO_DISPLAY
049F: CD DC 81    call TEXT_HIGH_SCORE_TABLE
04A2: 11 04 00    ld   de,$0004
04A5: FF          rst  ADD_DE_TO_EVENT
04A6: 16 07       ld   d,$07
04A8: FF          rst  ADD_DE_TO_EVENT
04A9: 16 08       ld   d,$08
04AB: FF          rst  ADD_DE_TO_EVENT
04AC: CD 39 05    call $0539
04AF: 21 00 1F    ld   hl,$1F00
04B2: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl
04B5: CD 8E A5    call UPDATE_OVERLAY_OBJECTS
04B8: C3 FC 05    jp   ADVANCE_STATUS2
04BB: 21 47 E0    ld   hl,COUNTDOWN_TIMER
04BE: 35          dec  (hl)
04BF: C0          ret  nz
04C0: CD 09 06    call CLEAR_INFO_DISPLAY
04C3: AF          xor  a
04C4: 32 01 E0    ld   (GAME_STATUS2),a
04C7: C9          ret
04C8: 21 00 1C    ld   hl,$1C00
04CB: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl
04CE: CD 8E A5    call UPDATE_OVERLAY_OBJECTS
04D1: C3 FC 05    jp   ADVANCE_STATUS2
04D4: CD 61 05    call $0561
04D7: 11 24 00    ld   de,$0024
04DA: FF          rst  ADD_DE_TO_EVENT
04DB: 1C          inc  e
04DC: FF          rst  ADD_DE_TO_EVENT
04DD: 11 1E 00    ld   de,$001E
04E0: FF          rst  ADD_DE_TO_EVENT
04E1: 1C          inc  e
04E2: FF          rst  ADD_DE_TO_EVENT
04E3: 3E 00       ld   a,$00
04E5: 32 47 E0    ld   (COUNTDOWN_TIMER),a
04E8: C3 FC 05    jp   ADVANCE_STATUS2
04EB: 21 47 E0    ld   hl,COUNTDOWN_TIMER
04EE: 35          dec  (hl)
04EF: C0          ret  nz
04F0: CD 09 06    call CLEAR_INFO_DISPLAY
04F3: AF          xor  a
04F4: 32 01 E0    ld   (GAME_STATUS2),a
04F7: C9          ret

ANIMATE_ATTRACT_PLAYER:
04F8: FD 21 38 FF ld   iy,PLAYER_SPRITE
04FC: 21 19 05    ld   hl,attract_sprite
04FF: 3A 02 E0    ld   a,(FRAME_SYNC)	; get system sync number that's counting down every refresh I assume 60Hz (NTSC sync)
0502: 0F          rrca
0503: 0F          rrca
0504: 0F          rrca	; / 8
0505: E6 03       and  $03	; 0 to 3
0507: E7          rst	INDEX_A_PLUS_HL	; call RETURN_BYTE_AT_HL_PLUS_A
0508: FD 77 00    ld   (iy+sprite_number),a	; player head
050B: C6 08       add  a,$08	; and body
050D: FD 77 04    ld   (iy+sprite2_number),a
0510: FD 36 01 00 ld   (iy+sprite_flags),$00	; same palette and flip status for both
0514: FD 36 05 00 ld   (iy+sprite2_flags),$00
0518: C9          ret

attract_sprite:		db $20,$21,$22,$21	; little intro animation of player on attract screen

051D: 3A 02 E0    ld   a,(FRAME_SYNC)
0520: 47          ld   b,a
0521: E6 0F       and  $0F
0523: C0          ret  nz
0524: 11 06 00    ld   de,$0006
0527: 3A 2C E0    ld   a,(IS_DIFFICULT)
052A: A7          and  a
052B: 28 02       jr   z,$052F
052D: 1E 16       ld   e,$16	; display the bonus text
052F: CB 60       bit  4,b
0531: CA 38 00    jp   z,ADD_DE_TO_EVENT
0534: 14          inc  d	; change to the harder level text display
0535: C3 38 00    jp   ADD_DE_TO_EVENT
0538: C9          ret


COPYRIGHT_TEXT:
0539: 11 12 00    ld   de,$0012	; Display "CAPCOM"
053C: FF          rst  ADD_DE_TO_EVENT
053D: 11 13 00    ld   de,$0013	; Display "COPYRIGHT 1985"
0540: FF          rst  ADD_DE_TO_EVENT
0541: 11 14 00    ld   de,$0014	; Display "ALL RIGHTS RESERVED"
0544: FF          rst  ADD_DE_TO_EVENT
0545: C9          ret

0546: 3A 02 E0    ld   a,(FRAME_SYNC)
0549: 0F          rrca
054A: E6 03       and  $03
054C: 21 5D 05    ld   hl,$055D
054F: E7          rst	INDEX_A_PLUS_HL	; call RETURN_BYTE_AT_HL_PLUS_A
0550: 06 06       ld   b,$06	; 6 spaces
0552: 11 20 00    ld   de,$0020
0555: 21 A3 D5    ld   hl,$D5A3	; x=45, y=28 screen position
0558: 77          ld   (hl),a
0559: 19          add  hl,de	; next character along
055A: 10 FC       djnz $0558
055C: C9          ret

055D:		db $0c,$05,$0e,$05

0561: C9          ret

JUMP_START2:
0562: 21 83 05    ld   hl,$0583	; return address
0565: E5          push hl
0566: 3A 01 E0    ld   a,(GAME_STATUS2)
0569: F7          rst  JUMP_TABLE	; Jump table from count a

		dw      $05da   	; Game Status 0
		dw      $05f0   	; Game Status 1
		dw      $0600   	; Game Status 2	return!

0570: 3A 02 E0    ld   a,(FRAME_SYNC)
0573: 47          ld   b,a
0574: E6 3F       and  $3F
0576: 20 14       jr   nz,$058C
0578: 11 0E 00    ld   de,$000E
057B: CB 70       bit  6,b
057D: 28 01       jr   z,$0580
057F: 14          inc  d
0580: FF          rst  ADD_DE_TO_EVENT
0581: 18 09       jr   $058C

0583: 3A 02 E0    ld   a,(FRAME_SYNC)
0586: 47          ld   b,a
0587: E6 1F       and  $1F
0589: CC 9C 05    call z,$059C
058C: 3A 03 E0    ld   a,(START_BUTTONS)
058F: CB 4F       bit  1,a	; Player 2 pressed?
0591: 20 25       jr   nz,TWO_PLAYER_GAME	; Cool you got a friend to play with how nice
0593: 3A 03 E0    ld   a,(START_BUTTONS)
0596: CB 47       bit  0,a	; Player one start
0598: C8          ret  z
0599: C3 A8 05    jp   ONE_PLAYER_GAME	; yes one player for billy no mates.

059C: 11 08 00    ld   de,$0008
059F: CB 68       bit  5,b
05A1: CA 38 00    jp   z,ADD_DE_TO_EVENT

05A4: 14          inc  d
05A5: C3 38 00    jp   ADD_DE_TO_EVENT

ONE_PLAYER_GAME:
05A8: 3A 30 E0    ld   a,(NUM_CREDITS)	; Reduce credits by one
05AB: D6 01       sub  $01
05AD: 27          daa
05AE: 32 30 E0    ld   (NUM_CREDITS),a	; save back (decimal only)
05B1: AF          xor  a
05B2: 32 1A E0    ld   (TWO_PLAYER_FLAG),a	; Single player game
05B5: C3 C9 05    jp   PLAYER_GAME_ON

TWO_PLAYER_GAME:
05B8: 3A 30 E0    ld   a,(NUM_CREDITS)	; Check credits for two players
05BB: FE 01       cp   $01
05BD: C8          ret  z	; only one, sorry cheap skate pay more
05BE: D6 02       sub  $02	; two credits for two player mode
05C0: 27          daa
05C1: 32 30 E0    ld   (NUM_CREDITS),a	; save
05C4: 3E 01       ld   a,$01
05C6: 32 1A E0    ld   (TWO_PLAYER_FLAG),a	; now we're 1 and 2UP oooo errr

PLAYER_GAME_ON:
05C9: AF          xor  a
05CA: 32 19 E0    ld   (PLAYER_UP),a	; first player first
05CD: 32 01 E0    ld   (GAME_STATUS2),a	; Status 2 clear
05D0: 3E 03       ld   a,$03
05D2: 32 00 E0    ld   (GAME_STATUS1),a	; Now set system for Playing game mode
05D5: 16 09       ld   d,$09
05D7: C3 38 00    jp   ADD_DE_TO_EVENT

05DA: CD B7 03    call CLEAR_SPRITES
05DD: 16 09       ld   d,$09
05DF: FF          rst  ADD_DE_TO_EVENT
05E0: 16 04       ld   d,$04
05E2: FF          rst  ADD_DE_TO_EVENT
05E3: CD 39 05    call COPYRIGHT_TEXT
05E6: 16 08       ld   d,$08
05E8: FF          rst  ADD_DE_TO_EVENT
05E9: 11 0A 00    ld   de,$000A
05EC: FF          rst  ADD_DE_TO_EVENT
05ED: C3 FC 05    jp   ADVANCE_STATUS2

05F0: 3A 30 E0    ld   a,(NUM_CREDITS)
05F3: 3D          dec  a
05F4: C8          ret  z
05F5: 11 09 00    ld   de,$0009
05F8: FF          rst  ADD_DE_TO_EVENT
05F9: C3 FC 05    jp   ADVANCE_STATUS2

				  ; Used many times inside code to just advance the game status2
ADVANCE_STATUS2:
05FC: 21 01 E0    ld   hl,GAME_STATUS2	; This when you press fire at intro screen
05FF: 34          inc  (hl)	; put status to 1
0600: C9          ret

END_STARTUP_SCREEN:
0601: 21 00 E0    ld   hl,GAME_STATUS1	; Increase Staus1
0604: 34          inc  (hl)
0605: 2C          inc  l
0606: 36 00       ld   (hl),$00	; Zero out status2
0608: C9          ret

		; Clear Forground chraracter screen, but Leave alone the top two line
		; So 1UP TOP SCORE and the score numbers are left. (2UP if 2 players of course!)
CLEAR_INFO_DISPLAY:
0609: 21 40 D0    ld   hl,$D040	; Start of the memory
060C: 0E 1C       ld   c,$1C	; 28 characters this way
060E: 06 1E       ld   b,$1E	; and 30 this way
0610: 36 20       ld   (hl),$20	; Space or shall we call it Blank
0612: CB D4       set  2,h
0614: 36 00       ld   (hl),$00	; Zap the colour attributes also
0616: CB 94       res  2,h	; point back to RAM
0618: 2C          inc  l	; Add 1
0619: 10 F5       djnz $0610
061B: 23          inc  hl	; skip one line
061C: 23          inc  hl	; and skip another
061D: 0D          dec  c	; big loopy
061E: 20 EE       jr   nz,$060E
0620: C9          ret

JUMP_START3:
0621: 3A 01 E0    ld   a,(GAME_STATUS2)
0624: F7          rst  JUMP_TABLE	; Jump table from count a

		dw      $0646   ; Game Status 0
		dw      $06dd   ; Game Status 1
		dw      $0769   ; Game Status 2
		dw      $07cd   ; Game Status 3
		dw      $07fc   ; Game Status 4
		dw      LEVEL_COMPLETED		;$094c Game Status 5
		dw      $0a6d   ; Game Status 6
		dw      $0ceb   ; Game Status 7
		dw      $0d1c   ; Game Status 8
		dw      $0d73   ; Game Status 9
		dw      $0df7   ; Game Status A

CLEAR_SCORE:
063B: 06 07       ld   b,$07	; Clear Player score values from display area
063D: 11 20 00    ld   de,$0020	; each position is 32 byte (screen rotated remember!)
0640: 36 20       ld   (hl),$20	; this is blank
0642: 19          add  hl,de	; next character
0643: 10 FB       djnz $0640	; max of 7 characters
0645: C9          ret

0646: 11 02 01    ld   de,$0102
0649: FF          rst  ADD_DE_TO_EVENT
064A: 21 91 EE    ld   hl,PLAYER1_SCORE	; Scores for player1 and player 2 3 bytes each cleared
064D: 06 06       ld   b,$06
064F: 36 00       ld   (hl),$00
0651: 2C          inc  l
0652: 10 FB       djnz $064F
0654: 21 5E D0    ld   hl,$D05E	; x=02, y=01
0657: CD 3B 06    call CLEAR_SCORE	; 1UP player score wipe
065A: 21 FE D2    ld   hl,$D2FE	; x=23, y=01
065D: CD 3B 06    call CLEAR_SCORE	; 2UP player score wipe
0660: 11 01 00    ld   de,$0001
0663: FF          rst  ADD_DE_TO_EVENT
0664: CD B3 9C    call SHOW_PLAYER_SCORE
0667: 3A 24 E0    ld   a,(NUM_LIVES)
066A: 32 C0 ED    ld   (PLAYER1_DATA),a	; player 1 lives
066D: 32 C1 ED    ld   (PLAYER1_DATA+1),a	; player 2 lives (set regardless of number of players
0670: 3E 06       ld   a,$06
0672: 32 C8 ED    ld   ($EDC8),a	; No idea what's this for, no references found
0675: 3A 26 E0    ld   a,(DIFFICULTY_LEVEL)
0678: A7          and  a
0679: 28 54       jr   z,$06CF
067B: 6F          ld   l,a
067C: 26 00       ld   h,$00
067E: 29          add  hl,hl
067F: 29          add  hl,hl
0680: 29          add  hl,hl
0681: 29          add  hl,hl
0682: 7C          ld   a,h
0683: 32 C5 ED    ld   ($EDC5),a
0686: 7D          ld   a,l
0687: 32 C6 ED    ld   ($EDC6),a
068A: 3E 00       ld   a,$00
068C: 32 C7 ED    ld   ($EDC7),a
068F: 3A 27 E0    ld   a,(STARTING_AREA)	; Get starting pointers for new game area
0692: 21 D5 06    ld   hl,LEVEL_START_TABLE
0695: EF          rst	INDEX_ED_AT_2A_PLUS_HL
0696: 63          ld   h,e
0697: 2E 00       ld   l,$00
0699: 22 C2 ED    ld   ($EDC2),hl
069C: 7A          ld   a,d
069D: 32 C9 ED    ld   ($EDC9),a
06A0: 32 C4 ED    ld   ($EDC4),a
06A3: 3A 1A E0    ld   a,(TWO_PLAYER_FLAG)
06A6: A7          and  a
06A7: 28 12       jr   z,$06BB
06A9: CD C8 9C    call SHOW_PLAYER2_SCORE
06AC: 11 02 00    ld   de,$0002
06AF: FF          rst  ADD_DE_TO_EVENT
06B0: 21 C0 ED    ld   hl,PLAYER1_DATA
06B3: 11 E0 ED    ld   de,PLAYER2_DATA
06B6: 01 20 00    ld   bc,$0020
06B9: ED B0       ldir
06BB: CD 19 98    call $9819
06BE: 3E 60       ld   a,$60
06C0: 32 47 E0    ld   (COUNTDOWN_TIMER),a
06C3: CD 92 A7    call CLEAR_BACKGROUND
06C6: CD B7 03    call CLEAR_SPRITES
06C9: CD C0 86    call SFX_INTRO
06CC: C3 FC 05    jp   ADVANCE_STATUS2
06CF: 21 90 99    ld   hl,$9990
06D2: C3 82 06    jp   $0682


; Four starting pairs selected during player setup. Raw data order.
LEVEL_START_TABLE:
06D5:   db  $00,$00
06D7:   db  $10,$02
06D9:   db  $40,$04
06DB:   db  $50,$06

06DD: CD B7 03    call CLEAR_SPRITES
06E0: AF          xor  a
06E1: 32 9F E0    ld   (AREA_END),a
06E4: CD 34 07    call CLEAR_SPRITE_TABLES
06E7: CD C2 08    call SETUP_PLAYER_DATA
06EA: 11 A0 ED    ld   de,PLAYER_LIVES
06ED: 01 20 00    ld   bc,$0020
06F0: ED B0       ldir
06F2: CD 9B 07    call $079B
06F5: 16 09       ld   d,$09
06F7: FF          rst  ADD_DE_TO_EVENT
06F8: 16 0A       ld   d,$0A
06FA: FF          rst  ADD_DE_TO_EVENT
06FB: 16 0D       ld   d,$0D
06FD: FF          rst  ADD_DE_TO_EVENT
06FE: 3A A8 ED    ld   a,(NUM_GRENADES)	; read NUM_GRENADES
0701: FE 06       cp   $06
0703: 30 05       jr   nc,$070A
0705: 3E 06       ld   a,$06
0707: 32 A8 ED    ld   (NUM_GRENADES),a	; update NUM_GRENADES
070A: 16 0B       ld   d,$0B
070C: FF          rst  ADD_DE_TO_EVENT
070D: CD 8E A5    call UPDATE_OVERLAY_OBJECTS
0710: 3A A1 ED    ld   a,($EDA1)	; seems always is a zero kind of pointless
0713: A7          and  a
0714: 20 0B       jr   nz,$0721
0716: 3E C0       ld   a,$C0	; 3 second timer
0718: 32 47 E0    ld   (COUNTDOWN_TIMER),a
071B: CD 27 07    call $0727
071E: C3 FC 05    jp   ADVANCE_STATUS2

0721: CD C0 86    call SFX_INTRO	; Intro Music
0724: C3 FC 05    jp   ADVANCE_STATUS2
0727: 3A A9 ED    ld   a,(AREAS_COMPLETED)
072A: E6 03       and  $03
072C: FE 03       cp   $03
072E: C2 CA 86    jp   nz,SFX_INTRO_ON
0731: C3 DE 86    jp   SFX_AREA4PLUS

CLEAR_SPRITE_TABLES:
0734: 21 00 E6    ld   hl,ENEMY_SPRITES
0737: 11 01 E6    ld   de,ENEMY_SPRITES+1
073A: 01 FF 00    ld   bc,$00FF
073D: 36 00       ld   (hl),$00
073F: ED B0       ldir
0741: 21 C0 E2    ld   hl,ENEMY_BULLETS
0744: 11 C1 E2    ld   de,ENEMY_BULLETS+1
0747: 01 FF 00    ld   bc,$00FF
074A: 36 00       ld   (hl),$00
074C: ED B0       ldir
074E: 21 00 E5    ld   hl,BACKGROUND_ITEMS
0751: 11 01 E5    ld   de,BACKGROUND_ITEMS+1
0754: 01 FF 00    ld   bc,$00FF
0757: 36 00       ld   (hl),$00
0759: ED B0       ldir
075B: 21 00 E8    ld   hl,TREE_ROCK_SPRITES
075E: 11 01 E8    ld   de,TREE_ROCK_SPRITES+1
0761: 01 8F 00    ld   bc,$008F
0764: 36 00       ld   (hl),$00
0766: ED B0       ldir
0768: C9          ret

0769: 3A A1 ED    ld   a,($EDA1)
076C: A7          and  a
076D: 20 1C       jr   nz,$078B
076F: 21 47 E0    ld   hl,COUNTDOWN_TIMER
0772: 35          dec  (hl)
0773: C2 A9 07    jp   nz,$07A9
0776: 16 09       ld   d,$09
0778: FF          rst  ADD_DE_TO_EVENT
0779: 16 0A       ld   d,$0A
077B: FF          rst  ADD_DE_TO_EVENT
077C: 16 0B       ld   d,$0B
077E: FF          rst  ADD_DE_TO_EVENT
077F: 16 0D       ld   d,$0D
0781: FF          rst  ADD_DE_TO_EVENT
0782: CD 06 89    call $8906
0785: 3E 04       ld   a,$04
0787: 32 01 E0    ld   (GAME_STATUS2),a
078A: C9          ret

078B: 21 A1 ED    ld   hl,$EDA1
078E: 36 00       ld   (hl),$00
0790: 3E 60       ld   a,$60	; 1.6 Seconds timer!
0792: 32 47 E0    ld   (COUNTDOWN_TIMER),a
0795: CD BC A9    call $A9BC
0798: C3 FC 05    jp   ADVANCE_STATUS2

079B: 3A 25 E0    ld   a,(IS_CABINET_UPRIGHT)
079E: A7          and  a
079F: C0          ret  nz
07A0: 3A 19 E0    ld   a,(PLAYER_UP)
07A3: E6 01       and  $01
07A5: 32 39 E0    ld   (IS_SCREEN_YFLIPPED),a
07A8: C9          ret

07A9: 11 0D 00    ld   de,$000D
07AC: FF          rst  ADD_DE_TO_EVENT
07AD: 3A 02 E0    ld   a,(FRAME_SYNC)
07B0: 47          ld   b,a
07B1: E6 0F       and  $0F
07B3: C0          ret  nz
07B4: 78          ld   a,b
07B5: 0F          rrca
07B6: 0F          rrca
07B7: 0F          rrca
07B8: 0F          rrca
07B9: E6 01       and  $01
07BB: 57          ld   d,a
07BC: 3A 19 E0    ld   a,(PLAYER_UP)
07BF: E6 01       and  $01
07C1: C6 0B       add  a,$0B
07C3: 5F          ld   e,a
07C4: FF          rst  ADD_DE_TO_EVENT
07C5: 16 0D       ld   d,$0D
07C7: FF          rst  ADD_DE_TO_EVENT
07C8: 16 0B       ld   d,$0B
07CA: C3 38 00    jp   ADD_DE_TO_EVENT
07CD: 3A 47 E0    ld   a,(COUNTDOWN_TIMER)
07D0: A7          and  a
07D1: 28 15       jr   z,$07E8
07D3: CD A9 07    call $07A9
07D6: 21 47 E0    ld   hl,COUNTDOWN_TIMER
07D9: 35          dec  (hl)
07DA: 20 0C       jr   nz,$07E8
07DC: 16 09       ld   d,$09
07DE: FF          rst  ADD_DE_TO_EVENT
07DF: 16 0A       ld   d,$0A
07E1: FF          rst  ADD_DE_TO_EVENT
07E2: 16 0B       ld   d,$0B
07E4: FF          rst  ADD_DE_TO_EVENT
07E5: 16 0D       ld   d,$0D
07E7: FF          rst  ADD_DE_TO_EVENT
07E8: CD 03 AA    call $AA03
07EB: 3A 60 E1    ld   a,(HELICOPTER_DATA)
07EE: A7          and  a
07EF: C0          ret  nz
07F0: 32 20 E4    ld   ($E420),a
07F3: 32 BC E0    ld   ($E0BC),a
07F6: CD 06 89    call $8906
07F9: C3 FC 05    jp   ADVANCE_STATUS2
07FC: CD A9 9F    call $9FA9
07FF: CD 09 9F    call $9F09
0802: CD 39 89    call $8939
0805: CD 2F 27    call $272F
0808: CD EF 97    call $97EF
080B: CD 9E 0F    call $0F9E
080E: CD 1D 93    call $931D
0811: CD 93 8E    call $8E93
0814: CD 95 AE    call $AE95
0817: 3A 00 E1    ld   a,(PLAYER_DATA)
081A: A7          and  a
081B: 28 4F       jr   z,$086C
081D: 3A A1 E0    ld   a,(COMPLETED_AREA_TIMER)
0820: A7          and  a
0821: C2 FC 05    jp   nz,ADVANCE_STATUS2
0824: 3A 9F E0    ld   a,(AREA_END)
0827: A7          and  a
0828: 20 24       jr   nz,$084E
082A: 3A 5C E0    ld   a,(MAP_OFFSET_H)
082D: A7          and  a
082E: C0          ret  nz
082F: 3A 5B E0    ld   a,(MAP_OFFSET)
0832: 3C          inc  a
0833: E6 7F       and  $7F
0835: C8          ret  z
0836: 47          ld   b,a
0837: E6 07       and  $07
0839: C0          ret  nz
083A: 3E 01       ld   a,$01	; Got to the ending of level
083C: 32 9F E0    ld   (AREA_END),a
083F: 3D          dec  a
0840: 32 1A E1    ld   ($E11A),a

; Initialise a quota of 16 scripted admissions. The physical infantry pool still has eight slots.
0843: 3E 10       ld   a,$10	; now fight until this lot has depleted
0845: 32 A0 E0    ld   (ENDING_ENEMIES),a
0848: CD A2 86    call SFX_STOP_SIREN	; Seem to just the siren when goto end of level ready to battle
084B: C3 D9 86    jp   SFX_RUMBLE

; Wait for both the quota and the remaining infantry. The gate walk continues at $875B.
084E: 3A 1A E1    ld   a,($E11A)
0851: A7          and  a
0852: C0          ret  nz
0853: 3A A0 E0    ld   a,(ENDING_ENEMIES)	; all out of the ending Area
0856: A7          and  a
0857: C0          ret  nz
0858: 3A 55 E0    ld   a,(ENEMY_SPRITE_COUNT)	; and check when all are out of tables
085B: A7          and  a
085C: C0          ret  nz
085D: 3C          inc  a	; make 1
085E: 32 1A E1    ld   ($E11A),a	; now set close of the gates
0861: 3E C0       ld   a,$C0
0863: 32 1C E1    ld   ($E11C),a
0866: CD BB 86    call SFX_STOP_MUS
0869: C3 E8 86    jp   SFX_CLEARED
086C: 21 A0 ED    ld   hl,PLAYER_LIVES
086F: 35          dec  (hl)
0870: 28 2A       jr   z,$089C
0872: CD CF 08    call $08CF
0875: CD C2 08    call SETUP_PLAYER_DATA
0878: EB          ex   de,hl
0879: 21 A0 ED    ld   hl,PLAYER_LIVES
087C: 01 20 00    ld   bc,$0020
087F: ED B0       ldir
0881: 3A 1A E0    ld   a,(TWO_PLAYER_FLAG)
0884: A7          and  a
0885: 28 0F       jr   z,$0896
0887: 21 19 E0    ld   hl,PLAYER_UP
088A: 34          inc  (hl)
088B: CD C2 08    call SETUP_PLAYER_DATA
088E: 7E          ld   a,(hl)
088F: A7          and  a
0890: 20 04       jr   nz,$0896
0892: 21 19 E0    ld   hl,PLAYER_UP
0895: 34          inc  (hl)
0896: 3E 01       ld   a,$01
0898: 32 01 E0    ld   (GAME_STATUS2),a
089B: C9          ret

089C: 11 0E 00    ld   de,$000E
089F: FF          rst  ADD_DE_TO_EVENT
08A0: 3A 19 E0    ld   a,(PLAYER_UP)
08A3: E6 01       and  $01
08A5: C6 0B       add  a,$0B
08A7: 5F          ld   e,a
08A8: FF          rst  ADD_DE_TO_EVENT
08A9: CD C2 08    call SETUP_PLAYER_DATA
08AC: 36 00       ld   (hl),$00
08AE: CD 3D 86    call SFX_STOP_SFX
08B1: CD BB 86    call SFX_STOP_MUS
08B4: CD F2 86    call SFX_GAMEOVER
08B7: 3E B4       ld   a,$B4
08B9: 32 47 E0    ld   (COUNTDOWN_TIMER),a
08BC: 3E 08       ld   a,$08
08BE: 32 01 E0    ld   (GAME_STATUS2),a
08C1: C9          ret

SETUP_PLAYER_DATA:
08C2: 21 C0 ED    ld   hl,PLAYER1_DATA	; Player 1 values
08C5: 3A 19 E0    ld   a,(PLAYER_UP)	; check is it's player 2 playing
08C8: E6 01       and  $01
08CA: C8          ret  z	; return if 0
08CB: 21 E0 ED    ld   hl,PLAYER2_DATA	; otherwise point to player 2 values
08CE: C9          ret

		; This resets the map offsets to a pre-set location offset

08CF: DD 21 FC 08 ld   ix,START_TABLE	; level number start offsets
08D3: ED 5B A2 ED ld   de,(MAP_OFFSET_HIGH)
08D7: 01 02 00    ld   bc,$0002	; 2 bytes / entry
08DA: 21 00 00    ld   hl,$0000
08DD: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl	; clear out
08E0: DD 66 01    ld   h,(ix+$01)	; hi
08E3: DD 6E 00    ld   l,(ix+$00)	; low
08E6: A7          and  a	; sec carry flag?
08E7: ED 52       sbc  hl,de	; subtract from offset table
08E9: 30 09       jr   nc,$08F4	; negative then reached where need go
08EB: 19          add  hl,de	; add back
08EC: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl	; save
08EF: DD 09       add  ix,bc	; advance on
08F1: C3 E0 08    jp   $08E0	; try another value
08F4: 7C          ld   a,h
08F5: B5          or   l
08F6: C0          ret  nz
08F7: 19          add  hl,de	; add back subtraction
08F8: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl	; save it then.
08FB: C9          ret


; Restart scroll positions. The repeated $0300 is present on the board. See $08D3.
START_TABLE:
08FC:   dw  $0000   ; checkpoint 00
08FE:   dw  $0180   ; checkpoint 01
0900:   dw  $0300   ; checkpoint 02
0902:   dw  $0300   ; checkpoint 03
0904:   dw  $04C0   ; checkpoint 04
0906:   dw  $0640   ; checkpoint 05
0908:   dw  $0800   ; checkpoint 06
090A:   dw  $0980   ; checkpoint 07
090C:   dw  $0AC0   ; checkpoint 08
090E:   dw  $0C80   ; checkpoint 09
0910:   dw  $0E00   ; checkpoint 10
0912:   dw  $1000   ; checkpoint 11
0914:   dw  $11C0   ; checkpoint 12
0916:   dw  $1480   ; checkpoint 13
0918:   dw  $1600   ; checkpoint 14
091A:   dw  $1800   ; checkpoint 15
091C:   dw  $1980   ; checkpoint 16
091E:   dw  $1B40   ; checkpoint 17
0920:   dw  $1D40   ; checkpoint 18
0922:   dw  $1E40   ; checkpoint 19
0924:   dw  $4000   ; checkpoint 20
0926:   dw  $41C0   ; checkpoint 21
0928:   dw  $4300   ; checkpoint 22
092A:   dw  $4480   ; checkpoint 23
092C:   dw  $45C0   ; checkpoint 24
092E:   dw  $4800   ; checkpoint 25
0930:   dw  $4980   ; checkpoint 26
0932:   dw  $4B00   ; checkpoint 27
0934:   dw  $4C80   ; checkpoint 28
0936:   dw  $4DC0   ; checkpoint 29
0938:   dw  $5000   ; checkpoint 30
093A:   dw  $51C0   ; checkpoint 31
093C:   dw  $52C0   ; checkpoint 32
093E:   dw  $5480   ; checkpoint 33
0940:   dw  $5640   ; checkpoint 34
0942:   dw  $5800   ; checkpoint 35
0944:   dw  $5900   ; checkpoint 36
0946:   dw  $5AC0   ; checkpoint 37
0948:   dw  $5CC0   ; checkpoint 38
094A:   dw  $5E40   ; checkpoint 39

LEVEL_COMPLETED:
094C: CD 6B 09    call $096B
094F: CD 49 0E    call SHOW_AREA_COMPLETED
0952: AF          xor  a
0953: 32 9F E0    ld   (AREA_END),a
0956: 3E 69       ld   a,$69	; Countdown for the splash screen
0958: 32 A1 E0    ld   (COMPLETED_AREA_TIMER),a
095B: 3A A9 ED    ld   a,(AREAS_COMPLETED)
095E: E6 03       and  $03
0960: FE 03       cp   $03
0962: C2 FC 05    jp   nz,ADVANCE_STATUS2
0965: CD ED 86    call SFX_HIGHSCORE
0968: C3 FC 05    jp   ADVANCE_STATUS2

096B: CD B7 03    call CLEAR_SPRITES
096E: 3A A9 ED    ld   a,(AREAS_COMPLETED)
0971: E6 03       and  $03
0973: FE 03       cp   $03
0975: 28 0B       jr   z,$0982
0977: CD 92 A7    call CLEAR_BACKGROUND
097A: 3E 01       ld   a,$01
097C: 32 0B C8    ld   (Y-SCROLL-HI),a
097F: C3 90 09    jp   $0990

0982: 21 80 02    ld   hl,$0280
0985: 22 B5 E0    ld   ($E0B5),hl
0988: 3E 00       ld   a,$00
098A: 32 B7 E0    ld   ($E0B7),a
098D: C3 67 A8    jp	HELICOPTER_RIDE	; $A867

0990: 3A A9 ED    ld   a,(AREAS_COMPLETED)
0993: E6 07       and  $07
0995: 21 B5 09    ld   hl,$09B5
0998: EF          rst  $28
0999: 21 96 DA    ld   hl,$DA96	; x=84, y=09
099C: 0E 03       ld   c,$03	; 3 across
099E: 06 04       ld   b,$04	; 4 down 24 bytes in total for each table entry
09A0: 1A          ld   a,(de)
09A1: 13          inc  de
09A2: 77          ld   (hl),a
09A3: 1A          ld   a,(de)
09A4: CB D4       set  2,h
09A6: 77          ld   (hl),a
09A7: CB 94       res  2,h
09A9: 23          inc  hl
09AA: 13          inc  de
09AB: 10 F3       djnz $09A0
09AD: 0D          dec  c
09AE: C8          ret  z

09AF: 3E 1C       ld   a,$1C
09B1: DF          rst	ADD_A_TO_HL
09B2: C3 9E 09    jp   $099E


; Area index selects a picture. $0999 copies three runs of four tile/attribute pairs.
; Upright rows run left to right, bottom to top. The rest of the layer uses $F8, attribute zero.
CLEAR_PICTURE_PTRS:
09B5:   dw  $09C5   ; Area 1
09B7:   dw  $09DD   ; Area 2
09B9:   dw  $09F5   ; Area 3
09BB:   dw  $09F5   ; Area 4
09BD:   dw  $0A0D   ; Area 5
09BF:   dw  $0A25   ; Area 6
09C1:   dw  $0A3D   ; Area 7
09C3:   dw  $0A3D   ; Area 8

CLEAR_BG_09C5:
09C5:   db  $70,$C5,$71,$C5,$72,$C5,$F8,$00   ; $DA96 bottom
09CD:   db  $F8,$00,$69,$C5,$6A,$C5,$F8,$00   ; $DAB6 middle
09D5:   db  $F8,$00,$F8,$00,$62,$C5,$63,$C5   ; $DAD6 top

CLEAR_BG_09DD:
09DD:   db  $F8,$00,$73,$C5,$74,$C5,$F8,$00   ; $DA96 bottom
09E5:   db  $F8,$00,$6B,$C5,$6C,$C5,$F8,$00   ; $DAB6 middle
09ED:   db  $F8,$00,$73,$C5,$64,$C5,$F8,$00   ; $DAD6 top

CLEAR_BG_09F5:
09F5:   db  $F8,$00,$6D,$C5,$6E,$C5,$F8,$00   ; $DA96 bottom
09FD:   db  $F8,$00,$65,$C5,$66,$C5,$F8,$00   ; $DAB6 middle
0A05:   db  $F8,$00,$F8,$00,$F8,$00,$F8,$00   ; $DAD6 top

CLEAR_BG_0A0D:
0A0D:   db  $F8,$00,$D8,$C5,$D0,$C5,$F8,$00   ; $DA96 bottom
0A15:   db  $F8,$00,$F8,$00,$C8,$C5,$F8,$00   ; $DAB6 middle
0A1D:   db  $F8,$00,$F8,$00,$C0,$C5,$F8,$00   ; $DAD6 top

CLEAR_BG_0A25:
0A25:   db  $C9,$C5,$D0,$C5,$D0,$E5,$C9,$E5   ; $DA96 bottom
0A2D:   db  $C1,$C5,$F8,$00,$F8,$00,$C1,$E5   ; $DAB6 middle
0A35:   db  $F8,$00,$F8,$00,$C0,$C5,$F8,$00   ; $DAD6 top

CLEAR_BG_0A3D:
0A3D:   db  $F8,$00,$6D,$C5,$6E,$C5,$F8,$00   ; $DA96 bottom
0A45:   db  $F8,$00,$F8,$00,$66,$C5,$F8,$00   ; $DAB6 middle
0A4D:   db  $F8,$00,$F8,$00,$F8,$00,$F8,$00   ; $DAD6 top

CLEAR_BG_0A55:
0A55:   db  $F8,$00,$F8,$00,$F8,$00,$F8,$00   ; $DA96 bottom
0A5D:   db  $F8,$00,$F8,$00,$F8,$00,$F8,$00   ; $DAB6 middle
0A65:   db  $F8,$00,$F8,$00,$F8,$00,$F8,$00   ; $DAD6 top

0A6D: CD 60 0E    call MESSAGE_UPDATE
0A70: 3A A9 ED    ld   a,(AREAS_COMPLETED)
0A73: E6 03       and  $03
0A75: FE 03       cp   $03
0A77: C2 E6 0A    jp   nz,$0AE6
0A7A: 3A 00 E1    ld   a,(PLAYER_DATA)
0A7D: A7          and  a
0A7E: C4 A6 88    call nz,$88A6
0A81: CD A8 A8    call $A8A8
0A84: 3A 60 E1    ld   a,(HELICOPTER_DATA)
0A87: A7          and  a
0A88: CA 15 0B    jp   z,$0B15
0A8B: 3A B7 E0    ld   a,($E0B7)
0A8E: 3D          dec  a
0A8F: C0          ret  nz
0A90: 2A B5 E0    ld   hl,($E0B5)
0A93: 2B          dec  hl
0A94: 7C          ld   a,h
0A95: B5          or   l
0A96: 22 B5 E0    ld   ($E0B5),hl
0A99: 28 2C       jr   z,$0AC7
0A9B: CD AA 0A    call $0AAA
0A9E: 21 00 01    ld   hl,$0100
0AA1: 22 57 E0    ld   ($E057),hl
0AA4: CD 09 9F    call $9F09
0AA7: C3 09 9F    jp   $9F09

0AAA: 3A 02 E0    ld   a,(FRAME_SYNC)
0AAD: 47          ld   b,a
0AAE: E6 1F       and  $1F
0AB0: C0          ret  nz
0AB1: 3A A9 ED    ld   a,(AREAS_COMPLETED)
0AB4: 0F          rrca
0AB5: E6 02       and  $02
0AB7: 1E 27       ld   e,$27
0AB9: 83          add  a,e
0ABA: 5F          ld   e,a
0ABB: 16 00       ld   d,$00
0ABD: CB 68       bit  5,b
0ABF: CA C3 0A    jp   z,$0AC3
0AC2: 14          inc  d
0AC3: FF          rst  ADD_DE_TO_EVENT

0AC4: 1C          inc  e
0AC5: FF          rst  ADD_DE_TO_EVENT
0AC6: C9          ret
0AC7: 3E 02       ld   a,$02
0AC9: 32 B7 E0    ld   ($E0B7),a
0ACC: AF          xor  a
0ACD: 32 47 E0    ld   (COUNTDOWN_TIMER),a
0AD0: 32 A1 E0    ld   (COMPLETED_AREA_TIMER),a
0AD3: 21 00 40    ld   hl,TREES_ROCKS_TABLE	; Trees and rocks
0AD6: 3A 5B E0    ld   a,(MAP_OFFSET)
0AD9: 84          add  a,h
0ADA: E6 40       and  $40
0ADC: 67          ld   h,a
0ADD: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl
0AE0: CD 34 07    call CLEAR_SPRITE_TABLES
0AE3: C3 8E A5    jp   UPDATE_OVERLAY_OBJECTS
0AE6: FD 21 38 FF ld   iy,PLAYER_SPRITE
0AEA: CD 28 0B    call $0B28
0AED: 3A A1 E0    ld   a,(COMPLETED_AREA_TIMER)
0AF0: A7          and  a
0AF1: C0          ret  nz
0AF2: AF          xor  a
0AF3: 32 46 FF    ld   ($FF46),a
0AF6: 11 C9 0B    ld   de,$0BC9
0AF9: CD 86 0B    call $0B86
0AFC: 11 55 0A    ld   de,$0A55
0AFF: CD 99 09    call $0999
0B02: CD B7 03    call CLEAR_SPRITES
0B05: 2A A2 ED    ld   hl,(MAP_OFFSET_HIGH)
0B08: 11 00 01    ld   de,$0100	; Advance level map offset by $100 ie next Area
0B0B: 19          add  hl,de
0B0C: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl	; save new pointer
0B0F: CD 34 07    call CLEAR_SPRITE_TABLES
0B12: CD 8E A5    call UPDATE_OVERLAY_OBJECTS
0B15: 21 A9 ED    ld   hl,AREAS_COMPLETED	; How many we completed?
0B18: 34          inc  (hl)	; well looks like we done another one. Yah!
0B19: 16 09       ld   d,$09
0B1B: FF          rst  ADD_DE_TO_EVENT
0B1C: 16 0D       ld   d,$0D
0B1E: FF          rst  ADD_DE_TO_EVENT
0B1F: 16 0A       ld   d,$0A
0B21: FF          rst  ADD_DE_TO_EVENT
0B22: 16 0B       ld   d,$0B
0B24: FF          rst  ADD_DE_TO_EVENT
0B25: C3 FC 05    jp   ADVANCE_STATUS2
0B28: CD 36 0B    call $0B36
0B2B: 3A 02 E0    ld   a,(FRAME_SYNC)
0B2E: E6 03       and  $03
0B30: C0          ret  nz
0B31: 21 A1 E0    ld   hl,COMPLETED_AREA_TIMER
0B34: 35          dec  (hl)
0B35: C0          ret  nz

; Read eight-frame pointer list from $0BDD. $0BD1 and $0BD7 are anchors for the display routines.
0B36: 3A A9 ED    ld   a,(AREAS_COMPLETED)
0B39: E6 07       and  $07
0B3B: 21 DD 0B    ld   hl,$0BDD
0B3E: EF          rst  $28	; call MULTIPLY_A_BY_2_ADD_TO_HL_LOAD_DE_FROM_HL
0B3F: EB          ex   de,hl
0B40: 3A 02 E0    ld   a,(FRAME_SYNC)
0B43: 0F          rrca
0B44: 0F          rrca
0B45: 0F          rrca
0B46: 0F          rrca
0B47: E6 0F       and  $0F
0B49: 32 A2 E0    ld   ($E0A2),a
0B4C: 0F          rrca
0B4D: E6 07       and  $07
0B4F: DD 21 D1 0B ld   ix,$0BD1
0B53: EF          rst  $28	; call MULTIPLY_A_BY_2_ADD_TO_HL_LOAD_DE_FROM_HL
0B54: CD 88 2B    call HW_SPRITE_UPDATER
0B57: 3A A9 ED    ld   a,(AREAS_COMPLETED)
0B5A: E6 07       and  $07
0B5C: 28 21       jr   z,$0B7F
0B5E: FE 04       cp   $04
0B60: 28 03       jr   z,$0B65
0B62: FE 05       cp   $05
0B64: C0          ret  nz
0B65: DD 21 D7 0B ld   ix,$0BD7
0B69: 3A 02 E0    ld   a,(FRAME_SYNC)
0B6C: 0F          rrca
0B6D: 0F          rrca
0B6E: E6 03       and  $03
0B70: 21 77 0B    ld   hl,$0B77
0B73: EF          rst	INDEX_ED_AT_2A_PLUS_HL

0B74: C3 D8 1C    jp   SPRITE_UPDATE_DE


0B77: 		db	$73,$80,$74,$80,$7c,$80,$74,$88


0B7F: 21 A1 0B    ld   hl,$0BA1
0B82: 3A A2 E0    ld   a,($E0A2)
0B85: EF          rst	INDEX_ED_AT_2A_PLUS_HL
0B86: 21 CF D1    ld   hl,$D1CF
0B89: 0E 02       ld   c,$02	; display a 2x2 block
0B8B: 06 02       ld   b,$02
0B8D: 1A          ld   a,(de)
0B8E: 77          ld   (hl),a
0B8F: CB D4       set  2,h
0B91: 36 0F       ld   (hl),$0F
0B93: CB 94       res  2,h
0B95: 13          inc  de
0B96: 2B          dec  hl
0B97: 10 F4       djnz $0B8D
0B99: 0D          dec  c
0B9A: C8          ret  z
0B9B: 3E 22       ld   a,$22
0B9D: DF          rst	ADD_A_TO_HL
0B9E: C3 8B 0B    jp   $0B8B


; Area 1 cycles four character cells at $D1CF. $0B36 uses separate sprite anchors.
; The six bytes at each anchor are read as object fields. X is +3 and Y is +5.
CLEAR_CHAR_PTRS:
0BA1:   dw  $0BC1,$0BC5,$0BC1,$0BC5,$0BC1,$0BC5,$0BC1,$0BC5   ; phases 0-7
0BB1:   dw  $0BC9,$0BC9,$0BC1,$0BC5,$0BC1,$0BC5,$0BC1,$0BCD   ; phases 8-15
0BC1:   db  $A9,$B9,$AF,$AF
0BC5:   db  $AA,$BA,$AF,$AF
0BC9:   db  $AF,$AF,$AF,$AF
0BCD:   db  $AF,$AB,$AF,$AC

CLEAR_ACTOR_ANCHORS:
0BD1:   db  $00,$00,$00,$70,$00,$60   ; main actor ($70,$60)
0BD7:   db  $00,$00,$00,$78,$00,$48   ; extra animation in Areas 5 and 6 ($78,$48)

CLEAR_ACTOR_PTRS:
0BDD:   dw  $0BED   ; Area 1 -> eight frame pointers
0BDF:   dw  $0C0D   ; Area 2 -> eight frame pointers
0BE1:   dw  $0C3B   ; Area 3 -> eight frame pointers
0BE3:   dw  $0C3B   ; Area 4 -> eight frame pointers
0BE5:   dw  $0C73   ; Area 5 -> eight frame pointers
0BE7:   dw  $0C97   ; Area 6 -> eight frame pointers
0BE9:   dw  $0CBF   ; Area 7 -> eight frame pointers
0BEB:   dw  $0CBF   ; Area 8 -> eight frame pointers
0BED:   dw  $0BFD,$0BFD,$0BFD,$0BFD,$0C05,$0BFD,$0BFD,$0BFD   ; Area 1, frame counter bits 5-7

0bfd:	db	$03, $80, $01, $94, $11, $95, $00, $9c
0c05:	db	$03, $80, $01, $80, $11, $81, $00, $88


0c0d:	dw	$0c31
0c0f:	dw	$0c31
0c11:	dw	$0c31
0c13:	dw	$0c1d
0c15:	dw	$0c27
0c17:	dw	$0c1d
0c19:	dw	$0c27
0c1b:	dw	$0c1d
0c1d:	db	$04, $80, $01, $82, $11, $83, $f0, $89, $00, $8a
0c27:	db	$04, $80, $f1, $84, $01, $85, $11, $86, $00, $8d
0c31:	db	$04, $80, $01, $8e, $11, $8f, $00, $96, $00, $ff

0c3b:	dw	$0c4b
0c3d:	dw	$0c55
0c3f:	dw	$0c5f
0c41:	dw	$0c69
0c43:	dw	$0c5f
0c45:	dw	$0c69
0c47:	dw	$0c5f
0c49:	dw	$0c69
0c4b:	db	$04, $80, $01, $90, $11, $91, $00, $98, $10, $99
0c55:	db	$04, $80, $01, $92, $11, $93, $00, $9a, $10, $9b
0c5f:	db	$04, $80, $01, $90, $11, $91, $00, $98, $10, $99
0c69:	db	$04, $80, $01, $8b, $11, $8c, $00, $98, $10, $99

0c73:	dw	$0c83
0c75:	dw	$0c8d
0c77:	dw	$0c83
0c79:	dw	$0c8d
0c7b:	dw	$0c83
0c7d:	dw	$0c8d
0c7f:	dw	$0c83
0c81:	dw	$0c8d
0c83:	db	$04, $80, $01, $90, $11, $91, $00, $60, $0f, $68
0c8d:	db	$04, $80, $01, $90, $11, $91, $00, $61, $0f, $69

0c97:	dw	$0ca7
0c99:	dw	$0cb3
0c9b:	dw	$0ca7
0c9d:	dw	$0cb3
0c9f:	dw	$0ca7
0ca1:	dw	$0cb3
0ca3:	dw	$0ca7
0ca5:	dw	$0cb3
0ca7:	db	$05, $80, $01, $90, $11, $91, $00, $60, $0f, $78, $1f, $79
0cb3:	db	$05, $80, $01, $90, $11, $91, $00, $61, $0f, $7a, $1f, $7b

0cbf:	dw	$0ccf
0cc1:	dw	$0cdd
0cc3:	dw	$0ccf
0cc5:	dw	$0cdd
0cc7:	dw	$0ccf
0cc9:	dw	$0cdd
0ccb:	dw	$0ccf
0ccd:	dw	$0cdd
0ccf:	db	$06, $80, $01, $90, $11, $63, $21, $62, $00, $6a, $10, $6b, $0f, $72
0cdd:	db	$06, $80, $01, $90, $11, $63, $21, $62, $00, $70, $10, $71, $0f, $72


0CEB: 16 05       ld   d,$05
0CED: 1E 10       ld   e,$10
0CEF: FF          rst	ADD_DE_TO_EVENT

0CF0: 21 A4 ED    ld   hl,GAME_LEVEL
0CF3: 34          inc  (hl)	; advance to next area level
0CF4: 7E          ld   a,(hl)
0CF5: E6 07       and  $07	; just repeat 0 - 7 all time even if you are a super player.
0CF7: 77          ld   (hl),a	; save
0CF8: CD 09 0D    call $0D09
0CFB: CD 06 89    call $8906
0CFE: 3E 04       ld   a,$04
0D00: 32 01 E0    ld   (GAME_STATUS2),a
0D03: 3E 00       ld   a,$00
0D05: 32 0B C8    ld   (Y-SCROLL-HI),a
0D08: C9          ret

0D09: 3A A9 ED    ld   a,(AREAS_COMPLETED)
0D0C: E6 03       and  $03
0D0E: FE 03       cp   $03
0D10: C2 16 0D    jp   nz,$0D16
0D13: C3 E3 86    jp   SFX_MISSION2
0D16: CD BB 86    call SFX_STOP_MUS
0D19: C3 D4 86    jp   SFX_GAMELOOP	; Main game looping background playing music
0D1C: 3A 02 E0    ld   a,(FRAME_SYNC)
0D1F: CB 47       bit  0,a
0D21: C0          ret  nz
0D22: 21 47 E0    ld   hl,COUNTDOWN_TIMER
0D25: 35          dec  (hl)
0D26: C0          ret  nz
0D27: CD 09 06    call CLEAR_INFO_DISPLAY
0D2A: CD B7 03    call CLEAR_SPRITES
0D2D: CD 05 0E    call $0E05
0D30: 3A A6 E0    ld   a,(CURRENT_SCORE)
0D33: FE 08       cp   $08
0D35: 28 14       jr   z,$0D4B
0D37: 11 21 00    ld   de,$0021
0D3A: FF          rst  ADD_DE_TO_EVENT
0D3B: 11 22 00    ld   de,$0022
0D3E: FF          rst  ADD_DE_TO_EVENT
0D3F: CD 5E 98    call $985E
0D42: CD 5F 98    call $985F
0D45: CD F7 86    call SFX_INTOHIGH
0D48: C3 FC 05    jp   ADVANCE_STATUS2
0D4B: 3A 1A E0    ld   a,(TWO_PLAYER_FLAG)
0D4E: A7          and  a
0D4F: 28 0B       jr   z,$0D5C
0D51: 21 19 E0    ld   hl,PLAYER_UP
0D54: 34          inc  (hl)
0D55: CD C2 08    call SETUP_PLAYER_DATA
0D58: 7E          ld   a,(hl)
0D59: A7          and  a
0D5A: 20 11       jr   nz,$0D6D
0D5C: 16 09       ld   d,$09
0D5E: FF          rst  ADD_DE_TO_EVENT
0D5F: 3E 01       ld   a,$01
0D61: 32 00 E0    ld   (GAME_STATUS1),a
0D64: 3E 00       ld   a,$00
0D66: 32 01 E0    ld   (GAME_STATUS2),a
0D69: 32 39 E0    ld   (IS_SCREEN_YFLIPPED),a
0D6C: C9          ret

0D6D: 3E 01       ld   a,$01
0D6F: 32 01 E0    ld   (GAME_STATUS2),a
0D72: C9          ret

0D73: CD 25 99    call $9925
0D76: 3A 17 E0    ld   a,($E017)
0D79: A7          and  a
0D7A: C8          ret  z
0D7B: CD B7 03    call CLEAR_SPRITES
0D7E: CD A5 0D    call $0DA5
0D81: 16 07       ld   d,$07
0D83: FF          rst  ADD_DE_TO_EVENT
0D84: CD 8A 0D    call $0D8A
0D87: C3 FC 05    jp   ADVANCE_STATUS2

0D8A: CD 3D 86    call SFX_STOP_SFX
0D8D: CD BB 86    call SFX_STOP_MUS
0D90: 3E 58       ld   a,$58
0D92: 32 47 E0    ld   (COUNTDOWN_TIMER),a
0D95: 3A A6 E0    ld   a,(CURRENT_SCORE)
0D98: FE 01       cp   $01
0D9A: C2 01 87    jp   nz,SFX_AFTERHIGH
0D9D: 3E 98       ld   a,$98
0D9F: 32 47 E0    ld   (COUNTDOWN_TIMER),a
0DA2: C3 FC 86    jp   SFX_TOPSCORE
0DA5: 16 09       ld   d,$09
0DA7: FF          rst  ADD_DE_TO_EVENT
0DA8: 3A A6 E0    ld   a,(CURRENT_SCORE)
0DAB: FE 07       cp   $07
0DAD: 28 10       jr   z,$0DBF
0DAF: 21 F1 0D    ld   hl,$0DF1
0DB2: 3D          dec  a
0DB3: DF          rst	ADD_A_TO_HL
0DB4: 4E          ld   c,(hl)
0DB5: 06 00       ld   b,$00
0DB7: 11 5A EE    ld   de,$EE5A
0DBA: 21 4D EE    ld   hl,$EE4D
0DBD: ED B8       lddr
0DBF: 21 E3 0D    ld   hl,$0DE3
0DC2: 3A A6 E0    ld   a,(CURRENT_SCORE)
0DC5: 3D          dec  a
0DC6: EF          rst  $28	; call MULTIPLY_A_BY_2_ADD_TO_HL_LOAD_DE_FROM_HL
0DC7: 21 91 EE    ld   hl,PLAYER1_SCORE
0DCA: 3A 19 E0    ld   a,(PLAYER_UP)
0DCD: E6 01       and  $01
0DCF: 28 03       jr   z,$0DD4
0DD1: 21 94 EE    ld   hl,PLAYER2_SCORE
0DD4: ED A0       ldi
0DD6: ED A0       ldi
0DD8: ED A0       ldi
0DDA: 21 9A EE    ld   hl,$EE9A
0DDD: 01 0A 00    ld   bc,$000A
0DE0: ED B0       ldir
0DE2: C9          ret

0DE3:	dw	$ee00	; High Score Table Entry 0
	dw	$ee0d	; High Score Table Entry 1
	dw	$ee1a	; High Score Table Entry 2
	dw	$ee27	; High Score Table Entry 3
	dw	$ee34	; High Score Table Entry 4
	dw	$ee41	; High Score Table Entry 5
	dw	$ee4e	; High Score Table Entry 6


; Rank minus one indexes the LDDR length at $0DAF. Seventh place skips the move.
RANK_SHIFT_BYTES:
0DF1:   db  $4E   ; rank 1 moves 6 x 13 bytes
0DF2:   db  $41   ; rank 2 moves 5 x 13 bytes
0DF3:   db  $34   ; rank 3 moves 4 x 13 bytes
0DF4:   db  $27   ; rank 4 moves 3 x 13 bytes
0DF5:   db  $1A   ; rank 5 moves 2 x 13 bytes
0DF6:   db  $0D   ; rank 6 moves 1 x 13 bytes

0DF7: 3A 02 E0    ld   a,(FRAME_SYNC)
0DFA: E6 03       and  $03
0DFC: C0          ret  nz
0DFD: 21 47 E0    ld   hl,COUNTDOWN_TIMER
0E00: 35          dec  (hl)
0E01: C0          ret  nz
0E02: C3 4B 0D    jp   $0D4B

0E05: 3E 08       ld   a,$08
0E07: 32 A6 E0    ld   (CURRENT_SCORE),a
0E0A: 11 91 EE    ld   de,PLAYER1_SCORE
0E0D: 3A 19 E0    ld   a,(PLAYER_UP)
0E10: E6 01       and  $01
0E12: 28 03       jr   z,$0E17
0E14: 11 94 EE    ld   de,PLAYER2_SCORE
0E17: 21 4E EE    ld   hl,$EE4E
0E1A: 0E 07       ld   c,$07
0E1C: 22 AC E0    ld   ($E0AC),hl
0E1F: ED 53 AA E0 ld   ($E0AA),de
0E23: 06 03       ld   b,$03
0E25: 1A          ld   a,(de)
0E26: BE          cp   (hl)
0E27: 28 04       jr   z,$0E2D
0E29: 38 1D       jr   c,$0E48
0E2B: 18 04       jr   $0E31
0E2D: 13          inc  de
0E2E: 23          inc  hl
0E2F: 10 F4       djnz $0E25
0E31: 3A A6 E0    ld   a,(CURRENT_SCORE)
0E34: 3D          dec  a
0E35: 32 A6 E0    ld   (CURRENT_SCORE),a
0E38: 2A AC E0    ld   hl,($E0AC)
0E3B: ED 5B AA E0 ld   de,($E0AA)
0E3F: 7D          ld   a,l
0E40: D6 0D       sub  $0D
0E42: 6F          ld   l,a
0E43: 0D          dec  c
0E44: C2 1C 0E    jp   nz,$0E1C
0E47: C9          ret
0E48: C9          ret

SHOW_AREA_COMPLETED:
0E49: 21 A9 ED    ld   hl,AREAS_COMPLETED	; Area completed message number
0E4C: 7E          ld   a,(hl)	; Get number
0E4D: E6 07       and  $07	; only 8 entries needed
0E4F: 21 95 0E    ld   hl,MESSAGE_LOOKUP	; End of level message table
0E52: EF          rst	INDEX_ED_AT_2A_PLUS_HL
0E53: EB          ex   de,hl
0E54: 5E          ld   e,(hl)
0E55: 23          inc  hl
0E56: 56          ld   d,(hl)
0E57: 23          inc  hl
0E58: ED 53 B1 E0 ld   (MESSAGE_VIDEO_RAM),de
0E5C: 22 B3 E0    ld   (MESSAGE_TODISPLAY),hl
0E5F: C9          ret


;
; MESSAGE_VIDEO_RAM = pointer to video RAM
; MESSAGE_TODISPLAY = pointer to text to print
;
MESSAGE_UPDATE:
0E60: 3A 02 E0    ld   a,(FRAME_SYNC)	; slow message print only print on 4th sync
0E63: E6 03       and  $03
0E65: C0          ret  nz
0E66: ED 5B B1 E0 ld   de,(MESSAGE_VIDEO_RAM)
0E6A: 2A B3 E0    ld   hl,(MESSAGE_TODISPLAY)
0E6D: 7E          ld   a,(hl)
0E6E: FE 40       cp   $40	; "@" end of message display
0E70: C8          ret  z	; Yes ok let's get out of dodge.
0E71: FE 23       cp   $23
0E73: 28 13       jr   z,$0E88
0E75: 12          ld   (de),a	; blast that video character memory
0E76: 23          inc  hl
0E77: 22 B3 E0    ld   (MESSAGE_TODISPLAY),hl
0E7A: 21 20 00    ld   hl,$0020	; next character along is 32 bytes as we know
0E7D: 19          add  hl,de	; update pointer
0E7E: 22 B1 E0    ld   (MESSAGE_VIDEO_RAM),hl
0E81: FE 20       cp   $20
0E83: C8          ret  z
0E84: C3 47 86    jp   SFX_BLEEP
0E87: C9          ret

0E88: 23          inc  hl	; Advance message pointer
0E89: 5E          ld   e,(hl)
0E8A: 23          inc  hl
0E8B: 56          ld   d,(hl)
0E8C: ED 53 B1 E0 ld   (MESSAGE_VIDEO_RAM),de	; save back to display source
0E90: 23          inc  hl
0E91: 22 B3 E0    ld   (MESSAGE_TODISPLAY),hl
0E94: C9          ret


MESSAGE_LOOKUP EQU $0E95

; The $0E60 printer takes a destination word, then one character each fourth tick.
; $23 switches destination, $40 ends the stream. The blank streams are intentional.
CLEAR_TEXT_PTRS:
0E95:   dw  $0EA5   ; Area 1
0E97:   dw  $0ED5   ; Area 2
0E99:   dw  $0F05   ; Area 3
0E9B:   dw  $0F36   ; Area 4
0E9D:   dw  $0EA5   ; Area 5
0E9F:   dw  $0ED5   ; Area 6
0EA1:   dw  $0F05   ; Area 7
0EA3:   dw  $0F6A   ; Area 8
0EA5:   dw  $D094   ; character RAM
0EA7:   db  $42,$52,$4F,$4B,$45,$20,$54,$48,$45,$20,$31,$53,$54,$20,$41,$52,$45,$41,$23   ; 'BROKE THE 1ST AREA' / next address
0EBA:   dw  $D092   ; character RAM
0EBC:   db  $4E,$4F,$57,$20,$52,$55,$53,$48,$20,$54,$4F,$20,$54,$48,$45,$20,$32,$4E,$44,$20,$41,$52,$45,$41,$40   ; 'NOW RUSH TO THE 2ND AREA' / end
0ED5:   dw  $D094   ; character RAM
0ED7:   db  $42,$52,$4F,$4B,$45,$20,$54,$48,$45,$20,$32,$4E,$44,$20,$41,$52,$45,$41,$23   ; 'BROKE THE 2ND AREA' / next address
0EEA:   dw  $D092   ; character RAM
0EEC:   db  $4E,$4F,$57,$20,$52,$55,$53,$48,$20,$54,$4F,$20,$54,$48,$45,$20,$33,$52,$44,$20,$41,$52,$45,$41,$40   ; 'NOW RUSH TO THE 3RD AREA' / end
0F05:   dw  $D0B4   ; character RAM
0F07:   db  $42,$52,$4F,$4B,$45,$20,$54,$48,$45,$20,$33,$52,$44,$20,$41,$52,$45,$41,$23   ; 'BROKE THE 3RD AREA' / next address
0F1A:   dw  $D0B2   ; character RAM
0F1C:   db  $4E,$4F,$57,$20,$52,$55,$53,$48,$20,$54,$4F,$20,$54,$48,$45,$20,$4C,$41,$53,$54,$20,$41,$52,$45,$41,$40   ; 'NOW RUSH TO THE LAST AREA' / end
0F36:   dw  $D000   ; character RAM
0F38:   db  $40   ; '' / end
0F39:   dw  $D096   ; character RAM
0F3B:   db  $20,$20,$20,$20,$20,$43,$4F,$4E,$47,$52,$41,$54,$55,$4C,$41,$54,$49,$4F,$4E,$23   ; '     CONGRATULATION' / next address
0F4F:   dw  $D094   ; character RAM
0F51:   db  $59,$4F,$55,$52,$20,$46,$49,$52,$53,$54,$20,$44,$55,$54,$59,$20,$46,$49,$4E,$49,$53,$48,$45,$44,$40   ; 'YOUR FIRST DUTY FINISHED' / end
0F6A:   dw  $D000   ; character RAM
0F6C:   db  $40   ; '' / end
0F6D:   dw  $D096   ; character RAM
0F6F:   db  $20,$20,$20,$20,$20,$43,$4F,$4E,$47,$52,$41,$54,$55,$4C,$41,$54,$49,$4F,$4E,$23   ; '     CONGRATULATION' / next address
0F83:   dw  $D094   ; character RAM
0F85:   db  $59,$4F,$55,$52,$20,$45,$56,$45,$52,$59,$20,$44,$55,$54,$59,$20,$46,$49,$4E,$49,$53,$48,$45,$44,$40   ; 'YOUR EVERY DUTY FINISHED' / end

0F9E: AF          xor  a

; Reset the infantry census. The director sees a sampled count, not a fresh search for vacant slots.
0F9F: 32 55 E0    ld   (ENEMY_SPRITE_COUNT),a
0FA2: DD 21 00 E6 ld   ix,ENEMY_SPRITES
0FA6: FD 21 D8 FE ld   iy,HW_SPRITE_54
0FAA: 06 08       ld   b,$08
0FAC: C5          push bc
0FAD: DD 7E 00    ld   a,(ix+TABLE_STATUS)
0FB0: A7          and  a
0FB1: 28 0F       jr   z,$0FC2
0FB3: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
0FB6: 34          inc  (hl)
0FB7: 21 C2 0F    ld   hl,$0FC2
0FBA: E5          push hl
0FBB: 3C          inc  a
0FBC: CA D0 0F    jp   z,$0FD0
0FBF: C3 86 17    jp   $1786

0FC2: C1          pop  bc
0FC3: 11 20 00    ld   de,$0020
0FC6: DD 19       add  ix,de
0FC8: 11 0C 00    ld   de,$000C
0FCB: FD 19       add  iy,de
0FCD: 10 DD       djnz $0FAC
0FCF: C9          ret

0FD0: DD 7E 03    ld   a,(ix+TABLE_X_coord)
0FD3: C6 0C       add  a,$0C
0FD5: FE 08       cp   $08
0FD7: DA DD 17    jp   c,$17DD
0FDA: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
0FDD: FE 03       cp   $03
0FDF: DA DD 17    jp   c,$17DD
0FE2: DD CB 12 A6 res  4,(ix+$12)
0FE6: CD 25 10    call $1025
0FE9: CD 88 13    call $1388
0FEC: CD 57 16    call $1657
0FEF: C9          ret

0FF0: DD 7E 11    ld   a,(ix+$11)
0FF3: 3C          inc  a
0FF4: 28 1B       jr   z,$1011
0FF6: DD 7E 01    ld   a,(ix+$01)
0FF9: C6 08       add  a,$08
0FFB: 0F          rrca
0FFC: 0F          rrca
0FFD: 0F          rrca
0FFE: 0F          rrca
0FFF: E6 0F       and  $0F
1001: 21 15 10    ld   hl,$1015
1004: E7          rst	INDEX_A_PLUS_HL
1005: DD 77 01    ld   (ix+$01),a
1008: DD 77 02    ld   (ix+$02),a
100B: CD B9 15    call $15B9
100E: C3 58 13    jp   ENEMY_BULLET_XY_UPDATE
1011: E1          pop  hl
1012: C3 DD 17    jp   $17DD

; Course lookup indexed by the rounded direction nibble. $00 right, $40 up, $80 left, $C0 down.
INFANTRY_TURN:
1015:   db  $A0,$50,$60,$D0,$E0,$B0,$F0,$C0
101D:   db  $10,$70,$40,$30,$20,$80,$90,$B0

1025: DD 7E 11    ld   a,(ix+$11)
1028: E6 01       and  $01
102A: 20 C4       jr   nz,$0FF0
102C: DD 7E 13    ld   a,(ix+ITEM_TYPE)
102F: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$142e	; Jump Table 0
		dw	$142e	; Jump Table 1
		dw	$1260	; Jump Table 2
		dw	$108c	; Jump Table 3
		dw	$10e3	; Jump Table 4
		dw	$1123	; Jump Table 5
		dw	$12a7	; Jump Table 6
		dw	$1260	; Jump Table 7
		dw	$142e	; Jump Table 8
		dw	$126e	; Jump Table 9
		dw	$1046	; Jump Table A

1046: CD 58 13    call $1358
1049: DD CB 12 E6 set  4,(ix+$12)
104D: 3A 02 E0    ld   a,(FRAME_SYNC)
1050: 0F          rrca
1051: 0F          rrca
1052: E6 03       and  $03
1054: 21 6E 10    ld   hl,$106E
1057: 0E 70       ld   c,$70
1059: DD CB 19 46 bit  0,(ix+$19)
105D: 28 05       jr   z,$1064
105F: 21 76 10    ld   hl,$1076
1062: 0E 78       ld   c,$78
1064: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1065: EB          ex   de,hl
1066: 7E          ld   a,(hl)
1067: DD 77 1E    ld   (ix+$1e),a
106A: 23          inc  hl
106B: C3 C2 8D    jp   $8DC2

106E:		dw	$107e	; Table 0
		dw	$1086	; Table 1
		dw	$1089	; Table 2
		dw	$1086	; Table 3

1076:		dw	$1082	; Table 0
		dw	$1086	; Table 1
		dw	$1089	; Table 2
		dw	$1086	; Table 3


107e:		db	$01, $05, $0d, $0e
1082:		db	$01, $05, $0e, $0d
1086:		db	$00, $36, $3e
1089:		db	$00, $37, $3f

108C: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
108F: A7          and  a
1090: CC 9D 10    call z,$109D
1093: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
1096: CD 59 18    call $1859
1099: CD 58 13    call ENEMY_BULLET_XY_UPDATE
109C: C9          ret

109D: DD 7E 14    ld   a,(ix+$14)
10A0: FE 20       cp   $20
10A2: D0          ret  nc
10A3: DD 34 14    inc  (ix+$14)
10A6: E6 03       and  $03
10A8: 28 1E       jr   z,$10C8
10AA: CD E2 6C    call $6CE2
10AD: DD 77 01    ld   (ix+$01),a
10B0: CD 2F 98    call $982F
10B3: 3C          inc  a
10B4: E6 3F       and  $3F
10B6: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
10B9: D6 20       sub  $20
10BB: DD 86 01    add  a,(ix+$01)
10BE: DD 77 01    ld   (ix+$01),a
10C1: DD 36 0F 00 ld   (ix+$0f),$00
10C5: C3 B9 15    jp   $15B9
10C8: DD 7E 1F    ld   a,(ix+$1f)
10CB: E6 07       and  $07
10CD: 07          rlca
10CE: 07          rlca
10CF: 07          rlca
10D0: 47          ld   b,a
10D1: 3A 02 E0    ld   a,(FRAME_SYNC)
10D4: 80          add  a,b
10D5: DD 77 01    ld   (ix+$01),a
10D8: DD 77 02    ld   (ix+$02),a
10DB: E6 7F       and  $7F
10DD: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
10E0: C3 B9 15    jp   $15B9

10E3: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
10E6: A7          and  a
10E7: CC 04 11    call z,$1104
10EA: DD 7E 17    ld   a,(ix+$17)
10ED: A7          and  a
10EE: 20 0A       jr   nz,$10FA
10F0: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
10F3: CD 59 18    call $1859
10F6: CD 58 13    call ENEMY_BULLET_XY_UPDATE
10F9: C9          ret
10FA: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
10FD: DD CB 12 E6 set  4,(ix+$12)
1101: C3 55 14    jp   $1455
1104: CD 2F 98    call $982F
1107: E6 1F       and  $1F
1109: C6 30       add  a,$30
110B: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
110E: DD 34 14    inc  (ix+$14)
1111: DD CB 14 46 bit  0,(ix+$14)
1115: DD 36 17 00 ld   (ix+$17),$00
1119: C0          ret  nz
111A: DD 36 15 18 ld   (ix+TABLE_COUNTDOWN),$18
111E: DD 36 17 01 ld   (ix+$17),$01
1122: C9          ret

1123: DD CB 12 E6 set  4,(ix+$12)
1127: CD 6A 11    call $116A
112A: DD 7E 14    ld   a,(ix+$14)
112D: E6 03       and  $03
112F: 28 13       jr   z,$1144
1131: FE 02       cp   $02
1133: 20 0A       jr   nz,$113F
1135: DD 7E 16    ld   a,(ix+$16)
1138: 87          add  a,a
1139: 21 64 11    ld   hl,$1164
113C: DF          rst	ADD_A_TO_HL
113D: 18 12       jr   $1151
113F: 21 62 11    ld   hl,$1162
1142: 18 0D       jr   $1151
1144: 3A 02 E0    ld   a,(FRAME_SYNC)
1147: 21 5A 11    ld   hl,$115A
114A: CB 5F       bit  3,a
114C: 28 03       jr   z,$1151
114E: 21 5C 11    ld   hl,$115C
1151: 0E 40       ld   c,$40
1153: DD 36 1E 00 ld   (ix+$1e),$00
1157: C3 C2 8D    jp   $8DC2

115A:		dw	$1810
115C:		dw	$1911
115E:		dw	$1810
1160:		dw	$1a11
1162:		dw	$1213
1164:		dw	$1c14
1166:		dw	$1b13
1168:		dw	$7b74

116A: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
116D: A7          and  a
116E: 28 0E       jr   z,$117E
1170: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
1173: DD 7E 14    ld   a,(ix+$14)
1176: E6 03       and  $03
1178: C2 91 15    jp   nz,$1591
117B: C3 58 13    jp   ENEMY_BULLET_XY_UPDATE
117E: DD 7E 14    ld   a,(ix+$14)
1181: FE 03       cp   $03
1183: 28 33       jr   z,$11B8
1185: FE 01       cp   $01
1187: 38 0C       jr   c,$1195
1189: CA C1 11    jp   z,$11C1
118C: DD 36 14 03 ld   (ix+$14),$03
1190: DD 36 15 08 ld   (ix+TABLE_COUNTDOWN),$08
1194: C9          ret
1195: CD E2 6C    call $6CE2
1198: DD 77 02    ld   (ix+$02),a
119B: C6 58       add  a,$58
119D: FE 30       cp   $30
119F: 38 06       jr   c,$11A7
11A1: E6 1F       and  $1F
11A3: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
11A6: C9          ret
11A7: 0F          rrca
11A8: 0F          rrca
11A9: 0F          rrca
11AA: 0F          rrca
11AB: E6 03       and  $03
11AD: DD 77 16    ld   (ix+$16),a
11B0: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
11B4: DD 34 14    inc  (ix+$14)
11B7: C9          ret

11B8: DD 36 14 00 ld   (ix+$14),$00
11BC: DD 36 15 0A ld   (ix+TABLE_COUNTDOWN),$0A
11C0: C9          ret

11C1: 3A F3 E0    ld   a,(BULLET_TIMER)
11C4: A7          and  a
11C5: 20 3E       jr   nz,$1205
11C7: 3A F1 E0    ld   a,(SAFE_DISTANCE)	; Table entry
11CA: 57          ld   d,a
11CB: 87          add  a,a	; * 2
11CC: 3C          inc  a	; +1
11CD: 5F          ld   e,a	; save for compare
11CE: DD 66 03    ld   h,(ix+TABLE_X_coord)
11D1: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
11D4: 3A 03 E1    ld   a,(PLAYER_X)
11D7: 94          sub  h
11D8: 82          add  a,d
11D9: BB          cp   e
11DA: 30 08       jr   nc,$11E4
11DC: 3A 05 E1    ld   a,(PLAYER_Y)
11DF: 95          sub  l
11E0: 82          add  a,d
11E1: BB          cp   e
11E2: 38 21       jr   c,$1205
11E4: DD E5       push ix
11E6: E5          push hl
11E7: DD 6E 16    ld   l,(ix+$16)
11EA: DD 4E 02    ld   c,(ix+$02)
11ED: 3A F0 E0    ld   a,(MAX_BULLETS)
11F0: 47          ld   b,a
11F1: DD 21 C0 E2 ld   ix,ENEMY_BULLETS
11F5: 11 20 00    ld   de,$0020
11F8: DD 7E 00    ld   a,(ix+TABLE_STATUS)
11FB: A7          and  a
11FC: 28 10       jr   z,$120E
11FE: DD 19       add  ix,de
1200: 10 F6       djnz $11F8
1202: E1          pop  hl
1203: DD E1       pop  ix
1205: DD 36 15 0A ld   (ix+TABLE_COUNTDOWN),$0A
1209: DD 36 14 00 ld   (ix+$14),$00
120D: C9          ret

120E: DD 35 00    dec  (ix+TABLE_STATUS)
1211: DD 71 01    ld   (ix+$01),c
1214: DD 36 13 01 ld   (ix+ITEM_TYPE),$01
1218: DD 75 19    ld   (ix+$19),l
121B: 7D          ld   a,l
121C: 21 5A 12    ld   hl,$125A
121F: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1220: E1          pop  hl
1221: 7B          ld   a,e
1222: 84          add  a,h
1223: DD 77 03    ld   (ix+TABLE_X_coord),a
1226: 7A          ld   a,d
1227: 85          add  a,l
1228: DD 77 05    ld   (ix+TABLE_Y_coord),a
122B: DD 36 0F 06 ld   (ix+$0f),$06
122F: DD 7E 01    ld   a,(ix+$01)
1232: CD 64 6C    call $6C64
1235: DD 72 0B    ld   (ix+TABLE_X_Add_low),d
1238: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
123B: DD 70 0D    ld   (ix+$0d),b
123E: DD 71 0E    ld   (ix+$0e),c
1241: DD 36 12 48 ld   (ix+$12),$48
1245: DD 36 14 00 ld   (ix+$14),$00
1249: DD 36 15 08 ld   (ix+TABLE_COUNTDOWN),$08
124D: DD E1       pop  ix
124F: DD 34 14    inc  (ix+$14)
1252: DD 36 15 08 ld   (ix+TABLE_COUNTDOWN),$08
1256: CD 42 86    call SFX_MORTAR
1259: C9          ret

125A:		dw	$f8f6   ; table 0
125C:		dw	$f6fb   ; table 1
125E:		dw	$f402   ; table 2

1260: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
1263: A7          and  a
1264: C2 18 13    jp   nz,$1318
1267: CD 59 18    call $1859
126A: CD 58 13    call ENEMY_BULLET_XY_UPDATE
126D: C9          ret

126E: DD 7E 14    ld   a,(ix+$14)
1271: A7          and  a
1272: CA D9 12    jp   z,$12D9
1275: DD 7E 17    ld   a,(ix+$17)
1278: A7          and  a
1279: 20 0D       jr   nz,$1288
127B: CD 59 18    call $1859
127E: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
1281: CC 94 12    call z,$1294
1284: CD 58 13    call ENEMY_BULLET_XY_UPDATE
1287: C9          ret

1288: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
128B: 28 07       jr   z,$1294
128D: DD CB 12 E6 set  4,(ix+$12)
1291: C3 55 14    jp   $1455
1294: DD 34 14    inc  (ix+$14)
1297: E6 02       and  $02
1299: 0F          rrca
129A: DD 77 17    ld   (ix+$17),a
129D: 20 03       jr   nz,$12A2
129F: C3 C4 12    jp   $12C4
12A2: DD 36 15 18 ld   (ix+TABLE_COUNTDOWN),$18
12A6: C9          ret

12A7: DD 7E 14    ld   a,(ix+$14)
12AA: A7          and  a
12AB: 28 2C       jr   z,$12D9
12AD: CD 59 18    call $1859
12B0: CD B7 12    call $12B7
12B3: CD 58 13    call ENEMY_BULLET_XY_UPDATE
12B6: C9          ret

12B7: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
12BA: C0          ret  nz
12BB: DD 7E 14    ld   a,(ix+$14)
12BE: FE 08       cp   $08
12C0: D0          ret  nc
12C1: DD 34 14    inc  (ix+$14)
12C4: CD E2 6C    call $6CE2
12C7: DD 77 02    ld   (ix+$02),a
12CA: DD 77 01    ld   (ix+$01),a
12CD: 0F          rrca
12CE: 0F          rrca
12CF: E6 1F       and  $1F
12D1: C6 20       add  a,$20
12D3: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
12D6: C3 B9 15    jp   $15B9

12D9: DD 7E 13    ld   a,(ix+ITEM_TYPE)
12DC: 21 AD 16    ld   hl,$16AD
12DF: DF          rst	ADD_A_TO_HL
12E0: 4E          ld   c,(hl)
12E1: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
12E4: 28 14       jr   z,$12FA
12E6: DD CB 12 E6 set  4,(ix+$12)
12EA: CD 91 15    call $1591
12ED: 1E 6F       ld   e,$6F
12EF: DD 7E 17    ld   a,(ix+$17)
12F2: E6 01       and  $01
12F4: 20 1B       jr   nz,$1311
12F6: 51          ld   d,c
12F7: C3 D8 1C    jp   SPRITE_UPDATE_DE
12FA: DD 36 01 C0 ld   (ix+$01),$C0
12FE: DD 36 02 C0 ld   (ix+$02),$C0
1302: DD 36 14 01 ld   (ix+$14),$01
1306: DD 36 15 10 ld   (ix+TABLE_COUNTDOWN),$10
130A: DD 36 17 00 ld   (ix+$17),$00
130E: C3 B9 15    jp   $15B9
1311: 79          ld   a,c
1312: C6 08       add  a,$08
1314: 57          ld   d,a
1315: C3 D8 1C    jp   SPRITE_UPDATE_DE
1318: DD 7E 13    ld   a,(ix+ITEM_TYPE)
131B: 21 AD 16    ld   hl,$16AD
131E: DF          rst	ADD_A_TO_HL
131F: 56          ld   d,(hl)
1320: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
1323: DD CB 12 E6 set  4,(ix+$12)
1327: CD 91 15    call $1591
132A: 3A 02 E0    ld   a,(FRAME_SYNC)
132D: E6 03       and  $03
132F: CC 43 13    call z,$1343
1332: 1E A4       ld   e,$A4
1334: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
1337: FE 07       cp   $07
1339: D2 D8 1C    jp   nc,SPRITE_UPDATE_DE
133C: 1E AB       ld   e,$AB
133E: C3 D8 1C    jp   SPRITE_UPDATE_DE
1341: AB          xor  e
1342: 4A          ld   c,d
1343: DD 7E 03    ld   a,(ix+TABLE_X_coord)
1346: FE 80       cp   $80
1348: 30 07       jr   nc,$1351
134A: DD 34 03    inc  (ix+TABLE_X_coord)
134D: DD 34 07    inc  (ix+TABLE_new_X_high)
1350: C9          ret
1351: DD 35 03    dec  (ix+TABLE_X_coord)
1354: DD 35 07    dec  (ix+TABLE_new_X_high)
1357: C9          ret

		; So update bullet from ix X: 78=34+BC & Y: 9A=56+DE-(scroll) (numbers are index)
ENEMY_BULLET_XY_UPDATE:
1358: DD 66 03    ld   h,(ix+TABLE_X_coord)	; Sprite X MSB
135B: DD 6E 04    ld   l,(ix+TABLE_X_low)	; Sprite X lsb
135E: DD 56 0B    ld   d,(ix+TABLE_X_Add_low)
1361: DD 5E 0C    ld   e,(ix+TABLE_X_Add_high)
1364: 19          add  hl,de	; Add position
1365: DD 74 07    ld   (ix+TABLE_new_X_high),h	; save to new X coordinate
1368: DD 75 08    ld   (ix+TABLE_new_X_low),l
136B: 3A 62 E0    ld   a,(SCREEN_SCROLLING)	; The screen scroll is 0 or 1
136E: A7          and  a
136F: 28 03       jr   z,$1374
1371: DD 35 05    dec  (ix+TABLE_Y_coord)	; minus one pixel when screen is on the move.
1374: DD 66 05    ld   h,(ix+TABLE_Y_coord)	; now we update the Y with the Add fraction
1377: DD 6E 06    ld   l,(ix+TABLE_Y_low)
137A: DD 56 0D    ld   d,(ix+$0d)
137D: DD 5E 0E    ld   e,(ix+$0e)
1380: 19          add  hl,de	; use a 16 bit Add for movement
1381: DD 74 09    ld   (ix+TABLE_new_Y_high),h	; save as new positions
1384: DD 75 0A    ld   (ix+TABLE_new_Y_low),l
1387: C9          ret

1388: DD 7E 13    ld   a,(ix+ITEM_TYPE)
138B: E6 0F       and  $0F
138D: 28 71       jr   z,$1400
138F: DD CB 13 7E bit  7,(ix+ITEM_TYPE)
1393: C0          ret  nz
1394: DD 7E 18    ld   a,(ix+$18)
1397: A7          and  a
1398: 28 06       jr   z,$13A0
139A: DD 35 18    dec  (ix+$18)
139D: C3 00 14    jp   $1400
13A0: CD 93 8B    call $8B93
13A3: A7          and  a
13A4: C2 1D 14    jp   nz,$141D
13A7: DD 7E 09    ld   a,(ix+TABLE_new_Y_high)
13AA: 47          ld   b,a
13AB: 3A 12 EF    ld   a,($EF12)
13AE: E6 0F       and  $0F
13B0: 80          add  a,b
13B1: 47          ld   b,a
13B2: DD 7E 07    ld   a,(ix+TABLE_new_X_high)
13B5: C6 07       add  a,$07
13B7: 4F          ld   c,a
13B8: 3A 10 EF    ld   a,($EF10)
13BB: 57          ld   d,a
13BC: 3A 11 EF    ld   a,($EF11)
13BF: 5F          ld   e,a
13C0: 78          ld   a,b
13C1: E6 F0       and  $F0
13C3: 6F          ld   l,a
13C4: 26 00       ld   h,$00
13C6: 29          add  hl,hl
13C7: 19          add  hl,de
13C8: 79          ld   a,c
13C9: CB 3F       srl  a
13CB: 4F          ld   c,a
13CC: CB 3F       srl  a
13CE: CB 3F       srl  a
13D0: E6 1E       and  $1E
13D2: DF          rst	ADD_A_TO_HL
13D3: 7C          ld   a,h
13D4: E6 FB       and  $FB
13D6: 67          ld   h,a
13D7: 7E          ld   a,(hl)
13D8: A7          and  a
13D9: 28 25       jr   z,$1400
13DB: 5F          ld   e,a
13DC: 23          inc  hl
13DD: 7E          ld   a,(hl)
13DE: A7          and  a
13DF: 28 03       jr   z,$13E4
13E1: 79          ld   a,c
13E2: 2F          cpl
13E3: 4F          ld   c,a
13E4: 6B          ld   l,e
13E5: 26 00       ld   h,$00
13E7: 29          add  hl,hl
13E8: 29          add  hl,hl
13E9: 29          add  hl,hl
13EA: 78          ld   a,b
13EB: 0F          rrca
13EC: 2F          cpl
13ED: E6 07       and  $07
13EF: DF          rst	ADD_A_TO_HL
13F0: 11 64 64    ld   de,$6464
13F3: 19          add  hl,de
13F4: 56          ld   d,(hl)
13F5: 79          ld   a,c
13F6: E6 07       and  $07
13F8: 21 26 14    ld   hl,STRAIGHT_BIT_TABLE
13FB: DF          rst	ADD_A_TO_HL
13FC: 7E          ld   a,(hl)
13FD: A2          and  d
13FE: 20 1D       jr   nz,$141D

1400: DD 36 11 00 ld   (ix+$11),$00
1404: DD 66 07    ld   h,(ix+TABLE_new_X_high)
1407: DD 6E 08    ld   l,(ix+TABLE_new_X_low)
140A: DD 56 09    ld   d,(ix+TABLE_new_Y_high)
140D: DD 5E 0A    ld   e,(ix+TABLE_new_Y_low)
1410: DD 74 03    ld   (ix+TABLE_X_coord),h
1413: DD 75 04    ld   (ix+TABLE_X_low),l
1416: DD 72 05    ld   (ix+TABLE_Y_coord),d
1419: DD 73 06    ld   (ix+TABLE_Y_low),e
141C: C9          ret
141D: DD CB 11 16 rl   (ix+$11)
1421: DD CB 11 C6 set  0,(ix+$11)
1425: C9          ret

STRAIGHT_BIT_TABLE:
1426:		db $80,$40,$20,$10,$08,$04,$02,$01

142E: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
1431: A7          and  a
1432: CC 9D 15    call z,$159D
1435: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
1438: DD 7E 14    ld   a,(ix+$14)
143B: A7          and  a
143C: 20 06       jr   nz,$1444

143E: CD 58 13    call ENEMY_BULLET_XY_UPDATE
1441: C3 59 18    jp   $1859

1444: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$143e	; Table 0
		dw	$143e	; Table 1
		dw	$143e	; Table 2
		dw	$143e	; Table 3
		dw	$1455	; Table 4
		dw	$14c3	; Table 5
		dw	$1556	; Table 6
		dw	$143e	; Table 7

1455: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
1458: FE 08       cp   $08
145A: CC 78 14    call z,$1478
145D: CD 91 15    call $1591
1460: 0E 00       ld   c,$00
1462: 21 68 14    ld   hl,$1468
1465: C3 5C 15    jp   $155C

1468:		dw	$146e   ; table 0
146A:		dw	$1471   ; table 1
146C:		dw	$1475   ; table 2

146e:		db	$10, $c6, $d5
1471:		db	$12, $d6, $d7,$df
1475:		db	$10, $c7, $cf

1478: DD E5       push ix
147A: 21 C0 14    ld   hl,$14C0
147D: E5          push hl
147E: DD 66 03    ld   h,(ix+TABLE_X_coord)
1481: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
1484: D9          exx
1485: DD 21 E0 E5 ld   ix,$E5E0
1489: 21 14 FE    ld   hl,ENEMY_GRENADES_SP
148C: 3E 05       ld   a,$05
148E: 08          ex   af,af'
148F: 01 04 00    ld   bc,$0004
1492: 11 E0 FF    ld   de,$FFE0
1495: DD 7E 00    ld   a,(ix+TABLE_STATUS)
1498: A7          and  a
1499: 28 09       jr   z,$14A4
149B: 09          add  hl,bc
149C: DD 19       add  ix,de
149E: 08          ex   af,af'
149F: 3D          dec  a
14A0: C8          ret  z

14A1: 08          ex   af,af'
14A2: 18 F1       jr   $1495
14A4: DD 74 1B    ld   (ix+$1b),h
14A7: DD 75 1C    ld   (ix+$1c),l
14AA: D9          exx
14AB: DD 74 03    ld   (ix+TABLE_X_coord),h
14AE: DD 75 05    ld   (ix+TABLE_Y_coord),l
14B1: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
14B5: DD 36 13 0D ld   (ix+ITEM_TYPE),$0D
14B9: DD 36 1A 01 ld   (ix+TABLE_SPRITE_QTY),$01
14BD: C3 60 20    jp   $2060
14C0: DD E1       pop  ix
14C2: C9          ret

14C3: CD 91 15    call $1591
14C6: 21 0E 15    ld   hl,$150E
14C9: CD 7A 15    call $157A
14CC: DD 66 03    ld   h,(ix+TABLE_X_coord)
14CF: DD 6E 04    ld   l,(ix+TABLE_X_low)
14D2: DD 7E 01    ld   a,(ix+$01)
14D5: C6 40       add  a,$40
14D7: FE 80       cp   $80
14D9: 30 18       jr   nc,$14F3
14DB: 11 80 00    ld   de,$0080
14DE: 19          add  hl,de
14DF: DD 74 07    ld   (ix+TABLE_new_X_high),h
14E2: DD 75 08    ld   (ix+TABLE_new_X_low),l
14E5: DD 7E 13    ld   a,(ix+ITEM_TYPE)
14E8: 21 AD 16    ld   hl,$16AD
14EB: DF          rst	ADD_A_TO_HL
14EC: 4E          ld   c,(hl)
14ED: 21 1E 15    ld   hl,$151E
14F0: C3 5C 15    jp   $155C
14F3: 11 80 FF    ld   de,$FF80
14F6: 19          add  hl,de
14F7: DD 74 07    ld   (ix+TABLE_new_X_high),h
14FA: DD 75 08    ld   (ix+TABLE_new_X_low),l
14FD: DD 7E 13    ld   a,(ix+ITEM_TYPE)
1500: 21 AD 16    ld   hl,$16AD
1503: DF          rst	ADD_A_TO_HL
1504: 7E          ld   a,(hl)
1505: C6 08       add  a,$08
1507: 4F          ld   c,a
1508: 21 3E 15    ld   hl,$153E
150B: C3 5C 15    jp   $155C

; Route command $BF. Signed 8.8 vertical steps indexed by countdown >> 3. Read in descending order.
JUMP_DY:
150E:   dw  $0000   ; +0.00000 pixels/tick
1510:   dw  $FE70   ; -1.56250 pixels/tick
1512:   dw  $FF20   ; -0.87500 pixels/tick
1514:   dw  $FF70   ; -0.56250 pixels/tick
1516:   dw  $FFB0   ; -0.31250 pixels/tick
1518:   dw  $0040   ; +0.25000 pixels/tick
151A:   dw  $0080   ; +0.50000 pixels/tick
151C:   dw  $0000   ; +0.00000 pixels/tick

JUMP_POSES_151E:
151E:   dw  $152E,$153A,$153A,$153A,$153A,$1536,$1532,$152E   ; eight frame pointers
152E:   db  $00,$90,$98,$00   ; layout, sprite codes
1532:   db  $00,$94,$9C,$00
1536:   db  $02,$92,$93,$91
153A:   db  $02,$9A,$9B,$99

JUMP_POSES_153E:
153E:   dw  $152E,$1552,$1552,$1552,$1552,$154E,$1532,$152E   ; eight frame pointers
154E:   db  $02,$93,$92,$91   ; layout, sprite codes
1552:   db  $02,$9B,$9A,$99

1556: CD 91 15    call $1591
1559: C3 59 18    jp   $1859
155C: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
155F: 0F          rrca
1560: 0F          rrca
1561: 0F          rrca
1562: E6 1F       and  $1F
1564: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1565: EB          ex   de,hl
1566: 7E          ld   a,(hl)
1567: 47          ld   b,a
1568: E6 FC       and  $FC
156A: 81          add  a,c
156B: 4F          ld   c,a
156C: 78          ld   a,b
156D: E6 03       and  $03
156F: DD 77 1E    ld   (ix+$1e),a
1572: 23          inc  hl
1573: DD CB 12 E6 set  4,(ix+$12)
1577: C3 C2 8D    jp   $8DC2
157A: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
157D: 0F          rrca
157E: 0F          rrca
157F: 0F          rrca
1580: E6 1F       and  $1F
1582: EF          rst  $28	; call MULTIPLY_A_BY_2_ADD_TO_HL_LOAD_DE_FROM_H
1583: DD 66 05    ld   h,(ix+TABLE_Y_coord)
1586: DD 6E 06    ld   l,(ix+TABLE_Y_low)
1589: 19          add  hl,de
158A: DD 74 09    ld   (ix+TABLE_new_Y_high),h
158D: DD 75 0A    ld   (ix+TABLE_new_Y_low),l
1590: C9          ret
1591: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
1594: A7          and  a
1595: C8          ret  z
1596: DD 35 05    dec  (ix+TABLE_Y_coord)
1599: DD 35 09    dec  (ix+TABLE_new_Y_high)
159C: C9          ret
159D: CD C9 15    call $15C9
15A0: 47          ld   b,a
15A1: E6 1F       and  $1F
15A3: FE 1F       cp   $1F
15A5: 28 31       jr   z,$15D8
15A7: DD 36 14 00 ld   (ix+$14),$00
15AB: DD 70 01    ld   (ix+$01),b
15AE: DD 70 02    ld   (ix+$02),b
15B1: 7E          ld   a,(hl)
15B2: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
15B5: 23          inc  hl
15B6: CD D1 15    call $15D1

15B9: CD 64 6C    call $6C64
15BC: DD 72 0B    ld   (ix+TABLE_X_Add_low),d
15BF: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
15C2: DD 70 0D    ld   (ix+$0d),b
15C5: DD 71 0E    ld   (ix+$0e),c
15C8: C9          ret
15C9: DD 66 16    ld   h,(ix+$16)
15CC: DD 6E 17    ld   l,(ix+$17)
15CF: 7E          ld   a,(hl)
15D0: 23          inc  hl
15D1: DD 74 16    ld   (ix+$16),h
15D4: DD 75 17    ld   (ix+$17),l
15D7: C9          ret
15D8: 78          ld   a,b
15D9: 07          rlca
15DA: 07          rlca
15DB: 07          rlca
15DC: E6 07       and  $07
15DE: F7          rst  JUMP_TABLE	; Jump table from count a

; Low five bits all set select an escape. $15D8 rotates the other three bits down.
; Otherwise the byte is a direction and the next byte is the duration, even if it is $FF.
ROUTE_COMMANDS:
15DF:   dw  $15EF   ; $1F signal door
15E1:   dw  $15F9   ; $3F read speed index
15E3:   dw  $1600   ; $5F terrain mode, discard return at $1608
15E5:   dw  $160A   ; $7F aim once then read duration
15E7:   dw  $1621   ; $9F throw for 24 ticks
15E9:   dw  $162A   ; $BF jump for 64 ticks
15EB:   dw  $1633   ; $DF stand and test fire for duration
15ED:   dw  $163E   ; $FF rewind one byte and continue

15EF: 3E 01       ld   a,$01
15F1: 32 94 E0    ld   ($e094),a
15F4: DD 36 15 01 ld   (ix+TABLE_COUNTDOWN),$01
15F8: C9          ret

15F9: CD C9 15    call $15C9
15FC: DD 77 0F    ld   (ix+$0f),a
15FF: C9          ret

1600: DD 36 13 01 ld   (ix+ITEM_TYPE),$01
1604: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
1608: E1          pop  hl
1609: C9          ret

160A: CD E2 6C    call $6CE2
160D: DD 77 01    ld   (ix+$01),a
1610: DD 77 02    ld   (ix+$02),a
1613: CD C9 15    call $15C9
1616: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
1619: CD B9 15    call $15B9
161C: DD 36 14 03 ld   (ix+$14),$03
1620: C9          ret

1621: DD 36 14 04 ld   (ix+$14),$04
1625: DD 36 15 18 ld   (ix+TABLE_COUNTDOWN),$18
1629: C9          ret

162A: DD 36 14 05 ld   (ix+$14),$05
162E: DD 36 15 40 ld   (ix+TABLE_COUNTDOWN),$40
1632: C9          ret

1633: DD 36 14 06 ld   (ix+$14),$06
1637: CD C9 15    call $15C9
163A: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
163D: C9          ret

163E: CD B9 15    call $15B9
1641: DD 36 14 00 ld   (ix+$14),$00
1645: DD 36 15 FF ld   (ix+TABLE_COUNTDOWN),$FF
1649: DD 66 16    ld   h,(ix+$16)
164C: DD 6E 17    ld   l,(ix+$17)
164F: 2B          dec  hl
1650: DD 74 16    ld   (ix+$16),h
1653: DD 75 17    ld   (ix+$17),l
1656: C9          ret


1657: DD CB 12 66 bit  4,(ix+$12)
165B: C0          ret  nz
165C: CB 6F       bit  5,a
165E: 20 11       jr   nz,$1671
1660: 3A 02 E0    ld   a,(FRAME_SYNC)
1663: E6 03       and  $03
1665: 47          ld   b,a
1666: DD 7E 1F    ld   a,(ix+$1f)
1669: E6 03       and  $03
166B: B8          cp   b
166C: 20 03       jr   nz,$1671
166E: DD 34 10    inc  (ix+$10)
1671: DD 7E 13    ld   a,(ix+ITEM_TYPE)
1674: 21 AD 16    ld   hl,$16AD
1677: E7          rst	INDEX_A_PLUS_HL
1678: 08          ex   af,af'
1679: DD 7E 02    ld   a,(ix+$02)
167C: C6 07       add  a,$07
167E: 0F          rrca
167F: 0F          rrca
1680: 0F          rrca
1681: 0F          rrca
1682: E6 0F       and  $0F
1684: 47          ld   b,a
1685: 21 B6 16    ld   hl,$16B6
1688: DF          rst	ADD_A_TO_HL
1689: 4E          ld   c,(hl)
168A: 08          ex   af,af'
168B: 81          add  a,c
168C: 4F          ld   c,a
168D: 78          ld   a,b
168E: 87          add  a,a
168F: 87          add  a,a
1690: 47          ld   b,a
1691: 87          add  a,a
1692: 80          add  a,b
1693: 47          ld   b,a
1694: DD 7E 10    ld   a,(ix+$10)
1697: E6 03       and  $03
1699: FE 03       cp   $03
169B: 20 02       jr   nz,$169F
169D: 3E 01       ld   a,$01
169F: 87          add  a,a
16A0: 87          add  a,a
16A1: 80          add  a,b
16A2: 21 C6 16    ld   hl,$16C6
16A5: E7          rst	INDEX_A_PLUS_HL
16A6: DD 77 1E    ld   (ix+$1e),a
16A9: 23          inc  hl
16AA: C3 C2 8D    jp   $8DC2


; 16 directions x 3 poses x 4 bytes. Each pose starts with the layout then up to three codes.
; Direction * 12 + pose * 4. Phase 3 reuses pose 1. See $168D and $8DC2.
INFANTRY_COLOURS:
16AD:   db  $00,$00,$10,$00,$10,$00,$10,$20,$30   ; attribute contributions by type, followed immediately by flip bytes

INFANTRY_FLIPS:
16B6:   db  $00,$00,$00,$00,$00,$08,$08,$08,$08,$08,$08,$08,$00,$00,$00,$00   ; $08 reflects the sprite

INFANTRY_POSES:
16C6:   db  $01,$40,$48,$49,$00,$42,$4A,$00,$00,$40,$41,$00   ; angle $00 right
16D2:   db  $00,$43,$4B,$00,$00,$44,$4C,$00,$00,$44,$45,$00   ; angle $10
16DE:   db  $00,$46,$4E,$00,$00,$47,$4F,$00,$00,$46,$4D,$00   ; angle $20 up-right
16EA:   db  $00,$50,$58,$00,$00,$51,$59,$00,$00,$51,$52,$00   ; angle $30
16F6:   db  $00,$53,$5B,$00,$00,$54,$5C,$00,$00,$53,$5A,$00   ; angle $40 up
1702:   db  $00,$50,$58,$00,$00,$51,$59,$00,$00,$51,$52,$00   ; angle $50
170E:   db  $00,$46,$4E,$00,$00,$47,$4F,$00,$00,$46,$4D,$00   ; angle $60 up-left
171A:   db  $00,$43,$4B,$00,$00,$44,$4C,$00,$00,$44,$45,$00   ; angle $70
1726:   db  $01,$40,$49,$48,$00,$42,$4A,$00,$00,$40,$41,$00   ; angle $80 left
1732:   db  $00,$65,$6D,$00,$00,$66,$6E,$00,$00,$66,$67,$00   ; angle $90
173E:   db  $00,$63,$6B,$00,$00,$64,$6C,$00,$00,$63,$6A,$00   ; angle $A0 down-left
174A:   db  $00,$60,$68,$5B,$00,$61,$69,$5B,$00,$60,$62,$5B   ; angle $B0
1756:   db  $00,$55,$5D,$00,$00,$56,$5E,$00,$00,$55,$57,$00   ; angle $C0 down
1762:   db  $00,$60,$68,$5B,$00,$61,$69,$5B,$00,$60,$62,$5B   ; angle $D0
176E:   db  $00,$63,$6B,$00,$00,$64,$6C,$00,$00,$63,$6A,$00   ; angle $E0 down-right
177A:   db  $00,$65,$6D,$00,$00,$66,$6E,$00,$00,$66,$67,$00   ; angle $F0


; Ordinary death sequence. Saved status selects drawing before the next tick. Type $0A branches separately.
1786: CD 91 15    call $1591
1789: DD 7E 00    ld   a,(ix+TABLE_STATUS)
178C: FE 3F       cp   $3F
178E: D2 EE 17    jp   nc,$17EE
1791: 47          ld   b,a
1792: DD 35 00    dec  (ix+TABLE_STATUS)
1795: CA DD 17    jp   z,$17DD
1798: DD 7E 13    ld   a,(ix+ITEM_TYPE)
179B: FE 0A       cp   $0A
179D: C8          ret  z
179E: 78          ld   a,b
179F: CB 47       bit  0,a
17A1: 28 1B       jr   z,$17BE
17A3: 21 B6 17    ld   hl,$17B6
17A6: CB 5F       bit  3,a
17A8: 28 03       jr   z,$17AD
17AA: 21 BA 17    ld   hl,$17BA
17AD: 4E          ld   c,(hl)
17AE: 23          inc  hl
17AF: DD 36 1E 02 ld   (ix+$1e),$02
17B3: C3 C2 8D    jp   $8DC2


; Ordinary infantry. $17AF forces layout 2. Here the first byte holds flags.
; Even counts show one $79 at Y+8 via $17BE. Saved count 1 releases the slot at $17DD.
FALL_MIRROR:
17B6:   db  $08,$71,$70,$78   ; odd, bit 3 clear

FALL_NORMAL:
17BA:   db  $00,$70,$71,$78   ; odd, bit 3 set

17BE: DD 7E 03    ld   a,(ix+TABLE_X_coord)
17C1: FD 77 02    ld   (iy+sprite_x),a
17C4: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
17C7: C6 08       add  a,$08
17C9: FD 77 03    ld   (iy+sprite_y),a
17CC: FD 36 00 79 ld   (iy+$00),$79
17D0: FD 36 01 00 ld   (iy+sprite_flags),$00
17D4: FD 36 06 00 ld   (iy+sprite2_x),$00
17D8: FD 36 0A 00 ld   (iy+sprite3_x),$00
17DC: C9          ret

17DD: AF          xor  a
17DE: DD 77 00    ld   (ix+TABLE_STATUS),a
17E1: DD 77 03    ld   (ix+TABLE_X_coord),a
17E4: FD 77 02    ld   (iy+sprite_x),a
17E7: FD 77 06    ld   (iy+sprite2_x),a
17EA: FD 77 0A    ld   (iy+sprite3_x),a
17ED: C9          ret

; Load $20 and issue hit command $14. The current pose survives this first tick.
17EE: DD 36 00 20 ld   (ix+TABLE_STATUS),$20
17F2: CD 98 86    call SFX_KILL
17F5: DD 7E 13    ld   a,(ix+ITEM_TYPE)
17F8: E6 0F       and  $0F
17FA: 21 27 18    ld   hl,$1827
17FD: DF          rst	ADD_A_TO_HL
17FE: 16 05       ld   d,$05
1800: 5E          ld   e,(hl)
1801: FF          rst  ADD_DE_TO_EVENT
1802: DD 7E 13    ld   a,(ix+ITEM_TYPE)
1805: FE 0A       cp   $0A
1807: C0          ret  nz
1808: DD 36 04 00 ld   (ix+TABLE_X_low),$00
180C: 11 17 18    ld   de,$1817
180F: FD E5       push iy
1811: CD 88 2B    call HW_SPRITE_UPDATER
1814: FD E1       pop  iy
1816: C9          ret

1817:		db	$03, $60, $00, $55, $10, $57, $00, $ff, $02, $70, $71, $78, $02, $79, $7a, $72
1827:		db	$03, $03, $05, $02, $03, $04, $03, $05, $05, $05, $0a, $02, $02, $02, $02, $02

1837: 3A 62 E0    ld   a,($E062)
183A: A7          and  a
183B: 28 03       jr   z,$1840
183D: DD 35 05    dec  (ix+TABLE_Y_coord)
1840: DD 66 03    ld   h,(ix+TABLE_X_coord)
1843: DD 6E 04    ld   l,(ix+TABLE_X_low)
1846: DD 56 05    ld   d,(ix+TABLE_Y_coord)
1849: DD 5E 06    ld   e,(ix+TABLE_Y_low)
184C: DD 74 07    ld   (ix+TABLE_new_X_high),h
184F: DD 75 08    ld   (ix+TABLE_new_X_low),l
1852: DD 72 09    ld   (ix+TABLE_new_Y_high),d
1855: DD 73 0A    ld   (ix+TABLE_new_Y_low),e
1858: C9          ret


; A zero shared delay permits a test. The individual slot phase must also match.
1859: DD 7E 1F    ld   a,(ix+$1f)
185C: E6 0F       and  $0F
185E: 47          ld   b,a
185F: 3A 02 E0    ld   a,(FRAME_SYNC)
1862: E6 0F       and  $0F
1864: B8          cp   b
1865: C0          ret  nz
1866: C3 11 94    jp   $9411


UPDATE_GUNNER_SANDBAG:
1869: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
186C: 34          inc  (hl)
186D: CD 8D 3A    call ADJUST_Y_POSITION
1870: 3A 9C E0    ld   a,($E09C)
1873: A7          and  a
1874: 28 09       jr   z,$187F
1876: 21 21 10    ld   hl,$1021
1879: 11 21 10    ld   de,$1021
187C: CD E1 1A    call $1AE1
187F: DD 7E 05    ld   a,(ix+TABLE_Y_coord)	; Y coordinate
1882: A7          and  a	; compare with 0 (z80 short cut)
1883: CA A7 3A    jp   z,REMOVE_SPRITES	; check if 0

; Below Y=$74 take the $1C17 transfer. At $74 the gunner can still hold position.
1886: FE 74       cp   $74	; check if $74 (strange position!) for Y coordinate
1888: DA 17 1C    jp   c,$1C17
188B: CD E1 1B    call $1BE1	; some animation countdown timer
188E: DD 7E 08    ld   a,(ix+TABLE_new_X_low)	; Get frame number
1891: 21 D7 18    ld   hl,$18D7
1894: EF          rst  $28	; Get e then d from ( a*2 + hl)
1895: C3 D8 1C    jp   SPRITE_UPDATE_DE	; Get
1898: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
189B: 34          inc  (hl)
189C: CD 1F 19    call $191F
189F: 3A 00 E1    ld   a,(PLAYER_DATA)
18A2: 3C          inc  a
18A3: 20 25       jr   nz,$18CA
18A5: 06 10       ld   b,$10
18A7: DD CB 14 4E bit  1,(ix+$14)
18AB: 28 02       jr   z,$18AF
18AD: 06 08       ld   b,$08
18AF: 3A 05 E1    ld   a,(PLAYER_Y)
18B2: DD 96 05    sub  (ix+TABLE_Y_coord)
18B5: FE 08       cp   $08
18B7: 30 11       jr   nc,$18CA
18B9: 3A 03 E1    ld   a,(PLAYER_X)
18BC: DD 96 03    sub  (ix+TABLE_X_coord)
18BF: C6 10       add  a,$10
18C1: FE 40       cp   $40
18C3: 30 05       jr   nc,$18CA
18C5: 3E 3F       ld   a,$3F	; You've just been killed
18C7: 32 00 E1    ld   (PLAYER_DATA),a
18CA: 11 EF 18    ld   de,$18EF
18CD: DD 7E 14    ld   a,(ix+$14)
18D0: 21 E7 18    ld   hl,$18E7
18D3: EF          rst	INDEX_ED_AT_2A_PLUS_HL
18D4: C3 88 2B    jp   HW_SPRITE_UPDATER


; Eight code/attribute pairs read at $1891. The $18 bytes include reflection. The pointer list starts at $18E7.
COVER_GUNNER_POSES:
18D7:   db  $EF,$18
18D9:   db  $EF,$18
18DB:   db  $F7,$18
18DD:   db  $F6,$18
18DF:   db  $F5,$10
18E1:   db  $F6,$10
18E3:   db  $F7,$10
18E5:   db  $EF,$10

18E7:		dw	$18EF
18E9:		dw	$18FD
18EB:		dw	$190B
18ED:		dw	$1915

18EF:		db	$06, $50, $00, $59, $10, $5a, $20, $5b, $01, $51, $11, $52, $21, $53
18FD:		db	$06, $58, $20, $59, $10, $5a, $00, $5b, $21, $51, $11, $52, $01, $53
190B:		db	$04, $70, $00, $68, $10, $69, $20, $6a, $11, $60
1915:		db	$04, $78, $20, $68, $10, $69, $00, $6a, $11, $60

191F: CD 8D 3A    call $3A8D
1922: 3A 02 E0    ld   a,(FRAME_SYNC)
1925: E6 07       and  $07
1927: 20 11       jr   nz,$193A
1929: DD 46 05    ld   b,(ix+TABLE_Y_coord)
192C: 3A 05 E1    ld   a,(PLAYER_Y)
192F: 90          sub  b
1930: 30 05       jr   nc,$1937
1932: DD 35 05    dec  (ix+TABLE_Y_coord)
1935: 18 03       jr   $193A
1937: DD 34 05    inc  (ix+TABLE_Y_coord)
193A: 3A 00 E1    ld   a,(PLAYER_DATA)
193D: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1940: FE 02       cp   $02
1942: 30 04       jr   nc,$1948
1944: E1          pop  hl
1945: C3 A7 3A    jp   REMOVE_SPRITES
1948: DD CB 14 46 bit  0,(ix+$14)
194C: 28 18       jr   z,$1966
194E: DD 34 03    inc  (ix+TABLE_X_coord)
1951: 3A 02 E0    ld   a,(FRAME_SYNC)
1954: E6 01       and  $01
1956: C8          ret  z
1957: DD 34 03    inc  (ix+TABLE_X_coord)
195A: DD 7E 03    ld   a,(ix+TABLE_X_coord)
195D: C6 20       add  a,$20
195F: FE 03       cp   $03
1961: D0          ret  nc
1962: E1          pop  hl
1963: C3 A7 3A    jp   REMOVE_SPRITES
1966: DD 35 03    dec  (ix+TABLE_X_coord)
1969: 3A 02 E0    ld   a,(FRAME_SYNC)
196C: E6 01       and  $01
196E: C8          ret  z
196F: DD 35 03    dec  (ix+TABLE_X_coord)
1972: DD 7E 03    ld   a,(ix+TABLE_X_coord)
1975: C6 10       add  a,$10
1977: FE 03       cp   $03
1979: D0          ret  nc
197A: E1          pop  hl
197B: C3 A7 3A    jp   REMOVE_SPRITES
197E: CD 8D 3A    call ADJUST_Y_POSITION
1981: DD 66 04    ld   h,(ix+TABLE_X_low)
1984: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
1987: 11 FE FF    ld   de,$FFFE
198A: 19          add  hl,de
198B: DD 74 04    ld   (ix+TABLE_X_low),h
198E: DD 75 05    ld   (ix+TABLE_Y_coord),l
1991: 7C          ld   a,h
1992: A7          and  a
1993: C8          ret  z
1994: 7D          ld   a,l
1995: FE D0       cp   $D0
1997: D0          ret  nc
1998: E1          pop  hl
1999: C3 A7 3A    jp   REMOVE_SPRITES
199C: CD 7E 19    call $197E
199F: CD A8 19    call $19A8
19A2: 11 C7 19    ld   de,$19C7
19A5: C3 88 2B    jp   HW_SPRITE_UPDATER
19A8: 3A 00 E1    ld   a,(PLAYER_DATA)
19AB: 3C          inc  a
19AC: C0          ret  nz
19AD: 3A 05 E1    ld   a,(PLAYER_Y)
19B0: DD 96 05    sub  (ix+TABLE_Y_coord)
19B3: FE 20       cp   $20
19B5: D0          ret  nc
19B6: 3A 03 E1    ld   a,(PLAYER_X)
19B9: DD 96 03    sub  (ix+TABLE_X_coord)
19BC: C6 0C       add  a,$0C
19BE: FE 29       cp   $29
19C0: D0          ret  nc
19C1: 3E 3F       ld   a,$3F
19C3: 32 00 E1    ld   (PLAYER_DATA),a
19C6: C9          ret

19c7:		db	$04, $50, $00, $f8, $10, $f9, $01, $f0, $11, $f1

19D1: CD 7E 19    call $197E
19D4: CD A8 19    call $19A8
19D7: 11 E0 19    ld   de,$19E0
19DA: CD 88 2B    call HW_SPRITE_UPDATER
19DD: C3 88 2B    jp   HW_SPRITE_UPDATER

19e0:		db	$03, $50, $00, $f5, $01, $ed, $02, $e5
19e8:		db	$03, $58, $10, $f5, $11, $ed, $12, $e5

UPDATE_BARRACK_DOOR:
19F0: CD 8D 3A    call ADJUST_Y_POSITION
19F3: CD 55 1A    call $1A55
19F6: CD 22 1A    call $1A22
19F9: 11 49 1A    ld   de,$1A49
19FC: CD 88 2B    call HW_SPRITE_UPDATER
19FF: DD 46 03    ld   b,(ix+TABLE_X_coord)
1A02: DD 4E 05    ld   c,(ix+TABLE_Y_coord)
1A05: C5          push bc
1A06: DD 7E 16    ld   a,(ix+$16)
1A09: 67          ld   h,a
1A0A: 80          add  a,b
1A0B: C6 FE       add  a,$FE
1A0D: DD 77 03    ld   (ix+TABLE_X_coord),a
1A10: 7C          ld   a,h
1A11: 81          add  a,c
1A12: C6 0C       add  a,$0C
1A14: DD 77 05    ld   (ix+TABLE_Y_coord),a
1A17: D4 88 2B    call nc,HW_SPRITE_UPDATER
1A1A: C1          pop  bc
1A1B: DD 70 03    ld   (ix+TABLE_X_coord),b
1A1E: DD 71 05    ld   (ix+TABLE_Y_coord),c
1A21: C9          ret
1A22: 3A 02 E0    ld   a,(FRAME_SYNC)
1A25: E6 03       and  $03
1A27: C0          ret  nz
1A28: DD 7E 14    ld   a,(ix+$14)
1A2B: E6 03       and  $03
1A2D: C8          ret  z
1A2E: 3D          dec  a
1A2F: 28 02       jr   z,$1A33
1A31: 18 0D       jr   $1A40
1A33: DD 35 16    dec  (ix+$16)
1A36: DD 7E 16    ld   a,(ix+$16)
1A39: FE F4       cp   $F4
1A3B: D0          ret  nc
1A3C: DD 34 14    inc  (ix+$14)
1A3F: C9          ret
1A40: DD 34 16    inc  (ix+$16)
1A43: C0          ret  nz
1A44: DD 36 14 00 ld   (ix+$14),$00
1A48: C9          ret

1A49:   db      $02, $90, $01, $55, $00, $5d
1A4F:   db      $02, $90, $11, $54, $10, $5c

1A55: DD 7E 14    ld   a,(ix+$14)
1A58: A7          and  a
1A59: C0          ret  nz
1A5A: DD 7E 04    ld   a,(ix+TABLE_X_low)
1A5D: A7          and  a
1A5E: C0          ret  nz
1A5F: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1A62: FE 20       cp   $20
1A64: D8          ret  c
1A65: 3A F6 E0    ld   a,(ENEMY_TIMER)
1A68: A7          and  a
1A69: C0          ret  nz
1A6A: DD 7E 03    ld   a,(ix+TABLE_X_coord)
1A6D: C6 0D       add  a,$0D
1A6F: 67          ld   h,a
1A70: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1A73: C6 0D       add  a,$0D
1A75: 6F          ld   l,a
1A76: DD E5       push ix
1A78: DD 21 00 E6 ld   ix,ENEMY_SPRITES
1A7C: 3A F4 E0    ld   a,(MAX_ENEMY)
1A7F: 47          ld   b,a
1A80: 11 20 00    ld   de,$0020
1A83: DD 7E 00    ld   a,(ix+TABLE_STATUS)
1A86: A7          and  a
1A87: 28 07       jr   z,$1A90
1A89: DD 19       add  ix,de
1A8B: 10 F6       djnz $1A83
1A8D: DD E1       pop  ix
1A8F: C9          ret

1A90: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
1A94: DD 36 01 C0 ld   (ix+$01),$C0
1A98: DD 36 02 C0 ld   (ix+$02),$C0
1A9C: DD 74 03    ld   (ix+TABLE_X_coord),h
1A9F: DD 74 07    ld   (ix+TABLE_new_X_high),h
1AA2: DD 75 05    ld   (ix+TABLE_Y_coord),l
1AA5: DD 75 09    ld   (ix+TABLE_new_Y_high),l
1AA8: DD 36 13 09 ld   (ix+ITEM_TYPE),$09
1AAC: DD 36 14 00 ld   (ix+$14),$00
1AB0: DD 36 15 0C ld   (ix+TABLE_COUNTDOWN),$0C
1AB4: DD 36 18 18 ld   (ix+$18),$18
1AB8: DD 71 17    ld   (ix+$17),c
1ABB: DD 70 1F    ld   (ix+$1f),b
1ABE: DD 36 0B 00 ld   (ix+TABLE_X_Add_low),$00
1AC2: DD 36 0C 00 ld   (ix+TABLE_X_Add_high),$00
1AC6: DD 36 0D FF ld   (ix+$0d),$FF
1ACA: DD 36 0E 00 ld   (ix+$0e),$00
1ACE: DD 36 0F 00 ld   (ix+$0f),$00
1AD2: CD C4 95    call $95C4
1AD5: 3A F5 E0    ld   a,(ENEMY_TIMER_RESET)
1AD8: 32 F6 E0    ld   (ENEMY_TIMER),a
1ADB: DD E1       pop  ix
1ADD: DD 34 14    inc  (ix+$14)
1AE0: C9          ret

1AE1: 3A 9D E0    ld   a,($E09D)
1AE4: DD 96 03    sub  (ix+TABLE_X_coord)
1AE7: 84          add  a,h
1AE8: BD          cp   l
1AE9: D0          ret  nc
1AEA: 3A 9E E0    ld   a,($E09E)
1AED: DD 96 05    sub  (ix+TABLE_Y_coord)
1AF0: 82          add  a,d
1AF1: BB          cp   e
1AF2: D0          ret  nc
1AF3: DD 36 00 3F ld   (ix+TABLE_STATUS),$3F
1AF7: C9          ret
1AF8: CD 8D 3A    call ADJUST_Y_POSITION
1AFB: CD 96 1B    call $1B96
1AFE: CD 48 1B    call $1B48
1B01: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1B04: FE E0       cp   $E0
1B06: D0          ret  nc
1B07: F5          push af
1B08: DD 46 15    ld   b,(ix+TABLE_COUNTDOWN)
1B0B: 80          add  a,b
1B0C: C6 07       add  a,$07
1B0E: DD 77 05    ld   (ix+TABLE_Y_coord),a
1B11: 78          ld   a,b
1B12: FE 09       cp   $09
1B14: 30 0B       jr   nc,$1B21
1B16: 11 2C 1B    ld   de,$1B2C
1B19: CD 88 2B    call HW_SPRITE_UPDATER
1B1C: F1          pop  af
1B1D: DD 77 05    ld   (ix+TABLE_Y_coord),a
1B20: C9          ret
1B21: 11 3E 1B    ld   de,$1B3E
1B24: CD 88 2B    call HW_SPRITE_UPDATER
1B27: F1          pop  af
1B28: DD 77 05    ld   (ix+TABLE_Y_coord),a
1B2B: C9          ret

1B2C:		db	$08, $50, $00, $af, $10, $af, $20, $af, $30, $af, $01, $af, $11, $af, $21, $af, $31, $af
1B3E:		db	$04, $50, $00, $af, $10, $af, $20, $af, $30, $af

1B48: 3A 94 E0    ld   a,($E094)
1B4B: A7          and  a
1B4C: 28 09       jr   z,$1B57
1B4E: DD 36 14 01 ld   (ix+$14),$01
1B52: 3E 00       ld   a,$00
1B54: 32 94 E0    ld   ($E094),a
1B57: DD 7E 14    ld   a,(ix+$14)
1B5A: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$1b63	; Table 0
		dw	$1b64	; Table 1
		dw	$1b78	; Table 2
		dw	$1b87	; Table 3

1B63: C9          ret

1B64: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
1B67: FE 19       cp   $19
1B69: 30 04       jr   nc,$1B6F
1B6B: DD 34 15    inc  (ix+TABLE_COUNTDOWN)
1B6E: C9          ret
1B6F: DD 36 16 1E ld   (ix+$16),$1E
1B73: DD 36 14 02 ld   (ix+$14),$02
1B77: C9          ret

1B78: DD 7E 16    ld   a,(ix+$16)
1B7B: A7          and  a
1B7C: 28 04       jr   z,$1B82
1B7E: DD 35 16    dec  (ix+$16)
1B81: C9          ret
1B82: DD 36 14 03 ld   (ix+$14),$03
1B86: C9          ret

1B87: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
1B8A: A7          and  a
1B8B: 28 04       jr   z,$1B91
1B8D: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
1B90: C9          ret
1B91: DD 36 14 00 ld   (ix+$14),$00
1B95: C9          ret
1B96: 11 9F 1B    ld   de,$1B9F
1B99: CD 88 2B    call HW_SPRITE_UPDATER
1B9C: C3 88 2B    jp   HW_SPRITE_UPDATER

1b9f:		db	$04, $50, $00, $b6, $01, $ae, $02, $a6, $12, $a7
1ba9:		db	$04, $58, $30, $b6, $31, $ae, $32, $a6, $22, $a7

UPDATE_SANDBAG:
1BB3: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
1BB6: 34          inc  (hl)
1BB7: CD 8D 3A    call ADJUST_Y_POSITION
1BBA: 3A 9C E0    ld   a,($E09C)
1BBD: A7          and  a
1BBE: 28 09       jr   z,$1BC9
1BC0: 21 21 10    ld   hl,$1021
1BC3: 11 21 10    ld   de,$1021
1BC6: CD E1 1A    call $1AE1
1BC9: DD 7E 05    ld   a,(ix+TABLE_Y_coord)	; Get y cord
1BCC: A7          and  a
1BCD: CA A7 3A    jp   z,REMOVE_SPRITES
1BD0: FE 74       cp   $74	; position down screen
1BD2: 38 43       jr   c,$1C17
1BD4: CD E1 1B    call $1BE1
1BD7: DD 7E 08    ld   a,(ix+TABLE_new_X_low)
1BDA: 21 40 1C    ld   hl,$1C40
1BDD: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1BDE: C3 D8 1C    jp   SPRITE_UPDATE_DE	; update hardware sprite and exit


1BE1: DD 35 15    dec  (ix+TABLE_COUNTDOWN)	; countdown timer
1BE4: 28 44       jr   z,$1C2A
1BE6: DD CB 14 46 bit  0,(ix+$14)
1BEA: C8          ret  z
1BEB: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
1BEE: 47          ld   b,a
1BEF: E6 0F       and  $0F
1BF1: C0          ret  nz
1BF2: CD E2 6C    call $6CE2
1BF5: 47          ld   b,a
1BF6: FE 9C       cp   $9C
1BF8: 38 1C       jr   c,$1C16
1BFA: FE E4       cp   $E4
1BFC: 30 18       jr   nc,$1C16
1BFE: DD 70 02    ld   (ix+$02),b
1C01: C6 08       add  a,$08
1C03: 0F          rrca
1C04: 0F          rrca
1C05: 0F          rrca
1C06: 0F          rrca
1C07: E6 07       and  $07
1C09: DD 77 08    ld   (ix+TABLE_new_X_low),a
1C0C: 21 1A 1C    ld   hl,$1C1A
1C0F: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1C10: 63          ld   h,e
1C11: 6A          ld   l,d
1C12: CD FD 93    call $93FD
1C15: C9          ret
1C16: E1          pop  hl
1C17: C3 50 1C    jp   $1C50

1C1A:		db	$f2, $f4
1C1C:		db	$f2, $f4
1C1E:		db	$f4, $f4
1C20:		db	$fc, $f4
1C22:		db	$01, $f4
1C24:		db	$04, $f4
1C26:		db	$0c, $f4
1C28:		db	$0e, $f4

1C2A: DD 7E 14    ld   a,(ix+$14)	; timer restart
1C2D: 3C          inc  a
1C2E: E6 01       and  $01	; 0 or 1 only
1C30: DD 77 14    ld   (ix+$14),a
1C33: A7          and  a
1C34: 28 05       jr   z,$1C3B	; alternate between two countdowns
1C36: DD 36 15 80 ld   (ix+TABLE_COUNTDOWN),$80	; $80 value here
1C3A: C9          ret
1C3B: DD 36 15 3C ld   (ix+TABLE_COUNTDOWN),$3C	; and $3c this value here first countdown is this one
1C3F: C9          ret

1c40:		db	$a3, $18
1c42:		db	$a3, $18
1c44:		db 	$a2, $18
1c46:		db 	$a1, $18
1c48:		db	$a0, $10		; Man with gun with palette 1
1c4a:		db	$a1, $10
1c4c:		db	$a2, $10
1c4e:		db	$a3, $10


; Gunner handoff. Reserve infantry first, then remove the old object. +7 at $1C58 is a visible step.
1C50: DD E5       push IX
1C52: DD 66 03    ld   h,(ix+TABLE_X_coord)
1C55: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1C58: C6 07       add  a,$07
1C5A: 6F          ld   l,a
1C5B: DD 4E 1F    ld   c,(ix+$1f)
1C5E: DD 21 00 E6 ld   ix,ENEMY_SPRITES
1C62: 11 20 00    ld   de,$0020
1C65: 06 08       ld   b,$08
1C67: DD 7E 00    ld   a,(ix+TABLE_STATUS)
1C6A: A7          and  a
1C6B: 28 07       jr   z,$1C74
1C6D: DD 19       add  ix,de
1C6F: 10 F6       djnz $1C67
1C71: DD E1       pop  ix
1C73: C9          ret

1C74: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
1C78: DD 36 01 40 ld   (ix+$01),$40
1C7C: DD 36 02 40 ld   (ix+$02),$40
1C80: DD 74 03    ld   (ix+TABLE_X_coord),h
1C83: DD 74 07    ld   (ix+TABLE_new_X_high),h
1C86: DD 75 05    ld   (ix+TABLE_Y_coord),l
1C89: DD 75 09    ld   (ix+TABLE_new_Y_high),l
1C8C: DD 36 13 02 ld   (ix+ITEM_TYPE),$02
1C90: DD 36 14 00 ld   (ix+$14),$00
1C94: DD 36 18 00 ld   (ix+$18),$00
1C98: DD 36 15 10 ld   (ix+TABLE_COUNTDOWN),$10
1C9C: DD 70 1F    ld   (ix+$1f),b
1C9F: 79          ld   a,c
1CA0: E6 03       and  $03
1CA2: 21 C1 1C    ld   hl,$1CC1
1CA5: 87          add  a,a
1CA6: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1CA7: DD 72 0B    ld   (ix+TABLE_X_Add_low),d
1CAA: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
1CAD: 4E          ld   c,(hl)
1CAE: 23          inc  hl
1CAF: 46          ld   b,(hl)
1CB0: DD 70 0D    ld   (ix+$0d),b
1CB3: DD 71 0E    ld   (ix+$0e),c
1CB6: DD E1       pop  ix
1CB8: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
1CBC: FD 36 02 00 ld   (iy+sprite_x),$00
1CC0: C9          ret


; Four X/Y pairs for $1CA2 and $1E57. Index with descending object count AND 3.
GUNNER_ESCAPE:
1CC1:   dw  $FFA0,$00B8   ; raw X=$FFA0 Y=$00B8
1CC5:   dw  $0060,$00B8   ; raw X=$0060 Y=$00B8
1CC9:   dw  $FFD0,$00C8   ; raw X=$FFD0 Y=$00C8
1CCD:   dw  $0030,$00C8   ; raw X=$0030 Y=$00C8

1CD1: 0F          rrca
1CD2: 0F          rrca
1CD3: 0F          rrca
1CD4: 0F          rrca
1CD5: E6 0F       and  $0F
1CD7: EF          rst	INDEX_ED_AT_2A_PLUS_HL


		; e sprite number, d is flags, x and y as per table entries.
SPRITE_UPDATE_DE:
1CD8: FD 73 00    ld   (iy+sprite_number),e	; sprite number passed from e
1CDB: FD 72 01    ld   (iy+sprite_flags),d	; flags from d
1CDE: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; x cord in table
1CE1: FD 77 02    ld   (iy+sprite_x),a	; as x
1CE4: DD 7E 05    ld   a,(ix+TABLE_Y_coord)	; and table in y as the y
1CE7: FD 77 03    ld   (iy+sprite_y),a	; save to hardware sprite
1CEA: C9          ret

1CEB: DD 36 00 3F ld   (ix+TABLE_STATUS),$3F
1CEF: DD 36 04 00 ld   (ix+TABLE_X_low),$00
1CF3: C9          ret

UPDATE_PRISONER:
1CF4: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
1CF7: 34          inc  (hl)
1CF8: 3A BC E0    ld   a,($E0BC)
1CFB: A7          and  a
1CFC: 28 ED       jr   z,$1CEB
1CFE: CD 10 1D    call $1D10
1D01: 21 A1 1E    ld   hl,PRISONER_ANIMATION
1D04: 3A 02 E0    ld   a,(FRAME_SYNC)	; three frame animations
1D07: 0F          rrca
1D08: 0F          rrca
1D09: 0F          rrca
1D0A: E6 03       and  $03	; yes we ask for just 4, but actually only three in the data table
1D0C: EF          rst  $28	; call MULTIPLY_A_BY_2_ADD_TO_HL_LOAD_DE_FROM_HL
1D0D: C3 88 2B    jp   HW_SPRITE_UPDATER

1D10: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
1D13: A7          and  a
1D14: 28 03       jr   z,$1D19
1D16: DD 35 05    dec  (ix+TABLE_Y_coord)
1D19: DD 7E 14    ld   a,(ix+$14)
1D1C: E6 01       and  $01
1D1E: 28 39       jr   z,$1D59
1D20: DD 66 03    ld   h,(ix+TABLE_X_coord)
1D23: DD 6E 04    ld   l,(ix+TABLE_X_low)
1D26: DD 56 0B    ld   d,(ix+TABLE_X_Add_low)
1D29: DD 5E 0C    ld   e,(ix+TABLE_X_Add_high)
1D2C: 19          add  hl,de
1D2D: DD 74 03    ld   (ix+TABLE_X_coord),h
1D30: DD 75 04    ld   (ix+TABLE_X_low),l
1D33: 7C          ld   a,h
1D34: FE F8       cp   $F8
1D36: 38 04       jr   c,$1D3C
1D38: E1          pop  hl
1D39: C3 A7 3A    jp   REMOVE_SPRITES
1D3C: DD 66 05    ld   h,(ix+TABLE_Y_coord)
1D3F: DD 6E 06    ld   l,(ix+TABLE_Y_low)
1D42: DD 56 0D    ld   d,(ix+$0d)
1D45: DD 5E 0E    ld   e,(ix+$0e)
1D48: 19          add  hl,de
1D49: DD 74 05    ld   (ix+TABLE_Y_coord),h
1D4C: DD 75 06    ld   (ix+TABLE_Y_low),l
1D4F: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1D52: FE F8       cp   $F8
1D54: D8          ret  c
1D55: E1          pop  hl
1D56: C3 A7 3A    jp   REMOVE_SPRITES
1D59: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1D5C: FE A0       cp   $A0
1D5E: D0          ret  nc
1D5F: DD 34 14    inc  (ix+$14)
1D62: C9          ret

		; Guards which are matching the prison only used a few times in game.
UPDATE_GUARDS:
1D63: CD 10 1D    call $1D10
1D66: CD 78 1D    call $1D78
1D69: 21 BB 1E    ld   hl,GUARDS_MARCHING
1D6C: 3A 02 E0    ld   a,(FRAME_SYNC)
1D6F: 0F          rrca
1D70: 0F          rrca
1D71: 0F          rrca
1D72: E6 03       and  $03
1D74: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1D75: C3 88 2B    jp   HW_SPRITE_UPDATER

			; IX = pointer to ???
			; Looks like player bullet to enemy collision detection here.

1D78: DD 66 03    ld   h,(ix+TABLE_X_coord)
1D7B: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
1D7E: DD E5       push ix
1D80: DD 21 00 E2 ld   ix,PLAYER_BULLETS
1D84: 11 20 00    ld   de,$0020
1D87: 06 06       ld   b,$06
1D89: DD 7E 00    ld   a,(ix+TABLE_STATUS)
1D8C: 3C          inc  a
1D8D: 20 21       jr   nz,$1DB0
1D8F: 7D          ld   a,l
1D90: DD 96 05    sub  (ix+TABLE_Y_coord)
1D93: FE 10       cp   $10
1D95: 30 19       jr   nc,$1DB0
1D97: DD 7E 03    ld   a,(ix+TABLE_X_coord)
1D9A: 94          sub  h
1D9B: C6 08       add  a,$08
1D9D: FE 11       cp   $11
1D9F: 30 0F       jr   nc,$1DB0
1DA1: DD 36 00 3F ld   (ix+TABLE_STATUS),$3F
1DA5: DD E1       pop  ix
1DA7: DD 36 00 3F ld   (ix+TABLE_STATUS),$3F
1DAB: DD 36 04 00 ld   (ix+TABLE_X_low),$00
1DAF: C9          ret

1DB0: DD 19       add  ix,de
1DB2: 10 D5       djnz $1D89
1DB4: DD E1       pop  ix
1DB6: C9          ret

UPDATE_LAUNCHER:
1DB7: DD 7E 16    ld   a,(ix+$16)
1DBA: A7          and  a
1DBB: 20 34       jr   nz,$1DF1

1DBD: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
1DC0: 34          inc  (hl)
1DC1: 3A 9C E0    ld   a,($E09C)
1DC4: A7          and  a
1DC5: 28 09       jr   z,$1DD0
1DC7: 21 21 10    ld   hl,$1021
1DCA: 11 29 10    ld   de,$1029
1DCD: CD E1 1A    call $1AE1
1DD0: CD 7B 1E    call $1E7B
1DD3: DD 7E 08    ld   a,(ix+TABLE_new_X_low)
1DD6: 21 38 1F    ld   hl,$1F38	; this is the mortan gun as this need higher priority to be in front of the man.
1DD9: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1DDA: CD D8 1C    call SPRITE_UPDATE_DE
1DDD: DD 7E 16    ld   a,(ix+$16)
1DE0: A7          and  a
1DE1: C0          ret  nz
1DE2: 11 04 00    ld   de,$0004
1DE5: FD 19       add  iy,de	; add another sprite
1DE7: DD 7E 14    ld   a,(ix+$14)
1DEA: 21 1C 1F    ld   hl,$1F1C	; this is the guy two halfs, head and body
1DED: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1DEE: C3 88 2B    jp   HW_SPRITE_UPDATER

1DF1: CD 8D 3A    call ADJUST_Y_POSITION
1DF4: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1DF7: A7          and  a
1DF8: CA A7 3A    jp   z,REMOVE_SPRITES
1DFB: DD 7E 08    ld   a,(ix+TABLE_new_X_low)
1DFE: 21 38 1F    ld   hl,$1F38
1E01: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1E02: C3 D8 1C    jp   SPRITE_UPDATE_DE

1E05: DD E5       push ix
1E07: DD 66 03    ld   h,(ix+TABLE_X_coord)
1E0A: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1E0D: C6 07       add  a,$07
1E0F: 6F          ld   l,a
1E10: DD 4E 1F    ld   c,(ix+$1f)
1E13: DD 21 00 E6 ld   ix,ENEMY_SPRITES
1E17: 11 20 00    ld   de,$0020
1E1A: 06 08       ld   b,$08
1E1C: DD 7E 00    ld   a,(ix+TABLE_STATUS)
1E1F: A7          and  a
1E20: 28 07       jr   z,$1E29
1E22: DD 19       add  ix,de
1E24: 10 F6       djnz $1E1C
1E26: DD E1       pop  ix
1E28: C9          ret

1E29: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
1E2D: DD 36 01 40 ld   (ix+$01),$40
1E31: DD 36 02 40 ld   (ix+$02),$40
1E35: DD 74 03    ld   (ix+TABLE_X_coord),h
1E38: DD 74 07    ld   (ix+TABLE_new_X_high),h
1E3B: DD 75 05    ld   (ix+TABLE_Y_coord),l
1E3E: DD 75 09    ld   (ix+TABLE_new_Y_high),l
1E41: DD 36 13 07 ld   (ix+ITEM_TYPE),$07
1E45: DD 36 14 00 ld   (ix+$14),$00
1E49: DD 36 18 00 ld   (ix+$18),$00
1E4D: DD 36 15 10 ld   (ix+TABLE_COUNTDOWN),$10
1E51: DD 70 1F    ld   (ix+$1f),b
1E54: 79          ld   a,c
1E55: E6 03       and  $03
1E57: 21 C1 1C    ld   hl,$1CC1
1E5A: 87          add  a,a
1E5B: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1E5C: DD 72 0B    ld   (ix+TABLE_X_Add_low),d
1E5F: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
1E62: 4E          ld   c,(hl)
1E63: 23          inc  hl
1E64: 46          ld   b,(hl)
1E65: DD 70 0D    ld   (ix+$0d),b
1E68: DD 71 0E    ld   (ix+$0e),c
1E6B: DD E1       pop  ix
1E6D: DD 36 16 01 ld   (ix+$16),$01
1E71: FD 36 06 00 ld   (iy+sprite2_x),$00
1E75: FD 36 0A 00 ld   (iy+sprite3_x),$00
1E79: E1          pop  hl
1E7A: C9          ret

1E7B: CD 8D 3A    call ADJUST_Y_POSITION
1E7E: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1E81: FE 78       cp   $78
1E83: DC 05 1E    call c,$1E05
1E86: DD 7E 14    ld   a,(ix+$14)
1E89: A7          and  a
1E8A: 28 52       jr   z,$1EDE
1E8C: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
1E8F: C0          ret  nz
1E90: DD 7E 14    ld   a,(ix+$14)
1E93: DD 34 14    inc  (ix+$14)
1E96: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$1eee	; Table 0
		dw	$1f0b	; Table 1
		dw	$1f17	; Table 2
		dw	$1f17	; Table 3
		dw	$1ed5	; Table 4

PRISONER_ANIMATION:
		dw	$1ea9	; Prisoner 0
		dw	$1eaf	; Prisoner 1
		dw	$1eb5	; Prisoner 2
		dw	$1eaf	; Prisoner 3

1ea9:		db	$02, $00, $01, $e0, $00, $e8		; Simple two sprites ontop of eachother
1eaf:		db	$02, $00, $01, $e1, $00, $e9
1eb5:		db	$02, $00, $01, $e2, $00, $ea

GUARDS_MARCHING:
		dw      $1ec3	; Prisioner Save Me 0
		dw	$1ec9	; Prisioner Save Me 1
		dw	$1ecf	; Prisioner Save Me 2
		dw	$1ec9	; Prisioner Save Me 3
1ec3:		db	$02, $00, $01, $f0, $00, $f8		; Again just two sprites ontop of eachother
1ec9:		db      $02, $00, $01, $f1, $00, $f9
1ecf:		db	$02, $00, $01, $f2, $00, $fa

1ED5: DD 36 14 00 ld   (ix+$14),$00
1ED9: DD 36 15 10 ld   (ix+TABLE_COUNTDOWN),$10
1EDD: C9          ret

1EDE: 3A 02 E0    ld   a,(FRAME_SYNC)
1EE1: E6 3F       and  $3F
1EE3: 47          ld   b,a
1EE4: DD 7E 1F    ld   a,(ix+$1f)
1EE7: E6 07       and  $07
1EE9: 87          add  a,a
1EEA: 87          add  a,a
1EEB: 87          add  a,a
1EEC: B8          cp   b
1EED: C0          ret  nz

1EEE: DD 34 14    inc  (ix+$14)
1EF1: DD 36 15 08 ld   (ix+TABLE_COUNTDOWN),$08
1EF5: CD E2 6C    call $6CE2
1EF8: CB 7F       bit  7,a
1EFA: 28 D9       jr   z,$1ED5
1EFC: DD 77 02    ld   (ix+$02),a
1EFF: C6 08       add  a,$08
1F01: 0F          rrca
1F02: 0F          rrca
1F03: 0F          rrca
1F04: 0F          rrca
1F05: E6 07       and  $07
1F07: DD 77 08    ld   (ix+TABLE_new_X_low),a
1F0A: C9          ret

1F0B: DD 36 15 08 ld   (ix+TABLE_COUNTDOWN),$08
1F0F: DD E5       push ix
1F11: CD 48 1F    call $1F48
1F14: DD E1       pop  ix
1F16: C9          ret

1F17: DD 36 15 10 ld   (ix+TABLE_COUNTDOWN),$10
1F1B: C9          ret

1f1c:		dw	$1f26
1f1e:		dw	$1f2c
1f20:		dw	$1f32
1f22:		dw	$1f2c
1f24:		dw	$1f26
1f26:		db	$02, $20, $01, $d0, $00, $d8
1f2c:		db	$02, $20, $01, $d1, $00, $d9
1f32:		db	$02, $20, $01, $d2, $00, $da

1f38:		db	$de, $18		; this is the mortar luncher as different pisitions
1f3a:		db	$de, $18
1f3c:		db	$dd, $18
1f3e:		db	$dc, $18
1f40:		db	$db, $10		; including above is the flip to go left to right in movement.
1f42:		db	$dc, $10
1f44:		db	$dd, $10
1f46:		db	$de, $10


; Shell allocator searches slots 7 down to 5, shared with map objects. Enemy grenades use 7 down to 3.
1F48: DD 4E 08    ld   c,(ix+TABLE_new_X_low)
1F4B: DD 66 03    ld   h,(ix+TABLE_X_coord)
1F4E: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
1F51: 11 14 FE    ld   de,ENEMY_GRENADES_SP
1F54: DD 21 E0 E5 ld   ix,$E5E0
1F58: DD 7E 00    ld   a,(ix+TABLE_STATUS)
1F5B: A7          and  a
1F5C: 28 1B       jr   z,$1F79
1F5E: 11 18 FE    ld   de,$FE18
1F61: DD 21 C0 E5 ld   ix,$E5C0
1F65: DD 7E 00    ld   a,(ix+TABLE_STATUS)
1F68: A7          and  a
1F69: 28 0E       jr   z,$1F79
1F6B: 11 1C FE    ld   de,$FE1C
1F6E: DD 21 A0 E5 ld   ix,$E5A0
1F72: DD 7E 00    ld   a,(ix+TABLE_STATUS)
1F75: A7          and  a
1F76: 28 01       jr   z,$1F79
1F78: C9          ret
1F79: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
1F7D: DD 36 13 04 ld   (ix+ITEM_TYPE),$04
1F81: DD 36 14 00 ld   (ix+$14),$00
1F85: DD 36 15 04 ld   (ix+TABLE_COUNTDOWN),$04
1F89: DD 36 1A 01 ld   (ix+TABLE_SPRITE_QTY),$01
1F8D: DD 72 1B    ld   (ix+$1b),d
1F90: DD 73 1C    ld   (ix+$1c),e
1F93: DD 71 02    ld   (ix+$02),c
1F96: DD 74 03    ld   (ix+TABLE_X_coord),h
1F99: DD 75 05    ld   (ix+TABLE_Y_coord),l
1F9C: DD 7E 02    ld   a,(ix+$02)
1F9F: 21 B5 1F    ld   hl,$1FB5
1FA2: EF          rst	INDEX_ED_AT_2A_PLUS_HL
1FA3: DD 7E 03    ld   a,(ix+TABLE_X_coord)
1FA6: 83          add  a,e
1FA7: DD 77 03    ld   (ix+TABLE_X_coord),a
1FAA: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1FAD: 82          add  a,d
1FAE: DD 77 05    ld   (ix+TABLE_Y_coord),a
1FB1: CD 42 86    call SFX_MORTAR
1FB4: C9          ret

; Signed offsets for the launcher projectile by facing.
SHELL_ORIGIN:
1FB5:   db  $FA,$09   ; index 00  dx=-6 dy=+9
1FB7:   db  $FA,$08   ; index 01  dx=-6 dy=+8
1FB9:   db  $FA,$07   ; index 02  dx=-6 dy=+7
1FBB:   db  $FC,$06   ; index 03  dx=-4 dy=+6
1FBD:   db  $04,$06   ; index 04  dx=+4 dy=+6
1FBF:   db  $06,$07   ; index 05  dx=+6 dy=+7
1FC1:   db  $06,$08   ; index 06  dx=+6 dy=+8
1FC3:   db  $06,$09   ; index 07  dx=+6 dy=+9

1FC5: CD 01 20    call $2001
1FC8: 0E 08       ld   c,$08
1FCA: DD 7E 02    ld   a,(ix+$02)
1FCD: FE 04       cp   $04
1FCF: 38 02       jr   c,$1FD3
1FD1: 0E 00       ld   c,$00
1FD3: FD 71 01    ld   (iy+sprite_flags),c
1FD6: DD 7E 14    ld   a,(ix+$14)
1FD9: FE 02       cp   $02
1FDB: 28 12       jr   z,$1FEF
1FDD: C6 D3       add  a,$D3
1FDF: FD 77 00    ld   (iy+sprite_number),a
1FE2: DD 7E 03    ld   a,(ix+TABLE_X_coord)
1FE5: FD 77 02    ld   (iy+sprite_x),a
1FE8: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
1FEB: FD 77 03    ld   (iy+sprite_y),a
1FEE: C9          ret
1FEF: 16 00       ld   d,$00
1FF1: 1E B1       ld   e,$B1
1FF3: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
1FF6: D6 20       sub  $20
1FF8: FE 40       cp   $40
1FFA: D2 D8 1C    jp   nc,SPRITE_UPDATE_DE
1FFD: 1D          dec  e
1FFE: C3 D8 1C    jp   SPRITE_UPDATE_DE
2001: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
2004: CA 3B 20    jp   z,$203B
2007: DD 7E 14    ld   a,(ix+$14)
200A: FE 02       cp   $02
200C: DA 8D 3A    jp   c,ADJUST_Y_POSITION
200F: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
2012: 0F          rrca
2013: 0F          rrca
2014: 0F          rrca
2015: 0F          rrca
2016: E6 07       and  $07
2018: 87          add  a,a
2019: 21 2B 20    ld   hl,$202B
201C: DF          rst	ADD_A_TO_HL
201D: 4E          ld   c,(hl)
201E: 23          inc  hl
201F: 46          ld   b,(hl)
2020: CD D4 8F    call $8FD4
2023: 09          add  hl,bc
2024: DD 74 05    ld   (ix+TABLE_Y_coord),h
2027: DD 75 06    ld   (ix+TABLE_Y_low),l
202A: C9          ret


; Signed 8.8 Y corrections by countdown >> 4. Tables $202B and $2588 have identical contents.
SHELL_HEIGHT:
202B:   dw  $FE80   ; index 0  -1.500 pixels/tick
202D:   dw  $FEE0   ; index 1  -1.125 pixels/tick
202F:   dw  $FF40   ; index 2  -0.750 pixels/tick
2031:   dw  $FFC0   ; index 3  -0.250 pixels/tick
2033:   dw  $0040   ; index 4  +0.250 pixels/tick
2035:   dw  $00C0   ; index 5  +0.750 pixels/tick
2037:   dw  $0120   ; index 6  +1.125 pixels/tick
2039:   dw  $0180   ; index 7  +1.500 pixels/tick

203B: DD 7E 14    ld   a,(ix+$14)
203E: DD 34 14    inc  (ix+$14)
2041: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$205b	; Table 0
		dw	$2060	; Table 1
		dw	$2048	; Table 2

2048: E1          pop  hl
2049: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
204D: DD 66 03    ld   h,(ix+TABLE_X_coord)
2050: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
2053: FD 36 02 00 ld   (iy+sprite_x),$00
2057: CD 0D 92    call MAKE_EXPLOSION
205A: C9          ret

205B: DD 36 15 04 ld   (ix+TABLE_COUNTDOWN),$04
205F: C9          ret

2060: DD 36 15 80 ld   (ix+TABLE_COUNTDOWN),$80
2064: 3A 05 E1    ld   a,(PLAYER_Y)
2067: 67          ld   h,a
2068: 2E 00       ld   l,$00
206A: DD 56 05    ld   d,(ix+TABLE_Y_coord)
206D: 1E 00       ld   e,$00
206F: A7          and  a
2070: ED 52       sbc  hl,de
2072: CB 1C       rr   h
2074: CB 1D       rr   l
2076: CB 2C       sra  h
2078: CB 1D       rr   l
207A: CB 2C       sra  h
207C: CB 1D       rr   l
207E: CB 2C       sra  h
2080: CB 1D       rr   l
2082: CB 2C       sra  h
2084: CB 1D       rr   l
2086: CB 2C       sra  h
2088: CB 1D       rr   l
208A: CB 2C       sra  h
208C: CB 1D       rr   l
208E: DD 74 0D    ld   (ix+$0d),h
2091: DD 75 0E    ld   (ix+$0e),l
2094: DD 36 06 00 ld   (ix+TABLE_Y_low),$00
2098: 3A 03 E1    ld   a,(PLAYER_X)
209B: 67          ld   h,a
209C: 2E 00       ld   l,$00
209E: DD 56 03    ld   d,(ix+TABLE_X_coord)
20A1: 1E 00       ld   e,$00
20A3: A7          and  a
20A4: ED 52       sbc  hl,de
20A6: CB 1C       rr   h
20A8: CB 1D       rr   l
20AA: CB 2C       sra  h
20AC: CB 1D       rr   l
20AE: CB 2C       sra  h
20B0: CB 1D       rr   l
20B2: CB 2C       sra  h
20B4: CB 1D       rr   l
20B6: CB 2C       sra  h
20B8: CB 1D       rr   l
20BA: CB 2C       sra  h
20BC: CB 1D       rr   l
20BE: CB 2C       sra  h
20C0: CB 1D       rr   l
20C2: DD 74 0B    ld   (ix+TABLE_X_Add_low),h
20C5: DD 75 0C    ld   (ix+TABLE_X_Add_high),l
20C8: DD 36 04 00 ld   (ix+TABLE_X_low),$00
20CC: C9          ret

20CD: C6 07       add  a,$07
20CF: 0F          rrca
20D0: 0F          rrca
20D1: 0F          rrca
20D2: 0F          rrca
20D3: E6 0F       and  $0F
20D5: EF          rst	INDEX_ED_AT_2A_PLUS_HL
20D6: C9          ret

UPDATE_BUILDING_TURRET:
20D7: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
20DA: 34          inc  (hl)
20DB: 3E 01       ld   a,$01
20DD: 32 A4 E0    ld   ($E0A4),a
20E0: 3A 9C E0    ld   a,($E09C)
20E3: A7          and  a
20E4: 28 09       jr   z,$20EF
20E6: 21 21 10    ld   hl,$1021
20E9: 11 21 10    ld   de,$1021
20EC: CD E1 1A    call $1AE1
20EF: CD 8D 3A    call ADJUST_Y_POSITION
20F2: DD 7E 04    ld   a,(ix+TABLE_X_low)
20F5: A7          and  a
20F6: 28 0A       jr   z,$2102
20F8: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
20FB: FE E0       cp   $E0
20FD: 30 03       jr   nc,$2102
20FF: C3 A7 3A    jp   REMOVE_SPRITES
2102: DD 7E 03    ld   a,(ix+TABLE_X_coord)
2105: FE 80       cp   $80
2107: 30 20       jr   nc,$2129
2109: CD 8A 21    call $218A
210C: 11 3A 21    ld   de,$213A
210F: DD 7E 18    ld   a,(ix+$18)
2112: A7          and  a
2113: 28 03       jr   z,$2118
2115: 11 4C 21    ld   de,$214C
2118: CD 88 2B    call HW_SPRITE_UPDATER
211B: DD 7E 16    ld   a,(ix+$16)
211E: 21 5E 21    ld   hl,$215E
2121: DF          rst	ADD_A_TO_HL
2122: 5E          ld   e,(hl)
2123: FD 56 ED    ld   d,(iy-$13)
2126: C3 D8 1C    jp   SPRITE_UPDATE_DE

2129: CD C5 21    call $21c5
212C: 11 66 21    ld   de,$2166
212F: DD 7E 18    ld   a,(ix+$18)
2132: A7          and  a
2133: 28 E3       jr   z,$2118
2135: 11 78 21    ld   de,$2178
2138: 18 DE       jr   $2118

; Composite sprite groups. Count, common flags and packed displacement/code pairs. See $2B88.
GUN_GROUPS:
213A:   db  $08,$90,$F1,$A1,$01,$A2,$E0,$A8,$F0,$A9,$EF,$B0,$FF,$B1,$0F,$B2,$FE,$B9   ; variant 0
214C:   db  $08,$90,$F1,$A4,$01,$A5,$E0,$AB,$F0,$AC,$EF,$B3,$FF,$B4,$0F,$B5,$FE,$BC   ; variant 1
215E:   db  $A3,$AA,$AA,$AD,$AD,$A0,$A0,$A0   ; intervening bytes, role unresolved
2166:   db  $08,$98,$11,$A1,$01,$A2,$20,$A8,$10,$A9,$2F,$B0,$1F,$B1,$0F,$B2,$1E,$B9   ; variant 0
2178:   db  $08,$98,$11,$A4,$01,$A5,$20,$AB,$10,$AC,$2F,$B3,$1F,$B4,$0F,$B5,$1E,$BC   ; variant 1

218A: DD 7E 04    ld   a,(ix+TABLE_X_low)
218D: A7          and  a
218E: C0          ret  nz
218F: 3A 02 E0    ld   a,(FRAME_SYNC)
2192: 47          ld   b,a
2193: E6 07       and  $07
2195: C0          ret  nz
2196: 78          ld   a,b
2197: 0F          rrca
2198: 0F          rrca
2199: 0F          rrca
219A: E6 07       and  $07
219C: 47          ld   b,a
219D: DD 7E 1F    ld   a,(ix+$1f)
21A0: E6 07       and  $07
21A2: B8          cp   b
21A3: C0          ret  nz
21A4: CD E2 6C    call $6CE2
21A7: 47          ld   b,a
21A8: C6 08       add  a,$08
21AA: D6 C8       sub  $C8
21AC: FE 68       cp   $68
21AE: D0          ret  nc
21AF: DD 70 02    ld   (ix+$02),b
21B2: 0F          rrca
21B3: 0F          rrca
21B4: 0F          rrca
21B5: 0F          rrca
21B6: E6 0F       and  $0F
21B8: DD 77 16    ld   (ix+$16),a
21BB: DD 36 17 00 ld   (ix+$17),$00
21BF: 21 FB 21    ld   hl,$21FB
21C2: C3 25 22    jp   $2225

21C5: DD 7E 1F    ld   a,(ix+$1f)
21C8: 87          add  a,a
21C9: 87          add  a,a
21CA: 87          add  a,a
21CB: 87          add  a,a
21CC: E6 3F       and  $3F
21CE: 47          ld   b,a
21CF: 3A 02 E0    ld   a,(FRAME_SYNC)
21D2: E6 3F       and  $3F
21D4: B8          cp   b
21D5: C0          ret  nz
21D6: CD E2 6C    call $6CE2
21D9: 47          ld   b,a
21DA: C6 08       add  a,$08
21DC: D6 50       sub  $50
21DE: FE 68       cp   $68
21E0: D0          ret  nc
21E1: DD 70 02    ld   (ix+$02),b
21E4: 0F          rrca
21E5: 0F          rrca
21E6: 0F          rrca
21E7: 0F          rrca
21E8: E6 0F       and  $0F
21EA: 47          ld   b,a
21EB: 3E 06       ld   a,$06
21ED: 90          sub  b
21EE: DD 77 16    ld   (ix+$16),a
21F1: DD 36 17 08 ld   (ix+$17),$08
21F5: 21 10 22    ld   hl,$2210	; Ofset table set for position
21F8: C3 25 22    jp   $2225


21FB:		db	$06, $f6, $bb, $09, $f6, $bb, $09, $f6, $bb, $0c, $fb, $ba, $0c, $fb, $ba, $0a, $05, $b8, $0a, $05, $b8
2210:		db	$fa, $f6, $bb, $f7, $f6, $bb, $f7, $f6, $bb, $f4, $fb, $ba, $f4, $fb, $ba, $f6, $05, $b8, $f6, $05, $b8

2225: DD E5       push ix
2227: 11 A6 22    ld   de,$22A6
222A: D5          push de
222B: DD 7E 16    ld   a,(ix+$16)
222E: 47          ld   b,a
222F: 87          add  a,a
2230: 80          add  a,b
2231: E7          rst	INDEX_A_PLUS_HL
2232: DD 86 03    add  a,(ix+TABLE_X_coord)
2235: 57          ld   d,a
2236: 23          inc  hl
2237: 7E          ld   a,(hl)
2238: DD 86 05    add  a,(ix+TABLE_Y_coord)
223B: 5F          ld   e,a
223C: 23          inc  hl
223D: 4E          ld   c,(hl)
223E: DD 46 02    ld   b,(ix+$02)
2241: DD 21 E0 E5 ld   ix,$E5E0
2245: 21 14 FE    ld   hl,ENEMY_GRENADES_SP
2248: DD 7E 00    ld   a,(ix+TABLE_STATUS)
224B: A7          and  a
224C: 28 1B       jr   z,$2269
224E: DD 21 C0 E5 ld   ix,$E5C0
2252: 21 18 FE    ld   hl,HW_SPRITE_6	; 2nd Grenade
2255: DD 7E 00    ld   a,(ix+TABLE_STATUS)
2258: A7          and  a
2259: 28 0E       jr   z,$2269
225B: DD 21 A0 E5 ld   ix,$E5A0
225F: 21 1C FE    ld   hl,HW_SPRITE_7	; 3rd Grenade
2262: DD 7E 00    ld   a,(ix+TABLE_STATUS)
2265: A7          and  a
2266: 28 01       jr   z,$2269
2268: C9          ret

2269: DD 36 1A 01 ld   (ix+TABLE_SPRITE_QTY),$01
226D: DD 74 1B    ld   (ix+$1b),h
2270: DD 75 1C    ld   (ix+$1c),l
2273: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
2277: DD 70 01    ld   (ix+$01),b
227A: DD 70 02    ld   (ix+$02),b
227D: DD 71 12    ld   (ix+$12),c
2280: DD 72 03    ld   (ix+TABLE_X_coord),d
2283: DD 73 05    ld   (ix+TABLE_Y_coord),e
2286: DD 36 0F 04 ld   (ix+$0f),$04
228A: CD 64 6C    call $6C64
228D: DD 72 0B    ld   (ix+TABLE_X_Add_low),d
2290: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
2293: DD 70 0D    ld   (ix+$0d),b
2296: DD 71 0E    ld   (ix+$0e),c
2299: DD 36 13 06 ld   (ix+ITEM_TYPE),$06
229D: DD 36 14 00 ld   (ix+$14),$00
22A1: DD 36 15 04 ld   (ix+TABLE_COUNTDOWN),$04
22A5: C9          ret

22A6: DD E1       pop  ix
22A8: C9          ret

22A9: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
22AC: 28 45       jr   z,$22F3
22AE: DD 7E 14    ld   a,(ix+$14)
22B1: A7          and  a
22B2: 28 2D       jr   z,$22E1
22B4: CD D4 8F    call $8FD4
22B7: 3A 00 E1    ld   a,(PLAYER_DATA)
22BA: 3C          inc  a
22BB: 20 1D       jr   nz,$22DA
22BD: 3A 03 E1    ld   a,(PLAYER_X)
22C0: DD 96 03    sub  (ix+TABLE_X_coord)
22C3: C6 0C       add  a,$0C
22C5: FE 19       cp   $19
22C7: 30 11       jr   nc,$22DA
22C9: 3A 05 E1    ld   a,(PLAYER_Y)
22CC: DD 96 05    sub  (ix+TABLE_Y_coord)
22CF: C6 0C       add  a,$0C
22D1: FE 19       cp   $19
22D3: 30 05       jr   nc,$22DA
22D5: 3E 3F       ld   a,$3F
22D7: 32 00 E1    ld   (PLAYER_DATA),a
22DA: 1E B1       ld   e,$B1
22DC: 16 30       ld   d,$30
22DE: C3 D8 1C    jp   SPRITE_UPDATE_DE
22E1: 16 80       ld   d,$80
22E3: DD 5E 12    ld   e,(ix+$12)
22E6: DD 7E 03    ld   a,(ix+TABLE_X_coord)
22E9: FE 80       cp   $80
22EB: DA D8 1C    jp   c,SPRITE_UPDATE_DE
22EE: 16 88       ld   d,$88
22F0: C3 D8 1C    jp   SPRITE_UPDATE_DE
22F3: DD 7E 14    ld   a,(ix+$14)
22F6: DD 34 14    inc  (ix+$14)
22F9: A7          and  a
22FA: 28 11       jr   z,$230D
22FC: DD 66 03    ld   h,(ix+TABLE_X_coord)
22FF: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
2302: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
2306: FD 36 02 00 ld   (iy+sprite_x),$00
230A: C3 0D 92    jp   MAKE_EXPLOSION
230D: DD 36 15 50 ld   (ix+TABLE_COUNTDOWN),$50
2311: C9          ret
2312: C9          ret
2313: C9          ret

UPDATE_LARGE_TRUCK:
2314: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT	; Increase bad guys.
2317: 34          inc  (hl)
2318: 3A 9C E0    ld   a,($E09C)
231B: A7          and  a
231C: 28 09       jr   z,$2327
231E: 21 31 00    ld   hl,$0031
2321: 11 21 10    ld   de,$1021
2324: CD E1 1A    call $1AE1

2327: CD 8D 3A    call ADJUST_Y_POSITION
232A: CD 31 23    call $2331
232D: CD 10 24    call $2410
2330: C9          ret
2331: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2334: FE E8       cp   $E8
2336: D0          ret  nc
2337: DD 7E 14    ld   a,(ix+$14)
233A: E6 01       and  $01
233C: 20 15       jr   nz,$2353
233E: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
2341: C0          ret  nz
2342: DD 34 14    inc  (ix+$14)
2345: DD 36 15 17 ld   (ix+TABLE_COUNTDOWN),$17
2349: CD 7A 86    call SFX_BIKER_OFF
234C: C9          ret
234D: CD 7F 86    call SFX_FLUSH
2350: C3 A7 3A    jp   REMOVE_SPRITES
2353: 3A 02 E0    ld   a,(FRAME_SYNC)
2356: E6 01       and  $01
2358: C0          ret  nz
2359: DD 35 03    dec  (ix+TABLE_X_coord)
235C: DD 7E 03    ld   a,(ix+TABLE_X_coord)
235F: FE EF       cp   $EF
2361: CA 4D 23    jp   z,$234D
2364: DD 7E 16    ld   a,(ix+$16)
2367: FE 05       cp   $05
2369: D0          ret  nc
236A: DD 7E 04    ld   a,(ix+TABLE_X_low)
236D: A7          and  a
236E: C0          ret  nz
236F: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
2372: C0          ret  nz
2373: DD 34 14    inc  (ix+$14)
2376: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
237A: CD 74 86    call SFX_RETURN
237D: DD 4E 16    ld   c,(ix+$16)
2380: DD 34 16    inc  (ix+$16)
2383: DD E5       push ix

; Push $240D as a return address. The POP IX and RET at that destination undo the earlier PUSH IX.
2385: 21 0D 24    ld   hl,$240D
2388: E5          push hl
2389: DD 7E 03    ld   a,(ix+TABLE_X_coord)
238C: C6 30       add  a,$30
238E: 67          ld   h,a
238F: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2392: C6 08       add  a,$08
2394: 6F          ld   l,a
2395: DD 21 00 E6 ld   ix,ENEMY_SPRITES
2399: 06 08       ld   b,$08
239B: 11 20 00    ld   de,$0020
239E: DD 7E 00    ld   a,(ix+TABLE_STATUS)
23A1: A7          and  a
23A2: 28 05       jr   z,$23A9
23A4: DD 19       add  ix,de
23A6: 10 F6       djnz $239E
23A8: C9          ret
23A9: DD 35 00    dec  (ix+TABLE_STATUS)
23AC: DD 74 03    ld   (ix+TABLE_X_coord),h
23AF: DD 74 07    ld   (ix+TABLE_new_X_high),h
23B2: DD 75 05    ld   (ix+TABLE_Y_coord),l
23B5: DD 75 09    ld   (ix+TABLE_new_Y_high),l
23B8: DD 36 0F 00 ld   (ix+$0f),$00
23BC: DD 36 11 00 ld   (ix+$11),$00
23C0: DD 36 13 08 ld   (ix+ITEM_TYPE),$08
23C4: DD 36 14 00 ld   (ix+$14),$00
23C8: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
23CC: 79          ld   a,c
23CD: 21 DB 23    ld   hl,$23DB
23D0: EF          rst	INDEX_ED_AT_2A_PLUS_HL
23D1: DD 72 16    ld   (ix+$16),d
23D4: DD 73 17    ld   (ix+$17),e
23D7: CD C4 95    call $95C4
23DA: C9          ret


; Five separate pointers, all five scripts have identical bytes. No X/Y prefix here.
TRUCK_ROUTES:
23DB:   dw  $23E5,$23ED,$23F5,$23FD,$2405   ; truck passenger routes
23E5:   db  $BF   ; jump (64 ticks)
23E6:   db  $C0,$40   ; move $C0 for 64 ticks
23E8:   db  $E0,$40   ; move $E0 for 64 ticks
23EA:   db  $F0,$80   ; move $F0 for 128 ticks
23EC:   db  $FF   ; repeat current course in 255-tick legs
23ED:   db  $BF   ; jump (64 ticks)
23EE:   db  $C0,$40   ; move $C0 for 64 ticks
23F0:   db  $E0,$40   ; move $E0 for 64 ticks
23F2:   db  $F0,$80   ; move $F0 for 128 ticks
23F4:   db  $FF   ; repeat current course in 255-tick legs
23F5:   db  $BF   ; jump (64 ticks)
23F6:   db  $C0,$40   ; move $C0 for 64 ticks
23F8:   db  $E0,$40   ; move $E0 for 64 ticks
23FA:   db  $F0,$80   ; move $F0 for 128 ticks
23FC:   db  $FF   ; repeat current course in 255-tick legs
23FD:   db  $BF   ; jump (64 ticks)
23FE:   db  $C0,$40   ; move $C0 for 64 ticks
2400:   db  $E0,$40   ; move $E0 for 64 ticks
2402:   db  $F0,$80   ; move $F0 for 128 ticks
2404:   db  $FF   ; repeat current course in 255-tick legs
2405:   db  $BF   ; jump (64 ticks)
2406:   db  $C0,$40   ; move $C0 for 64 ticks
2408:   db  $E0,$40   ; move $E0 for 64 ticks
240A:   db  $F0,$80   ; move $F0 for 128 ticks
240C:   db  $FF   ; repeat current course in 255-tick legs

240D: DD E1       pop  ix	; return via $2385, restore IX
240F: C9          ret
2410: 11 16 24    ld   de,$2416
2413: C3 88 2B    jp   HW_SPRITE_UPDATER

2416:		db	$08, $50, $01, $e0, $11, $e1, $21, $e2, $31, $e3, $00, $e8, $10, $e9, $20, $ea, $30, $eb

UPDATE_GUNNER_TRENCH:
2428: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
242B: 34          inc  (hl)
242C: 3A 9C E0    ld   a,($E09C)
242F: A7          and  a
2430: 28 09       jr   z,$243B
2432: 21 21 10    ld   hl,$1021
2435: 11 21 10    ld   de,$1021
2438: CD E1 1A    call $1AE1
243B: 3A 62 E0    ld   a,(SCREEN_SCROLLING)	; scrolling screen?
243E: A7          and  a
243F: 28 06       jr   z,$2447
2441: DD 35 05    dec  (ix+TABLE_Y_coord)	; Y position move with scroll
2444: CA CA 24    jp   z,KILL_OFF_ENEMY1	; off screen kill this enemy from table
2447: CD 4E 24    call $244E
244A: CD D3 24    call $24D3
244D: C9          ret

244E: DD 35 15    dec  (ix+TABLE_COUNTDOWN)	; it's the final countdown (der der der der)
2451: 20 55       jr   nz,$24A8
2453: DD 7E 05    ld   a,(ix+TABLE_Y_coord)	; Get position y coordinate
2456: 47          ld   b,a
2457: 3A 05 E1    ld   a,(PLAYER_Y)
245A: B8          cp   b
245B: 30 28       jr   nc,RETURN_BACK_KILL_ENEMY1	; If position is as players Y then dissapear off

245D: DD 34 14    inc  (ix+$14)
2460: DD 7E 14    ld   a,(ix+$14)
2463: FE 02       cp   $02
2465: 28 22       jr   z,$2489
2467: FE 05       cp   $05
2469: 28 0B       jr   z,$2476
246B: CD 2F 98    call $982F
246E: E6 07       and  $07
2470: C6 07       add  a,$07
2472: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
2475: C9          ret
2476: CD 2F 98    call $982F
2479: E6 3F       and  $3F
247B: C6 20       add  a,$20
247D: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
2480: DD 36 14 00 ld   (ix+$14),$00
2484: C9          ret

RETURN_BACK_KILL_ENEMY1:
2485: E1          pop  hl
2486: C3 CA 24    jp   KILL_OFF_ENEMY1
2489: CD E2 6C    call $6CE2
248C: 47          ld   b,a
248D: D6 90       sub  $90
248F: FE 60       cp   $60
2491: 38 10       jr   c,$24A3
2493: DD 36 14 00 ld   (ix+$14),$00
2497: CD 2F 98    call $982F
249A: E6 1F       and  $1F
249C: 87          add  a,a
249D: C6 20       add  a,$20
249F: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
24A2: C9          ret
24A3: DD 36 15 40 ld   (ix+TABLE_COUNTDOWN),$40
24A7: C9          ret

24A8: DD 7E 14    ld   a,(ix+$14)
24AB: FE 02       cp   $02
24AD: C0          ret  nz
24AE: 3A 02 E0    ld   a,(FRAME_SYNC)
24B1: E6 0F       and  $0F
24B3: 47          ld   b,a
24B4: DD 7E 1F    ld   a,(ix+$1f)
24B7: E6 0F       and  $0F
24B9: B8          cp   b
24BA: C0          ret  nz
24BB: CD E2 6C    call $6CE2
24BE: 47          ld   b,a
24BF: D6 A0       sub  $A0
24C1: FE 40       cp   $40
24C3: D0          ret  nc
24C4: DD 70 02    ld   (ix+$02),b
24C7: C3 11 94    jp   $9411

KILL_OFF_ENEMY1:
24CA: DD 36 00 00 ld   (ix+TABLE_STATUS),$00	; zap sprite
24CE: FD 36 02 00 ld   (iy+sprite_x),$00	; zap the x coordinate
24D2: C9          ret

24D3: DD 7E 14    ld   a,(ix+$14)	; Animation frame
24D6: FE 02       cp   $02	; is = too it (see what I did there!)
24D8: 28 17       jr   z,$24F1
24DA: 47          ld   b,a	; save to b
24DB: DD 7E 17    ld   a,(ix+$17)
24DE: 21 19 25    ld   hl,$2519
24E1: 16 10       ld   d,$10
24E3: A7          and  a
24E4: 28 05       jr   z,$24EB
24E6: 21 26 25    ld   hl,$2526
24E9: 16 00       ld   d,$00
24EB: 78          ld   a,b
24EC: E7          rst	INDEX_A_PLUS_HL
24ED: 5F          ld   e,a
24EE: C3 D8 1C    jp   SPRITE_UPDATE_DE
24F1: 16 10       ld   d,$10	; sprite attributes color palette here combat colour set
24F3: 21 11 25    ld   hl,$2511
24F6: DD 7E 17    ld   a,(ix+$17)
24F9: A7          and  a
24FA: 28 05       jr   z,$2501
24FC: 21 1E 25    ld   hl,$251E	; Same enemy type but this is guy in the croc infested swamp water
24FF: 16 00       ld   d,$00	; the palette is base 0 this is blue set very aquaman style.
2501: DD 7E 02    ld   a,(ix+$02)
2504: C6 07       add  a,$07
2506: 0F          rrca
2507: 0F          rrca
2508: 0F          rrca
2509: 0F          rrca
250A: E6 07       and  $07
250C: E7          rst	INDEX_A_PLUS_HL
250D: 5F          ld   e,a	; sprite number
250E: C3 D8 1C    jp   SPRITE_UPDATE_DE

2511:		db	$97, $97, $97, $97, $82, $9f, $9f, $9f		; gun position 97 left 82 down and 9f right
2519:		db	$80, $81, $82, $81, $80				; boob up and down
251E:		db	$fe, $fe, $fe, $fe, $8a, $fd, $fd, $fd		; man in water positions
2526:		db	$88, $89, $8a, $89, $88				; Man in water same as boob above

252B: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
252E: 28 1E       jr   z,$254E
2530: CD 5F 25    call $255F
2533: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
2536: 21 46 25    ld   hl,$2546
2539: 0F          rrca
253A: 0F          rrca
253B: 0F          rrca
253C: 0F          rrca
253D: E6 0F       and  $0F
253F: E7          rst	INDEX_A_PLUS_HL
2540: 5F          ld   e,a
2541: 16 10       ld   d,$10
2543: C3 D8 1C    jp   SPRITE_UPDATE_DE

; Sprite number by upper countdown bits. $2541 supplies the colour.
ENEMY_GRENADE_ARC:
2546:   db  $B4,$B3,$B3,$B2,$B2,$B3,$B3,$B4

254E: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
2552: DD 66 03    ld   h,(ix+TABLE_X_coord)
2555: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
2558: FD 36 02 00 ld   (iy+sprite_x),$00
255C: C3 0D 92    jp   MAKE_EXPLOSION
255F: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)	; Countdown
2562: 0F          rrca
2563: 0F          rrca
2564: 0F          rrca
2565: 0F          rrca	; / 16
2566: E6 07       and  $07	; 0 - 7
2568: 87          add  a,a	; Double for lookup value
2569: 21 88 25    ld   hl,$2588	; Addition able
256C: DF          rst	ADD_A_TO_HL
256D: 4E          ld   c,(hl)	; low add
256E: 23          inc  hl
256F: 46          ld   b,(hl)	; high add
2570: CD D4 8F    call $8FD4
2573: 09          add  hl,bc
2574: DD 74 05    ld   (ix+TABLE_Y_coord),h
2577: DD 75 06    ld   (ix+TABLE_Y_low),l
257A: 7C          ld   a,h
257B: FE F8       cp   $F8	; off screen?
257D: D8          ret  c
257E: E1          pop  hl	; yes so kill of this item
257F: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
2583: FD 36 02 00 ld   (iy+sprite_x),$00
2587: C9          ret

		; add low and add high

; Signed 8.8 Y corrections by countdown >> 4. Tables $202B and $2588 have identical contents.
ENEMY_GRENADE_HEIGHT:
2588:   dw  $FE80   ; index 0  -1.500 pixels/tick
258A:   dw  $FEE0   ; index 1  -1.125 pixels/tick
258C:   dw  $FF40   ; index 2  -0.750 pixels/tick
258E:   dw  $FFC0   ; index 3  -0.250 pixels/tick
2590:   dw  $0040   ; index 4  +0.250 pixels/tick
2592:   dw  $00C0   ; index 5  +0.750 pixels/tick
2594:   dw  $0120   ; index 6  +1.125 pixels/tick
2596:   dw  $0180   ; index 7  +1.500 pixels/tick

2598: DD 7E 00    ld   a,(ix+TABLE_STATUS)
259B: FE FE       cp   $FE
259D: C8          ret  z
259E: CD D4 8F    call $8FD4
25A1: 1E F6       ld   e,$F6
25A3: 16 70       ld   d,$70
25A5: CD D8 1C    call SPRITE_UPDATE_DE
25A8: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
25AB: C0          ret  nz
25AC: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
25B0: FD 36 02 00 ld   (iy+sprite_x),$00
25B4: DD 66 03    ld   h,(ix+TABLE_X_coord)
25B7: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
25BA: C3 0D 92    jp   MAKE_EXPLOSION
25BD: C9          ret
25BE: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
25C1: 34          inc  (hl)
25C2: 3A 9C E0    ld   a,($E09C)
25C5: A7          and  a
25C6: 28 09       jr   z,$25D1
25C8: 21 21 10    ld   hl,$1021
25CB: 11 31 08    ld   de,$0831
25CE: CD E1 1A    call $1AE1
25D1: CD 8D 3A    call ADJUST_Y_POSITION
25D4: CD 02 26    call $2602
25D7: CD 6C 26    call $266C
25DA: DD 7E 14    ld   a,(ix+$14)
25DD: 21 1B 27    ld   hl,$271B
25E0: E7          rst	INDEX_A_PLUS_HL
25E1: 5F          ld   e,a
25E2: 16 50       ld   d,$50
25E4: DD 7E 03    ld   a,(ix+TABLE_X_coord)
25E7: F5          push af
25E8: C6 08       add  a,$08
25EA: DD 77 03    ld   (ix+TABLE_X_coord),a
25ED: CD D8 1C    call SPRITE_UPDATE_DE
25F0: F1          pop  af
25F1: DD 77 03    ld   (ix+TABLE_X_coord),a
25F4: 11 04 00    ld   de,$0004
25F7: FD 19       add  iy,de
25F9: 11 1F 27    ld   de,$271F
25FC: CD 88 2B    call HW_SPRITE_UPDATER
25FF: C3 88 2B    jp   HW_SPRITE_UPDATER
2602: CD 51 26    call $2651
2605: DD 7E 17    ld   a,(ix+$17)
2608: A7          and  a
2609: 28 38       jr   z,$2643
260B: 11 60 01    ld   de,$0160
260E: DD 7E 04    ld   a,(ix+TABLE_X_low)
2611: DD 66 05    ld   h,(ix+TABLE_Y_coord)
2614: DD 6E 06    ld   l,(ix+TABLE_Y_low)
2617: 19          add  hl,de
2618: DD 74 05    ld   (ix+TABLE_Y_coord),h
261B: DD 75 06    ld   (ix+TABLE_Y_low),l
261E: CE 00       adc  a,$00
2620: DD 77 04    ld   (ix+TABLE_X_low),a
2623: A7          and  a
2624: 28 0C       jr   z,$2632
2626: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2629: FE 10       cp   $10
262B: D2 32 26    jp   nc,$2632
262E: E1          pop  hl
262F: C3 A7 3A    jp   REMOVE_SPRITES
2632: DD 7E 18    ld   a,(ix+$18)
2635: A7          and  a
2636: C0          ret  nz
2637: 7C          ld   a,h
2638: FE F0       cp   $F0
263A: D8          ret  c
263B: DD 36 17 00 ld   (ix+$17),$00
263F: CD 74 86    call SFX_RETURN
2642: C9          ret
2643: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2646: FE 90       cp   $90
2648: D0          ret  nc
2649: CD 7A 86    call SFX_BIKER_OFF
264C: DD 36 17 01 ld   (ix+$17),$01
2650: C9          ret
2651: DD 7E 18    ld   a,(ix+$18)
2654: A7          and  a
2655: C0          ret  nz
2656: 3A 02 E0    ld   a,(FRAME_SYNC)
2659: CB 4F       bit  1,a
265B: C8          ret  z
265C: DD 35 16    dec  (ix+$16)
265F: C0          ret  nz
2660: DD 36 18 01 ld   (ix+$18),$01
2664: DD 36 17 01 ld   (ix+$17),$01
2668: CD 7A 86    call SFX_BIKER_OFF
266B: C9          ret
266C: DD 7E 14    ld   a,(ix+$14)
266F: A7          and  a
2670: 28 6B       jr   z,$26DD
2672: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
2675: C0          ret  nz
2676: DD 34 14    inc  (ix+$14)
2679: DD 7E 14    ld   a,(ix+$14)
267C: FE 03       cp   $03
267E: 28 09       jr   z,$2689
2680: FE 04       cp   $04
2682: 28 54       jr   z,$26D8
2684: DD 36 15 08 ld   (ix+TABLE_COUNTDOWN),$08
2688: C9          ret
2689: DD 36 15 08 ld   (ix+TABLE_COUNTDOWN),$08
268D: DD E5       push ix
268F: DD 66 0F    ld   h,(ix+$0f)
2692: DD 6E 10    ld   l,(ix+$10)
2695: DD 56 03    ld   d,(ix+TABLE_X_coord)
2698: DD 5E 05    ld   e,(ix+TABLE_Y_coord)
269B: DD 46 11    ld   b,(ix+$11)
269E: DD 4E 12    ld   c,(ix+$12)
26A1: E5          push hl
26A2: DD E1       pop  ix
26A4: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
26A8: DD 36 13 0C ld   (ix+ITEM_TYPE),$0C
26AC: DD 72 03    ld   (ix+TABLE_X_coord),d
26AF: DD 73 05    ld   (ix+TABLE_Y_coord),e
26B2: DD 70 1B    ld   (ix+$1b),b
26B5: DD 71 1C    ld   (ix+$1c),c
26B8: CD E2 6C    call $6CE2
26BB: DD 77 01    ld   (ix+$01),a
26BE: DD 36 0F 01 ld   (ix+$0f),$01
26C2: CD 64 6C    call $6C64
26C5: DD 72 0B    ld   (ix+TABLE_X_Add_low),d
26C8: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
26CB: DD 70 0D    ld   (ix+$0d),b
26CE: DD 71 0E    ld   (ix+$0e),c
26D1: DD 36 15 30 ld   (ix+TABLE_COUNTDOWN),$30
26D5: DD E1       pop  ix
26D7: C9          ret
26D8: DD 36 14 00 ld   (ix+$14),$00
26DC: C9          ret
26DD: DD 7E 04    ld   a,(ix+TABLE_X_low)
26E0: A7          and  a
26E1: C0          ret  nz
26E2: 3A 02 E0    ld   a,(FRAME_SYNC)
26E5: E6 3F       and  $3F
26E7: C0          ret  nz
26E8: 21 E0 E5    ld   hl,$E5E0
26EB: 11 14 FE    ld   de,ENEMY_GRENADES_SP
26EE: 7E          ld   a,(hl)
26EF: A7          and  a
26F0: 28 13       jr   z,$2705
26F2: 21 C0 E5    ld   hl,$E5C0
26F5: 11 18 FE    ld   de,$FE18
26F8: 7E          ld   a,(hl)
26F9: A7          and  a
26FA: 28 09       jr   z,$2705
26FC: 21 A0 E5    ld   hl,$E5A0
26FF: 11 1C FE    ld   de,$FE1C
2702: 7E          ld   a,(hl)
2703: A7          and  a
2704: C0          ret  nz
2705: 36 FE       ld   (hl),$FE
2707: DD 74 0F    ld   (ix+$0f),h
270A: DD 75 10    ld   (ix+$10),l
270D: DD 72 11    ld   (ix+$11),d
2710: DD 73 12    ld   (ix+$12),e
2713: DD 34 14    inc  (ix+$14)
2716: DD 36 15 08 ld   (ix+TABLE_COUNTDOWN),$08
271A: C9          ret


; Four gun codes, then two groups with opposite reflection flags.
ARMOUR_FRAMES:
271B:   db  $E6,$E7,$EE,$EF
271F:   db  $03,$50,$02,$E4,$01,$EC,$00,$F4
2727:   db  $03,$58,$12,$E4,$11,$EC,$10,$F4


; Watch $71AE with a separate cursor. A stale row can be skipped. A full $E500 pool can stall a visible row.
272F: CD 47 27    call CHECK_EVENT_TABLE	; Check for new trigger event/items etc
2732: 3A A4 E0    ld   a,($E0A4)
2735: 32 A5 E0    ld   ($E0A5),a
2738: AF          xor  a
2739: 32 A4 E0    ld   ($E0A4),a
273C: CD 3E 2A    call UPDATE_CURRENT_EVENTS	; Process current table list including just created ones
273F: C9          ret

2740: 21 AE 71    ld   hl,BG_EVENT_TABLE	; Starting position in ROM
2743: 22 8F E0    ld   (BG_EVENT_POINTER),hl	; Save this
2746: C9          ret

		; So here we check the event pointer, which just move along the compare table
		; when a matching y position is reached then insert the action type into the next free slot
		; call an initial setup for this type, such as setup cords or other paramaters etc.
		; Each event has 32 bytes of data a lot is common, but many variarions of some offsets are unique for this type.

CHECK_EVENT_TABLE:
2747: FD 2A 8F E0 ld   iy,(BG_EVENT_POINTER)	; Read current for master index
274B: FD 6E 00    ld   l,(iy+$00)	; First byte is y low
274E: FD 7E 01    ld   a,(iy+$01)	; 2nd is y high
2751: 67          ld   h,a	; save to h
2752: FE FF       cp   $FF	; if y is high (then just say no to drugs)
2754: C8          ret  z	; then end of data table is reached so exit
2755: ED 5B 5B E0 ld   de,(MAP_OFFSET)	; Current Y position
2759: 7A          ld   a,d
275A: 53          ld   d,e
275B: 5F          ld   e,a
275C: A7          and  a
275D: ED 52       sbc  hl,de	; Subtract TABLE_Y - MAP_OFFSET
275F: 7C          ld   a,h
2760: A7          and  a
2761: 28 0A       jr   z,$276D	; Triggered event
2763: CB 7F       bit  7,a
2765: C8          ret  z	; not close yet so just exit
2766: 11 06 00    ld   de,$0006	; Advance table 6 bytes / entry
2769: FD 19       add  iy,de	; update pointer index
276B: 18 DE       jr   $274B	; try next one

276D: FD 66 02    ld   h,(iy+$02)	; Now read the event type, see table for list of function
2770: FD 4E 03    ld   c,(iy+$03)	; Read the table X position
2773: FD 5E 04    ld   e,(iy+$04)	; Hardware sprite address low address
2776: FD 56 05    ld   d,(iy+$05)	; Hardware sprite address high address
2779: DD 21 00 E5 ld   ix,BACKGROUND_ITEMS	; Ram address for the table start
277D: D9          exx	; get back other register set
277E: 11 20 00    ld   de,$0020	; Tableset is 32 bytes / entry (very high really)
2781: 06 08       ld   b,$08	; 8 table entries for these max amount
2783: DD 7E 00    ld   a,(ix+TABLE_STATUS)	; So now we'll find a free slot for this bad boy
2786: A7          and  a	; 0 is free
2787: 28 09       jr   z,$2792	; if its -1 well'll check the next one
2789: DD 19       add  ix,de	; advance pointer
278B: 10 F6       djnz $2783	; check the rest. if none left, keep the pointer
278D: FD 22 8F E0 ld   (BG_EVENT_POINTER),iy	; This means actually if more than one item remains
2791: C9          ret	; it would appear by magic once a free slot appears (maybe)


; Store the descending loop count in +$1F. This supplies a phase for staggered fire.
2792: DD 70 1F    ld   (ix+$1f),b	; Save slot number b into last part of table
2795: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF	; Now make this slot active
2799: D9          exx	; get back our table data
279A: DD 72 1B    ld   (ix+$1b),d	; save sprite address here high byte
279D: DD 73 1C    ld   (ix+$1c),e	; save sprite address low bytw
27A0: DD 74 13    ld   (ix+ITEM_TYPE),h	; the item type
27A3: DD 71 03    ld   (ix+TABLE_X_coord),c	; x coordinate
27A6: DD 75 05    ld   (ix+TABLE_Y_coord),l	; y coordinate loe mostly starts at ff but it might not be if during helicopter ride.
27A9: DD 36 04 00 ld   (ix+TABLE_X_low),$00	; y coordinate high starts at 0
27AD: 11 06 00    ld   de,$0006	; Table entry 6 bytes / entry
27B0: FD 19       add  iy,de	; advance on the pointer
27B2: FD 22 8F E0 ld   (BG_EVENT_POINTER),iy	; and save for the next read cycle
27B6: DD 7E 13    ld   a,(ix+ITEM_TYPE)	; Lets get the control value for an initial setup
27B9: 47          ld   b,a	; now this is multipler for rst call
27BA: 21 0E 2A    ld   hl,ITEM_SPRITES_USED_TABLE	; This is the table of values
27BD: E7          rst	INDEX_A_PLUS_HL	; get value at (hl+a)
27BE: DD 77 1A    ld   (ix+TABLE_SPRITE_QTY),a	; save to master table how many sprites for this item is to use
27C1: 78          ld   a,b	; get back original control value
27C2: F7          rst  JUMP_TABLE	; Jump table from count a


; $27C2 dispatches once on admission. Each row lists type, subject and map record count.
OBJECT_SETUP:
27C3:   dw  $298B   ; $00 gunner  map rows=18
27C5:   dw  $29A0   ; $01 prisoner  map rows=1
27C7:   dw  $299C   ; $02 escort  map rows=2
27C9:   dw  $29BF   ; $03 launcher  map rows=5
27CB:   dw  $1F48   ; $04 launcher shell  map rows=0
27CD:   dw  $29CC   ; $05 turret building  map rows=7
27CF:   dw  $2225   ; $06   map rows=0
27D1:   dw  $289D   ; $07   map rows=0
27D3:   dw  $29DD   ; $08   map rows=0
27D5:   dw  $29E2   ; $09 window gun  map rows=0
27D7:   dw  $29EA   ; $0A truck  map rows=3
27D9:   dw  $29FA   ; $0B armoured vehicle  map rows=1
27DB:   dw  $289D   ; $0C   map rows=0
27DD:   dw  $289D   ; $0D   map rows=0
27DF:   dw  $297E   ; $0E foxhole  map rows=28
27E1:   dw  $295C   ; $0F   map rows=0
27E3:   dw  $289D   ; $10   map rows=0
27E5:   dw  $289D   ; $11   map rows=0
27E7:   dw  $2953   ; $12 sliding door  map rows=4
27E9:   dw  $289D   ; $13 double gate  map rows=0
27EB:   dw  $294E   ; $14 gate  map rows=6
27ED:   dw  $2944   ; $15   map rows=0
27EF:   dw  $294D   ; $16 blast  map rows=0
27F1:   dw  $293F   ; $17 twin gun  map rows=3
27F3:   dw  $293F   ; $18   map rows=0
27F5:   dw  $2918   ; $19 bike  map rows=4
27F7:   dw  $289D   ; $1A bridge  map rows=4
27F9:   dw  $289D   ; $1B broken bridge  map rows=2
27FB:   dw  $289D   ; $1C   map rows=0
27FD:   dw  $289D   ; $1D   map rows=0
27FF:   dw  $3627   ; $1E   map rows=0
2801:   dw  $28DC   ; $1F jeep  map rows=1
2803:   dw  $289D   ; $20 RET at $34C9  map rows=3
2805:   dw  $28A7   ; $21 narrow door  map rows=9
2807:   dw  $289D   ; $22 cave cover  map rows=1
2809:   dw  $2879   ; $23 grenades  map rows=39
280B:   dw  $289E   ; $24   map rows=0
280D:   dw  $289D   ; $25 static group $3010  map rows=5
280F:   dw  $298B   ; $26 trench gunner  map rows=8
2811:   dw  $2889   ; $27 tower  map rows=3
2813:   dw  $286C   ; $28 mission gate  map rows=2
2815:   dw  $28C0   ; $29 hut door  map rows=14
2817:   dw  $2918   ; $2A returning bike  map rows=1
2819:   dw  $2842   ; $2B crossing vehicle  map rows=32
281B:   dw  $2823   ; $2C jeep  map rows=5
281D:   dw  $2823   ; $2D truck  map rows=4
281F:   dw  $2971   ; $2E water gunner  map rows=5
2821:   dw  $298B   ; $2F cover gunner  map rows=15

SET_VEHICLE_COMING_DOWN:
2823: CD 6F 86    call SFX_VEHICLE
2826: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2829: FE F0       cp   $F0
282B: D2 33 28    jp   nc,$2833
282E: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
2832: C9          ret
2833: 3A 03 E1    ld   a,(PLAYER_X)
2836: 47          ld   b,a
2837: 3A 02 E0    ld   a,(FRAME_SYNC)
283A: E6 1F       and  $1F
283C: 2F          cpl
283D: 80          add  a,b
283E: DD 77 03    ld   (ix+TABLE_X_coord),a
2841: C9          ret

SET_SLIM_MOTOR_BIKE_CAR:
2842: CD 6F 86    call SFX_VEHICLE
2845: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2848: FE F0       cp   $F0
284A: D2 52 28    jp   nc,$2852
284D: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
2851: C9          ret
2852: DD 36 05 50 ld   (ix+TABLE_Y_coord),$50
2856: DD 7E 03    ld   a,(ix+TABLE_X_coord)
2859: E6 03       and  $03
285B: DD 77 14    ld   (ix+$14),a
285E: CB 47       bit  0,a
2860: 28 05       jr   z,$2867
2862: DD 36 03 F0 ld   (ix+TABLE_X_coord),$F0
2866: C9          ret
2867: DD 36 03 E0 ld   (ix+TABLE_X_coord),$E0
286B: C9          ret

SET_AREA_BIG_DOOR_END:
286C: DD 36 14 00 ld   (ix+$14),$00
2870: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
2874: DD 36 16 00 ld   (ix+$16),$00
2878: C9          ret

		; 23 Ammo Pickup single and double
SET_AMMO_PICKUP_SINGLE_MULTI:
2879: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; X position
287C: 47          ld   b,a	; save to b
287D: E6 03       and  $03	; take the lower 2 bits
287F: DD 77 14    ld   (ix+$14),a	; save this value
2882: 78          ld   a,b	; get back a ie the X
2883: E6 FC       and  $FC	; now mask off the bottom 2 bits
2885: DD 77 03    ld   (ix+TABLE_X_coord),a	; now save this as the x coordinate
2888: C9          ret

SET_GUNNER_IN_TOWER:
2889: DD 7E 03    ld   a,(ix+TABLE_X_coord)
288C: DD CB 03 86 res  0,(ix+TABLE_X_coord)
2890: E6 01       and  $01
2892: DD 77 17    ld   (ix+$17),a
2895: DD 36 0A C0 ld   (ix+TABLE_new_Y_low),$C0
2899: CD 9D 86    call SFX_SIREN
289C: C9          ret

SET_NOTHING:
289D: C9          ret

SET_DOUBLE_AMMO_NOT_ANIMATED:
289E: DD 36 14 00 ld   (ix+$14),$00
28A2: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
28A6: C9          ret

SET_SLIM_SINGLE_DOORS:
28A7: DD 7E 03    ld   a,(ix+TABLE_X_coord)
28AA: E6 01       and  $01
28AC: DD CB 03 86 res  0,(ix+TABLE_X_coord)
28B0: DD 77 17    ld   (ix+$17),a
28B3: DD 36 14 00 ld   (ix+$14),$00
28B7: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
28BB: DD 36 16 00 ld   (ix+$16),$00
28BF: C9          ret

SET_SLIDE_UP_DOWN_DOORS:
28C0: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; get x
28C3: 47          ld   b,a
28C4: E6 03       and  $03	; lower bits for which direction
28C6: DD 77 17    ld   (ix+$17),a	; save this value
28C9: 78          ld   a,b	; get back original X
28CA: E6 FC       and  $FC	; ignore lower 2 bits
28CC: DD 77 03    ld   (ix+TABLE_X_coord),a	; save as new x
28CF: DD 36 14 00 ld   (ix+$14),$00
28D3: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
28D7: DD 36 16 00 ld   (ix+$16),$00
28DB: C9          ret

28DC: 3A 02 E0    ld   a,(FRAME_SYNC)
28DF: E6 80       and  $80
28E1: D6 40       sub  $40
28E3: 47          ld   b,a
28E4: 3A 03 E1    ld   a,(PLAYER_X)
28E7: 80          add  a,b
28E8: DD 77 03    ld   (ix+TABLE_X_coord),a
28EB: DD 36 02 C0 ld   (ix+$02),$C0
28EF: DD 36 05 00 ld   (ix+TABLE_Y_coord),$00
28F3: DD 36 14 00 ld   (ix+$14),$00
28F7: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
28FB: DD 36 17 00 ld   (ix+$17),$00
28FF: CD 6F 86    call SFX_VEHICLE
2902: C9          ret

2903: 25          dec  h
2904: E5          push hl
2905: 14          inc  d
2906: 95          sub  l
2907: 34          inc  (hl)
2908: 85          add  a,l
2909: 65          ld   h,l
290A: 84          add  a,h
290B: 54          ld   d,h
290C: 02          ld   (bc),a
290D: 25          dec  h
290E: 05          dec  b
290F: 14          inc  d
2910: 25          dec  h
2911: E5          push hl
2912: C5          push bc
2913: 02          ld   (bc),a
2914: 13          inc  de
2915: 93          sub  e
2916: 92          sub  d
2917: 53          ld   d,e

SET_MAN_ON_MOTORBIKE:
2918: 11 C0 FE    ld   de,$FEC0	; set a specific HW sprite number for bike.
291B: DD 72 0B    ld   (ix+TABLE_X_Add_low),d	; however there is another bike so two can be on screen at same time.
291E: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
2921: 11 00 00    ld   de,$0000
2924: DD 36 0D 00 ld   (ix+$0d),$00
2928: DD 36 0E 00 ld   (ix+$0e),$00
292C: DD 36 0F 00 ld   (ix+$0f),$00
2930: DD 36 10 00 ld   (ix+$10),$00
2934: DD 36 14 00 ld   (ix+$14),$00
2938: DD 36 15 28 ld   (ix+TABLE_COUNTDOWN),$28
293C: C3 6F 86    jp   SFX_VEHICLE

SET_DOUBLE_BARREL_TURRET_FLOOR:
293F: DD 36 14 00 ld   (ix+$14),$00
2943: C9          ret

2944: DD 36 14 00 ld   (ix+$14),$00
2948: DD 36 15 60 ld   (ix+TABLE_COUNTDOWN),$60
294C: C9          ret

SET_BIG_EXPLOSION:
294D: C9          ret

SET_LARGE_DOORS_BRICK_WALL:
294E: DD 36 14 00 ld   (ix+$14),$00
2952: C9          ret

SET_BARRACK_DOOR_OPEN_CLOSE_ENEMY:
2953: DD 36 14 00 ld   (ix+$14),$00
2957: DD 36 16 00 ld   (ix+$16),$00
295B: C9          ret

295C: DD 36 02 C0 ld   (ix+$02),$C0
2960: DD 36 14 00 ld   (ix+$14),$00
2964: DD 36 15 40 ld   (ix+TABLE_COUNTDOWN),$40
2968: DD 7E 03    ld   a,(ix+TABLE_X_coord)
296B: C6 F8       add  a,$F8
296D: DD 77 07    ld   (ix+TABLE_new_X_high),a
2970: C9          ret

SET_ENEMY_IN_WATER:
2971: DD 36 14 01 ld   (ix+$14),$01
2975: DD 36 15 0A ld   (ix+TABLE_COUNTDOWN),$0A
2979: DD 36 17 01 ld   (ix+$17),$01
297D: C9          ret

SET_GUNNER_TRENCH:
297E: DD 36 14 01 ld   (ix+$14),$01	; Animation frame
2982: DD 36 15 0A ld   (ix+TABLE_COUNTDOWN),$0A	; countdown timer for change of animation.
2986: DD 36 17 00 ld   (ix+$17),$00
298A: C9          ret


SET_GUNNER_BEHIND_SANDBAG:
298B: DD 36 02 C0 ld   (ix+$02),$C0
298F: DD 36 14 01 ld   (ix+$14),$01
2993: DD 36 15 01 ld   (ix+TABLE_COUNTDOWN),$01	; countdown trigger in setup
2997: DD 36 08 04 ld   (ix+TABLE_new_X_low),$04	; initial animation position index
299B: C9          ret

SET_PRISONER_GUARD:
299C: 21 BC E0    ld   hl,$E0BC
299F: 34          inc  (hl)

SET_PRISONER_NEEDS_HELP:
29A0: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; X-cord & $f0 so in 16 pixels chunks
29A3: 47          ld   b,a
29A4: E6 F0       and  $F0
29A6: DD 77 03    ld   (ix+TABLE_X_coord),a
29A9: 78          ld   a,b
29AA: E6 0F       and  $0F
29AC: 87          add  a,a
29AD: 87          add  a,a
29AE: 87          add  a,a
29AF: 87          add  a,a
29B0: DD 77 01    ld   (ix+$01),a	; using the low bits as
29B3: DD 36 0F 00 ld   (ix+$0f),$00
29B7: CD B9 15    call $15B9
29BA: DD 36 14 00 ld   (ix+$14),$00
29BE: C9          ret

SET_SET_MAN_WITH_MORTAR:
29BF: DD 36 02 C0 ld   (ix+$02),$C0	; Palette %1100 0000 so this is palette 3
29C3: DD 36 14 00 ld   (ix+$14),$00
29C7: DD 36 16 00 ld   (ix+$16),$00
29CB: C9          ret

SET_LARGE_BLOCK_BUILDING_TURRET:
29CC: DD 36 02 00 ld   (ix+$02),$00
29D0: DD 36 14 00 ld   (ix+$14),$00
29D4: DD 36 16 03 ld   (ix+$16),$03
29D8: DD 36 18 00 ld   (ix+$18),$00
29DC: C9          ret

29DD: DD 36 14 00 ld   (ix+$14),$00
29E1: C9          ret

SET_GUNNER_IN_WINDOW:
29E2: DD 36 14 00 ld   (ix+$14),$00
29E6: CD 6F 86    call SFX_VEHICLE
29E9: C9          ret

SET_LARGE_TRUCK:
29EA: DD 36 14 01 ld   (ix+$14),$01
29EE: DD 36 15 40 ld   (ix+TABLE_COUNTDOWN),$40
29F2: DD 36 16 00 ld   (ix+$16),$00
29F6: CD 6F 86    call SFX_VEHICLE
29F9: C9          ret

29FA: DD 36 14 00 ld   (ix+$14),$00
29FE: DD 36 16 F0 ld   (ix+$16),$F0
2A02: DD 36 17 00 ld   (ix+$17),$00
2A06: DD 36 18 00 ld   (ix+$18),$00
2A0A: CD 6F 86    call SFX_VEHICLE
2A0D: C9          ret

		; Data table for each of the control objects, and how many sprites in total used.

; $27BA copies this sprite count to IX+$1A. $71AE records hold the hardware destination.
ITEM_SPRITES_USED_TABLE:
2A0E:   db  $01   ; $00 gunner  map rows=18
2A0F:   db  $02   ; $01 prisoner  map rows=1
2A10:   db  $02   ; $02 escort  map rows=2
2A11:   db  $03   ; $03 launcher  map rows=5
2A12:   db  $01   ; $04 launcher shell  map rows=0
2A13:   db  $09   ; $05 turret building  map rows=7
2A14:   db  $01   ; $06   map rows=0
2A15:   db  $14   ; $07   map rows=0
2A16:   db  $12   ; $08   map rows=0
2A17:   db  $05   ; $09 window gun  map rows=0
2A18:   db  $08   ; $0A truck  map rows=3
2A19:   db  $07   ; $0B armoured vehicle  map rows=1
2A1A:   db  $01   ; $0C   map rows=0
2A1B:   db  $01   ; $0D   map rows=0
2A1C:   db  $01   ; $0E foxhole  map rows=28
2A1D:   db  $05   ; $0F   map rows=0
2A1E:   db  $01   ; $10   map rows=0
2A1F:   db  $09   ; $11   map rows=0
2A20:   db  $04   ; $12 sliding door  map rows=4
2A21:   db  $14   ; $13 double gate  map rows=0
2A22:   db  $12   ; $14 gate  map rows=6
2A23:   db  $03   ; $15   map rows=0
2A24:   db  $01   ; $16 blast  map rows=0
2A25:   db  $04   ; $17 twin gun  map rows=3
2A26:   db  $01   ; $18   map rows=0
2A27:   db  $05   ; $19 bike  map rows=4
2A28:   db  $0E   ; $1A bridge  map rows=4
2A29:   db  $0E   ; $1B broken bridge  map rows=2
2A2A:   db  $06   ; $1C   map rows=0
2A2B:   db  $0D   ; $1D   map rows=0
2A2C:   db  $10   ; $1E   map rows=0
2A2D:   db  $05   ; $1F jeep  map rows=1
2A2E:   db  $01   ; $20 RET at $34C9  map rows=3
2A2F:   db  $04   ; $21 narrow door  map rows=9
2A30:   db  $14   ; $22 cave cover  map rows=1
2A31:   db  $02   ; $23 grenades  map rows=39
2A32:   db  $09   ; $24   map rows=0
2A33:   db  $08   ; $25 static group $3010  map rows=5
2A34:   db  $01   ; $26 trench gunner  map rows=8
2A35:   db  $0E   ; $27 tower  map rows=3
2A36:   db  $10   ; $28 mission gate  map rows=2
2A37:   db  $03   ; $29 hut door  map rows=14
2A38:   db  $05   ; $2A returning bike  map rows=1
2A39:   db  $06   ; $2B crossing vehicle  map rows=32
2A3A:   db  $04   ; $2C jeep  map rows=5
2A3B:   db  $06   ; $2D truck  map rows=4
2A3C:   db  $01   ; $2E water gunner  map rows=5
2A3D:   db  $01   ; $2F cover gunner  map rows=15


			; Process all background items
UPDATE_CURRENT_EVENTS:
2A3E: DD 21 00 E5 ld   ix,BACKGROUND_ITEMS	; Inital table start
2A42: 06 08       ld   b,$08	; Max of 8 seperate items (but this can be big sprites!)
2A44: C5          push bc	; save count
2A45: DD 7E 00    ld   a,(ix+TABLE_STATUS)	; get master control value
2A48: A7          and  a
2A49: 28 10       jr   z,$2A5B
2A4B: DD 66 1B    ld   h,(ix+$1b)	; Get the hardware sprite base address high
2A4E: DD 6E 1C    ld   l,(ix+$1c)	; and the low address
2A51: E5          push hl	; save to stack
2A52: FD E1       pop  iy	; now value is in iy registers
2A54: FE FF       cp   $FF
2A56: 38 0C       jr   c,$2A64
2A58: CD 6F 2A    call $2A6F	; Now run the code for this control item number
2A5B: 11 20 00    ld   de,$0020	; Add $20 which will index to next table entry
2A5E: DD 19       add  ix,de	; advance on ix pointer
2A60: C1          pop  bc	; return counter
2A61: 10 E1       djnz $2A44	; minus 1 and do the rest
2A63: C9          ret

2A64: FE FE       cp   $FE
2A66: CA 5B 2A    jp   z,$2A5B
2A69: CD D3 2A    call $2AD3
2A6C: C3 5B 2A    jp   $2A5B

2A6F: DD 7E 13    ld   a,(ix+ITEM_TYPE)	; The object type lots from 1 - $2f
2A72: F7          rst  JUMP_TABLE	; Jump table from count a

; $2A72 dispatches active objects. A type can also be created by code.
OBJECT_UPDATE:
2A73:   dw  $1BB3   ; $00 gunner  map rows=18
2A75:   dw  $1CF4   ; $01 prisoner  map rows=1
2A77:   dw  $1D63   ; $02 escort  map rows=2
2A79:   dw  $1DB7   ; $03 launcher  map rows=5
2A7B:   dw  $1FC5   ; $04 launcher shell  map rows=0
2A7D:   dw  $20D7   ; $05 turret building  map rows=7
2A7F:   dw  $22A9   ; $06   map rows=0
2A81:   dw  $2313   ; $07   map rows=0
2A83:   dw  $2313   ; $08   map rows=0
2A85:   dw  $2312   ; $09 window gun  map rows=0
2A87:   dw  $2314   ; $0A truck  map rows=3
2A89:   dw  $25BE   ; $0B armoured vehicle  map rows=1
2A8B:   dw  $2598   ; $0C   map rows=0
2A8D:   dw  $252B   ; $0D   map rows=0
2A8F:   dw  $2428   ; $0E foxhole  map rows=28
2A91:   dw  $3A8C   ; $0F   map rows=0
2A93:   dw  $3A8C   ; $10   map rows=0
2A95:   dw  $3A8C   ; $11   map rows=0
2A97:   dw  $19F0   ; $12 sliding door  map rows=4
2A99:   dw  $39AC   ; $13 double gate  map rows=0
2A9B:   dw  $39AD   ; $14 gate  map rows=6
2A9D:   dw  $3898   ; $15   map rows=0
2A9F:   dw  $3899   ; $16 blast  map rows=0
2AA1:   dw  $3823   ; $17 twin gun  map rows=3
2AA3:   dw  $37C0   ; $18   map rows=0
2AA5:   dw  $36A7   ; $19 bike  map rows=4
2AA7:   dw  $3672   ; $1A bridge  map rows=4
2AA9:   dw  $3646   ; $1B broken bridge  map rows=2
2AAB:   dw  $3643   ; $1C   map rows=0
2AAD:   dw  $3625   ; $1D   map rows=0
2AAF:   dw  $3627   ; $1E   map rows=0
2AB1:   dw  $34CA   ; $1F jeep  map rows=1
2AB3:   dw  $34C9   ; $20 RET at $34C9  map rows=3
2AB5:   dw  $3178   ; $21 narrow door  map rows=9
2AB7:   dw  $313B   ; $22 cave cover  map rows=1
2AB9:   dw  $3092   ; $23 grenades  map rows=39
2ABB:   dw  $3091   ; $24   map rows=0
2ABD:   dw  $3004   ; $25 static group $3010  map rows=5
2ABF:   dw  $3024   ; $26 trench gunner  map rows=8
2AC1:   dw  $2EA7   ; $27 tower  map rows=3
2AC3:   dw  $1AF8   ; $28 mission gate  map rows=2
2AC5:   dw  $32C3   ; $29 hut door  map rows=14
2AC7:   dw  $2D28   ; $2A returning bike  map rows=1
2AC9:   dw  $1898   ; $2B crossing vehicle  map rows=32
2ACB:   dw  $199C   ; $2C jeep  map rows=5
2ACD:   dw  $19D1   ; $2D truck  map rows=4
2ACF:   dw  $2428   ; $2E water gunner  map rows=5
2AD1:   dw  $1869   ; $2F cover gunner  map rows=15

2AD3: CD 8D 3A    call ADJUST_Y_POSITION
2AD6: DD 7E 13    ld   a,(ix+ITEM_TYPE)	; get the control action number/
2AD9: F7          rst  JUMP_TABLE	; Jump table from count a

; $2AD9 selects the alternate status handler. Many types share $2B3A.
OBJECT_EXIT:
2ADA:   dw  $2B3A   ; $00 gunner  map rows=18
2ADC:   dw  $2BC9   ; $01 prisoner  map rows=1
2ADE:   dw  $2BF0   ; $02 escort  map rows=2
2AE0:   dw  $2C13   ; $03 launcher  map rows=5
2AE2:   dw  $2C64   ; $04 launcher shell  map rows=0
2AE4:   dw  $2C64   ; $05 turret building  map rows=7
2AE6:   dw  $2C8C   ; $06   map rows=0
2AE8:   dw  $2313   ; $07   map rows=0
2AEA:   dw  $2313   ; $08   map rows=0
2AEC:   dw  $2C8D   ; $09 window gun  map rows=0
2AEE:   dw  $2C94   ; $0A truck  map rows=3
2AF0:   dw  $2CB9   ; $0B armoured vehicle  map rows=1
2AF2:   dw  $2CDE   ; $0C   map rows=0
2AF4:   dw  $2CDE   ; $0D   map rows=0
2AF6:   dw  $2CDE   ; $0E foxhole  map rows=28
2AF8:   dw  $2D1D   ; $0F   map rows=0
2AFA:   dw  $2D1D   ; $10   map rows=0
2AFC:   dw  $2D1D   ; $11   map rows=0
2AFE:   dw  $2D1D   ; $12 sliding door  map rows=4
2B00:   dw  $2D1D   ; $13 double gate  map rows=0
2B02:   dw  $2D1D   ; $14 gate  map rows=6
2B04:   dw  $2D1D   ; $15   map rows=0
2B06:   dw  $2D1D   ; $16 blast  map rows=0
2B08:   dw  $2D1D   ; $17 twin gun  map rows=3
2B0A:   dw  $2D1D   ; $18   map rows=0
2B0C:   dw  $2D1E   ; $19 bike  map rows=4
2B0E:   dw  $2D25   ; $1A bridge  map rows=4
2B10:   dw  $2D25   ; $1B broken bridge  map rows=2
2B12:   dw  $2D25   ; $1C   map rows=0
2B14:   dw  $2D25   ; $1D   map rows=0
2B16:   dw  $2C64   ; $1E   map rows=0
2B18:   dw  $2B3A   ; $1F jeep  map rows=1
2B1A:   dw  $2B3A   ; $20 RET at $34C9  map rows=3
2B1C:   dw  $2B3A   ; $21 narrow door  map rows=9
2B1E:   dw  $2B3A   ; $22 cave cover  map rows=1
2B20:   dw  $2B3A   ; $23 grenades  map rows=39
2B22:   dw  $2B3A   ; $24   map rows=0
2B24:   dw  $2B3A   ; $25 static group $3010  map rows=5
2B26:   dw  $2B3A   ; $26 trench gunner  map rows=8
2B28:   dw  $2B3A   ; $27 tower  map rows=3
2B2A:   dw  $2B3A   ; $28 mission gate  map rows=2
2B2C:   dw  $2B3A   ; $29 hut door  map rows=14
2B2E:   dw  $2D1E   ; $2A returning bike  map rows=1
2B30:   dw  $2B3A   ; $2B crossing vehicle  map rows=32
2B32:   dw  $2B3A   ; $2C jeep  map rows=5
2B34:   dw  $2B3A   ; $2D truck  map rows=4
2B36:   dw  $2CDE   ; $2E water gunner  map rows=5
2B38:   dw  $2B3A   ; $2F cover gunner  map rows=15

2B3A: DD 7E 00    ld   a,(ix+TABLE_STATUS)
2B3D: FE 3F       cp   $3F
2B3F: CC 56 2B    call z,$2B56
2B42: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
2B45: CA A7 3A    jp   z,REMOVE_SPRITES
2B48: 21 6F 2B    ld   hl,$2B6F
2B4B: 0F          rrca
2B4C: 0F          rrca
2B4D: E6 03       and  $03
2B4F: DF          rst	ADD_A_TO_HL
2B50: 5E          ld   e,(hl)
2B51: 16 00       ld   d,$00
2B53: C3 D8 1C    jp   SPRITE_UPDATE_DE
2B56: CD 98 86    call SFX_KILL
2B59: DD 36 00 01 ld   (ix+TABLE_STATUS),$01
2B5D: DD 36 15 10 ld   (ix+TABLE_COUNTDOWN),$10
2B61: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2B64: C6 03       add  a,$03
2B66: DD 77 05    ld   (ix+TABLE_Y_coord),a
2B69: 16 05       ld   d,$05
2B6B: 1E 05       ld   e,$05
2B6D: FF          rst  ADD_DE_TO_EVENT
2B6E: C9          ret

2b6f:		db      $84, $8c, $83, $79

2B73: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
2B76: 0F          rrca
2B77: 0F          rrca
2B78: 0F          rrca
2B79: E6 1F       and  $1F
2B7B: C3 87 2B    jp   $2B87
2B7E: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
2B81: 0F          rrca
2B82: 0F          rrca
2B83: 0F          rrca
2B84: 0F          rrca
2B85: E6 0F       and  $0F
2B87: EF          rst	INDEX_ED_AT_2A_PLUS_HL


HW_SPRITE_UPDATER:			; Hardware Sprites updater or just basically just we can say a poke direct to the hardware registers
					; IX for table position
					; DE is the sprite number pointer in ROM
					; IY is Hardware Sprite pointer.

					; Data table is 4 or bytes
					; 1st is number of sprites to use with each entry of 2 bytes an x add, and sprite number
					; 2nd is Flags which will have the negative y added for the y position
					; 3rd top $f0 is added to Y position, and lower is high byte for y
					; 4th is sprite number for hardware number

; Count and flags precede displacement/code pairs. Signed nibbles give tile offsets. Code $FF skips a piece.
2B88: DD 46 04    ld   b,(ix+TABLE_X_low)	; Y coordinate high byte
2B8B: DD 4E 05    ld   c,(ix+TABLE_Y_coord)	; Y coordinate low byte
2B8E: 1A          ld   a,(de)	; Get data 1st byte this will be how many sprites to use
2B8F: 13          inc  de	; advance
2B90: 08          ex   af,af'	; save out
2B91: 1A          ld   a,(de)	; get 2nd byte
2B92: 13          inc  de	; advance source
2B93: D9          exx	; save out all pointers
2B94: 4F          ld   c,a	; put 2nd byte into c
2B95: 08          ex   af,af'	; get back 1st byte
2B96: 47          ld   b,a	; save into b this is how many sprites in count
2B97: 11 04 00    ld   de,$0004	; hw sprite data size 4 bytes / entry

2B9A: D9          exx	; save pointers and count
2B9B: 1A          ld   a,(de)	; get 3rd byte offset or next in table if multi-sprite
2B9C: E6 F0       and  $F0	; only in negative region
2B9E: DD 86 03    add  a,(ix+TABLE_X_coord)	; add X or subtract depending on value really
2BA1: FD 77 02    ld   (iy+sprite_x),a	; save the x position
2BA4: 1A          ld   a,(de)	; get back 3rd byte the offset again
2BA5: 13          inc  de	; now advance pointer
2BA6: 87          add  a,a	; * 16 for this value
2BA7: 87          add  a,a
2BA8: 87          add  a,a
2BA9: 87          add  a,a
2BAA: 6F          ld   l,a	; put to l
2BAB: 26 00       ld   h,$00
2BAD: 07          rlca
2BAE: CB 14       rl   h
2BB0: 09          add  hl,bc	; so the lower
2BB1: FD 75 03    ld   (iy+sprite_y),l	; now the y coordinate
2BB4: 7C          ld   a,h	; get high byte
2BB5: E6 01       and  $01	; > 0 ie -1 -2 etc high will be ff really but we use 1 bit
2BB7: D9          exx
2BB8: 81          add  a,c	; 2nd bytes + y high bit for flags value
2BB9: FD 77 01    ld   (iy+sprite_flags),a	; save hw sprite data flags palette and bank and x/y flip
2BBC: D9          exx
2BBD: 1A          ld   a,(de)	; read last byte or just next in table
2BBE: 13          inc  de	; next value
2BBF: FD 77 00    ld   (iy+sprite_number),a	; sprite number
2BC2: D9          exx	; get back pointers
2BC3: FD 19       add  iy,de	; advance hw sprite destination number
2BC5: 10 D3       djnz $2B9A	; now do rest
2BC7: D9          exx	; put back pointers
2BC8: C9          ret	; all done, let's get out of dodge.

2BC9: DD 7E 00    ld   a,(ix+TABLE_STATUS)
2BCC: FE 3F       cp   $3F
2BCE: 28 15       jr   z,$2BE5
2BD0: DD 35 00    dec  (ix+TABLE_STATUS)
2BD3: CA A7 3A    jp   z,REMOVE_SPRITES
2BD6: DD 7E 00    ld   a,(ix+TABLE_STATUS)
2BD9: 21 28 2C    ld   hl,$2C28
2BDC: 0F          rrca
2BDD: 0F          rrca
2BDE: 0F          rrca
2BDF: E6 03       and  $03
2BE1: EF          rst	INDEX_ED_AT_2A_PLUS_HL
2BE2: C3 88 2B    jp   HW_SPRITE_UPDATER
2BE5: DD 35 00    dec  (ix+TABLE_STATUS)
2BE8: 16 05       ld   d,$05
2BEA: 1E 08       ld   e,$08
2BEC: FF          rst  ADD_DE_TO_EVENT
2BED: C3 AC 86    jp   SFX_FLUSH1
2BF0: DD 7E 00    ld   a,(ix+TABLE_STATUS)
2BF3: FE 3F       cp   $3F
2BF5: 28 0C       jr   z,$2C03
2BF7: DD 35 00    dec  (ix+TABLE_STATUS)
2BFA: CA A7 3A    jp   z,REMOVE_SPRITES
2BFD: 11 42 2C    ld   de,$2C42
2C00: C3 88 2B    jp   HW_SPRITE_UPDATER
2C03: DD 35 00    dec  (ix+TABLE_STATUS)
2C06: 21 BC E0    ld   hl,$E0BC
2C09: 35          dec  (hl)
2C0A: CD 98 86    call SFX_KILL
2C0D: 16 05       ld   d,$05
2C0F: 1E 08       ld   e,$08
2C11: FF          rst  ADD_DE_TO_EVENT

2C12: C9          ret
2C13: DD 7E 00    ld   a,(ix+TABLE_STATUS)
2C16: FE 3F       cp   $3F
2C18: 28 3A       jr   z,$2C54
2C1A: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
2C1D: CA A7 3A    jp   z,REMOVE_SPRITES
2C20: 21 48 2C    ld   hl,$2C48
2C23: 0E 20       ld   c,$20
2C25: C3 5C 15    jp   $155C

2c28:		dw	$2c30
2c2a:		dw	$2c3c
2c2c:		dw	$2c36
2c2e:		dw	$2c3c
2c30:		db	$02, $00, $01, $e3, $00, $eb
2c36:		db	$02, $00, $01, $e4, $00, $ec
2c3c:		db	$02, $00, $01, $e5, $00, $ed

2c42:   	db      $02, $40, $f0, $56, $00, $57

2c48:		dw	$2c50
2c4a:		dw	$2c50
2c4c:		dw	$2c50
2c4e:		dw	$2c50

2c50:		db	$02, $70, $71, $78

2C54: CD 98 86    call SFX_KILL
2C57: DD 35 00    dec  (ix+TABLE_STATUS)
2C5A: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
2C5E: 16 05       ld   d,$05
2C60: 1E 05       ld   e,$05
2C62: FF          rst  ADD_DE_TO_EVENT
2C63: C9          ret
2C64: DD 7E 18    ld   a,(ix+$18)
2C67: A7          and  a
2C68: 28 12       jr   z,$2C7C
2C6A: CD 65 86    call SFX_EXPLODE_HUT
2C6D: 16 05       ld   d,$05
2C6F: 1E 08       ld   e,$08
2C71: FF          rst  ADD_DE_TO_EVENT
2C72: CD A7 3A    call REMOVE_SPRITES
2C75: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
2C79: C3 29 36    jp   $3629
2C7C: CD 65 86    call SFX_EXPLODE_HUT
2C7F: DD 34 18    inc  (ix+$18)
2C82: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
2C86: 16 05       ld   d,$05
2C88: 1E 05       ld   e,$05
2C8A: FF          rst  ADD_DE_TO_EVENT
2C8B: C9          ret
2C8C: C9          ret
2C8D: CD 60 86    call SFX_EXPLODE_VEHICLE
2C90: CD 7F 86    call SFX_FLUSH
2C93: C9          ret
2C94: CD 60 86    call SFX_EXPLODE_VEHICLE
2C97: CD 7F 86    call SFX_FLUSH
2C9A: 16 05       ld   d,$05
2C9C: 1E 05       ld   e,$05
2C9E: FF          rst  ADD_DE_TO_EVENT
2C9F: DD 7E 03    ld   a,(ix+TABLE_X_coord)
2CA2: C6 18       add  a,$18
2CA4: DD 77 03    ld   (ix+TABLE_X_coord),a
2CA7: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2CAA: C6 08       add  a,$08
2CAC: DD 77 05    ld   (ix+TABLE_Y_coord),a
2CAF: CD A7 3A    call REMOVE_SPRITES
2CB2: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
2CB6: C3 29 36    jp   $3629
2CB9: CD 60 86    call SFX_EXPLODE_VEHICLE
2CBC: CD 7F 86    call SFX_FLUSH
2CBF: DD 7E 03    ld   a,(ix+TABLE_X_coord)
2CC2: C6 08       add  a,$08
2CC4: DD 77 03    ld   (ix+TABLE_X_coord),a
2CC7: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2CCA: C6 10       add  a,$10
2CCC: DD 77 05    ld   (ix+TABLE_Y_coord),a
2CCF: CD A7 3A    call REMOVE_SPRITES
2CD2: 16 05       ld   d,$05
2CD4: 1E 08       ld   e,$08
2CD6: FF          rst  ADD_DE_TO_EVENT
2CD7: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
2CDB: C3 29 36    jp   $3629
2CDE: DD 7E 00    ld   a,(ix+TABLE_STATUS)
2CE1: FE 3F       cp   $3F
2CE3: 28 28       jr   z,$2D0D
2CE5: 21 FD 2C    ld   hl,$2CFD
2CE8: DD 7E 1A    ld   a,(ix+TABLE_SPRITE_QTY)
2CEB: A7          and  a
2CEC: 28 03       jr   z,$2CF1
2CEE: 21 05 2D    ld   hl,$2D05
2CF1: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
2CF4: CA A7 3A    jp   z,REMOVE_SPRITES
2CF7: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
2CFA: C3 D2 1C    jp   $1CD2

2cfd:		db	$83, $00, $8c, $00, $84, $00, $79, $00
2d05:		db	$74, $10, $3f, $10, $7b, $10, $79, $10

2D0D: CD 98 86    call SFX_KILL
2D10: 16 05       ld   d,$05
2D12: 1E 02       ld   e,$02
2D14: FF          rst  ADD_DE_TO_EVENT
2D15: DD 35 00    dec  (ix+TABLE_STATUS)
2D18: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
2D1C: C9          ret
2D1D: C9          ret
2D1E: CD 7F 86    call SFX_FLUSH
2D21: CD 60 86    call SFX_EXPLODE_VEHICLE
2D24: C9          ret
2D25: C3 A7 3A    jp   REMOVE_SPRITES
2D28: CD 9E 36    call $369E
2D2B: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2D2E: A7          and  a
2D2F: CA A7 3A    jp   z,REMOVE_SPRITES
2D32: CD 78 2D    call $2D78
2D35: DD 7E 14    ld   a,(ix+$14)
2D38: 47          ld   b,a
2D39: E6 03       and  $03
2D3B: FE 02       cp   $02
2D3D: 28 16       jr   z,$2D55
2D3F: 21 6C 37    ld   hl,$376C
2D42: CB 50       bit  2,b
2D44: 28 03       jr   z,$2D49
2D46: 21 5F 2E    ld   hl,$2E5F
2D49: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
2D4C: 0F          rrca
2D4D: 0F          rrca
2D4E: 0F          rrca
2D4F: E6 01       and  $01
2D51: EF          rst	INDEX_ED_AT_2A_PLUS_HL
2D52: C3 68 2D    jp   $2D68
2D55: 21 88 37    ld   hl,$3788
2D58: CB 50       bit  2,b
2D5A: 28 03       jr   z,$2D5F
2D5C: 21 7B 2E    ld   hl,$2E7B
2D5F: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
2D62: 0F          rrca
2D63: 0F          rrca
2D64: 0F          rrca
2D65: E6 03       and  $03
2D67: EF          rst	INDEX_ED_AT_2A_PLUS_HL
2D68: DD 7E 04    ld   a,(ix+TABLE_X_low)
2D6B: F5          push af
2D6C: DD CB 04 86 res  0,(ix+TABLE_X_low)
2D70: CD 88 2B    call HW_SPRITE_UPDATER
2D73: F1          pop  af
2D74: DD 77 04    ld   (ix+TABLE_X_low),a
2D77: C9          ret
2D78: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
2D7B: CA DC 2D    jp   z,$2DDC
2D7E: DD 7E 14    ld   a,(ix+$14)
2D81: E6 03       and  $03
2D83: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$2d8c	; Table 0
		dw	$2d8c	; Table 1
		dw	$2dad	; Table 2
		dw	$2d8c	; Table 3

2D8C: DD 56 0F    ld   d,(ix+$0f)
2D8F: DD 5E 10    ld   e,(ix+$10)
2D92: DD 66 0B    ld   h,(ix+TABLE_X_Add_low)
2D95: DD 6E 0C    ld   l,(ix+TABLE_X_Add_high)
2D98: 19          add  hl,de
2D99: DD 74 0B    ld   (ix+TABLE_X_Add_low),h
2D9C: DD 75 0C    ld   (ix+TABLE_X_Add_high),l
2D9F: DD 56 03    ld   d,(ix+TABLE_X_coord)
2DA2: DD 5E 04    ld   e,(ix+TABLE_X_low)
2DA5: 19          add  hl,de
2DA6: DD 74 03    ld   (ix+TABLE_X_coord),h
2DA9: DD 75 04    ld   (ix+TABLE_X_low),l
2DAC: C9          ret

2DAD: DD CB 14 56 bit  2,(ix+$14)
2DB1: 28 0E       jr   z,$2DC1
2DB3: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
2DB6: FE 01       cp   $01
2DB8: C0          ret  nz
2DB9: CD 78 14    call $1478
2DBC: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
2DC0: C9          ret
2DC1: 3A 05 E1    ld   a,(PLAYER_Y)
2DC4: 47          ld   b,a
2DC5: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2DC8: 90          sub  b
2DC9: FE 30       cp   $30
2DCB: DA 22 2E    jp   c,$2E22
2DCE: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
2DD1: FE 01       cp   $01
2DD3: C0          ret  nz
2DD4: CD 78 14    call $1478
2DD7: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
2DDB: C9          ret
2DDC: DD 7E 14    ld   a,(ix+$14)
2DDF: 47          ld   b,a
2DE0: E6 03       and  $03
2DE2: FE 02       cp   $02
2DE4: C8          ret  z
2DE5: DD 34 14    inc  (ix+$14)
2DE8: 78          ld   a,b
2DE9: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$2e34	; Table 0
		dw	$2e14	; Table 1
		dw	$2e22	; Table 2
		dw	$2df8	; Table 3
		dw	$2e39	; Table 4
		dw	$2e14	; Table 5
		dw	$2e3b	; Table 6

2DF8: DD 36 03 00 ld   (ix+TABLE_X_coord),$00
2DFC: 21 40 01    ld   hl,$0140
2DFF: DD 74 0B    ld   (ix+TABLE_X_Add_low),h
2E02: DD 75 0C    ld   (ix+TABLE_X_Add_high),l
2E05: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
2E08: C6 10       add  a,$10
2E0A: DD 77 05    ld   (ix+TABLE_Y_coord),a
2E0D: CD 6F 86    call SFX_VEHICLE
2E10: 3E 03       ld   a,$03
2E12: 18 27       jr   $2E3B

2E14: 21 00 00    ld   hl,$0000
2E17: DD 74 0B    ld   (ix+TABLE_X_Add_low),h
2E1A: DD 75 0C    ld   (ix+TABLE_X_Add_high),l
2E1D: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
2E21: C9          ret

2E22: 21 00 00    ld   hl,$0000
2E25: DD 74 0B    ld   (ix+TABLE_X_Add_low),h
2E28: DD 75 0C    ld   (ix+TABLE_X_Add_high),l
2E2B: DD 36 14 03 ld   (ix+$14),$03
2E2F: 3E 02       ld   a,$02
2E31: C3 3B 2E    jp   $2E3B

2E34: 3E 00       ld   a,$00
2E36: C3 3B 2E    jp   $2E3B

2E39: 3E 04       ld   a,$04

2E3B: 21 50 2E    ld   hl,$2E50	; index *
2E3E: 47          ld   b,a	; a * 3 for 3/bytes each table entry.
2E3F: 87          add  a,a
2E40: 80          add  a,b
2E41: E7          rst	INDEX_A_PLUS_HL
2E42: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
2E45: 23          inc  hl
2E46: 5E          ld   e,(hl)
2E47: 23          inc  hl
2E48: 56          ld   d,(hl)
2E49: DD 72 0F    ld   (ix+$0f),d
2E4C: DD 73 10    ld   (ix+$10),e
2E4F: C9          ret

; Vehicle motion triples. Tick count and signed 8.8 change in horizontal velocity.
2e50:		db	$38, $05, $00		; 0
2e53:		db	$20, $00, $00		; 1
2e56:		db	$6c, $fa, $ff		; 2
2e59:		db	$4c, $00, $00		; 3
2e5c:		db	$20, $f6, $ff		; 4

2E5F:		dw	$2e63	; Table 0
		dw	$2e6f	; Table 1

2e63:		db	$05, $58, $01, $60, $f1, $ff, $10, $68, $00, $69, $f0, $6a
2e6f:		db	$05, $58, $01, $6b, $f1, $ff, $10, $61, $00, $62, $f0, $63

2E7B: 		dw	$2e83	; Table 0
		dw	$2e8f	; Table 1
		dw	$2e9b	; Table 2
		dw	$2e83	; Table 3

2e83:		db	$05, $58, $01, $70, $f1, $71, $10, $68, $00, $78, $f0, $79
2e8f:		db	$05, $58, $01, $72, $f1, $73, $10, $68, $00, $7a, $f0, $79
2e9b:		db	$05, $58, $01, $64, $f1, $65, $10, $68, $00, $6c, $f0, $79

2EA7: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
2EAA: 34          inc  (hl)
2EAB: CD 8D 3A    call ADJUST_Y_POSITION
2EAE: CD 85 2F    call $2F85
2EB1: CD C4 2E    call $2EC4
2EB4: 11 E4 2F    ld   de,$2FE4	; index*
2EB7: DD 7E 17    ld   a,(ix+$17)
2EBA: A7          and  a
2EBB: CA 88 2B    jp   z,HW_SPRITE_UPDATER
2EBE: 11 F4 2F    ld   de,$2FF4	; index*
2EC1: C3 88 2B    jp   HW_SPRITE_UPDATER
2EC4: DD 7E 04    ld   a,(ix+TABLE_X_low)
2EC7: A7          and  a
2EC8: 20 59       jr   nz,$2F23
2ECA: 21 57 2F    ld   hl,$2F57	; index *
2ECD: DD 7E 17    ld   a,(ix+$17)
2ED0: A7          and  a
2ED1: 28 03       jr   z,$2ED6
2ED3: 21 73 2F    ld   hl,$2F73	; index *
2ED6: DD 7E 08    ld   a,(ix+TABLE_new_X_low)
2ED9: EF          rst	INDEX_ED_AT_2A_PLUS_HL
2EDA: CD D8 1C    call SPRITE_UPDATE_DE
2EDD: 11 04 00    ld   de,$0004
2EE0: FD 19       add  iy,de
2EE2: DD 46 03    ld   b,(ix+TABLE_X_coord)
2EE5: DD 4E 05    ld   c,(ix+TABLE_Y_coord)
2EE8: C5          push bc
2EE9: 21 31 2F    ld   hl,$2F31	; index	*
2EEC: DD 7E 17    ld   a,(ix+$17)
2EEF: A7          and  a
2EF0: 28 03       jr   z,$2EF5
2EF2: 21 3B 2F    ld   hl,$2F3B	; index *
2EF5: DD 7E 08    ld   a,(ix+TABLE_new_X_low)
2EF8: EF          rst	INDEX_ED_AT_2A_PLUS_HL
2EF9: 78          ld   a,b
2EFA: 83          add  a,e
2EFB: DD 77 03    ld   (ix+TABLE_X_coord),a
2EFE: 79          ld   a,c
2EFF: 82          add  a,d
2F00: DD 77 05    ld   (ix+TABLE_Y_coord),a
2F03: 21 4D 2F    ld   hl,$2F4D	; index *
2F06: DD 7E 17    ld   a,(ix+$17)
2F09: A7          and  a
2F0A: 28 03       jr   z,$2F0F
2F0C: 21 61 2F    ld   hl,$2F61	; index *
2F0F: DD 7E 08    ld   a,(ix+TABLE_new_X_low)
2F12: EF          rst	INDEX_ED_AT_2A_PLUS_HL
2F13: CD D8 1C    call SPRITE_UPDATE_DE
2F16: 11 04 00    ld   de,$0004
2F19: FD 19       add  iy,de
2F1B: C1          pop  bc
2F1C: DD 70 03    ld   (ix+TABLE_X_coord),b
2F1F: DD 71 05    ld   (ix+TABLE_Y_coord),c
2F22: C9          ret
2F23: FD 36 02 00 ld   (iy+sprite_x),$00
2F27: FD 36 06 00 ld   (iy+sprite2_x),$00
2F2B: 11 08 00    ld   de,$0008
2F2E: FD 19       add  iy,de
2F30: C9          ret

2f31:   	db      $fa, $fa, $fa, $fa, $fa, $fa, $fc, $fa, $fc, $fa	; *
2f3b:   	db      $06, $fa, $06, $fa, $06, $fa, $04, $fa, $04, $fa	; *
2f45:		db      $04, $fa, $06, $fa, $06, $fa, $06, $fa

2f4d:		db	$76, $80, $76, $80, $75, $80, $7d, $80, $7d, $80	; *
2f57:		db	$4f, $90, $4f, $90, $53, $90, $5b, $90, $5b, $90	; *
2f61:		db	$76, $88, $76, $88, $75, $88, $7d, $88, $7d, $88	; *

2f6b:		db	$7d, $88, $75, $88, $76, $88, $76, $88
2f73:		db	$4f, $98, $4f, $98, $53, $98, $5b, $98			; *
2f7b:		db	$5b, $98, $5b, $98, $53, $98, $4f, $98,$4f, $98

2F85: DD 7E 04    ld   a,(ix+TABLE_X_low)
2F88: A7          and  a
2F89: 20 98       jr   nz,$2F23
2F8B: 3A 02 E0    ld   a,(FRAME_SYNC)
2F8E: E6 07       and  $07
2F90: C0          ret  nz
2F91: CD E2 6C    call $6CE2
2F94: CB 7F       bit  7,a
2F96: C8          ret  z
2F97: DD 77 02    ld   (ix+$02),a
2F9A: C6 08       add  a,$08
2F9C: 0F          rrca
2F9D: 0F          rrca
2F9E: 0F          rrca
2F9F: 0F          rrca
2FA0: E6 07       and  $07
2FA2: 47          ld   b,a
2FA3: DD 7E 17    ld   a,(ix+$17)
2FA6: A7          and  a
2FA7: 28 09       jr   z,$2FB2
2FA9: 78          ld   a,b
2FAA: FE 04       cp   $04
2FAC: D8          ret  c
2FAD: 21 D4 2F    ld   hl,$2FD4	; index *
2FB0: 18 07       jr   $2FB9
2FB2: 78          ld   a,b
2FB3: FE 05       cp   $05
2FB5: D0          ret  nc
2FB6: 21 C2 2F    ld   hl,$2FC2	; index *
2FB9: DD 77 08    ld   (ix+TABLE_new_X_low),a
2FBC: EF          rst	INDEX_ED_AT_2A_PLUS_HL
2FBD: 63          ld   h,e
2FBE: 6A          ld   l,d
2FBF: C3 FD 93    jp   $93FD

2fc2:		db	$f0, $f6, $f0, $f6, $f4, $f3, $f8, $f2, $f8, $f2
		db	$0a, $0e, $0a, $0e, $0a, $0e, $0a, $0e
2fd4:		db	$0a, $0e, $0a, $0e, $0a, $0e, $0a, $0e, $08, $f2, $08, $f2, $0c, $f3, $10, $f6

2fe4:		db	$07, $90, $f0, $4e, $f1, $4c, $01, $4d, $f2, $44, $02, $45, $03, $46, $13, $47
2ff4:		db	$07, $98, $10, $4e, $11, $4c, $01, $4d, $12, $44, $02, $45, $03, $46, $f3, $47

3004: CD 8D 3A    call ADJUST_Y_POSITION
3007: 11 10 30    ld   de,$3010
300A: CD 88 2B    call HW_SPRITE_UPDATER
300D: C3 88 2B    jp   HW_SPRITE_UPDATER

3010:		db	$04, $60, $11, $43, $21, $44, $10, $45, $20, $4e
301a:		db	$04, $68, $e1, $43, $d1, $44, $e0, $45, $d0, $4e

3024: 3A 1A E1    ld   a,($E11A)
3027: A7          and  a
3028: C2 A7 3A    jp   nz,REMOVE_SPRITES
302B: 3A 9C E0    ld   a,($E09C)
302E: A7          and  a
302F: 28 09       jr   z,$303A
3031: 21 21 10    ld   hl,$1021
3034: 11 21 10    ld   de,$1021
3037: CD E1 1A    call $1AE1
303A: CD 8D 3A    call ADJUST_Y_POSITION
303D: CD 5A 30    call $305A
3040: DD 7E 08    ld   a,(ix+TABLE_new_X_low)
3043: 21 4A 30    ld   hl,$304A
3046: EF          rst	INDEX_ED_AT_2A_PLUS_HL
3047: C3 D8 1C    jp   SPRITE_UPDATE_DE

304a:		db	$a3, $08, $a3, $08, $a2, $08, $a1, $08
3052:		db	$a0, $00, $a1, $00, $a2, $00, $a3, $00

305A: 3A 02 E0    ld   a,(FRAME_SYNC)
305D: E6 07       and  $07
305F: 47          ld   b,a
3060: DD 7E 1F    ld   a,(ix+$1f)
3063: E6 07       and  $07
3065: B8          cp   b
3066: C0          ret  nz
3067: CD E2 6C    call $6CE2
306A: DD 77 02    ld   (ix+$02),a
306D: C6 07       add  a,$07
306F: 0F          rrca
3070: 0F          rrca
3071: 0F          rrca
3072: 0F          rrca
3073: E6 07       and  $07
3075: DD 77 08    ld   (ix+TABLE_new_X_low),a
3078: 21 81 30    ld   hl,$3081
307B: EF          rst	INDEX_ED_AT_2A_PLUS_HL
307C: 63          ld   h,e
307D: 6A          ld   l,d
307E: C3 FD 93    jp   $93FD

3081:	dw	$f4f2	; Table 0
	dw	$f4f2	; Table 1
	dw	$f4f4	; Table 2
	dw	$f4fc	; Table 3	; loads up l as $f4 and h as $fc
	dw	$f401	; Table 4
	dw	$f404	; Table 5
	dw	$f40c	; Table 6
	dw	$f40e	; Table 7


3091: C9          ret	; no-op handler in the dispatch table
UPDATE_AMMO_PICKUP:
3092: CD DA 30    call AMMO_MOVE_AND_PICKUP
3095: 3A 02 E0    ld   a,(FRAME_SYNC)	; countdown value
3098: 0F          rrca
3099: 0F          rrca
309A: 0F          rrca
309B: E6 01       and  $01	; Get some kind of random number 0,1 only!
309D: 47          ld   b,a	; save a
309E: DD 7E 14    ld   a,(ix+$14)	; Get the pick up amount we saved
30A1: 87          add  a,a	; double it so now 0 2 4 6
30A2: 80          add  a,b	; add the the random 0 or 1
30A3: 21 AA 30    ld   hl,$30AA	; now get us a table entry (0 - 7) * 2
30A6: EF          rst  $28	; call MULTIPLY_A_BY_2_ADD_TO_HL_LOAD_DE_FROM_HL
30A7: C3 88 2B    jp   HW_SPRITE_UPDATER

30AA:		dw	$30ba   ; Table Entry 0	- 1 wide
		dw	$30ca   ; Table Entry 1 - 1 wide
		dw	$30be   ; Table Entry 2 - 2 wide
		dw	$30ce   ; Table Entry 3 - 2 wide
		dw	$30c4   ; Table Entry 4 - 2 wide
		dw	$30d4   ; Table Entry 5 - 2 wide
		dw	$30ca   ; Table Entry 6 - 1 wide
		dw	$30d4   ; Table Entry 7 - 2 wide

			; Sprite table updater uses same data sets like this
			; 1st byte is how many sprites to use
			; 2nd byte is Sprite data flags
			; 3rd is y-offset
			; 4th is hw sprite number
			; multi entry sprites additional is next sprite x offset and next sprite number to use.
			; the same palette bits are always for additional sprites. makes sence really would be a waste.

30ba:		db	$01, $80, $00, $67
30be: 		db	$02, $80, $f0, $6e, $00, $6f
30c4: 		db	$02, $80, $f0, $7e, $00, $7f
30ca:		db	$01, $b0, $00, $67
30ce: 		db	$02, $b0, $f0, $6e, $00, $6f
30d4:		db	$02, $b0, $f0, $7e, $00, $7f

AMMO_MOVE_AND_PICKUP:
30DA: CD 8D 3A    call ADJUST_Y_POSITION	; update Y position based on scroll
30DD: DD 7E 05    ld   a,(ix+TABLE_Y_coord)	; Get Y
30E0: A7          and  a
30E1: 28 38       jr   z,REMOVE_EVENT_ITEM	; if zero then scrolled off bottom
30E3: 3A 00 E1    ld   a,(PLAYER_DATA)	; Get player is player is active
30E6: 3C          inc  a	; Advance pointer which actually is $e101
30E7: C0          ret  nz	; if zero then just return back
30E8: 3A 03 E1    ld   a,(PLAYER_X)	; Get player X
30EB: DD 96 03    sub  (ix+TABLE_X_coord)	; - Pickup X
30EE: C6 10       add  a,$10	; + 16
30F0: FE 21       cp   $21	; in range?
30F2: D0          ret  nc	; nope so exit
30F3: 3A 05 E1    ld   a,(PLAYER_Y)	; Get Player Y
30F6: DD 96 05    sub  (ix+TABLE_Y_coord)	; - Pickup Y
30F9: C6 10       add  a,$10	; + 16
30FB: FE 21       cp   $21	; 21 pixels away?
30FD: D0          ret  nc	; nope so exit
30FE: CD A7 86    call SFX_AMMO	; If we got a pickup then let's get some benefit
3101: DD 7E 14    ld   a,(ix+$14)	; The original data lower bits used for the pickup quantity only 0,1,2 values used
3104: 21 35 31    ld   hl,AMMO_PICKUP_TABLE
3107: EF          rst  $28	; call MULTIPLY_A_BY_2_ADD_TO_HL_LOAD_DE_FROM_HL
3108: 3A A8 ED    ld   a,(NUM_GRENADES)	; read NUM_GRENADES
310B: BA          cp   d	; check for max can collect
310C: 30 16       jr   nc,$3124	; if going to wrap then just max out to 99
310E: 83          add  a,e	; add pickup amount
310F: 27          daa	; decimal only addition
3110: 32 A8 ED    ld   (NUM_GRENADES),a	; update NUM_GRENADES
3113: 16 0B       ld   d,$0B
3115: FF          rst  ADD_DE_TO_EVENT
3116: 16 05       ld   d,$05
3118: 1E 08       ld   e,$08
311A: FF          rst  ADD_DE_TO_EVENT

REMOVE_EVENT_ITEM:
311B: DD 36 00 00 ld   (ix+TABLE_STATUS),$00	; zap active
311F: DD 36 03 00 ld   (ix+TABLE_X_coord),$00	; zero out x coordinate also
3123: C9          ret

MAX_PICKUPS_GRENADES:
3124: DD 36 00 00 ld   (ix+TABLE_STATUS),$00	; kill off the item in list
3128: DD 36 03 00 ld   (ix+TABLE_X_coord),$00	; and it's x coordinate
312C: 3E 99       ld   a,$99	; now we got lots of little bombs
312E: 32 A8 ED    ld   (NUM_GRENADES),a	; set NUM_GRENADES
3131: 16 0B       ld   d,$0B
3133: FF          rst  ADD_DE_TO_EVENT
3134: C9          ret

				; Pickup reward, quantity, and current max, so you don't wrap over 99 in game. (assume you're that good a player, or in cheat mode)

; Packed BCD. Type $23 selects the pair with X & 3. Test the pre-add threshold to cap stock at 99.
AMMO_PICKUP_TABLE:
3135:   db  $01,$98   ; add 1, threshold 98
3137:   db  $03,$96   ; add 3, threshold 96
3139:   db  $05,$94   ; add 5, threshold 94

313B: CD 8D 3A    call ADJUST_Y_POSITION
313E: 3A A5 E0    ld   a,($E0A5)
3141: A7          and  a
3142: C0          ret  nz
3143: 11 4C 31    ld   de,$314C
3146: CD 88 2B    call HW_SPRITE_UPDATER
3149: C3 88 2B    jp   HW_SPRITE_UPDATER

314c:		db	$0c, $68, $11, $43, $01, $44, $10, $45, $00, $4e, $15, $43, $05, $44, $14, $45, $04, $4e, $1d, $43, $0d, $44, $1c, $45, $0c, $4e
3166:		db	$08, $60, $41, $43, $51, $44, $40, $45, $50, $4e, $45, $43, $55, $44, $44, $45, $54, $4e

UPDATE_SLIM_SINGLE_DOORS:
3178: 21 55 E0    ld   hl,$E055
317B: 34          inc  (hl)
317C: CD 8D 3A    call ADJUST_Y_POSITION
317F: CD F4 31    call $31F4
3182: 11 A7 32    ld   de,$32A7
3185: DD 7E 17    ld   a,(ix+$17)
3188: E6 01       and  $01
318A: 28 03       jr   z,$318F
318C: 11 B5 32    ld   de,$32B5
318F: DD 46 04    ld   b,(ix+TABLE_X_low)
3192: DD 4E 05    ld   c,(ix+TABLE_Y_coord)
3195: 21 13 00    ld   hl,$0013
3198: 09          add  hl,bc
3199: DD 74 04    ld   (ix+TABLE_X_low),h
319C: DD 75 05    ld   (ix+TABLE_Y_coord),l
319F: C5          push bc
31A0: CD 88 2B    call HW_SPRITE_UPDATER
31A3: C1          pop  bc
31A4: DD 70 04    ld   (ix+TABLE_X_low),b
31A7: DD 71 05    ld   (ix+TABLE_Y_coord),c
31AA: DD 7E 14    ld   a,(ix+$14)
31AD: A7          and  a
31AE: CA 88 2B    jp   z,HW_SPRITE_UPDATER
31B1: DD 7E 16    ld   a,(ix+$16)
31B4: FE 14       cp   $14
31B6: 30 33       jr   nc,$31EB
31B8: FE 0A       cp   $0A
31BA: 30 10       jr   nc,$31CC
31BC: 6F          ld   l,a
31BD: 26 00       ld   h,$00
31BF: 09          add  hl,bc
31C0: C5          push bc
31C1: DD 74 04    ld   (ix+TABLE_X_low),h
31C4: DD 75 05    ld   (ix+TABLE_Y_coord),l
31C7: CD 88 2B    call HW_SPRITE_UPDATER
31CA: 18 17       jr   $31E3
31CC: 21 06 00    ld   hl,$0006
31CF: 19          add  hl,de
31D0: EB          ex   de,hl
31D1: 6F          ld   l,a
31D2: 26 00       ld   h,$00
31D4: 09          add  hl,bc
31D5: C5          push bc
31D6: DD 74 04    ld   (ix+TABLE_X_low),h
31D9: DD 75 05    ld   (ix+TABLE_Y_coord),l
31DC: CD 88 2B    call HW_SPRITE_UPDATER
31DF: FD 36 02 00 ld   (iy+sprite_x),$00
31E3: C1          pop  bc
31E4: DD 70 04    ld   (ix+TABLE_X_low),b
31E7: DD 71 05    ld   (ix+TABLE_Y_coord),c
31EA: C9          ret
31EB: FD 36 02 00 ld   (iy+sprite_x),$00
31EF: FD 36 06 00 ld   (iy+sprite2_x),$00
31F3: C9          ret

31F4: DD 7E 04    ld   a,(ix+TABLE_X_low)
31F7: A7          and  a
31F8: C0          ret  nz
31F9: DD 7E 14    ld   a,(ix+$14)
31FC: A7          and  a
31FD: C2 8D 32    jp   nz,$328D
3200: 3A 02 E0    ld   a,(FRAME_SYNC)
3203: 0F          rrca
3204: 0F          rrca
3205: E6 07       and  $07
3207: 47          ld   b,a
3208: DD 7E 1F    ld   a,(ix+$1f)
320B: B8          cp   b
320C: C0          ret  nz
320D: 3A F6 E0    ld   a,(ENEMY_TIMER)
3210: A7          and  a
3211: C0          ret  nz
3212: DD E5       push ix
3214: DD 4E 17    ld   c,(ix+$17)
3217: DD 66 03    ld   h,(ix+TABLE_X_coord)
321A: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
321D: C6 04       add  a,$04
321F: 6F          ld   l,a
3220: DD 21 00 E6 ld   ix,ENEMY_SPRITES
3224: 11 20 00    ld   de,$0020
3227: 3A F4 E0    ld   a,(MAX_ENEMY)
322A: 47          ld   b,a
322B: DD 7E 00    ld   a,(ix+TABLE_STATUS)
322E: A7          and  a
322F: 28 07       jr   z,$3238
3231: DD 19       add  ix,de
3233: 10 F6       djnz $322B
3235: DD E1       pop  ix
3237: C9          ret

3238: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
323C: DD 36 01 C0 ld   (ix+$01),$C0
3240: DD 36 02 C0 ld   (ix+$02),$C0
3244: DD 74 03    ld   (ix+TABLE_X_coord),h
3247: DD 74 07    ld   (ix+TABLE_new_X_high),h
324A: DD 75 05    ld   (ix+TABLE_Y_coord),l
324D: DD 75 09    ld   (ix+TABLE_new_Y_high),l
3250: DD 36 13 06 ld   (ix+ITEM_TYPE),$06
3254: DD 36 14 00 ld   (ix+$14),$00
3258: DD 36 15 0C ld   (ix+TABLE_COUNTDOWN),$0C
325C: DD 36 18 18 ld   (ix+$18),$18
3260: DD 71 17    ld   (ix+$17),c
3263: DD 70 1F    ld   (ix+$1f),b
3266: DD 36 0B 00 ld   (ix+TABLE_X_Add_low),$00
326A: DD 36 0C 00 ld   (ix+TABLE_X_Add_high),$00
326E: DD 36 0D FF ld   (ix+$0d),$FF
3272: DD 36 0E 00 ld   (ix+$0e),$00
3276: DD 36 0F 00 ld   (ix+$0f),$00
327A: 3A F5 E0    ld   a,(ENEMY_TIMER_RESET)
327D: 32 F6 E0    ld   (ENEMY_TIMER),a
3280: CD C4 95    call $95C4
3283: DD E1       pop  ix
3285: DD 34 14    inc  (ix+$14)
3288: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
328C: C9          ret
328D: DD 7E 14    ld   a,(ix+$14)
3290: 3D          dec  a
3291: 28 09       jr   z,$329C
3293: DD 35 16    dec  (ix+$16)
3296: C0          ret  nz
3297: DD 36 14 00 ld   (ix+$14),$00
329B: C9          ret
329C: DD 34 16    inc  (ix+$16)
329F: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
32A2: C0          ret  nz
32A3: DD 34 14    inc  (ix+$14)
32A6: C9          ret

32a7:		db	$01, $98, $00, $57
32ab:		db	$02, $98, $01, $56, $00, $5e
32b1:		db	$01, $98, $00, $5e

32b5:		db	$01, $90, $00, $57
32b9:		db	$02, $90, $01, $56, $00, $5e
32bf:   	db	$01, $90, $00, $5e

UPDATE_SLIDE_DOORS:
32C3: 21 55 E0    ld   hl,$E055
32C6: 34          inc  (hl)
32C7: CD 8D 3A    call ADJUST_Y_POSITION
32CA: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
32CD: A7          and  a
32CE: CA A7 3A    jp   z,REMOVE_SPRITES
32D1: CD 08 34    call $3408
32D4: CD D8 32    call $32D8
32D7: C9          ret

32D8: DD 46 03    ld   b,(ix+TABLE_X_coord)
32DB: DD 4E 05    ld   c,(ix+TABLE_Y_coord)
32DE: C5          push bc
32DF: 79          ld   a,c
32E0: C6 15       add  a,$15
32E2: FE 13       cp   $13
32E4: 38 13       jr   c,$32F9
32E6: DD 77 05    ld   (ix+TABLE_Y_coord),a
32E9: 16 90       ld   d,$90	; roof sprite (hard coded sprite numbers!)
32EB: 1E 41       ld   e,$41	; roof of the door to hide the sprite priority higher
32ED: DD 7E 17    ld   a,(ix+$17)	; this is the type of door. from table x cord lower 2 bits 0 - 3
32F0: FE 02       cp   $02	; a 2 represents it's flipped in the x direction
32F2: 20 02       jr   nz,$32F6
32F4: 16 98       ld   d,$98	; this is flags for flip
32F6: CD D8 1C    call SPRITE_UPDATE_DE
32F9: 11 04 00    ld   de,$0004
32FC: FD 19       add  iy,de
32FE: C1          pop  bc
32FF: DD 7E 16    ld   a,(ix+$16)
3302: C5          push bc
3303: 81          add  a,c
3304: C6 FB       add  a,$FB
3306: DD 77 05    ld   (ix+TABLE_Y_coord),a
3309: 21 F4 33    ld   hl,$33F4
330C: E5          push hl
330D: DD 7E 17    ld   a,(ix+$17)	; now check is the type is = 1
3310: FE 01       cp   $01
3312: 28 69       jr   z,$337D
3314: 38 77       jr   c,$338D
3316: DD 7E 16    ld   a,(ix+$16)
3319: FE 09       cp   $09
331B: 30 2D       jr   nc,$334A
331D: 21 65 33    ld   hl,$3365
3320: E7          rst	INDEX_A_PLUS_HL
3321: DD 86 03    add  a,(ix+TABLE_X_coord)
3324: DD 77 03    ld   (ix+TABLE_X_coord),a
3327: 1E 4A       ld   e,$4A
3329: 16 90       ld   d,$90
332B: CD D8 1C    call SPRITE_UPDATE_DE
332E: 11 04 00    ld   de,$0004
3331: FD 19       add  iy,de
3333: 3E 03       ld   a,$03
3335: DD 86 03    add  a,(ix+TABLE_X_coord)
3338: DD 77 03    ld   (ix+TABLE_X_coord),a
333B: 3E 10       ld   a,$10
333D: DD 86 05    add  a,(ix+TABLE_Y_coord)
3340: DD 77 05    ld   (ix+TABLE_Y_coord),a
3343: 1E 42       ld   e,$42
3345: 16 90       ld   d,$90
3347: C3 D8 1C    jp   SPRITE_UPDATE_DE
334A: 21 65 33    ld   hl,$3365
334D: E7          rst	INDEX_A_PLUS_HL
334E: DD 86 03    add  a,(ix+TABLE_X_coord)
3351: DD 77 03    ld   (ix+TABLE_X_coord),a
3354: 1E 42       ld   e,$42
3356: 16 90       ld   d,$90
3358: CD D8 1C    call SPRITE_UPDATE_DE
335B: 11 04 00    ld   de,$0004
335E: FD 19       add  iy,de
3360: FD 36 02 00 ld   (iy+sprite_x),$00
3364: C9          ret

3365:		db	$f9, $f9, $f9, $fb, $fb, $fb, $fa, $fa, $fa, $fc, $fc, $fc
3371:		db	$fd, $fd, $fd, $fe, $fe, $fe, $ff, $ff, $ff, $00, $00, $00

337D: 11 02 34    ld   de,$3402
3380: DD 7E 16    ld   a,(ix+$16)
3383: FE 08       cp   $08
3385: 38 03       jr   c,$338A
3387: 11 FC 33    ld   de,$33FC
338A: C3 88 2B    jp   HW_SPRITE_UPDATER
338D: DD 7E 16    ld   a,(ix+$16)
3390: FE 05       cp   $05
3392: 30 2D       jr   nc,$33C1
3394: 21 DC 33    ld   hl,$33DC
3397: E7          rst	INDEX_A_PLUS_HL
3398: DD 86 03    add  a,(ix+TABLE_X_coord)
339B: DD 77 03    ld   (ix+TABLE_X_coord),a
339E: 16 98       ld   d,$98
33A0: 1E 4A       ld   e,$4A
33A2: CD D8 1C    call SPRITE_UPDATE_DE
33A5: 11 04 00    ld   de,$0004
33A8: FD 19       add  iy,de
33AA: 3E FD       ld   a,$FD
33AC: DD 86 03    add  a,(ix+TABLE_X_coord)
33AF: DD 77 03    ld   (ix+TABLE_X_coord),a
33B2: 3E 10       ld   a,$10
33B4: DD 86 05    add  a,(ix+TABLE_Y_coord)
33B7: DD 77 05    ld   (ix+TABLE_Y_coord),a
33BA: 16 98       ld   d,$98
33BC: 1E 42       ld   e,$42	; sprite slope left top
33BE: C3 D8 1C    jp   SPRITE_UPDATE_DE

33C1: 21 DC 33    ld   hl,$33DC
33C4: E7          rst	INDEX_A_PLUS_HL
33C5: DD 86 03    add  a,(ix+TABLE_X_coord)
33C8: DD 77 03    ld   (ix+TABLE_X_coord),a
33CB: 16 98       ld   d,$98
33CD: 1E 4A       ld   e,$4A	; sprite slop left bottom
33CF: CD D8 1C    call SPRITE_UPDATE_DE
33D2: 11 04 00    ld   de,$0004
33D5: FD 19       add  iy,de
33D7: FD 36 02 00 ld   (iy+sprite_x),$00
33DB: C9          ret

33dc:		db	$07, $07, $07, $05, $05, $05, $06, $06, $06, $04, $04, $04
33e8:		db	$03, $03, $03, $02, $02, $02, $01, $01, $01, $00, $00, $00

33F4: C1          pop  bc
33F5: DD 70 03    ld   (ix+TABLE_X_coord),b
33F8: DD 71 05    ld   (ix+TABLE_Y_coord),c
33FB: C9          ret

33fc:		db	$02, $90, $00, $51, $00, $ff, $02, $90, $00, $51, $01, $49

3408: DD 7E 04    ld   a,(ix+$04)
340B: A7          and  a
340C: C0          ret  nz
340D: DD 7E 14    ld   a,(ix+$14)
3410: F7          rst  JUMP_TABLE	; Jump table from count a

		dw      $3419   ; Control Number 0
		dw      $34a8   ; Control Number 1
		dw      $34b9   ; Control Number 2
		dw      $34c1   ; Control Number 3

3419: 3A 02 E0    ld   a,(FRAME_SYNC)
341C: 0F          rrca
341D: 0F          rrca
341E: E6 07       and  $07
3420: 47          ld   b,a
3421: DD 7E 1F    ld   a,(ix+$1f)
3424: E6 07       and  $07
3426: B8          cp   b
3427: C0          ret  nz
3428: 3A F6 E0    ld   a,(ENEMY_TIMER)
342B: A7          and  a
342C: C0          ret  nz
342D: DD E5       push ix
342F: DD 4E 17    ld   c,(ix+$17)
3432: DD 66 03    ld   h,(ix+TABLE_X_coord)
3435: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
3438: C6 00       add  a,$00
343A: 6F          ld   l,a
343B: DD 21 00 E6 ld   ix,ENEMY_SPRITES
343F: 11 20 00    ld   de,$0020
3442: 3A F4 E0    ld   a,(MAX_ENEMY)
3445: 47          ld   b,a
3446: DD 7E 00    ld   a,(ix+TABLE_STATUS)
3449: A7          and  a
344A: 28 07       jr   z,$3453
344C: DD 19       add  ix,de
344E: 10 F6       djnz $3446
3450: DD E1       pop  ix
3452: C9          ret

3453: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
3457: DD 36 01 C0 ld   (ix+$01),$C0
345B: DD 36 02 C0 ld   (ix+$02),$C0
345F: DD 74 03    ld   (ix+TABLE_X_coord),h
3462: DD 74 07    ld   (ix+TABLE_new_X_high),h
3465: DD 75 05    ld   (ix+TABLE_Y_coord),l
3468: DD 75 09    ld   (ix+TABLE_new_Y_high),l
346B: DD 36 13 09 ld   (ix+ITEM_TYPE),$09
346F: DD 36 14 00 ld   (ix+$14),$00
3473: DD 36 15 0C ld   (ix+TABLE_COUNTDOWN),$0C
3477: DD 36 18 18 ld   (ix+$18),$18
347B: DD 71 17    ld   (ix+$17),c
347E: DD 70 1F    ld   (ix+$1f),b
3481: DD 36 0B 00 ld   (ix+TABLE_X_Add_low),$00
3485: DD 36 0C 00 ld   (ix+TABLE_X_Add_high),$00
3489: DD 36 0D FF ld   (ix+$0d),$FF
348D: DD 36 0E 00 ld   (ix+$0e),$00
3491: DD 36 0F 00 ld   (ix+$0f),$00
3495: 3A F5 E0    ld   a,(ENEMY_TIMER_RESET)
3498: 32 F6 E0    ld   (ENEMY_TIMER),a
349B: CD C4 95    call $95C4
349E: DD E1       pop  ix
34A0: DD 34 14    inc  (ix+$14)
34A3: DD 36 16 00 ld   (ix+$16),$00
34A7: C9          ret

34A8: DD 34 16    inc  (ix+$16)
34AB: DD 7E 16    ld   a,(ix+$16)
34AE: FE 16       cp   $16
34B0: D8          ret  c
34B1: DD 34 14    inc  (ix+$14)
34B4: DD 36 15 1E ld   (ix+TABLE_COUNTDOWN),$1E
34B8: C9          ret

34B9: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
34BC: C0          ret  nz
34BD: DD 34 14    inc  (ix+$14)
34C0: C9          ret

34C1: DD 35 16    dec  (ix+$16)
34C4: C0          ret  nz
34C5: DD 36 14 00 ld   (ix+$14),$00

; Type $20 returns immediately here. Three records in the event stream have this type.
34C9: C9          ret

34CA: CD D4 35    call $35D4
34CD: CD 1A 35    call $351A
34D0: CD A7 35    call $35A7
34D3: CD F5 34    call $34F5
34D6: 3A 00 E1    ld   a,(PLAYER_DATA)
34D9: 3C          inc  a
34DA: C0          ret  nz
34DB: 3A 03 E1    ld   a,(PLAYER_X)
34DE: DD 96 03    sub  (ix+TABLE_X_coord)
34E1: C6 0C       add  a,$0C
34E3: FE 19       cp   $19
34E5: D0          ret  nc
34E6: 3A 05 E1    ld   a,(PLAYER_Y)
34E9: DD 96 05    sub  (ix+TABLE_Y_coord)
34EC: FE 19       cp   $19
34EE: D0          ret  nc
34EF: 3E 3F       ld   a,$3F
34F1: 32 00 E1    ld   (PLAYER_DATA),a
34F4: C9          ret
34F5: DD 7E 16    ld   a,(ix+$16)
34F8: 21 77 35    ld   hl,$3577
34FB: EF          rst	INDEX_ED_AT_2A_PLUS_HL
34FC: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
34FF: C6 05       add  a,$05
3501: DD 77 05    ld   (ix+TABLE_Y_coord),a
3504: CD D8 1C    call SPRITE_UPDATE_DE
3507: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
350A: C6 FB       add  a,$FB
350C: DD 77 05    ld   (ix+TABLE_Y_coord),a
350F: 11 04 00    ld   de,$0004
3512: FD 19       add  iy,de
3514: 11 97 35    ld   de,$3597
3517: C3 88 2B    jp   HW_SPRITE_UPDATER
351A: 3A 02 E0    ld   a,(FRAME_SYNC)
351D: E6 01       and  $01
351F: C8          ret  z
3520: FD E5       push iy
3522: FD 21 00 E2 ld   iy,PLAYER_BULLETS
3526: 11 20 00    ld   de,$0020	; size of (PLAYER_BULLET)
3529: 06 06       ld   b,$06
352B: DD 66 03    ld   h,(ix+TABLE_X_coord)
352E: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
3531: FD 7E 00    ld   a,(iy+sprite_number)
3534: 3C          inc  a
3535: 20 39       jr   nz,$3570
3537: FD 7E 03    ld   a,(iy+sprite_y)
353A: 94          sub  h
353B: C6 18       add  a,$18
353D: FE 21       cp   $21
353F: 30 2F       jr   nc,$3570
3541: FD 7E 05    ld   a,(iy+sprite2_flags)
3544: 95          sub  l
3545: C6 08       add  a,$08
3547: FE 21       cp   $21
3549: 30 25       jr   nc,$3570
354B: FD 36 00 3F ld   (iy+$00),$3F
354F: FD E1       pop  iy
3551: CD 51 86    call SFX_BULLET_HIT
3554: 16 05       ld   d,$05
3556: 1E 02       ld   e,$02
3558: FF          rst  ADD_DE_TO_EVENT
3559: DD 34 17    inc  (ix+$17)
355C: DD 7E 17    ld   a,(ix+$17)
355F: FE 07       cp   $07
3561: 38 11       jr   c,$3574
3563: E1          pop  hl
3564: DD 66 03    ld   h,(ix+TABLE_X_coord)
3567: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
356A: CD A7 3A    call REMOVE_SPRITES
356D: C3 0D 92    jp   MAKE_EXPLOSION
3570: FD 19       add  iy,de
3572: 10 BD       djnz $3531
3574: FD E1       pop  iy
3576: C9          ret


; Eight gun poses, muzzle offsets, body and three signed 8.8 vertical steps.
VEHICLE_GUN:
3577:   db  $A3,$08   ; code, flags
3579:   db  $A3,$08
357B:   db  $A2,$08
357D:   db  $A1,$08
357F:   db  $A0,$00
3581:   db  $A1,$00
3583:   db  $A2,$00
3585:   db  $A3,$00
3587:   db  $F2,$FB   ; signed dx, dy
3589:   db  $F2,$FB
358B:   db  $F4,$FA
358D:   db  $FC,$F9
358F:   db  $01,$F8
3591:   db  $04,$F9
3593:   db  $12,$FA
3595:   db  $14,$FB
3597:   db  $04,$50,$F1,$F2,$01,$F3,$F0,$FA,$00,$FB   ; four pieces
35A1:   dw  $0190,$0080,$0170   ; Y increments

35A7: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
35AA: FE 30       cp   $30
35AC: D8          ret  c
35AD: FE F0       cp   $F0
35AF: D0          ret  nc
35B0: 3A 02 E0    ld   a,(FRAME_SYNC)
35B3: E6 0F       and  $0F
35B5: C0          ret  nz
35B6: CD E2 6C    call $6CE2
35B9: 47          ld   b,a
35BA: C6 07       add  a,$07
35BC: CB 7F       bit  7,a
35BE: C8          ret  z
35BF: DD 70 02    ld   (ix+$02),b
35C2: 0F          rrca
35C3: 0F          rrca
35C4: 0F          rrca
35C5: 0F          rrca
35C6: E6 07       and  $07
35C8: DD 77 16    ld   (ix+$16),a
35CB: 21 87 35    ld   hl,$3587
35CE: EF          rst	INDEX_ED_AT_2A_PLUS_HL
35CF: 63          ld   h,e
35D0: 6A          ld   l,d
35D1: C3 FD 93    jp   $93FD
35D4: CD 8D 3A    call ADJUST_Y_POSITION
35D7: DD 7E 14    ld   a,(ix+$14)
35DA: 21 A1 35    ld   hl,$35A1
35DD: EF          rst	INDEX_ED_AT_2A_PLUS_HL
35DE: DD 7E 04    ld   a,(ix+TABLE_X_low)
35E1: DD 66 05    ld   h,(ix+TABLE_Y_coord)
35E4: DD 6E 06    ld   l,(ix+TABLE_Y_low)
35E7: 19          add  hl,de
35E8: DD 74 05    ld   (ix+TABLE_Y_coord),h
35EB: DD 75 06    ld   (ix+TABLE_Y_low),l
35EE: CE 00       adc  a,$00
35F0: DD 77 04    ld   (ix+TABLE_X_low),a
35F3: A7          and  a
35F4: 28 09       jr   z,$35FF
35F6: 7C          ld   a,h
35F7: FE E0       cp   $E0
35F9: 30 04       jr   nc,$35FF
35FB: E1          pop  hl
35FC: C3 A7 3A    jp   REMOVE_SPRITES
35FF: DD 7E 14    ld   a,(ix+$14)
3602: FE 01       cp   $01
3604: 28 0E       jr   z,$3614
3606: D0          ret  nc
3607: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
360A: FE A0       cp   $A0
360C: D8          ret  c
360D: DD 34 14    inc  (ix+$14)
3610: CD 74 86    call SFX_RETURN
3613: C9          ret
3614: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
3617: 28 06       jr   z,$361F
3619: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
361C: FE 80       cp   $80
361E: D0          ret  nc
361F: DD 34 14    inc  (ix+$14)
3622: CD 7A 86    call SFX_BIKER_OFF
3625: C9          ret
3626: 00          nop
3627: C9          ret
3628: 63          ld   h,e
3629: DD 36 13 16 ld   (ix+ITEM_TYPE),$16
362D: DD 36 14 01 ld   (ix+$14),$01
3631: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
3635: DD 36 1A 10 ld   (ix+TABLE_SPRITE_QTY),$10
3639: 21 20 FE    ld   hl,$FE20
363C: DD 74 1B    ld   (ix+$1b),h
363F: DD 75 1C    ld   (ix+$1c),l
3642: C9          ret
3643: C9          ret
3644: 02          ld   (bc),a
3645: FB          ei

UPDATE_1E:
3646: CD 8D 3A    call ADJUST_Y_POSITION
3649: 11 52 36    ld   de,$3652
364C: CD 88 2B    call HW_SPRITE_UPDATER
364F: C3 88 2B    jp   HW_SPRITE_UPDATER

3652:		db	$07, $a0, $03, $04, $13, $05, $02, $0c, $12, $0d, $01, $1e, $11, $1f, $00, $16
3662:		db	$07, $a8, $33, $04, $23, $05, $32, $0c, $22, $0d, $31, $1e, $21, $1f, $30, $16

UPDATE_BRIDGE:
3672: CD 8D 3A    call ADJUST_Y_POSITION
3675: 11 7E 36    ld   de,BRIDGE_DATA
3678: CD 88 2B    call HW_SPRITE_UPDATER	; Do top half first
367B: C3 88 2B    jp   HW_SPRITE_UPDATER	; then carry on with the rest so all table is processed

	; Two bridges halves top half and bottom half
BRIDGE_DATA:
	db      $07, $b0
	db	$03, $0f
	db	$13, $0f
	db	$02, $17
	db	$12, $17
	db	$01, $06
	db	$11, $07
	db	$00, $0e

        db      $07, $b8
	db	$33, $0f
	db	$23, $0f
	db	$32, $17
	db	$22, $17
	db	$31, $06
	db	$21, $07
	db	$30, $0e

369E: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
36A1: A7          and  a
36A2: C8          ret  z
36A3: DD 35 05    dec  (ix+TABLE_Y_coord)
36A6: C9          ret
36A7: 21 55 E0    ld   hl,ENEMY_SPRITE_COUNT
36AA: 34          inc  (hl)
36AB: CD DF 36    call $36DF
36AE: DD 7E 14    ld   a,(ix+$14)
36B1: FE 02       cp   $02
36B3: 28 0E       jr   z,$36C3
36B5: 3A 02 E0    ld   a,(FRAME_SYNC)
36B8: 0F          rrca
36B9: 0F          rrca
36BA: 0F          rrca
36BB: E6 01       and  $01
36BD: 21 6C 37    ld   hl,$376C
36C0: EF          rst	INDEX_ED_AT_2A_PLUS_HL
36C1: 18 0C       jr   $36CF
36C3: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
36C6: 0F          rrca
36C7: 0F          rrca
36C8: 0F          rrca
36C9: E6 03       and  $03
36CB: 21 88 37    ld   hl,$3788
36CE: EF          rst	INDEX_ED_AT_2A_PLUS_HL
36CF: DD 7E 04    ld   a,(ix+TABLE_X_low)
36D2: F5          push af
36D3: DD 36 04 00 ld   (ix+TABLE_X_low),$00
36D7: CD 88 2B    call HW_SPRITE_UPDATER
36DA: F1          pop  af
36DB: DD 77 04    ld   (ix+TABLE_X_low),a
36DE: C9          ret
36DF: DD 7E 14    ld   a,(ix+$14)
36E2: FE 02       cp   $02
36E4: 28 1B       jr   z,$3701
36E6: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
36E9: 28 4C       jr   z,$3737
36EB: DD 56 0F    ld   d,(ix+$0f)
36EE: DD 5E 10    ld   e,(ix+$10)
36F1: DD 66 0B    ld   h,(ix+TABLE_X_Add_low)
36F4: DD 6E 0C    ld   l,(ix+TABLE_X_Add_high)
36F7: 19          add  hl,de
36F8: DD 74 0B    ld   (ix+TABLE_X_Add_low),h
36FB: DD 75 0C    ld   (ix+TABLE_X_Add_high),l
36FE: C3 D4 8F    jp   $8FD4
3701: CD 9E 36    call $369E
3704: 3A 05 E1    ld   a,(PLAYER_Y)
3707: 47          ld   b,a
3708: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
370B: 90          sub  b
370C: FE 30       cp   $30
370E: 38 12       jr   c,$3722
3710: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
3713: A7          and  a
3714: 28 04       jr   z,$371A
3716: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
3719: C9          ret
371A: CD 78 14    call $1478
371D: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
3721: C9          ret
3722: DD 34 14    inc  (ix+$14)
3725: CD 7A 86    call SFX_BIKER_OFF
3728: 3E 02       ld   a,$02
372A: 18 1B       jr   $3747
372C: DD 7E 14    ld   a,(ix+$14)
372F: A7          and  a
3730: C8          ret  z
3731: FE 02       cp   $02
3733: CA 6F 86    jp   z,SFX_VEHICLE
3736: C9          ret

3737: CD 2C 37    call $372C
373A: DD 7E 14    ld   a,(ix+$14)
373D: FE 02       cp   $02
373F: C8          ret  z
3740: DD 34 14    inc  (ix+$14)
3743: FE 04       cp   $04
3745: 28 21       jr   z,$3768
3747: 21 5C 37    ld   hl,$375C
374A: 47          ld   b,a
374B: 87          add  a,a
374C: 80          add  a,b	; get a * 5
374D: E7          rst	INDEX_A_PLUS_HL
374E: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
3751: 23          inc  hl
3752: 5E          ld   e,(hl)
3753: 23          inc  hl
3754: 56          ld   d,(hl)
3755: DD 72 0F    ld   (ix+$0f),d
3758: DD 73 10    ld   (ix+$10),e
375B: C9          ret

375c:		db	$40, $05, $00
375f:		db	$00, $00, $00
3762:		db	$30, $fa, $ff
3765:		db	$40, $fc, $ff

3768: E1          pop  hl
3769: C3 A7 3A    jp   REMOVE_SPRITES

376C:		dw	$3770   ; Table 0
		dw	$377c   ; Table 1

3770:		db	$05, $50, $01, $60, $11, $ff, $f0, $68, $00, $69, $10, $6a
377c:		db	$05, $50, $01, $6b, $11, $ff, $f0, $61, $00, $62, $10, $63

3788:
		dw	$3790   ; Table 0
		dw	$379c   ; Table 1
		dw	$37a8   ; Table 2
		dw	$37b4   ; Table 3

3790:	db	$05, $50, $01, $76, $11, $77, $f0, $68, $00, $7e, $10, $7f
379c:	db	$05, $50, $01, $75, $11, $77, $f0, $68, $00, $7e, $10, $7f
37a8:	db	$05, $50, $01, $7c, $11, $77, $f0, $68, $00, $7e, $10, $7f
37b4:	db	$05, $50, $01, $66, $11, $67, $f0, $68, $00, $6e, $10, $6f

37C0: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
37C3: 28 36       jr   z,$37FB
37C5: DD 7E 14    ld   a,(ix+$14)
37C8: E6 03       and  $03
37CA: FE 01       cp   $01
37CC: 38 23       jr   c,$37F1
37CE: 28 02       jr   z,$37D2
37D0: 18 0A       jr   $37DC
37D2: CD D4 8F    call $8FD4
37D5: 1E B5       ld   e,$B5
37D7: 16 00       ld   d,$00
37D9: C3 D8 1C    jp   SPRITE_UPDATE_DE
37DC: CD 9E 36    call $369E
37DF: 21 EC 37    ld   hl,$37EC
37E2: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
37E5: E7          rst	INDEX_A_PLUS_HL
37E6: 5F          ld   e,a
37E7: 16 00       ld   d,$00
37E9: C3 D8 1C    jp   SPRITE_UPDATE_DE

37EC:		db	$bc, $bc, $bb, $b9, $b8

37F1: CD 9E 36    call $369E
37F4: 1E BE       ld   e,$BE
37F6: 16 00       ld   d,$00
37F8: C3 D8 1C    jp   SPRITE_UPDATE_DE
37FB: DD 7E 14    ld   a,(ix+$14)
37FE: E6 03       and  $03
3800: DD 34 14    inc  (ix+$14)
3803: FE 00       cp   $00
3805: 28 0A       jr   z,$3811
3807: FE 02       cp   $02
3809: CA A7 3A    jp   z,REMOVE_SPRITES
380C: DD 36 15 05 ld   (ix+TABLE_COUNTDOWN),$05
3810: C9          ret
3811: DD 36 15 30 ld   (ix+TABLE_COUNTDOWN),$30
3815: C9          ret
3816: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
381A: FD 36 02 00 ld   (iy+sprite_x),$00
381E: FD 36 06 00 ld   (iy+sprite2_x),$00
3822: C9          ret
3823: CD 9E 36    call $369E
3826: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
3829: A7          and  a
382A: 28 EA       jr   z,$3816
382C: CD 59 38    call $3859
382F: CD 33 38    call $3833
3832: C9          ret
3833: DD 7E 14    ld   a,(ix+$14)
3836: E6 03       and  $03
3838: 21 3F 38    ld   hl,$383F
383B: EF          rst	INDEX_ED_AT_2A_PLUS_HL
383C: C3 88 2B    jp   HW_SPRITE_UPDATER

; Four animation phases share three two-piece groups.
TWIN_GUN_FRAMES:
383F:   dw  $3847,$384D,$3853,$384D   ; frame addresses
3847:   db  $02,$40,$F0,$40,$00,$41
384D:   db  $02,$40,$F0,$40,$00,$42
3853:   db  $02,$40,$F0,$40,$00,$4A

3859: DD 7E 14    ld   a,(ix+$14)
385C: E6 03       and  $03
385E: 20 13       jr   nz,$3873
3860: CD E2 6C    call $6CE2
3863: C6 06       add  a,$06
3865: 47          ld   b,a
3866: D6 D8       sub  $D8
3868: FE 20       cp   $20
386A: D0          ret  nc
386B: DD 70 02    ld   (ix+$02),b
386E: DD 34 14    inc  (ix+$14)
3871: 18 07       jr   $387A
3873: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
3876: C0          ret  nz
3877: DD 34 14    inc  (ix+$14)
387A: DD 36 15 02 ld   (ix+TABLE_COUNTDOWN),$02
387E: DD 7E 14    ld   a,(ix+$14)
3881: E6 01       and  $01
3883: C8          ret  z
3884: DD 7E 14    ld   a,(ix+$14)
3887: E6 02       and  $02
3889: 21 94 38    ld   hl,$3894
388C: E7          rst	INDEX_A_PLUS_HL
388D: 57          ld   d,a
388E: 23          inc  hl
388F: 5E          ld   e,(hl)
3890: EB          ex   de,hl
3891: C3 FD 93    jp   $93FD

; One signed offset per barrel.
TWIN_MUZZLES:
3894:   db  $06,$FA   ; index 00  dx=+6 dy=-6
3896:   db  $0B,$00   ; index 01  dx=+11 dy=+0

3898: C9          ret
3899: CD 9E 36    call $369E
389C: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
389F: CA 98 39    jp   z,$3998
38A2: DD 7E 14    ld   a,(ix+$14)
38A5: A7          and  a
38A6: 20 16       jr   nz,$38BE
38A8: 1E 5A       ld   e,$5A
38AA: 16 50       ld   d,$50
38AC: C3 D8 1C    jp   SPRITE_UPDATE_DE
38AF: FD E5       push iy
38B1: E1          pop  hl
38B2: 11 04 00    ld   de,$0004
38B5: 06 10       ld   b,$10
38B7: 3E FF       ld   a,$FF
38B9: 77          ld   (hl),a
38BA: 19          add  hl,de
38BB: 10 FC       djnz $38B9
38BD: C9          ret
38BE: CD AF 38    call $38AF
38C1: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
38C4: 0F          rrca
38C5: 0F          rrca
38C6: E6 0F       and  $0F
38C8: FE 07       cp   $07
38CA: CA F4 38    jp   z,$38F4
38CD: FE 06       cp   $06
38CF: CA F4 38    jp   z,$38F4
38D2: 21 1E 39    ld   hl,$391E
38D5: EF          rst	INDEX_ED_AT_2A_PLUS_HL
38D6: DD 46 03    ld   b,(ix+TABLE_X_coord)
38D9: DD 4E 05    ld   c,(ix+TABLE_Y_coord)
38DC: C5          push bc
38DD: 1A          ld   a,(de)
38DE: 13          inc  de
38DF: 80          add  a,b
38E0: DD 77 03    ld   (ix+TABLE_X_coord),a
38E3: 1A          ld   a,(de)
38E4: 13          inc  de
38E5: 81          add  a,c
38E6: DD 77 05    ld   (ix+TABLE_Y_coord),a
38E9: CD 88 2B    call HW_SPRITE_UPDATER
38EC: C1          pop  bc
38ED: DD 70 03    ld   (ix+TABLE_X_coord),b
38F0: DD 71 05    ld   (ix+TABLE_Y_coord),c
38F3: C9          ret
38F4: 3E F8       ld   a,$F8
38F6: DD 86 03    add  a,(ix+TABLE_X_coord)
38F9: DD 77 03    ld   (ix+TABLE_X_coord),a
38FC: 3E F8       ld   a,$F8
38FE: DD 86 05    add  a,(ix+TABLE_Y_coord)
3901: DD 77 05    ld   (ix+TABLE_Y_coord),a
3904: 11 5E 39    ld   de,$395E
3907: CD 88 2B    call HW_SPRITE_UPDATER
390A: CD 88 2B    call HW_SPRITE_UPDATER
390D: 3E 08       ld   a,$08
390F: DD 86 03    add  a,(ix+TABLE_X_coord)
3912: DD 77 03    ld   (ix+TABLE_X_coord),a
3915: 3E 08       ld   a,$08
3917: DD 86 05    add  a,(ix+TABLE_Y_coord)
391A: DD 77 05    ld   (ix+TABLE_Y_coord),a
391D: C9          ret

391e:   db      $30, $39, $3c, $39, $48, $39, $48, $39, $82, $39, $82, $39, $5e, $39, $5e, $39
392e:   db      $48, $39, $f8, $f8, $04, $70, $01, $80, $11, $81, $00, $88, $10, $89, $f8, $f8
393e:   db      $04, $70, $01, $82, $11, $83, $00, $8a, $10, $8b, $00, $00, $09, $70, $f1, $80
394e:   db      $01, $c8, $11, $81, $f0, $c0, $00, $c1, $10, $c2, $ff, $88, $0f, $c9, $1f, $89
395e:   db      $0c, $70, $f2, $8c, $02, $8d, $12, $8e, $22, $8f, $f1, $94, $01, $95, $11, $96, $21, $97, $f0, $9c, $00, $9d, $10, $9e, $20, $9f
3978:   db      $04, $74, $2f, $8f, $1f, $8e, $0f, $8d, $ff, $8c
3982:   db      $00, $00, $09, $70, $f1, $90, $01, $d8, $11, $91, $f0, $d0, $00, $d1, $10, $d2, $ff, $99, $0f, $d9, $1f, $91

3998: DD 7E 14    ld   a,(ix+$14)
399B: A7          and  a
399C: C2 A7 3A    jp   nz,REMOVE_SPRITES
399F: DD 34 14    inc  (ix+$14)
39A2: DD 36 15 20 ld   (ix+TABLE_COUNTDOWN),$20
39A6: 3E 01       ld   a,$01
39A8: 32 9B E0    ld   ($E09B),a
39AB: C9          ret
39AC: A0          and  b

UPDATE_DOORS:
39AD: 21 94 E0    ld   hl,$E094
39B0: 7E          ld   a,(hl)
39B1: A7          and  a
39B2: 28 1F       jr   z,$39D3
39B4: 36 00       ld   (hl),$00
39B6: DD 7E 14    ld   a,(ix+$14)
39B9: FE 01       cp   $01
39BB: 38 0C       jr   c,$39C9
39BD: 28 14       jr   z,$39D3
39BF: DD 36 14 01 ld   (ix+$14),$01
39C3: DD 36 15 01 ld   (ix+TABLE_COUNTDOWN),$01
39C7: 18 0A       jr   $39D3
39C9: DD 36 14 01 ld   (ix+$14),$01
39CD: DD 36 15 10 ld   (ix+TABLE_COUNTDOWN),$10
39D1: 18 00       jr   $39D3
39D3: CD E5 39    call $39E5
39D6: DD 7E 14    ld   a,(ix+$14)	; Animation set for doors
39D9: E6 03       and  $03
39DB: 21 0C 3A    ld   hl,$3A0C
39DE: EF          rst	INDEX_ED_AT_2A_PLUS_HL
39DF: CD 88 2B    call HW_SPRITE_UPDATER	; Plot left side of doors
39E2: C3 88 2B    jp   HW_SPRITE_UPDATER	; And carry on with data for flipped right side.

39E5: CD 8D 3A    call ADJUST_Y_POSITION
39E8: DD 7E 14    ld   a,(ix+$14)	; check if not 0
39EB: A7          and  a
39EC: C8          ret  z
39ED: DD 35 15    dec  (ix+TABLE_COUNTDOWN)	; countdown timer
39F0: C0          ret  nz	; when 0
39F1: DD 7E 14    ld   a,(ix+$14)	; check current animation number
39F4: FE 03       cp   $03	; only max 3
39F6: 28 0B       jr   z,$3A03
39F8: DD 34 14    inc  (ix+$14)	; Aminations number
39FB: 21 08 3A    ld   hl,$3A08	; now set a countdown timer value
39FE: E7          rst	INDEX_A_PLUS_HL	; call RETURN_BYTE_AT_HL_PLUS_A
39FF: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a	; Save value
3A02: C9          ret
3A03: DD 36 14 00 ld   (ix+$14),$00	; Animation to 0
3A07: C9          ret


; Four gate phases. $39DB selects a pair of nine-piece groups. Each half uses its own flags.
GATE_TIMING:
3A08:   db  $40,$50,$40,$00
3A0C:   dw  $3A14,$3A3C,$3A64,$3A3C   ; second pose used twice
3A14:   db  $09,$50,$02,$A0,$12,$A1,$22,$A2,$01,$A8,$11,$A9,$21,$AA,$00,$B0,$10,$B1,$20,$B2   ; normal
3A28:   db  $09,$58,$52,$A0,$42,$A1,$32,$A2,$51,$A8,$41,$A9,$31,$AA,$50,$B0,$40,$B1,$30,$B2   ; reflected
3A3C:   db  $09,$50,$02,$A4,$12,$A5,$01,$AC,$11,$AD,$00,$B4,$10,$B5,$1F,$BD,$00,$FF,$00,$FF   ; normal
3A50:   db  $09,$58,$52,$A4,$42,$A5,$51,$AC,$41,$AD,$50,$B4,$40,$B5,$4F,$BD,$00,$FF,$00,$FF   ; reflected
3A64:   db  $09,$50,$02,$A3,$01,$AB,$00,$B3,$0F,$BB,$00,$FF,$00,$FF,$00,$FF,$00,$FF,$00,$FF   ; normal
3A78:   db  $09,$58,$52,$A3,$51,$AB,$50,$B3,$5F,$BB,$00,$FF,$00,$FF,$00,$FF,$00,$FF,$00,$FF   ; reflected

3A8C: C9          ret	; after processing all sprite tables this is the single little return byte orrrr bless him.

		; So this will move all sprites down with scrolling, and if off bottom enought will kill the item from table list.
ADJUST_Y_POSITION:
3A8D: 3A 62 E0    ld   a,(SCREEN_SCROLLING)	; Check if screen is scrolling
3A90: A7          and  a	; 0 or 1
3A91: C8          ret  z	; return if zero

3A92: DD 66 04    ld   h,(ix+TABLE_X_low)	; otherwise get high Y
3A95: DD 6E 05    ld   l,(ix+TABLE_Y_coord)	; low Y
3A98: 2B          dec  hl	; -1
3A99: DD 74 04    ld   (ix+TABLE_X_low),h	; Save back
3A9C: DD 75 05    ld   (ix+TABLE_Y_coord),l	; to pointers
3A9F: 7C          ld   a,h	; check high y position
3AA0: A7          and  a	; is it -1
3AA1: C8          ret  z	; nope then exit
3AA2: 7D          ld   a,l	; otherwise is check low position
3AA3: FE C0       cp   $C0	; less than $c0 ie $BF so that's like 4 sprites high off bottom
3AA5: D0          ret  nc	; not so then return to processing
3AA6: E1          pop  hl	; otherwise let's not return back to processing

REMOVE_SPRITES:
3AA7: DD 36 00 00 ld   (ix+TABLE_STATUS),$00	; kill off this object type
3AAB: DD 46 1A    ld   b,(ix+TABLE_SPRITE_QTY)	; Check how many sprites this item is
3AAE: 11 04 00    ld   de,$0004	; 4 bytes / sprites hardware offset
3AB1: FD 36 02 00 ld   (iy+sprite_x),$00	; kill it with a x = 0
3AB5: FD 19       add  iy,de	; add pointer to next
3AB7: 10 F8       djnz $3AB1	; do all for this item/object
3AB9: C9          ret	; return back to the processing loop. as we skiped the immediate return address

DIAGNOSTICS_MENU:
3ABA: CD C3 3A    call DISPLAY_SETTINGS	; Show status of Coin Credit, player lives stage, difficulty
3ABD: CD 8A 3D    call DISPLAY_DIP_SETTINGS	; Show the DIP SWITCH A and B settings and input controller buttons
3AC0: C3 08 3F    jp   SOUND_FX_DEMO	; Joystick left/right and fire to demo sound fx or music number.

DISPLAY_SETTINGS:
3AC3: 21 04 3C    ld   hl,$3C04	; COIN1
3AC6: 06 0C       ld   b,$0C
3AC8: CD C6 3B    call MESSAGE_DISPLAY
3ACB: 10 FB       djnz $3AC8
3ACD: CD 76 02    call READ_SW2_SETTINGS
3AD0: 3A 03 E0    ld   a,(START_BUTTONS)
3AD3: 32 3B E0    ld   (START_BUTTON_MIRROR),a
3AD6: 3A 06 E0    ld   a,(PORT_STATE_DSW1)
3AD9: 47          ld   b,a	; save to b for temp measures.
3ADA: E6 03       and  $03
3ADC: 87          add  a,a
3ADD: 21 E6 3B    ld   hl,$3BE6	; lookup the offset for the coin1 settings
3AE0: E7          rst	INDEX_A_PLUS_HL
3AE1: 32 5E D1    ld   ($D15E),a	; x=10, y=01
3AE4: 23          inc  hl
3AE5: 7E          ld   a,(hl)	; Credits for this coin(s)
3AE6: 32 5E D2    ld   ($D25E),a	; x=18, y=01
3AE9: 78          ld   a,b	; get back the SW1 value
3AEA: 0F          rrca
3AEB: 0F          rrca
3AEC: E6 03       and  $03
3AEE: 87          add  a,a
3AEF: 21 E6 3B    ld   hl,$3BE6	; lookup the offset for the coin2 settings
3AF2: E7          rst	INDEX_A_PLUS_HL
3AF3: 32 5D D1    ld   ($D15D),a	; x=10, y=02
3AF6: 23          inc  hl
3AF7: 7E          ld   a,(hl)	; Credits for this coin(s)
3AF8: 32 5D D2    ld   ($D25D),a
3AFB: 78          ld   a,b
3AFC: 07          rlca
3AFD: 07          rlca
3AFE: 07          rlca
3AFF: 07          rlca
3B00: E6 03       and  $03
3B02: 21 E2 3B    ld   hl,$3BE2	; Players you get for a game
3B05: E7          rst	INDEX_A_PLUS_HL
3B06: 32 5C D1    ld   ($D15C),a	; x=18, y=03
3B09: 78          ld   a,b
3B0A: 07          rlca
3B0B: 07          rlca
3B0C: E6 03       and  $03
3B0E: 21 FA 3B    ld   hl,$3BFA	; Starting stage table
3B11: E7          rst	INDEX_A_PLUS_HL
3B12: 32 7B D2    ld   ($D27B),a
3B15: 3A 07 E0    ld   a,(PORT_STATE_DSW2)
3B18: 47          ld   b,a
3B19: E6 01       and  $01
3B1B: CA 96 3B    jp   z,$3B96
3B1E: CB 48       bit  1,b
3B20: CA 9F 3B    jp   z,$3B9F
3B23: 21 17 3D    ld   hl,$3D17	; "UPRIGHT_ONE PLAYER"
3B26: CD C6 3B    call MESSAGE_DISPLAY
3B29: CB 58       bit  3,b
3B2B: CA 84 3B    jp   z,$3B84
3B2E: 21 43 3D    ld   hl,$3D43	; "DIFFICULT" if hard or normal
3B31: CD C6 3B    call MESSAGE_DISPLAY
3B34: CB 60       bit  4,b
3B36: CA 8D 3B    jp   z,$3B8D
3B39: 21 EF 3C    ld   hl,$3CEF
3B3C: CD C6 3B    call MESSAGE_DISPLAY
3B3F: 78          ld   a,b
3B40: 07          rlca
3B41: 07          rlca
3B42: 07          rlca
3B43: E6 07       and  $07
3B45: FE 07       cp   $07
3B47: CA B7 3B    jp   z,$3BB7
3B4A: 21 5B 3D    ld   hl,$3D5B
3B4D: CD C6 3B    call MESSAGE_DISPLAY
3B50: 21 74 3D    ld   hl,$3D74
3B53: CD C6 3B    call MESSAGE_DISPLAY
3B56: 78          ld   a,b
3B57: 07          rlca
3B58: 07          rlca
3B59: 07          rlca
3B5A: E6 07       and  $07
3B5C: FE 06       cp   $06
3B5E: CA A8 3B    jp   z,$3BA8
3B61: 87          add  a,a
3B62: 21 EE 3B    ld   hl,$3BEE
3B65: E7          rst	INDEX_A_PLUS_HL
3B66: 32 17 D2    ld   ($D217),a
3B69: 23          inc  hl
3B6A: 7E          ld   a,(hl)
3B6B: 32 16 D2    ld   ($D216),a

3B6E: 21 54 D0    ld   hl,$D054	; x=02, y=11
3B71: 06 0B       ld   b,$0B
3B73: CD D9 3B    call DOTTED_LINE
3B76: 21 FE 3B    ld   hl,$3BFE	; "BIT"
3B79: CD C6 3B    call MESSAGE_DISPLAY
3B7C: 21 54 D2    ld   hl,$D254	; x=18, y=11
3B7F: 06 0B       ld   b,$0B
3B81: C3 D9 3B    jp   DOTTED_LINE

3B84: 21 4F 3D    ld   hl,$3D4F	; "NORMAL"
3B87: CD C6 3B    call MESSAGE_DISPLAY
3B8A: C3 34 3B    jp   $3B34

3B8D: 21 E9 3C    ld   hl,$3CE9	; "ON"
3B90: CD C6 3B    call MESSAGE_DISPLAY
3B93: C3 3F 3B    jp   $3B3F

3B96: 21 01 3D    ld   hl,$3D01	; "TABLE"
3B99: CD C6 3B    call MESSAGE_DISPLAY
3B9C: C3 29 3B    jp   $3B29

3B9F: 21 2D 3D    ld   hl,$3D2D	; "UPRIGHT_TWO PLAYER"
3BA2: CD C6 3B    call MESSAGE_DISPLAY
3BA5: C3 29 3B    jp   $3B29

3BA8: 21 9A 3C    ld   hl,$3C9A	; "4"
3BAB: CD C6 3B    call MESSAGE_DISPLAY
3BAE: 21 9E 3C    ld   hl,$3C9E	; "10"
3BB1: CD C6 3B    call MESSAGE_DISPLAY
3BB4: C3 6E 3B    jp   $3B6E

3BB7: 21 A3 3C    ld   hl,$3CA3	; " BONUS NECESSARY"
3BBA: CD C6 3B    call MESSAGE_DISPLAY
3BBD: 21 C6 3C    ld   hl,$3CC6	; "                " spaces
3BC0: CD C6 3B    call MESSAGE_DISPLAY
3BC3: C3 6E 3B    jp   $3B6E

		; Display text to screen memory from the first two bytes then the string until the "@"
MESSAGE_DISPLAY:
3BC6: 5E          ld   e,(hl)	; screen memory low
3BC7: 23          inc  hl
3BC8: 56          ld   d,(hl)	; screen memory high
3BC9: 23          inc  hl
3BCA: 7E          ld   a,(hl)	; get first character
3BCB: 23          inc  hl
3BCC: FE 40       cp   $40	; end of string "@"
3BCE: C8          ret  z	; yes exit.
3BCF: 12          ld   (de),a	; display it
3BD0: 7B          ld   a,e
3BD1: C6 20       add  a,$20
3BD3: 5F          ld   e,a
3BD4: 30 F4       jr   nc,$3BCA	; if out side character range
3BD6: 14          inc  d
3BD7: 18 F1       jr   $3BCA

DOTTED_LINE:
3BD9: 11 20 00    ld   de,$0020	; next character space across
3BDC: 36 5B       ld   (hl),$5B	; "." special dot or dash graphic? Why not use $2e?
3BDE: 19          add  hl,de	; add to memory address
3BDF: 10 F8       djnz DOTTED_LINE
3BE1: C9          ret

3BE2:		db	"3245"			; Lives you get for new game
3BE6:		db	"11121321"		; Coin and credit values
3BEE: 		db	"151626273738"
3BFA:		db	"1357"			; Starting stage number

3BFE:	dw	$D1D4
	db	"BIT@"
3C04:	dw	$D05E
	db	" COIN1@"
3C0D:	dw	$D19E
	db	"COIN@"
3C14:	dw	$D29E
	db	"CREDIT@"
3C1D:	dw	$D05D
	db	" COIN2@"
3C26:	dw	$D19D
	db	"COIN @"
3C2E:	dw	$D29D
	db	"CREDIT@"
3C37:	dw	$D05C
	db	" PLAYER@"
3C41:	dw	$D058
	db	" SOUND@"
3C4A:	dw	$D05A
	db	" TYPE@"
3C52:	dw	$D058
	db	" SOUND @"
3C5C:	dw	$D05B
	db	" STARTING STAGE@"
3C6E:	dw	$D059
	db	" DEFFICULTY@"
3C7C:	dw	$D343
	db	"DIP SW OK   @"
3C8B:	dw	$D343
	db	"DIP SW CHECK@"
3C9A:	dw	$D217
	db	"4@"
3C9E:	dw	$D1F6
	db	"10@"
3CA3:	dw	$D057
	db	" BONUS NECESSARY                @"
3CC6:	dw	$D0B6
	db	"                                @"
3CE9:	dw	$D158
	db	"ON @"
3CEF:	dw	$D158
	db	"OFF@"
3CF5:	dw	$D289
	db	"ON @"
3CFB:	dw	$D289
	db	"OFF@"
3D01:	dw	$D15A
	db	"TABLE              @"
3D17:	dw	$D15A
	db	"UPRIGHT_ONE PLAYER @"
3D2D:	dw	$D15A
	db	"UPRIGHT_TWO PLAYERS@"
3D43:	dw	$D219
	db	"DIFFICULT@"
3D4F:	dw	$D219
	db	"NORMAL   @"
3D5B:	dw	$D057
	db	" FIRST BONUS  10000PTS@"
3D74:	dw	$D0B6
	db	"AND AFTER  50000PTS@"

DISPLAY_DIP_SETTINGS:
3D8A: 21 3C 3E    ld   hl,$3E3C	; "DIP SWITCH A"
3D8D: 06 12       ld   b,$12
3D8F: CD C6 3B    call MESSAGE_DISPLAY
3D92: 10 FB       djnz $3D8F	; Show both messages ie Switch A & B
3D94: 3A 06 E0    ld   a,(PORT_STATE_DSW1 )	; First Switch Status
3D97: 4F          ld   c,a	; keep status in c
3D98: 21 32 D2    ld   hl,$D232	; x=17, y=13
3D9B: 11 20 00    ld   de,$0020	; Next character
3D9E: 06 08       ld   b,$08	; Show out all 8 bits
3DA0: E6 01       and  $01	; a 0 or a 1
3DA2: 77          ld   (hl),a	; display it
3DA3: 19          add  hl,de	; next character on screen
3DA4: CB 09       rrc  c	; move bits right
3DA6: 79          ld   a,c	; put back to a
3DA7: 10 F7       djnz $3DA0	; show all 8 bits right to left
3DA9: 3A 07 E0    ld   a,(PORT_STATE_DSW2)	; Now do 2nd switch
3DAC: 4F          ld   c,a
3DAD: 21 31 D2    ld   hl,$D231	; x=17, y=14
3DB0: 06 08       ld   b,$08
3DB2: E6 01       and  $01
3DB4: 77          ld   (hl),a	; do same as above show all 8 bits
3DB5: 19          add  hl,de
3DB6: CB 09       rrc  c
3DB8: 79          ld   a,c
3DB9: 10 F7       djnz $3DB2

3DBB: 3A 04 E0    ld   a,(CONTROLLER_1)	; player 1 controller bits
3DBE: 4F          ld   c,a
3DBF: 21 AC D1    ld   hl,$D1AC	; x=13, y=19
3DC2: 06 04       ld   b,$04	; roll down screen 4 bit to match controller left/right/up/down
3DC4: E6 01       and  $01
3DC6: 77          ld   (hl),a
3DC7: 23          inc  hl
3DC8: CB 09       rrc  c
3DCA: 79          ld   a,c
3DCB: 10 F7       djnz $3DC4
3DCD: 21 AB D1    ld   hl,$D1AB	; x=13, y=20
3DD0: E6 01       and  $01
3DD2: 77          ld   (hl),a
3DD3: 2B          dec  hl
3DD4: CB 09       rrc  c
3DD6: 79          ld   a,c
3DD7: E6 01       and  $01
3DD9: 77          ld   (hl),a
3DDA: 3A 05 E0    ld   a,(CONTROLLER_2)	; player 2 controller bits
3DDD: 4F          ld   c,a
3DDE: 21 8C D3    ld   hl,$D38C	; x=28, y=19
3DE1: 06 04       ld   b,$04	; roll down screen 4 bit to match controller left/right/up/down
3DE3: E6 01       and  $01
3DE5: 77          ld   (hl),a
3DE6: 23          inc  hl
3DE7: CB 09       rrc  c
3DE9: 79          ld   a,c
3DEA: 10 F7       djnz $3DE3
3DEC: 21 8B D3    ld   hl,$D38B	; x=28, y=20
3DEF: E6 01       and  $01
3DF1: 77          ld   (hl),a
3DF2: 2B          dec  hl
3DF3: CB 09       rrc  c
3DF5: 79          ld   a,c
3DF6: E6 01       and  $01
3DF8: 77          ld   (hl),a
3DF9: 3A 03 E0    ld   a,(START_BUTTONS)	; Get start buttons 1P Start or 2P Start bits
3DFC: 47          ld   b,a
3DFD: E6 01       and  $01
3DFF: 21 89 D3    ld   hl,$D389	; x=28, y=22
3E02: 77          ld   (hl),a	; 1P
3E03: 2B          dec  hl
3E04: CB 08       rrc  b
3E06: 78          ld   a,b
3E07: E6 01       and  $01
3E09: 77          ld   (hl),a	; 2P
3E0A: 3A 03 E0    ld   a,(START_BUTTONS)	; Get Coin bits at this position
3E0D: 07          rlca
3E0E: 47          ld   b,a
3E0F: 21 A8 D1    ld   hl,$D1A8	; x=13, y=23
3E12: E6 01       and  $01
3E14: 77          ld   (hl),a	; Coin 1
3E15: 23          inc  hl
3E16: CB 00       rlc  b
3E18: 78          ld   a,b
3E19: E6 01       and  $01
3E1B: 77          ld   (hl),a	; Coin 2
3E1C: 21 46 D0    ld   hl,$D046	; x=02, y=25
3E1F: 06 0B       ld   b,$0B
3E21: CD D9 3B    call DOTTED_LINE
3E24: 21 33 3E    ld   hl,$3E33	; "OUTPUT"
3E27: CD C6 3B    call MESSAGE_DISPLAY
3E2A: 21 66 D2    ld   hl,$D266	; x=19, y=25
3E2D: 06 0B       ld   b,$0B
3E2F: CD D9 3B    call DOTTED_LINE
3E32: C9          ret

3E33:	dw	$D1A6
	db	"OUTPUT@"
3E3C:	dw	$D052
	db	" DIP SWICTH A@"
3E4C:	dw	$D051
	db	" DIP SWICTH B@"
3E5C:	dw	$D04F
	db	" 1P UP@"
3E65:	dw	$D04E
	db	" 1P DOWN@"
3E70:	dw	$D04D
	db	" 1P LEFT@"
3E7B:	dw	$D04C
	db	" 1P RIGHT@"
3E87:	dw	$D04B
	db	" 1P SHOOT1@"
3E94:	dw	$D04A
	db	" 1P SHOOT2@"
3EA1:	dw	$D049
	db	" COIN1@"
3EAA:	dw	$D048
	db	" COIN2@"
3EB3:	dw	$D24F
	db	"2P UP@"
3EBB:	dw	$D24E
	db	"2P DOWN@"
3EC5:	dw	$D24D
	db	"2P LEFT@"
3ECF:	dw	$D24C
	db	"2P RIGHT@"
3EDA:	dw	$D24B
	db	"2P SHOOT1@"
3EE6:	dw	$D24A
	db	"2P SHOOT2@"
3EF2:	dw	$D249
	db	"1P_START@"
3EFD:	dw	$D248
	db	"2P_START@"

SOUND_FX_DEMO:
3F08: 21 4D 3F    ld   hl,$3F4D	; Display TEST SOUND CODE
3F0B: 06 05       ld   b,$05
3F0D: CD C6 3B    call MESSAGE_DISPLAY
3F10: 10 FB       djnz $3F0D
3F12: 3A 44 E0    ld   a,(TEST_MODE_SFX_NUMBER)	; SFX / Music Number
3F15: 21 84 D2    ld   hl,$D284	; Character Screen x=20, y=27
3F18: 0E 00       ld   c,$00
3F1A: CD 9C 9C    call PRINT_NUMBER
3F1D: 21 44 E0    ld   hl,TEST_MODE_SFX_NUMBER
3F20: CD 30 3F    call CHANGE_SOUND_CODE	; Left right to adjust the SFX number
3F23: 3A 0C E0    ld   a,($E00C)
3F26: E6 07       and  $07
3F28: FE 01       cp   $01	; let's only call when long press is at a level
3F2A: C0          ret  nz
3F2B: 7E          ld   a,(hl)	; get current code
3F2C: 32 3A E0    ld   (SOUND_CODE),a	; Send to sound hardware latch
3F2F: C9          ret

CHANGE_SOUND_CODE:
3F30: 3A 08 E0    ld   a,(JOYSTICK1_RIGHT)	; move right
3F33: E6 07       and  $07	; take lower bits
3F35: FE 01       cp   $01	; = 1?
3F37: 28 0E       jr   z,$3F47	; yes right is SFX number + 1
3F39: 3A 09 E0    ld   a,(JOYSTICK1_LEFT)
3F3C: E6 07       and  $07	; take lower bits
3F3E: FE 01       cp   $01	; =1?
3F40: C0          ret  nz	; exit is not left
3F41: 35          dec  (hl)	; otherwise -1 code
3F42: 7E          ld   a,(hl)	; get number
3F43: E6 3F       and  $3F	; sound effect test only $01 - $3f
3F45: 77          ld   (hl),a	; save back
3F46: C9          ret

3F47: 34          inc  (hl)	; Advance on code
3F48: 7E          ld   a,(hl)	; load in
3F49: E6 3F       and  $3F	; only 0 - $3f
3F4B: 77          ld   (hl),a	; save back
3F4C: C9          ret

3F4D:	dw	$D044
	db	" TEST SOUND CODE@"
3F60:	dw	$D042
	db	" COUNTER1 =@"
3F6E:	dw	$D041
	db	" COUNTER2 =@"
3F7C:	dw	$D1C2
	db	"PUSH 1P START@"
3F8C:	dw	$D1C1
	db	"PUSH 2P START@"

	; Note rest of this space is full of $ff00 words up to the $4000 scenery block


ORG $4000

; Scenery overlays. X, sprite offset, packed world Y (little endian). $FF in the high byte ends the list.
; Y & $FFF0 gives the position. Bit 3 reflects, bits 0-2 select kind. $A318 reads these apart from the map.
TREES_ROCKS_TABLE:
4000:   db  $80,$0A,$10,$00   ; Y=$0010 palm
4004:   db  $A0,$0A,$18,$00   ; Y=$0010 palm reflected
4008:   db  $90,$0A,$20,$00   ; Y=$0020 palm
400C:   db  $10,$0A,$60,$00   ; Y=$0060 palm
4010:   db  $D0,$0A,$68,$00   ; Y=$0060 palm reflected
4014:   db  $50,$0A,$E0,$00   ; Y=$00E0 palm
4018:   db  $80,$0A,$10,$01   ; Y=$0110 palm
401C:   db  $A0,$0A,$18,$01   ; Y=$0110 palm reflected
4020:   db  $90,$0A,$20,$01   ; Y=$0120 palm
4024:   db  $50,$0A,$60,$01   ; Y=$0160 palm
4028:   db  $00,$0A,$D0,$01   ; Y=$01D0 palm
402C:   db  $20,$0A,$D8,$01   ; Y=$01D0 palm reflected
4030:   db  $10,$0A,$E0,$01   ; Y=$01E0 palm
4034:   db  $90,$0A,$E8,$01   ; Y=$01E0 palm reflected
4038:   db  $50,$0A,$20,$02   ; Y=$0220 palm
403C:   db  $90,$0A,$60,$02   ; Y=$0260 palm
4040:   db  $D0,$0A,$A0,$02   ; Y=$02A0 palm
4044:   db  $10,$0A,$60,$03   ; Y=$0360 palm
4048:   db  $90,$0A,$68,$03   ; Y=$0360 palm reflected
404C:   db  $50,$0A,$A0,$03   ; Y=$03A0 palm
4050:   db  $70,$00,$91,$04   ; Y=$0490 rock
4054:   db  $10,$00,$B1,$04   ; Y=$04B0 rock
4058:   db  $E0,$00,$D1,$04   ; Y=$04D0 rock
405C:   db  $40,$00,$F1,$04   ; Y=$04F0 rock
4060:   db  $A0,$00,$11,$05   ; Y=$0510 rock
4064:   db  $10,$00,$71,$05   ; Y=$0570 rock
4068:   db  $70,$00,$71,$05   ; Y=$0570 rock
406C:   db  $D0,$00,$71,$05   ; Y=$0570 rock

TREES_ROCKS_TABLE2:
4070:   db  $10,$0A,$20,$1A   ; Y=$1A20 palm
4074:   db  $80,$0A,$50,$1A   ; Y=$1A50 palm
4078:   db  $A0,$0A,$58,$1A   ; Y=$1A50 palm reflected
407C:   db  $90,$0A,$60,$1A   ; Y=$1A60 palm
4080:   db  $A0,$0A,$20,$1C   ; Y=$1C20 palm
4084:   db  $10,$00,$71,$20   ; Y=$2070 rock
4088:   db  $70,$00,$71,$20   ; Y=$2070 rock
408C:   db  $D0,$00,$71,$20   ; Y=$2070 rock
4090:   db  $10,$0A,$60,$21   ; Y=$2160 palm
4094:   db  $90,$0A,$68,$21   ; Y=$2160 palm reflected
4098:   db  $50,$0A,$A0,$21   ; Y=$21A0 palm
409C:   db  $A0,$00,$11,$23   ; Y=$2310 rock
40A0:   db  $10,$00,$71,$23   ; Y=$2370 rock
40A4:   db  $70,$00,$71,$23   ; Y=$2370 rock
40A8:   db  $D0,$00,$71,$23   ; Y=$2370 rock
40AC:   db  $50,$0A,$20,$24   ; Y=$2420 palm
40B0:   db  $50,$0A,$20,$40   ; Y=$4020 palm
40B4:   db  $40,$0A,$D0,$41   ; Y=$41D0 palm
40B8:   db  $60,$0A,$D8,$41   ; Y=$41D0 palm reflected
40BC:   db  $50,$0A,$E0,$41   ; Y=$41E0 palm
40C0:   db  $40,$0A,$D0,$42   ; Y=$42D0 palm
40C4:   db  $60,$0A,$D8,$42   ; Y=$42D0 palm reflected
40C8:   db  $50,$0A,$E0,$42   ; Y=$42E0 palm
40CC:   db  $A0,$00,$11,$45   ; Y=$4510 rock
40D0:   db  $30,$00,$31,$45   ; Y=$4530 rock
40D4:   db  $20,$00,$91,$45   ; Y=$4590 rock
40D8:   db  $70,$00,$B1,$45   ; Y=$45B0 rock
40DC:   db  $B0,$00,$D1,$45   ; Y=$45D0 rock
40E0:   db  $10,$00,$31,$46   ; Y=$4630 rock
40E4:   db  $60,$00,$51,$46   ; Y=$4650 rock
40E8:   db  $90,$00,$71,$46   ; Y=$4670 rock
40EC:   db  $C0,$00,$B1,$46   ; Y=$46B0 rock
40F0:   db  $10,$00,$71,$60   ; Y=$6070 rock
40F4:   db  $70,$00,$71,$60   ; Y=$6070 rock
40F8:   db  $D0,$00,$71,$60   ; Y=$6070 rock
40FC:   db  $10,$0A,$60,$61   ; Y=$6160 palm
4100:   db  $90,$0A,$68,$61   ; Y=$6160 palm reflected
4104:   db  $50,$0A,$A0,$61   ; Y=$61A0 palm
4108:   db  $A0,$00,$11,$63   ; Y=$6310 rock
410C:   db  $10,$00,$71,$63   ; Y=$6370 rock
4110:   db  $70,$00,$71,$63   ; Y=$6370 rock
4114:   db  $D0,$00,$71,$63   ; Y=$6370 rock
4118:   db  $80,$0A,$10,$64   ; Y=$6410 palm
411C:   db  $A0,$0A,$18,$64   ; Y=$6410 palm reflected
4120:   db  $90,$0A,$20,$64   ; Y=$6420 palm
4124:   db  $10,$0A,$60,$64   ; Y=$6460 palm
4128:   db  $D0,$0A,$68,$64   ; Y=$6460 palm reflected
412C:   db  $50,$0A,$E0,$64   ; Y=$64E0 palm
4130:   db  $A0,$00,$20,$FF   ; end

AREA1_MAP:
; Four 64-pixel blocks per row, left to right. Each row advances world Y by $40.

; Area 1
4134:   db  $0E,$0F,$1A,$20   ; Y=$0000
4138:   db  $21,$1F,$1D,$22   ; Y=$0040
413C:   db  $27,$2C,$1B,$00   ; Y=$0080
4140:   db  $12,$13,$23,$25   ; Y=$00C0
4144:   db  $1D,$09,$1A,$34   ; Y=$0100
4148:   db  $27,$2E,$30,$0B   ; Y=$0140
414C:   db  $4A,$29,$26,$01   ; Y=$0180
4150:   db  $1A,$20,$24,$25   ; Y=$01C0
4154:   db  $1E,$1C,$96,$20   ; Y=$0200
4158:   db  $0C,$34,$21,$09   ; Y=$0240
415C:   db  $02,$03,$29,$2E   ; Y=$0280
4160:   db  $34,$14,$15,$29   ; Y=$02C0
4164:   db  $34,$20,$1F,$34   ; Y=$0300
4168:   db  $21,$2C,$24,$25   ; Y=$0340
416C:   db  $23,$1C,$34,$34   ; Y=$0380
4170:   db  $34,$34,$34,$96   ; Y=$03C0
4174:   db  $C9,$CA,$CB,$CC   ; Y=$0400
4178:   db  $89,$88,$87,$86   ; Y=$0440
417C:   db  $2F,$32,$33,$34   ; Y=$0480
4180:   db  $34,$3C,$34,$2D   ; Y=$04C0
4184:   db  $34,$34,$2D,$34   ; Y=$0500
4188:   db  $2F,$2A,$2B,$2F   ; Y=$0540
418C:   db  $34,$34,$34,$34   ; Y=$0580
4190:   db  $34,$96,$34,$34   ; Y=$05C0
4194:   db  $34,$34,$C6,$C7   ; Y=$0600
4198:   db  $96,$34,$34,$34   ; Y=$0640
419C:   db  $34,$C8,$C7,$34   ; Y=$0680
41A0:   db  $97,$98,$34,$34   ; Y=$06C0
41A4:   db  $34,$34,$34,$96   ; Y=$0700
41A8:   db  $34,$34,$34,$34   ; Y=$0740
41AC:   db  $34,$34,$34,$34   ; Y=$0780
41B0:   db  $54,$55,$56,$57   ; Y=$07C0

; Area 2
41B4:   db  $95,$9F,$95,$9F   ; Y=$0800
41B8:   db  $9F,$95,$9F,$95   ; Y=$0840
41BC:   db  $95,$9F,$95,$9F   ; Y=$0880
41C0:   db  $9F,$95,$9F,$95   ; Y=$08C0
41C4:   db  $95,$9F,$95,$9F   ; Y=$0900
41C8:   db  $9F,$95,$9F,$95   ; Y=$0940
41CC:   db  $95,$9F,$95,$9F   ; Y=$0980
41D0:   db  $D3,$B4,$9F,$95   ; Y=$09C0
41D4:   db  $95,$9F,$CE,$CF   ; Y=$0A00
41D8:   db  $D0,$CF,$D3,$D2   ; Y=$0A40
41DC:   db  $95,$CE,$CF,$9F   ; Y=$0A80
41E0:   db  $9F,$95,$D1,$D0   ; Y=$0AC0
41E4:   db  $D3,$B4,$95,$9F   ; Y=$0B00
41E8:   db  $9F,$D1,$D0,$28   ; Y=$0B40
41EC:   db  $D1,$28,$95,$9F   ; Y=$0B80
41F0:   db  $9F,$95,$9F,$95   ; Y=$0BC0
41F4:   db  $BE,$BF,$C0,$C1   ; Y=$0C00
41F8:   db  $85,$84,$83,$82   ; Y=$0C40
41FC:   db  $9F,$95,$9F,$95   ; Y=$0C80
4200:   db  $9B,$9C,$95,$9F   ; Y=$0CC0
4204:   db  $9D,$95,$9F,$95   ; Y=$0D00
4208:   db  $4D,$4F,$51,$53   ; Y=$0D40
420C:   db  $4C,$4E,$50,$52   ; Y=$0D80
4210:   db  $99,$9F,$95,$9F   ; Y=$0DC0
4214:   db  $9F,$95,$9F,$95   ; Y=$0E00
4218:   db  $95,$9F,$95,$9A   ; Y=$0E40
421C:   db  $9F,$95,$9F,$95   ; Y=$0E80
4220:   db  $99,$9F,$95,$06   ; Y=$0EC0
4224:   db  $3B,$95,$9F,$07   ; Y=$0F00
4228:   db  $3F,$9F,$95,$07   ; Y=$0F40
422C:   db  $3F,$95,$9F,$07   ; Y=$0F80
4230:   db  $35,$B6,$B7,$31   ; Y=$0FC0

; Area 3
4234:   db  $41,$40,$41,$40   ; Y=$1000
4238:   db  $40,$B0,$40,$AF   ; Y=$1040
423C:   db  $41,$40,$B3,$40   ; Y=$1080
4240:   db  $B3,$41,$40,$41   ; Y=$10C0
4244:   db  $41,$AF,$AE,$40   ; Y=$1100
4248:   db  $B2,$B1,$B2,$B1   ; Y=$1140
424C:   db  $AE,$41,$B0,$41   ; Y=$1180
4250:   db  $41,$B3,$41,$40   ; Y=$11C0
4254:   db  $40,$41,$40,$B0   ; Y=$1200
4258:   db  $B3,$40,$AD,$AC   ; Y=$1240
425C:   db  $40,$B2,$B1,$41   ; Y=$1280
4260:   db  $AF,$AE,$41,$AF   ; Y=$12C0
4264:   db  $AD,$AC,$B3,$41   ; Y=$1300
4268:   db  $41,$B3,$AB,$AC   ; Y=$1340
426C:   db  $AB,$AC,$AF,$AE   ; Y=$1380
4270:   db  $41,$40,$41,$40   ; Y=$13C0
4274:   db  $AA,$A9,$A8,$9E   ; Y=$1400
4278:   db  $93,$8E,$8A,$CD   ; Y=$1440
427C:   db  $40,$42,$40,$41   ; Y=$1480
4280:   db  $41,$40,$41,$40   ; Y=$14C0
4284:   db  $40,$41,$40,$41   ; Y=$1500
4288:   db  $41,$40,$41,$40   ; Y=$1540
428C:   db  $40,$41,$40,$41   ; Y=$1580
4290:   db  $41,$40,$41,$40   ; Y=$15C0
4294:   db  $40,$41,$40,$41   ; Y=$1600
4298:   db  $41,$40,$41,$40   ; Y=$1640
429C:   db  $40,$41,$40,$41   ; Y=$1680
42A0:   db  $41,$40,$41,$40   ; Y=$16C0
42A4:   db  $40,$41,$40,$41   ; Y=$1700
42A8:   db  $41,$40,$41,$40   ; Y=$1740
42AC:   db  $BD,$41,$40,$43   ; Y=$1780
42B0:   db  $B9,$BA,$BB,$BC   ; Y=$17C0

; Area 4
42B4:   db  $34,$34,$34,$34   ; Y=$1800
42B8:   db  $34,$34,$34,$34   ; Y=$1840
42BC:   db  $63,$63,$62,$63   ; Y=$1880
42C0:   db  $34,$34,$34,$34   ; Y=$18C0
42C4:   db  $63,$61,$60,$63   ; Y=$1900
42C8:   db  $34,$34,$34,$34   ; Y=$1940
42CC:   db  $34,$34,$34,$34   ; Y=$1980
42D0:   db  $63,$76,$63,$63   ; Y=$19C0
42D4:   db  $19,$34,$34,$34   ; Y=$1A00
42D8:   db  $34,$34,$1A,$34   ; Y=$1A40
42DC:   db  $97,$98,$17,$16   ; Y=$1A80
42E0:   db  $17,$16,$44,$44   ; Y=$1AC0
42E4:   db  $44,$44,$44,$08   ; Y=$1B00
42E8:   db  $44,$3D,$3E,$11   ; Y=$1B40
42EC:   db  $3E,$44,$47,$48   ; Y=$1B80
42F0:   db  $3D,$46,$74,$75   ; Y=$1BC0
42F4:   db  $37,$44,$18,$73   ; Y=$1C00
42F8:   db  $10,$45,$3E,$44   ; Y=$1C40
42FC:   db  $16,$44,$44,$3D   ; Y=$1C80
4300:   db  $44,$3D,$3E,$44   ; Y=$1CC0
4304:   db  $3E,$44,$47,$48   ; Y=$1D00
4308:   db  $47,$48,$3A,$39   ; Y=$1D40
430C:   db  $34,$34,$34,$38   ; Y=$1D80
4310:   db  $34,$34,$34,$34   ; Y=$1DC0
4314:   db  $8C,$8D,$34,$34   ; Y=$1E00
4318:   db  $8B,$34,$34,$34   ; Y=$1E40
431C:   db  $34,$34,$34,$34   ; Y=$1E80
4320:   db  $34,$34,$34,$34   ; Y=$1EC0
4324:   db  $34,$34,$34,$34   ; Y=$1F00
4328:   db  $34,$34,$34,$34   ; Y=$1F40
432C:   db  $A2,$A3,$A6,$A7   ; Y=$1F80
4330:   db  $A0,$A1,$A4,$A5   ; Y=$1FC0

; Helicopter ride
4334:   db  $8F,$90,$91,$92   ; Y=$2000
4338:   db  $2F,$2A,$2B,$2F   ; Y=$2040
433C:   db  $34,$34,$34,$34   ; Y=$2080
4340:   db  $34,$96,$34,$34   ; Y=$20C0
4344:   db  $34,$20,$1F,$34   ; Y=$2100
4348:   db  $21,$2C,$24,$25   ; Y=$2140
434C:   db  $23,$1C,$34,$34   ; Y=$2180
4350:   db  $34,$34,$34,$96   ; Y=$21C0
4354:   db  $34,$34,$C6,$C7   ; Y=$2200
4358:   db  $96,$34,$34,$34   ; Y=$2240
435C:   db  $34,$C8,$C7,$34   ; Y=$2280
4360:   db  $97,$98,$34,$34   ; Y=$22C0
4364:   db  $34,$34,$2D,$34   ; Y=$2300
4368:   db  $2F,$2A,$2B,$2F   ; Y=$2340
436C:   db  $34,$34,$34,$34   ; Y=$2380
4370:   db  $34,$96,$34,$34   ; Y=$23C0

AREA2_MAP:
; Four 64-pixel blocks per row, left to right. Each row advances world Y by $40.

; Area 5
4374:   db  $10,$19,$04,$05   ; Y=$4000
4378:   db  $34,$34,$34,$34   ; Y=$4040
437C:   db  $C4,$C5,$34,$34   ; Y=$4080
4380:   db  $C2,$C3,$34,$0B   ; Y=$40C0
4384:   db  $0A,$34,$34,$01   ; Y=$4100
4388:   db  $59,$0C,$34,$49   ; Y=$4140
438C:   db  $58,$02,$03,$0B   ; Y=$4180
4390:   db  $34,$1A,$34,$01   ; Y=$41C0
4394:   db  $34,$0B,$77,$34   ; Y=$4200
4398:   db  $34,$01,$6D,$0B   ; Y=$4240
439C:   db  $0A,$34,$34,$01   ; Y=$4280
43A0:   db  $34,$1A,$34,$34   ; Y=$42C0
43A4:   db  $0C,$34,$0E,$0F   ; Y=$4300
43A8:   db  $02,$03,$0B,$5B   ; Y=$4340
43AC:   db  $34,$34,$01,$5A   ; Y=$4380
43B0:   db  $34,$34,$34,$34   ; Y=$43C0
43B4:   db  $C9,$CA,$CB,$CC   ; Y=$4400
43B8:   db  $89,$88,$87,$86   ; Y=$4440
43BC:   db  $49,$4A,$5E,$5F   ; Y=$4480
43C0:   db  $34,$34,$5C,$5D   ; Y=$44C0
43C4:   db  $2A,$2B,$2D,$34   ; Y=$4500
43C8:   db  $34,$49,$4A,$C6   ; Y=$4540
43CC:   db  $2D,$2A,$2B,$34   ; Y=$4580
43D0:   db  $96,$34,$32,$33   ; Y=$45C0
43D4:   db  $2F,$34,$49,$4A   ; Y=$4600
43D8:   db  $34,$2D,$2F,$34   ; Y=$4640
43DC:   db  $C4,$C5,$34,$3C   ; Y=$4680
43E0:   db  $C2,$C3,$96,$34   ; Y=$46C0
43E4:   db  $34,$34,$34,$34   ; Y=$4700
43E8:   db  $34,$49,$4A,$34   ; Y=$4740
43EC:   db  $4B,$98,$4B,$98   ; Y=$4780
43F0:   db  $54,$55,$56,$57   ; Y=$47C0

; Area 6
43F4:   db  $95,$9F,$95,$9F   ; Y=$4800
43F8:   db  $9F,$95,$9F,$95   ; Y=$4840
43FC:   db  $99,$9F,$95,$9F   ; Y=$4880
4400:   db  $9F,$95,$9F,$9A   ; Y=$48C0
4404:   db  $95,$9F,$95,$9F   ; Y=$4900
4408:   db  $99,$95,$9F,$95   ; Y=$4940
440C:   db  $9F,$95,$9F,$95   ; Y=$4980
4410:   db  $95,$9F,$95,$9A   ; Y=$49C0
4414:   db  $9F,$95,$9F,$95   ; Y=$4A00
4418:   db  $3B,$9F,$95,$06   ; Y=$4A40
441C:   db  $3F,$95,$9F,$07   ; Y=$4A80
4420:   db  $3F,$9F,$95,$07   ; Y=$4AC0
4424:   db  $3F,$95,$9F,$07   ; Y=$4B00
4428:   db  $3F,$9F,$95,$07   ; Y=$4B40
442C:   db  $3F,$95,$9F,$07   ; Y=$4B80
4430:   db  $64,$9F,$95,$65   ; Y=$4BC0
4434:   db  $BE,$BF,$C0,$C1   ; Y=$4C00
4438:   db  $85,$84,$83,$82   ; Y=$4C40
443C:   db  $D2,$B4,$95,$D1   ; Y=$4C80
4440:   db  $B4,$9F,$CE,$CF   ; Y=$4CC0
4444:   db  $53,$4D,$4F,$51   ; Y=$4D00
4448:   db  $52,$4C,$4E,$50   ; Y=$4D40
444C:   db  $95,$D3,$D2,$B4   ; Y=$4D80
4450:   db  $D2,$B4,$95,$9F   ; Y=$4DC0
4454:   db  $B4,$9F,$CE,$CF   ; Y=$4E00
4458:   db  $9F,$95,$D3,$B4   ; Y=$4E40
445C:   db  $4F,$51,$53,$4D   ; Y=$4E80
4460:   db  $4E,$50,$52,$4C   ; Y=$4EC0
4464:   db  $D3,$D2,$B4,$9F   ; Y=$4F00
4468:   db  $9F,$95,$D1,$D0   ; Y=$4F40
446C:   db  $D0,$CF,$9F,$D1   ; Y=$4F80
4470:   db  $B5,$B6,$B7,$B8   ; Y=$4FC0

; Area 7
4474:   db  $40,$41,$40,$41   ; Y=$5000
4478:   db  $66,$67,$41,$68   ; Y=$5040
447C:   db  $7A,$41,$78,$79   ; Y=$5080
4480:   db  $70,$40,$6E,$6F   ; Y=$50C0
4484:   db  $7D,$7E,$7F,$41   ; Y=$5100
4488:   db  $7A,$40,$78,$79   ; Y=$5140
448C:   db  $70,$41,$6E,$6F   ; Y=$5180
4490:   db  $66,$67,$41,$40   ; Y=$51C0
4494:   db  $40,$41,$40,$41   ; Y=$5200
4498:   db  $66,$67,$72,$7C   ; Y=$5240
449C:   db  $40,$41,$40,$41   ; Y=$5280
44A0:   db  $41,$69,$6A,$40   ; Y=$52C0
44A4:   db  $7A,$41,$40,$7B   ; Y=$5300
44A8:   db  $70,$80,$81,$71   ; Y=$5340
44AC:   db  $40,$41,$40,$41   ; Y=$5380
44B0:   db  $41,$40,$41,$40   ; Y=$53C0
44B4:   db  $AA,$A9,$A8,$9E   ; Y=$5400
44B8:   db  $93,$8E,$8A,$CD   ; Y=$5440
44BC:   db  $40,$41,$40,$41   ; Y=$5480
44C0:   db  $41,$40,$41,$40   ; Y=$54C0
44C4:   db  $40,$41,$40,$41   ; Y=$5500
44C8:   db  $41,$40,$41,$40   ; Y=$5540
44CC:   db  $40,$41,$40,$41   ; Y=$5580
44D0:   db  $41,$40,$41,$40   ; Y=$55C0
44D4:   db  $40,$41,$40,$41   ; Y=$5600
44D8:   db  $41,$40,$41,$40   ; Y=$5640
44DC:   db  $40,$41,$40,$41   ; Y=$5680
44E0:   db  $41,$40,$41,$40   ; Y=$56C0
44E4:   db  $40,$41,$40,$41   ; Y=$5700
44E8:   db  $41,$40,$41,$40   ; Y=$5740
44EC:   db  $40,$41,$40,$41   ; Y=$5780
44F0:   db  $B9,$BA,$BB,$BC   ; Y=$57C0

; Area 8
44F4:   db  $34,$34,$34,$34   ; Y=$5800
44F8:   db  $34,$97,$98,$34   ; Y=$5840
44FC:   db  $63,$61,$60,$63   ; Y=$5880
4500:   db  $63,$76,$62,$63   ; Y=$58C0
4504:   db  $C6,$C7,$34,$C6   ; Y=$5900
4508:   db  $34,$34,$34,$34   ; Y=$5940
450C:   db  $8C,$8D,$34,$17   ; Y=$5980
4510:   db  $8B,$17,$16,$44   ; Y=$59C0
4514:   db  $16,$44,$3D,$3E   ; Y=$5A00
4518:   db  $3D,$3E,$44,$44   ; Y=$5A40
451C:   db  $44,$44,$47,$48   ; Y=$5A80
4520:   db  $44,$46,$34,$34   ; Y=$5AC0
4524:   db  $37,$44,$36,$17   ; Y=$5B00
4528:   db  $34,$45,$44,$08   ; Y=$5B40
452C:   db  $16,$44,$44,$11   ; Y=$5B80
4530:   db  $D4,$44,$3D,$3E   ; Y=$5BC0
4534:   db  $3D,$3E,$44,$44   ; Y=$5C00
4538:   db  $44,$44,$47,$48   ; Y=$5C40
453C:   db  $47,$48,$34,$34   ; Y=$5C80
4540:   db  $8C,$8D,$34,$34   ; Y=$5CC0
4544:   db  $8B,$34,$34,$34   ; Y=$5D00
4548:   db  $34,$34,$34,$34   ; Y=$5D40
454C:   db  $34,$34,$34,$34   ; Y=$5D80
4550:   db  $3A,$39,$6C,$34   ; Y=$5DC0
4554:   db  $34,$38,$6B,$17   ; Y=$5E00
4558:   db  $36,$17,$16,$44   ; Y=$5E40
455C:   db  $44,$44,$3D,$3E   ; Y=$5E80
4560:   db  $3D,$3E,$44,$44   ; Y=$5EC0
4564:   db  $44,$44,$47,$48   ; Y=$5F00
4568:   db  $47,$48,$34,$34   ; Y=$5F40
456C:   db  $A2,$A3,$A6,$A7   ; Y=$5F80
4570:   db  $A0,$A1,$A4,$A5   ; Y=$5FC0

; Helicopter ride
4574:   db  $8F,$90,$91,$92   ; Y=$6000
4578:   db  $2F,$2A,$2B,$2F   ; Y=$6040
457C:   db  $34,$34,$34,$34   ; Y=$6080
4580:   db  $34,$96,$34,$34   ; Y=$60C0
4584:   db  $34,$20,$1F,$34   ; Y=$6100
4588:   db  $21,$2C,$24,$25   ; Y=$6140
458C:   db  $23,$1C,$34,$34   ; Y=$6180
4590:   db  $34,$34,$34,$96   ; Y=$61C0
4594:   db  $34,$34,$C6,$C7   ; Y=$6200
4598:   db  $96,$34,$34,$34   ; Y=$6240
459C:   db  $34,$C8,$C7,$34   ; Y=$6280
45A0:   db  $97,$98,$34,$34   ; Y=$62C0
45A4:   db  $34,$34,$2D,$34   ; Y=$6300
45A8:   db  $2F,$2A,$2B,$2F   ; Y=$6340
45AC:   db  $34,$34,$34,$34   ; Y=$6380
45B0:   db  $34,$96,$34,$34   ; Y=$63C0
45B4:   db  $0E,$0F,$1A,$20   ; Y=$6400
45B8:   db  $21,$1F,$1D,$22   ; Y=$6440
45BC:   db  $27,$2C,$1B,$00   ; Y=$6480
45C0:   db  $12,$13,$23,$25   ; Y=$64C0

TILE_DATA:
; 213 blocks, $00-$D4. Four rows of four (tile, attribute) pairs, top row first.
; Bits 7-6 extend tile number, 5-4 reflect X/Y upright, 3-0 select palette. Side margins are cropped.
; Block $00  map references = 2
45C4:   db  $88,$01,$89,$01,$8A,$01,$00,$00
45CC:   db  $90,$01,$91,$01,$92,$01,$00,$00
45D4:   db  $98,$01,$99,$01,$9A,$01,$00,$00
45DC:   db  $37,$84,$3B,$84,$37,$A4,$00,$00
; Block $01  map references = 6
45E4:   db  $3B,$84,$3B,$A4,$37,$84,$3B,$84
45EC:   db  $37,$84,$83,$21,$79,$21,$78,$21
45F4:   db  $65,$21,$64,$21,$63,$21,$62,$21
45FC:   db  $6D,$21,$6C,$21,$6B,$21,$6A,$21
; Block $02  map references = 3
4604:   db  $78,$01,$78,$01,$79,$01,$83,$01
460C:   db  $62,$01,$62,$01,$62,$01,$9C,$01
4614:   db  $62,$01,$62,$01,$64,$01,$66,$01
461C:   db  $6A,$01,$6B,$01,$6C,$01,$6E,$01
; Block $03  map references = 3
4624:   db  $3A,$84,$39,$84,$9E,$01,$9F,$01
462C:   db  $9D,$01,$3A,$84,$3B,$84,$37,$84
4634:   db  $67,$01,$3B,$84,$3A,$84,$39,$84
463C:   db  $6F,$01,$37,$84,$3B,$84,$3A,$84
; Block $04  map references = 1
4644:   db  $37,$84,$3B,$84,$3A,$84,$42,$03
464C:   db  $3B,$A4,$48,$03,$49,$03,$4A,$03
4654:   db  $3A,$A4,$50,$03,$51,$03,$52,$02
465C:   db  $39,$A4,$58,$03,$59,$02,$5A,$02
; Block $05  map references = 1
4664:   db  $43,$03,$44,$03,$3A,$84,$39,$84
466C:   db  $4B,$03,$4C,$03,$37,$A4,$3B,$84
4674:   db  $53,$02,$54,$02,$37,$84,$3A,$84
467C:   db  $5B,$02,$37,$84,$9E,$01,$9F,$01
; Block $06  map references = 2
4684:   db  $C3,$2C,$D6,$2C,$D5,$2C,$00,$00
468C:   db  $5C,$AB,$C3,$2C,$C2,$2C,$00,$00
4694:   db  $5D,$AB,$5E,$AB,$5F,$AB,$00,$00
469C:   db  $5C,$AB,$5D,$AB,$5E,$AB,$00,$00
; Block $07  map references = 8
46A4:   db  $CC,$2C,$CB,$2C,$CA,$2C,$00,$00
46AC:   db  $D4,$2C,$D3,$2C,$D2,$2C,$00,$00
46B4:   db  $DC,$2C,$DB,$2C,$DA,$2C,$00,$00
46BC:   db  $CF,$2C,$CE,$2C,$CD,$2C,$00,$00
; Block $08  map references = 2
46C4:   db  $B2,$EF,$B1,$EF,$B0,$EF,$00,$00
46CC:   db  $BA,$EF,$B9,$EF,$B8,$EF,$00,$00
46D4:   db  $79,$EF,$78,$EF,$45,$8A,$00,$00
46DC:   db  $45,$8A,$45,$8A,$45,$8A,$00,$00
; Block $09  map references = 2
46E4:   db  $5D,$04,$2C,$84,$06,$84,$07,$84
46EC:   db  $19,$A4,$18,$A4,$37,$84,$3B,$84
46F4:   db  $13,$A4,$37,$84,$3B,$A4,$3A,$84
46FC:   db  $55,$04,$05,$84,$04,$84,$29,$A4
; Block $0A  map references = 2
4704:   db  $00,$00,$00,$03,$01,$03,$3B,$84
470C:   db  $00,$00,$08,$03,$09,$03,$3A,$84
4714:   db  $00,$00,$10,$03,$11,$03,$3B,$A4
471C:   db  $00,$00,$18,$03,$19,$03,$3A,$A4
; Block $0B  map references = 6
4724:   db  $76,$21,$74,$21,$73,$21,$72,$21
472C:   db  $7D,$21,$7C,$21,$7B,$21,$7A,$21
4734:   db  $3B,$84,$A4,$21,$A3,$21,$A2,$21
473C:   db  $3A,$84,$3B,$84,$3A,$84,$3B,$84
; Block $0C  map references = 3
4744:   db  $72,$01,$73,$01,$74,$01,$76,$01
474C:   db  $7A,$01,$7B,$01,$7C,$01,$7D,$01
4754:   db  $A2,$01,$A3,$01,$A4,$01,$37,$84
475C:   db  $37,$84,$37,$A4,$3B,$A4,$3B,$84
; Block $0D  map references = 0
4764:   db  $05,$03,$06,$03,$07,$03,$00,$00
476C:   db  $0D,$03,$0E,$03,$0F,$03,$00,$00
4774:   db  $15,$03,$16,$03,$17,$03,$00,$00
477C:   db  $1D,$03,$1E,$03,$1F,$03,$00,$00
; Block $0E  map references = 3
4784:   db  $3B,$84,$37,$84,$21,$03,$22,$03
478C:   db  $3A,$A4,$28,$03,$29,$03,$2A,$03
4794:   db  $3B,$A4,$30,$03,$31,$03,$32,$03
479C:   db  $3A,$A4,$38,$02,$39,$02,$3A,$02
; Block $0F  map references = 3
47A4:   db  $23,$03,$24,$03,$37,$A4,$3B,$84
47AC:   db  $2B,$03,$2C,$03,$3B,$84,$3A,$84
47B4:   db  $33,$03,$34,$03,$AE,$01,$37,$A4
47BC:   db  $3B,$02,$3C,$02,$37,$84,$AF,$01
; Block $10  map references = 2
47C4:   db  $00,$00,$07,$23,$06,$23,$05,$23
47CC:   db  $00,$00,$0F,$23,$0E,$23,$0D,$23
47D4:   db  $00,$00,$17,$23,$16,$23,$15,$23
47DC:   db  $00,$00,$1F,$23,$1E,$23,$1D,$23
; Block $11  map references = 2
47E4:   db  $45,$8A,$45,$8A,$45,$8A,$00,$00
47EC:   db  $45,$8A,$45,$8A,$45,$8A,$00,$00
47F4:   db  $A2,$EF,$A1,$EF,$A0,$EF,$00,$00
47FC:   db  $AA,$EF,$A9,$EF,$A8,$EF,$00,$00
; Block $12  map references = 2
4804:   db  $86,$01,$87,$01,$9E,$01,$9F,$01
480C:   db  $8E,$01,$8F,$01,$B0,$01,$3B,$84
4814:   db  $96,$01,$97,$01,$B8,$01,$3A,$A4
481C:   db  $37,$84,$3B,$84,$3A,$84,$39,$84
; Block $13  map references = 2
4824:   db  $07,$A4,$06,$A4,$2C,$A4,$4D,$04
482C:   db  $37,$84,$3B,$84,$18,$84,$19,$84
4834:   db  $3A,$84,$3C,$81,$3D,$81,$13,$84
483C:   db  $29,$84,$04,$A4,$05,$A4,$4D,$04
; Block $14  map references = 1
4844:   db  $3A,$84,$3B,$84,$37,$84,$AA,$01
484C:   db  $3B,$A4,$84,$01,$B1,$01,$B2,$01
4854:   db  $3A,$A4,$8C,$01,$B9,$01,$BA,$01
485C:   db  $39,$A4,$94,$01,$95,$01,$96,$01
; Block $15  map references = 1
4864:   db  $AB,$01,$AC,$01,$82,$21,$81,$21
486C:   db  $B3,$01,$B4,$01,$B5,$01,$3B,$A4
4874:   db  $BB,$01,$BC,$01,$BD,$01,$37,$A4
487C:   db  $97,$01,$B8,$01,$37,$84,$3B,$A4
; Block $16  map references = 7
4884:   db  $45,$8A,$45,$8A,$45,$8A,$45,$8A
488C:   db  $45,$8A,$45,$8A,$45,$8A,$45,$8A
4894:   db  $46,$8A,$47,$8A,$45,$8A,$45,$8A
489C:   db  $3B,$84,$3A,$84,$46,$8A,$47,$8A
; Block $17  map references = 7
48A4:   db  $46,$8A,$47,$8A,$45,$8A,$45,$8A
48AC:   db  $3B,$84,$3A,$84,$46,$8A,$47,$8A
48B4:   db  $3A,$84,$3B,$84,$39,$84,$38,$84
48BC:   db  $37,$84,$3A,$84,$3B,$84,$39,$84
; Block $18  map references = 1
48C4:   db  $45,$8A,$45,$8A,$45,$8A,$61,$EA
48CC:   db  $45,$8A,$45,$8A,$61,$EA,$3B,$84
48D4:   db  $45,$8A,$61,$EA,$3C,$81,$3D,$81
48DC:   db  $61,$EA,$39,$84,$38,$84,$3B,$84
; Block $19  map references = 2
48E4:   db  $37,$84,$3B,$84,$3A,$84,$39,$84
48EC:   db  $3B,$84,$3A,$84,$39,$84,$3A,$84
48F4:   db  $3A,$84,$3C,$81,$3D,$81,$3B,$84
48FC:   db  $39,$84,$38,$84,$39,$84,$3A,$84
; Block $1A  map references = 7
4904:   db  $39,$84,$38,$84,$39,$84,$3A,$84
490C:   db  $3A,$84,$39,$84,$3A,$84,$3B,$84
4914:   db  $3B,$84,$3C,$81,$3D,$81,$37,$84
491C:   db  $3C,$81,$3D,$81,$3D,$A1,$3C,$A1
; Block $1B  map references = 2
4924:   db  $00,$A4,$11,$84,$09,$84,$01,$84
492C:   db  $1A,$94,$1E,$A4,$9E,$01,$9F,$01
4934:   db  $55,$04,$4D,$04,$31,$84,$37,$84
493C:   db  $4D,$04,$55,$04,$27,$94,$29,$A4
; Block $1C  map references = 4
4944:   db  $39,$84,$38,$84,$39,$84,$3A,$84
494C:   db  $3A,$84,$39,$84,$3A,$84,$3B,$84
4954:   db  $13,$A4,$3C,$81,$3D,$81,$37,$84
495C:   db  $55,$04,$27,$94,$06,$94,$07,$94
; Block $1D  map references = 3
4964:   db  $07,$A4,$06,$A4,$11,$A4,$00,$84
496C:   db  $37,$84,$3B,$84,$3A,$84,$08,$84
4974:   db  $3B,$84,$3A,$84,$10,$84,$02,$A4
497C:   db  $3A,$84,$39,$84,$18,$84,$19,$84
; Block $1E  map references = 1
4984:   db  $0B,$84,$37,$84,$3B,$84,$3A,$84
498C:   db  $55,$04,$05,$84,$12,$A4,$1E,$A4
4994:   db  $5D,$04,$55,$04,$4D,$04,$45,$04
499C:   db  $07,$A4,$06,$A4,$09,$A4,$27,$A4
; Block $1F  map references = 5
49A4:   db  $4D,$04,$45,$04,$2C,$84,$01,$84
49AC:   db  $55,$04,$4D,$04,$2C,$94,$29,$A4
49B4:   db  $5D,$04,$00,$A4,$11,$84,$29,$B4
49BC:   db  $19,$A4,$18,$A4,$3B,$84,$37,$84
; Block $20  map references = 7
49C4:   db  $01,$A4,$2C,$A4,$45,$04,$4D,$04
49CC:   db  $29,$84,$2C,$B4,$4D,$04,$55,$04
49D4:   db  $29,$94,$11,$A4,$00,$84,$5D,$04
49DC:   db  $37,$84,$3B,$84,$18,$84,$19,$84
; Block $21  map references = 6
49E4:   db  $13,$94,$55,$04,$5D,$04,$55,$04
49EC:   db  $13,$84,$4D,$04,$45,$04,$4D,$04
49F4:   db  $13,$94,$35,$84,$36,$84,$55,$04
49FC:   db  $3B,$84,$07,$A4,$24,$94,$19,$84
; Block $22  map references = 2
4A04:   db  $0B,$84,$38,$84,$39,$84,$3A,$84
4A0C:   db  $16,$84,$39,$84,$3A,$84,$38,$84
4A14:   db  $22,$84,$3D,$A1,$3C,$A1,$37,$84
4A1C:   db  $4D,$04,$15,$A4,$2E,$84,$1E,$A4
; Block $23  map references = 5
4A24:   db  $15,$A4,$2E,$A4,$18,$B4,$37,$84
4A2C:   db  $55,$04,$5D,$04,$2F,$A4,$1E,$A4
4A34:   db  $4D,$04,$55,$04,$4D,$04,$45,$04
4A3C:   db  $55,$04,$5D,$04,$55,$04,$4D,$04
; Block $24  map references = 4
4A44:   db  $0B,$84,$37,$84,$3B,$84,$3A,$84
4A4C:   db  $55,$04,$05,$84,$12,$A4,$1E,$A4
4A54:   db  $5D,$04,$36,$A4,$35,$A4,$55,$04
4A5C:   db  $55,$04,$4D,$04,$45,$04,$4D,$04
; Block $25  map references = 6
4A64:   db  $37,$84,$3B,$84,$3A,$84,$0B,$A4
4A6C:   db  $1E,$84,$12,$84,$05,$A4,$55,$04
4A74:   db  $45,$04,$4D,$04,$55,$04,$5D,$04
4A7C:   db  $27,$84,$09,$84,$06,$84,$07,$84
; Block $26  map references = 1
4A84:   db  $55,$04,$5D,$04,$27,$84,$01,$84
4A8C:   db  $2C,$84,$01,$84,$37,$84,$3B,$84
4A94:   db  $2F,$A4,$32,$84,$3B,$84,$3A,$84
4A9C:   db  $4D,$04,$16,$94,$3A,$84,$39,$84
; Block $27  map references = 3
4AA4:   db  $37,$84,$18,$94,$2E,$84,$15,$84
4AAC:   db  $1E,$84,$2F,$84,$5D,$24,$55,$04
4AB4:   db  $45,$04,$4D,$04,$55,$04,$4D,$04
4ABC:   db  $4D,$04,$55,$04,$4D,$04,$55,$04
; Block $28  map references = 2
4AC4:   db  $5E,$8B,$5D,$8B,$5E,$8B,$5F,$8B
4ACC:   db  $5D,$8B,$5E,$8B,$5C,$8B,$5D,$8B
4AD4:   db  $11,$EB,$10,$EB,$5D,$8B,$5E,$8B
4ADC:   db  $5E,$8B,$5D,$8B,$5C,$8B,$5D,$8B
; Block $29  map references = 3
4AE4:   db  $37,$84,$3B,$84,$03,$84,$05,$A4
4AEC:   db  $3B,$84,$3A,$84,$39,$84,$0C,$84
4AF4:   db  $3A,$84,$14,$84,$15,$84,$55,$04
4AFC:   db  $13,$84,$55,$04,$5D,$04,$5D,$04
; Block $2A  map references = 7
4B04:   db  $38,$84,$39,$84,$3A,$84,$3B,$84
4B0C:   db  $3A,$84,$39,$84,$3B,$84,$3E,$84
4B14:   db  $39,$84,$3A,$84,$39,$84,$3A,$84
4B1C:   db  $38,$84,$39,$84,$3A,$84,$3B,$84
; Block $2B  map references = 7
4B24:   db  $3A,$84,$39,$84,$39,$84,$3A,$84
4B2C:   db  $3F,$84,$39,$84,$3A,$84,$39,$84
4B34:   db  $39,$84,$38,$84,$39,$84,$3A,$84
4B3C:   db  $3A,$84,$39,$84,$38,$84,$39,$84
; Block $2C  map references = 5
4B44:   db  $5D,$04,$55,$04,$4D,$04,$45,$04
4B4C:   db  $55,$04,$4D,$24,$45,$04,$4D,$04
4B54:   db  $5D,$04,$55,$04,$4D,$24,$45,$24
4B5C:   db  $4D,$04,$55,$24,$5D,$04,$55,$04
; Block $2D  map references = 7
4B64:   db  $38,$84,$39,$84,$3A,$84,$3B,$84
4B6C:   db  $39,$84,$38,$84,$39,$84,$3A,$84
4B74:   db  $3A,$84,$39,$84,$3A,$84,$3B,$84
4B7C:   db  $3B,$84,$39,$84,$3E,$84,$3F,$84
; Block $2E  map references = 2
4B84:   db  $45,$04,$55,$04,$5D,$04,$55,$04
4B8C:   db  $4D,$04,$55,$04,$4D,$04,$5D,$04
4B94:   db  $55,$04,$35,$84,$36,$84,$55,$04
4B9C:   db  $4D,$04,$45,$04,$4D,$04,$5D,$04
; Block $2F  map references = 13
4BA4:   db  $3B,$84,$3A,$84,$39,$84,$3A,$84
4BAC:   db  $3A,$84,$3E,$84,$3F,$84,$39,$84
4BB4:   db  $39,$84,$38,$84,$39,$84,$3A,$84
4BBC:   db  $3A,$84,$39,$84,$3A,$84,$3B,$84
; Block $30  map references = 1
4BC4:   db  $55,$04,$5D,$04,$05,$84,$10,$A4
4BCC:   db  $4D,$04,$55,$04,$00,$A4,$10,$B4
4BD4:   db  $55,$04,$00,$A4,$10,$B4,$37,$84
4BDC:   db  $05,$94,$10,$B4,$3A,$84,$3B,$84
; Block $31  map references = 1
4BE4:   db  $C4,$AA,$C3,$AA,$C2,$AA,$00,$00
4BEC:   db  $CC,$AA,$CB,$AA,$CA,$AA,$00,$00
4BF4:   db  $D4,$AF,$D3,$AF,$D2,$AF,$00,$00
4BFC:   db  $DF,$2C,$DE,$2C,$DD,$2C,$00,$00
; Block $32  map references = 2
4C04:   db  $38,$84,$39,$84,$3A,$84,$3B,$84
4C0C:   db  $3A,$84,$39,$84,$3B,$84,$3A,$84
4C14:   db  $39,$84,$3A,$84,$39,$84,$3A,$84
4C1C:   db  $38,$84,$39,$84,$3A,$84,$3E,$84
; Block $33  map references = 2
4C24:   db  $3A,$84,$39,$84,$39,$84,$3A,$84
4C2C:   db  $39,$84,$39,$84,$3A,$84,$39,$84
4C34:   db  $39,$84,$38,$84,$39,$84,$3A,$84
4C3C:   db  $3F,$84,$39,$84,$38,$84,$39,$84
; Block $34  map references = 241
4C44:   db  $39,$84,$3A,$84,$3B,$84,$37,$84
4C4C:   db  $38,$84,$39,$84,$3A,$84,$3B,$84
4C54:   db  $39,$A4,$38,$A4,$39,$84,$3A,$84
4C5C:   db  $38,$84,$39,$84,$3A,$84,$3B,$84
; Block $35  map references = 1
4C64:   db  $00,$00,$C2,$8A,$C3,$8A,$C4,$8A
4C6C:   db  $00,$00,$CA,$8A,$CB,$8A,$CC,$8A
4C74:   db  $00,$00,$D2,$8F,$D3,$8F,$D4,$8F
4C7C:   db  $00,$00,$DD,$0C,$DE,$0C,$DF,$0C
; Block $36  map references = 2
4C84:   db  $45,$8A,$45,$8A,$45,$8A,$61,$EA
4C8C:   db  $45,$8A,$45,$8A,$61,$EA,$3B,$84
4C94:   db  $45,$8A,$61,$EA,$39,$84,$3A,$84
4C9C:   db  $61,$EA,$39,$84,$38,$84,$3B,$84
; Block $37  map references = 2
4CA4:   db  $37,$84,$3A,$84,$39,$84,$60,$EA
4CAC:   db  $3B,$84,$39,$84,$60,$EA,$45,$8A
4CB4:   db  $3A,$84,$60,$EA,$45,$8A,$45,$8A
4CBC:   db  $60,$EA,$45,$8A,$45,$8A,$45,$8A
; Block $38  map references = 2
4CC4:   db  $3B,$84,$8E,$CA,$8F,$CA,$8E,$EA
4CCC:   db  $8D,$CA,$8C,$CA,$8C,$CA,$8C,$EA
4CD4:   db  $95,$CA,$96,$CA,$97,$CA,$96,$EA
4CDC:   db  $9D,$CA,$9E,$CA,$9F,$CA,$9E,$EA
; Block $39  map references = 2
4CE4:   db  $A3,$CA,$A4,$CA,$A5,$CA,$A4,$EA
4CEC:   db  $AB,$CA,$AC,$CA,$AD,$CA,$AC,$EA
4CF4:   db  $B3,$CA,$B4,$CA,$B5,$CA,$B4,$EA
4CFC:   db  $BB,$CA,$BC,$CA,$BD,$CA,$BC,$EA
; Block $3A  map references = 2
4D04:   db  $3B,$84,$3A,$84,$39,$84,$7C,$CA
4D0C:   db  $3A,$84,$39,$84,$38,$84,$7A,$CA
4D14:   db  $3B,$84,$37,$84,$3B,$84,$7B,$CA
4D1C:   db  $37,$84,$3B,$84,$3A,$84,$39,$84
; Block $3B  map references = 2
4D24:   db  $00,$00,$D5,$0C,$D6,$0C,$C3,$0C
4D2C:   db  $00,$00,$C2,$0C,$C3,$0C,$5C,$8C
4D34:   db  $00,$00,$5F,$8C,$5E,$8C,$5D,$8C
4D3C:   db  $00,$00,$5E,$8C,$5D,$8C,$5C,$8C
; Block $3C  map references = 2
4D44:   db  $3A,$84,$39,$84,$39,$84,$3A,$84
4D4C:   db  $3E,$84,$3F,$84,$3A,$84,$39,$84
4D54:   db  $39,$84,$38,$84,$39,$84,$3A,$84
4D5C:   db  $3A,$84,$39,$84,$38,$84,$39,$84
; Block $3D  map references = 10
4D64:   db  $DA,$8A,$DB,$8A,$45,$8A,$45,$8A
4D6C:   db  $45,$8A,$45,$8A,$DA,$8A,$DB,$8A
4D74:   db  $45,$8A,$45,$8A,$45,$8A,$45,$8A
4D7C:   db  $45,$8A,$45,$8A,$45,$8A,$45,$8A
; Block $3E  map references = 11
4D84:   db  $45,$8A,$45,$8A,$45,$8A,$45,$8A
4D8C:   db  $45,$8A,$45,$8A,$45,$8A,$45,$8A
4D94:   db  $DA,$8A,$DB,$8A,$45,$8A,$45,$8A
4D9C:   db  $45,$8A,$45,$8A,$DA,$8A,$DB,$8A
; Block $3F  map references = 7
4DA4:   db  $00,$00,$CA,$0C,$CB,$0C,$CC,$0C
4DAC:   db  $00,$00,$D2,$0C,$D3,$0C,$D4,$0C
4DB4:   db  $00,$00,$DA,$0C,$DB,$0C,$DC,$0C
4DBC:   db  $00,$00,$CD,$0C,$CE,$0C,$CF,$0C
; Block $40  map references = 81
4DC4:   db  $40,$86,$41,$86,$42,$86,$43,$86
4DCC:   db  $41,$86,$42,$86,$42,$86,$44,$86
4DD4:   db  $41,$86,$43,$86,$43,$86,$44,$86
4DDC:   db  $41,$86,$42,$86,$44,$86,$43,$86
; Block $41  map references = 84
4DE4:   db  $44,$86,$42,$86,$41,$86,$40,$86
4DEC:   db  $43,$86,$42,$86,$42,$86,$41,$86
4DF4:   db  $42,$86,$44,$86,$42,$86,$42,$86
4DFC:   db  $44,$86,$41,$86,$42,$86,$41,$86
; Block $42  map references = 1
4E04:   db  $42,$86,$49,$86,$4A,$86,$4B,$86
4E0C:   db  $50,$86,$51,$86,$52,$86,$53,$86
4E14:   db  $58,$86,$59,$86,$5A,$86,$5B,$86
4E1C:   db  $43,$86,$44,$86,$43,$86,$42,$86
; Block $43  map references = 1
4E24:   db  $44,$86,$43,$86,$42,$86,$44,$86
4E2C:   db  $4C,$86,$4D,$86,$4E,$86,$42,$86
4E34:   db  $54,$86,$55,$86,$56,$86,$41,$86
4E3C:   db  $41,$86,$42,$86,$43,$86,$43,$86
; Block $44  map references = 37
4E44:   db  $84,$CF,$85,$CF,$86,$CF,$87,$CF
4E4C:   db  $85,$CF,$86,$CF,$85,$CF,$87,$CF
4E54:   db  $86,$CF,$85,$CF,$84,$CF,$85,$CF
4E5C:   db  $87,$CF,$86,$CF,$85,$CF,$84,$CF
; Block $45  map references = 2
4E64:   db  $46,$8A,$47,$8A,$45,$8A,$45,$8A
4E6C:   db  $3B,$84,$3A,$84,$4F,$8A,$45,$8A
4E74:   db  $3A,$84,$78,$8A,$45,$8A,$45,$8A
4E7C:   db  $78,$8A,$45,$8A,$45,$8A,$45,$8A
; Block $46  map references = 2
4E84:   db  $45,$8A,$45,$8A,$45,$8A,$63,$8A
4E8C:   db  $45,$8A,$45,$8A,$63,$8A,$3B,$84
4E94:   db  $45,$8A,$57,$8A,$39,$84,$3A,$84
4E9C:   db  $45,$8A,$45,$8A,$79,$8A,$7A,$8A
; Block $47  map references = 8
4EA4:   db  $79,$8A,$7A,$8A,$3B,$84,$3A,$84
4EAC:   db  $45,$8A,$45,$8A,$79,$8A,$7A,$8A
4EB4:   db  $45,$8A,$45,$8A,$45,$8A,$45,$8A
4EBC:   db  $45,$8A,$45,$8A,$45,$8A,$45,$8A
; Block $48  map references = 8
4EC4:   db  $3B,$84,$3A,$84,$39,$84,$3A,$84
4ECC:   db  $3A,$84,$39,$84,$38,$84,$3B,$84
4ED4:   db  $79,$8A,$7A,$8A,$39,$84,$3A,$84
4EDC:   db  $45,$8A,$45,$8A,$79,$8A,$7A,$8A
; Block $49  map references = 5
4EE4:   db  $37,$84,$82,$88,$81,$88,$80,$88
4EEC:   db  $3B,$84,$83,$88,$84,$88,$84,$88
4EF4:   db  $3A,$84,$3B,$A4,$85,$88,$86,$88
4EFC:   db  $39,$84,$3A,$A4,$39,$A4,$3A,$84
; Block $4A  map references = 5
4F04:   db  $8C,$88,$3A,$84,$37,$84,$3B,$84
4F0C:   db  $84,$88,$8B,$88,$8A,$88,$37,$84
4F14:   db  $87,$88,$88,$88,$89,$88,$3B,$84
4F1C:   db  $39,$84,$38,$84,$39,$A4,$3A,$84
; Block $4B  map references = 2
4F24:   db  $3A,$84,$39,$84,$3A,$84,$3B,$84
4F2C:   db  $39,$84,$3A,$84,$3B,$84,$3A,$84
4F34:   db  $3B,$84,$37,$84,$C4,$0D,$C5,$0D
4F3C:   db  $3A,$84,$39,$84,$3A,$84,$3B,$84
; Block $4C  map references = 3
4F44:   db  $92,$80,$93,$80,$94,$80,$95,$80
4F4C:   db  $9A,$80,$A0,$80,$99,$88,$A8,$88
4F54:   db  $98,$88,$99,$88,$98,$88,$B0,$88
4F5C:   db  $99,$88,$98,$88,$99,$88,$B8,$88
; Block $4D  map references = 3
4F64:   db  $98,$88,$99,$88,$98,$88,$B8,$88
4F6C:   db  $99,$88,$98,$88,$99,$88,$96,$88
4F74:   db  $9B,$80,$9C,$80,$9D,$80,$9E,$80
4F7C:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5F,$8B
; Block $4E  map references = 3
4F84:   db  $A1,$89,$A2,$89,$A3,$89,$A4,$89
4F8C:   db  $A9,$89,$AA,$89,$AB,$89,$AC,$89
4F94:   db  $B1,$89,$B2,$89,$B3,$89,$B4,$89
4F9C:   db  $B9,$89,$AA,$89,$BB,$89,$BC,$89
; Block $4F  map references = 3
4FA4:   db  $B9,$89,$BA,$89,$A7,$89,$C0,$89
4FAC:   db  $97,$89,$AE,$89,$AF,$89,$C8,$89
4FB4:   db  $97,$89,$B6,$89,$B7,$89,$D0,$89
4FBC:   db  $9F,$80,$BE,$89,$BF,$89,$D8,$89
; Block $50  map references = 3
4FC4:   db  $A5,$89,$A1,$A9,$95,$A0,$93,$A0
4FCC:   db  $AD,$89,$A9,$A9,$A8,$A8,$7C,$A0
4FD4:   db  $B5,$89,$B1,$A9,$B0,$A8,$99,$88
4FDC:   db  $BD,$89,$B9,$A9,$B8,$A8,$98,$88
; Block $51  map references = 3
4FE4:   db  $C1,$89,$B9,$A9,$B8,$A8,$99,$88
4FEC:   db  $C9,$89,$97,$A9,$96,$A8,$98,$88
4FF4:   db  $D1,$89,$97,$A9,$9B,$80,$9C,$80
4FFC:   db  $D9,$89,$5E,$8B,$5E,$8B,$5D,$8B
; Block $52  map references = 3
5004:   db  $93,$A0,$93,$80,$93,$A0,$92,$A0
500C:   db  $7C,$A0,$7C,$80,$7C,$A0,$9A,$A0
5014:   db  $99,$88,$98,$88,$99,$88,$98,$88
501C:   db  $98,$88,$99,$88,$98,$88,$99,$88
; Block $53  map references = 3
5024:   db  $99,$88,$98,$88,$99,$88,$98,$88
502C:   db  $98,$88,$99,$88,$98,$88,$99,$88
5034:   db  $9D,$80,$9D,$A0,$9C,$A0,$9B,$A0
503C:   db  $5E,$8B,$5D,$8B,$5C,$8B,$5D,$8B
; Block $54  map references = 2
5044:   db  $00,$00,$C2,$8A,$C3,$8A,$C4,$8A
504C:   db  $00,$00,$CA,$8A,$CB,$8A,$CC,$8A
5054:   db  $00,$00,$D2,$8A,$D3,$8A,$D4,$8A
505C:   db  $00,$00,$37,$84,$3B,$84,$3A,$84
; Block $55  map references = 2
5064:   db  $C5,$8A,$C6,$8A,$37,$84,$3B,$84
506C:   db  $CD,$8A,$CE,$8A,$3B,$84,$3A,$84
5074:   db  $D5,$8A,$D6,$8A,$3A,$84,$39,$84
507C:   db  $3A,$84,$3B,$84,$37,$84,$3B,$84
; Block $56  map references = 2
5084:   db  $37,$84,$3B,$84,$C6,$AA,$C5,$AA
508C:   db  $3B,$84,$3A,$84,$CE,$AA,$CD,$AA
5094:   db  $3A,$84,$39,$84,$D6,$AA,$D5,$AA
509C:   db  $39,$84,$38,$84,$39,$84,$3A,$84
; Block $57  map references = 2
50A4:   db  $C4,$AA,$C3,$AA,$C2,$AA,$00,$00
50AC:   db  $CC,$AA,$CB,$AA,$CA,$AA,$00,$00
50B4:   db  $D4,$AA,$D3,$AA,$D2,$AA,$00,$00
50BC:   db  $37,$84,$3B,$84,$3A,$84,$00,$00
; Block $58  map references = 1
50C4:   db  $78,$01,$79,$21,$78,$21,$78,$21
50CC:   db  $78,$01,$62,$01,$62,$01,$A6,$01
50D4:   db  $78,$01,$62,$01,$62,$01,$62,$01
50DC:   db  $78,$01,$62,$01,$62,$01,$7F,$01
; Block $59  map references = 1
50E4:   db  $00,$00,$60,$01,$61,$01,$6C,$01
50EC:   db  $00,$00,$68,$01,$69,$01,$74,$01
50F4:   db  $00,$00,$70,$01,$71,$01,$7C,$01
50FC:   db  $00,$00,$A2,$01,$A3,$01,$A7,$01
; Block $5A  map references = 1
5104:   db  $3B,$84,$3A,$84,$83,$21,$00,$00
510C:   db  $78,$01,$78,$21,$62,$01,$9C,$01
5114:   db  $62,$01,$A6,$01,$62,$01,$66,$01
511C:   db  $62,$01,$62,$01,$62,$01,$6E,$01
; Block $5B  map references = 1
5124:   db  $6C,$21,$61,$21,$60,$21,$00,$00
512C:   db  $74,$21,$69,$21,$68,$21,$00,$00
5134:   db  $7C,$21,$71,$21,$70,$21,$00,$00
513C:   db  $A7,$21,$A3,$21,$A2,$21,$00,$00
; Block $5C  map references = 1
5144:   db  $37,$84,$3B,$84,$3A,$84,$03,$48
514C:   db  $3B,$84,$01,$48,$02,$48,$0B,$48
5154:   db  $00,$48,$09,$48,$98,$88,$99,$88
515C:   db  $08,$48,$98,$88,$99,$88,$98,$88
; Block $5D  map references = 1
5164:   db  $04,$48,$05,$48,$06,$48,$42,$4B
516C:   db  $0C,$48,$98,$88,$99,$88,$4A,$4B
5174:   db  $98,$88,$99,$88,$98,$88,$99,$88
517C:   db  $99,$88,$98,$88,$99,$88,$98,$88
; Block $5E  map references = 1
5184:   db  $10,$48,$99,$88,$98,$88,$99,$88
518C:   db  $18,$48,$19,$48,$99,$88,$98,$88
5194:   db  $3A,$84,$39,$84,$1A,$48,$99,$88
519C:   db  $39,$84,$38,$84,$1B,$48,$1C,$48
; Block $5F  map references = 1
51A4:   db  $98,$88,$99,$88,$98,$88,$99,$88
51AC:   db  $99,$88,$98,$88,$99,$88,$99,$88
51B4:   db  $98,$88,$99,$88,$98,$88,$99,$88
51BC:   db  $1D,$48,$1E,$48,$1F,$48,$99,$88
; Block $60  map references = 2
51C4:   db  $76,$C6,$75,$C6,$4F,$C6,$4D,$C6
51CC:   db  $7E,$CA,$7D,$EA,$57,$C6,$55,$C6
51D4:   db  $7F,$CE,$77,$EE,$5F,$C6,$5D,$C6
51DC:   db  $6F,$CE,$67,$EE,$68,$C6,$58,$C6
; Block $61  map references = 2
51E4:   db  $4D,$C6,$4E,$C6,$4F,$C6,$75,$C6
51EC:   db  $55,$C6,$56,$C6,$57,$C6,$7D,$CA
51F4:   db  $5D,$C6,$5E,$C6,$5F,$C6,$77,$CE
51FC:   db  $58,$C6,$59,$C6,$5A,$C6,$67,$CE
; Block $62  map references = 2
5204:   db  $4F,$C6,$75,$C6,$76,$C6,$75,$C6
520C:   db  $57,$C6,$7D,$CA,$7E,$CA,$7D,$EA
5214:   db  $5F,$C6,$77,$CE,$7F,$CE,$77,$EE
521C:   db  $5A,$C6,$67,$CE,$6F,$CE,$67,$EE
; Block $63  map references = 12
5224:   db  $4D,$C6,$4E,$C6,$4F,$C6,$4D,$C6
522C:   db  $55,$C6,$56,$C6,$57,$C6,$55,$C6
5234:   db  $5D,$C6,$5E,$C6,$5F,$C6,$5D,$C6
523C:   db  $58,$C6,$59,$C6,$5A,$C6,$58,$C6
; Block $64  map references = 1
5244:   db  $5C,$8B,$5E,$8B,$5D,$8B,$5F,$8B
524C:   db  $5E,$8B,$5D,$8B,$5E,$8B,$5D,$8B
5254:   db  $5D,$8B,$5C,$8B,$5D,$8B,$5E,$8B
525C:   db  $5C,$8B,$DD,$0C,$DE,$0C,$DF,$0C
; Block $65  map references = 1
5264:   db  $5E,$8B,$5D,$8B,$5D,$8B,$5D,$8B
526C:   db  $5E,$8B,$5D,$8B,$5C,$8B,$5D,$8B
5274:   db  $5F,$8B,$5E,$8B,$5D,$8B,$5E,$8B
527C:   db  $DF,$2C,$DE,$2C,$DD,$2C,$DF,$0C
; Block $66  map references = 3
5284:   db  $00,$00,$42,$86,$41,$86,$42,$86
528C:   db  $00,$00,$38,$4E,$39,$4E,$23,$4E
5294:   db  $00,$00,$3A,$4E,$3B,$4E,$2B,$4E
529C:   db  $00,$00,$3C,$4E,$3D,$4E,$33,$4E
; Block $67  map references = 3
52A4:   db  $42,$86,$43,$86,$41,$86,$42,$86
52AC:   db  $24,$4E,$11,$4E,$12,$4E,$25,$4E
52B4:   db  $2C,$4E,$15,$4E,$16,$4E,$2D,$4E
52BC:   db  $34,$4E,$0D,$4E,$0E,$4E,$35,$4E
; Block $68  map references = 1
52C4:   db  $40,$86,$41,$86,$42,$86,$00,$00
52CC:   db  $20,$4E,$21,$4E,$22,$4E,$00,$00
52D4:   db  $28,$4E,$29,$4E,$2A,$4E,$00,$00
52DC:   db  $30,$4E,$31,$4E,$32,$4E,$00,$00
; Block $69  map references = 1
52E4:   db  $40,$86,$41,$86,$42,$86,$43,$86
52EC:   db  $0A,$4E,$11,$4E,$12,$4E,$26,$4E
52F4:   db  $14,$4E,$15,$4E,$16,$4E,$2E,$4E
52FC:   db  $07,$4E,$0D,$4E,$0E,$4E,$36,$4E
; Block $6A  map references = 1
5304:   db  $42,$86,$42,$86,$41,$86,$40,$86
530C:   db  $27,$4E,$11,$4E,$12,$4E,$13,$4E
5314:   db  $2F,$4E,$15,$4E,$16,$4E,$17,$4E
531C:   db  $37,$4E,$0D,$4E,$0E,$4E,$0F,$4E
; Block $6B  map references = 1
5324:   db  $3B,$84,$3A,$84,$39,$84,$3A,$84
532C:   db  $8D,$EA,$39,$84,$38,$84,$39,$84
5334:   db  $95,$EA,$37,$84,$3B,$84,$3A,$84
533C:   db  $9D,$EA,$3B,$84,$3A,$84,$39,$84
; Block $6C  map references = 1
5344:   db  $A3,$EA,$7C,$EA,$3B,$84,$3A,$84
534C:   db  $AB,$EA,$7A,$EA,$3A,$84,$39,$84
5354:   db  $B3,$EA,$7B,$EA,$39,$84,$3A,$84
535C:   db  $BB,$EA,$39,$84,$38,$84,$39,$84
; Block $6D  map references = 1
5364:   db  $37,$84,$3B,$84,$3A,$84,$3B,$84
536C:   db  $78,$01,$79,$01,$83,$01,$3A,$84
5374:   db  $62,$01,$63,$01,$64,$01,$65,$01
537C:   db  $6A,$01,$6B,$01,$6C,$01,$6D,$01
; Block $6E  map references = 2
5384:   db  $41,$86,$40,$86,$41,$86,$42,$86
538C:   db  $40,$86,$41,$86,$40,$86,$41,$86
5394:   db  $42,$86,$42,$86,$41,$86,$42,$86
539C:   db  $25,$6E,$12,$6E,$11,$6E,$24,$6E
; Block $6F  map references = 2
53A4:   db  $41,$86,$42,$86,$42,$86,$43,$86
53AC:   db  $41,$86,$42,$86,$43,$86,$44,$86
53B4:   db  $42,$86,$43,$86,$44,$86,$44,$86
53BC:   db  $23,$6E,$39,$6E,$38,$6E,$00,$00
; Block $70  map references = 3
53C4:   db  $00,$00,$43,$86,$42,$86,$40,$86
53CC:   db  $00,$00,$42,$86,$42,$86,$41,$86
53D4:   db  $00,$00,$41,$86,$41,$86,$42,$86
53DC:   db  $00,$00,$22,$6E,$21,$6E,$20,$6E
; Block $71  map references = 1
53E4:   db  $43,$86,$42,$86,$41,$86,$00,$00
53EC:   db  $42,$86,$42,$86,$41,$86,$00,$00
53F4:   db  $40,$86,$41,$86,$42,$86,$00,$00
53FC:   db  $20,$4E,$21,$4E,$22,$4E,$00,$00
; Block $72  map references = 1
5404:   db  $40,$86,$41,$86,$42,$86,$41,$86
540C:   db  $41,$86,$42,$86,$20,$4E,$21,$4E
5414:   db  $42,$86,$43,$86,$28,$4E,$29,$4E
541C:   db  $41,$86,$42,$86,$30,$4E,$31,$4E
; Block $73  map references = 1
5424:   db  $7F,$8A,$47,$8A,$45,$8A,$00,$00
542C:   db  $3B,$84,$3A,$84,$46,$8A,$00,$00
5434:   db  $3A,$84,$39,$84,$3B,$84,$00,$00
543C:   db  $39,$8A,$A6,$EA,$94,$EA,$00,$00
; Block $74  map references = 1
5444:   db  $3A,$84,$39,$84,$38,$84,$B6,$EA
544C:   db  $3B,$84,$3A,$84,$39,$84,$BE,$EA
5454:   db  $3A,$84,$39,$84,$38,$84,$A7,$EA
545C:   db  $3B,$84,$3A,$84,$39,$84,$38,$84
; Block $75  map references = 1
5464:   db  $AE,$EA,$81,$EA,$80,$EA,$00,$00
546C:   db  $8A,$EA,$89,$EA,$88,$EA,$00,$00
5474:   db  $92,$EA,$91,$EA,$90,$EA,$00,$00
547C:   db  $AF,$EA,$B7,$EA,$BF,$EA,$00,$00
; Block $76  map references = 2
5484:   db  $75,$C6,$76,$C6,$75,$C6,$4F,$C6
548C:   db  $7D,$CA,$7E,$CA,$7D,$EA,$57,$C6
5494:   db  $77,$CE,$7F,$CE,$77,$EE,$5F,$C6
549C:   db  $67,$CE,$6F,$CE,$67,$EE,$68,$C6
; Block $77  map references = 1
54A4:   db  $72,$01,$73,$01,$74,$01,$75,$01
54AC:   db  $7A,$01,$7B,$01,$7C,$01,$7D,$01
54B4:   db  $A2,$01,$A3,$01,$A4,$01,$A5,$01
54BC:   db  $3A,$84,$39,$84,$3A,$84,$3B,$84
; Block $78  map references = 2
54C4:   db  $2D,$6E,$16,$6E,$15,$6E,$2C,$6E
54CC:   db  $35,$6E,$0E,$6E,$0D,$6E,$34,$6E
54D4:   db  $40,$86,$41,$86,$42,$86,$43,$86
54DC:   db  $41,$86,$42,$86,$43,$86,$42,$86
; Block $79  map references = 2
54E4:   db  $2B,$6E,$3B,$6E,$3A,$6E,$00,$00
54EC:   db  $33,$6E,$3D,$6E,$3C,$6E,$00,$00
54F4:   db  $42,$86,$44,$86,$42,$86,$00,$00
54FC:   db  $41,$86,$42,$86,$41,$86,$00,$00
; Block $7A  map references = 3
5504:   db  $00,$00,$2A,$6E,$29,$6E,$28,$6E
550C:   db  $00,$00,$32,$6E,$31,$6E,$30,$6E
5514:   db  $00,$00,$44,$86,$43,$86,$42,$86
551C:   db  $00,$00,$42,$86,$40,$86,$41,$86
; Block $7B  map references = 1
5524:   db  $28,$4E,$29,$4E,$2A,$4E,$00,$00
552C:   db  $30,$4E,$31,$4E,$32,$4E,$00,$00
5534:   db  $41,$86,$42,$86,$43,$86,$44,$86
553C:   db  $41,$86,$42,$86,$41,$86,$43,$86
; Block $7C  map references = 1
5544:   db  $42,$86,$42,$86,$43,$86,$41,$86
554C:   db  $22,$4E,$13,$4E,$42,$86,$40,$86
5554:   db  $2A,$4E,$17,$4E,$42,$86,$41,$86
555C:   db  $32,$4E,$0F,$4E,$41,$86,$42,$86
; Block $7D  map references = 1
5564:   db  $00,$00,$40,$86,$41,$86,$42,$86
556C:   db  $00,$00,$38,$4E,$39,$4E,$23,$4E
5574:   db  $00,$00,$3A,$4E,$3B,$4E,$2B,$4E
557C:   db  $00,$00,$3C,$4E,$3D,$4E,$33,$4E
; Block $7E  map references = 1
5584:   db  $41,$86,$40,$86,$41,$86,$42,$86
558C:   db  $24,$4E,$11,$4E,$12,$4E,$26,$4E
5594:   db  $2C,$4E,$15,$4E,$16,$4E,$2E,$4E
559C:   db  $34,$4E,$0D,$4E,$0E,$4E,$36,$4E
; Block $7F  map references = 1
55A4:   db  $41,$86,$40,$86,$41,$86,$42,$86
55AC:   db  $27,$4E,$11,$4E,$12,$4E,$13,$4E
55B4:   db  $2F,$4E,$15,$4E,$16,$4E,$17,$4E
55BC:   db  $37,$4E,$0D,$4E,$0E,$4E,$0F,$4E
; Block $80  map references = 1
55C4:   db  $40,$86,$41,$86,$42,$86,$42,$86
55CC:   db  $43,$86,$42,$86,$0A,$4E,$11,$4E
55D4:   db  $44,$86,$43,$86,$14,$4E,$15,$4E
55DC:   db  $42,$86,$41,$86,$07,$4E,$0D,$4E
; Block $81  map references = 1
55E4:   db  $43,$86,$42,$86,$42,$86,$41,$86
55EC:   db  $12,$4E,$13,$4E,$41,$86,$40,$86
55F4:   db  $16,$4E,$17,$4E,$42,$86,$41,$86
55FC:   db  $0E,$4E,$0F,$4E,$40,$86,$40,$86
; Block $82  map references = 2
5604:   db  $5D,$8B,$5E,$8B,$5F,$8B,$5E,$8B
560C:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5F,$8B
5614:   db  $5F,$8B,$5E,$8B,$5F,$8B,$5E,$8B
561C:   db  $21,$EB,$29,$EB,$29,$EB,$29,$EB
; Block $83  map references = 2
5624:   db  $5F,$8B,$5E,$8B,$5D,$8B,$5C,$8B
562C:   db  $5E,$8B,$5F,$8B,$5E,$8B,$5D,$8B
5634:   db  $5D,$8B,$5C,$8B,$5D,$8B,$5E,$8B
563C:   db  $5C,$8B,$5E,$8B,$21,$EB,$21,$EB
; Block $84  map references = 2
5644:   db  $5D,$8B,$5E,$8B,$5F,$8B,$5E,$8B
564C:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5F,$8B
5654:   db  $5D,$8B,$5E,$8B,$5F,$8B,$5E,$8B
565C:   db  $21,$CB,$21,$CB,$5E,$8B,$5F,$8B
; Block $85  map references = 2
5664:   db  $5F,$8B,$5E,$8B,$5D,$8B,$5C,$8B
566C:   db  $5E,$8B,$5F,$8B,$5E,$8B,$5D,$8B
5674:   db  $5D,$8B,$5C,$8B,$5D,$8B,$5C,$8B
567C:   db  $29,$CB,$29,$CB,$29,$CB,$21,$CB
; Block $86  map references = 2
5684:   db  $38,$84,$3B,$84,$3A,$84,$39,$84
568C:   db  $39,$84,$3B,$84,$3A,$84,$39,$84
5694:   db  $38,$84,$3B,$84,$3A,$84,$39,$84
569C:   db  $01,$E6,$09,$E6,$09,$E6,$09,$E6
; Block $87  map references = 2
56A4:   db  $37,$84,$3B,$84,$3A,$84,$39,$84
56AC:   db  $3B,$84,$3A,$84,$39,$84,$38,$84
56B4:   db  $37,$84,$3B,$84,$3A,$84,$39,$84
56BC:   db  $0A,$C6,$02,$E6,$01,$E6,$01,$E6
; Block $88  map references = 2
56C4:   db  $3A,$84,$3B,$84,$37,$84,$3B,$84
56CC:   db  $39,$84,$3A,$84,$3B,$84,$37,$84
56D4:   db  $3A,$84,$3B,$84,$37,$84,$3B,$84
56DC:   db  $01,$C6,$01,$C6,$02,$C6,$0A,$C6
; Block $89  map references = 2
56E4:   db  $37,$84,$3B,$84,$3A,$84,$39,$84
56EC:   db  $3B,$84,$3A,$84,$39,$84,$38,$84
56F4:   db  $3A,$84,$39,$84,$38,$84,$39,$84
56FC:   db  $09,$C6,$09,$C6,$09,$C6,$01,$C6
; Block $8A  map references = 2
5704:   db  $40,$86,$41,$86,$42,$86,$43,$86
570C:   db  $41,$86,$42,$86,$43,$86,$44,$86
5714:   db  $42,$86,$43,$86,$43,$86,$43,$86
571C:   db  $17,$E6,$16,$E6,$01,$E6,$01,$E6
; Block $8B  map references = 3
5724:   db  $00,$00,$3A,$84,$39,$84,$38,$84
572C:   db  $00,$00,$39,$84,$3A,$84,$39,$84
5734:   db  $00,$00,$37,$84,$3B,$84,$3A,$84
573C:   db  $00,$00,$94,$CA,$A6,$CA,$3B,$84
; Block $8C  map references = 3
5744:   db  $00,$00,$80,$CA,$81,$CA,$AE,$CA
574C:   db  $00,$00,$88,$CA,$89,$CA,$8A,$CA
5754:   db  $00,$00,$90,$CA,$91,$CA,$92,$CA
575C:   db  $00,$00,$BF,$CA,$B7,$CA,$AF,$CA
; Block $8D  map references = 3
5764:   db  $B6,$CA,$38,$84,$39,$84,$3A,$84
576C:   db  $BE,$CA,$39,$84,$3A,$84,$3B,$84
5774:   db  $A7,$CA,$3A,$84,$3B,$84,$37,$84
577C:   db  $3A,$84,$3B,$84,$3A,$84,$3B,$84
; Block $8E  map references = 2
5784:   db  $44,$86,$43,$86,$42,$86,$41,$86
578C:   db  $43,$86,$42,$86,$41,$86,$40,$86
5794:   db  $44,$86,$43,$86,$42,$86,$41,$86
579C:   db  $01,$C6,$01,$C6,$16,$C6,$17,$C6
; Block $8F  map references = 2
57A4:   db  $00,$00,$3B,$84,$3A,$84,$39,$84
57AC:   db  $00,$00,$A6,$4A,$A7,$4A,$BD,$4A
57B4:   db  $00,$00,$AE,$4A,$AF,$4A,$B0,$4A
57BC:   db  $00,$00,$B6,$4A,$B7,$4A,$B8,$4A
; Block $90  map references = 2
57C4:   db  $38,$84,$39,$84,$3A,$84,$3B,$84
57CC:   db  $BE,$4A,$BF,$4A,$A4,$4A,$A5,$4A
57D4:   db  $8F,$4A,$8F,$4A,$8F,$4A,$8F,$4A
57DC:   db  $B9,$4A,$BA,$4A,$BB,$4A,$BC,$4A
; Block $91  map references = 2
57E4:   db  $3B,$A4,$3A,$A4,$39,$A4,$38,$A4
57EC:   db  $A5,$6A,$A4,$6A,$BF,$6A,$BE,$6A
57F4:   db  $8F,$6A,$8F,$6A,$8F,$6A,$8F,$6A
57FC:   db  $BC,$6A,$BB,$6A,$BA,$6A,$B9,$6A
; Block $92  map references = 2
5804:   db  $39,$A4,$3A,$A4,$3B,$A4,$00,$00
580C:   db  $BD,$6A,$A7,$6A,$A6,$6A,$00,$00
5814:   db  $B0,$6A,$AF,$6A,$AE,$6A,$00,$00
581C:   db  $B8,$6A,$B7,$6A,$B6,$6A,$00,$00
; Block $93  map references = 2
5824:   db  $40,$86,$41,$86,$42,$86,$43,$86
582C:   db  $41,$86,$42,$86,$43,$86,$44,$86
5834:   db  $42,$86,$43,$86,$43,$86,$43,$86
583C:   db  $09,$C6,$09,$C6,$09,$C6,$01,$C6
; Block $94  map references = 0
5844:   db  $45,$87,$45,$87,$37,$84,$3B,$84
584C:   db  $45,$87,$45,$87,$3B,$84,$3A,$84
5854:   db  $45,$87,$45,$87,$3A,$84,$37,$84
585C:   db  $45,$87,$45,$87,$39,$84,$3A,$84
; Block $95  map references = 66
5864:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5F,$8B
586C:   db  $5E,$8B,$5D,$8B,$5F,$8B,$5F,$8B
5874:   db  $5D,$8B,$5E,$8B,$5D,$8B,$5E,$8B
587C:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5F,$8B
; Block $96  map references = 15
5884:   db  $37,$84,$3B,$84,$3A,$84,$39,$84
588C:   db  $3B,$84,$3A,$84,$39,$84,$38,$84
5894:   db  $C4,$0D,$C5,$0D,$C6,$0D,$C7,$0D
589C:   db  $3A,$84,$39,$84,$3B,$84,$37,$84
; Block $97  map references = 5
58A4:   db  $37,$84,$3B,$84,$3A,$84,$39,$84
58AC:   db  $3B,$84,$3A,$84,$39,$84,$39,$84
58B4:   db  $C4,$0D,$C5,$0D,$C5,$0D,$C6,$0D
58BC:   db  $3B,$84,$3A,$84,$39,$84,$3A,$84
; Block $98  map references = 7
58C4:   db  $3B,$84,$3A,$84,$39,$84,$39,$84
58CC:   db  $3A,$84,$39,$84,$38,$84,$39,$84
58D4:   db  $C6,$0D,$C7,$0D,$3A,$84,$39,$84
58DC:   db  $39,$84,$38,$84,$39,$84,$3A,$84
; Block $99  map references = 4
58E4:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5F,$8B
58EC:   db  $5E,$8B,$5D,$8B,$C8,$0F,$5E,$8B
58F4:   db  $5D,$8B,$D0,$0F,$D1,$0F,$C9,$0F
58FC:   db  $5E,$8B,$D8,$0F,$D9,$0F,$5D,$8B
; Block $9A  map references = 3
5904:   db  $5F,$8B,$5E,$8B,$5D,$8B,$3C,$8B
590C:   db  $5D,$8B,$C8,$2F,$5C,$8B,$5D,$8B
5914:   db  $C9,$2F,$D1,$2F,$D0,$2F,$5E,$8B
591C:   db  $5F,$8B,$D9,$2F,$D8,$2F,$5D,$8B
; Block $9B  map references = 1
5924:   db  $00,$00,$80,$CF,$81,$CF,$82,$CF
592C:   db  $00,$00,$88,$CF,$89,$CF,$8A,$CF
5934:   db  $00,$00,$90,$CF,$91,$CF,$92,$CF
593C:   db  $00,$00,$98,$CF,$99,$CF,$9A,$CF
; Block $9C  map references = 1
5944:   db  $83,$CF,$5E,$8B,$5D,$8B,$5C,$8B
594C:   db  $8B,$CF,$5F,$8B,$5E,$8B,$5D,$8B
5954:   db  $93,$CF,$5E,$8B,$5D,$8B,$5E,$8B
595C:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5F,$8B
; Block $9D  map references = 1
5964:   db  $00,$00,$5E,$8B,$5D,$8B,$5C,$8B
596C:   db  $00,$00,$5F,$8B,$5E,$8B,$5D,$8B
5974:   db  $00,$00,$5E,$8B,$5D,$8B,$5E,$8B
597C:   db  $00,$00,$9B,$CF,$9C,$CF,$5F,$8B
; Block $9E  map references = 2
5984:   db  $00,$E6,$08,$E6,$08,$E6,$08,$E6
598C:   db  $07,$E6,$06,$E6,$06,$E6,$06,$E6
5994:   db  $04,$E6,$03,$E6,$03,$E6,$03,$E6
599C:   db  $0C,$E6,$0B,$E6,$0B,$E6,$0B,$E6
; Block $9F  map references = 68
59A4:   db  $5E,$8B,$5D,$8B,$5D,$8B,$5E,$8B
59AC:   db  $5D,$8B,$5D,$8B,$5E,$8B,$5D,$8B
59B4:   db  $5D,$8B,$5C,$8B,$5D,$8B,$5E,$8B
59BC:   db  $5E,$8B,$5D,$8B,$5C,$8B,$5D,$8B
; Block $A0  map references = 2
59C4:   db  $97,$4A,$80,$4A,$81,$4A,$82,$4A
59CC:   db  $97,$4A,$88,$4A,$89,$4A,$8A,$4A
59D4:   db  $97,$4A,$90,$4A,$91,$4A,$92,$4A
59DC:   db  $9F,$4A,$98,$4A,$99,$4A,$9A,$4A
; Block $A1  map references = 2
59E4:   db  $83,$4A,$84,$4A,$85,$4A,$86,$4A
59EC:   db  $8B,$4A,$8C,$4A,$8D,$4A,$8E,$4A
59F4:   db  $93,$4A,$94,$4A,$95,$4A,$96,$4A
59FC:   db  $9B,$4A,$9C,$4A,$9D,$4A,$9E,$4A
; Block $A2  map references = 2
5A04:   db  $3B,$84,$A0,$4A,$A1,$4A,$A2,$4A
5A0C:   db  $3A,$84,$A8,$4A,$A9,$4A,$AA,$4A
5A14:   db  $39,$84,$38,$84,$B1,$4A,$B2,$4A
5A1C:   db  $3A,$84,$39,$84,$3A,$84,$3B,$94
; Block $A3  map references = 2
5A24:   db  $A1,$4A,$A2,$4A,$A1,$4A,$A3,$4A
5A2C:   db  $AB,$4A,$A9,$4A,$AC,$4A,$AD,$4A
5A34:   db  $B3,$4A,$B2,$4A,$B4,$4A,$B5,$4A
5A3C:   db  $37,$84,$3B,$84,$3A,$84,$39,$94
; Block $A4  map references = 2
5A44:   db  $86,$6A,$85,$6A,$84,$6A,$83,$6A
5A4C:   db  $8E,$6A,$8D,$6A,$8C,$6A,$8B,$6A
5A54:   db  $96,$6A,$95,$6A,$94,$6A,$93,$6A
5A5C:   db  $9E,$6A,$9D,$6A,$9C,$6A,$9B,$6A
; Block $A5  map references = 2
5A64:   db  $82,$6A,$81,$6A,$80,$6A,$97,$6A
5A6C:   db  $8A,$6A,$89,$6A,$88,$6A,$97,$6A
5A74:   db  $92,$6A,$91,$6A,$90,$6A,$97,$6A
5A7C:   db  $9A,$6A,$99,$6A,$98,$6A,$9F,$6A
; Block $A6  map references = 2
5A84:   db  $A3,$6A,$A1,$6A,$A2,$6A,$A1,$6A
5A8C:   db  $AD,$6A,$AC,$6A,$A9,$6A,$AB,$6A
5A94:   db  $B5,$6A,$B4,$6A,$B2,$6A,$B3,$6A
5A9C:   db  $3A,$84,$3B,$84,$3A,$84,$39,$84
; Block $A7  map references = 2
5AA4:   db  $A2,$6A,$A1,$6A,$A0,$6A,$37,$84
5AAC:   db  $AA,$6A,$A9,$6A,$A8,$6A,$3B,$84
5AB4:   db  $B2,$6A,$B1,$6A,$3B,$84,$3A,$84
5ABC:   db  $38,$84,$39,$84,$3A,$84,$3B,$84
; Block $A8  map references = 2
5AC4:   db  $17,$E6,$16,$E6,$00,$E6,$00,$E6
5ACC:   db  $17,$E6,$16,$E6,$07,$E6,$07,$E6
5AD4:   db  $17,$E6,$16,$E6,$05,$E6,$04,$E6
5ADC:   db  $1F,$E6,$1E,$E6,$0D,$E6,$0C,$E6
; Block $A9  map references = 2
5AE4:   db  $00,$C6,$00,$C6,$16,$C6,$17,$C6
5AEC:   db  $07,$C6,$07,$C6,$16,$C6,$17,$C6
5AF4:   db  $04,$C6,$05,$C6,$16,$C6,$17,$C6
5AFC:   db  $0C,$C6,$0D,$C6,$1E,$C6,$1F,$C6
; Block $AA  map references = 2
5B04:   db  $08,$C6,$08,$C6,$08,$C6,$00,$C6
5B0C:   db  $06,$C6,$06,$C6,$06,$C6,$07,$C6
5B14:   db  $03,$C6,$03,$C6,$03,$C6,$04,$C6
5B1C:   db  $0B,$C6,$0B,$C6,$0B,$C6,$0C,$C6
; Block $AB  map references = 2
5B24:   db  $40,$86,$42,$86,$43,$86,$42,$86
5B2C:   db  $43,$86,$41,$86,$40,$86,$41,$86
5B34:   db  $42,$86,$40,$86,$40,$C6,$41,$C6
5B3C:   db  $43,$86,$41,$86,$42,$86,$43,$86
; Block $AC  map references = 4
5B44:   db  $44,$86,$43,$86,$42,$86,$41,$86
5B4C:   db  $43,$86,$42,$86,$41,$86,$40,$86
5B54:   db  $41,$E6,$40,$E6,$43,$86,$42,$86
5B5C:   db  $42,$86,$41,$86,$40,$86,$41,$86
; Block $AD  map references = 2
5B64:   db  $40,$86,$41,$86,$42,$86,$43,$86
5B6C:   db  $41,$86,$42,$86,$43,$86,$44,$86
5B74:   db  $40,$C6,$41,$C6,$42,$C6,$42,$E6
5B7C:   db  $42,$86,$43,$86,$44,$86,$43,$86
; Block $AE  map references = 4
5B84:   db  $44,$86,$43,$86,$42,$86,$41,$86
5B8C:   db  $3D,$EE,$3C,$EE,$41,$86,$40,$86
5B94:   db  $19,$EE,$18,$EE,$44,$86,$42,$86
5B9C:   db  $1D,$EE,$1C,$EE,$44,$86,$43,$86
; Block $AF  map references = 5
5BA4:   db  $40,$86,$41,$86,$42,$86,$43,$86
5BAC:   db  $41,$86,$42,$86,$3F,$EE,$3E,$EE
5BB4:   db  $42,$86,$43,$86,$1B,$EE,$1A,$EE
5BBC:   db  $41,$86,$42,$86,$3B,$EE,$3A,$EE
; Block $B0  map references = 3
5BC4:   db  $44,$86,$44,$86,$43,$86,$42,$86
5BCC:   db  $3C,$CE,$3D,$CE,$3E,$CE,$3F,$CE
5BD4:   db  $18,$CE,$19,$CE,$1A,$CE,$1B,$CE
5BDC:   db  $1C,$CE,$1D,$CE,$3A,$CE,$3B,$CE
; Block $B1  map references = 3
5BE4:   db  $44,$86,$43,$86,$42,$86,$41,$86
5BEC:   db  $36,$CE,$37,$CE,$41,$86,$40,$86
5BF4:   db  $32,$CE,$33,$CE,$42,$86,$42,$86
5BFC:   db  $3A,$CE,$3B,$CE,$43,$86,$44,$86
; Block $B2  map references = 3
5C04:   db  $40,$86,$41,$86,$42,$86,$43,$86
5C0C:   db  $41,$86,$42,$86,$34,$CE,$35,$CE
5C14:   db  $42,$86,$43,$86,$30,$CE,$31,$CE
5C1C:   db  $43,$86,$44,$86,$38,$CE,$39,$CE
; Block $B3  map references = 6
5C24:   db  $40,$86,$41,$86,$42,$86,$43,$86
5C2C:   db  $37,$EE,$36,$EE,$35,$EE,$34,$EE
5C34:   db  $33,$EE,$32,$EE,$31,$EE,$30,$EE
5C3C:   db  $3B,$EE,$3A,$EE,$39,$EE,$38,$EE
; Block $B4  map references = 9
5C44:   db  $5E,$8B,$5D,$8B,$5C,$8B,$5D,$8B
5C4C:   db  $11,$EB,$10,$EB,$5D,$8B,$5E,$8B
5C54:   db  $5E,$8B,$5D,$8B,$5C,$8B,$5E,$8B
5C5C:   db  $5D,$8B,$5E,$8B,$5F,$8B,$5E,$8B
; Block $B5  map references = 1
5C64:   db  $00,$00,$C2,$8A,$C3,$8A,$C4,$8A
5C6C:   db  $00,$00,$CA,$8A,$CB,$8A,$CC,$8A
5C74:   db  $00,$00,$D2,$8F,$D3,$8F,$D4,$8F
5C7C:   db  $00,$00,$5C,$8B,$5D,$8B,$5E,$8B
; Block $B6  map references = 2
5C84:   db  $C5,$8A,$C6,$8F,$5D,$8B,$5E,$8B
5C8C:   db  $CD,$8A,$CE,$8F,$5E,$8B,$5F,$8B
5C94:   db  $D5,$8F,$D6,$8F,$5F,$8B,$5E,$8B
5C9C:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5F,$8B
; Block $B7  map references = 2
5CA4:   db  $5D,$8B,$5C,$8B,$C6,$AF,$C5,$AA
5CAC:   db  $5C,$8B,$5D,$8B,$CE,$AF,$CD,$AA
5CB4:   db  $5D,$8B,$5E,$8B,$D6,$AF,$D5,$AF
5CBC:   db  $5E,$8B,$5F,$8B,$5E,$8B,$5D,$8B
; Block $B8  map references = 1
5CC4:   db  $C4,$AA,$C3,$AA,$C2,$AA,$00,$00
5CCC:   db  $CC,$AA,$CB,$AA,$CA,$AA,$00,$00
5CD4:   db  $D4,$AF,$D3,$AF,$D2,$AF,$00,$00
5CDC:   db  $5C,$8B,$5D,$8B,$5E,$8B,$00,$00
; Block $B9  map references = 2
5CE4:   db  $00,$00,$C2,$8A,$C3,$8A,$C4,$8A
5CEC:   db  $00,$00,$CA,$8A,$CB,$8A,$CC,$8A
5CF4:   db  $00,$00,$68,$8A,$69,$8A,$6A,$8A
5CFC:   db  $00,$00,$40,$86,$41,$86,$42,$86
; Block $BA  map references = 2
5D04:   db  $C5,$8A,$60,$8A,$40,$86,$41,$86
5D0C:   db  $CD,$8A,$61,$8A,$41,$86,$42,$86
5D14:   db  $6B,$8A,$62,$8A,$43,$86,$41,$86
5D1C:   db  $40,$86,$41,$86,$42,$86,$43,$86
; Block $BB  map references = 2
5D24:   db  $40,$86,$41,$86,$60,$AA,$C5,$AA
5D2C:   db  $41,$86,$42,$86,$61,$AA,$CD,$AA
5D34:   db  $43,$86,$44,$86,$62,$AA,$6B,$AA
5D3C:   db  $41,$86,$42,$86,$43,$86,$44,$86
; Block $BC  map references = 2
5D44:   db  $C4,$AA,$C3,$AA,$C2,$AA,$00,$00
5D4C:   db  $CC,$AA,$CB,$AA,$CA,$AA,$00,$00
5D54:   db  $6A,$AA,$69,$AA,$68,$AA,$00,$00
5D5C:   db  $40,$86,$41,$86,$42,$86,$00,$00
; Block $BD  map references = 1
5D64:   db  $44,$86,$43,$86,$42,$86,$44,$86
5D6C:   db  $43,$86,$4E,$A6,$4D,$A6,$4C,$A6
5D74:   db  $42,$86,$56,$A6,$55,$A6,$54,$A6
5D7C:   db  $41,$86,$42,$86,$43,$86,$43,$86
; Block $BE  map references = 2
5D84:   db  $28,$CB,$28,$CB,$28,$CB,$20,$CB
5D8C:   db  $26,$CB,$26,$CB,$26,$CB,$27,$CB
5D94:   db  $23,$CB,$23,$CB,$23,$CB,$24,$CB
5D9C:   db  $2B,$CB,$2B,$CB,$2B,$CB,$2C,$CB
; Block $BF  map references = 2
5DA4:   db  $20,$CB,$20,$CB,$22,$CB,$2A,$CB
5DAC:   db  $27,$CB,$27,$CB,$22,$CB,$2A,$CB
5DB4:   db  $24,$CB,$25,$CB,$22,$CB,$2A,$CB
5DBC:   db  $2C,$CB,$2D,$CB,$2E,$CB,$2F,$CB
; Block $C0  map references = 2
5DC4:   db  $2A,$EB,$22,$EB,$20,$EB,$20,$EB
5DCC:   db  $2A,$EB,$22,$EB,$27,$EB,$27,$EB
5DD4:   db  $2A,$EB,$22,$EB,$25,$EB,$24,$EB
5DDC:   db  $2F,$EB,$2E,$EB,$2D,$EB,$2C,$EB
; Block $C1  map references = 2
5DE4:   db  $20,$EB,$28,$EB,$28,$EB,$28,$EB
5DEC:   db  $27,$EB,$26,$EB,$26,$EB,$26,$EB
5DF4:   db  $24,$EB,$23,$EB,$23,$EB,$23,$EB
5DFC:   db  $2C,$EB,$2B,$EB,$2B,$EB,$2B,$EB
; Block $C2  map references = 2
5E04:   db  $98,$88,$06,$68,$05,$68,$04,$68
5E0C:   db  $99,$88,$99,$88,$98,$88,$0C,$68
5E14:   db  $98,$88,$98,$88,$99,$88,$98,$88
5E1C:   db  $1D,$48,$99,$88,$98,$88,$99,$88
; Block $C3  map references = 2
5E24:   db  $03,$48,$3A,$84,$3B,$84,$37,$84
5E2C:   db  $0B,$68,$02,$68,$01,$68,$3B,$84
5E34:   db  $99,$88,$98,$88,$09,$68,$00,$68
5E3C:   db  $98,$88,$99,$88,$98,$88,$08,$68
; Block $C4  map references = 2
5E44:   db  $98,$88,$98,$88,$99,$88,$98,$88
5E4C:   db  $99,$88,$99,$88,$98,$88,$99,$88
5E54:   db  $98,$88,$98,$88,$99,$88,$98,$88
5E5C:   db  $1F,$48,$1F,$68,$1E,$48,$1D,$68
; Block $C5  map references = 2
5E64:   db  $99,$88,$98,$88,$99,$88,$10,$68
5E6C:   db  $98,$88,$99,$88,$19,$68,$18,$68
5E74:   db  $99,$88,$1A,$68,$3A,$84,$3B,$84
5E7C:   db  $1C,$68,$1B,$68,$39,$84,$3A,$84
; Block $C6  map references = 6
5E84:   db  $C4,$0D,$C5,$0D,$C6,$0D,$C5,$0D
5E8C:   db  $3A,$84,$39,$84,$38,$84,$39,$84
5E94:   db  $39,$84,$38,$84,$39,$84,$3A,$84
5E9C:   db  $3A,$84,$39,$84,$38,$84,$39,$84
; Block $C7  map references = 7
5EA4:   db  $C6,$0D,$C7,$0D,$37,$84,$3B,$84
5EAC:   db  $3B,$84,$37,$84,$3B,$84,$3A,$84
5EB4:   db  $39,$84,$3B,$84,$37,$84,$3B,$84
5EBC:   db  $38,$84,$3A,$84,$39,$84,$3A,$84
; Block $C8  map references = 3
5EC4:   db  $3B,$84,$39,$84,$C4,$0D,$C5,$0D
5ECC:   db  $37,$84,$3A,$84,$39,$84,$38,$84
5ED4:   db  $3A,$84,$39,$84,$38,$84,$39,$84
5EDC:   db  $3B,$84,$3A,$84,$39,$84,$38,$84
; Block $C9  map references = 2
5EE4:   db  $08,$C6,$08,$C6,$08,$C6,$00,$C6
5EEC:   db  $06,$C6,$06,$C6,$06,$C6,$07,$C6
5EF4:   db  $03,$C6,$03,$C6,$03,$C6,$04,$C6
5EFC:   db  $0B,$C6,$0B,$C6,$0B,$C6,$0C,$C6
; Block $CA  map references = 2
5F04:   db  $00,$C6,$00,$C6,$02,$C6,$0A,$C6
5F0C:   db  $07,$C6,$07,$C6,$02,$C6,$0A,$C6
5F14:   db  $04,$C6,$05,$C6,$02,$C6,$0A,$C6
5F1C:   db  $0C,$C6,$0D,$C6,$0E,$C6,$0F,$C6
; Block $CB  map references = 2
5F24:   db  $0A,$E6,$02,$E6,$00,$E6,$00,$E6
5F2C:   db  $0A,$E6,$02,$E6,$07,$E6,$07,$E6
5F34:   db  $0A,$E6,$02,$E6,$05,$E6,$04,$E6
5F3C:   db  $0F,$E6,$0E,$E6,$0D,$E6,$0C,$E6
; Block $CC  map references = 2
5F44:   db  $00,$E6,$08,$E6,$08,$E6,$08,$E6
5F4C:   db  $07,$E6,$06,$E6,$06,$E6,$06,$E6
5F54:   db  $04,$E6,$03,$E6,$03,$E6,$03,$E6
5F5C:   db  $0C,$E6,$0B,$E6,$0B,$E6,$0B,$E6
; Block $CD  map references = 2
5F64:   db  $44,$86,$43,$86,$42,$86,$41,$86
5F6C:   db  $43,$86,$42,$86,$41,$86,$40,$86
5F74:   db  $44,$86,$43,$86,$42,$86,$41,$86
5F7C:   db  $01,$E6,$09,$E6,$09,$E6,$09,$E6
; Block $CE  map references = 4
5F84:   db  $5E,$8B,$5D,$8B,$5D,$8B,$5E,$8B
5F8C:   db  $5D,$8B,$5C,$8B,$14,$CB,$5D,$8B
5F94:   db  $10,$CB,$11,$CB,$12,$CB,$13,$CB
5F9C:   db  $5E,$8B,$5D,$8B,$5C,$8B,$5D,$8B
; Block $CF  map references = 6
5FA4:   db  $5D,$8B,$5C,$8B,$5E,$8B,$5F,$8B
5FAC:   db  $5C,$8B,$5E,$8B,$5F,$8B,$5E,$8B
5FB4:   db  $12,$EB,$11,$EB,$10,$EB,$5D,$8B
5FBC:   db  $5D,$8B,$5E,$8B,$5D,$8B,$5E,$8B
; Block $D0  map references = 5
5FC4:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5D,$8B
5FCC:   db  $14,$CB,$5E,$8B,$5D,$8B,$5C,$8B
5FD4:   db  $12,$CB,$13,$CB,$13,$EB,$12,$EB
5FDC:   db  $5D,$8B,$5C,$8B,$5D,$8B,$5E,$8B
; Block $D1  map references = 6
5FE4:   db  $5F,$8B,$5E,$8B,$5D,$8B,$5C,$8B
5FEC:   db  $5E,$8B,$5D,$8B,$5C,$8B,$14,$CB
5FF4:   db  $5F,$8B,$10,$CB,$11,$CB,$12,$CB
5FFC:   db  $5D,$8B,$5C,$8B,$5D,$8B,$5E,$8B
; Block $D2  map references = 5
6004:   db  $14,$CB,$5E,$8B,$5D,$8B,$15,$DB
600C:   db  $12,$CB,$13,$CB,$13,$EB,$12,$EB
6014:   db  $5D,$8B,$5C,$8B,$5D,$8B,$5E,$8B
601C:   db  $5C,$8B,$5D,$8B,$5E,$8B,$5F,$8B
; Block $D3  map references = 6
6024:   db  $5E,$8B,$5D,$8B,$5C,$8B,$14,$CB
602C:   db  $5F,$8B,$10,$CB,$11,$CB,$12,$CB
6034:   db  $5E,$8B,$5D,$8B,$5C,$8B,$5D,$8B
603C:   db  $5D,$8B,$5C,$8B,$5D,$8B,$5E,$8B
; Block $D4  map references = 1
6044:   db  $00,$00,$C2,$CF,$45,$8A,$45,$8A
604C:   db  $00,$00,$CA,$CF,$45,$8A,$45,$8A
6054:   db  $00,$00,$D2,$CF,$45,$8A,$45,$8A
605C:   db  $00,$00,$DA,$CF,$45,$8A,$45,$8A

CHARACTER_LOOKUP:
; $6064 + ten-bit tile number -> collision shape. See $8BCF (Joe) and $907B (shots).
6064:   db  $01,$02,$00,$03,$06,$05,$06,$06,$06,$07,$09,$06,$06,$06,$06,$06   ; tiles $0000..$000F
6074:   db  $06,$38,$0B,$06,$19,$0C,$06,$06,$06,$0D,$00,$0E,$0F,$33,$2F,$30   ; tiles $0010..$001F
6084:   db  $00,$10,$06,$12,$00,$03,$13,$00,$14,$06,$06,$06,$15,$06,$06,$16   ; tiles $0020..$002F
6094:   db  $17,$06,$06,$06,$06,$06,$06,$18,$E0,$E3,$E3,$E3,$E2,$1B,$1C,$06   ; tiles $0030..$003F
60A4:   db  $00,$00,$1D,$1E,$1F,$00,$20,$21,$22,$23,$06,$06,$06,$00,$06,$06   ; tiles $0040..$004F
60B4:   db  $06,$06,$06,$06,$2A,$00,$06,$06,$06,$E4,$E4,$E5,$00,$00,$29,$25   ; tiles $0050..$005F
60C4:   db  $2C,$2D,$06,$06,$06,$2E,$06,$0A,$00,$00,$06,$06,$06,$31,$06,$32   ; tiles $0060..$006F
60D4:   db  $00,$00,$06,$06,$06,$34,$24,$35,$19,$36,$06,$06,$37,$1A,$00,$06   ; tiles $0070..$007F
60E4:   db  $00,$00,$00,$9E,$9F,$A0,$A1,$A2,$A3,$A4,$06,$A6,$A7,$06,$06,$06   ; tiles $0080..$008F
60F4:   db  $AF,$06,$06,$A8,$A9,$AA,$06,$AB,$AC,$06,$47,$AD,$06,$AE,$00,$00   ; tiles $0090..$009F
6104:   db  $00,$00,$B5,$B6,$00,$00,$00,$00,$B7,$00,$B8,$B9,$BA,$00,$00,$00   ; tiles $00A0..$00AF
6114:   db  $BB,$06,$06,$06,$06,$BC,$00,$00,$BD,$06,$06,$06,$06,$BE,$00,$00   ; tiles $00B0..$00BF
6124:   db  $00,$00,$00,$00,$3E,$04,$04,$3F,$40,$41,$06,$06,$0A,$06,$06,$0A   ; tiles $00C0..$00CF
6134:   db  $44,$B0,$06,$06,$0A,$06,$06,$00,$46,$00,$06,$06,$0A,$00,$00,$00   ; tiles $00D0..$00DF
6144:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $00E0..$00EF
6154:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $00F0..$00FF
6164:   db  $00,$00,$D7,$00,$00,$D7,$D7,$67,$00,$DC,$23,$DB,$E1,$06,$06,$68   ; tiles $0100..$010F
6174:   db  $00,$23,$23,$23,$06,$06,$06,$6A,$00,$DA,$DA,$00,$D9,$D9,$D9,$D8   ; tiles $0110..$011F
6184:   db  $6B,$23,$23,$23,$23,$23,$23,$23,$6C,$06,$06,$06,$06,$06,$06,$06   ; tiles $0120..$012F
6194:   db  $06,$06,$06,$06,$06,$06,$06,$06,$23,$23,$06,$06,$06,$06,$00,$00   ; tiles $0130..$013F
61A4:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $0140..$014F
61B4:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $0150..$015F
61C4:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $0160..$016F
61D4:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $0170..$017F
61E4:   db  $06,$06,$06,$06,$06,$06,$06,$00,$06,$06,$06,$06,$06,$06,$06,$06   ; tiles $0180..$018F
61F4:   db  $06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06,$06   ; tiles $0190..$019F
6204:   db  $06,$06,$06,$06,$00,$00,$23,$6D,$06,$06,$06,$06,$00,$00,$06,$06   ; tiles $01A0..$01AF
6214:   db  $06,$06,$06,$06,$00,$00,$06,$06,$06,$06,$06,$06,$00,$00,$06,$06   ; tiles $01B0..$01BF
6224:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $01C0..$01CF
6234:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $01D0..$01DF
6244:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $01E0..$01EF
6254:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $01F0..$01FF
6264:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $0200..$020F
6274:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $0210..$021F
6284:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $0220..$022F
6294:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $0230..$023F
62A4:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$4B,$4C,$4D,$4E,$4F,$50,$00   ; tiles $0240..$024F
62B4:   db  $51,$52,$06,$0A,$54,$55,$56,$00,$57,$58,$59,$5A,$00,$00,$00,$00   ; tiles $0250..$025F
62C4:   db  $06,$06,$93,$00,$00,$00,$00,$00,$93,$93,$93,$93,$00,$00,$00,$00   ; tiles $0260..$026F
62D4:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$D3,$D4,$00   ; tiles $0270..$027F
62E4:   db  $E7,$E8,$E9,$EA,$E1,$EB,$EC,$ED,$EE,$EF,$F0,$F1,$F2,$F3,$F4,$F5   ; tiles $0280..$028F
62F4:   db  $F6,$F7,$00,$F8,$00,$FA,$E1,$2E,$E1,$E1,$D0,$FB,$FC,$FD,$00,$00   ; tiles $0290..$029F
6304:   db  $E1,$2B,$00,$00,$00,$00,$00,$00,$E1,$2E,$00,$00,$00,$00,$00,$00   ; tiles $02A0..$02AF
6314:   db  $E1,$2E,$00,$00,$00,$00,$00,$00,$E1,$2E,$00,$00,$00,$00,$00,$00   ; tiles $02B0..$02BF
6324:   db  $00,$00,$06,$06,$06,$06,$06,$00,$00,$00,$06,$06,$06,$06,$06,$00   ; tiles $02C0..$02CF
6334:   db  $00,$00,$93,$93,$93,$93,$93,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $02D0..$02DF
6344:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $02E0..$02EF
6354:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $02F0..$02FF
6364:   db  $06,$06,$07,$06,$06,$06,$06,$06,$06,$06,$00,$06,$06,$06,$07,$00   ; tiles $0300..$030F
6374:   db  $CB,$22,$22,$22,$00,$00,$07,$00,$06,$06,$06,$2E,$5E,$5F,$07,$00   ; tiles $0310..$031F
6384:   db  $06,$06,$38,$06,$06,$06,$06,$06,$06,$06,$00,$06,$06,$06,$07,$00   ; tiles $0320..$032F
6394:   db  $06,$06,$06,$2E,$60,$61,$63,$64,$5E,$5F,$65,$00,$60,$61,$63,$64   ; tiles $0330..$033F
63A4:   db  $CB,$22,$22,$22,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $0340..$034F
63B4:   db  $00,$00,$00,$00,$00,$CD,$CD,$CD,$CF,$CF,$CF,$00,$00,$CE,$CE,$CE   ; tiles $0350..$035F
63C4:   db  $00,$00,$00,$00,$00,$00,$00,$00,$CF,$00,$00,$00,$00,$00,$00,$00   ; tiles $0360..$036F
63D4:   db  $00,$00,$00,$00,$00,$00,$00,$00,$26,$06,$39,$28,$00,$00,$00,$00   ; tiles $0370..$037F
63E4:   db  $06,$06,$42,$43,$00,$00,$00,$00,$06,$06,$06,$06,$06,$00,$00,$00   ; tiles $0380..$038F
63F4:   db  $06,$06,$06,$45,$42,$00,$06,$06,$48,$06,$4A,$42,$43,$00,$06,$06   ; tiles $0390..$039F
6404:   db  $3B,$49,$53,$06,$06,$06,$5D,$45,$06,$06,$62,$06,$06,$06,$42,$4A   ; tiles $03A0..$03AF
6414:   db  $06,$06,$69,$06,$06,$06,$43,$06,$06,$06,$6F,$7B,$7C,$7C,$06,$48   ; tiles $03B0..$03BF
6424:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $03C0..$03CF
6434:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $03D0..$03DF
6444:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $03E0..$03EF
6454:   db  $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; tiles $03F0..$03FF

COLLISION_MASKS:
; $6464 + 8 * shape. Each bit tests 2 x 2 pixels. Row = 7 - ((Y & 15) >> 1).
; Test $80 >> ((X >> 1) & 7), reversing the column on horizontal reflection.
; Shape zero is clear. Shots ignore $C0 and above. On contact Joe falls at $C8-$CF and drowns at $D0+.
6464:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $00  tile references = 531
646C:   db  $1F,$1F,$1F,$1F,$1F,$1F,$1F,$1F   ; shape $01  tile references = 1
6474:   db  $C0,$C0,$C0,$C0,$C0,$C0,$C0,$C0   ; shape $02  tile references = 1
647C:   db  $00,$3F,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $03  tile references = 2
6484:   db  $00,$FF,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $04  tile references = 2
648C:   db  $00,$03,$07,$0F,$3F,$FF,$FF,$FF   ; shape $05  tile references = 1
6494:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $06  tile references = 233
649C:   db  $F8,$F8,$F8,$F8,$F8,$F8,$F8,$F8   ; shape $07  tile references = 6
64A4:   db  $7F,$7F,$7F,$7F,$7F,$7F,$7F,$1F   ; shape $08  tile references = 0
64AC:   db  $1F,$1F,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $09  tile references = 1
64B4:   db  $FC,$FC,$FC,$FC,$FC,$FC,$FC,$FC   ; shape $0A  tile references = 6
64BC:   db  $7F,$7F,$7F,$2F,$1F,$1F,$1F,$0F   ; shape $0B  tile references = 1
64C4:   db  $7F,$3F,$3F,$3F,$3F,$3F,$3F,$3F   ; shape $0C  tile references = 1
64CC:   db  $FE,$FE,$FE,$FE,$FC,$F0,$C0,$C0   ; shape $0D  tile references = 1
64D4:   db  $FF,$FF,$FF,$FF,$FF,$1F,$00,$00   ; shape $0E  tile references = 1
64DC:   db  $FF,$FF,$FF,$FF,$FF,$F8,$F0,$00   ; shape $0F  tile references = 1
64E4:   db  $00,$0F,$3F,$FF,$FF,$FF,$FF,$FF   ; shape $10  tile references = 1
64EC:   db  $C0,$C0,$C0,$C0,$80,$80,$00,$00   ; shape $11  tile references = 0
64F4:   db  $E0,$F0,$FC,$FF,$FF,$FF,$FF,$FF   ; shape $12  tile references = 1
64FC:   db  $00,$00,$80,$E0,$FC,$FF,$FF,$FF   ; shape $13  tile references = 1
6504:   db  $1F,$1F,$1F,$3F,$3F,$3F,$3F,$3F   ; shape $14  tile references = 1
650C:   db  $FC,$FC,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $15  tile references = 1
6514:   db  $C0,$E0,$F0,$F0,$F0,$F8,$FC,$FE   ; shape $16  tile references = 1
651C:   db  $1F,$07,$03,$07,$07,$07,$07,$07   ; shape $17  tile references = 1
6524:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FC,$F8   ; shape $18  tile references = 1
652C:   db  $FF,$FF,$FF,$FF,$FF,$FC,$FC,$FC   ; shape $19  tile references = 2
6534:   db  $F0,$E0,$C0,$80,$00,$00,$00,$00   ; shape $1A  tile references = 1
653C:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$F0   ; shape $1B  tile references = 1
6544:   db  $FF,$FF,$FF,$FF,$FC,$F0,$00,$00   ; shape $1C  tile references = 1
654C:   db  $00,$00,$00,$3F,$7F,$FF,$FF,$FF   ; shape $1D  tile references = 1
6554:   db  $00,$3F,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $1E  tile references = 1
655C:   db  $00,$C0,$F0,$F0,$FE,$FF,$FF,$FF   ; shape $1F  tile references = 1
6564:   db  $0F,$3F,$7F,$FF,$FF,$FF,$FF,$FF   ; shape $20  tile references = 1
656C:   db  $E0,$F0,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $21  tile references = 1
6574:   db  $00,$00,$00,$FF,$FF,$FF,$FF,$FF   ; shape $22  tile references = 7
657C:   db  $00,$00,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $23  tile references = 15
6584:   db  $FE,$FE,$FE,$FE,$FC,$FC,$FC,$F8   ; shape $24  tile references = 1
658C:   db  $FF,$FF,$FF,$FF,$FF,$00,$00,$00   ; shape $25  tile references = 1
6594:   db  $FF,$FF,$FF,$FF,$FF,$3F,$07,$00   ; shape $26  tile references = 1
659C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $27  tile references = 0
65A4:   db  $3F,$3F,$3F,$3F,$1F,$0F,$07,$00   ; shape $28  tile references = 1
65AC:   db  $7F,$3F,$1F,$1F,$0F,$00,$00,$00   ; shape $29  tile references = 1
65B4:   db  $01,$03,$03,$07,$07,$0F,$0F,$1F   ; shape $2A  tile references = 1
65BC:   db  $00,$E0,$E0,$E0,$E0,$E0,$E0,$E0   ; shape $2B  tile references = 1
65C4:   db  $1F,$1F,$1F,$FF,$FF,$FF,$FF,$FF   ; shape $2C  tile references = 1
65CC:   db  $00,$E0,$F8,$F8,$F8,$F8,$F8,$F8   ; shape $2D  tile references = 1
65D4:   db  $E0,$E0,$E0,$E0,$E0,$E0,$E0,$E0   ; shape $2E  tile references = 7
65DC:   db  $FF,$FF,$FF,$7F,$3F,$1F,$0F,$00   ; shape $2F  tile references = 1
65E4:   db  $FF,$FF,$FF,$FF,$FF,$FC,$F8,$00   ; shape $30  tile references = 1
65EC:   db  $F8,$FC,$FC,$FC,$FC,$FE,$FE,$FE   ; shape $31  tile references = 1
65F4:   db  $FC,$FC,$FC,$FC,$FC,$F8,$F0,$E0   ; shape $32  tile references = 1
65FC:   db  $7F,$3F,$1F,$00,$00,$00,$00,$00   ; shape $33  tile references = 1
6604:   db  $F8,$F8,$F8,$FC,$FC,$FC,$F8,$F0   ; shape $34  tile references = 1
660C:   db  $00,$00,$FC,$FE,$FF,$FF,$FF,$FF   ; shape $35  tile references = 1
6614:   db  $00,$F0,$FE,$FF,$FF,$FF,$FF,$FF   ; shape $36  tile references = 1
661C:   db  $FF,$FF,$FF,$FF,$FF,$FC,$F8,$E0   ; shape $37  tile references = 1
6624:   db  $FE,$FE,$FE,$FE,$FE,$FE,$FE,$FE   ; shape $38  tile references = 2
662C:   db  $3F,$3F,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $39  tile references = 1
6634:   db  $03,$03,$03,$03,$03,$03,$03,$03   ; shape $3A  tile references = 0
663C:   db  $00,$00,$00,$03,$0F,$3F,$FF,$FF   ; shape $3B  tile references = 1
6644:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $3C  tile references = 0
664C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $3D  tile references = 0
6654:   db  $00,$7F,$7F,$FF,$FF,$FF,$FF,$FF   ; shape $3E  tile references = 1
665C:   db  $00,$80,$C0,$C0,$C0,$E0,$E0,$E0   ; shape $3F  tile references = 1
6664:   db  $00,$00,$30,$78,$FE,$FF,$FF,$FF   ; shape $40  tile references = 1
666C:   db  $80,$C0,$E0,$E0,$00,$00,$00,$00   ; shape $41  tile references = 1
6674:   db  $00,$C0,$F0,$FC,$FF,$FF,$FF,$FF   ; shape $42  tile references = 4
667C:   db  $00,$00,$00,$00,$00,$C0,$F0,$FC   ; shape $43  tile references = 3
6684:   db  $00,$01,$03,$03,$03,$0F,$0F,$0F   ; shape $44  tile references = 1
668C:   db  $FF,$FF,$FF,$FE,$FC,$F8,$E0,$80   ; shape $45  tile references = 2
6694:   db  $3F,$7E,$7E,$7E,$7E,$7E,$7F,$07   ; shape $46  tile references = 1
669C:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FC   ; shape $47  tile references = 1
66A4:   db  $FF,$FF,$FF,$7F,$3F,$07,$03,$00   ; shape $48  tile references = 2
66AC:   db  $1F,$3F,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $49  tile references = 1
66B4:   db  $FF,$FE,$FC,$F8,$F8,$F0,$E0,$C0   ; shape $4A  tile references = 2
66BC:   db  $00,$00,$00,$00,$00,$00,$03,$0F   ; shape $4B  tile references = 1
66C4:   db  $00,$00,$00,$03,$3F,$FF,$FF,$FF   ; shape $4C  tile references = 1
66CC:   db  $00,$00,$00,$E0,$E0,$E0,$F8,$FC   ; shape $4D  tile references = 1
66D4:   db  $7C,$FE,$FE,$FF,$FF,$FF,$FF,$7F   ; shape $4E  tile references = 1
66DC:   db  $00,$00,$00,$07,$8F,$CF,$FF,$FF   ; shape $4F  tile references = 1
66E4:   db  $00,$00,$00,$80,$C0,$E0,$E0,$E0   ; shape $50  tile references = 1
66EC:   db  $00,$00,$00,$00,$01,$07,$0F,$1F   ; shape $51  tile references = 1
66F4:   db  $3F,$3F,$3F,$FF,$FF,$FF,$FF,$FF   ; shape $52  tile references = 1
66FC:   db  $FF,$FF,$FF,$FF,$FF,$FE,$FC,$F8   ; shape $53  tile references = 1
6704:   db  $0F,$07,$01,$00,$00,$00,$00,$00   ; shape $54  tile references = 1
670C:   db  $FF,$FF,$FF,$7F,$1F,$00,$00,$00   ; shape $55  tile references = 1
6714:   db  $F0,$F0,$F0,$E0,$C0,$00,$00,$00   ; shape $56  tile references = 1
671C:   db  $1F,$1F,$1F,$1F,$1F,$1F,$0C,$00   ; shape $57  tile references = 1
6724:   db  $FF,$FF,$FE,$F0,$C0,$00,$00,$00   ; shape $58  tile references = 1
672C:   db  $FF,$FF,$3F,$0F,$03,$00,$00,$00   ; shape $59  tile references = 1
6734:   db  $F8,$F8,$F0,$E0,$00,$00,$00,$00   ; shape $5A  tile references = 1
673C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $5B  tile references = 0
6744:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $5C  tile references = 0
674C:   db  $00,$00,$00,$00,$C0,$F0,$FC,$FF   ; shape $5D  tile references = 1
6754:   db  $FF,$FF,$FF,$7F,$1F,$07,$01,$00   ; shape $5E  tile references = 2
675C:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$7F   ; shape $5F  tile references = 2
6764:   db  $00,$00,$03,$0F,$3F,$FF,$FF,$FF   ; shape $60  tile references = 2
676C:   db  $1F,$FF,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $61  tile references = 2
6774:   db  $F8,$F0,$E0,$C0,$80,$00,$00,$00   ; shape $62  tile references = 1
677C:   db  $00,$E0,$F8,$FE,$FF,$FF,$FF,$FF   ; shape $63  tile references = 2
6784:   db  $00,$00,$00,$00,$80,$80,$80,$80   ; shape $64  tile references = 2
678C:   db  $FF,$FF,$FF,$FE,$FC,$F8,$F0,$E0   ; shape $65  tile references = 1
6794:   db  $F0,$F0,$F0,$F0,$F0,$F0,$F0,$F0   ; shape $66  tile references = 0
679C:   db  $7F,$7F,$7F,$7F,$3F,$3F,$3F,$3F   ; shape $67  tile references = 1
67A4:   db  $FE,$FE,$FE,$FE,$FC,$FC,$FC,$FC   ; shape $68  tile references = 1
67AC:   db  $C0,$C0,$C0,$E0,$E0,$F0,$F8,$FC   ; shape $69  tile references = 1
67B4:   db  $FF,$FF,$FF,$FF,$FE,$FE,$FE,$FE   ; shape $6A  tile references = 1
67BC:   db  $00,$00,$3F,$3F,$3F,$3F,$7F,$7F   ; shape $6B  tile references = 1
67C4:   db  $7F,$7F,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $6C  tile references = 1
67CC:   db  $07,$07,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $6D  tile references = 1
67D4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $6E  tile references = 0
67DC:   db  $F8,$FC,$FC,$FC,$FE,$FE,$FF,$FF   ; shape $6F  tile references = 1
67E4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $70  tile references = 0
67EC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $71  tile references = 0
67F4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $72  tile references = 0
67FC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $73  tile references = 0
6804:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $74  tile references = 0
680C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $75  tile references = 0
6814:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $76  tile references = 0
681C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $77  tile references = 0
6824:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $78  tile references = 0
682C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $79  tile references = 0
6834:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $7A  tile references = 0
683C:   db  $FF,$FF,$3F,$1F,$0F,$07,$03,$00   ; shape $7B  tile references = 1
6844:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$00   ; shape $7C  tile references = 2
684C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $7D  tile references = 0
6854:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $7E  tile references = 0
685C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $7F  tile references = 0
6864:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $80  tile references = 0
686C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $81  tile references = 0
6874:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $82  tile references = 0
687C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $83  tile references = 0
6884:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $84  tile references = 0
688C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $85  tile references = 0
6894:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $86  tile references = 0
689C:   db  $00,$03,$0F,$3F,$FF,$FF,$FF,$FF   ; shape $87  tile references = 0
68A4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $88  tile references = 0
68AC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $89  tile references = 0
68B4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $8A  tile references = 0
68BC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $8B  tile references = 0
68C4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $8C  tile references = 0
68CC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $8D  tile references = 0
68D4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $8E  tile references = 0
68DC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $8F  tile references = 0
68E4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $90  tile references = 0
68EC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $91  tile references = 0
68F4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $92  tile references = 0
68FC:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$00   ; shape $93  tile references = 10
6904:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $94  tile references = 0
690C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $95  tile references = 0
6914:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $96  tile references = 0
691C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $97  tile references = 0
6924:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $98  tile references = 0
692C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $99  tile references = 0
6934:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $9A  tile references = 0
693C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $9B  tile references = 0
6944:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $9C  tile references = 0
694C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $9D  tile references = 0
6954:   db  $00,$00,$00,$00,$C0,$F8,$FC,$FF   ; shape $9E  tile references = 1
695C:   db  $00,$01,$03,$07,$0F,$0F,$0F,$1F   ; shape $9F  tile references = 1
6964:   db  $3C,$FF,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $A0  tile references = 1
696C:   db  $00,$F0,$FC,$FF,$FF,$FF,$FF,$FF   ; shape $A1  tile references = 1
6974:   db  $00,$00,$00,$F8,$FC,$FF,$FF,$FF   ; shape $A2  tile references = 1
697C:   db  $00,$01,$03,$07,$1F,$3F,$7F,$7F   ; shape $A3  tile references = 1
6984:   db  $3F,$FF,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $A4  tile references = 1
698C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $A5  tile references = 0
6994:   db  $00,$80,$C0,$F0,$F8,$F8,$F8,$F8   ; shape $A6  tile references = 1
699C:   db  $1F,$3F,$3F,$7F,$7F,$7F,$7F,$3F   ; shape $A7  tile references = 1
69A4:   db  $F8,$F8,$F8,$F8,$FC,$FF,$FF,$FF   ; shape $A8  tile references = 1
69AC:   db  $7F,$7F,$3F,$1F,$0F,$00,$00,$00   ; shape $A9  tile references = 1
69B4:   db  $FF,$FF,$FF,$FF,$FF,$FF,$3F,$03   ; shape $AA  tile references = 1
69BC:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$F0   ; shape $AB  tile references = 1
69C4:   db  $7F,$7F,$7F,$7F,$3F,$1F,$07,$00   ; shape $AC  tile references = 1
69CC:   db  $FF,$FE,$FC,$F8,$F8,$E0,$80,$00   ; shape $AD  tile references = 1
69D4:   db  $C0,$E0,$F8,$FC,$FC,$FE,$FE,$FE   ; shape $AE  tile references = 1
69DC:   db  $7F,$7F,$7F,$7F,$7F,$7F,$7F,$7F   ; shape $AF  tile references = 1
69E4:   db  $FF,$FF,$E0,$C0,$80,$00,$00,$00   ; shape $B0  tile references = 1
69EC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $B1  tile references = 0
69F4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $B2  tile references = 0
69FC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $B3  tile references = 0
6A04:   db  $FF,$00,$00,$00,$00,$00,$00,$00   ; shape $B4  tile references = 0
6A0C:   db  $FF,$FF,$FF,$FF,$00,$00,$00,$00   ; shape $B5  tile references = 1
6A14:   db  $F8,$E0,$C0,$00,$00,$00,$00,$00   ; shape $B6  tile references = 1
6A1C:   db  $FF,$FF,$FF,$FF,$FF,$FC,$C0,$00   ; shape $B7  tile references = 1
6A24:   db  $00,$00,$00,$0F,$1F,$3F,$FF,$FF   ; shape $B8  tile references = 1
6A2C:   db  $3E,$7F,$FF,$00,$00,$00,$00,$00   ; shape $B9  tile references = 1
6A34:   db  $00,$00,$C0,$F0,$F0,$F8,$FC,$FE   ; shape $BA  tile references = 1
6A3C:   db  $C0,$C0,$FC,$FC,$FC,$FC,$FC,$FC   ; shape $BB  tile references = 1
6A44:   db  $00,$80,$C0,$E0,$F0,$FC,$FE,$FF   ; shape $BC  tile references = 1
6A4C:   db  $FE,$FC,$F8,$F0,$E0,$C0,$00,$00   ; shape $BD  tile references = 1
6A54:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FC,$FC   ; shape $BE  tile references = 1
6A5C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $BF  tile references = 0
6A64:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C0  tile references = 0
6A6C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C1  tile references = 0
6A74:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C2  tile references = 0
6A7C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C3  tile references = 0
6A84:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C4  tile references = 0
6A8C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C5  tile references = 0
6A94:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C6  tile references = 0
6A9C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C7  tile references = 0
6AA4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C8  tile references = 0
6AAC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $C9  tile references = 0
6AB4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $CA  tile references = 0
6ABC:   db  $00,$00,$00,$00,$03,$07,$07,$01   ; shape $CB  tile references = 2
6AC4:   db  $00,$00,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $CC  tile references = 0
6ACC:   db  $00,$00,$00,$00,$FF,$FF,$FF,$FF   ; shape $CD  tile references = 3
6AD4:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $CE  tile references = 3
6ADC:   db  $FF,$FF,$FF,$FF,$FF,$00,$00,$00   ; shape $CF  tile references = 4
6AE4:   db  $00,$0F,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $D0  tile references = 1
6AEC:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $D1  tile references = 0
6AF4:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $D2  tile references = 0
6AFC:   db  $00,$00,$00,$00,$03,$1F,$FF,$FF   ; shape $D3  tile references = 1
6B04:   db  $00,$00,$0F,$7F,$FF,$FF,$FF,$FF   ; shape $D4  tile references = 1
6B0C:   db  $FF,$FE,$FE,$FE,$FC,$FC,$F8,$F8   ; shape $D5  tile references = 0
6B14:   db  $E0,$C0,$80,$00,$00,$00,$00,$00   ; shape $D6  tile references = 0
6B1C:   db  $00,$00,$00,$00,$00,$00,$00,$FF   ; shape $D7  tile references = 3
6B24:   db  $FF,$FF,$FF,$3F,$1F,$07,$03,$00   ; shape $D8  tile references = 1
6B2C:   db  $FF,$FF,$FF,$00,$00,$00,$00,$00   ; shape $D9  tile references = 3
6B34:   db  $FF,$FF,$FF,$3F,$0F,$03,$00,$00   ; shape $DA  tile references = 2
6B3C:   db  $00,$00,$00,$03,$1F,$FF,$FF,$FF   ; shape $DB  tile references = 1
6B44:   db  $07,$0F,$1F,$3F,$7F,$FF,$FF,$FF   ; shape $DC  tile references = 1
6B4C:   db  $00,$00,$00,$7F,$7F,$7F,$7F,$7F   ; shape $DD  tile references = 0
6B54:   db  $00,$00,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $DE  tile references = 0
6B5C:   db  $00,$00,$03,$0F,$0F,$0F,$07,$01   ; shape $DF  tile references = 0
6B64:   db  $0F,$1F,$3F,$3F,$3F,$3F,$1F,$00   ; shape $E0  tile references = 1
6B6C:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $E1  tile references = 9
6B74:   db  $F8,$FC,$FE,$FE,$FC,$F0,$00,$00   ; shape $E2  tile references = 1
6B7C:   db  $FF,$FF,$FF,$FF,$FF,$FF,$00,$00   ; shape $E3  tile references = 3
6B84:   db  $FF,$FF,$FF,$FF,$FF,$00,$00,$00   ; shape $E4  tile references = 2
6B8C:   db  $FE,$FE,$FC,$F8,$00,$00,$00,$00   ; shape $E5  tile references = 1
6B94:   db  $07,$07,$07,$07,$07,$07,$07,$07   ; shape $E6  tile references = 0
6B9C:   db  $00,$00,$00,$00,$FF,$FF,$FF,$FF   ; shape $E7  tile references = 1
6BA4:   db  $00,$00,$00,$00,$00,$7F,$FF,$FF   ; shape $E8  tile references = 1
6BAC:   db  $00,$00,$00,$00,$00,$00,$07,$1F   ; shape $E9  tile references = 1
6BB4:   db  $3F,$3F,$3F,$1F,$0F,$07,$03,$01   ; shape $EA  tile references = 1
6BBC:   db  $7F,$3F,$0F,$07,$01,$00,$00,$00   ; shape $EB  tile references = 1
6BC4:   db  $FF,$FF,$FF,$FF,$FF,$00,$00,$00   ; shape $EC  tile references = 1
6BCC:   db  $FF,$FF,$FF,$FF,$FF,$07,$03,$00   ; shape $ED  tile references = 1
6BD4:   db  $FF,$FF,$FF,$FF,$FF,$FF,$FF,$00   ; shape $EE  tile references = 1
6BDC:   db  $F0,$F8,$F8,$F8,$F0,$E0,$C0,$00   ; shape $EF  tile references = 1
6BE4:   db  $00,$00,$00,$00,$F0,$F8,$FC,$FC   ; shape $F0  tile references = 1
6BEC:   db  $00,$C0,$E0,$FC,$FF,$FF,$FF,$FF   ; shape $F1  tile references = 1
6BF4:   db  $00,$00,$00,$00,$F0,$FC,$FE,$FF   ; shape $F2  tile references = 1
6BFC:   db  $03,$0F,$0F,$0F,$0F,$0F,$07,$03   ; shape $F3  tile references = 1
6C04:   db  $3F,$1F,$0F,$07,$03,$01,$00,$00   ; shape $F4  tile references = 1
6C0C:   db  $80,$E0,$F0,$F0,$F0,$F0,$E0,$00   ; shape $F5  tile references = 1
6C14:   db  $00,$00,$00,$00,$00,$FE,$FF,$FF   ; shape $F6  tile references = 1
6C1C:   db  $00,$00,$00,$00,$00,$07,$3F,$7F   ; shape $F7  tile references = 1
6C24:   db  $00,$00,$00,$00,$00,$00,$7F,$FF   ; shape $F8  tile references = 1
6C2C:   db  $00,$00,$00,$00,$00,$00,$00,$00   ; shape $F9  tile references = 0
6C34:   db  $00,$00,$00,$00,$00,$00,$00,$FF   ; shape $FA  tile references = 1
6C3C:   db  $FF,$FF,$FF,$FF,$E0,$00,$00,$00   ; shape $FB  tile references = 1
6C44:   db  $FF,$FF,$FF,$F0,$00,$00,$00,$00   ; shape $FC  tile references = 1
6C4C:   db  $FF,$00,$00,$00,$00,$00,$00,$00   ; shape $FD  tile references = 1
6C54:   db  $00,$00,$FF,$FF,$FF,$FF,$FF,$FF   ; shape $FE  tile references = 0
6C5C:   db  $FF,$FF,$FF,$FF,$00,$00,$00,$00   ; shape $FF  tile references = 0


; Index $6E12 with +$0F. Round the angle, fold a quadrant, then sign the two components.
6C64: DD 7E 0F    ld   a,(ix+$0f)	; has like 14 entries
6C67: 21 12 6E    ld   hl,$6E12	; table index start
6C6A: EF          rst	INDEX_ED_AT_2A_PLUS_HL
6C6B: EB          ex   de,hl
6C6C: DD 7E 01    ld   a,(ix+$01)
6C6F: C6 01       add  a,$01	; + 1 to value
6C71: 47          ld   b,a
6C72: 0F          rrca
6C73: E6 1F       and  $1F
6C75: 28 38       jr   z,$6CAF
6C77: CB 70       bit  6,b
6C79: 20 08       jr   nz,$6C83
6C7B: 47          ld   b,a
6C7C: 2F          cpl
6C7D: E6 1F       and  $1F
6C7F: 4F          ld   c,a
6C80: C3 88 6C    jp   $6C88

6C83: 4F          ld   c,a
6C84: 2F          cpl
6C85: E6 1F       and  $1F
6C87: 47          ld   b,a
6C88: E5          push hl
6C89: 79          ld   a,c
6C8A: EF          rst	INDEX_ED_AT_2A_PLUS_HL
6C8B: 78          ld   a,b
6C8C: 42          ld   b,d
6C8D: 4B          ld   c,e
6C8E: E1          pop  hl
6C8F: EF          rst	INDEX_ED_AT_2A_PLUS_HL
6C90: DD CB 01 7E bit  7,(ix+$01)
6C94: 28 08       jr   z,$6C9E
6C96: 21 00 00    ld   hl,$0000
6C99: A7          and  a
6C9A: ED 42       sbc  hl,bc
6C9C: 44          ld   b,h
6C9D: 4D          ld   c,l
6C9E: DD 7E 01    ld   a,(ix+$01)
6CA1: C6 40       add  a,$40
6CA3: CB 7F       bit  7,a
6CA5: C8          ret  z
6CA6: 21 00 00    ld   hl,$0000
6CA9: A7          and  a
6CAA: ED 52       sbc  hl,de
6CAC: 54          ld   d,h
6CAD: 5D          ld   e,l
6CAE: C9          ret

6CAF: 78          ld   a,b
6CB0: 4E          ld   c,(hl)
6CB1: 23          inc  hl
6CB2: 46          ld   b,(hl)
6CB3: 07          rlca
6CB4: 07          rlca
6CB5: E6 03       and  $03
6CB7: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$6cc0	; Table 0
		dw	$6cc6	; Table 1
		dw	$6cca	; Table 2
		dw	$6cd6	; Table 3

6CC0: 50          ld   d,b
6CC1: 59          ld   e,c
6CC2: 01 00 00    ld   bc,$0000
6CC5: C9          ret

6CC6: 11 00 00    ld   de,$0000
6CC9: C9          ret

6CCA: 21 00 00    ld   hl,$0000
6CCD: A7          and  a
6CCE: ED 42       sbc  hl,bc
6CD0: 54          ld   d,h
6CD1: 5D          ld   e,l
6CD2: 01 00 00    ld   bc,$0000
6CD5: C9          ret

6CD6: 21 00 00    ld   hl,$0000
6CD9: A7          and  a
6CDA: ED 42       sbc  hl,bc
6CDC: 44          ld   b,h
6CDD: 4D          ld   c,l
6CDE: 11 00 00    ld   de,$0000
6CE1: C9          ret
6CE2: 21 03 E1    ld   hl,PLAYER_X

6CE5: 0E 00       ld   c,$00
6CE7: 7E          ld   a,(hl)
6CE8: 2C          inc  l
6CE9: 2C          inc  l
6CEA: DD 46 03    ld   b,(ix+TABLE_X_coord)
6CED: 90          sub  b
6CEE: 28 73       jr   z,$6D63
6CF0: CB 19       rr   c
6CF2: CB 79       bit  7,c
6CF4: 28 02       jr   z,$6CF8
6CF6: ED 44       neg
6CF8: 57          ld   d,a
6CF9: 7E          ld   a,(hl)
6CFA: DD 46 05    ld   b,(ix+TABLE_Y_coord)
6CFD: 90          sub  b
6CFE: 28 6D       jr   z,$6D6D
6D00: CB 19       rr   c
6D02: CB 79       bit  7,c
6D04: 28 02       jr   z,$6D08
6D06: ED 44       neg
6D08: 5F          ld   e,a
6D09: 92          sub  d
6D0A: 28 63       jr   z,$6D6F
6D0C: CB 19       rr   c
6D0E: CB 79       bit  7,c
6D10: 20 05       jr   nz,$6D17
6D12: 62          ld   h,d
6D13: 2E 00       ld   l,$00
6D15: 18 04       jr   $6D1B
6D17: 63          ld   h,e
6D18: 5A          ld   e,d
6D19: 2E 00       ld   l,$00
6D1B: 06 08       ld   b,$08
6D1D: AF          xor  a
6D1E: ED 6A       adc  hl,hl
6D20: 7C          ld   a,h
6D21: 38 03       jr   c,$6D26
6D23: BB          cp   e
6D24: 38 03       jr   c,$6D29
6D26: 93          sub  e
6D27: 67          ld   h,a
6D28: AF          xor  a
6D29: 3F          ccf
6D2A: 10 F2       djnz $6D1E
6D2C: CB 15       rl   l
6D2E: 7D          ld   a,l
6D2F: 0F          rrca
6D30: 0F          rrca
6D31: 0F          rrca
6D32: E6 1F       and  $1F
6D34: 47          ld   b,a
6D35: 21 4B 6D    ld   hl,$6D4B
6D38: 79          ld   a,c
6D39: 07          rlca
6D3A: 07          rlca
6D3B: 07          rlca
6D3C: E6 07       and  $07
6D3E: 87          add  a,a
6D3F: E7          rst	INDEX_A_PLUS_HL
6D40: 4F          ld   c,a	; save 1st entry
6D41: 23          inc  hl
6D42: 7E          ld   a,(hl)	; get 2nd entry
6D43: CB 41       bit  0,c	; was 1st a 0 or 1 (only valid values here)
6D45: 20 02       jr   nz,$6D49	; if a 1
6D47: 80          add  a,b	; a = a+b for a 0
6D48: C9          ret
6D49: 90          sub  b	; a = a-b for a 1
6D4A: C9          ret

6D4B:		db	$01, $40	;
6d4d:		db	$00, $40
6d4f:		db	$00, $c0
6d51:		db	$01, $c0
6d53:		db	$00, $00
6d55:		db	$01, $80
6d57:		db	$01, $00
6d59:		db	$00, $80
6d5b:		db	$01, $40
6d5d:		db	$00, $40
6d5f:		db	$00, $c0
6d61:		db	$01, $c0

6D63: 7E          ld   a,(hl)
6D64: DD 96 05    sub  (ix+$05)
6D67: CB 19       rr   c
6D69: 3E 40       ld   a,$40
6D6B: 81          add  a,c
6D6C: C9          ret
6D6D: 79          ld   a,c
6D6E: C9          ret
6D6F: 79          ld   a,c
6D70: 07          rlca
6D71: 07          rlca
6D72: E6 03       and  $03
6D74: 21 79 6D    ld   hl,$6D79
6D77: E7          rst	INDEX_A_PLUS_HL
6D78: C9          ret

6D79:		db	$20,$60,$e0,$a0

6D7D: FD 21 04 FE ld   iy,HW_SPRITE_1
6D81: 3A 0B E0    ld   a,(JOYSTICK1_UP)
6D84: E6 01       and  $01
6D86: 28 03       jr   z,$6D8B
6D88: FD 34 03    inc  (iy+sprite_y)
6D8B: 3A 0A E0    ld   a,(JOYSTICK1_DOWN)
6D8E: E6 01       and  $01
6D90: 28 03       jr   z,$6D95
6D92: FD 35 03    dec  (iy+sprite_y)
6D95: 3A 09 E0    ld   a,(JOYSTICK1_LEFT)
6D98: E6 01       and  $01
6D9A: 28 03       jr   z,$6D9F
6D9C: FD 35 02    dec  (iy+sprite_x)
6D9F: 3A 08 E0    ld   a,(JOYSTICK1_RIGHT)
6DA2: E6 01       and  $01
6DA4: 28 03       jr   z,$6DA9
6DA6: FD 34 02    inc  (iy+sprite_x)
6DA9: FD 36 01 00 ld   (iy+sprite_flags),$00
6DAD: FD 36 00 BA ld   (iy+sprite_number),$BA
6DB1: FD 21 08 FE ld   iy,HW_SPRITE_2
6DB5: 3A 13 E0    ld   a,(JOYSTICK2_UP)
6DB8: E6 01       and  $01
6DBA: 28 03       jr   z,$6DBF
6DBC: FD 34 03    inc  (iy+sprite_y)
6DBF: 3A 12 E0    ld   a,(JOYSTICK2_DOWN)
6DC2: E6 01       and  $01
6DC4: 28 03       jr   z,$6DC9
6DC6: FD 35 03    dec  (iy+sprite_y)
6DC9: 3A 11 E0    ld   a,(JOYSTICK2_LEFT)
6DCC: E6 01       and  $01
6DCE: 28 03       jr   z,$6DD3
6DD0: FD 35 02    dec  (iy+sprite_x)
6DD3: 3A 10 E0    ld   a,(JOYSTICK2_RIGHT)
6DD6: E6 01       and  $01
6DD8: 28 03       jr   z,$6DDD
6DDA: FD 34 02    inc  (iy+sprite_x)
6DDD: FD 36 01 00 ld   (iy+sprite_flags),$00
6DE1: FD 36 00 B8 ld   (iy+sprite_number),$B8
6DE5: FD 7E 02    ld   a,(iy+sprite_x)
6DE8: 32 7D E0    ld   ($E07D),a
6DEB: FD 7E 03    ld   a,(iy+sprite_y)
6DEE: 32 7F E0    ld   ($E07F),a
6DF1: DD 21 00 E6 ld   ix,ENEMY_SPRITES
6DF5: FD 21 04 FE ld   iy,HW_SPRITE_1
6DF9: FD 7E 02    ld   a,(iy+sprite_x)
6DFC: DD 77 03    ld   (ix+TABLE_X_coord),a
6DFF: FD 7E 03    ld   a,(iy+sprite_y)
6E02: DD 77 05    ld   (ix+TABLE_Y_coord),a
6E05: 21 7D E0    ld   hl,$E07D
6E08: CD E5 6C    call $6CE5
6E0B: 21 5C D0    ld   hl,$D05C	; Screen x=02, y=03
6E0E: C3 9C 9C    jp   PRINT_NUMBER
6E11: C9          ret


; 14 quarter-wave tables. $6C64 folds the angle into two component indices and applies signs.
; Each component is an unsigned 8.8 magnitude. The first word is axial speed.
SPEED_PTRS:
6E12:   dw  $6E2E   ; index  0  200/256 px per tick
6E14:   dw  $6E6E   ; index  1  282/256 px per tick
6E16:   dw  $6EAE   ; index  2  307/256 px per tick
6E18:   dw  $6EEE   ; index  3  333/256 px per tick
6E1A:   dw  $6F2E   ; index  4  359/256 px per tick
6E1C:   dw  $6F6E   ; index  5  384/256 px per tick
6E1E:   dw  $6FAE   ; index  6  410/256 px per tick
6E20:   dw  $6FEE   ; index  7  435/256 px per tick
6E22:   dw  $702E   ; index  8  460/256 px per tick
6E24:   dw  $706E   ; index  9  487/256 px per tick
6E26:   dw  $70AE   ; index 10  512/256 px per tick
6E28:   dw  $70EE   ; index 11  563/256 px per tick
6E2A:   dw  $712E   ; index 12  614/256 px per tick
6E2C:   dw  $716E   ; index 13  666/256 px per tick

SPEED_00:
6E2E:   dw  $00C8,$00C7,$00C7,$00C5,$00C4,$00C2,$00BF,$00BC   ; indices 0-7
6E3E:   dw  $00B8,$00B4,$00B0,$00AB,$00A6,$00A0,$009A,$0094   ; indices 8-15
6E4E:   dw  $008D,$0086,$007E,$0077,$006F,$0066,$005E,$0055   ; indices 16-23
6E5E:   dw  $004C,$0043,$003A,$0030,$0027,$001D,$0013,$0009   ; indices 24-31

SPEED_01:
6E6E:   dw  $011A,$0119,$0118,$0116,$0114,$0111,$010D,$0109   ; indices 0-7
6E7E:   dw  $0104,$00FE,$00F8,$00F1,$00EA,$00E2,$00D9,$00D0   ; indices 8-15
6E8E:   dw  $00C7,$00BD,$00B2,$00A7,$009C,$0090,$0084,$0078   ; indices 16-23
6E9E:   dw  $006B,$005E,$0051,$0044,$0036,$0029,$001B,$000D   ; indices 24-31

SPEED_02:
6EAE:   dw  $0133,$0132,$0131,$012F,$012C,$0129,$0125,$0120   ; indices 0-7
6EBE:   dw  $011B,$0115,$010E,$0107,$00FF,$00F6,$00ED,$00E3   ; indices 8-15
6ECE:   dw  $00D9,$00CD,$00C2,$00B6,$00AA,$009D,$0090,$0083   ; indices 16-23
6EDE:   dw  $0075,$0067,$0059,$004A,$003B,$002C,$001E,$000F   ; indices 24-31

SPEED_03:
6EEE:   dw  $014D,$014C,$014B,$0149,$0146,$0143,$013E,$0139   ; indices 0-7
6EFE:   dw  $0133,$012C,$0125,$011D,$0114,$010B,$0101,$00F6   ; indices 8-15
6F0E:   dw  $00EB,$00DF,$00D3,$00C6,$00B8,$00AB,$009C,$008E   ; indices 16-23
6F1E:   dw  $007F,$006F,$0060,$0050,$0040,$0030,$0020,$0010   ; indices 24-31

SPEED_04:
6F2E:   dw  $0167,$0166,$0165,$0163,$015F,$015C,$0157,$0151   ; indices 0-7
6F3E:   dw  $014B,$0144,$013C,$0133,$012A,$0120,$0115,$0109   ; indices 8-15
6F4E:   dw  $00FD,$00F0,$00E3,$00D5,$00C7,$00B8,$00A9,$0099   ; indices 16-23
6F5E:   dw  $0089,$0078,$0068,$0056,$0046,$0034,$0023,$0011   ; indices 24-31

SPEED_05:
6F6E:   dw  $0180,$017F,$017E,$017B,$0178,$0174,$016F,$0169   ; indices 0-7
6F7E:   dw  $0162,$015A,$0152,$0149,$013F,$0134,$0128,$011C   ; indices 8-15
6F8E:   dw  $010F,$0101,$00F3,$00E4,$00D5,$00C5,$00B4,$00A3   ; indices 16-23
6F9E:   dw  $0092,$0081,$006F,$005C,$004A,$0038,$0025,$0012   ; indices 24-31

SPEED_06:
6FAE:   dw  $019A,$0199,$0197,$0195,$0191,$018D,$0187,$0181   ; indices 0-7
6FBE:   dw  $017A,$0172,$0169,$015F,$0154,$0149,$013C,$012F   ; indices 8-15
6FCE:   dw  $0121,$0113,$0103,$00F3,$00E3,$00D2,$00C1,$00AF   ; indices 16-23
6FDE:   dw  $009C,$0089,$0076,$0063,$004F,$003B,$0028,$0014   ; indices 24-31

SPEED_07:
6FEE:   dw  $01B3,$01B2,$01B0,$01AE,$01AA,$01A5,$019F,$0199   ; indices 0-7
6FFE:   dw  $0191,$0188,$017F,$0174,$0169,$015D,$0150,$0141   ; indices 8-15
700E:   dw  $0133,$0123,$0113,$0102,$00F1,$00DF,$00CC,$00B9   ; indices 16-23
701E:   dw  $00A6,$0092,$007E,$0069,$0054,$003F,$002A,$0015   ; indices 24-31

SPEED_08:
702E:   dw  $01CC,$01CB,$01C9,$01C6,$01C2,$01BE,$01B7,$01B0   ; indices 0-7
703E:   dw  $01A8,$019F,$0195,$018A,$017E,$0171,$0163,$0154   ; indices 8-15
704E:   dw  $0145,$0134,$0123,$0111,$00FF,$00EC,$00D8,$00C4   ; indices 16-23
705E:   dw  $00AF,$009A,$0085,$006F,$0059,$0043,$002D,$0016   ; indices 24-31

SPEED_09:
706E:   dw  $01E7,$01E6,$01E4,$01E1,$01DD,$01D8,$01D1,$01CA   ; indices 0-7
707E:   dw  $01C1,$01B7,$01AD,$01A1,$0194,$0187,$0178,$0168   ; indices 8-15
708E:   dw  $0158,$0146,$0134,$0121,$010E,$00FA,$00E5,$00CF   ; indices 16-23
709E:   dw  $00BA,$00A3,$008D,$0075,$005E,$0047,$002F,$0017   ; indices 24-31

SPEED_0A:
70AE:   dw  $0200,$01FE,$01FD,$01FA,$01F5,$01F0,$01E9,$01E1   ; indices 0-7
70BE:   dw  $01D8,$01CE,$01C3,$01B6,$01A9,$019B,$018B,$017A   ; indices 8-15
70CE:   dw  $0169,$0157,$0144,$0130,$011C,$0107,$00F1,$00DA   ; indices 16-23
70DE:   dw  $00C3,$00AC,$0094,$007B,$0063,$004A,$0032,$0019   ; indices 24-31

SPEED_0B:
70EE:   dw  $0233,$0231,$0230,$022C,$0227,$0222,$021A,$0211   ; indices 0-7
70FE:   dw  $0207,$01FC,$01F0,$01E2,$01D3,$01C4,$01B3,$01A0   ; indices 8-15
710E:   dw  $018E,$0179,$0164,$014E,$0138,$0121,$0109,$00F0   ; indices 16-23
711E:   dw  $00D7,$00BD,$00A3,$0088,$006D,$0052,$0037,$001B   ; indices 24-31

SPEED_0C:
712E:   dw  $0266,$0264,$0262,$025F,$0259,$0253,$024A,$0241   ; indices 0-7
713E:   dw  $0236,$022A,$021C,$020E,$01FE,$01ED,$01DA,$01C6   ; indices 8-15
714E:   dw  $01B2,$019B,$0185,$016D,$0154,$013B,$0121,$0106   ; indices 16-23
715E:   dw  $00EA,$00CE,$00B2,$0094,$0077,$0059,$003C,$001E   ; indices 24-31

SPEED_0D:
716E:   dw  $029A,$0298,$0296,$0292,$028C,$0286,$027C,$0272   ; indices 0-7
717E:   dw  $0266,$0259,$024A,$023A,$0229,$0216,$0202,$01EC   ; indices 8-15
718E:   dw  $01D6,$01BE,$01A6,$018C,$0171,$0156,$0139,$011C   ; indices 16-23
719E:   dw  $00FE,$00DF,$00C1,$00A1,$0081,$0061,$0041,$0020   ; indices 24-31

BG_EVENT_TABLE:
; $272F/$2747. World Y word, type, packed X, destination word. Keep ROM order, even when Y falls.
; Admit one visible record per pass into eight $E500 slots. A full pool stalls admission.
; Hardware priority depends on sprite destination. The Python visibility adjustments are optional.
71AE:   db  $1A,$02,$2F,$A0,$D4,$FE   ; #00 Y=$021A cover gunner X=$A0 -> $FED4
71B4:   db  $30,$02,$23,$A1,$28,$FE   ; #01 Y=$0230 grenades X=$A0 arg=1 -> $FE28 (+3)
71BA:   db  $FE,$02,$02,$96,$38,$FE   ; #02 Y=$02FE escort X=$90 arg=6 -> $FE38
71C0:   db  $FE,$02,$02,$B6,$40,$FE   ; #03 Y=$02FE escort X=$B0 arg=6 -> $FE40
71C6:   db  $FE,$02,$01,$A6,$30,$FE   ; #04 Y=$02FE prisoner X=$A0 arg=6 -> $FE30
71CC:   db  $E0,$03,$03,$D0,$C8,$FE   ; #05 Y=$03E0 launcher X=$D0 -> $FEC8
71D2:   db  $E0,$03,$23,$C2,$28,$FE   ; #06 Y=$03E0 grenades X=$C0 arg=2 -> $FE28 (+5)
71D8:   db  $11,$04,$1A,$60,$90,$FE   ; #07 Y=$0411 bridge X=$60 -> $FE90
71DE:   db  $38,$04,$19,$E0,$7C,$FE   ; #08 Y=$0438 bike X=$E0 -> $FE7C
71E4:   db  $97,$04,$2F,$78,$78,$FE   ; #09 Y=$0497 cover gunner X=$78 -> $FE78
71EA:   db  $B7,$04,$2F,$18,$74,$FE   ; #0A Y=$04B7 cover gunner X=$18 -> $FE74
71F0:   db  $D7,$04,$2F,$E4,$70,$FE   ; #0B Y=$04D7 cover gunner X=$E4 -> $FE70
71F6:   db  $F7,$04,$2F,$48,$6C,$FE   ; #0C Y=$04F7 cover gunner X=$48 -> $FE6C
71FC:   db  $17,$05,$2F,$A8,$68,$FE   ; #0D Y=$0517 cover gunner X=$A8 -> $FE68
7202:   db  $77,$05,$2F,$18,$D4,$FE   ; #0E Y=$0577 cover gunner X=$18 -> $FED4
7208:   db  $77,$05,$2F,$78,$D0,$FE   ; #0F Y=$0577 cover gunner X=$78 -> $FED0
720E:   db  $77,$05,$2F,$D8,$CC,$FE   ; #10 Y=$0577 cover gunner X=$D8 -> $FECC
7214:   db  $DA,$05,$00,$60,$C8,$FE   ; #11 Y=$05DA gunner X=$60 -> $FEC8
721A:   db  $E7,$05,$23,$51,$28,$FE   ; #12 Y=$05E7 grenades X=$50 arg=1 -> $FE28 (+3)
7220:   db  $3A,$06,$00,$C0,$C4,$FE   ; #13 Y=$063A gunner X=$C0 -> $FEC4
7226:   db  $3A,$06,$00,$A0,$C0,$FE   ; #14 Y=$063A gunner X=$A0 -> $FEC0
722C:   db  $5A,$06,$00,$20,$BC,$FE   ; #15 Y=$065A gunner X=$20 -> $FEBC
7232:   db  $BA,$06,$00,$80,$B8,$FE   ; #16 Y=$06BA gunner X=$80 -> $FEB8
7238:   db  $DA,$06,$00,$20,$B4,$FE   ; #17 Y=$06DA gunner X=$20 -> $FEB4
723E:   db  $E0,$06,$23,$31,$28,$FE   ; #18 Y=$06E0 grenades X=$30 arg=1 -> $FE28 (+3)
7244:   db  $DA,$06,$00,$40,$D4,$FE   ; #19 Y=$06DA gunner X=$40 -> $FED4  earlier Y retained
724A:   db  $1A,$07,$00,$E0,$D0,$FE   ; #1A Y=$071A gunner X=$E0 -> $FED0
7250:   db  $20,$07,$23,$C0,$24,$FE   ; #1B Y=$0720 grenades X=$C0 arg=0 -> $FE24 (+1)
7256:   db  $D4,$07,$14,$50,$70,$FE   ; #1C Y=$07D4 gate X=$50 -> $FE70
725C:   db  $FF,$07,$20,$00,$04,$FE   ; #1D Y=$07FF RET at $34C9 X=$00 -> $FE04
7262:   db  $50,$08,$2B,$01,$A8,$FE   ; #1E Y=$0850 crossing vehicle X=$01 -> $FEA8
7268:   db  $90,$08,$2B,$03,$78,$FE   ; #1F Y=$0890 crossing vehicle X=$03 -> $FE78
726E:   db  $33,$09,$1F,$00,$30,$FE   ; #20 Y=$0933 jeep X=$00 -> $FE30
7274:   db  $50,$09,$2B,$02,$A8,$FE   ; #21 Y=$0950 crossing vehicle X=$02 -> $FEA8
727A:   db  $D0,$09,$23,$50,$28,$FE   ; #22 Y=$09D0 grenades X=$50 arg=0 -> $FE28 (+1)
7280:   db  $E0,$09,$2B,$00,$90,$FE   ; #23 Y=$09E0 crossing vehicle X=$00 -> $FE90
7286:   db  $00,$0A,$2B,$02,$78,$FE   ; #24 Y=$0A00 crossing vehicle X=$02 -> $FE78
728C:   db  $10,$0A,$0E,$C0,$D4,$FE   ; #25 Y=$0A10 foxhole X=$C0 -> $FED4
7292:   db  $10,$0A,$0E,$A0,$D0,$FE   ; #26 Y=$0A10 foxhole X=$A0 -> $FED0
7298:   db  $50,$0A,$0E,$18,$CC,$FE   ; #27 Y=$0A50 foxhole X=$18 -> $FECC
729E:   db  $50,$0A,$0E,$38,$C8,$FE   ; #28 Y=$0A50 foxhole X=$38 -> $FEC8
72A4:   db  $60,$0A,$0E,$C0,$C4,$FE   ; #29 Y=$0A60 foxhole X=$C0 -> $FEC4
72AA:   db  $C0,$0A,$23,$D2,$28,$FE   ; #2A Y=$0AC0 grenades X=$D0 arg=2 -> $FE28 (+5)
72B0:   db  $90,$0A,$0E,$60,$C0,$FE   ; #2B Y=$0A90 foxhole X=$60 -> $FEC0  earlier Y retained
72B6:   db  $90,$0A,$0E,$80,$BC,$FE   ; #2C Y=$0A90 foxhole X=$80 -> $FEBC
72BC:   db  $D0,$0A,$0E,$D0,$B8,$FE   ; #2D Y=$0AD0 foxhole X=$D0 -> $FEB8
72C2:   db  $20,$0B,$0E,$30,$D4,$FE   ; #2E Y=$0B20 foxhole X=$30 -> $FED4
72C8:   db  $50,$0B,$0E,$70,$D0,$FE   ; #2F Y=$0B50 foxhole X=$70 -> $FED0
72CE:   db  $50,$0B,$0E,$90,$CC,$FE   ; #30 Y=$0B50 foxhole X=$90 -> $FECC
72D4:   db  $50,$0B,$0E,$A8,$C8,$FE   ; #31 Y=$0B50 foxhole X=$A8 -> $FEC8
72DA:   db  $90,$0B,$0E,$30,$C4,$FE   ; #32 Y=$0B90 foxhole X=$30 -> $FEC4
72E0:   db  $F0,$0B,$23,$A0,$28,$FE   ; #33 Y=$0BF0 grenades X=$A0 arg=0 -> $FE28 (+1)
72E6:   db  $11,$0C,$1B,$60,$8C,$FE   ; #34 Y=$0C11 broken bridge X=$60 -> $FE8C
72EC:   db  $C1,$0C,$12,$2B,$7C,$FE   ; #35 Y=$0CC1 sliding door X=$2B -> $FE7C
72F2:   db  $FF,$0C,$23,$41,$28,$FE   ; #36 Y=$0CFF grenades X=$40 arg=1 -> $FE28 (+3)
72F8:   db  $80,$0D,$2E,$C0,$D4,$FE   ; #37 Y=$0D80 water gunner X=$C0 -> $FED4
72FE:   db  $D1,$0D,$05,$28,$58,$FE   ; #38 Y=$0DD1 turret building X=$28 -> $FE58
7304:   db  $51,$0E,$05,$C8,$34,$FE   ; #39 Y=$0E51 turret building X=$C8 -> $FE34
730A:   db  $C0,$0E,$23,$E0,$28,$FE   ; #3A Y=$0EC0 grenades X=$E0 arg=0 -> $FE28 (+1)
7310:   db  $D1,$0E,$05,$28,$58,$FE   ; #3B Y=$0ED1 turret building X=$28 -> $FE58
7316:   db  $59,$0F,$22,$D0,$84,$FE   ; #3C Y=$0F59 cave cover X=$D0 -> $FE84
731C:   db  $D4,$0F,$14,$50,$30,$FE   ; #3D Y=$0FD4 gate X=$50 -> $FE30
7322:   db  $FF,$0F,$20,$00,$04,$FE   ; #3E Y=$0FFF RET at $34C9 X=$00 -> $FE04
7328:   db  $83,$10,$21,$A8,$C8,$FE   ; #3F Y=$1083 narrow door X=$A8 arg=0 -> $FEC8
732E:   db  $C3,$10,$21,$28,$BC,$FE   ; #40 Y=$10C3 narrow door X=$28 arg=0 -> $FEBC
7334:   db  $E0,$10,$23,$C0,$28,$FE   ; #41 Y=$10E0 grenades X=$C0 arg=0 -> $FE28 (+1)
733A:   db  $43,$11,$21,$29,$B0,$FE   ; #42 Y=$1143 narrow door X=$28 arg=1 -> $FEB0
7340:   db  $43,$11,$21,$A9,$A4,$FE   ; #43 Y=$1143 narrow door X=$A8 arg=1 -> $FEA4
7346:   db  $C3,$11,$21,$68,$98,$FE   ; #44 Y=$11C3 narrow door X=$68 arg=0 -> $FE98
734C:   db  $43,$12,$21,$28,$C8,$FE   ; #45 Y=$1243 narrow door X=$28 arg=0 -> $FEC8
7352:   db  $70,$12,$23,$C1,$28,$FE   ; #46 Y=$1270 grenades X=$C0 arg=1 -> $FE28 (+3)
7358:   db  $83,$12,$21,$69,$BC,$FE   ; #47 Y=$1283 narrow door X=$68 arg=1 -> $FEBC
735E:   db  $03,$13,$21,$A8,$B0,$FE   ; #48 Y=$1303 narrow door X=$A8 arg=0 -> $FEB0
7364:   db  $43,$13,$21,$68,$C8,$FE   ; #49 Y=$1343 narrow door X=$68 arg=0 -> $FEC8
736A:   db  $B0,$13,$23,$32,$28,$FE   ; #4A Y=$13B0 grenades X=$30 arg=2 -> $FE28 (+5)
7370:   db  $11,$14,$1A,$60,$70,$FE   ; #4B Y=$1411 bridge X=$60 -> $FE70
7376:   db  $38,$14,$19,$E0,$54,$FE   ; #4C Y=$1438 bike X=$E0 -> $FE54
737C:   db  $E0,$14,$0A,$CF,$30,$FE   ; #4D Y=$14E0 truck X=$CF -> $FE30
7382:   db  $40,$15,$0A,$CF,$50,$FE   ; #4E Y=$1540 truck X=$CF -> $FE50
7388:   db  $70,$15,$0B,$70,$70,$FE   ; #4F Y=$1570 armoured vehicle X=$70 -> $FE70
738E:   db  $B0,$15,$2B,$03,$90,$FE   ; #50 Y=$15B0 crossing vehicle X=$03 -> $FE90
7394:   db  $00,$16,$2B,$01,$A8,$FE   ; #51 Y=$1600 crossing vehicle X=$01 -> $FEA8
739A:   db  $40,$16,$2B,$03,$C0,$FE   ; #52 Y=$1640 crossing vehicle X=$03 -> $FEC0
73A0:   db  $80,$16,$2B,$03,$90,$FE   ; #53 Y=$1680 crossing vehicle X=$03 -> $FE90
73A6:   db  $C0,$16,$2B,$00,$6C,$FE   ; #54 Y=$16C0 crossing vehicle X=$00 -> $FE6C
73AC:   db  $00,$17,$2B,$02,$84,$FE   ; #55 Y=$1700 crossing vehicle X=$02 -> $FE84
73B2:   db  $40,$17,$2B,$00,$9C,$FE   ; #56 Y=$1740 crossing vehicle X=$00 -> $FE9C
73B8:   db  $80,$17,$2B,$00,$B4,$FE   ; #57 Y=$1780 crossing vehicle X=$00 -> $FEB4
73BE:   db  $A0,$17,$23,$61,$28,$FE   ; #58 Y=$17A0 grenades X=$60 arg=1 -> $FE28 (+3)
73C4:   db  $A0,$17,$23,$A1,$20,$FE   ; #59 Y=$17A0 grenades X=$A0 arg=1 -> $FE20 (+3)
73CA:   db  $B0,$17,$03,$20,$8C,$FE   ; #5A Y=$17B0 launcher X=$20 -> $FE8C
73D0:   db  $B0,$17,$03,$D0,$7C,$FE   ; #5B Y=$17B0 launcher X=$D0 -> $FE7C
73D6:   db  $D4,$17,$14,$50,$30,$FE   ; #5C Y=$17D4 gate X=$50 -> $FE30
73DC:   db  $FF,$17,$20,$00,$04,$FE   ; #5D Y=$17FF RET at $34C9 X=$00 -> $FE04
73E2:   db  $60,$19,$23,$D1,$28,$FE   ; #5E Y=$1960 grenades X=$D0 arg=1 -> $FE28 (+3)
73E8:   db  $9A,$1A,$00,$18,$AC,$FE   ; #5F Y=$1A9A gunner X=$18 -> $FEAC
73EE:   db  $9A,$1A,$00,$38,$A8,$FE   ; #60 Y=$1A9A gunner X=$38 -> $FEA8
73F4:   db  $D0,$1A,$23,$32,$28,$FE   ; #61 Y=$1AD0 grenades X=$30 arg=2 -> $FE28 (+5)
73FA:   db  $50,$1C,$23,$41,$28,$FE   ; #62 Y=$1C50 grenades X=$40 arg=1 -> $FE28 (+3)
7400:   db  $50,$1D,$23,$B1,$28,$FE   ; #63 Y=$1D50 grenades X=$B0 arg=1 -> $FE28 (+3)
7406:   db  $7F,$1D,$2B,$03,$7C,$FE   ; #64 Y=$1D7F crossing vehicle X=$03 -> $FE7C
740C:   db  $80,$1D,$27,$D0,$30,$FE   ; #65 Y=$1D80 tower X=$D0 arg=0 -> $FE30
7412:   db  $A0,$1D,$2B,$03,$90,$FE   ; #66 Y=$1DA0 crossing vehicle X=$03 -> $FE90
7418:   db  $D0,$1D,$2B,$03,$A4,$FE   ; #67 Y=$1DD0 crossing vehicle X=$03 -> $FEA4
741E:   db  $01,$1E,$12,$2B,$7C,$FE   ; #68 Y=$1E01 sliding door X=$2B -> $FE7C
7424:   db  $D0,$1E,$23,$D0,$28,$FE   ; #69 Y=$1ED0 grenades X=$D0 arg=0 -> $FE28 (+1)
742A:   db  $80,$1F,$2B,$03,$90,$FE   ; #6A Y=$1F80 crossing vehicle X=$03 -> $FE90
7430:   db  $91,$1F,$28,$60,$30,$FE   ; #6B Y=$1F91 mission gate X=$60 -> $FE30
7436:   db  $9D,$1F,$26,$38,$B0,$FE   ; #6C Y=$1F9D trench gunner X=$38 -> $FEB0
743C:   db  $9D,$1F,$26,$B8,$AC,$FE   ; #6D Y=$1F9D trench gunner X=$B8 -> $FEAC
7442:   db  $B0,$1F,$2B,$03,$90,$FE   ; #6E Y=$1FB0 crossing vehicle X=$03 -> $FE90
7448:   db  $DD,$1F,$26,$60,$A8,$FE   ; #6F Y=$1FDD trench gunner X=$60 -> $FEA8
744E:   db  $DD,$1F,$26,$90,$A4,$FE   ; #70 Y=$1FDD trench gunner X=$90 -> $FEA4
7454:   db  $C0,$40,$2E,$40,$D4,$FE   ; #71 Y=$40C0 water gunner X=$40 -> $FED4
745A:   db  $D0,$41,$23,$31,$28,$FE   ; #72 Y=$41D0 grenades X=$30 arg=1 -> $FE28 (+3)
7460:   db  $D0,$43,$23,$20,$28,$FE   ; #73 Y=$43D0 grenades X=$20 arg=0 -> $FE28 (+1)
7466:   db  $11,$44,$1A,$60,$A0,$FE   ; #74 Y=$4411 bridge X=$60 -> $FEA0
746C:   db  $35,$44,$2A,$E0,$8C,$FE   ; #75 Y=$4435 returning bike X=$E0 -> $FE8C
7472:   db  $17,$45,$2F,$A8,$74,$FE   ; #76 Y=$4517 cover gunner X=$A8 -> $FE74
7478:   db  $80,$45,$03,$D8,$CC,$FE   ; #77 Y=$4580 launcher X=$D8 -> $FECC
747E:   db  $90,$45,$23,$D2,$28,$FE   ; #78 Y=$4590 grenades X=$D0 arg=2 -> $FE28 (+5)
7484:   db  $97,$45,$2F,$28,$C8,$FE   ; #79 Y=$4597 cover gunner X=$28 -> $FEC8
748A:   db  $D7,$45,$2F,$B8,$C0,$FE   ; #7A Y=$45D7 cover gunner X=$B8 -> $FEC0
7490:   db  $E0,$45,$03,$18,$B4,$FE   ; #7B Y=$45E0 launcher X=$18 -> $FEB4
7496:   db  $F0,$45,$23,$39,$20,$FE   ; #7C Y=$45F0 grenades X=$38 arg=1 -> $FE20 (+3)
749C:   db  $37,$46,$2F,$18,$B0,$FE   ; #7D Y=$4637 cover gunner X=$18 -> $FEB0
74A2:   db  $77,$46,$2F,$98,$A8,$FE   ; #7E Y=$4677 cover gunner X=$98 -> $FEA8
74A8:   db  $B7,$46,$2F,$C8,$A4,$FE   ; #7F Y=$46B7 cover gunner X=$C8 -> $FEA4
74AE:   db  $C0,$46,$2E,$40,$D4,$FE   ; #80 Y=$46C0 water gunner X=$40 -> $FED4
74B4:   db  $DA,$46,$00,$A8,$A0,$FE   ; #81 Y=$46DA gunner X=$A8 -> $FEA0
74BA:   db  $F0,$46,$23,$B9,$28,$FE   ; #82 Y=$46F0 grenades X=$B8 arg=1 -> $FE28 (+3)
74C0:   db  $9A,$47,$00,$38,$9C,$FE   ; #83 Y=$479A gunner X=$38 -> $FE9C
74C6:   db  $9A,$47,$00,$C8,$98,$FE   ; #84 Y=$479A gunner X=$C8 -> $FE98
74CC:   db  $D4,$47,$14,$50,$30,$FE   ; #85 Y=$47D4 gate X=$50 -> $FE30
74D2:   db  $91,$48,$05,$28,$30,$FE   ; #86 Y=$4891 turret building X=$28 -> $FE30
74D8:   db  $D1,$48,$05,$C8,$54,$FE   ; #87 Y=$48D1 turret building X=$C8 -> $FE54
74DE:   db  $51,$49,$05,$28,$78,$FE   ; #88 Y=$4951 turret building X=$28 -> $FE78
74E4:   db  $D1,$49,$05,$C8,$30,$FE   ; #89 Y=$49D1 turret building X=$C8 -> $FE30
74EA:   db  $99,$4A,$25,$00,$B4,$FE   ; #8A Y=$4A99 static group $3010 X=$00 -> $FEB4
74F0:   db  $D0,$4A,$23,$40,$28,$FE   ; #8B Y=$4AD0 grenades X=$40 arg=0 -> $FE28 (+1)
74F6:   db  $D9,$4A,$25,$00,$94,$FE   ; #8C Y=$4AD9 static group $3010 X=$00 -> $FE94
74FC:   db  $19,$4B,$25,$00,$74,$FE   ; #8D Y=$4B19 static group $3010 X=$00 -> $FE74
7502:   db  $40,$4B,$23,$C0,$2C,$FE   ; #8E Y=$4B40 grenades X=$C0 arg=0 -> $FE2C (+1)
7508:   db  $59,$4B,$25,$00,$54,$FE   ; #8F Y=$4B59 static group $3010 X=$00 -> $FE54
750E:   db  $99,$4B,$25,$00,$34,$FE   ; #90 Y=$4B99 static group $3010 X=$00 -> $FE34
7514:   db  $11,$4C,$1B,$60,$9C,$FE   ; #91 Y=$4C11 broken bridge X=$60 -> $FE9C
751A:   db  $90,$4C,$0E,$E0,$94,$FE   ; #92 Y=$4C90 foxhole X=$E0 -> $FE94
7520:   db  $A0,$4C,$0E,$28,$8C,$FE   ; #93 Y=$4CA0 foxhole X=$28 -> $FE8C
7526:   db  $D0,$4C,$0E,$A8,$88,$FE   ; #94 Y=$4CD0 foxhole X=$A8 -> $FE88
752C:   db  $00,$4D,$23,$31,$28,$FE   ; #95 Y=$4D00 grenades X=$30 arg=1 -> $FE28 (+3)
7532:   db  $40,$4D,$2E,$40,$D4,$FE   ; #96 Y=$4D40 water gunner X=$40 -> $FED4
7538:   db  $A0,$4D,$0E,$70,$80,$FE   ; #97 Y=$4DA0 foxhole X=$70 -> $FE80
753E:   db  $A0,$4D,$0E,$90,$7C,$FE   ; #98 Y=$4DA0 foxhole X=$90 -> $FE7C
7544:   db  $A0,$4D,$0E,$B0,$78,$FE   ; #99 Y=$4DA0 foxhole X=$B0 -> $FE78
754A:   db  $E0,$4D,$0E,$30,$70,$FE   ; #9A Y=$4DE0 foxhole X=$30 -> $FE70
7550:   db  $10,$4E,$0E,$A0,$D4,$FE   ; #9B Y=$4E10 foxhole X=$A0 -> $FED4
7556:   db  $10,$4E,$0E,$C0,$D0,$FE   ; #9C Y=$4E10 foxhole X=$C0 -> $FED0
755C:   db  $60,$4E,$0E,$B0,$CC,$FE   ; #9D Y=$4E60 foxhole X=$B0 -> $FECC
7562:   db  $78,$4E,$23,$B2,$28,$FE   ; #9E Y=$4E78 grenades X=$B0 arg=2 -> $FE28 (+5)
7568:   db  $C0,$4E,$2E,$C0,$AC,$FE   ; #9F Y=$4EC0 water gunner X=$C0 -> $FEAC
756E:   db  $20,$4F,$0E,$50,$C4,$FE   ; #A0 Y=$4F20 foxhole X=$50 -> $FEC4
7574:   db  $20,$4F,$0E,$70,$C0,$FE   ; #A1 Y=$4F20 foxhole X=$70 -> $FEC0
757A:   db  $50,$4F,$0E,$B0,$BC,$FE   ; #A2 Y=$4F50 foxhole X=$B0 -> $FEBC
7580:   db  $50,$4F,$0E,$C0,$B8,$FE   ; #A3 Y=$4F50 foxhole X=$C0 -> $FEB8
7586:   db  $90,$4F,$0E,$40,$B0,$FE   ; #A4 Y=$4F90 foxhole X=$40 -> $FEB0
758C:   db  $D4,$4F,$14,$50,$30,$FE   ; #A5 Y=$4FD4 gate X=$50 -> $FE30
7592:   db  $40,$50,$29,$18,$CC,$FE   ; #A6 Y=$5040 hut door X=$18 arg=0 -> $FECC
7598:   db  $40,$50,$29,$59,$C0,$FE   ; #A7 Y=$5040 hut door X=$58 arg=1 -> $FEC0
759E:   db  $A0,$50,$29,$10,$A8,$FE   ; #A8 Y=$50A0 hut door X=$10 arg=0 -> $FEA8
75A4:   db  $A0,$50,$29,$99,$9C,$FE   ; #A9 Y=$50A0 hut door X=$98 arg=1 -> $FE9C
75AA:   db  $D0,$50,$23,$28,$28,$FE   ; #AA Y=$50D0 grenades X=$28 arg=0 -> $FE28 (+1)
75B0:   db  $00,$51,$29,$18,$84,$FE   ; #AB Y=$5100 hut door X=$18 arg=0 -> $FE84
75B6:   db  $00,$51,$29,$99,$CC,$FE   ; #AC Y=$5100 hut door X=$98 arg=1 -> $FECC
75BC:   db  $60,$51,$29,$10,$C0,$FE   ; #AD Y=$5160 hut door X=$10 arg=0 -> $FEC0
75C2:   db  $60,$51,$29,$DA,$A8,$FE   ; #AE Y=$5160 hut door X=$D8 arg=2 -> $FEA8
75C8:   db  $C0,$51,$29,$18,$9C,$FE   ; #AF Y=$51C0 hut door X=$18 arg=0 -> $FE9C
75CE:   db  $40,$52,$29,$18,$84,$FE   ; #B0 Y=$5240 hut door X=$18 arg=0 -> $FE84
75D4:   db  $40,$52,$29,$59,$78,$FE   ; #B1 Y=$5240 hut door X=$58 arg=1 -> $FE78
75DA:   db  $90,$52,$23,$D1,$28,$FE   ; #B2 Y=$5290 grenades X=$D0 arg=1 -> $FE28 (+3)
75E0:   db  $90,$52,$23,$31,$28,$FE   ; #B3 Y=$5290 grenades X=$30 arg=1 -> $FE28 (+3)
75E6:   db  $C0,$52,$29,$59,$C0,$FE   ; #B4 Y=$52C0 hut door X=$58 arg=1 -> $FEC0
75EC:   db  $20,$53,$29,$10,$A8,$FE   ; #B5 Y=$5320 hut door X=$10 arg=0 -> $FEA8
75F2:   db  $40,$53,$29,$79,$90,$FE   ; #B6 Y=$5340 hut door X=$78 arg=1 -> $FE90
75F8:   db  $D0,$53,$23,$C2,$28,$FE   ; #B7 Y=$53D0 grenades X=$C0 arg=2 -> $FE28 (+5)
75FE:   db  $D0,$53,$17,$28,$40,$FE   ; #B8 Y=$53D0 twin gun X=$28 -> $FE40
7604:   db  $11,$54,$1A,$60,$A0,$FE   ; #B9 Y=$5411 bridge X=$60 -> $FEA0
760A:   db  $35,$54,$19,$E0,$78,$FE   ; #BA Y=$5435 bike X=$E0 -> $FE78
7610:   db  $45,$54,$19,$E0,$8C,$FE   ; #BB Y=$5445 bike X=$E0 -> $FE8C
7616:   db  $28,$55,$0A,$CF,$30,$FE   ; #BC Y=$5528 truck X=$CF -> $FE30
761C:   db  $40,$56,$2C,$00,$50,$FE   ; #BD Y=$5640 jeep X=$00 -> $FE50
7622:   db  $30,$56,$23,$31,$28,$FE   ; #BE Y=$5630 grenades X=$30 arg=1 -> $FE28 (+3)  earlier Y retained
7628:   db  $40,$56,$2C,$00,$60,$FE   ; #BF Y=$5640 jeep X=$00 -> $FE60
762E:   db  $70,$56,$2C,$00,$70,$FE   ; #C0 Y=$5670 jeep X=$00 -> $FE70
7634:   db  $A0,$56,$2D,$00,$80,$FE   ; #C1 Y=$56A0 truck X=$00 -> $FE80
763A:   db  $D0,$56,$2D,$00,$98,$FE   ; #C2 Y=$56D0 truck X=$00 -> $FE98
7640:   db  $00,$57,$2C,$00,$B0,$FE   ; #C3 Y=$5700 jeep X=$00 -> $FEB0
7646:   db  $40,$57,$2D,$00,$C0,$FE   ; #C4 Y=$5740 truck X=$00 -> $FEC0
764C:   db  $90,$57,$2D,$00,$88,$FE   ; #C5 Y=$5790 truck X=$00 -> $FE88
7652:   db  $A0,$57,$2C,$00,$78,$FE   ; #C6 Y=$57A0 jeep X=$00 -> $FE78
7658:   db  $D4,$57,$14,$50,$30,$FE   ; #C7 Y=$57D4 gate X=$50 -> $FE30
765E:   db  $57,$58,$00,$50,$D4,$FE   ; #C8 Y=$5857 gunner X=$50 -> $FED4
7664:   db  $57,$58,$00,$78,$D0,$FE   ; #C9 Y=$5857 gunner X=$78 -> $FED0
766A:   db  $3A,$59,$00,$18,$88,$FE   ; #CA Y=$593A gunner X=$18 -> $FE88
7670:   db  $3A,$59,$00,$30,$84,$FE   ; #CB Y=$593A gunner X=$30 -> $FE84
7676:   db  $3A,$59,$00,$D0,$80,$FE   ; #CC Y=$593A gunner X=$D0 -> $FE80
767C:   db  $50,$59,$23,$24,$28,$FE   ; #CD Y=$5950 grenades X=$24 arg=0 -> $FE28 (+1)
7682:   db  $81,$59,$12,$2B,$70,$FE   ; #CE Y=$5981 sliding door X=$2B -> $FE70
7688:   db  $E0,$59,$17,$30,$C4,$FE   ; #CF Y=$59E0 twin gun X=$30 -> $FEC4
768E:   db  $C0,$5A,$2B,$02,$30,$FE   ; #D0 Y=$5AC0 crossing vehicle X=$02 -> $FE30
7694:   db  $E0,$5A,$2B,$02,$44,$FE   ; #D1 Y=$5AE0 crossing vehicle X=$02 -> $FE44
769A:   db  $00,$5B,$2B,$03,$5C,$FE   ; #D2 Y=$5B00 crossing vehicle X=$03 -> $FE5C
76A0:   db  $30,$5B,$2B,$02,$90,$FE   ; #D3 Y=$5B30 crossing vehicle X=$02 -> $FE90
76A6:   db  $50,$5B,$17,$28,$C4,$FE   ; #D4 Y=$5B50 twin gun X=$28 -> $FEC4
76AC:   db  $60,$5B,$2B,$03,$A4,$FE   ; #D5 Y=$5B60 crossing vehicle X=$03 -> $FEA4
76B2:   db  $70,$5B,$23,$21,$28,$FE   ; #D6 Y=$5B70 grenades X=$20 arg=1 -> $FE28 (+3)
76B8:   db  $90,$5B,$2B,$03,$30,$FE   ; #D7 Y=$5B90 crossing vehicle X=$03 -> $FE30
76BE:   db  $C0,$5B,$2B,$03,$44,$FE   ; #D8 Y=$5BC0 crossing vehicle X=$03 -> $FE44
76C4:   db  $80,$5C,$2B,$03,$58,$FE   ; #D9 Y=$5C80 crossing vehicle X=$03 -> $FE58
76CA:   db  $B0,$5C,$23,$32,$28,$FE   ; #DA Y=$5CB0 grenades X=$30 arg=2 -> $FE28 (+5)
76D0:   db  $C0,$5C,$2B,$03,$44,$FE   ; #DB Y=$5CC0 crossing vehicle X=$03 -> $FE44
76D6:   db  $C1,$5C,$12,$2B,$30,$FE   ; #DC Y=$5CC1 sliding door X=$2B -> $FE30
76DC:   db  $00,$5D,$2B,$03,$58,$FE   ; #DD Y=$5D00 crossing vehicle X=$03 -> $FE58
76E2:   db  $40,$5D,$2B,$03,$6C,$FE   ; #DE Y=$5D40 crossing vehicle X=$03 -> $FE6C
76E8:   db  $C0,$5D,$23,$41,$28,$FE   ; #DF Y=$5DC0 grenades X=$40 arg=1 -> $FE28 (+3)
76EE:   db  $00,$5E,$27,$71,$30,$FE   ; #E0 Y=$5E00 tower X=$70 arg=1 -> $FE30
76F4:   db  $00,$5E,$27,$50,$68,$FE   ; #E1 Y=$5E00 tower X=$50 arg=0 -> $FE68
76FA:   db  $40,$5F,$2B,$03,$C4,$FE   ; #E2 Y=$5F40 crossing vehicle X=$03 -> $FEC4
7700:   db  $48,$5F,$23,$A1,$28,$FE   ; #E3 Y=$5F48 grenades X=$A0 arg=1 -> $FE28 (+3)
7706:   db  $70,$5F,$2B,$02,$B4,$FE   ; #E4 Y=$5F70 crossing vehicle X=$02 -> $FEB4
770C:   db  $91,$5F,$28,$60,$30,$FE   ; #E5 Y=$5F91 mission gate X=$60 -> $FE30
7712:   db  $9D,$5F,$26,$38,$B0,$FE   ; #E6 Y=$5F9D trench gunner X=$38 -> $FEB0
7718:   db  $9D,$5F,$26,$B8,$AC,$FE   ; #E7 Y=$5F9D trench gunner X=$B8 -> $FEAC
771E:   db  $A0,$5F,$2B,$03,$9C,$FE   ; #E8 Y=$5FA0 crossing vehicle X=$03 -> $FE9C
7724:   db  $DD,$5F,$26,$60,$A8,$FE   ; #E9 Y=$5FDD trench gunner X=$60 -> $FEA8
772A:   db  $DD,$5F,$26,$90,$A4,$FE   ; #EA Y=$5FDD trench gunner X=$90 -> $FEA4

7730:   dw  $FFFF   ; Y sentinel. The following text begins at $7732.

		db	"IF YOU ARE PLAYING THIS VIDEO GAME IN THE COUNTRY OF JPAN YOU ARE INVOLVED IN A CRIME "

7788:   ; Padding up to $7FFF, with occasional other values.

ORG	$8000

EVENT_LOOP:
8000: FB          ei	; enable IRQs
8001: CD 07 80    call EVENT_HANDLER	; Check event dispatch event handler entire game runs on events
8004: C3 00 80    jp   EVENT_LOOP	; Endless Loop

EVENT_HANDLER:
8007: 2A 82 ED    ld   hl,(EVENT_NOW)	; Get next event buffer pointer
800A: 7E          ld   a,(hl)
800B: 3C          inc  a
800C: C8          ret  z	; nothing to do then exit
800D: 3D          dec  a
800E: 57          ld   d,a	; save the event number
800F: 36 FF       ld   (hl),$FF	; kill event buffer value
8011: 2C          inc  l	; advance pointer
8012: 5E          ld   e,(hl)	; get the event sub value or we call it ACTION_NUMBER
8013: 36 FF       ld   (hl),$FF	; kill event buffer 2nd value
8015: 2C          inc  l	; avance it
8016: 7D          ld   a,l
8017: FE 40       cp   $40	; wrap around 00 - $3f
8019: 38 02       jr   c,$801D
801B: 2E 00       ld   l,$00	; reset back to 0 if reach $40
801D: 22 82 ED    ld   (EVENT_NOW),hl
8020: 7B          ld   a,e	; so event dispatcher has event number normally like print index etc.
8021: 32 84 ED    ld   (ACTION_NUMBER),a	; save this where needed
8024: 7A          ld   a,d	; d is the event number index into jump table below
8025: 32 85 ED    ld   ($ED85),a	; save the sub-event call number
8028: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	TEXT_MESSAGE_DISPLAY	;$81bb Event Number 0
		dw	TEXT_MESSAGE_REMOVE	;$81c6 Event Number 1
		dw	TEXT_MESSAGE_SCORE	;$81d1 Event Number 2
		dw	SHOW_TOP_SCORE	;$825d Event Number 3
		dw	$8260   	; Event Number 4
		dw	$851c   	; Event Number 5
		dw	BACKGROUND_TILE_STRIP   ; Event Number 6
		dw	TEXT_HIGH_SCORE_TABLE	;$81dc Event Number 7
		dw	SHOW_COMMANDO	; Event Number 8
		dw	$81a2		; Event Number 9
		dw	SHOW_LIVES	; Event Number A
		dw	SHOW_GRENADES	; Event Number B
		dw 	$af28		; Event Number C
		dw	$8076		; Event Number D
		dw	$8047		; Event Number E


; The normal repeat template at $83C3 contains 100000. $806C writes digit 5 at $D229.
; The attract screen really shows 500000 on the default DIP. Award interval is 50000.
8047: 3A 26 E0    ld   a,(DIFFICULTY_LEVEL)
804A: A7          and  a
804B: C8          ret  z
804C: 21 AC 83    ld   hl,TXT_BONUS1	; 1ST BONUS 10000 PTS
804F: CD 6D 9C    call PRINT_CHARACTER_TEXT	; call EVENT
8052: 3A 26 E0    ld   a,(DIFFICULTY_LEVEL)	; first bonus field
8055: E6 0F       and  $0F
8057: 32 2B D2    ld   ($D22B),a
805A: 3A 28 E0    ld   a,(IS_BONUS_BITS)
805D: CB 67       bit  4,a
805F: 20 0F       jr   nz,$8070
8061: 21 C3 83    ld   hl,TXT_BONUS2	; AND EVERY 100000
8064: CD 6D 9C    call PRINT_CHARACTER_TEXT	; call EVENT
8067: 3A 28 E0    ld   a,(IS_BONUS_BITS)
806A: E6 0F       and  $0F
806C: 32 29 D2    ld   ($D229),a
806F: C9          ret
8070: 21 DB 83    ld   hl,TXT_BONUS3	; AND EVERY 50000
8073: C3 6D 9C    jp   PRINT_CHARACTER_TEXT	; tail call


8076: CD 1D 81    call CLEAR_MEDALS
8079: AF          xor  a
807A: 32 B0 E0    ld   ($E0B0),a
807D: 32 AF E0    ld   ($E0AF),a
8080: 32 AE E0    ld   ($E0AE),a
8083: 21 B0 E0    ld   hl,$E0B0
8086: 3A A9 ED    ld   a,(AREAS_COMPLETED)
8089: A7          and  a
808A: C8          ret  z
808B: FE 0A       cp   $0A
808D: 38 0A       jr   c,$8099
808F: 34          inc  (hl)
8090: D6 0A       sub  $0A
8092: 28 18       jr   z,$80AC
8094: 30 F9       jr   nc,$808F
8096: C6 0A       add  a,$0A
8098: 35          dec  (hl)
8099: 21 AF E0    ld   hl,$E0AF
809C: FE 05       cp   $05
809E: 38 05       jr   c,$80A5
80A0: 34          inc  (hl)
80A1: D6 05       sub  $05
80A3: 28 07       jr   z,$80AC
80A5: 21 AE E0    ld   hl,$E0AE
80A8: 34          inc  (hl)
80A9: 3D          dec  a
80AA: 20 FC       jr   nz,$80A8
80AC: 21 A1 D3    ld   hl,$D3A1
80AF: 3A AE E0    ld   a,($E0AE)
80B2: A7          and  a
80B3: 28 09       jr   z,$80BE

80B5: 11 05 81    ld   de,$8105
80B8: 47          ld   b,a
80B9: 0E 01       ld   c,$01
80BB: CD D8 80    call $80D8

80BE: 3A AF E0    ld   a,($E0AF)
80C1: A7          and  a
80C2: 28 09       jr   z,$80CD
80C4: 47          ld   b,a
80C5: 0E 01       ld   c,$01
80C7: 11 09 81    ld   de,$8109
80CA: CD D8 80    call $80D8
80CD: 3A B0 E0    ld   a,($E0B0)
80D0: A7          and  a
80D1: C8          ret  z
80D2: 11 0D 81    ld   de,$810D
80D5: 47          ld   b,a
80D6: 0E 02       ld   c,$02
80D8: D5          push de
80D9: CD EE 80    call $80EE
80DC: 79          ld   a,c
80DD: FE 01       cp   $01
80DF: 28 09       jr   z,$80EA
80E1: D1          pop  de
80E2: D5          push de
80E3: 13          inc  de
80E4: 13          inc  de
80E5: 13          inc  de
80E6: 13          inc  de
80E7: CD EE 80    call $80EE
80EA: D1          pop  de
80EB: 10 EB       djnz $80D8
80ED: C9          ret

80EE: CD FA 80    call $80FA
80F1: 2D          dec  l
80F2: CD FA 80    call $80FA
80F5: 11 E1 FF    ld   de,$FFE1
80F8: 19          add  hl,de
80F9: C9          ret

80FA: 1A          ld   a,(de)
80FB: 13          inc  de
80FC: 77          ld   (hl),a
80FD: CB D4       set  2,h
80FF: 1A          ld   a,(de)
8100: 13          inc  de
8101: 77          ld   (hl),a
8102: CB 94       res  2,h
8104: C9          ret


; Character and colour pairs. Units and fives use one column, tens use two.
MEDAL_GLYPHS:
8105:   db  $A6,$09,$B6,$0B   ; one
8109:   db  $A7,$09,$B7,$0B   ; five
810D:   db  $AE,$0A,$BE,$0B,$AD,$0A,$BD,$0B   ; ten
8115:   db  $AE,$0A,$BE,$0C,$AD,$0A,$BD,$0C   ; alternate colours

CLEAR_MEDALS:
811D: 11 20 00    ld   de,$0020
8120: 21 21 D2    ld   hl,$D221	; x=17, y=30
8123: 06 0D       ld   b,$0D
8125: CD 63 81    call CLEAR_SPACES
8128: 21 20 D2    ld   hl,$D220	; x=17, y=30
812B: 06 0D       ld   b,$0D
812D: CD 63 81    call CLEAR_SPACES

SHOW_GRENADES:
8130: CD 53 81    call CLS_GRENADE_OSD
8133: 21 81 D1    ld   hl,$D181	; x=12, y=30
8136: 16 A2       ld   d,$A2	; Base character for the Grenade character
8138: 1E 0C       ld   e,$0C	; colour attributes
813A: 06 02       ld   b,$02	; Size 2 x
813C: 0E 02       ld   c,$02	; Size 2 y
813E: CD 21 86    call CHARACTER_BLOCK
8141: 2D          dec  l
8142: 36 3A       ld   (hl),$3A	; put the "=" for grenades
8144: CB D4       set  2,h
8146: 71          ld   (hl),c
8147: CB 94       res  2,h
8149: 21 E0 D1    ld   hl,$D1E0	; x=15, y=31
814C: 3A A8 ED    ld   a,(NUM_GRENADES)	; read NUM_GRENADES
814F: CD 69 81    call DISPLAY_NUMBER	; display as decimal digital from BCD number
8152: C9          ret

		; Clear Grenade display bottom status.

CLS_GRENADE_OSD:
8153: 11 20 00    ld   de,$0020	; Next character along is 32 bytes, (screen rotation!)
8156: 21 81 D1    ld   hl,$D181	; x=12, y=30
8159: 06 02       ld   b,$02	; clear out two characters
815B: CD 63 81    call CLEAR_SPACES
815E: 21 80 D1    ld   hl,$D180	; x=12, y=31
8161: 06 05       ld   b,$05	; clear out 5 characters

CLEAR_SPACES:
8163: 36 20       ld   (hl),$20	; Space
8165: 19          add  hl,de	; next character along
8166: 10 FB       djnz CLEAR_SPACES
8168: C9          ret

DISPLAY_NUMBER:
8169: 47          ld   b,a	; save b
816A: E6 F0       and  $F0	; top digits
816C: 28 07       jr   z,ZERO_SUPRESS	; zero supress, so no leading 0 on number
816E: 0F          rrca
816F: 0F          rrca
8170: 0F          rrca
8171: 0F          rrca	; shift number lower order bits
8172: CD 78 81    call SHOW_DIGIT	; display it
ZERO_SUPRESS:
8175: 78          ld   a,b	; get back
8176: E6 0F       and  $0F	; lower bits
SHOW_DIGIT:
8178: 77          ld   (hl),a	; to screen ram
8179: CB D4       set  2,h	; to colour ram
817B: 71          ld   (hl),c
817C: CB 94       res  2,h	; set back
817E: 3E 20       ld   a,$20	; Add 32 to destination which is next character along visually
8180: C3 18 00    jp   ADD_A_TO_HL	; Add to HL and exit

		; Show on front plane character SCREEN the number of lives
SHOW_LIVES:
8183: 3A A0 ED    ld   a,(PLAYER_LIVES)	; Current value
8186: 3D          dec  a	; -1
8187: C8          ret  z	; if just one left then don't display any
8188: FE 05       cp   $05	; Visually we only can show the image for max of 5 little commando's on screen/
818A: 38 02       jr   c,$818E	; if less then show the peasant number you got
818C: 3E 05       ld   a,$05	; otherwise it's 5 to show
818E: 47          ld   b,a	; Block in x
818F: 21 41 D0    ld   hl,$D041	; x=02, y=29 screen RAM
8192: C5          push bc	; save count
8193: 16 A4       ld   d,$A4	; Mans head top left is character $A4
8195: 1E 0D       ld   e,$0D	; Palette D for this
8197: 06 02       ld   b,$02	; 2 wide in side with 2nd row being $10 character apart
8199: 0E 02       ld   c,$02	; 2 heigh
819B: CD 21 86    call CHARACTER_BLOCK	; Plot the bugger
819E: C1          pop  bc	; back count
819F: 10 F1       djnz $8192	; show more
81A1: C9          ret

81A2: 21 00 D0    ld   hl,CHARACTER_RAM
81A5: 0E 20       ld   c,$20
81A7: 06 1E       ld   b,$1E
81A9: 36 20       ld   (hl),$20
81AB: CB D4       set  2,h
81AD: 36 00       ld   (hl),$00
81AF: CB 94       res  2,h
81B1: 2C          inc  l
81B2: 10 F5       djnz $81A9
81B4: 0D          dec  c
81B5: C8          ret  z
81B6: 23          inc  hl
81B7: 23          inc  hl
81B8: C3 A7 81    jp   $81A7

		; Message print from $8276 table which is a word index to the message number passed in ACTION_NUMBER
TEXT_MESSAGE_DISPLAY:
81BB: 21 76 82    ld   hl,MESSAGE_TABLE
81BE: 3A 84 ED    ld   a,(ACTION_NUMBER)	; Passed is our message number
81C1: EF          rst	INDEX_ED_AT_2A_PLUS_HL
81C2: EB          ex   de,hl
81C3: C3 6D 9C    jp   PRINT_CHARACTER_TEXT	; tail call

TEXT_MESSAGE_REMOVE:

81C6: 21 76 82    ld   hl,MESSAGE_TABLE
81C9: 3A 84 ED    ld   a,(ACTION_NUMBER)
81CC: EF          rst	INDEX_ED_AT_2A_PLUS_HL
81CD: EB          ex   de,hl
81CE: C3 84 9C    jp   REMOVE_CHARACTER_WITH_SPACE	; Remove the OSD message

TEXT_MESSAGE_SCORE:
81D1: 3A 19 E0    ld   a,(PLAYER_UP)
81D4: E6 01       and  $01
81D6: C2 C8 9C    jp   nz,SHOW_PLAYER2_SCORE
81D9: C3 B3 9C    jp   SHOW_PLAYER_SCORE

TEXT_HIGH_SCORE_TABLE:
81DC: 11 17 00    ld   de,$0017	; display 1ST
81DF: FF          rst  ADD_DE_TO_EVENT
81E0: 1E 18       ld   e,$18
81E2: FF          rst  ADD_DE_TO_EVENT
81E3: 1E 19       ld   e,$19
81E5: FF          rst  ADD_DE_TO_EVENT
81E6: 1E 1A       ld   e,$1A
81E8: FF          rst  ADD_DE_TO_EVENT
81E9: 1E 1B       ld   e,$1B
81EB: FF          rst  ADD_DE_TO_EVENT
81EC: 1E 1C       ld   e,$1C
81EE: FF          rst  ADD_DE_TO_EVENT
81EF: 1E 1D       ld   e,$1D
81F1: FF          rst  ADD_DE_TO_EVENT

81F2: FD 21 64 E0 ld   iy,$E064
81F6: DD 21 00 EE ld   ix,HI_SCORE_TABLE
81FA: 21 31 D1    ld   hl,$D131	; x=09, y=14 Score value to display
81FD: FD 36 00 07 ld   (iy+$00),$07
8201: FD 36 01 00 ld   (iy+$01),$00
8205: 18 01       jr   $8208	; Print score value out

8207: C9          ret

8208: E5          push hl
8209: FD 7E 01    ld   a,(iy+$01)
820C: 21 56 82    ld   hl,$8256
820F: DF          rst	ADD_A_TO_HL
8210: 4E          ld   c,(hl)	; Character colour
8211: E1          pop  hl
8212: DD E5       push ix
8214: D1          pop  de
8215: CD 1F 9D    call DISPLAY_SCORE
8218: 36 30       ld   (hl),$30	; Add extra 0 to score end
821A: CB D4       set  2,h
821C: 71          ld   (hl),c
821D: CB 94       res  2,h
821F: 3E 40       ld   a,$40	; advance two lines down.
8221: DF          rst	ADD_A_TO_HL
8222: D5          push de
8223: DD E1       pop  ix
8225: 06 0A       ld   b,$0A
8227: DD 7E 00    ld   a,(ix+$00)
822A: DD 23       inc  ix
822C: 77          ld   (hl),a
822D: FE 5C       cp   $5C
822F: 30 18       jr   nc,$8249
8231: CB D4       set  2,h
8233: 36 00       ld   (hl),$00
8235: CB 94       res  2,h
8237: 3E 20       ld   a,$20
8239: DF          rst	ADD_A_TO_HL
823A: 10 EB       djnz $8227
823C: 11 BE FD    ld   de,$FDBE
823F: 19          add  hl,de
8240: FD 34 01    inc  (iy+$01)
8243: FD 35 00    dec  (iy+$00)
8246: 20 C0       jr   nz,$8208
8248: C9          ret
8249: CB D4       set  2,h
824B: 36 01       ld   (hl),$01
824D: CB 94       res  2,h
824F: 3E 20       ld   a,$20
8251: DF          rst	ADD_A_TO_HL
8252: 10 D3       djnz $8227
8254: 18 E6       jr   $823C


; One score colour per rank, loaded at $820C.
BEST_SEVEN_COLOURS:
8256:   db  $00,$00,$00,$00,$00,$00,$00

SHOW_TOP_SCORE:
825D: C3 DC 9C    jp   SHOW_HIGH_SCORE


8260: 3A 18 E0    ld   a,($E018)
8263: A7          and  a
8264: C0          ret  nz
8265: 21 CC 82    ld   hl,CREDIT_TEXT	; CREDIT and other text
8268: CD 6D 9C    call PRINT_CHARACTER_TEXT	; Print to screen memory
826B: 3A 30 E0    ld   a,(NUM_CREDITS)
826E: 21 80 D3    ld   hl,$D380	; x=28, y=31
8271: 0E 00       ld   c,$00
8273: C3 9C 9C    jp   PRINT_NUMBER


		; Messages as passed into a display buffer, I presume so it only processes one at a time to keep system performance, or just delay the displayed info.
MESSAGE_TABLE:
		dw	TXT_CREDIT	;$82cc	Message Number 0
		dw	TXT_1UP		;$82d9	Message Number 1
		dw	TXT_2UP		;$82e0	Message Number 2
		dw	TXT_TOP		;$82e7	Message Number 3
		dw	TXT_RANKING	;$82f4	Message Number 4
		dw	TXT_SELECT	;$8306	Message Number 5
		dw	TXT_INSERT	;$831f	Message Number 6
		dw	TXT_FREE	;$832e	Message Number 7
		dw	TXT_PUSH	;$833b	Message Number 8
		dw	TXT_ONETWO	;$8351	Message Number 9
		dw	TXT_ONEONLY	;$8367	Message Number A
		dw	TXT_PLAYER1	;$837c	Message Number B
		dw	TXT_PLAYER2	;$8388	Message Number C
		dw	TXT_READY	;$8394	Message Number D
		dw	TXT_OVER	;$839f	Message Number E
		dw	TXT_BONUS1	;$83ac	Message Number F
		dw	TXT_BONUS2	;$83c3	Message Number 10
		dw	TXT_BONUS3	;$83db	Message Number 11
		dw	TXT_CAPCOM	;$83f2	Message Number 12
		dw	TXT_COPY	;$83fc	Message Number 13
		dw	TXT_RIGHTS	;$840e	Message Number 14
		dw	TXT_PLAYERUP	;$8425	Message Number 15
		dw	TXT_COIN	;$8430	Message Number 16
		dw	TXT_1ST		;$843f	Message Number 17
		dw	TXT_2ND		;$8446	Message Number 18
		dw	TXT_3RD		;$844d	Message Number 19
		dw	TXT_4TH		;$8454	Message Number 1A
		dw	TXT_5TH		;$845b	Message Number 1B
		dw	TXT_6TH		;$8462	Message Number 1C
		dw	TXT_7TH		;$8469	Message Number 1D
		dw	TXT_GHI		;$8470	Message Number 1E
		dw	TXT_WXY		;$8477	Message Number 1F
		dw	TXT_AT		;$847e	Message Number 20
		dw	TXT_TIMER	;$8482	Message Number 21
		dw	TXT_DASHES	;$848e	Message Number 22
		dw	TXT_AT2		;$849d	Message Number 23
		dw	TXT_JKLM	;$84a1	Message Number 24
		dw	TXT_7A		;$84ab	Message Number 25
		dw	$84b5		; Points to "@" seems a errors or unused Message Number 26
		dw	TXT_CONGRATS	;$84b6	Message Number 27
		dw	TXT_1STDUTY	;$84cd	Message Number 28
		dw	TXT_CONGRATS2	;$84e9	Message Number 29
		dw	TXT_FINISHED	;$8500	Message Number 2A


CREDIT_TEXT:
TXT_CREDIT:	dw $D2A0 	; x=21,y=31
		db 0, "CREDIT 00@"
TXT_1UP:	dw $D09F 	; x=04,y=00
		db 6, "1UP@"
TXT_2UP:	dw $D33F 	; x=25,y=00
		db 6, "2UP@"
TXT_TOP:	dw $D19F 	; x=12,y=00
		db 6, "TOP_SCORE@"
TXT_RANKING:	dw $D133 	; x=09,y=12
		db 1, "RANKING BEST 7@"
TXT_SELECT:	dw $D0A8 	; x=05,y=23
		db 0, "SELECT 1 OR 2 PLAYERS@"
TXT_INSERT:	dw $D14D 	; x=10,y=18
		db 1, "INSERT COIN@"
TXT_FREE:	dw $D2A0 	; x=21,y=31
		db 0, "FREE PLAY@"
TXT_PUSH:	dw $D0EC 	; x=07,y=19
		db 0, "PUSH START BUTTON @"
TXT_ONETWO:	dw $D0EA 	; x=07,y=21
		db 0, "ONE OR TWO PLAYERS@"
TXT_ONEONLY:	dw $D0EA 	; x=07,y=21
		db 0, " ONE PLAYER ONLY @"
TXT_PLAYER1:	dw $D18F 	; x=12,y=16
		db 0, "PLAYER 1@"
TXT_PLAYER2:	dw $D18F 	; x=12,y=16
		db 0, "PLAYER 2@"
TXT_READY:	dw $D18D 	; x=12,y=18
		db 0, " READY @"
TXT_OVER:	dw $D18D 	; x=12,y=18
		db 0, "GAME OVER@"
TXT_BONUS1:	dw $D0EB 	; x=07,y=20
		db 0, "1ST BONUS 10000 PTS@"
TXT_BONUS2:	dw $D0E9 	; x=07,y=22
		db 0, "AND EVERY 100000 PTS@"
TXT_BONUS3:	dw $D0E9 	; x=07,y=22
		db 0, "AND EVERY 50000 PTS@"
TXT_CAPCOM:	dw $D1A3 	; x=13,y=28
		db 5, "CAPCOM@"
TXT_COPY:	dw $D122 	; x=09,y=29
		db 5, "COPYRIGHT 1985@"
TXT_RIGHTS:	dw $D0C1 	; x=06,y=30
		db 5, "ALL RIGHTS RESERVED@"
TXT_PLAYERUP:	dw $D1F5 	; x=15,y=10
		db 0, "PLAYER @"
TXT_COIN:	dw $D14D 	; x=10,y=18
		db 2, "INSERT COIN@"
TXT_1ST:	dw $D0B1 	; x=05,y=14
		db 0, "1ST@"
TXT_2ND:	dw $D0AF 	; x=05,y=16
		db 0, "2ND@"
TXT_3RD:	dw $D0AD 	; x=05,y=18
		db 0, "3RD@"
TXT_4TH:	dw $D0AB 	; x=05,y=20
		db 0, "4TH@"
TXT_5TH:	dw $D0A9 	; x=05,y=22
		db 0, "5TH@"
TXT_6TH:	dw $D0A7 	; x=05,y=24
		db 0, "6TH@"
TXT_7TH:	dw $D0A5 	; x=05,y=26
		db 0, "7TH@"
TXT_GHI: 	dw $D2E6 	; x=23,y=25
		db $40, "ghi@"
TXT_WXY: 	dw $D2E5 	; x=23,y=26
		db $40, "wxy@"
TXT_AT: 	dw CHARACTER_RAM 	; x=00,y=31
		db 0, "@"
TXT_TIMER: 	dw $D07C 	; x=03,y=03
		db 1, "TIMER   @"
TXT_DASHES: 	dw $D179 	; x=11,y=06
		db 5, "..........",$7e,"@"
TXT_AT2: 	dw CHARACTER_RAM 	; x=00,y=31
		db 0, "@"
TXT_JKLM: 	dw $D088 	; x=04,y=23
		db $40, "jklmno@"
TXT_7A: 	dw $D087 	; x=04,y=24
		db $40, $7a,$7b,$7c,$7d,$7e,$7f,"@@"
TXT_CONGRATS: 	dw $D096 	; x=04,y=09
		db 0, "     CONGRATULATION@"
TXT_1STDUTY: 	dw $D094 	; x=04,y=11
		db 0, "YOUR FIRST DUTY FINISHED@"
TXT_CONGRATS2: 	dw $D096 	; x=04,y=09
		db 0, "     CONGRATULATION@"
TXT_FINISHED: 	dw $D094 	; x=04,y=11
		db 0, "YOUR EVERY DUTY FINISHED@"

851C: 3A 00 E0    ld   a,(GAME_STATUS1)
851F: 3D          dec  a
8520: C8          ret  z
8521: 21 91 EE    ld   hl,PLAYER1_SCORE	; Player 1
8524: 3A 19 E0    ld   a,(PLAYER_UP)
8527: E6 01       and  $01
8529: 28 03       jr   z,$852E
852B: 21 94 EE    ld   hl,PLAYER2_SCORE	; Player 2
852E: 22 A6 E0    ld   (CURRENT_SCORE),hl	; Current player score
8531: CD 3E 85    call UPDATE_SCORE
8534: CD 5B 85    call $855B
8537: CD 82 85    call $8582
853A: CD D0 85    call $85D0
853D: C9          ret

UPDATE_SCORE:
853E: 21 DB 85    ld   hl,SCORE_POINTS_TABLE
8541: 3A 84 ED    ld   a,(ACTION_NUMBER)	; Acutally here it's the value to add number.
8544: EF          rst	INDEX_ED_AT_2A_PLUS_HL
8545: 2A A6 E0    ld   hl,(CURRENT_SCORE)
8548: 2C          inc  l
8549: 2C          inc  l
854A: 7E          ld   a,(hl)
854B: 83          add  a,e
854C: 27          daa
854D: 77          ld   (hl),a
854E: 2B          dec  hl
854F: 7E          ld   a,(hl)
8550: 8A          adc  a,d
8551: 27          daa
8552: 77          ld   (hl),a
8553: D0          ret  nc
8554: 2B          dec  hl
8555: 7E          ld   a,(hl)
8556: C6 01       add  a,$01
8558: 27          daa
8559: 77          ld   (hl),a
855A: C9          ret

855B: 2A A6 E0    ld   hl,(CURRENT_SCORE)
855E: 11 97 EE    ld   de,HI_SCORE
8561: 1A          ld   a,(de)
8562: BE          cp   (hl)
8563: 38 0F       jr   c,$8574
8565: C0          ret  nz
8566: 23          inc  hl
8567: 13          inc  de
8568: 1A          ld   a,(de)
8569: BE          cp   (hl)
856A: 38 08       jr   c,$8574
856C: C0          ret  nz
856D: 23          inc  hl
856E: 13          inc  de
856F: 1A          ld   a,(de)
8570: BE          cp   (hl)
8571: 38 01       jr   c,$8574
8573: C0          ret  nz
8574: 01 03 00    ld   bc,$0003
8577: 2A A6 E0    ld   hl,(CURRENT_SCORE)
857A: 11 97 EE    ld   de,HI_SCORE
857D: ED B0       ldir
857F: C3 DC 9C    jp   SHOW_HIGH_SCORE
8582: 2A A6 E0    ld   hl,(CURRENT_SCORE)
8585: 11 A5 ED    ld   de,$EDA5
8588: 1A          ld   a,(de)
8589: BE          cp   (hl)
858A: 38 0F       jr   c,$859B
858C: C0          ret  nz
858D: 23          inc  hl
858E: 13          inc  de
858F: 1A          ld   a,(de)
8590: BE          cp   (hl)
8591: 38 08       jr   c,$859B
8593: C0          ret  nz
8594: 23          inc  hl
8595: 13          inc  de
8596: 1A          ld   a,(de)
8597: BE          cp   (hl)
8598: 38 01       jr   c,$859B
859A: C0          ret  nz
859B: 21 A0 ED    ld   hl,PLAYER_LIVES
859E: 34          inc  (hl)
859F: CD 83 81    call SHOW_LIVES
85A2: CD B6 86    call SFX_EXTRALIFE
85A5: ED 5B A5 ED ld   de,($EDA5)
85A9: 7B          ld   a,e
85AA: 5A          ld   e,d
85AB: 57          ld   d,a
85AC: 3A 28 E0    ld   a,(IS_BONUS_BITS)
85AF: 6F          ld   l,a
85B0: 26 00       ld   h,$00
85B2: 29          add  hl,hl
85B3: 29          add  hl,hl
85B4: 29          add  hl,hl
85B5: 29          add  hl,hl
85B6: 7B          ld   a,e
85B7: 85          add  a,l
85B8: 27          daa
85B9: 6F          ld   l,a
85BA: 7A          ld   a,d
85BB: 8C          adc  a,h
85BC: 27          daa
85BD: 67          ld   h,a
85BE: E6 F0       and  $F0
85C0: 20 09       jr   nz,$85CB
85C2: 7C          ld   a,h
85C3: 32 A5 ED    ld   ($EDA5),a
85C6: 7D          ld   a,l
85C7: 32 A6 ED    ld   ($EDA6),a
85CA: C9          ret
85CB: 21 90 99    ld   hl,$9990
85CE: 18 F2       jr   $85C2
85D0: 3A 19 E0    ld   a,(PLAYER_UP)
85D3: E6 01       and  $01
85D5: CA B3 9C    jp   z,SHOW_PLAYER_SCORE
85D8: C3 C8 9C    jp   SHOW_PLAYER2_SCORE


SCORE_POINTS_TABLE:
		dw      $0005   ; Score Points 0
		dw      $0010   ; Score Points 1
		dw      $0020   ; Score Points 2
		dw      $0030   ; Score Points 3
		dw      $0040   ; Score Points 4
		dw      $0050   ; Score Points 5
		dw      $0060   ; Score Points 6
		dw      $0080   ; Score Points 7
		dw      $0100   ; Score Points 8
		dw      $0150   ; Score Points 9
		dw      $0200   ; Score Points A
		dw      $0250   ; Score Points B
		dw      $0300   ; Score Points C
		dw      $0350   ; Score Points D
		dw      $0400   ; Score Points E
		dw      $0450   ; Score Points F
		dw      $0500   ; Score Points 10
		dw      $0800   ; Score Points 11
		dw      $1000   ; Score Points 12
		dw      $2000   ; Score Points 13
		dw      $5000   ; Score Points 14
		dw      $3000   ; Score Points 15

		; Display the Commando character graphic oN attract screens
SHOW_COMMANDO:
8607: 21 78 D0    ld   hl,$D078	; x=03, y=07
860A: 16 00       ld   d,$00	; starting value of chracter
860C: 1E C8       ld   e,$C8	; colour RAM and hence the character bank.
860E: 06 04       ld   b,$04	; height of plot so 4 characters high
8610: 0E 10       ld   c,$10	; and width across so here we got 16 for this chunk
8612: CD 21 86    call CHARACTER_BLOCK	; plot to character map
8615: 16 40       ld   d,$40	; starting here
8617: 1E C8       ld   e,$C8
8619: 06 04       ld   b,$04
861B: 0E 09       ld   c,$09
861D: CD 21 86    call CHARACTER_BLOCK
8620: C9          ret

		; Print graphic images to character front plane ie Commando or lives and grenades.
		; Entry de is screen destination
		; d is starting value it's an incremending character number
		; B is height in characters
		; C is the width in characters
CHARACTER_BLOCK:
8621: C5          push bc
8622: D5          push de
8623: E5          push hl
8624: 7A          ld   a,d
8625: 77          ld   (hl),a
8626: CB D4       set  2,h
8628: 73          ld   (hl),e
8629: CB 94       res  2,h
862B: 2B          dec  hl
862C: C6 10       add  a,$10
862E: 10 F5       djnz $8625
8630: E1          pop  hl
8631: 11 20 00    ld   de,$0020
8634: 19          add  hl,de
8635: D1          pop  de
8636: 14          inc  d
8637: C1          pop  bc
8638: 0D          dec  c
8639: C8          ret  z
863A: C3 21 86    jp   CHARACTER_BLOCK

			; SFX Table called from everywhere, this just loads up A register with sound number, and then dispatches it.
			; Personally I think they could of used a RST command, and just the next byte as the sound number, but then again it works!
SFX_STOP_SFX:
863D: 3E 00       ld   a,$00
863F: C3 17 87    jp   INSERT_AUDIO_FX
SFX_MORTAR:
8642: 3E 02       ld   a,$02	; Mortar launcher
8644: C3 17 87    jp   INSERT_AUDIO_FX
SFX_BLEEP:
8647: 3E 03       ld   a,$03	; Joe firing and text printer
8649: C3 17 87    jp   INSERT_AUDIO_FX
SFX_BULLET:
864C: 3E 04       ld   a,$04   ; enemy rifle. Joe uses $8647
864E: C3 17 87    jp   INSERT_AUDIO_FX
SFX_BULLET_HIT:
8651: 3E 05       ld   a,$05	; Bullet hits object
8653: C3 17 87    jp   INSERT_AUDIO_FX
SFX_GRENADE:
8656: 3E 06       ld   a,$06	; Launch grenade sound
8658: C3 17 87    jp   INSERT_AUDIO_FX
SFX_EXPLODE:
865B: 3E 07       ld   a,$07
865D: C3 17 87    jp   INSERT_AUDIO_FX
SFX_EXPLODE_VEHICLE:
8660: 3E 08       ld   a,$08	; Explosion of truck or car bike etc after grenade destroyed it.
8662: C3 17 87    jp   INSERT_AUDIO_FX
SFX_EXPLODE_HUT:
8665: 3E 09       ld   a,$09	; Explode grenade onto the concrete hut and crack it or blow it away
8667: C3 17 87    jp   INSERT_AUDIO_FX
SFX_CLUSTER:
866A: 3E 0A       ld   a,$0A
866C: C3 17 87    jp   INSERT_AUDIO_FX
SFX_VEHICLE:
866F: 3E 0B       ld   a,$0B	; Vehicle coming down sound
8671: C3 17 87    jp   INSERT_AUDIO_FX
SFX_RETURN:
8674: C9          ret	; Answers on a postcard why they have this as a call?
8675: 3E 0C       ld   a,$0C	; Unused I think maybe above was the original sound but put as a ret to not use
8677: C3 17 87    jp   INSERT_AUDIO_FX
SFX_BIKER_OFF:
867A: 3E 0D       ld   a,$0D	; Motorbike drives away from bridge. (bless that hairy biker he will be missed)
867C: C3 17 87    jp   INSERT_AUDIO_FX
SFX_FLUSH:
867F: 3E 0E       ld   a,$0E	; clear vehicle slot $4660
8681: C3 17 87    jp   INSERT_AUDIO_FX
SFX_HELI_ARRIVE:
8684: 3E 0F       ld   a,$0F	; Helicopter arrive and land.
8686: C3 17 87    jp   INSERT_AUDIO_FX
SFX_HELI_LAND:
8689: 3E 10       ld   a,$10	; Helicopter landing called after arrive
868B: C3 17 87    jp   INSERT_AUDIO_FX
SFX_HELI_LIFT:
868E: 3E 11       ld   a,$11	; Helicopter rise up from dropping off our man of action
8690: C3 17 87    jp   INSERT_AUDIO_FX
SFX_HELI_RIDE:
8693: 3E 12       ld   a,$12	; After completion mission the long heli ride sound effect
8695: C3 17 87    jp   INSERT_AUDIO_FX
SFX_KILL:
8698: 3E 14       ld   a,$14	; Killed enemy
869A: C3 17 87    jp   INSERT_AUDIO_FX
SFX_SIREN:
869D: 3E 15       ld   a,$15	; Siren Sound
869F: C3 17 87    jp   INSERT_AUDIO_FX
SFX_STOP_SIREN:
86A2: 3E 16       ld   a,$16
86A4: C3 17 87    jp   INSERT_AUDIO_FX
SFX_AMMO:
86A7: 3E 18       ld   a,$18	; Ammo Pickup sound yah!
86A9: C3 17 87    jp   INSERT_AUDIO_FX
SFX_FLUSH1:
86AC: 3E 19       ld   a,$19	; this stops the SFX below extra life or credt. Assume it's a channel
86AE: C3 17 87    jp   INSERT_AUDIO_FX
SFX_CREDIT:
86B1: 3E 1A       ld   a,$1A	; Insert Credit
86B3: C3 17 87    jp   INSERT_AUDIO_FX
SFX_EXTRALIFE:
86B6: 3E 1B       ld   a,$1B	; Extra Life sound
86B8: C3 17 87    jp   INSERT_AUDIO_FX
SFX_STOP_MUS:
86BB: 3E 2D       ld   a,$2D
86BD: C3 17 87    jp   INSERT_AUDIO_FX
SFX_INTRO:
86C0: 3E 20       ld   a,$20	; Short intro start jingle
86C2: CD 17 87    call INSERT_AUDIO_FX
86C5: 3E 21       ld   a,$21	; Then follow on with main looping track sound
86C7: C3 17 87    jp   INSERT_AUDIO_FX
SFX_INTRO_ON:
86CA: 3E 22       ld   a,$22	; Short intro where you've are onto another level
86CC: CD 17 87    call INSERT_AUDIO_FX
86CF: 3E 21       ld   a,$21	; As INTRO above carry on with looping track
86D1: C3 17 87    jp   INSERT_AUDIO_FX
SFX_GAMELOOP:
86D4: 3E 21       ld   a,$21	; As INTRO above carry on with looping track
86D6: C3 17 87    jp   INSERT_AUDIO_FX
SFX_RUMBLE:
86D9: 3E 23       ld   a,$23	; Reached end of Area and all the Enemies come out for a bashing
86DB: C3 17 87    jp   INSERT_AUDIO_FX
SFX_AREA4PLUS:
86DE: 3E 2C       ld   a,$2C	; Background in game music as you move past Area3
86E0: C3 17 87    jp   INSERT_AUDIO_FX
SFX_MISSION2:
86E3: 3E 24       ld   a,$24
86E5: C3 17 87    jp   INSERT_AUDIO_FX
SFX_CLEARED:
86E8: 3E 25       ld   a,$25
86EA: C3 17 87    jp   INSERT_AUDIO_FX
SFX_HIGHSCORE:
86ED: 3E 26       ld   a,$26	; mission helicopter cue at $0965 (legacy label)
86EF: C3 17 87    jp   INSERT_AUDIO_FX
SFX_GAMEOVER:
86F2: 3E 27       ld   a,$27	; End of game
86F4: C3 17 87    jp   INSERT_AUDIO_FX
SFX_INTOHIGH:
86F7: 3E 28       ld   a,$28	; Enter Name into the high score table
86F9: C3 17 87    jp   INSERT_AUDIO_FX
SFX_TOPSCORE:
86FC: 3E 29       ld   a,$29
86FE: C3 17 87    jp   INSERT_AUDIO_FX

SFX_AFTERHIGH:
8701: 3E 2A       ld   a,$2A	; After high score entry, you get a you're great jingle
8703: C3 17 87    jp   INSERT_AUDIO_FX
SFX_KILLED:
8706: 3E 2B       ld   a,$2B	; You just been killed
8708: C3 17 87    jp   INSERT_AUDIO_FX
870B: C9          ret

870C: 21 04 C8    ld   hl,$C804	; looks like a latch to the audio
870F: CB 96       res  2,(hl)	; clear the bit
8711: CB D6       set  2,(hl)	; set the bit
8713: 00          nop	; wait a bit
8714: CB 96       res  2,(hl)	; reclear the bit
8716: C9          ret

		; This injects a sound fx into a rotating table so sounds can buffer around.
		; The pointers are updated and go in a circular buffer around $40 - $60 offset
INSERT_AUDIO_FX:

; Enqueue a sound command. $8727 services the queue and $0399 writes the latch for the sound CPU.
8717: 2A 86 ED    ld   hl,(AUDIO_POINTER_NEXT)
871A: 77          ld   (hl),a	; sound number
871B: 23          inc  hl	; Advance pointer
871C: 7D          ld   a,l	; Check up to $5f
871D: FE 60       cp   $60
871F: 38 02       jr   c,$8723	; less than this then happy days
8721: 2E 40       ld   l,$40	; set back to $40
8723: 22 86 ED    ld   (AUDIO_POINTER_NEXT),hl	; Update pointer value
8726: C9          ret

PROCESS_BUFFER_SFX:
8727: 0E FF       ld   c,$FF	; Kill SFX after used
8729: 2A 88 ED    ld   hl,(AUDIO_POINTER_NOW)	; Get buffer pointer
872C: 7E          ld   a,(hl)	; Load the SFX Code value
872D: 3C          inc  a	; Advance by 1
872E: 28 0C       jr   z,$873C	; if zero means contents was $FF
8730: 3D          dec  a	; keep value as original
8731: 4F          ld   c,a	; save to temp
8732: 36 FF       ld   (hl),$FF	; clear
8734: 23          inc  hl	; advance pointER
8735: 7D          ld   a,l	; get low byte
8736: FE 60       cp   $60	; up to $5F
8738: 38 02       jr   c,$873C	; not yet
873A: 2E 40       ld   l,$40	; otherwise set back to $40
873C: 22 88 ED    ld   (AUDIO_POINTER_NOW),hl	; save new pointer
873F: 79          ld   a,c	; get back value
8740: 32 3A E0    ld   (SOUND_CODE),a	; Send audio to hardware listen baby it's magic
8743: C9          ret

8744: DD 36 16 00 ld   (ix+$16),$00
8748: 3A A9 ED    ld   a,(AREAS_COMPLETED)
874B: E6 03       and  $03
874D: FE 03       cp   $03
874F: 28 5D       jr   z,$87AE
8751: CD 5B 87    call $875B
8754: DD 36 13 00 ld   (ix+ITEM_TYPE),$00
8758: C3 B1 8C    jp   $8CB1

; Signal the gate, centre Joe at sprite X=$80, then walk up to $D0 or $A0 for a mission exit.
875B: 3E 01       ld   a,$01
875D: 32 94 E0    ld   ($E094),a
8760: DD 7E 1A    ld   a,(ix+TABLE_SPRITE_QTY)
8763: 3D          dec  a
8764: 28 1E       jr   z,$8784
8766: 06 D0       ld   b,$D0
8768: 3A A9 ED    ld   a,(AREAS_COMPLETED)
876B: E6 03       and  $03
876D: FE 03       cp   $03
876F: 20 02       jr   nz,$8773
8771: 06 A0       ld   b,$A0
8773: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
8776: B8          cp   b
8777: 30 2E       jr   nc,$87A7
8779: DD 36 02 40 ld   (ix+$02),$40
877D: DD 34 05    inc  (ix+TABLE_Y_coord)
8780: DD 34 09    inc  (ix+TABLE_new_Y_high)
8783: C9          ret
8784: DD 7E 03    ld   a,(ix+TABLE_X_coord)
8787: FE 80       cp   $80
8789: 28 18       jr   z,$87A3
878B: 30 0B       jr   nc,$8798
878D: DD 36 02 00 ld   (ix+$02),$00
8791: DD 34 03    inc  (ix+TABLE_X_coord)
8794: DD 34 07    inc  (ix+TABLE_new_X_high)
8797: C9          ret
8798: DD 36 02 80 ld   (ix+$02),$80
879C: DD 35 03    dec  (ix+TABLE_X_coord)
879F: DD 35 07    dec  (ix+TABLE_new_X_high)
87A2: C9          ret
87A3: DD 34 1A    inc  (ix+TABLE_SPRITE_QTY)
87A6: C9          ret
87A7: E1          pop  hl
87A8: 3E A0       ld   a,$A0
87AA: 32 A1 E0    ld   (COMPLETED_AREA_TIMER),a
87AD: C9          ret
87AE: DD 7E 1C    ld   a,(ix+$1c)
87B1: A7          and  a
87B2: 28 06       jr   z,$87BA
87B4: DD 35 1C    dec  (ix+$1c)
87B7: CC D5 87    call z,$87D5
87BA: DD 7E 1A    ld   a,(ix+TABLE_SPRITE_QTY)
87BD: FE 03       cp   $03
87BF: 38 17       jr   c,$87D8
87C1: 3A 02 E0    ld   a,(FRAME_SYNC)
87C4: E6 01       and  $01
87C6: CA 3C 88    jp   z,$883C
87C9: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
87CC: C2 3C 88    jp   nz,$883C
87CF: 3E 01       ld   a,$01
87D1: 32 A1 E0    ld   (COMPLETED_AREA_TIMER),a
87D4: C9          ret
87D5: C3 BB 86    jp   SFX_STOP_MUS
87D8: CD 51 87    call $8751
87DB: 3A A1 E0    ld   a,(COMPLETED_AREA_TIMER)
87DE: A7          and  a
87DF: C8          ret  z
87E0: 3E 00       ld   a,$00
87E2: 32 A1 E0    ld   (COMPLETED_AREA_TIMER),a
87E5: CD 6A 86    call SFX_CLUSTER
87E8: 3E 5A       ld   a,$5A
87EA: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
87ED: DD 36 1A 03 ld   (ix+TABLE_SPRITE_QTY),$03
87F1: FD 21 D8 FE ld   iy,HW_SPRITE_54
87F5: 11 10 00    ld   de,$0010
87F8: 21 32 88    ld   hl,WINDOW_ANCHORS
87FB: 06 05       ld   b,$05
87FD: 7E          ld   a,(hl)
87FE: 23          inc  hl
87FF: FD 77 02    ld   (iy+sprite_x),a
8802: FD 77 0A    ld   (iy+sprite3_x),a
8805: C6 10       add  a,$10
8807: FD 77 06    ld   (iy+sprite2_x),a
880A: FD 77 0E    ld   (iy+sprite4_x),a
880D: 7E          ld   a,(hl)
880E: 23          inc  hl
880F: FD 77 03    ld   (iy+sprite_y),a
8812: FD 77 07    ld   (iy+sprite2_y),a
8815: C6 10       add  a,$10
8817: FD 77 0B    ld   (iy+sprite3_y),a
881A: FD 77 0F    ld   (iy+sprite4_y),a
881D: FD 36 01 80 ld   (iy+sprite_flags),$80
8821: FD 36 05 80 ld   (iy+sprite2_flags),$80
8825: FD 36 09 80 ld   (iy+sprite3_flags),$80
8829: FD 36 0D 80 ld   (iy+sprite4_flags),$80
882D: FD 19       add  iy,de
882F: 10 CC       djnz $87FD
8831: C9          ret


; Mission exits in Areas 4 and 8. $87F1 builds five 2 x 2 sprite groups.
WINDOW_ANCHORS:
8832:   db  $50,$E0   ; X,Y
8834:   db  $70,$E0
8836:   db  $90,$E0
8838:   db  $30,$A0
883A:   db  $B4,$A0

883C: FD 21 D8 FE ld   iy,HW_SPRITE_54
8840: 3A 02 E0    ld   a,(FRAME_SYNC)
8843: 0F          rrca
8844: E6 03       and  $03
8846: 87          add  a,a
8847: 87          add  a,a
8848: 21 96 88    ld   hl,WINDOW_FLAMES	; Sprite number table lookup
884B: DF          rst	ADD_A_TO_HL
884C: 06 04       ld   b,$04
884E: 11 04 00    ld   de,$0004	; Next sprite add offset
8851: 4E          ld   c,(hl)
8852: 23          inc  hl
8853: FD 7E 00    ld   a,(iy+sprite_number)
8856: 3C          inc  a
8857: 28 16       jr   z,$886F
8859: FD 71 00    ld   (iy+sprite_number),c
885C: FD 71 10    ld   (iy+$10),c
885F: FD 71 20    ld   (iy+$20),c
8862: FD 71 30    ld   (iy+$30),c
8865: FD 71 40    ld   (iy+$40),c
8868: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
886B: A7          and  a
886C: C4 74 88    call nz,$8874	; if screen is scrolling still
886F: FD 19       add  iy,de	; advance sprite pointer
8871: 10 DE       djnz $8851
8873: C9          ret

8874: FD 35 03    dec  (iy+$03)	; move all 5 sprites at same time
8877: FD 35 13    dec  (iy+$13)
887A: FD 35 23    dec  (iy+$23)
887D: FD 35 33    dec  (iy+$33)
8880: FD 35 43    dec  (iy+$43)
8883: C0          ret  nz
8884: 3E FF       ld   a,$FF	; if this goes off screen kill the sprite
8886: FD 77 00    ld   (iy+sprite_number),a
8889: FD 77 10    ld   (iy+$10),a
888C: FD 77 20    ld   (iy+$20),a
888F: FD 77 30    ld   (iy+$30),a
8892: FD 77 40    ld   (iy+$40),a
8895: C9          ret



; Four frames of four sprite codes, bank $200. ($8840 uses frame counter >> 1) & 3.
WINDOW_FLAMES:
8896:   db  $38,$39,$30,$31
889A:   db  $3A,$3B,$32,$33
889E:   db  $3C,$3D,$34,$35
88A2:   db  $3A,$3B,$32,$33

88A6: DD 21 00 E1 ld   ix,PLAYER_DATA
88AA: FD 21 38 FF ld   iy,PLAYER_SPRITE
88AE: DD 7E 00    ld   a,(ix+TABLE_STATUS)
88B1: FE FE       cp   $FE
88B3: C8          ret  z
88B4: DD 36 16 00 ld   (ix+$16),$00
88B8: DD 36 13 00 ld   (ix+ITEM_TYPE),$00
88BC: CD B1 8C    call $8CB1
88BF: 0E 00       ld   c,$00
88C1: CD D0 88    call $88D0
88C4: CD EA 88    call $88EA
88C7: 79          ld   a,c
88C8: FE 03       cp   $03
88CA: C0          ret  nz
88CB: DD 36 00 FE ld   (ix+TABLE_STATUS),$FE
88CF: C9          ret
88D0: DD 7E 03    ld   a,(ix+TABLE_X_coord)
88D3: FE 78       cp   $78
88D5: 28 10       jr   z,$88E7
88D7: 30 07       jr   nc,$88E0
88D9: DD 34 03    inc  (ix+TABLE_X_coord)
88DC: DD 34 07    inc  (ix+TABLE_new_X_high)
88DF: C9          ret
88E0: DD 35 03    dec  (ix+TABLE_X_coord)
88E3: DD 35 07    dec  (ix+TABLE_new_X_high)
88E6: C9          ret
88E7: 0E 01       ld   c,$01
88E9: C9          ret
88EA: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
88ED: FE 68       cp   $68
88EF: 28 10       jr   z,$8901
88F1: 30 07       jr   nc,$88FA
88F3: DD 34 05    inc  (ix+TABLE_Y_coord)
88F6: DD 34 09    inc  (ix+TABLE_new_Y_high)
88F9: C9          ret
88FA: DD 35 05    dec  (ix+TABLE_Y_coord)
88FD: DD 35 09    dec  (ix+TABLE_new_Y_high)
8900: C9          ret
8901: 79          ld   a,c
8902: C6 02       add  a,$02
8904: 4F          ld   c,a
8905: C9          ret
8906: CD 0C 89    call $890C
8909: C3 7F 86    jp   SFX_FLUSH
890C: 21 2B 89    ld   hl,$892B
890F: 11 00 E1    ld   de,PLAYER_DATA
8912: 01 0E 00    ld   bc,$000E
8915: ED B0       ldir
8917: DD 21 00 E1 ld   ix,PLAYER_DATA
891B: FD 21 38 FF ld   iy,PLAYER_SPRITE
891F: DD 36 1A 00 ld   (ix+TABLE_SPRITE_QTY),$00
8923: DD 36 13 00 ld   (ix+ITEM_TYPE),$00
8927: CD B1 8C    call $8CB1
892A: C9          ret

; Exactly 14 bytes copied by LDIR at $8915 to $E100. Includes coordinates and proposed coordinates.
JOE_INITIAL_STATE:
892B:   db  $FF,$40,$40,$79,$00,$37,$00   ; status, heading fields, X hi/lo, Y hi/lo
8932:   db  $79,$00,$37,$00,$00,$00,$40   ; next X/Y and motion fields

8939: DD 21 00 E1 ld   ix,PLAYER_DATA
893D: FD 21 38 FF ld   iy,PLAYER_SPRITE
8941: DD 7E 00    ld   a,(ix+TABLE_STATUS)
8944: A7          and  a
8945: C8          ret  z
8946: DD 7E 1A    ld   a,(ix+TABLE_SPRITE_QTY)
8949: A7          and  a
894A: C2 44 87    jp   nz,$8744
894D: DD 7E 00    ld   a,(ix+TABLE_STATUS)
8950: 3C          inc  a
8951: 28 02       jr   z,$8955
8953: 18 25       jr   $897A
8955: DD 7E 1A    ld   a,(ix+TABLE_SPRITE_QTY)
8958: A7          and  a
8959: C2 44 87    jp   nz,$8744
895C: DD 36 13 00 ld   (ix+ITEM_TYPE),$00
8960: 21 00 00    ld   hl,$0000
8963: 22 57 E0    ld   ($E057),hl
8966: DD 7E 16    ld   a,(ix+$16)
8969: A7          and  a
896A: C4 9A 8A    call nz,$8A9A
896D: CD C9 8A    call $8AC9
8970: CD 3B 8B    call $8B3B
8973: CD CF 8B    call $8BCF
8976: CD B1 8C    call $8CB1
8979: C9          ret
897A: 21 00 00    ld   hl,$0000
897D: 22 57 E0    ld   ($E057),hl
8980: DD 7E 00    ld   a,(ix+TABLE_STATUS)
8983: FE 3F       cp   $3F
8985: D2 42 8A    jp   nc,$8A42
8988: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
898B: A7          and  a
898C: CA 66 8A    jp   z,$8A66
898F: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
8992: DD 7E 1B    ld   a,(ix+$1b)
8995: A7          and  a
8996: 20 17       jr   nz,$89AF
8998: 21 7B 8A    ld   hl,$8A7B
899B: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
899E: 0F          rrca
899F: 0F          rrca
89A0: 0F          rrca
89A1: E6 07       and  $07
89A3: EF          rst	INDEX_ED_AT_2A_PLUS_HL
89A4: EB          ex   de,hl
89A5: 7E          ld   a,(hl)
89A6: DD 77 1E    ld   (ix+$1e),a
89A9: 23          inc  hl
89AA: 0E 00       ld   c,$00
89AC: C3 C2 8D    jp   $8DC2

89AF: DD CB 1B 4E bit  1,(ix+$1b)
89B3: 20 33       jr   nz,$89E8
89B5: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
89B8: FE 20       cp   $20
89BA: 38 2C       jr   c,$89E8
89BC: DD 7E 01    ld   a,(ix+$01)
89BF: C6 08       add  a,$08
89C1: 21 73 8B    ld   hl,$8B73
89C4: 07          rlca
89C5: 07          rlca
89C6: 07          rlca
89C7: E6 07       and  $07
89C9: 87          add  a,a
89CA: EF          rst	INDEX_ED_AT_2A_PLUS_HL
89CB: 4E          ld   c,(hl)
89CC: 23          inc  hl
89CD: 46          ld   b,(hl)
89CE: DD 66 03    ld   h,(ix+TABLE_X_coord)
89D1: DD 6E 04    ld   l,(ix+TABLE_X_low)
89D4: 19          add  hl,de
89D5: DD 74 03    ld   (ix+TABLE_X_coord),h
89D8: DD 75 04    ld   (ix+TABLE_X_low),l
89DB: DD 66 05    ld   h,(ix+TABLE_Y_coord)
89DE: DD 6E 06    ld   l,(ix+TABLE_Y_low)
89E1: 09          add  hl,bc
89E2: DD 74 05    ld   (ix+TABLE_Y_coord),h
89E5: DD 75 06    ld   (ix+TABLE_Y_low),l
89E8: 21 08 8A    ld   hl,$8A08
89EB: DD CB 1B 4E bit  1,(ix+$1b)
89EF: 28 03       jr   z,$89F4
89F1: 21 25 8A    ld   hl,$8A25
89F4: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
89F7: 0F          rrca
89F8: 0F          rrca
89F9: 0F          rrca
89FA: E6 07       and  $07
89FC: EF          rst	INDEX_ED_AT_2A_PLUS_HL
89FD: 1A          ld   a,(de)
89FE: DD 77 1E    ld   (ix+$1e),a
8A01: 13          inc  de
8A02: 0E 00       ld   c,$00
8A04: EB          ex   de,hl
8A05: C3 C2 8D    jp   $8DC2


; Five countdown pointers. Layout zero needs only two sprite codes. Shared poses are intentional.
JOE_WATER:
8A08:   dw  $8A21,$8A1D,$8A19,$8A15,$8A12   ; index = countdown >> 3
8A12:   db  $00,$34,$3C   ; layout and codes
8A15:   db  $01,$FF,$35,$36   ; layout and codes
8A19:   db  $02,$FF,$FF,$3D   ; layout and codes
8A1D:   db  $02,$FF,$FF,$3E   ; layout and codes
8A21:   db  $02,$FF,$FF,$BD   ; layout and codes


; Five countdown pointers. Layout zero needs only two sprite codes. Shared poses are intentional.
JOE_PIT:
8A25:   dw  $8A3E,$8A3A,$8A36,$8A32,$8A2F   ; index = countdown >> 3
8A2F:   db  $00,$75,$7D   ; layout and codes
8A32:   db  $01,$FF,$76,$77   ; layout and codes
8A36:   db  $02,$FF,$FF,$7E   ; layout and codes
8A3A:   db  $02,$FF,$FF,$7F   ; layout and codes
8A3E:   db  $02,$FF,$FF,$FF   ; layout and codes


; Stop music, stop effects, clear vehicle slot, then death: $2D, $00, $0E, $2B.
8A42: CD BB 86    call SFX_STOP_MUS
8A45: CD 3D 86    call SFX_STOP_SFX
8A48: CD 7F 86    call SFX_FLUSH
8A4B: CD 06 87    call SFX_KILLED
8A4E: DD 7E 1B    ld   a,(ix+$1b)
8A51: A7          and  a
8A52: 20 09       jr   nz,$8A5D
8A54: DD 36 00 1E ld   (ix+TABLE_STATUS),$1E
8A58: DD 36 15 28 ld   (ix+TABLE_COUNTDOWN),$28
8A5C: C9          ret

8A5D: DD 36 00 1E ld   (ix+TABLE_STATUS),$1E
8A61: DD 36 15 28 ld   (ix+TABLE_COUNTDOWN),$28
8A65: C9          ret

8A66: DD 35 00    dec  (ix+TABLE_STATUS)
8A69: C0          ret  nz
8A6A: FD 36 02 00 ld   (iy+sprite_x),$00
8A6E: FD 36 06 00 ld   (iy+sprite2_x),$00
8A72: FD 36 0A 00 ld   (iy+sprite3_x),$00
8A76: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
8A7A: C9          ret


; Five countdown pointers. Layout zero needs only two sprite codes. Shared poses are intentional.
JOE_HIT:
8A7B:   dw  $8A8D,$8A8D,$8A8D,$8A89,$8A85   ; index = countdown >> 3
8A85:   db  $02,$38,$39,$3A   ; layout and codes
8A89:   db  $02,$30,$31,$32   ; layout and codes
8A8D:   db  $00,$33,$3B   ; layout and codes

8A90: CD 02 93    call $9302
8A93: DD 36 13 00 ld   (ix+ITEM_TYPE),$00
8A97: C3 B1 8C    jp   $8CB1

8A9A: DD 35 16    dec  (ix+$16)	; Countdown this include grenade status
8A9D: CA 90 8A    jp   z,$8A90
8AA0: DD 7E 16    ld   a,(ix+$16)
8AA3: 0F          rrca
8AA4: E6 03       and  $03
8AA6: 21 B5 8A    ld   hl,$8AB5
8AA9: EF          rst	INDEX_ED_AT_2A_PLUS_HL
8AAA: EB          ex   de,hl
8AAB: 0E 00       ld   c,$00
8AAD: 7E          ld   a,(hl)
8AAE: DD 77 1E    ld   (ix+$1e),a
8AB1: 23          inc  hl
8AB2: C3 C2 8D    jp   $8DC2

8AB5: 		dw	$8abd	; Table 0
		dw	$8ac5	; Table 1
		dw	$8ac1	; Table 2
		dw	$8ac5	; Table 3

8ABD:		db	$01, $c1, $c9, $ca
8ac1:		db	$00, $cb, $c8, $00
8ac5:		db	$01, $c0, $c2, $c3

8AC9: CD 52 8E    call $8E52
8ACC: E6 0F       and  $0F
8ACE: 28 57       jr   z,$8B27
8AD0: DD 46 01    ld   b,(ix+$01)
8AD3: DD 70 11    ld   (ix+$11),b
8AD6: 21 30 8B    ld   hl,$8B30
8AD9: E7          rst	INDEX_A_PLUS_HL
8ADA: DD 77 01    ld   (ix+$01),a
8ADD: B8          cp   b
8ADE: 28 03       jr   z,$8AE3
8AE0: CD 0B 8B    call $8B0B
8AE3: DD 7E 02    ld   a,(ix+$02)
8AE6: DD BE 01    cp   (ix+$01)
8AE9: C8          ret  z
8AEA: 67          ld   h,a
8AEB: DD 6E 19    ld   l,(ix+$19)
8AEE: DD 56 17    ld   d,(ix+$17)
8AF1: DD 5E 18    ld   e,(ix+$18)
8AF4: 19          add  hl,de
8AF5: DD 74 02    ld   (ix+$02),h
8AF8: DD 75 19    ld   (ix+$19),l
8AFB: 7C          ld   a,h
8AFC: DD 96 01    sub  (ix+$01)
8AFF: C6 05       add  a,$05
8B01: FE 0B       cp   $0B
8B03: D0          ret  nc
8B04: DD 7E 01    ld   a,(ix+$01)
8B07: DD 77 02    ld   (ix+$02),a
8B0A: C9          ret

8B0B: DD 7E 01    ld   a,(ix+$01)
8B0E: DD 96 02    sub  (ix+$02)
8B11: 67          ld   h,a
8B12: 2E 00       ld   l,$00
8B14: CB 2C       sra  h
8B16: CB 1D       rr   l
8B18: CB 2C       sra  h
8B1A: CB 1D       rr   l
8B1C: DD 74 17    ld   (ix+$17),h
8B1F: DD 75 18    ld   (ix+$18),l
8B22: DD 36 19 00 ld   (ix+$19),$00
8B26: C9          ret

8B27: DD CB 13 FE set  7,(ix+ITEM_TYPE)
8B2B: DD 36 11 FF ld   (ix+$11),$FF
8B2F: C9          ret

8B30:		db	$ff, $00, $7f, $ff, $c0, $e0, $a0, $ff, $40, $20, $60

8B3B: DD CB 13 7E bit  7,(ix+ITEM_TYPE)
8B3F: C0          ret  nz
8B40: DD 7E 01    ld   a,(ix+$01)
8B43: C6 08       add  a,$08
8B45: 21 73 8B    ld   hl,$8B73
8B48: 07          rlca
8B49: 07          rlca
8B4A: 07          rlca
8B4B: E6 07       and  $07
8B4D: 87          add  a,a
8B4E: EF          rst	INDEX_ED_AT_2A_PLUS_HL
8B4F: 4E          ld   c,(hl)
8B50: 23          inc  hl
8B51: 46          ld   b,(hl)
8B52: DD 70 0D    ld   (ix+$0d),b
8B55: DD 71 0E    ld   (ix+$0e),c
8B58: DD 66 03    ld   h,(ix+TABLE_X_coord)
8B5B: DD 6E 04    ld   l,(ix+TABLE_X_low)
8B5E: 19          add  hl,de
8B5F: DD 74 07    ld   (ix+TABLE_new_X_high),h
8B62: DD 75 08    ld   (ix+TABLE_new_X_low),l
8B65: DD 66 05    ld   h,(ix+TABLE_Y_coord)
8B68: DD 6E 06    ld   l,(ix+TABLE_Y_low)
8B6B: 09          add  hl,bc
8B6C: DD 74 09    ld   (ix+TABLE_new_Y_high),h
8B6F: DD 75 0A    ld   (ix+TABLE_new_Y_low),l
8B72: C9          ret

8b73:		db	$26, $01, $00, $00
8b77:		db	$dc, $00, $c0, $00
8b7b:		db	$00, $00, $00, $01
8b7f:		db	$24, $ff, $c0, $00
8b83:		db	$da, $fe, $00, $00
8b87:		db	$24, $ff, $40, $ff
8b8b:		db	$00, $00, $00, $ff
8b8f:		db	$dc, $00, $40, $ff

8B93: DD E5       push ix
8B95: 21 CC 8B    ld   hl,$8BCC
8B98: E5          push hl
8B99: DD 66 07    ld   h,(ix+TABLE_new_X_high)
8B9C: DD 6E 09    ld   l,(ix+TABLE_new_Y_high)
8B9F: 06 08       ld   b,$08
8BA1: 11 10 00    ld   de,$0010
8BA4: DD 21 00 E8 ld   ix,TREE_ROCK_SPRITES
8BA8: DD 7E 00    ld   a,(ix+TABLE_STATUS)
8BAB: 3C          inc  a
8BAC: 20 18       jr   nz,$8BC6
8BAE: 7D          ld   a,l
8BAF: DD 96 05    sub  (ix+TABLE_Y_coord)
8BB2: FE EB       cp   $EB
8BB4: 38 10       jr   c,$8BC6
8BB6: 7C          ld   a,h
8BB7: DD 96 03    sub  (ix+TABLE_X_coord)
8BBA: DD 86 09    add  a,(ix+TABLE_new_Y_high)
8BBD: DD BE 0A    cp   (ix+TABLE_new_Y_low)
8BC0: 30 04       jr   nc,$8BC6
8BC2: 3E 01       ld   a,$01
8BC4: A7          and  a
8BC5: C9          ret
8BC6: DD 19       add  ix,de
8BC8: 10 DE       djnz $8BA8
8BCA: AF          xor  a
8BCB: C9          ret

8BCC: DD E1       pop  ix
8BCE: C9          ret

; Use the tile collision value and flip state to test one point in $6464.
8BCF: DD CB 13 7E bit  7,(ix+ITEM_TYPE)
8BD3: C0          ret  nz
8BD4: DD 36 1B 00 ld   (ix+$1b),$00
8BD8: CD 93 8B    call $8B93
8BDB: A7          and  a
8BDC: C2 80 8C    jp   nz,$8C80
8BDF: DD 7E 09    ld   a,(ix+TABLE_new_Y_high)
8BE2: 47          ld   b,a
8BE3: 3A 12 EF    ld   a,($EF12)
8BE6: E6 0F       and  $0F
8BE8: 80          add  a,b
8BE9: 47          ld   b,a
8BEA: DD 7E 07    ld   a,(ix+TABLE_new_X_high)
8BED: C6 07       add  a,$07
8BEF: 4F          ld   c,a
8BF0: 3A 10 EF    ld   a,($EF10)
8BF3: 57          ld   d,a
8BF4: 3A 11 EF    ld   a,($EF11)
8BF7: 5F          ld   e,a
8BF8: 78          ld   a,b
8BF9: E6 F0       and  $F0
8BFB: 6F          ld   l,a
8BFC: 26 00       ld   h,$00
8BFE: 29          add  hl,hl
8BFF: 19          add  hl,de
8C00: 79          ld   a,c
8C01: CB 3F       srl  a
8C03: 4F          ld   c,a
8C04: CB 3F       srl  a
8C06: CB 3F       srl  a
8C08: E6 1E       and  $1E
8C0A: DF          rst	ADD_A_TO_HL
8C0B: 7C          ld   a,h
8C0C: E6 FB       and  $FB
8C0E: 67          ld   h,a
8C0F: 7E          ld   a,(hl)
8C10: A7          and  a
8C11: 28 37       jr   z,$8C4A
8C13: 5F          ld   e,a
8C14: FE D0       cp   $D0
8C16: 38 06       jr   c,$8C1E
8C18: DD 36 1B 01 ld   (ix+$1b),$01
8C1C: 18 08       jr   $8C26
8C1E: FE C8       cp   $C8
8C20: 38 04       jr   c,$8C26
8C22: DD 36 1B 02 ld   (ix+$1b),$02
8C26: 23          inc  hl
8C27: 7E          ld   a,(hl)
8C28: A7          and  a
8C29: 28 03       jr   z,$8C2E
8C2B: 79          ld   a,c
8C2C: 2F          cpl
8C2D: 4F          ld   c,a
8C2E: 6B          ld   l,e
8C2F: 26 00       ld   h,$00
8C31: 29          add  hl,hl
8C32: 29          add  hl,hl
8C33: 29          add  hl,hl
8C34: 78          ld   a,b
8C35: 0F          rrca
8C36: 2F          cpl
8C37: E6 07       and  $07
8C39: DF          rst	ADD_A_TO_HL
8C3A: 11 64 64    ld   de,$6464
8C3D: 19          add  hl,de
8C3E: 56          ld   d,(hl)
8C3F: 79          ld   a,c
8C40: E6 07       and  $07
8C42: 21 A9 8C    ld   hl,$8CA9
8C45: DF          rst	ADD_A_TO_HL
8C46: 7E          ld   a,(hl)
8C47: A2          and  d
8C48: 20 36       jr   nz,$8C80
8C4A: DD 7E 07    ld   a,(ix+TABLE_new_X_high)
8C4D: D6 10       sub  $10
8C4F: FE D0       cp   $D0
8C51: 30 0C       jr   nc,$8C5F
8C53: DD 66 07    ld   h,(ix+TABLE_new_X_high)
8C56: DD 6E 08    ld   l,(ix+TABLE_new_X_low)
8C59: DD 74 03    ld   (ix+TABLE_X_coord),h
8C5C: DD 75 04    ld   (ix+TABLE_X_low),l
8C5F: 0E 40       ld   c,$40
8C61: 3A 9F E0    ld   a,(AREA_END)
8C64: A7          and  a
8C65: 28 02       jr   z,$8C69
8C67: 0E B0       ld   c,$B0
8C69: DD 7E 09    ld   a,(ix+TABLE_new_Y_high)
8C6C: B9          cp   c
8C6D: 30 1F       jr   nc,$8C8E
8C6F: FE 08       cp   $08
8C71: 38 35       jr   c,$8CA8
8C73: DD 66 09    ld   h,(ix+TABLE_new_Y_high)
8C76: DD 6E 0A    ld   l,(ix+TABLE_new_Y_low)
8C79: DD 74 05    ld   (ix+TABLE_Y_coord),h
8C7C: DD 75 06    ld   (ix+TABLE_Y_low),l
8C7F: C9          ret
8C80: DD CB 13 EE set  5,(ix+ITEM_TYPE)
8C84: DD 7E 1B    ld   a,(ix+$1b)
8C87: A7          and  a
8C88: C8          ret  z
8C89: DD 36 00 3F ld   (ix+TABLE_STATUS),$3F
8C8D: C9          ret
8C8E: DD 56 0D    ld   d,(ix+$0d)
8C91: DD 5E 0E    ld   e,(ix+$0e)
8C94: ED 53 57 E0 ld   ($E057),de
8C98: A7          and  a
8C99: DD 66 09    ld   h,(ix+TABLE_new_Y_high)
8C9C: DD 6E 0A    ld   l,(ix+TABLE_new_Y_low)
8C9F: ED 52       sbc  hl,de
8CA1: DD 74 05    ld   (ix+TABLE_Y_coord),h
8CA4: DD 75 06    ld   (ix+TABLE_Y_low),l
8CA7: C9          ret
8CA8: C9          ret

8ca9:		db	$80, $40, $20, $10, $08, $04, $02, $01

8CB1: DD CB 13 7E bit  7,(ix+ITEM_TYPE)
8CB5: C0          ret  nz
8CB6: DD 7E 16    ld   a,(ix+$16)
8CB9: A7          and  a
8CBA: C0          ret  nz
8CBB: DD 34 10    inc  (ix+$10)
8CBE: DD 7E 02    ld   a,(ix+$02)
8CC1: C6 08       add  a,$08
8CC3: 0F          rrca
8CC4: 0F          rrca
8CC5: 0F          rrca
8CC6: 0F          rrca
8CC7: E6 0F       and  $0F
8CC9: 47          ld   b,a
8CCA: 21 F2 8C    ld   hl,$8CF2
8CCD: DF          rst	ADD_A_TO_HL
8CCE: 4E          ld   c,(hl)
8CCF: 78          ld   a,b
8CD0: 87          add  a,a
8CD1: 87          add  a,a
8CD2: 47          ld   b,a
8CD3: 87          add  a,a
8CD4: 80          add  a,b
8CD5: 47          ld   b,a
8CD6: DD 7E 10    ld   a,(ix+$10)
8CD9: 0F          rrca
8CDA: 0F          rrca
8CDB: E6 03       and  $03
8CDD: FE 03       cp   $03
8CDF: 20 02       jr   nz,$8CE3
8CE1: 3E 01       ld   a,$01
8CE3: 87          add  a,a
8CE4: 87          add  a,a
8CE5: 80          add  a,b
8CE6: 21 02 8D    ld   hl,$8D02
8CE9: E7          rst	INDEX_A_PLUS_HL
8CEA: DD 77 1E    ld   (ix+$1e),a
8CED: 23          inc  hl
8CEE: CD C2 8D    call $8DC2
8CF1: C9          ret


; 16 directions x 3 poses x 4 bytes. Each pose starts with the layout then up to three codes.
; Direction * 12 + pose * 4. Phase 3 reuses pose 1. See $168D and $8DC2.
JOE_FLIPS:
8CF2:   db  $00,$00,$00,$00,$00,$08,$08,$08,$08,$08,$08,$08,$00,$00,$00,$00   ; $08 reflects the sprite

JOE_POSES:
8D02:   db  $01,$00,$08,$09,$01,$01,$10,$11,$01,$02,$18,$19   ; angle $00 right
8D0E:   db  $00,$03,$0B,$0B,$00,$03,$0B,$0B,$00,$03,$0B,$0B   ; angle $10
8D1A:   db  $01,$13,$1A,$1B,$00,$14,$1C,$00,$01,$15,$1D,$1E   ; angle $20 up-right
8D26:   db  $00,$0A,$12,$00,$00,$0A,$12,$00,$00,$0A,$12,$00   ; angle $30
8D32:   db  $00,$05,$0D,$00,$00,$06,$0E,$00,$00,$07,$0F,$00   ; angle $40 up
8D3E:   db  $00,$0A,$12,$00,$00,$0A,$12,$00,$00,$0A,$12,$00   ; angle $50
8D4A:   db  $01,$13,$1B,$1A,$00,$14,$1C,$00,$01,$15,$1E,$1D   ; angle $60 up-left
8D56:   db  $00,$03,$0B,$0B,$00,$03,$0B,$0B,$00,$03,$0B,$0B   ; angle $70
8D62:   db  $01,$00,$09,$08,$01,$01,$11,$10,$01,$02,$19,$18   ; angle $80 left
8D6E:   db  $01,$27,$37,$2F,$01,$27,$37,$2F,$01,$27,$37,$2F   ; angle $90
8D7A:   db  $00,$24,$2C,$00,$00,$25,$2D,$00,$00,$26,$2E,$00   ; angle $A0 down-left
8D86:   db  $00,$23,$2B,$00,$00,$23,$2B,$00,$00,$23,$2B,$00   ; angle $B0
8D92:   db  $00,$20,$28,$00,$00,$21,$29,$00,$00,$22,$2A,$00   ; angle $C0 down
8D9E:   db  $00,$23,$2B,$00,$00,$23,$2B,$00,$00,$23,$2B,$00   ; angle $D0
8DAA:   db  $00,$24,$2C,$00,$00,$25,$2D,$00,$00,$26,$2E,$00   ; angle $E0 down-right
8DB6:   db  $01,$27,$2F,$37,$01,$27,$2F,$37,$01,$27,$2F,$37   ; angle $F0


		; c is sprite flags
		; hl is the sprite number three bytes in the table
		; IY is our sprite hardware pointer
		; IX is table for this object/enemy

UPDATE_SPRITES:
8DC2: FD 71 01    ld   (iy+sprite_flags),c	; same passed c for three sprites
8DC5: FD 71 05    ld   (iy+sprite2_flags),c
8DC8: FD 71 09    ld   (iy+sprite3_flags),c
8DCB: 7E          ld   a,(hl)	; 1st sprite number
8DCC: 23          inc  hl
8DCD: FD 77 00    ld   (iy+sprite_number),a
8DD0: 7E          ld   a,(hl)	; 2nd sprite number
8DD1: 23          inc  hl
8DD2: FD 77 04    ld   (iy+sprite2_number),a
8DD5: 7E          ld   a,(hl)	; last sprite number
8DD6: 23          inc  hl
8DD7: FD 77 08    ld   (iy+sprite3_number),a
8DDA: DD 7E 1E    ld   a,(ix+$1e)	; how many sprites here
8DDD: E6 03       and  $03
8DDF: FE 01       cp   $01
8DE1: 38 04       jr   c,SPRITES_1AND1	; if = 0 two hight same line
8DE3: 28 22       jr   z,SPRITES_1AND2	; if = 1 then 1 head two body parts
8DE5: 18 41       jr   SPRITES_2AND1	; so mostly likley = 2 or 3

							; +-----+
							; |     |
							; |  1  |
							; |     |
							; +-----+
							; |     |
							; |  2  |
							; |     |
							; +-----+
SPRITES_1AND1:
8DE7: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; this is when two sprites ontop of eachother one by 2
8DEA: FD 77 02    ld   (iy+sprite_x),a
8DED: FD 77 06    ld   (iy+sprite2_x),a
8DF0: FD 36 0A 00 ld   (iy+sprite3_x),$00	; kill off the 3rd sprite as no need to display anything.
8DF4: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
8DF7: FD 77 07    ld   (iy+sprite2_y),a
8DFA: C6 10       add  a,$10	; Sprites 16 pixels heigh
8DFC: 38 04       jr   c,$8E02	; If this Y is off bottom then kill off
8DFE: FD 77 03    ld   (iy+sprite_y),a	; otherwise it's going to be his legs showing
8E01: C9          ret

8E02: FD 36 02 00 ld   (iy+sprite_x),$00	; zap out sprite
8E06: C9          ret

							   ; +-----+
							   ; |     |
							   ; |  1  |
							   ; |     |
							; +-----+-----+
							; |     |     |
							; |  2  |  3  |
							; |     |     |
SPRITES_1AND2:							; +-----+-----+
8E07: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; for 3 sprites man left/right we adjust from head
8E0A: FD 77 02    ld   (iy+sprite_x),a
8E0D: C6 F8       add  a,$F8	; -8 pixels left
8E0F: FD 77 06    ld   (iy+sprite2_x),a
8E12: C6 10       add  a,$10	; then +8 back and +8 for right creates a pyramid shape of 3
8E14: FD 77 0A    ld   (iy+sprite3_x),a
8E17: DD 7E 05    ld   a,(ix+TABLE_Y_coord)	; legs left / right is the y
8E1A: FD 77 07    ld   (iy+sprite2_y),a
8E1D: FD 77 0B    ld   (iy+sprite3_y),a
8E20: C6 10       add  a,$10	; add to y for top
8E22: 38 DE       jr   c,$8E02	; if off top then don't display
8E24: FD 77 03    ld   (iy+sprite_y),a
8E27: C9          ret
							; +-----+-----+
							; |     |     |
							; |  1  |  2  |
							; |     |     |
							; +-----+-----+
							   ; |     |
							   ; |  3  |
							   ; |     |
SPRITES_2AND1:						   ; +-----+
8E28: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; two body parts and single for legs
8E2B: FD 77 0A    ld   (iy+sprite3_x),a	; so x is sprite 3
8E2E: C6 F8       add  a,$F8	; -8
8E30: FD 77 02    ld   (iy+sprite_x),a	; sprite 1 left
8E33: C6 10       add  a,$10
8E35: FD 77 06    ld   (iy+sprite2_x),a	; sprite 2 is right
8E38: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
8E3B: FD 77 0B    ld   (iy+sprite3_y),a
8E3E: C6 10       add  a,$10	; add 16 height for two two
8E40: 38 07       jr   c,$8E49	; if off screen don't display
8E42: FD 77 03    ld   (iy+sprite_y),a
8E45: FD 77 07    ld   (iy+sprite2_y),a
8E48: C9          ret
8E49: FD 36 02 00 ld   (iy+sprite_x),$00	; need to kill off top two here
8E4D: FD 36 06 00 ld   (iy+sprite2_x),$00
8E51: C9          ret


		; Read controllers
8E52: 21 04 E0    ld   hl,CONTROLLER_1
8E55: 3A 19 E0    ld   a,(PLAYER_UP)
8E58: E6 01       and  $01
8E5A: 28 0E       jr   z,$8E6A
8E5C: 3A 39 E0    ld   a,(IS_SCREEN_YFLIPPED)
8E5F: E6 01       and  $01
8E61: 20 06       jr   nz,$8E69
8E63: 3A 29 E0    ld   a,(IS_SINGLE_STICK_SETUP)	; Two controllers or one set?
8E66: A7          and  a
8E67: 20 01       jr   nz,$8E6A
8E69: 2C          inc  l
8E6A: 7E          ld   a,(hl)
8E6B: C9          ret
8E6C: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
8E6F: A7          and  a
8E70: 28 03       jr   z,$8E75
8E72: DD 35 05    dec  (ix+TABLE_Y_coord)
8E75: CD 64 6C    call $6C64
8E78: DD 66 03    ld   h,(ix+TABLE_X_coord)
8E7B: DD 6E 04    ld   l,(ix+TABLE_X_low)
8E7E: 19          add  hl,de
8E7F: DD 74 07    ld   (ix+TABLE_new_X_high),h
8E82: DD 75 08    ld   (ix+TABLE_new_X_low),l
8E85: DD 66 05    ld   h,(ix+TABLE_Y_coord)
8E88: DD 6E 06    ld   l,(ix+TABLE_Y_low)
8E8B: 09          add  hl,bc
8E8C: DD 74 09    ld   (ix+TABLE_new_Y_high),h
8E8F: DD 75 0A    ld   (ix+TABLE_new_Y_low),l
8E92: C9          ret

8E93: CD 9A 8E    call UPDATE_BULLETS	; Process all bullet data
8E96: CD 00 91    call $9100
8E99: C9          ret

	; I *think* this routine is responsible for positioning player bullet sprites you think?
	; I do also, hence why I made the comments! ;-)
UPDATE_BULLETS:
8E9A: DD 21 00 E2 ld   ix,PLAYER_BULLETS
8E9E: 26 0E       ld   h,$0E	; max amount of bullet types to process
8EA0: 11 20 00    ld   de,$0020	; each bullet data set is 32 bytes of entries
8EA3: FD 21 48 FF ld   iy,BULLET_SPRITES	; IY = pointer to sprites
8EA7: 01 04 00    ld   bc,$0004	; BC
8EAA: D9          exx
8EAB: DD 7E 00    ld   a,(ix+TABLE_STATUS)
8EAE: A7          and  a
8EAF: CA C0 8F    jp   z,$8FC0
8EB2: 3C          inc  a
8EB3: C2 0A 90    jp   nz,$900A

8EB6: DD 7E 14    ld   a,(ix+$14)
8EB9: FE 01       cp   $01
8EBB: CA A1 8F    jp   z,$8FA1
8EBE: 38 19       jr   c,$8ED9
8EC0: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
8EC3: CA 39 90    jp   z,$9039
8EC6: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
8EC9: 0F          rrca
8ECA: E6 03       and  $03
8ECC: 21 D6 8E    ld   hl,$8ED6
8ECF: E7          rst	INDEX_A_PLUS_HL
8ED0: FD 77 00    ld   (iy+sprite_number),a	; Set bullet sprite number from table
8ED3: C3 C0 8F    jp   $8FC0


; The index is masked to two bits at $8ECA. A fourth read would see the $DD prefix of $8ED9.
BULLET_PUFF:
8ED6:   db  $BC,$B9,$B8   ; three dedicated sprite bytes

8ED9: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
8EDC: CA 93 8F    jp   z,$8F93

8EDF: DD CB 13 46 bit  0,(ix+ITEM_TYPE)
8EE3: 20 21       jr   nz,$8F06

8EE5: DD 7E 19    ld   a,(ix+$19)
8EE8: 21 33 8F    ld   hl,$8F33
8EEB: EF          rst	INDEX_ED_AT_2A_PLUS_HL
8EEC: FD 73 00    ld   (iy+sprite_number),e
8EEF: FD 72 01    ld   (iy+sprite_flags),d
8EF2: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
8EF5: ED 44       neg
8EF7: DD 86 05    add  a,(ix+TABLE_Y_coord)
8EFA: FD 77 03    ld   (iy+sprite_y),a
8EFD: DD 7E 03    ld   a,(ix+TABLE_X_coord)
8F00: FD 77 02    ld   (iy+sprite_x),a
8F03: C3 C0 8F    jp   $8FC0

8F06: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
8F09: CA 93 8F    jp   z,$8F93
8F0C: DD 7E 19    ld   a,(ix+$19)
8F0F: 21 2D 8F    ld   hl,$8F2D
8F12: EF          rst	INDEX_ED_AT_2A_PLUS_HL
8F13: FD 73 00    ld   (iy+sprite_number),e
8F16: FD 72 01    ld   (iy+sprite_flags),d
8F19: 3A 62 E0    ld   a,($E062)
8F1C: ED 44       neg
8F1E: DD 86 05    add  a,(ix+TABLE_Y_coord)
8F21: FD 77 03    ld   (iy+sprite_y),a
8F24: DD 7E 03    ld   a,(ix+TABLE_X_coord)
8F27: FD 77 02    ld   (iy+sprite_x),a
8F2A: C3 C0 8F    jp   $8FC0


8f2d:		db	$bf, $08, $ae, $00, $bf, $00
8f33:		db	$aa, $00, $aa, $00, $a9, $00
8f39:		db	$a9, $00, $a8, $00, $a9, $08
8f3f:		db	$a9, $08, $aa, $08, $aa, $08
8f45:		db	$aa, $0c, $a9, $0c, $a9, $0c
8f4b:		db	$a8, $0c, $a9, $04, $a9, $04
8f51:		db	$aa, $04

8F53: DD 36 14 01 ld   (ix+$14),$01	; This is rockets being lunched at player
8F57: 06 A5       ld   b,$A5	; Angled slightly right /  left (if flipped)
8F59: DD CB 19 46 bit  0,(ix+$19)
8F5D: 28 02       jr   z,$8F61
8F5F: 06 AF       ld   b,$AF	; going right of left
8F61: FD 70 00    ld   (iy+sprite_number),b
8F64: DD 35 12    dec  (ix+$12)
8F67: 28 16       jr   z,$8F7F
8F69: CD D4 8F    call $8FD4
8F6C: DD 7E 03    ld   a,(ix+TABLE_X_coord)
8F6F: FE 10       cp   $10
8F71: DA 1D 90    jp   c,$901D
8F74: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
8F77: FE 08       cp   $08
8F79: DA 1D 90    jp   c,$901D
8F7C: C3 C0 8F    jp   $8FC0

8F7F: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
8F83: FD 36 02 00 ld   (iy+sprite_x),$00
8F87: DD 66 03    ld   h,(ix+TABLE_X_coord)
8F8A: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
8F8D: CD 0D 92    call MAKE_EXPLOSION
8F90: C3 C0 8F    jp   $8FC0
8F93: DD CB 13 46 bit  0,(ix+ITEM_TYPE)
8F97: 20 BA       jr   nz,$8F53	; this is a rocker luncher bullet with flames from gun

8F99: FD 36 00 B5 ld   (iy+sprite_number),$B5	; small 2x2 pixel bullet sprite
8F9D: DD 36 14 01 ld   (ix+$14),$01
8FA1: DD CB 13 46 bit  0,(ix+ITEM_TYPE)
8FA5: 20 BD       jr   nz,$8F64
8FA7: DD 35 12    dec  (ix+$12)
8FAA: 28 1E       jr   z,$8FCA
8FAC: CD D4 8F    call $8FD4
8FAF: DD 7E 03    ld   a,(ix+TABLE_X_coord)
8FB2: FE 10       cp   $10
8FB4: 38 67       jr   c,$901D
8FB6: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
8FB9: FE 08       cp   $08
8FBB: 38 60       jr   c,$901D
8FBD: CD 7B 90    call $907B

8FC0: D9          exx
8FC1: DD 19       add  ix,de
8FC3: FD 09       add  iy,bc
8FC5: 25          dec  h
8FC6: C8          ret  z
8FC7: C3 AA 8E    jp   $8EAA


8FCA: DD 36 14 02 ld   (ix+$14),$02
8FCE: DD 36 15 06 ld   (ix+TABLE_COUNTDOWN),$06
8FD2: 18 EC       jr   $8FC0

8FD4: DD 66 03    ld   h,(ix+TABLE_X_coord)
8FD7: DD 6E 04    ld   l,(ix+TABLE_X_low)
8FDA: DD 56 0B    ld   d,(ix+TABLE_X_Add_low)
8FDD: DD 5E 0C    ld   e,(ix+TABLE_X_Add_high)
8FE0: 19          add  hl,de
8FE1: DD 74 03    ld   (ix+TABLE_X_coord),h
8FE4: FD 74 02    ld   (iy+sprite_x),h
8FE7: DD 75 04    ld   (ix+TABLE_X_low),l
8FEA: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
8FED: A7          and  a
8FEE: 28 03       jr   z,$8FF3
8FF0: DD 35 05    dec  (ix+TABLE_Y_coord)
8FF3: DD 66 05    ld   h,(ix+TABLE_Y_coord)
8FF6: DD 6E 06    ld   l,(ix+TABLE_Y_low)
8FF9: DD 56 0D    ld   d,(ix+$0d)
8FFC: DD 5E 0E    ld   e,(ix+$0e)
8FFF: 19          add  hl,de
9000: DD 74 05    ld   (ix+TABLE_Y_coord),h
9003: FD 74 03    ld   (iy+sprite_y),h
9006: DD 75 06    ld   (ix+TABLE_Y_low),l
9009: C9          ret

900A: DD CB 13 46 bit  0,(ix+ITEM_TYPE)
900E: C2 7F 8F    jp   nz,$8F7F
9011: DD 7E 00    ld   a,(ix+TABLE_STATUS)
9014: FE 10       cp   $10
9016: 30 13       jr   nc,$902B
9018: DD 35 00    dec  (ix+TABLE_STATUS)
901B: 20 A3       jr   nz,$8FC0

901D: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
9021: DD 36 03 00 ld   (ix+TABLE_X_coord),$00
9025: FD 36 02 00 ld   (iy+sprite_x),$00
9029: 18 95       jr   $8FC0

902B: DD 36 00 07 ld   (ix+TABLE_STATUS),$07
902F: FD 36 00 B8 ld   (iy+sprite_number),$B8
9033: FD 36 01 00 ld   (iy+sprite_flags),$00
9037: 18 87       jr   $8FC0

9039: DD 36 00 3F ld   (ix+TABLE_STATUS),$3F
903D: 18 81       jr   $8FC0

903F: DD E5       push ix
9041: 21 78 90    ld   hl,$9078
9044: E5          push hl
9045: DD 66 03    ld   h,(ix+TABLE_X_coord)
9048: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
904B: 06 08       ld   b,$08
904D: 11 10 00    ld   de,$0010
9050: DD 21 00 E8 ld   ix,TREE_ROCK_SPRITES
9054: DD 7E 00    ld   a,(ix+TABLE_STATUS)
9057: 3C          inc  a
9058: 20 18       jr   nz,$9072
905A: 7D          ld   a,l
905B: DD 96 05    sub  (ix+TABLE_Y_coord)
905E: FE EB       cp   $EB
9060: 38 10       jr   c,$9072
9062: 7C          ld   a,h
9063: DD 96 03    sub  (ix+TABLE_X_coord)
9066: DD 86 09    add  a,(ix+TABLE_new_Y_high)
9069: DD BE 0A    cp   (ix+TABLE_new_Y_low)
906C: 30 04       jr   nc,$9072
906E: 3E 01       ld   a,$01
9070: A7          and  a
9071: C9          ret

9072: DD 19       add  ix,de
9074: 10 DE       djnz $9054
9076: AF          xor  a
9077: C9          ret

9078: DD E1       pop  ix
907A: C9          ret


; The projectile path skips detection values $C0 and above.
907B: DD CB 13 7E bit  7,(ix+ITEM_TYPE)
907F: C0          ret  nz
9080: DD 7E 1F    ld   a,(ix+$1f)
9083: E6 01       and  $01
9085: 47          ld   b,a
9086: 3A 02 E0    ld   a,(FRAME_SYNC)
9089: E6 01       and  $01
908B: B8          cp   b
908C: C8          ret  z
908D: CD 3F 90    call $903F
9090: 20 5A       jr   nz,$90EC
9092: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
9095: 47          ld   b,a
9096: 3A 12 EF    ld   a,($EF12)
9099: E6 0F       and  $0F
909B: 80          add  a,b
909C: 47          ld   b,a
909D: DD 7E 03    ld   a,(ix+TABLE_X_coord)
90A0: C6 07       add  a,$07
90A2: 4F          ld   c,a
90A3: 3A 10 EF    ld   a,($EF10)
90A6: 57          ld   d,a
90A7: 3A 11 EF    ld   a,($EF11)
90AA: 5F          ld   e,a
90AB: 78          ld   a,b
90AC: E6 F0       and  $F0
90AE: 6F          ld   l,a
90AF: 26 00       ld   h,$00
90B1: 29          add  hl,hl
90B2: 19          add  hl,de
90B3: 79          ld   a,c
90B4: CB 3F       srl  a
90B6: 4F          ld   c,a
90B7: CB 3F       srl  a
90B9: CB 3F       srl  a
90BB: E6 1E       and  $1E
90BD: DF          rst	ADD_A_TO_HL
90BE: 7C          ld   a,h
90BF: E6 FB       and  $FB
90C1: 67          ld   h,a
90C2: 7E          ld   a,(hl)
90C3: A7          and  a
90C4: C8          ret  z
90C5: FE C0       cp   $C0
90C7: D0          ret  nc
90C8: 23          inc  hl
90C9: 5F          ld   e,a
90CA: 7E          ld   a,(hl)
90CB: A7          and  a
90CC: 28 03       jr   z,$90D1
90CE: 79          ld   a,c
90CF: 2F          cpl
90D0: 4F          ld   c,a
90D1: 6B          ld   l,e
90D2: 26 00       ld   h,$00
90D4: 29          add  hl,hl
90D5: 29          add  hl,hl
90D6: 29          add  hl,hl
90D7: 78          ld   a,b
90D8: 0F          rrca
90D9: 2F          cpl
90DA: E6 07       and  $07
90DC: DF          rst	ADD_A_TO_HL
90DD: 11 64 64    ld   de,$6464
90E0: 19          add  hl,de
90E1: 56          ld   d,(hl)
90E2: 79          ld   a,c
90E3: E6 07       and  $07
90E5: 21 F8 90    ld   hl,BIT_TABLE
90E8: DF          rst	ADD_A_TO_HL
90E9: 7E          ld   a,(hl)
90EA: A2          and  d
90EB: C8          ret  z
90EC: DD 36 14 02 ld   (ix+$14),$02
90F0: DD 36 15 06 ld   (ix+TABLE_COUNTDOWN),$06
90F4: CD 51 86    call SFX_BULLET_HIT
90F7: C9          ret

BIT_TABLE:		db $80,$40,$20,$10,$08,$04,$02,$01


9100: CD 62 92    call CHECK_EXPLOSION	; 9262
9103: DD 21 40 E1 ld   ix,grenade_TABLE	; table offset into grenade data
9107: FD 21 44 FF ld   iy,HW_SPRITE_81	; Single sprite for player grenade
910B: DD 7E 00    ld   a,(ix+TABLE_STATUS)
910E: A7          and  a
910F: CA C7 92    jp   z,$92C7
9112: 3C          inc  a
9113: 20 59       jr   nz,$916E
9115: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
9118: 28 54       jr   z,$916E
911A: DD 34 05    inc  (ix+TABLE_Y_coord)
911D: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
9120: A7          and  a
9121: 28 06       jr   z,$9129
9123: DD 35 05    dec  (ix+TABLE_Y_coord)
9126: DD 35 07    dec  (ix+TABLE_new_X_high)
9129: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)	; animation counter
912C: 0F          rrca
912D: 0F          rrca
912E: 0F          rrca	; divide by 8
912F: E6 07       and  $07	; just 0 - 7 for lookup
9131: 47          ld   b,a	; save value
9132: 21 62 91    ld   hl,$9162
9135: EF          rst	INDEX_ED_AT_2A_PLUS_HL
9136: DD 66 05    ld   h,(ix+TABLE_Y_coord)
9139: DD 6E 06    ld   l,(ix+TABLE_Y_low)
913C: 19          add  hl,de
913D: DD 74 05    ld   (ix+TABLE_Y_coord),h
9140: DD 75 06    ld   (ix+TABLE_Y_low),l
9143: 78          ld   a,b
9144: 21 5C 91    ld   hl,$915C	; sprites for Grenade
9147: E7          rst	INDEX_A_PLUS_HL
9148: FD 77 00    ld   (iy+sprite_number),a
914B: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
914E: FD 77 03    ld   (iy+sprite_y),a
9151: DD 7E 03    ld   a,(ix+TABLE_X_coord)
9154: FD 77 02    ld   (iy+sprite_x),a
9157: FD 36 01 10 ld   (iy+sprite_flags),$10
915B: C9          ret


; Six sprite numbers and six 8.8 rise values.
GRENADE_FLIGHT:
915C:   db  $B4,$B3,$B2,$B2,$B3,$B4
9162:   dw  $00A0,$00C0,$00E0,$0120,$0140,$0160   ; rise

916E: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
9172: FD 36 02 00 ld   (iy+sprite_x),$00
9176: DD 66 03    ld   h,(ix+TABLE_X_coord)
9179: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
917C: CD 0D 92    call MAKE_EXPLOSION
917F: DD 7E 03    ld   a,(ix+TABLE_X_coord)
9182: 32 9D E0    ld   ($E09D),a
9185: 67          ld   h,a
9186: 32 9C E0    ld   ($E09C),a
9189: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
918C: 32 9E E0    ld   ($E09E),a
918F: 6F          ld   l,a
9190: FD 21 47 E0 ld   iy,COUNTDOWN_TIMER
9194: FD 36 00 00 ld   (iy+sprite_number),$00
9198: DD 21 00 E6 ld   ix,ENEMY_SPRITES
919C: 11 20 00    ld   de,$0020
919F: 06 08       ld   b,$08
91A1: DD 7E 00    ld   a,(ix+TABLE_STATUS)
91A4: 3C          inc  a
91A5: 20 1B       jr   nz,$91C2
91A7: DD 7E 03    ld   a,(ix+TABLE_X_coord)
91AA: 94          sub  h
91AB: C6 18       add  a,$18
91AD: FE 31       cp   $31
91AF: 30 11       jr   nc,$91C2
91B1: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
91B4: 95          sub  l
91B5: C6 28       add  a,$28
91B7: FE 40       cp   $40
91B9: 30 07       jr   nc,$91C2
91BB: DD 36 00 3F ld   (ix+TABLE_STATUS),$3F
91BF: FD 34 00    inc  (iy+sprite_number)
91C2: DD 19       add  ix,de
91C4: 10 DB       djnz $91A1
91C6: DD 21 00 E8 ld   ix,TREE_ROCK_SPRITES
91CA: 11 10 00    ld   de,$0010
91CD: 06 0C       ld   b,$0C
91CF: DD 7E 00    ld   a,(ix+TABLE_STATUS)
91D2: 3C          inc  a
91D3: 20 1F       jr   nz,$91F4
91D5: DD 7E 06    ld   a,(ix+TABLE_Y_low)
91D8: A7          and  a
91D9: 20 19       jr   nz,$91F4
91DB: 7C          ld   a,h
91DC: DD 96 03    sub  (ix+TABLE_X_coord)
91DF: FE 0F       cp   $0F
91E1: 30 11       jr   nc,$91F4
91E3: 7D          ld   a,l
91E4: DD 96 05    sub  (ix+TABLE_Y_coord)
91E7: C6 13       add  a,$13
91E9: FE 19       cp   $19
91EB: 30 07       jr   nc,$91F4
91ED: DD 36 00 3F ld   (ix+TABLE_STATUS),$3F
91F1: FD 34 00    inc  (iy+$00)
91F4: DD 19       add  ix,de
91F6: 10 D7       djnz $91CF
91F8: FD 7E 00    ld   a,(iy+$00)
91FB: A7          and  a
91FC: C8          ret  z
91FD: FE 08       cp   $08
91FF: 38 02       jr   c,$9203
9201: 3E 08       ld   a,$08
9203: 3D          dec  a
9204: 21 BB 92    ld   hl,$92BB
9207: E7          rst	INDEX_A_PLUS_HL
9208: 16 05       ld   d,$05
920A: 5F          ld   e,a
920B: FF          rst  ADD_DE_TO_EVENT
920C: C9          ret

			; Now explode, could be grenade or rocket luncher which exploded
			; Passes H and L as X coord and Y coord respectively. Below is visual of 2x2 sprite number
			; +-----+-----+
			; |     |     |
			; |  1  |  2  |
			; |     |     |
			; +-----+-----+
			; |     |     |
			; |  3  |  4  |
			; |     |     |
			; +-----+-----+

MAKE_EXPLOSION:
920D: 3E 10       ld   a,$10
920F: 32 80 E0    ld   (DO_EXPLOSION),a
9212: FD E5       push iy
9214: FD 21 04 FE ld   iy,HW_SPRITE_1
9218: 7C          ld   a,h	; Get x coordinate
9219: C6 F8       add  a,$F8	; good old 8 bit negative add -8 lol
921B: FD 77 02    ld   (iy+sprite_x),a
921E: FD 77 0A    ld   (iy+sprite3_x),a	; so we move x from original - 8 so it's centered
9221: C6 10       add  a,$10	; back the 8 and added on 8 for right side sprites
9223: FD 77 06    ld   (iy+sprite2_x),a
9226: FD 77 0E    ld   (iy+sprite4_x),a
9229: 7D          ld   a,l	; get y coordinate
922A: C6 08       add  a,$08	; down 8 pixels for start of two Ys
922C: FD 77 03    ld   (iy+sprite_y),a
922F: FD 77 07    ld   (iy+sprite2_y),a
9232: C6 F0       add  a,$F0	; then a wopper of a -16 for bottom half
9234: FD 77 0B    ld   (iy+sprite3_y),a
9237: FD 77 0F    ld   (iy+sprite4_y),a
923A: FD E1       pop  iy
923C: 3A 00 E1    ld   a,(PLAYER_DATA)
923F: 3C          inc  a
9240: C2 5B 86    jp   nz,SFX_EXPLODE
9243: 3A 03 E1    ld   a,(PLAYER_X)
9246: 94          sub  h
9247: C6 10       add  a,$10
9249: FE 21       cp   $21
924B: D2 5B 86    jp   nc,SFX_EXPLODE
924E: 3A 05 E1    ld   a,(PLAYER_Y)
9251: 95          sub  l
9252: C6 10       add  a,$10
9254: FE 21       cp   $21
9256: D2 5B 86    jp   nc,SFX_EXPLODE
9259: 3E 3F       ld   a,$3F
925B: 32 00 E1    ld   (PLAYER_DATA),a
925E: C3 5B 86    jp   SFX_EXPLODE
9261: C9          ret


CHECK_EXPLOSION:
9262: 32 9C E0    ld   ($E09C),a
9265: 3A 80 E0    ld   a,(DO_EXPLOSION)
9268: A7          and  a
9269: C8          ret  z	; Not set so exit
926A: FD 21 04 FE ld   iy,HW_SPRITE_1	; First sprite as highest priority on system
926E: 21 80 E0    ld   hl,DO_EXPLOSION
9271: 35          dec  (hl)	; Countdown
9272: 28 39       jr   z,$92AD
9274: 7E          ld   a,(hl)
9275: 0F          rrca
9276: 0F          rrca
9277: E6 03       and  $03
9279: 21 C3 92    ld   hl,$92C3
927C: E7          rst	INDEX_A_PLUS_HL
927D: FD 77 00    ld   (iy+sprite_number),a
9280: 3C          inc  a
9281: FD 77 04    ld   (iy+sprite2_number),a
9284: C6 07       add  a,$07
9286: FD 77 08    ld   (iy+sprite3_number),a
9289: 3C          inc  a
928A: FD 77 0C    ld   (iy+sprite4_number),a
928D: 3E 70       ld   a,$70
928F: FD 77 01    ld   (iy+sprite_flags),a
9292: FD 77 05    ld   (iy+sprite2_flags),a
9295: FD 77 09    ld   (iy+sprite3_flags),a
9298: FD 77 0D    ld   (iy+sprite4_flags),a
929B: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
929E: A7          and  a
929F: C8          ret  z
92A0: FD 35 03    dec  (iy+sprite_y)
92A3: FD 35 07    dec  (iy+sprite2_y)
92A6: FD 35 0B    dec  (iy+sprite3_y)
92A9: FD 35 0F    dec  (iy+sprite4_y)
92AC: C9          ret

92AD: AF          xor  a
92AE: FD 77 02    ld   (iy+sprite_x),a
92B1: FD 77 06    ld   (iy+sprite2_x),a
92B4: FD 77 0A    ld   (iy+sprite3_x),a
92B7: FD 77 0E    ld   (iy+sprite4_x),a
92BA: C9          ret

92BB:		db	$02,$03,$04,$05,$07,$08,$0a,$0c
92C3:		db	$80,$82,$90,$92

92C7: 32 9C E0    ld   ($E09C),a
92CA: 3A 00 E1    ld   a,($e100)	; player active?
92CD: 3C          inc  a
92CE: C0          ret  nz
92CF: 3A 19 E0    ld   a,(PLAYER_UP)	; am I player 1 or 2
92D2: E6 01       and  $01
92D4: 28 0B       jr   z,$92E1	; ok so I'm player 2 then
92D6: 3A 15 E0    ld   a,(JOYSTICK2_FIRE2)
92D9: E6 07       and  $07
92DB: C8          ret  z
92DC: FE 01       cp   $01
92DE: C0          ret  nz
92DF: 18 09       jr   $92EA

92E1: 3A 0D E0    ld   a,(JOYSTICK1_FIRE2)	; lunch a grenade then?
92E4: E6 07       and  $07
92E6: C8          ret  z	; nope
92E7: FE 01       cp   $01
92E9: C0          ret  nz
92EA: 3A 16 E1    ld   a,(GRENADE_LUNCHED)	; Already lunched one still animating the throw
92ED: A7          and  a
92EE: C0          ret  nz	; if so exit
92EF: 3A A8 ED    ld   a,(NUM_GRENADES)	; read NUM_GRENADES
92F2: A7          and  a
92F3: C8          ret  z	; none to throw, picks some up then!
92F4: 3D          dec  a	; one less
92F5: 27          daa	; decimal only number
92F6: 32 A8 ED    ld   (NUM_GRENADES),a	; update NUM_GRENADES
92F9: 16 0B       ld   d,$0B
92FB: FF          rst  ADD_DE_TO_EVENT	; update grenade display counter value
92FC: 3E 08       ld   a,$08	; Set animation action and action for throw
92FE: 32 16 E1    ld   (GRENADE_LUNCHED),a
9301: C9          ret

9302: DD 21 40 E1 ld   ix,grenade_TABLE	; only one can throw at a time
9306: DD 35 00    dec  (ix+TABLE_STATUS)	; make active grenade now.
9309: DD 36 15 30 ld   (ix+TABLE_COUNTDOWN),$30
930D: 3A 03 E1    ld   a,(PLAYER_X)
9310: DD 77 03    ld   (ix+TABLE_X_coord),a	; grenade X
9313: 3A 05 E1    ld   a,(PLAYER_Y)
9316: DD 77 05    ld   (ix+TABLE_Y_coord),a	; grenade Y
9319: CD 56 86    call SFX_GRENADE	; Lunch Grenade sound FX
931C: C9          ret
931D: 3A 00 E1    ld   a,(PLAYER_DATA)
9320: 3C          inc  a
9321: C0          ret  nz
9322: CD 29 93    call $9329
9325: CD 58 93    call $9358
9328: C9          ret
9329: 3A 19 E0    ld   a,(PLAYER_UP)
932C: E6 01       and  $01
932E: 28 0A       jr   z,$933A
9330: 3A 14 E0    ld   a,(JOYSTICK2_FIRE1)
9333: E6 07       and  $07
9335: FE 01       cp   $01
9337: C0          ret  nz
9338: 18 08       jr   $9342
933A: 3A 0C E0    ld   a,(JOYSTICK1_FIRE1)
933D: E6 07       and  $07
933F: FE 01       cp   $01
9341: C0          ret  nz
9342: 21 89 E0    ld   hl,$E089
9345: 7E          ld   a,(hl)
9346: A7          and  a
9347: 28 07       jr   z,$9350
9349: FE 05       cp   $05
934B: 28 01       jr   z,$934E
934D: 34          inc  (hl)
934E: 34          inc  (hl)
934F: C9          ret
9350: 36 02       ld   (hl),$02
9352: 21 7C E0    ld   hl,$E07C
9355: 36 01       ld   (hl),$01
9357: C9          ret
9358: 3A 89 E0    ld   a,($E089)
935B: A7          and  a
935C: C8          ret  z
935D: 21 7C E0    ld   hl,$E07C
9360: 35          dec  (hl)
9361: C0          ret  nz
9362: CD 6F 93    call $936F
9365: 21 89 E0    ld   hl,$E089
9368: 35          dec  (hl)
9369: 3E 04       ld   a,$04
936B: 32 7C E0    ld   ($E07C),a
936E: C9          ret


936F: DD 21 00 E2 ld   ix,PLAYER_BULLETS
9373: 11 20 00    ld   de,$0020
9376: 06 06       ld   b,$06
9378: DD 7E 00    ld   a,(ix+TABLE_STATUS)
937B: A7          and  a
937C: 28 05       jr   z,$9383
937E: DD 19       add  ix,de
9380: 10 F6       djnz $9378
9382: C9          ret
9383: DD 70 1F    ld   (ix+$1f),b
9386: DD 35 00    dec  (ix+TABLE_STATUS)
9389: 3A 03 E1    ld   a,(PLAYER_X)
938C: 57          ld   d,a
938D: 3A 05 E1    ld   a,(PLAYER_Y)
9390: 5F          ld   e,a
9391: 3A 02 E1    ld   a,($E102)
9394: DD 77 01    ld   (ix+$01),a
9397: DD 36 0F 0D ld   (ix+$0f),$0D
939B: C6 07       add  a,$07
939D: 0F          rrca
939E: 0F          rrca
939F: 0F          rrca
93A0: 0F          rrca
93A1: E6 0F       and  $0F
93A3: DD 77 19    ld   (ix+$19),a
93A6: 87          add  a,a
93A7: 21 DD 93    ld   hl,$93DD
93AA: E7          rst	INDEX_A_PLUS_HL
93AB: 82          add  a,d
93AC: DD 77 03    ld   (ix+TABLE_X_coord),a
93AF: 23          inc  hl
93B0: 7E          ld   a,(hl)
93B1: 83          add  a,e
93B2: DD 77 05    ld   (ix+TABLE_Y_coord),a
93B5: DD 36 12 13 ld   (ix+$12),$13	; set shot length
93B9: DD 36 14 00 ld   (ix+$14),$00
93BD: DD 36 15 03 ld   (ix+TABLE_COUNTDOWN),$03
93C1: CD 64 6C    call $6C64
93C4: EB          ex   de,hl
93C5: 29          add  hl,hl
93C6: DD 74 0B    ld   (ix+TABLE_X_Add_low),h
93C9: DD 75 0C    ld   (ix+TABLE_X_Add_high),l
93CC: 60          ld   h,b
93CD: 69          ld   l,c
93CE: 29          add  hl,hl
93CF: DD 74 0D    ld   (ix+$0d),h
93D2: DD 75 0E    ld   (ix+$0e),l
93D5: DD 36 13 00 ld   (ix+ITEM_TYPE),$00

; Joe fires via $8647 ($03), also used for printed text. $94CF uses $864C ($04) for enemy fire.
93D9: C3 47 86    jp   SFX_BLEEP
93DC: C9          ret


; Signed muzzle offsets by direction, 16 entries.
JOE_MUZZLE:
93DD:   db  $0F,$05   ; index 00  dx=+15 dy=+5
93DF:   db  $0A,$09   ; index 01  dx=+10 dy=+9
93E1:   db  $09,$0A   ; index 02  dx=+9 dy=+10
93E3:   db  $07,$0C   ; index 03  dx=+7 dy=+12
93E5:   db  $04,$0E   ; index 04  dx=+4 dy=+14
93E7:   db  $F9,$0C   ; index 05  dx=-7 dy=+12
93E9:   db  $F7,$0A   ; index 06  dx=-9 dy=+10
93EB:   db  $F6,$09   ; index 07  dx=-10 dy=+9
93ED:   db  $F1,$05   ; index 08  dx=-15 dy=+5
93EF:   db  $F4,$00   ; index 09  dx=-12 dy=+0
93F1:   db  $F9,$FC   ; index 10  dx=-7 dy=-4
93F3:   db  $FC,$FE   ; index 11  dx=-4 dy=-2
93F5:   db  $FC,$FB   ; index 12  dx=-4 dy=-5
93F7:   db  $04,$FE   ; index 13  dx=+4 dy=-2
93F9:   db  $07,$FC   ; index 14  dx=+7 dy=-4
93FB:   db  $0C,$00   ; index 15  dx=+12 dy=+0

93FD: 3A 00 E1    ld   a,(PLAYER_DATA)
9400: 3C          inc  a
9401: C0          ret  nz
9402: 3E 00       ld   a,$00
9404: 08          ex   af,af'
9405: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; get object X position
9408: 84          add  a,h	; add passed data paramater in my example was $f4 with means x - 12 ( signed 8 bit)
9409: 67          ld   h,a
940A: DD 7E 05    ld   a,(ix+TABLE_Y_coord)	; get object Y position
940D: 85          add  a,l	; add passed data for Y can be positive or negative
940E: 6F          ld   l,a
940F: 18 0E       jr   $941F


; Check Joe and the safe square before allocating a bullet. Ordinary shots reload the shared timer at $94D2.
9411: 3A 00 E1    ld   a,(PLAYER_DATA)
9414: 3C          inc  a
9415: C0          ret  nz
9416: DD 66 03    ld   h,(ix+TABLE_X_coord)
9419: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
941C: 3E 01       ld   a,$01
941E: 08          ex   af,af'

941F: 3A F3 E0    ld   a,(BULLET_TIMER)
9422: A7          and  a
9423: C0          ret  nz
9424: 3A F1 E0    ld   a,(SAFE_DISTANCE)
9427: 57          ld   d,a
9428: 87          add  a,a
9429: 3C          inc  a
942A: 5F          ld   e,a
942B: 3A 03 E1    ld   a,(PLAYER_X)
942E: 94          sub  h
942F: 82          add  a,d
9430: BB          cp   e
9431: 30 07       jr   nc,$943A
9433: 3A 05 E1    ld   a,(PLAYER_Y)
9436: 95          sub  l
9437: 82          add  a,d
9438: BB          cp   e
9439: D8          ret  c
943A: DD E5       push ix
943C: E5          push hl	; save the cordinates
943D: 2E 00       ld   l,$00
943F: DD 7E 13    ld   a,(ix+ITEM_TYPE)
9442: A7          and  a
9443: 20 02       jr   nz,$9447
9445: 2E 80       ld   l,$80
9447: 3A F0 E0    ld   a,(MAX_BULLETS)	; how many bullets can be fired by enemy.
944A: 47          ld   b,a
944B: DD 21 C0 E2 ld   ix,ENEMY_BULLETS
944F: 11 20 00    ld   de,$0020	; each bullet entry has a giant 32 bytes table! (mostly unused)
9452: DD 7E 00    ld   a,(ix+TABLE_STATUS)	; $00 for active bullet
9455: A7          and  a
9456: 28 08       jr   z,$9460	; free slot for bullet
9458: DD 19       add  ix,de
945A: 10 F6       djnz $9452
945C: E1          pop  hl
945D: DD E1       pop  ix
945F: C9          ret

				; Add bullet to shoot at the player, not very sporting is it.
9460: DD 75 13    ld   (ix+ITEM_TYPE),l
9463: E1          pop  hl
9464: DD 35 00    dec  (ix+TABLE_STATUS)	; set to active now as $ff
9467: DD 74 03    ld   (ix+TABLE_X_coord),h
946A: DD 75 05    ld   (ix+TABLE_Y_coord),l
946D: CD E2 6C    call $6CE2
9470: DD 77 01    ld   (ix+$01),a
9473: C6 08       add  a,$08
9475: 0F          rrca
9476: 0F          rrca
9477: 0F          rrca
9478: 0F          rrca
9479: E6 0F       and  $0F
947B: DD 77 19    ld   (ix+$19),a
947E: 3A F9 E0    ld   a,(SHOT_SPEED_INDEX)
9481: DD 77 0F    ld   (ix+$0f),a
9484: CD 64 6C    call $6C64
9487: DD 72 0B    ld   (ix+TABLE_X_Add_low),d
948A: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
948D: DD 70 0D    ld   (ix+$0d),b
9490: DD 71 0E    ld   (ix+$0e),c
9493: DD 36 12 78 ld   (ix+$12),$78	; Enemy Bullet reload speed (not sure why didn't change of difficulty)
9497: DD 36 14 00 ld   (ix+$14),$00
949B: DD 36 15 03 ld   (ix+TABLE_COUNTDOWN),$03
949F: 08          ex   af,af'
94A0: A7          and  a
94A1: 28 20       jr   z,$94C3
94A3: DD 7E 01    ld   a,(ix+$01)
94A6: C6 08       add  a,$08
94A8: 0F          rrca
94A9: 0F          rrca
94AA: 0F          rrca
94AB: 0F          rrca
94AC: E6 0F       and  $0F
94AE: 87          add  a,a
94AF: 21 D9 94    ld   hl,$94D9	; addition table
94B2: E7          rst	INDEX_A_PLUS_HL
94B3: DD 86 03    add  a,(ix+TABLE_X_coord)
94B6: DD 77 03    ld   (ix+TABLE_X_coord),a
94B9: 23          inc  hl
94BA: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
94BD: 86          add  a,(hl)
94BE: DD 77 05    ld   (ix+TABLE_Y_coord),a
94C1: 18 04       jr   $94C7
94C3: DD 36 13 80 ld   (ix+ITEM_TYPE),$80
94C7: DD 7E 01    ld   a,(ix+$01)
94CA: DD E1       pop  ix
94CC: DD 77 02    ld   (ix+$02),a
94CF: CD 4C 86    call SFX_BULLET
94D2: 3A F2 E0    ld   a,(BULLET_TIMER_RESET)
94D5: 32 F3 E0    ld   (BULLET_TIMER),a
94D8: C9          ret


; Enemy muzzle offsets. The RET at $94F9 is outside this table.
RIFLE_MUZZLE:
94D9:   db  $0F,$05   ; index 00  dx=+15 dy=+5
94DB:   db  $0A,$09   ; index 01  dx=+10 dy=+9
94DD:   db  $09,$0A   ; index 02  dx=+9 dy=+10
94DF:   db  $07,$0C   ; index 03  dx=+7 dy=+12
94E1:   db  $04,$0E   ; index 04  dx=+4 dy=+14
94E3:   db  $F9,$0C   ; index 05  dx=-7 dy=+12
94E5:   db  $F7,$0A   ; index 06  dx=-9 dy=+10
94E7:   db  $F6,$09   ; index 07  dx=-10 dy=+9
94E9:   db  $F1,$05   ; index 08  dx=-15 dy=+5
94EB:   db  $F4,$00   ; index 09  dx=-12 dy=+0
94ED:   db  $F9,$FC   ; index 10  dx=-7 dy=-4
94EF:   db  $FC,$FE   ; index 11  dx=-4 dy=-2
94F1:   db  $FC,$FB   ; index 12  dx=-4 dy=-5
94F3:   db  $04,$FE   ; index 13  dx=+4 dy=-2
94F5:   db  $07,$FC   ; index 14  dx=+7 dy=-4
94F7:   db  $0C,$00   ; index 15  dx=+12 dy=+0

94F9: C9          ret

; Scripted recruitment can run without camera movement. The event cursor at $272F is independent.
94FA: 3A 9F E0    ld   a,(AREA_END)
94FD: A7          and  a
94FE: 20 07       jr   nz,$9507
9500: 3A F8 E0    ld   a,(STANDING_TIMER)	; you standing still?
9503: A7          and  a
9504: CA 09 96    jp   z,$9609	; if so then generate enemies automatically
9507: DD 2A 96 E0 ld   ix,(SPAWN_POSITION)	; table position
950B: DD 66 01    ld   h,(ix+$01)
950E: DD 6E 00    ld   l,(ix+$00)
9511: ED 5B 5B E0 ld   de,(MAP_OFFSET)
9515: 7B          ld   a,e
9516: 5A          ld   e,d
9517: 57          ld   d,a
9518: A7          and  a
9519: ED 52       sbc  hl,de
951B: 7C          ld   a,h
951C: A7          and  a
951D: C2 A5 95    jp   nz,$95A5
9520: 7D          ld   a,l
9521: FE 40       cp   $40	; With distance of
9523: DA AF 95    jp   c,$95AF
9526: 32 98 E0    ld   ($E098),a
9529: 4D          ld   c,l
952A: 21 A9 E0    ld   hl,$E0A9
952D: 7E          ld   a,(hl)
952E: E6 07       and  $07
9530: DD 6E 02    ld   l,(ix+$02)
9533: DD 66 03    ld   h,(ix+$03)
9536: EF          rst	INDEX_ED_AT_2A_PLUS_HL
9537: EB          ex   de,hl
9538: D9          exx
9539: DD 21 00 E6 ld   ix,ENEMY_SPRITES
953D: 06 08       ld   b,$08
953F: 11 20 00    ld   de,$0020
9542: DD 7E 00    ld   a,(ix+TABLE_STATUS)
9545: A7          and  a
9546: 28 05       jr   z,$954D
9548: DD 19       add  ix,de
954A: 10 F6       djnz $9542
954C: C9          ret

954D: D9          exx
954E: DD 36 0F 01 ld   (ix+$0f),$01
9552: DD 36 11 00 ld   (ix+$11),$00
9556: DD 36 14 00 ld   (ix+$14),$00
955A: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
955E: 7E          ld   a,(hl)
955F: 23          inc  hl
9560: DD 77 03    ld   (ix+TABLE_X_coord),a
9563: DD 77 07    ld   (ix+TABLE_new_X_high),a
9566: 7E          ld   a,(hl)
9567: E6 01       and  $01
9569: DD 77 13    ld   (ix+ITEM_TYPE),a
956C: 7E          ld   a,(hl)
956D: 23          inc  hl
956E: 81          add  a,c
956F: FE 58       cp   $58
9571: 38 4B       jr   c,$95BE
9573: DD 77 05    ld   (ix+TABLE_Y_coord),a
9576: DD 77 09    ld   (ix+TABLE_new_Y_high),a
9579: DD 74 16    ld   (ix+$16),h
957C: DD 75 17    ld   (ix+$17),l
957F: DD CB 13 46 bit  0,(ix+ITEM_TYPE)
9583: 28 05       jr   z,$958A
9585: CD 0A 97    call $970A
9588: 20 34       jr   nz,$95BE
958A: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
958E: CD C4 95    call $95C4
9591: 3A F5 E0    ld   a,(ENEMY_TIMER_RESET)
9594: 32 F6 E0    ld   (ENEMY_TIMER),a
9597: 21 A9 E0    ld   hl,$E0A9
959A: 34          inc  (hl)
959B: 3A 9F E0    ld   a,(AREA_END)
959E: A7          and  a
959F: C8          ret  z

; Charge one successful scripted admission to the fortress quota.
95A0: 21 A0 E0    ld   hl,ENDING_ENEMIES
95A3: 35          dec  (hl)
95A4: C9          ret
95A5: AF          xor  a
95A6: 32 98 E0    ld   ($E098),a
95A9: 7C          ld   a,h
95AA: FE 80       cp   $80
95AC: DA 0E 96    jp   c,$960E
95AF: DD 23       inc  ix
95B1: DD 23       inc  ix
95B3: DD 23       inc  ix
95B5: DD 23       inc  ix
95B7: DD 22 96 E0 ld   (SPAWN_POSITION),ix
95BB: 18 51       jr   $960E
95BD: C9          ret

95BE: 21 A9 E0    ld   hl,$E0A9
95C1: 34          inc  (hl)
95C2: 18 4A       jr   $960E

95C4: 3A 02 E0    ld   a,(FRAME_SYNC)
95C7: E6 60       and  $60
95C9: C0          ret  nz
95CA: 21 FC E0    ld   hl,SPECIAL_PENDING
95CD: 7E          ld   a,(hl)
95CE: A7          and  a
95CF: C8          ret  z
95D0: 36 00       ld   (hl),$00
95D2: DD 7E 13    ld   a,(ix+ITEM_TYPE)
95D5: A7          and  a
95D6: 20 04       jr   nz,$95DC
95D8: DD 36 18 40 ld   (ix+$18),$40
95DC: DD 36 13 0A ld   (ix+ITEM_TYPE),$0A
95E0: DD 7E 03    ld   a,(ix+TABLE_X_coord)
95E3: FE 80       cp   $80
95E5: 38 0A       jr   c,$95F1
95E7: DD 36 19 01 ld   (ix+$19),$01
95EB: DD 36 01 B0 ld   (ix+$01),$B0
95EF: 18 08       jr   $95F9
95F1: DD 36 19 00 ld   (ix+$19),$00
95F5: DD 36 01 D0 ld   (ix+$01),$D0
95F9: CD 64 6C    call $6C64
95FC: DD 72 0B    ld   (ix+TABLE_X_Add_low),d
95FF: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
9602: DD 70 0D    ld   (ix+$0d),b
9605: DD 71 0E    ld   (ix+$0e),c
9608: C9          ret

9609: 3E 01       ld   a,$01
960B: 32 FA E0    ld   (ENTRY_MODE),a
960E: DD 21 00 E6 ld   ix,ENEMY_SPRITES
9612: 06 08       ld   b,$08
9614: 11 20 00    ld   de,$0020
9617: DD 7E 00    ld   a,(ix+TABLE_STATUS)
961A: A7          and  a
961B: 28 05       jr   z,$9622
961D: DD 19       add  ix,de
961F: 10 F6       djnz $9617
9621: C9          ret
9622: 3A FA E0    ld   a,(ENTRY_MODE)
9625: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$962c   ; Value 0
		dw	$9668   ; Value 1
		dw	$96cb   ; Value 2

962C: DD 35 00    dec  (ix+TABLE_STATUS)
962F: DD 36 11 00 ld   (ix+$11),$00
9633: DD 36 13 03 ld   (ix+ITEM_TYPE),$03	; Enemy type
9637: CD 2F 98    call $982F
963A: E6 E0       and  $E0
963C: DD 77 03    ld   (ix+TABLE_X_coord),a
963F: DD 77 07    ld   (ix+TABLE_new_X_high),a
9642: DD 36 05 F0 ld   (ix+TABLE_Y_coord),$F0
9646: DD 36 09 F0 ld   (ix+TABLE_new_Y_high),$F0
964A: DD 36 14 00 ld   (ix+$14),$00
964E: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
9652: DD 36 18 00 ld   (ix+$18),$00
9656: 3A F5 E0    ld   a,(ENEMY_TIMER_RESET)
9659: 32 F6 E0    ld   (ENEMY_TIMER),a
965C: DD 36 01 C0 ld   (ix+$01),$C0
9660: DD 36 02 C0 ld   (ix+$02),$C0
9664: C3 E6 96    jp   $96E6
9667: C9          ret


; Flank grenadier fallback. The other entries are $962C (top) and $96CB (mortar).
9668: DD 35 00    dec  (ix+TABLE_STATUS)
966B: DD 36 11 00 ld   (ix+$11),$00
966F: DD 36 13 04 ld   (ix+ITEM_TYPE),$04
9673: CD 2F 98    call $982F
9676: 47          ld   b,a
9677: E6 E0       and  $E0
9679: DD 77 05    ld   (ix+TABLE_Y_coord),a
967C: DD 77 09    ld   (ix+TABLE_new_Y_high),a
967F: 3E F0       ld   a,$F0
9681: 0E 80       ld   c,$80
9683: CB 50       bit  2,b
9685: 28 04       jr   z,$968B
9687: 3E 00       ld   a,$00
9689: 0E 00       ld   c,$00
968B: DD 77 03    ld   (ix+TABLE_X_coord),a
968E: DD 77 07    ld   (ix+TABLE_new_X_high),a
9691: 78          ld   a,b
9692: E6 0F       and  $0F
9694: D6 08       sub  $08
9696: 81          add  a,c
9697: DD 77 01    ld   (ix+$01),a
969A: DD 77 02    ld   (ix+$02),a
969D: DD 36 14 00 ld   (ix+$14),$00
96A1: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
96A5: DD 36 18 00 ld   (ix+$18),$00
96A9: DD 36 17 00 ld   (ix+$17),$00
96AD: 3A F5 E0    ld   a,(ENEMY_TIMER_RESET)
96B0: 32 F6 E0    ld   (ENEMY_TIMER),a
96B3: CD 64 6C    call $6C64
96B6: DD 72 0B    ld   (ix+TABLE_X_Add_low),d
96B9: DD 73 0C    ld   (ix+TABLE_X_Add_high),e
96BC: DD 70 0D    ld   (ix+$0d),b
96BF: DD 71 0E    ld   (ix+$0e),c
96C2: CD 0A 97    call $970A
96C5: C8          ret  z
96C6: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
96CA: C9          ret

96CB: DD 35 00    dec  (ix+TABLE_STATUS)
96CE: DD 36 11 00 ld   (ix+$11),$00
96D2: DD 36 13 05 ld   (ix+ITEM_TYPE),$05
96D6: CD 2F 98    call $982F
96D9: 47          ld   b,a
96DA: E6 7F       and  $7F
96DC: C6 80       add  a,$80
96DE: DD 77 05    ld   (ix+TABLE_Y_coord),a
96E1: DD 77 09    ld   (ix+TABLE_new_Y_high),a
96E4: 18 99       jr   $967F
96E6: 06 03       ld   b,$03
96E8: 0E 20       ld   c,$20
96EA: FE 80       cp   $80
96EC: DD 7E 03    ld   a,(ix+TABLE_X_coord)
96EF: 38 02       jr   c,$96F3
96F1: 0E E0       ld   c,$E0
96F3: C5          push bc
96F4: CD 0A 97    call $970A
96F7: C1          pop  bc
96F8: C8          ret  z
96F9: DD 7E 03    ld   a,(ix+TABLE_X_coord)
96FC: 81          add  a,c
96FD: DD 77 03    ld   (ix+TABLE_X_coord),a
9700: DD 77 07    ld   (ix+TABLE_new_X_high),a
9703: 10 EE       djnz $96F3
9705: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
9709: C9          ret
970A: CD 93 8B    call $8B93
970D: A7          and  a
970E: C2 6A 97    jp   nz,$976A
9711: DD 7E 09    ld   a,(ix+TABLE_new_Y_high)
9714: 47          ld   b,a
9715: 3A 12 EF    ld   a,($EF12)
9718: E6 0F       and  $0F
971A: 80          add  a,b
971B: 47          ld   b,a
971C: DD 7E 07    ld   a,(ix+TABLE_new_X_high)
971F: C6 07       add  a,$07
9721: 4F          ld   c,a
9722: 3A 10 EF    ld   a,($EF10)
9725: 57          ld   d,a
9726: 3A 11 EF    ld   a,($EF11)
9729: 5F          ld   e,a
972A: 78          ld   a,b
972B: E6 F0       and  $F0
972D: 6F          ld   l,a
972E: 26 00       ld   h,$00
9730: 29          add  hl,hl
9731: 19          add  hl,de
9732: 79          ld   a,c
9733: CB 3F       srl  a
9735: 4F          ld   c,a
9736: CB 3F       srl  a
9738: CB 3F       srl  a
973A: E6 1E       and  $1E
973C: DF          rst	ADD_A_TO_HL
973D: 7C          ld   a,h
973E: E6 FB       and  $FB
9740: 67          ld   h,a
9741: 7E          ld   a,(hl)
9742: A7          and  a
9743: C8          ret  z
9744: 5F          ld   e,a
9745: 23          inc  hl
9746: 7E          ld   a,(hl)
9747: A7          and  a
9748: 28 03       jr   z,$974D
974A: 79          ld   a,c
974B: 2F          cpl
974C: 4F          ld   c,a
974D: 6B          ld   l,e
974E: 26 00       ld   h,$00
9750: 29          add  hl,hl
9751: 29          add  hl,hl
9752: 29          add  hl,hl
9753: 78          ld   a,b
9754: 0F          rrca
9755: 2F          cpl
9756: E6 07       and  $07
9758: DF          rst	ADD_A_TO_HL
9759: 11 64 64    ld   de,$6464
975C: 19          add  hl,de
975D: 56          ld   d,(hl)
975E: 79          ld   a,c
975F: E6 07       and  $07
9761: 21 6E 97    ld   hl,BIT_TABLE2
9764: DF          rst	ADD_A_TO_HL
9765: 7E          ld   a,(hl)
9766: A2          and  d
9767: 20 01       jr   nz,$976A
9769: C9          ret
976A: 3E 01       ld   a,$01
976C: A7          and  a
976D: C9          ret

BIT_TABLE2: 		db $80,$40,$20,$10,$08,$04,$02,$01		; Another bit table! why duplicate this twice!


; Group path. $97EF routes here only for a pending count. Inspect $B7C8 for the seven aliases.
9776: 3A 02 E0    ld   a,(FRAME_SYNC)
9779: E6 1F       and  $1F
977B: C0          ret  nz
977C: 3A 55 E0    ld   a,(ENEMY_SPRITE_COUNT)
977F: FE 02       cp   $02
9781: D0          ret  nc
9782: 21 EA 97    ld   hl,$97EA
9785: E5          push hl
9786: 3A BA E0    ld   a,(GROUP_INDEX)
9789: 21 C8 B7    ld   hl,$B7C8
978C: EF          rst	INDEX_ED_AT_2A_PLUS_HL
978D: D5          push de
978E: FD E1       pop  iy
9790: FD 4E 00    ld   c,(iy+$00)
9793: FD 23       inc  iy
9795: DD 21 00 E6 ld   ix,ENEMY_SPRITES
9799: 06 08       ld   b,$08
979B: DD 7E 00    ld   a,(ix+TABLE_STATUS)
979E: A7          and  a
979F: 28 08       jr   z,$97A9
97A1: 11 20 00    ld   de,$0020
97A4: DD 19       add  ix,de
97A6: 10 F3       djnz $979B
97A8: C9          ret
97A9: DD 35 00    dec  (ix+TABLE_STATUS)
97AC: FD 7E 00    ld   a,(iy+$00)
97AF: DD 77 03    ld   (ix+TABLE_X_coord),a
97B2: DD 77 07    ld   (ix+TABLE_new_X_high),a
97B5: FD 7E 01    ld   a,(iy+$01)
97B8: DD 77 05    ld   (ix+TABLE_Y_coord),a
97BB: DD 77 09    ld   (ix+TABLE_new_Y_high),a
97BE: FD 7E 03    ld   a,(iy+$03)
97C1: DD 77 16    ld   (ix+$16),a
97C4: FD 7E 02    ld   a,(iy+$02)
97C7: DD 77 17    ld   (ix+$17),a
97CA: FD 7E 04    ld   a,(iy+$04)
97CD: DD 77 13    ld   (ix+ITEM_TYPE),a
97D0: DD 36 0F 00 ld   (ix+$0f),$00
97D4: DD 36 11 00 ld   (ix+$11),$00
97D8: DD 36 14 00 ld   (ix+$14),$00
97DC: DD 36 15 00 ld   (ix+TABLE_COUNTDOWN),$00
97E0: 11 05 00    ld   de,$0005
97E3: FD 19       add  iy,de
97E5: 0D          dec  c
97E6: C8          ret  z
97E7: C3 A1 97    jp   $97A1
97EA: 21 BB E0    ld   hl,GROUP_REMAINING
97ED: 35          dec  (hl)
97EE: C9          ret

; CP B / RET C at $9807 accepts equality. A threshold of three permits the fourth entrant.
97EF: 3A 1A E1    ld   a,($E11A)
97F2: A7          and  a
97F3: C0          ret  nz
97F4: 3A BB E0    ld   a,(GROUP_REMAINING)
97F7: A7          and  a
97F8: C2 76 97    jp   nz,$9776
97FB: 3A F6 E0    ld   a,(ENEMY_TIMER)
97FE: A7          and  a
97FF: C0          ret  nz
9800: 3A 55 E0    ld   a,(ENEMY_SPRITE_COUNT)
9803: 47          ld   b,a
9804: 3A F4 E0    ld   a,(MAX_ENEMY)
9807: B8          cp   b
9808: D8          ret  c
9809: 3A 9F E0    ld   a,(AREA_END)
980C: A7          and  a
980D: 28 06       jr   z,$9815
980F: 21 A0 E0    ld   hl,ENDING_ENEMIES
9812: 7E          ld   a,(hl)
9813: A7          and  a
9814: C8          ret  z
9815: CD FA 94    call $94FA
9818: C9          ret
9819: 21 25 98    ld   hl,$9825
981C: 11 C0 EE    ld   de,$EEC0
981F: 01 0A 00    ld   bc,$000A
9822: ED B0       ldir
9824: C9          ret

9825:		db	$af, $e1, $32, $7d, $4b, $00, $96, $c8, $64, $19


; Ten-byte rolling pool. The frame and Joe sprite state feed subsequent entry choices.
982F: E5          push hl
9830: D5          push de
9831: C5          push bc
9832: 3A C0 EE    ld   a,($EEC0)
9835: 47          ld   b,a
9836: 3A 02 E0    ld   a,(FRAME_SYNC)
9839: 80          add  a,b
983A: 47          ld   b,a
983B: 3A 38 FF    ld   a,(PLAYER_SPRITE)
983E: 80          add  a,b
983F: 21 C1 EE    ld   hl,$EEC1
9842: 11 C0 EE    ld   de,$EEC0
9845: ED A0       ldi
9847: ED A0       ldi
9849: ED A0       ldi
984B: ED A0       ldi
984D: ED A0       ldi
984F: ED A0       ldi
9851: ED A0       ldi
9853: ED A0       ldi
9855: ED A0       ldi
9857: 32 C9 EE    ld   ($EEC9),a
985A: C1          pop  bc
985B: D1          pop  de
985C: E1          pop  hl
985D: C9          ret
985E: C9          ret
985F: 21 79 D1    ld   hl,$D179
9862: 22 6B E0    ld   ($E06B),hl
9865: 21 D6 D0    ld   hl,$D0D6
9868: 22 91 E0    ld   ($E091),hl
986B: AF          xor  a
986C: 32 17 E0    ld   ($E017),a
986F: 32 B8 E0    ld   ($E0B8),a
9872: 32 B9 E0    ld   ($E0B9),a
9875: CD E6 98    call $98E6
9878: CD AB 98    call $98AB
987B: CD CB 98    call $98CB
987E: CD 8D 98    call $988D
9881: 3E 60       ld   a,$60
9883: 32 6F E0    ld   ($E06F),a
9886: CD BB 86    call SFX_STOP_MUS
9889: CD F7 86    call SFX_INTOHIGH
988C: C9          ret
988D: DD 21 00 E2 ld   ix,PLAYER_BULLETS
9891: 06 04       ld   b,$04
9893: 11 10 00    ld   de,$0010
9896: CD A2 98    call $98A2
9899: DD 21 C0 E2 ld   ix,ENEMY_BULLETS
989D: 06 0A       ld   b,$0A
989F: 11 04 00    ld   de,$0004
98A2: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
98A6: DD 19       add  ix,de
98A8: 10 F8       djnz $98A2
98AA: C9          ret


98AB: DD 21 00 E1 ld   ix,PLAYER_DATA
98AF: FD 21 38 FF ld   iy,PLAYER_SPRITE
98B3: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
98B7: DD 36 03 2C ld   (ix+TABLE_X_coord),$2C
98BB: DD 36 05 40 ld   (ix+TABLE_Y_coord),$40
98BF: 11 C5 98    ld   de,$98C5
98C2: C3 88 2B    jp   HW_SPRITE_UPDATER
98C5: 20 00       jr   nz,$98C7
98C7: 01 06 00    ld   bc,$0006
98CA: E0          ret  po
98CB: DD 21 08 E1 ld   ix,$E108
98CF: FD 21 40 FF ld   iy,HW_SPRITE_80
98D3: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
98D7: DD 36 03 2C ld   (ix+TABLE_X_coord),$2C
98DB: DD 36 05 AC ld   (ix+TABLE_Y_coord),$AC
98DF: 1E F7       ld   e,$F7
98E1: 16 80       ld   d,$80
98E3: C3 D8 1C    jp   SPRITE_UPDATE_DE
98E6: 11 07 99    ld   de,$9907
98E9: 21 D6 D0    ld   hl,$D0D6
98EC: 0E 03       ld   c,$03
98EE: 06 0A       ld   b,$0A
98F0: E5          push hl
98F1: CB D4       set  2,h
98F3: 36 00       ld   (hl),$00
98F5: CB 94       res  2,h
98F7: 1A          ld   a,(de)
98F8: 77          ld   (hl),a
98F9: 3E 40       ld   a,$40
98FB: DF          rst	ADD_A_TO_HL
98FC: 13          inc  de
98FD: 10 F2       djnz $98F1
98FF: E1          pop  hl
9900: 0D          dec  c
9901: C8          ret  z
9902: 2D          dec  l
9903: 2D          dec  l
9904: 18 E8       jr   $98EE
9906: C9          ret


; Thirty shootable characters in screen order. See $9925.
NAME_TARGETS:
9907:   db  $41,$42,$43,$44,$45
990C:   db  $46,$47,$48,$49,$4A
9911:   db  $4B,$4C,$4D,$4E,$4F
9916:   db  $50,$51,$52,$53,$54
991B:   db  $55,$56,$57,$58,$59
9920:   db  $5A,$5B,$5C,$5D,$7E   ; Z, $5B, $5C, delete, finish

9925: 3A B8 E0    ld   a,($E0B8)
9928: A7          and  a
9929: 20 2C       jr   nz,$9957
992B: CD 85 99    call $9985
992E: CD BF 99    call $99BF
9931: CD 4D 9A    call $9A4D
9934: CD 41 99    call $9941
9937: CD DB 9A    call $9ADB
993A: CD 3F 9B    call $9B3F
993D: CD 03 9C    call $9C03
9940: C9          ret
9941: DD 7E 03    ld   a,(ix+TABLE_X_coord)
9944: 0F          rrca
9945: 0F          rrca
9946: E6 03       and  $03
9948: 21 3F 9C    ld   hl,$9C3F
994B: FD 21 38 FF ld   iy,PLAYER_SPRITE
994F: EF          rst	INDEX_ED_AT_2A_PLUS_HL
9950: FD 73 00    ld   (iy+sprite_number),e
9953: FD 72 04    ld   (iy+sprite2_number),d
9956: C9          ret

9957: CD 3F 9B    call $9B3F
995A: CD 03 9C    call $9C03
995D: DD 21 00 E2 ld   ix,PLAYER_BULLETS
9961: 11 10 00    ld   de,$0010
9964: 06 04       ld   b,$04	; Player bullets max 4
9966: CD 7A 99    call $997A
9969: C0          ret  nz
996A: DD 21 C0 E2 ld   ix,ENEMY_BULLETS
996E: 11 04 00    ld   de,$0004
9971: 06 0A       ld   b,$0A	; Enemy bullets max 10
9973: CD 7A 99    call $997A
9976: C0          ret  nz
9977: C3 A9 99    jp   $99A9

997A: DD 7E 00    ld   a,(ix+TABLE_STATUS)
997D: A7          and  a
997E: C0          ret  nz
997F: DD 19       add  ix,de
9981: 10 F7       djnz $997A
9983: AF          xor  a
9984: C9          ret

9985: 3A 70 E0    ld   a,($E070)
9988: A7          and  a
9989: 28 05       jr   z,$9990
998B: 3D          dec  a
998C: 32 70 E0    ld   ($E070),a
998F: C9          ret

9990: 3E 3C       ld   a,$3C
9992: 32 70 E0    ld   ($E070),a
9995: 21 6F E0    ld   hl,$E06F
9998: 7E          ld   a,(hl)
9999: D6 01       sub  $01
999B: 27          daa
999C: DA F5 9B    jp   c,$9BF5
999F: 77          ld   (hl),a
99A0: 21 3C D1    ld   hl,$D13C
99A3: 0E 01       ld   c,$01
99A5: C3 9C 9C    jp   PRINT_NUMBER
99A8: C9          ret

99A9: 3E 01       ld   a,$01
99AB: 32 17 E0    ld   ($E017),a
99AE: 11 9A EE    ld   de,$EE9A
99B1: 21 79 D1    ld   hl,$D179
99B4: 06 0A       ld   b,$0A
99B6: 7E          ld   a,(hl)
99B7: 12          ld   (de),a
99B8: 3E 20       ld   a,$20
99BA: DF          rst	ADD_A_TO_HL
99BB: 13          inc  de
99BC: 10 F8       djnz $99B6
99BE: C9          ret

99BF: DD 21 00 E1 ld   ix,PLAYER_DATA
99C3: FD 21 38 FF ld   iy,PLAYER_SPRITE
99C7: DD 7E 00    ld   a,(ix+TABLE_STATUS)
99CA: A7          and  a
99CB: 28 3D       jr   z,$9A0A
99CD: 06 02       ld   b,$02
99CF: DD 7E 01    ld   a,(ix+$01)
99D2: A7          and  a
99D3: 28 02       jr   z,$99D7
99D5: 06 FE       ld   b,$FE
99D7: DD 7E 03    ld   a,(ix+TABLE_X_coord)
99DA: 80          add  a,b
99DB: DD 77 03    ld   (ix+TABLE_X_coord),a
99DE: DD 77 0B    ld   (ix+TABLE_X_Add_low),a
99E1: FD 77 0A    ld   (iy+sprite3_x),a
99E4: CD BF 98    call $98BF
99E7: DD 35 00    dec  (ix+TABLE_STATUS)
99EA: C0          ret  nz
99EB: 21 B9 E0    ld   hl,$E0B9
99EE: ED 5B 91 E0 ld   de,($E091)
99F2: DD 7E 01    ld   a,(ix+$01)
99F5: A7          and  a
99F6: 20 09       jr   nz,$9A01
99F8: 34          inc  (hl)
99F9: 21 40 00    ld   hl,$0040
99FC: 19          add  hl,de
99FD: 22 91 E0    ld   ($E091),hl
9A00: C9          ret

9A01: 35          dec  (hl)
9A02: 21 C0 FF    ld   hl,$FFC0
9A05: 19          add  hl,de
9A06: 22 91 E0    ld   ($E091),hl
9A09: C9          ret

9A0A: 3A 19 E0    ld   a,(PLAYER_UP)
9A0D: E6 01       and  $01
9A0F: 28 0F       jr   z,$9A20
9A11: 3A 11 E0    ld   a,(JOYSTICK2_LEFT)
9A14: E6 01       and  $01
9A16: 20 17       jr   nz,$9A2F
9A18: 3A 10 E0    ld   a,(JOYSTICK2_RIGHT)
9A1B: E6 01       and  $01
9A1D: 20 1F       jr   nz,$9A3E
9A1F: C9          ret

9A20: 3A 09 E0    ld   a,(JOYSTICK1_LEFT)
9A23: E6 01       and  $01
9A25: 20 08       jr   nz,$9A2F
9A27: 3A 08 E0    ld   a,(JOYSTICK1_RIGHT)
9A2A: E6 01       and  $01
9A2C: 20 10       jr   nz,$9A3E
9A2E: C9          ret

9A2F: DD 7E 03    ld   a,(ix+TABLE_X_coord)
9A32: FE 2C       cp   $2C
9A34: C8          ret  z
9A35: DD 36 01 01 ld   (ix+$01),$01
9A39: DD 36 00 08 ld   (ix+TABLE_STATUS),$08
9A3D: C9          ret

9A3E: DD 7E 03    ld   a,(ix+TABLE_X_coord)
9A41: FE BC       cp   $BC
9A43: C8          ret  z
9A44: DD 36 01 00 ld   (ix+$01),$00
9A48: DD 36 00 08 ld   (ix+TABLE_STATUS),$08
9A4C: C9          ret

9A4D: DD 21 08 E1 ld   ix,$E108
9A51: FD 21 40 FF ld   iy,HW_SPRITE_80
9A55: DD 7E 00    ld   a,(ix+TABLE_STATUS)
9A58: A7          and  a
9A59: 28 3D       jr   z,$9A98
9A5B: 06 02       ld   b,$02
9A5D: DD 7E 01    ld   a,(ix+$01)
9A60: A7          and  a
9A61: 28 02       jr   z,$9A65
9A63: 06 FE       ld   b,$FE
9A65: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
9A68: 80          add  a,b
9A69: DD 77 05    ld   (ix+TABLE_Y_coord),a
9A6C: CD DF 98    call $98DF
9A6F: DD 35 00    dec  (ix+TABLE_STATUS)
9A72: C0          ret  nz
9A73: 21 B9 E0    ld   hl,$E0B9
9A76: ED 5B 91 E0 ld   de,($E091)
9A7A: DD 7E 01    ld   a,(ix+$01)
9A7D: A7          and  a
9A7E: 20 0C       jr   nz,$9A8C
9A80: 7E          ld   a,(hl)
9A81: C6 F6       add  a,$F6
9A83: 77          ld   (hl),a
9A84: 21 02 00    ld   hl,$0002
9A87: 19          add  hl,de
9A88: 22 91 E0    ld   ($E091),hl
9A8B: C9          ret

9A8C: 7E          ld   a,(hl)
9A8D: C6 0A       add  a,$0A
9A8F: 77          ld   (hl),a
9A90: 21 FE FF    ld   hl,$FFFE
9A93: 19          add  hl,de
9A94: 22 91 E0    ld   ($E091),hl
9A97: C9          ret

9A98: 3A 19 E0    ld   a,(PLAYER_UP)
9A9B: E6 01       and  $01
9A9D: 28 0F       jr   z,$9AAE
9A9F: 3A 13 E0    ld   a,(JOYSTICK2_UP)
9AA2: E6 01       and  $01
9AA4: 20 17       jr   nz,$9ABD
9AA6: 3A 12 E0    ld   a,(JOYSTICK2_DOWN)
9AA9: E6 01       and  $01
9AAB: 20 1F       jr   nz,$9ACC
9AAD: C9          ret

9AAE: 3A 0B E0    ld   a,(JOYSTICK1_UP)
9AB1: E6 01       and  $01
9AB3: 20 08       jr   nz,$9ABD
9AB5: 3A 0A E0    ld   a,(JOYSTICK1_DOWN)
9AB8: E6 01       and  $01
9ABA: 20 10       jr   nz,$9ACC
9ABC: C9          ret

9ABD: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
9AC0: FE AC       cp   $AC
9AC2: C8          ret  z
9AC3: DD 36 01 00 ld   (ix+$01),$00
9AC7: DD 36 00 08 ld   (ix+TABLE_STATUS),$08
9ACB: C9          ret

9ACC: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
9ACF: FE 8C       cp   $8C
9AD1: C8          ret  z
9AD2: DD 36 01 01 ld   (ix+$01),$01
9AD6: DD 36 00 08 ld   (ix+TABLE_STATUS),$08
9ADA: C9          ret

9ADB: 21 0C E0    ld   hl,JOYSTICK1_FIRE1
9ADE: 3A 19 E0    ld   a,(PLAYER_UP)
9AE1: E6 01       and  $01
9AE3: 28 03       jr   z,$9AE8
9AE5: 21 14 E0    ld   hl,JOYSTICK2_FIRE1
9AE8: 7E          ld   a,(hl)
9AE9: E6 07       and  $07
9AEB: FE 01       cp   $01
9AED: C0          ret  nz
9AEE: DD 21 00 E2 ld   ix,PLAYER_BULLETS
9AF2: FD 21 48 FF ld   iy,BULLET_SPRITES
9AF6: 11 04 00    ld   de,$0004
9AF9: 01 10 00    ld   bc,$0010
9AFC: 26 04       ld   h,$04
9AFE: DD 7E 00    ld   a,(ix+TABLE_STATUS)
9B01: A7          and  a
9B02: 28 09       jr   z,$9B0D
9B04: DD 09       add  ix,bc
9B06: FD 19       add  iy,de
9B08: 25          dec  h
9B09: C8          ret  z
9B0A: C3 FE 9A    jp   $9AFE
9B0D: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
9B11: 3A 03 E1    ld   a,(PLAYER_X)
9B14: FD 77 02    ld   (iy+sprite_x),a
9B17: 3A 0D E1    ld   a,($E10D)
9B1A: DD 77 04    ld   (ix+TABLE_X_low),a
9B1D: 3A 05 E1    ld   a,(PLAYER_Y)
9B20: FD 77 03    ld   (iy+sprite_y),a
9B23: FD 36 00 B5 ld   (iy+sprite_number),$B5
9B27: FD 36 01 00 ld   (iy+sprite_flags),$00
9B2B: 3A B9 E0    ld   a,($E0B9)
9B2E: 21 07 99    ld   hl,$9907
9B31: E7          rst	INDEX_A_PLUS_HL
9B32: DD 77 01    ld   (ix+$01),a
9B35: 2A 91 E0    ld   hl,($E091)
9B38: DD 74 02    ld   (ix+$02),h
9B3B: DD 75 03    ld   (ix+TABLE_X_coord),l
9B3E: C9          ret

9B3F: DD 21 00 E2 ld   ix,PLAYER_BULLETS
9B43: FD 21 48 FF ld   iy,BULLET_SPRITES
9B47: 06 04       ld   b,$04
9B49: C5          push bc
9B4A: DD 7E 00    ld   a,(ix+TABLE_STATUS)
9B4D: A7          and  a
9B4E: 28 03       jr   z,$9B53
9B50: CD 61 9B    call $9B61
9B53: C1          pop  bc
9B54: 11 10 00    ld   de,$0010
9B57: DD 19       add  ix,de
9B59: 11 04 00    ld   de,$0004
9B5C: FD 19       add  iy,de
9B5E: 10 E9       djnz $9B49
9B60: C9          ret

9B61: FD 34 03    inc  (iy+sprite_y)
9B64: FD 34 03    inc  (iy+sprite_y)
9B67: FD 34 03    inc  (iy+sprite_y)
9B6A: DD 7E 04    ld   a,(ix+TABLE_X_low)
9B6D: FD 96 03    sub  (iy+sprite_y)
9B70: D0          ret  nc
9B71: 3A B8 E0    ld   a,($E0B8)
9B74: A7          and  a
9B75: C2 FA 9B    jp   nz,$9BFA
9B78: DD 7E 01    ld   a,(ix+$01)
9B7B: FE 7E       cp   $7E
9B7D: 28 76       jr   z,$9BF5
9B7F: FE 5D       cp   $5D
9B81: 28 4F       jr   z,$9BD2
9B83: DD 66 01    ld   h,(ix+$01)
9B86: DD 56 02    ld   d,(ix+$02)
9B89: DD 5E 03    ld   e,(ix+TABLE_X_coord)
9B8C: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
9B90: FD 36 02 00 ld   (iy+sprite_x),$00
9B94: D9          exx
9B95: DD E5       push ix
9B97: DD 21 C0 E2 ld   ix,ENEMY_BULLETS
9B9B: 11 04 00    ld   de,$0004
9B9E: DD 7E 00    ld   a,(ix+TABLE_STATUS)
9BA1: A7          and  a
9BA2: 28 05       jr   z,$9BA9
9BA4: DD 19       add  ix,de
9BA6: C3 9E 9B    jp   $9B9E
9BA9: D9          exx
9BAA: DD 36 00 60 ld   (ix+TABLE_STATUS),$60
9BAE: DD 74 01    ld   (ix+$01),h
9BB1: DD 72 02    ld   (ix+$02),d
9BB4: DD 73 03    ld   (ix+TABLE_X_coord),e
9BB7: DD E1       pop  ix
9BB9: 7C          ld   a,h
9BBA: 2A 6B E0    ld   hl,($E06B)
9BBD: 77          ld   (hl),a
9BBE: 11 20 00    ld   de,$0020
9BC1: 19          add  hl,de
9BC2: 22 6B E0    ld   ($E06B),hl
9BC5: 11 B9 D2    ld   de,$D2B9
9BC8: 7C          ld   a,h
9BC9: BA          cp   d
9BCA: C0          ret  nz
9BCB: 7D          ld   a,l
9BCC: BB          cp   e
9BCD: C0          ret  nz
9BCE: C3 F5 9B    jp   $9BF5
9BD1: C9          ret

9BD2: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
9BD6: FD 36 02 00 ld   (iy+sprite_x),$00
9BDA: 11 79 D1    ld   de,$D179
9BDD: 2A 6B E0    ld   hl,($E06B)
9BE0: 7C          ld   a,h
9BE1: BA          cp   d
9BE2: 20 04       jr   nz,$9BE8
9BE4: 7D          ld   a,l
9BE5: BB          cp   e
9BE6: 28 0A       jr   z,$9BF2
9BE8: 11 E0 FF    ld   de,$FFE0
9BEB: 19          add  hl,de
9BEC: 22 6B E0    ld   ($E06B),hl
9BEF: 36 2E       ld   (hl),$2E
9BF1: C9          ret

9BF2: 36 2E       ld   (hl),$2E
9BF4: C9          ret

9BF5: 3E 01       ld   a,$01
9BF7: 32 B8 E0    ld   ($E0B8),a
9BFA: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
9BFE: FD 36 02 00 ld   (iy+sprite_x),$00
9C02: C9          ret

9C03: DD 21 C0 E2 ld   ix,ENEMY_BULLETS
9C07: 11 04 00    ld   de,$0004
9C0A: 06 0A       ld   b,$0A
9C0C: D9          exx
9C0D: DD 7E 00    ld   a,(ix+TABLE_STATUS)
9C10: A7          and  a
9C11: 28 03       jr   z,$9C16
9C13: CD 1C 9C    call $9C1C
9C16: D9          exx
9C17: DD 19       add  ix,de
9C19: 10 F1       djnz $9C0C
9C1B: C9          ret
9C1C: DD 35 00    dec  (ix+TABLE_STATUS)

9C1F: 28 3C       jr   z,$9C5D
9C21: DD 7E 00    ld   a,(ix+TABLE_STATUS)
9C24: 0F          rrca
9C25: E6 07       and  $07
9C27: 47          ld   b,a
9C28: E6 03       and  $03
9C2A: FE 02       cp   $02
9C2C: 28 29       jr   z,$9C57
9C2E: 78          ld   a,b
9C2F: 21 47 9C    ld   hl,$9C47
9C32: EF          rst	INDEX_ED_AT_2A_PLUS_HL
9C33: CD 65 9C    call $9C65
9C36: DD 7E 01    ld   a,(ix+$01)
9C39: 83          add  a,e
9C3A: 77          ld   (hl),a
9C3B: CB D4       set  2,h
9C3D: 72          ld   (hl),d
9C3E: C9          ret

9c3f:		db	$05, $0d, $06, $0e, $07, $0f, $06, $0e
9c47:		db	$00, $00, $40, $00, $40, $00, $40, $20
		db	$00, $20, $20, $20, $20, $00, $20, $00

9C57: CD 65 9C    call $9C65
9C5A: 36 7F       ld   (hl),$7F
9C5C: C9          ret

9C5D: CD 65 9C    call $9C65
9C60: DD 7E 01    ld   a,(ix+$01)
9C63: 77          ld   (hl),a
9C64: C9          ret

9C65: DD 66 02    ld   h,(ix+$02)
9C68: DD 6E 03    ld   l,(ix+TABLE_X_coord)
9C6B: C9          ret

9C6C: C9          ret


		; Prints text to the character memory, source is in HL registers
		; First two bytes define the destination address in Lo/Hi in Front character memory
		; Next byte is the colour Ram value
		; Then all text up until $40 "@" is found then exit
PRINT_CHARACTER_TEXT:
EVENT:
9C6D: 5E          ld   e,(hl)	; Desgination address low into E
9C6E: 23          inc  hl	; next byte
9C6F: 56          ld   d,(hl)	; Destination address High into D for the address
9C70: 23          inc  hl	; next byte
9C71: 4E          ld   c,(hl)	; Next c is colour
9C72: 23          inc  hl	; next byte
9C73: EB          ex   de,hl	; Swap de - lh address - so now HL is the video RAM
9C74: 1A          ld   a,(de)	; Now start loading the text string
9C75: FE 40       cp   $40	; Check for end of string
9C77: C8          ret  z	; job done return.
9C78: 77          ld   (hl),a	; Save to video ram
9C79: CB D4       set  2,h	; Change desgination to the Colour Memory Address (ie from $d000 to $d4000)
9C7B: 71          ld   (hl),c	; write the colour
9C7C: CB 94       res  2,h	; Change back to the Character Memory Address
9C7E: 3E 20       ld   a,$20	; Add 32 to destination because screen is stored on the side this is next character visually.
9C80: DF          rst	ADD_A_TO_HL	; call ADD_A_TO_HL
9C81: 13          inc  de	; increment source memory
9C82: 18 F0       jr   $9C74	; jmp back until completed.

		; Prints Spaces to the character memory where text would of been before, source is in HL registers
		; First two bytes define the destination address in Lo/Hi in Front character memory
		; Next byte is the colour Ram value
		; Then all text up until $40 "@" is found then exit
REMOVE_CHARACTER_WITH_SPACE:
9C84: 5E          ld   e,(hl)	; Destination address Low into E
9C85: 23          inc  hl	; Next byte
9C86: 56          ld   d,(hl)	; Destination address High into D for the character RAM
9C87: 23          inc  hl
9C88: 4E          ld   c,(hl)	; Colour Palette Valur
9C89: 23          inc  hl	; next byte
9C8A: EB          ex   de,hl	; swap over so HL is video RAM
9C8B: 1A          ld   a,(de)	; Read
9C8C: FE 40       cp   $40	; Check Delimeter character "@"
9C8E: C8          ret  z	; exit if true
9C8F: 36 20       ld   (hl),$20	; otherwise write space chracter
9C91: CB D4       set  2,h	; and now set colour ram; technically no point as it's a blank space anyhow
9C93: 71          ld   (hl),c	; save it
9C94: CB 94       res  2,h	; back to character ram
9C96: 3E 20       ld   a,$20	; next position. ( remember 32 is next character due to sideways screen orinatation
9C98: DF          rst	ADD_A_TO_HL	; call ADD_A_TO_HL
9C99: 13          inc  de	; next character
9C9A: 18 EF       jr   $9C8B	; until completed

		; hl is destination address in Character memory, c is colour memory value, a is number
PRINT_NUMBER:
9C9C: 47          ld   b,a	; save copy of original value to background
9C9D: 0F          rrca	; top 4 bits down to lower 4 bits
9C9E: 0F          rrca
9C9F: 0F          rrca
9CA0: 0F          rrca
9CA1: E6 0F       and  $0F	; remove any carry flag bits
9CA3: CD A9 9C    call $9CA9	; print this number first
9CA6: 78          ld   a,b	; get back original
9CA7: E6 0F       and  $0F	; now do lower bits
9CA9: 77          ld   (hl),a	; save to character memory
9CAA: CB D4       set  2,h	; adjust for character colour
9CAC: 71          ld   (hl),c	; save colour
9CAD: CB 94       res  2,h	; set back character memory
9CAF: 3E 20       ld   a,$20	; now add 32 for next position (side ways visuals hence 32 is next space)
9CB1: DF          rst	ADD_A_TO_HL	; call ADD_A_TO_HL
9CB2: C9          ret	; exit

SHOW_PLAYER_SCORE:
9CB3: 3E 00       ld   a,$00	; Character Screen colour
9CB5: 4F          ld   c,a
9CB6: 21 1E D1    ld   hl,$D11E	; x=8, y=1 position
9CB9: 36 30       ld   (hl),$30	; "0" to print
9CBB: CB D4       set  2,h	; point to Character colour memory
9CBD: 71          ld   (hl),c	; set colour memory as c=0
9CBE: 21 5E D0    ld   hl,$D05E	; Screen position x=02, y=01
9CC1: 11 91 EE    ld   de,PLAYER1_SCORE	; Player1 Score Value
9CC4: C3 1F 9D    jp   DISPLAY_SCORE
9CC7: C9          ret

SHOW_PLAYER2_SCORE:
9CC8: 3E 00       ld   a,$00	; colour
9CCA: 4F          ld   c,a	; keep in c
9CCB: 21 BE D3    ld   hl,$D3BE	; x=29, y=1
9CCE: 36 30       ld   (hl),$30	; Print "0" to video RAM
9CD0: CB D4       set  2,h	; point to Color RAM
9CD2: 71          ld   (hl),c	; set colour
9CD3: 21 FE D2    ld   hl,$D2FE	; Screen position  x=23, y=01
9CD6: 11 94 EE    ld   de,PLAYER2_SCORE	; Player2 Score Value
9CD9: C3 1F 9D    jp   DISPLAY_SCORE

SHOW_HIGH_SCORE:
9CDC: 3E 00       ld   a,$00
9CDE: 4F          ld   c,a
9CDF: 21 5E D2    ld   hl,$D25E	; Screen position x=18, y=01
9CE2: 36 30       ld   (hl),$30	; Print "0"
9CE4: CB D4       set  2,h
9CE6: 71          ld   (hl),c	; Colour Ram
9CE7: CB 94       res  2,h
9CE9: 21 9E D1    ld   hl,$D19E	; Screen position x=12, y=01
9CEC: 11 97 EE    ld   de,HI_SCORE
9CEF: C3 1F 9D    jp   DISPLAY_SCORE

9CF2: 47          ld   b,a
9CF3: 0F          rrca
9CF4: 0F          rrca
9CF5: 0F          rrca
9CF6: 0F          rrca
9CF7: E6 0F       and  $0F
9CF9: CA 01 9D    jp   z,$9D01
9CFC: CD A9 9C    call $9CA9
9CFF: 18 0F       jr   $9D10
9D01: 08          ex   af,af'
9D02: 7E          ld   a,(hl)
9D03: FE 20       cp   $20
9D05: 28 06       jr   z,$9D0D
9D07: 08          ex   af,af'
9D08: CD A9 9C    call $9CA9
9D0B: 18 03       jr   $9D10
9D0D: 3E 20       ld   a,$20	; Next character position
9D0F: DF          rst	ADD_A_TO_HL
9D10: 78          ld   a,b
9D11: E6 0F       and  $0F
9D13: C2 A9 9C    jp   nz,$9CA9
9D16: 7E          ld   a,(hl)
9D17: FE 20       cp   $20
9D19: C8          ret  z
9D1A: C3 A9 9C    jp   $9CA9
9D1D: C9          ret
9D1E: C9          ret

		; Print Scrore called when new score value has been changed.
		; Value to print passed in DE

DISPLAY_SCORE:
9D1F: AF          xor  a	; clear A
9D20: 32 45 E0    ld   ($E045),a	; character 0
9D23: 3E 06       ld   a,$06	; count for how many digits to print for score
9D25: 32 46 E0    ld   ($E046),a
9D28: 1A          ld   a,(de)	; Store value
9D29: 13          inc  de
9D2A: 47          ld   b,a
9D2B: 0F          rrca	; shift top 4 bits down for value
9D2C: 0F          rrca
9D2D: 0F          rrca
9D2E: 0F          rrca
9D2F: E6 0F       and  $0F	; only printing 0 - 9 ( no hex used in digits )
9D31: 28 1B       jr   z,$9D4E
9D33: 32 45 E0    ld   ($E045),a
9D36: 77          ld   (hl),a
9D37: CB D4       set  2,h
9D39: 71          ld   (hl),c
9D3A: CB 94       res  2,h
9D3C: 3E 20       ld   a,$20
9D3E: DF          rst	ADD_A_TO_HL
9D3F: 3A 46 E0    ld   a,($E046)	; next character
9D42: 3D          dec  a	; countdown until all printed
9D43: C8          ret  z
9D44: 32 46 E0    ld   ($E046),a	; save count
9D47: E6 01       and  $01	; use position for high low nybble score in each byte
9D49: 28 DD       jr   z,$9D28
9D4B: 78          ld   a,b
9D4C: 18 E1       jr   $9D2F

9D4E: 08          ex   af,af'	; keep printed value for 2nd half to print later
9D4F: 3A 45 E0    ld   a,($E045)
9D52: A7          and  a
9D53: 28 E7       jr   z,$9D3C
9D55: 08          ex   af,af'
9D56: 18 DE       jr   $9D36
9D58: 3A 08 E0    ld   a,(JOYSTICK1_RIGHT)
9D5B: E6 07       and  $07
9D5D: FE 01       cp   $01
9D5F: 28 1C       jr   z,$9D7D
9D61: 3A 09 E0    ld   a,(JOYSTICK1_LEFT)
9D64: E6 07       and  $07
9D66: FE 01       cp   $01
9D68: 28 18       jr   z,$9D82
9D6A: 3A 0B E0    ld   a,(JOYSTICK1_UP)
9D6D: E6 07       and  $07
9D6F: FE 01       cp   $01
9D71: 28 14       jr   z,$9D87
9D73: 3A 0A E0    ld   a,(JOYSTICK1_DOWN)
9D76: E6 07       and  $07
9D78: FE 01       cp   $01
9D7A: 28 10       jr   z,$9D8C
9D7C: C9          ret
9D7D: 11 00 05    ld   de,$0500
9D80: FF          rst  ADD_DE_TO_EVENT
9D81: C9          ret
9D82: 11 01 05    ld   de,$0501
9D85: FF          rst  ADD_DE_TO_EVENT
9D86: C9          ret
9D87: 11 03 05    ld   de,$0503
9D8A: FF          rst  ADD_DE_TO_EVENT
9D8B: C9          ret
9D8C: 11 05 05    ld   de,$0505
9D8F: FF          rst  ADD_DE_TO_EVENT
9D90: C9          ret
9D91: AF          xor  a
9D92: 32 49 E0    ld   ($E049),a
9D95: 32 48 E0    ld   ($E048),a
9D98: C9          ret

9D99: CD C9 9D    call $9DC9
9D9C: CD A0 9D    call $9DA0
9D9F: C9          ret

9DA0: 3A 49 E0    ld   a,($E049)
9DA3: 4F          ld   c,a
9DA4: 3A 48 E0    ld   a,($E048)
9DA7: 21 A4 D9    ld   hl,$D9A4
9DAA: CD B0 9D    call $9DB0
9DAD: 21 A4 D8    ld   hl,$D8A4
9DB0: D9          exx
9DB1: 06 04       ld   b,$04
9DB3: D9          exx
9DB4: 06 08       ld   b,$08
9DB6: 77          ld   (hl),a
9DB7: CB D4       set  2,h
9DB9: 71          ld   (hl),c
9DBA: CB 94       res  2,h
9DBC: 3C          inc  a
9DBD: 2C          inc  l
9DBE: 10 F6       djnz $9DB6
9DC0: 11 D8 FF    ld   de,$FFD8
9DC3: 19          add  hl,de
9DC4: D9          exx
9DC5: 10 EC       djnz $9DB3
9DC7: D9          exx
9DC8: C9          ret
9DC9: CD D3 9D    call $9DD3
9DCC: CD F3 9D    call $9DF3
9DCF: CD 14 9E    call $9E14
9DD2: C9          ret
9DD3: 3A 08 E0    ld   a,(JOYSTICK1_RIGHT)
9DD6: E6 07       and  $07
9DD8: FE 03       cp   $03
9DDA: 28 0F       jr   z,$9DEB
9DDC: 3A 09 E0    ld   a,(JOYSTICK1_LEFT)
9DDF: E6 07       and  $07
9DE1: FE 03       cp   $03
9DE3: C0          ret  nz
9DE4: 21 49 E0    ld   hl,$E049
9DE7: 7E          ld   a,(hl)
9DE8: 3C          inc  a
9DE9: 77          ld   (hl),a
9DEA: C9          ret
9DEB: 21 49 E0    ld   hl,$E049
9DEE: 7E          ld   a,(hl)
9DEF: D6 10       sub  $10
9DF1: 77          ld   (hl),a
9DF2: C9          ret
9DF3: 3A 0B E0    ld   a,(JOYSTICK1_UP)
9DF6: E6 07       and  $07
9DF8: FE 03       cp   $03
9DFA: 28 10       jr   z,$9E0C
9DFC: 3A 0A E0    ld   a,(JOYSTICK1_DOWN)
9DFF: E6 07       and  $07
9E01: FE 03       cp   $03
9E03: C0          ret  nz
9E04: 21 48 E0    ld   hl,$E048
9E07: 7E          ld   a,(hl)
9E08: C6 E0       add  a,$E0
9E0A: 77          ld   (hl),a
9E0B: C9          ret
9E0C: 21 48 E0    ld   hl,$E048
9E0F: 7E          ld   a,(hl)
9E10: C6 20       add  a,$20
9E12: 77          ld   (hl),a
9E13: C9          ret
9E14: 21 1D D2    ld   hl,$D21D	; Screen position x=16, y=02
9E17: 3A 49 E0    ld   a,($E049)
9E1A: 0E 01       ld   c,$01
9E1C: CD 9C 9C    call PRINT_NUMBER
9E1F: 21 DB D0    ld   hl,$D0DB
9E22: 3A 48 E0    ld   a,($E048)
9E25: 0E 01       ld   c,$01
9E27: CD 9C 9C    call PRINT_NUMBER
9E2A: 21 CB D0    ld   hl,$D0CB
9E2D: 3A 48 E0    ld   a,($E048)
9E30: C6 20       add  a,$20
9E32: 0E 01       ld   c,$01
9E34: C3 9C 9C    jp   PRINT_NUMBER


9E37: 3A 18 E0    ld   a,($E018)
9E3A: A7          and  a
9E3B: C0          ret  nz
9E3C: CD 7B 9E    call $9E7B
9E3F: CD 46 9E    call $9E46
9E42: CD 5F 9E    call $9E5F
9E45: C9          ret

9E46: 21 33 E0    ld   hl,$E033	; Coin 1  rollover
9E49: 3A 03 E0    ld   a,(START_BUTTONS)
9E4C: 07          rlca
9E4D: CB 16       rl   (hl)
9E4F: 7E          ld   a,(hl)
9E50: E6 07       and  $07
9E52: C8          ret  z
9E53: FE 03       cp   $03
9E55: C0          ret  nz
9E56: CD B1 86    call SFX_CREDIT
9E59: CD C5 9E    call $9EC5
9E5C: C3 CF 9E    jp   $9ECF
9E5F: 21 34 E0    ld   hl,$E034	; Coin 2 rollover
9E62: 3A 03 E0    ld   a,(START_BUTTONS)
9E65: 07          rlca
9E66: 07          rlca
9E67: CB 16       rl   (hl)
9E69: 7E          ld   a,(hl)
9E6A: E6 07       and  $07
9E6C: C8          ret  z
9E6D: FE 03       cp   $03
9E6F: C0          ret  nz
9E70: CD B1 86    call SFX_CREDIT
9E73: CD CA 9E    call $9ECA
9E76: 0E 01       ld   c,$01
9E78: C3 F6 9E    jp   $9EF6

9E7B: CD 81 9E    call $9E81
9E7E: C3 A3 9E    jp   $9EA3

9E81: 21 35 E0    ld   hl,$E035
9E84: 11 3B E0    ld   de,START_BUTTON_MIRROR
9E87: 7E          ld   a,(hl)
9E88: A7          and  a
9E89: 28 0C       jr   z,$9E97
9E8B: 35          dec  (hl)
9E8C: 7E          ld   a,(hl)
9E8D: FE 0F       cp   $0F
9E8F: 20 04       jr   nz,$9E95
9E91: EB          ex   de,hl
9E92: CB 8E       res  1,(hl)
9E94: EB          ex   de,hl
9E95: A7          and  a
9E96: C0          ret  nz
9E97: 2C          inc  l
9E98: 7E          ld   a,(hl)
9E99: A7          and  a
9E9A: C8          ret  z
9E9B: 35          dec  (hl)
9E9C: 2D          dec  l
9E9D: 36 1F       ld   (hl),$1F
9E9F: EB          ex   de,hl
9EA0: CB CE       set  1,(hl)
9EA2: C9          ret

9EA3: 21 37 E0    ld   hl,$E037
9EA6: 11 3B E0    ld   de,START_BUTTON_MIRROR
9EA9: 7E          ld   a,(hl)
9EAA: A7          and  a
9EAB: 28 0C       jr   z,$9EB9
9EAD: 35          dec  (hl)
9EAE: 7E          ld   a,(hl)
9EAF: FE 0F       cp   $0F
9EB1: 20 04       jr   nz,$9EB7
9EB3: EB          ex   de,hl
9EB4: CB 86       res  0,(hl)
9EB6: EB          ex   de,hl
9EB7: A7          and  a
9EB8: C0          ret  nz
9EB9: 2C          inc  l
9EBA: 7E          ld   a,(hl)
9EBB: A7          and  a
9EBC: C8          ret  z
9EBD: 35          dec  (hl)
9EBE: 2D          dec  l
9EBF: 36 1F       ld   (hl),$1F
9EC1: EB          ex   de,hl
9EC2: CB C6       set  0,(hl)
9EC4: C9          ret
9EC5: 21 36 E0    ld   hl,$E036
9EC8: 34          inc  (hl)
9EC9: C9          ret
9ECA: 21 38 E0    ld   hl,$E038
9ECD: 34          inc  (hl)
9ECE: C9          ret

9ECF: 3A 22 E0    ld   a,(COINS_PER_CREDIT)
9ED2: 47          ld   b,a
9ED3: 21 31 E0    ld   hl,$E031
9ED6: 34          inc  (hl)
9ED7: 7E          ld   a,(hl)
9ED8: B8          cp   b
9ED9: D8          ret  c
9EDA: 36 00       ld   (hl),$00
9EDC: 3A 20 E0    ld   a,(CREDITS_PER_COIN)
9EDF: 4F          ld   c,a
9EE0: 3A 30 E0    ld   a,(NUM_CREDITS)
9EE3: FE 99       cp   $99
9EE5: D0          ret  nc
9EE6: 81          add  a,c
9EE7: 27          daa
9EE8: 32 30 E0    ld   (NUM_CREDITS),a
9EEB: 3A 00 E0    ld   a,(GAME_STATUS1)
9EEE: FE 03       cp   $03
9EF0: C8          ret  z
9EF1: 16 04       ld   d,$04
9EF3: C3 38 00    jp   ADD_DE_TO_EVENT

9EF6: 3A 23 E0    ld   a,(COINS_PER_CREDIT_B)
9EF9: 47          ld   b,a
9EFA: 21 32 E0    ld   hl,COIN_B_ACCUM
9EFD: 34          inc  (hl)
9EFE: 7E          ld   a,(hl)
9EFF: B8          cp   b
9F00: D8          ret  c
9F01: 36 00       ld   (hl),$00
9F03: 3A 21 E0    ld   a,(CREDITS_PER_COIN_B)
9F06: 4F          ld   c,a
9F07: 18 D7       jr   $9EE0
9F09: AF          xor  a
9F0A: 32 62 E0    ld   (SCREEN_SCROLLING),a
9F0D: 3A 9F E0    ld   a,(AREA_END)
9F10: A7          and  a
9F11: C0          ret  nz
9F12: 21 99 A3    ld   hl,$A399
9F15: E5          push hl
9F16: 21 18 A3    ld   hl,$A318
9F19: E5          push hl
9F1A: 2A 57 E0    ld   hl,($E057)
9F1D: 7D          ld   a,l
9F1E: B4          or   h
9F1F: C8          ret  z
9F20: DD 21 00 EF ld   ix,TILE_POINTERS_RAM
9F24: DD 56 01    ld   d,(ix+$01)
9F27: DD 5E 02    ld   e,(ix+$02)
9F2A: 19          add  hl,de
9F2B: DD 74 01    ld   (ix+$01),h
9F2E: DD 75 02    ld   (ix+$02),l
9F31: 3A 5C E0    ld   a,(MAP_OFFSET_H)
9F34: 57          ld   d,a
9F35: 7C          ld   a,h
9F36: 32 5C E0    ld   (MAP_OFFSET_H),a
9F39: 32 A2 ED    ld   (MAP_OFFSET_HIGH),a	; shadow scroll low
9F3C: 7D          ld   a,l
9F3D: 32 5D E0    ld   ($E05D),a
9F40: DD 7E 00    ld   a,(ix+$00)
9F43: CE 00       adc  a,$00
9F45: DD 77 00    ld   (ix+$00),a
9F48: 32 5B E0    ld   (MAP_OFFSET),a	; duplicate pointer
9F4B: 32 A3 ED    ld   ($EDA3),a	; shadow scroll high
9F4E: 6F          ld   l,a
9F4F: 7C          ld   a,h
9F50: 92          sub  d
9F51: 32 62 E0    ld   (SCREEN_SCROLLING),a
9F54: A7          and  a
9F55: C8          ret  z
9F56: DD 34 12    inc  (ix+$12)
9F59: DD 7E 12    ld   a,(ix+$12)
9F5C: E6 0F       and  $0F
9F5E: 20 13       jr   nz,$9F73
9F60: DD 66 10    ld   h,(ix+$10)
9F63: DD 6E 11    ld   l,(ix+$11)
9F66: 11 20 00    ld   de,$0020
9F69: 19          add  hl,de
9F6A: DD 75 11    ld   (ix+$11),l
9F6D: 7C          ld   a,h
9F6E: E6 FB       and  $FB
9F70: DD 77 10    ld   (ix+$10),a
9F73: 3A 5B E0    ld   a,(MAP_OFFSET)
9F76: 21 5D D0    ld   hl,$D05D
9F79: 0E 00       ld   c,$00
9F7B: 3A 5C E0    ld   a,(MAP_OFFSET_H)
9F7E: 21 9D D0    ld   hl,$D09D
9F81: DD 7E 01    ld   a,(ix+$01)
9F84: E6 3F       and  $3F
9F86: C0          ret  nz
9F87: 16 06       ld   d,$06
9F89: FF          rst  ADD_DE_TO_EVENT
9F8A: C9          ret

			; So this prints one row tile set starts always bottom of screen when pointers are zero
			; Each call will carry on to the row above the last one. When initialized you see 4 strips as one screen
			; However the screen scrolls, and so 5 tile strips are plotted. one strip tile is 4x4 characters of which each is 16x16pixels
			; So just one row only reads 4 byes for the tile. as that's 16 characters we're only 256 pixels (minus borders) wide

BACKGROUND_TILE_STRIP:
9F8B: CD D7 9F    call LEVEL_DATA_SET
9F8E: DD 21 00 EF ld   ix,TILE_POINTERS_RAM	; MEMORY tiles pointers init
9F92: CD BD A6    call PLOT_TILE_4X4
9F95: CD 16 A7    call UPDATE_PLOT_POINTERS
9F98: CD 59 A7    call DRAW_TILE_BLOCK
9F9B: DD 35 13    dec  (ix+$13)	; Tile Block count in pixels to draw
9F9E: C0          ret  nz
9F9F: CD 5B A6    call SETUP_DECODE_OFFSETS
9FA2: DD 35 05    dec  (ix+$05)
9FA5: C0          ret  nz
9FA6: C3 70 A5    jp   SETUP_BG_SPRITES	; All pointers for background sprites


; Count down fire and spawn each tick. The standing counter advances on alternate ticks.
9FA9: 21 F3 E0    ld   hl,BULLET_TIMER
9FAC: 7E          ld   a,(hl)
9FAD: A7          and  a
9FAE: 28 01       jr   z,$9FB1
9FB0: 35          dec  (hl)
9FB1: 21 F6 E0    ld   hl,ENEMY_TIMER
9FB4: 7E          ld   a,(hl)
9FB5: A7          and  a
9FB6: 28 01       jr   z,$9FB9
9FB8: 35          dec  (hl)
9FB9: 3A 02 E0    ld   a,(FRAME_SYNC)
9FBC: E6 01       and  $01
9FBE: C0          ret  nz
9FBF: 21 F8 E0    ld   hl,STANDING_TIMER
9FC2: 7E          ld   a,(hl)
9FC3: A7          and  a
9FC4: 28 01       jr   z,$9FC7
9FC6: 35          dec  (hl)
9FC7: C9          ret
9FC8: C9          ret

9FC9: 21 FB E0    ld   hl,$E0FB
9FCC: 34          inc  (hl)
9FCD: 7E          ld   a,(hl)
9FCE: FE 30       cp   $30
9FD0: 38 16       jr   c,$9FE8
9FD2: 36 2E       ld   (hl),$2E
9FD4: C3 E8 9F    jp   $9FE8

		; Set level data tables from current positions.
LEVEL_DATA_SET:

; $E05B is the high scroll byte. Bit 6 selects the bank and bits 0-4 select a ten-byte row.
9FD7: 3A 5B E0    ld   a,(MAP_OFFSET)
9FDA: 32 FB E0    ld   ($E0FB),a	; Current Area save
9FDD: 11 4B A0    ld   de,AREA_TABLE1	; Set table offset
9FE0: CB 77       bit  6,a	; If Area is 5 or > then use other table
9FE2: 28 03       jr   z,$9FE7
9FE4: 11 8B A1    ld   de,AREA_TABLE2	; Table Address for higher AREAs 5 6 7 8
9FE7: D5          push de	; save
9FE8: E6 1F       and  $1F	; tables 32 entries depending on position
9FEA: 6F          ld   l,a
9FEB: 26 00       ld   h,$00
9FED: 29          add  hl,hl	; offset * 2
9FEE: 54          ld   d,h
9FEF: 5D          ld   e,l
9FF0: 29          add  hl,hl	; * 4
9FF1: 29          add  hl,hl	; * 8
9FF2: 19          add  hl,de	; + * 2 = offset * 10
9FF3: D1          pop  de
9FF4: 19          add  hl,de	; add to table offset
9FF5: 0E 00       ld   c,$00
9FF7: 3A 2C E0    ld   a,(IS_DIFFICULT)
9FFA: A7          and  a
9FFB: 28 02       jr   z,$9FFF
9FFD: 0E 01       ld   c,$01	; c=1 if we're playing hard of c=0 if a wussy
9FFF: 7E          ld   a,(hl)	; Read 1st
A000: 23          inc  hl	; table+1
A001: 32 F0 E0    ld   (MAX_BULLETS),a	; first bytes in table save
A004: 7E          ld   a,(hl)	; Read 2nd
A005: 23          inc  hl	; table+1
A006: 32 F1 E0    ld   (SAFE_DISTANCE),a	; next byte in table save
A009: 7E          ld   a,(hl)	; Read 3rd
A00A: 23          inc  hl	; table+1
A00B: 32 F2 E0    ld   (BULLET_TIMER_RESET),a	; save to a 2nd place the same byte
A00E: 32 F3 E0    ld   (BULLET_TIMER),a	; saved to 3rd place same byte
A011: 7E          ld   a,(hl)	; Read 4th
A012: 23          inc  hl	; table+1
A013: 32 F4 E0    ld   (MAX_ENEMY),a	; save
A016: 7E          ld   a,(hl)	; Read 5th
A017: 23          inc  hl	; table+1
A018: 32 F5 E0    ld   (ENEMY_TIMER_RESET),a	; save to 1st place
A01B: 32 F6 E0    ld   (ENEMY_TIMER),a	; save the 2nd place
A01E: 7E          ld   a,(hl)	; Read 6th
A01F: 23          inc  hl	; table+1
A020: 32 F7 E0    ld   (STAND_RELOAD),a	; save to 2 places
A023: 32 F8 E0    ld   (STANDING_TIMER),a	; 2nd place
A026: 7E          ld   a,(hl)	; Read 7th
A027: 23          inc  hl	; table+1

; Only the projectile speed index receives the hard-mode increment here.
A028: 81          add  a,c	; Add on the difficult bit
A029: 32 F9 E0    ld   (SHOT_SPEED_INDEX),a	; save it
A02C: 7E          ld   a,(hl)	; Read 8th
A02D: 23          inc  hl
A02E: 32 FA E0    ld   (ENTRY_MODE),a
A031: 3A 5C E0    ld   a,(MAP_OFFSET_H)	; low byte zero at band boundary?
A034: A7          and  a	; check high offset <> 0
A035: C0          ret  nz	; exit if true
A036: 7E          ld   a,(hl)	; Read 9th
A037: 23          inc  hl	; table+1
A038: 32 BA E0    ld   (GROUP_INDEX),a	; save
A03B: 7E          ld   a,(hl)	; Read last byte 10th one from table set
A03C: 47          ld   b,a	; save this
A03D: E6 0F       and  $0F	; mask 0-15 only
A03F: 23          inc  hl	; table+1 seems redundant
A040: 32 BB E0    ld   (GROUP_REMAINING),a	; save masked values
A043: 78          ld   a,b	; get back 10th byte
A044: 07          rlca	; * 2
A045: E6 01       and  $01	; isolate original bit 7
A047: 32 FC E0    ld   (SPECIAL_PENDING),a	; save this value
A04A: C9          ret


; Two banks of 32 rows. Each area spans eight $100-pixel bands. $9FD7 can reload every $40 pixels.
; +0 bullet slots, +1 safe half-width, +2 shared shot delay, +3 infantry comparison threshold.
; +4 spawn delay, +5 standing delay (half rate), +6 speed, +7 fallback (0 top, 1 flank, 2 mortar).
; +8 group selector, +9 low nibble group count and bit 7 special flag, copied only when $E05C is zero.
; Men below includes equality at $9808. Eight physical slots. Objects can also count. Hard adds one to speed.
AREA_TABLE1:

; Area 1
A04B:   db  $03,$28,$3C,$03,$2D,$F0,$01,$00,$00,$00   ; Y=$0000 shots=3 men=4 fire=60 spawn=45 speed=1
A055:   db  $04,$30,$3A,$04,$2D,$F0,$02,$00,$01,$00   ; Y=$0100 shots=4 men=5 fire=58 spawn=45 speed=2
A05F:   db  $05,$28,$32,$04,$2E,$F0,$02,$00,$02,$00   ; Y=$0200 shots=5 men=5 fire=50 spawn=46 speed=2
A069:   db  $05,$28,$32,$06,$2E,$F0,$02,$00,$03,$00   ; Y=$0300 shots=5 men=7 fire=50 spawn=46 speed=2
A073:   db  $04,$28,$2D,$06,$23,$F0,$02,$01,$04,$00   ; Y=$0400 shots=4 men=7 fire=45 spawn=35 speed=2
A07D:   db  $05,$28,$28,$06,$21,$F0,$02,$00,$05,$00   ; Y=$0500 shots=5 men=7 fire=40 spawn=33 speed=2
A087:   db  $04,$24,$26,$06,$1E,$F0,$02,$01,$06,$00   ; Y=$0600 shots=4 men=7 fire=38 spawn=30 speed=2
A091:   db  $05,$24,$1E,$06,$18,$F0,$02,$00,$07,$80   ; Y=$0700 shots=5 men=7 fire=30 spawn=24 speed=2 special

; Area 2
A09B:   db  $07,$24,$1C,$04,$19,$D2,$02,$00,$00,$00   ; Y=$0800 shots=7 men=5 fire=28 spawn=25 speed=2
A0A5:   db  $08,$24,$14,$05,$19,$D2,$02,$00,$00,$00   ; Y=$0900 shots=8 men=6 fire=20 spawn=25 speed=2
A0AF:   db  $08,$24,$14,$05,$19,$D2,$02,$01,$00,$00   ; Y=$0A00 shots=8 men=6 fire=20 spawn=25 speed=2
A0B9:   db  $08,$24,$14,$06,$1E,$D2,$02,$00,$00,$00   ; Y=$0B00 shots=8 men=7 fire=20 spawn=30 speed=2
A0C3:   db  $05,$28,$19,$03,$1B,$D2,$02,$02,$00,$80   ; Y=$0C00 shots=5 men=4 fire=25 spawn=27 speed=2 special
A0CD:   db  $05,$24,$1E,$04,$1B,$D2,$02,$00,$00,$00   ; Y=$0D00 shots=5 men=5 fire=30 spawn=27 speed=2
A0D7:   db  $05,$22,$19,$03,$1B,$D2,$02,$00,$00,$00   ; Y=$0E00 shots=5 men=4 fire=25 spawn=27 speed=2
A0E1:   db  $05,$22,$1E,$05,$14,$F0,$02,$00,$00,$80   ; Y=$0F00 shots=5 men=6 fire=30 spawn=20 speed=2 special

; Area 3
A0EB:   db  $04,$24,$19,$05,$18,$B4,$02,$01,$00,$00   ; Y=$1000 shots=4 men=6 fire=25 spawn=24 speed=2
A0F5:   db  $05,$22,$19,$05,$14,$B4,$02,$01,$00,$80   ; Y=$1100 shots=5 men=6 fire=25 spawn=20 speed=2 special
A0FF:   db  $04,$24,$14,$05,$14,$B4,$02,$01,$00,$80   ; Y=$1200 shots=4 men=6 fire=20 spawn=20 speed=2 special
A109:   db  $07,$22,$14,$05,$0E,$B4,$02,$00,$00,$00   ; Y=$1300 shots=7 men=6 fire=20 spawn=14 speed=2
A113:   db  $04,$28,$14,$04,$1A,$F0,$02,$01,$00,$00   ; Y=$1400 shots=4 men=5 fire=20 spawn=26 speed=2
A11D:   db  $08,$22,$14,$03,$14,$F0,$02,$00,$00,$00   ; Y=$1500 shots=8 men=4 fire=20 spawn=20 speed=2
A127:   db  $08,$20,$12,$03,$14,$F0,$02,$00,$00,$00   ; Y=$1600 shots=8 men=4 fire=18 spawn=20 speed=2
A131:   db  $06,$20,$12,$06,$1E,$F0,$02,$00,$00,$80   ; Y=$1700 shots=6 men=7 fire=18 spawn=30 speed=2 special

; Area 4
A13B:   db  $03,$20,$10,$06,$26,$F0,$02,$02,$00,$00   ; Y=$1800 shots=3 men=7 fire=16 spawn=38 speed=2
A145:   db  $04,$20,$0F,$06,$26,$F0,$02,$02,$00,$00   ; Y=$1900 shots=4 men=7 fire=15 spawn=38 speed=2
A14F:   db  $07,$20,$0E,$04,$14,$F0,$02,$00,$00,$00   ; Y=$1A00 shots=7 men=5 fire=14 spawn=20 speed=2
A159:   db  $06,$20,$0E,$04,$13,$F0,$02,$01,$00,$00   ; Y=$1B00 shots=6 men=5 fire=14 spawn=19 speed=2
A163:   db  $07,$20,$0E,$04,$12,$F0,$02,$00,$00,$00   ; Y=$1C00 shots=7 men=5 fire=14 spawn=18 speed=2
A16D:   db  $08,$20,$0E,$03,$10,$F0,$02,$02,$00,$80   ; Y=$1D00 shots=8 men=4 fire=14 spawn=16 speed=2 special
A177:   db  $08,$20,$0E,$04,$14,$F0,$02,$00,$00,$00   ; Y=$1E00 shots=8 men=5 fire=14 spawn=20 speed=2
A181:   db  $08,$20,$0E,$06,$1E,$F0,$02,$01,$00,$80   ; Y=$1F00 shots=8 men=7 fire=14 spawn=30 speed=2 special

AREA_TABLE2:

; Area 5
A18B:   db  $04,$24,$0E,$07,$1A,$F0,$02,$00,$00,$00   ; Y=$4000 shots=4 men=8 fire=14 spawn=26 speed=2
A195:   db  $04,$24,$0E,$07,$1A,$F0,$02,$00,$00,$00   ; Y=$4100 shots=4 men=8 fire=14 spawn=26 speed=2
A19F:   db  $05,$24,$0E,$06,$1A,$F0,$02,$00,$00,$00   ; Y=$4200 shots=5 men=7 fire=14 spawn=26 speed=2
A1A9:   db  $05,$24,$0E,$05,$1A,$F0,$02,$01,$00,$00   ; Y=$4300 shots=5 men=6 fire=14 spawn=26 speed=2
A1B3:   db  $05,$24,$0E,$04,$1A,$F0,$02,$01,$00,$00   ; Y=$4400 shots=5 men=5 fire=14 spawn=26 speed=2
A1BD:   db  $05,$24,$0E,$04,$1A,$F0,$02,$01,$00,$00   ; Y=$4500 shots=5 men=5 fire=14 spawn=26 speed=2
A1C7:   db  $07,$24,$0E,$03,$1A,$F0,$02,$02,$00,$00   ; Y=$4600 shots=7 men=4 fire=14 spawn=26 speed=2
A1D1:   db  $06,$24,$0E,$06,$1A,$F0,$02,$01,$00,$80   ; Y=$4700 shots=6 men=7 fire=14 spawn=26 speed=2 special

; Area 6
A1DB:   db  $04,$24,$0E,$04,$18,$F0,$02,$01,$00,$00   ; Y=$4800 shots=4 men=5 fire=14 spawn=24 speed=2
A1E5:   db  $04,$24,$0E,$04,$18,$F0,$02,$01,$00,$00   ; Y=$4900 shots=4 men=5 fire=14 spawn=24 speed=2
A1EF:   db  $08,$24,$0E,$03,$18,$F0,$02,$02,$00,$80   ; Y=$4A00 shots=8 men=4 fire=14 spawn=24 speed=2 special
A1F9:   db  $08,$24,$0E,$04,$18,$F0,$02,$00,$00,$00   ; Y=$4B00 shots=8 men=5 fire=14 spawn=24 speed=2
A203:   db  $06,$24,$0E,$05,$18,$F0,$02,$02,$00,$00   ; Y=$4C00 shots=6 men=6 fire=14 spawn=24 speed=2
A20D:   db  $06,$24,$0E,$04,$18,$F0,$02,$02,$00,$00   ; Y=$4D00 shots=6 men=5 fire=14 spawn=24 speed=2
A217:   db  $06,$24,$0E,$05,$18,$F0,$02,$02,$00,$00   ; Y=$4E00 shots=6 men=6 fire=14 spawn=24 speed=2
A221:   db  $07,$24,$0E,$06,$18,$F0,$02,$00,$00,$80   ; Y=$4F00 shots=7 men=7 fire=14 spawn=24 speed=2 special

; Area 7
A22B:   db  $04,$24,$0E,$06,$17,$F0,$02,$01,$00,$00   ; Y=$5000 shots=4 men=7 fire=14 spawn=23 speed=2
A235:   db  $04,$24,$0E,$05,$17,$F0,$02,$01,$00,$80   ; Y=$5100 shots=4 men=6 fire=14 spawn=23 speed=2 special
A23F:   db  $04,$24,$0E,$05,$17,$F0,$02,$01,$00,$80   ; Y=$5200 shots=4 men=6 fire=14 spawn=23 speed=2 special
A249:   db  $04,$24,$0E,$06,$17,$F0,$02,$01,$00,$00   ; Y=$5300 shots=4 men=7 fire=14 spawn=23 speed=2
A253:   db  $06,$24,$0E,$04,$17,$F0,$02,$02,$00,$00   ; Y=$5400 shots=6 men=5 fire=14 spawn=23 speed=2
A25D:   db  $06,$24,$0E,$04,$17,$F0,$02,$02,$00,$00   ; Y=$5500 shots=6 men=5 fire=14 spawn=23 speed=2
A267:   db  $08,$24,$0E,$03,$17,$F0,$02,$02,$00,$00   ; Y=$5600 shots=8 men=4 fire=14 spawn=23 speed=2
A271:   db  $07,$24,$0E,$06,$17,$F0,$02,$00,$00,$80   ; Y=$5700 shots=7 men=7 fire=14 spawn=23 speed=2 special

; Area 8
A27B:   db  $07,$24,$0E,$04,$16,$F0,$02,$02,$00,$80   ; Y=$5800 shots=7 men=5 fire=14 spawn=22 speed=2 special
A285:   db  $08,$24,$0E,$04,$16,$F0,$02,$02,$00,$80   ; Y=$5900 shots=8 men=5 fire=14 spawn=22 speed=2 special
A28F:   db  $07,$24,$0E,$04,$16,$F0,$02,$02,$00,$00   ; Y=$5A00 shots=7 men=5 fire=14 spawn=22 speed=2
A299:   db  $05,$24,$0E,$05,$16,$F0,$02,$01,$00,$00   ; Y=$5B00 shots=5 men=6 fire=14 spawn=22 speed=2
A2A3:   db  $07,$24,$0E,$04,$16,$F0,$02,$02,$00,$80   ; Y=$5C00 shots=7 men=5 fire=14 spawn=22 speed=2 special
A2AD:   db  $07,$24,$0E,$06,$16,$F0,$02,$00,$00,$00   ; Y=$5D00 shots=7 men=7 fire=14 spawn=22 speed=2
A2B7:   db  $04,$24,$0E,$04,$16,$F0,$02,$01,$00,$00   ; Y=$5E00 shots=4 men=5 fire=14 spawn=22 speed=2
A2C1:   db  $08,$24,$0E,$06,$16,$F0,$02,$00,$00,$80   ; Y=$5F00 shots=8 men=7 fire=14 spawn=22 speed=2 special

OFFSET_A2CB:
A2CB:   db  $01,$02,$04,$00   ; palm phase step by helicopter size. Data view $01,$02,$04,$00


; Rotor wash. Add the size-dependent step to $E08A. Bits 4-5 select the top pair via $A314.
A2CF: 3A 73 E1    ld   a,($E173)
A2D2: E6 03       and  $03
A2D4: 21 CB A2    ld   hl,OFFSET_A2CB	; Some table offsets
A2D7: E7          rst	INDEX_A_PLUS_HL
A2D8: 21 8A E0    ld   hl,$E08A
A2DB: 86          add  a,(hl)
A2DC: 77          ld   (hl),a
A2DD: 7E          ld   a,(hl)
A2DE: 0F          rrca
A2DF: 0F          rrca
A2E0: 0F          rrca
A2E1: 0F          rrca
A2E2: E6 03       and  $03
A2E4: 21 14 A3    ld   hl,OFFSETS_A314
A2E7: DF          rst	ADD_A_TO_HL
A2E8: 4E          ld   c,(hl)	; Get the base sprite number
A2E9: DD 21 00 E8 ld   ix,TREE_ROCK_SPRITES
A2ED: FD 21 AC FE ld   iy,HW_SPRITE_43
A2F1: 11 10 00    ld   de,$0010	; add 16 to x and y
A2F4: 06 0C       ld   b,$0C	; 12 in the loop
A2F6: DD 7E 00    ld   a,(ix+TABLE_STATUS)	; Is there an active sprite in table FF is yes
A2F9: A7          and  a
A2FA: 28 11       jr   z,$A30D	; if 0 then skip
A2FC: 79          ld   a,c	; Write sprite number the sprite data is top left top right, bottom left, bottom right
A2FD: FD 77 08    ld   (iy+sprite3_number),a	; However visually the sprites are offset 3 4 top l/r, and 0,1 bottom l/r
A300: 3C          inc  a	; advance number arranged in a nice pattern in sprite memory as a square if display 8 across in mame f4 debugger
A301: FD 77 0C    ld   (iy+sprite4_number),a	; top right sprite
A304: C6 07       add  a,$07	; now get to bottom line already added 1 just 7 more for 8th
A306: FD 77 00    ld   (iy+sprite_number),a	; bottom left is physically first sprite in tabke
A309: 3C          inc  a	; bottom right next one
A30A: FD 77 04    ld   (iy+sprite2_number),a	; sprite 2
A30D: DD 19       add  ix,de	; add pointers for sprites and sprite data
A30F: FD 19       add  iy,de
A311: 10 E3       djnz $A2F6	; dec b more to do if not zero
A313: C9          ret

OFFSETS_A314:		db $02,$10,$12,$10	; Palm top offsets by rotor phase
					; These are palm tree tops number $202, or $210, $212 or $210 again
TREES_AND_ROCKS:
A318: FD 2A 5E E0 ld   iy,(TREE_ROCK_TABLE)	; Level pointer starts at $4000 inside ROM
A31C: 3A 5B E0    ld   a,(MAP_OFFSET)
A31F: 67          ld   h,a
A320: 3A 5C E0    ld   a,(MAP_OFFSET_H)
A323: 6F          ld   l,a
A324: FD 7E 03    ld   a,(iy+$03)	; is the y offset high $FF
A327: FE FF       cp   $FF
A329: C8          ret  z	; if so it's the end of the table
A32A: 57          ld   d,a
A32B: FD 7E 02    ld   a,(iy+$02)	; y offset low byte
A32E: 47          ld   b,a	; save low
A32F: E6 F0       and  $F0	; groups of 16 pixels only ie top bits
A331: 5F          ld   e,a	; now do a position caculation
A332: EB          ex   de,hl
A333: ED 52       sbc  hl,de	; so very first is 0010 - 0000
A335: 7C          ld   a,h	; save result
A336: A7          and  a	; if less than 256 ie high results is <> 0
A337: 28 0A       jr   z,$A343	; if 0 means the sprite will display
A339: CB 7F       bit  7,a	; set a return if a negative number also
A33B: C8          ret  z	; then exit loop

A33C: 11 04 00    ld   de,$0004	; otherwise add 4 to pointer for next data set
A33F: FD 19       add  iy,de	; update index
A341: 18 D9       jr   $A31C	; jump and do next

A343: 78          ld   a,b	; get original table low position
A344: E6 07       and  $07	; remove anything other than 0-7
A346: 57          ld   d,a	; save this
A347: 78          ld   a,b	; bring back original again
A348: E6 08       and  $08
A34A: C6 B0       add  a,$B0	; The sprites are set to the nice palette for the level green leaves or brown rocks! yah!
A34C: 4F          ld   c,a	; save to C
A34D: FD 66 00    ld   h,(iy+$00)	; now get first byte x-coordinate of sprite
A350: FD 46 01    ld   b,(iy+$01)	; and 2nd byte this is the sprite number
A353: D9          exx	; save them
A354: 01 10 00    ld   bc,$0010	; setup a counter 16 slots for bg sprite table
A357: DD 21 00 E8 ld   ix,TREE_ROCK_SPRITES	; get memory pointer $e800 in case you wondered
A35B: D9          exx	; get back our data values

FIND_FREE_SLOT:
A35C: DD 7E 00    ld   a,(ix+TABLE_STATUS)	; check free slot
A35F: A7          and  a	; 0 or -1 used
A360: 20 30       jr   nz,$A392	; if not free advance to next
A362: DD 35 00    dec  (ix+TABLE_STATUS)	; now set to -1 as first byte yes that's $ff in binary language
A365: DD 74 03    ld   (ix+TABLE_X_coord),h	; save table value this now x-coordinate on display
A368: DD 36 04 00 ld   (ix+TABLE_X_low),$00	; always set to 0
A36C: DD 75 05    ld   (ix+TABLE_Y_coord),l	; y position of sprite
A36F: DD 72 06    ld   (ix+TABLE_Y_low),d	; save the d ($0000)
A372: DD 70 07    ld   (ix+TABLE_new_X_high),b	; $0a value
A375: DD 71 08    ld   (ix+TABLE_new_X_low),c	; This is attribute value
A378: 01 18 04    ld   bc,$0418	; init values
A37B: CB 42       bit  0,d
A37D: 28 03       jr   z,$A382
A37F: 01 25 0C    ld   bc,$0C25	; change values if odd/even
A382: DD 70 09    ld   (ix+TABLE_new_Y_high),b
A385: DD 71 0A    ld   (ix+TABLE_new_Y_low),c	; save these settings
A388: 11 04 00    ld   de,$0004	; Each table entry is just 4bytes
A38B: FD 19       add  iy,de	; advance the index pointer
A38D: FD 22 5E E0 ld   (TREE_ROCK_TABLE),iy	; Save back
A391: C9          ret	; bye bye

A392: D9          exx	; save data
A393: DD 09       add  ix,bc	; advance to next table entry
A395: D9          exx	; bring back
A396: C3 5C A3    jp   FIND_FREE_SLOT	; Carry on until found a free place

A399: DD 21 00 E8 ld   ix,TREE_ROCK_SPRITES
A39D: FD 21 30 FE ld   iy,HW_SPRITE_12	; Large sprite 1 is first one to use
A3A1: 3A 01 E0    ld   a,(GAME_STATUS2)
A3A4: FE 05       cp   $05
A3A6: 38 04       jr   c,$A3AC
A3A8: FD 21 AC FE ld   iy,HW_SPRITE_43
A3AC: D9          exx
A3AD: 0E 12       ld   c,$12
A3AF: 21 08 00    ld   hl,$0008
A3B2: 11 10 00    ld   de,$0010
A3B5: 06 09       ld   b,$09
A3B7: D9          exx
A3B8: DD 7E 00    ld   a,(ix+TABLE_STATUS)
A3BB: A7          and  a
A3BC: 28 2E       jr   z,$A3EC
A3BE: 3C          inc  a
A3BF: 20 44       jr   nz,$A405
A3C1: 11 00 00    ld   de,$0000	; add to the y position 0 as standard
A3C4: 3A 62 E0    ld   a,(SCREEN_SCROLLING)	; if screen is on the scroll
A3C7: A7          and  a
A3C8: 28 03       jr   z,$A3CD	; yes 1 no 0
A3CA: 11 FF FF    ld   de,$FFFF	; add -1 basically means subtract 1
A3CD: DD 66 04    ld   h,(ix+TABLE_X_low)
A3D0: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
A3D3: 19          add  hl,de	; move y high and low
A3D4: DD 74 04    ld   (ix+TABLE_X_low),h
A3D7: DD 75 05    ld   (ix+TABLE_Y_coord),l	; save
A3DA: 7C          ld   a,h
A3DB: A7          and  a	; chcek high byte
A3DC: 28 0B       jr   z,$A3E9	; 0 no need check high
A3DE: 7D          ld   a,l	; get the low down! (get it?)
A3DF: FE E0       cp   $E0	; -32 pixels off bottom
A3E1: 30 06       jr   nc,$A3E9
A3E3: DD 36 00 00 ld   (ix+TABLE_STATUS),$00	; if so then kill the table entry
A3E7: 18 03       jr   $A3EC
A3E9: CD 98 A4    call $A498

A3EC: D9          exx
A3ED: DD 19       add  ix,de
A3EF: 10 C6       djnz $A3B7
A3F1: 79          ld   a,c
A3F2: A7          and  a
A3F3: C8          ret  z
A3F4: 47          ld   b,a
A3F5: 11 08 00    ld   de,$0008
A3F8: FD 36 02 00 ld   (iy+sprite_x),$00
A3FC: FD 36 06 00 ld   (iy+sprite2_x),$00
A400: FD 19       add  iy,de
A402: 10 F4       djnz $A3F8
A404: C9          ret

A405: 21 EC A3    ld   hl,$A3EC	; Return address on stack
A408: E5          push hl
A409: DD 7E 00    ld   a,(ix+TABLE_STATUS)
A40C: FE 3F       cp   $3F
A40E: D2 85 A4    jp   nc,$A485
A411: DD 35 00    dec  (ix+TABLE_STATUS)
A414: CA 91 A4    jp   z,$A491
A417: 11 7D A4    ld   de,$A47D
A41A: 0E 14       ld   c,$14
A41C: DD 7E 00    ld   a,(ix+TABLE_STATUS)
A41F: FE 08       cp   $08
A421: 30 05       jr   nc,$A428
A423: 11 81 A4    ld   de,$A481
A426: 0E 15       ld   c,$15
A428: FD 71 00    ld   (iy+sprite_number),c
A42B: FD 71 04    ld   (iy+sprite2_number),c
A42E: 79          ld   a,c
A42F: C6 07       add  a,$07
A431: FD 77 08    ld   (iy+sprite3_number),a
A434: FD 77 0C    ld   (iy+sprite4_number),a
A437: FD 36 01 B0 ld   (iy+sprite_flags),$B0
A43B: FD 36 05 B8 ld   (iy+sprite2_flags),$B8
A43F: FD 36 09 B0 ld   (iy+sprite3_flags),$B0
A443: FD 36 0D B8 ld   (iy+sprite4_flags),$B8
A447: 3A 62 E0    ld   a,(SCREEN_SCROLLING)
A44A: A7          and  a
A44B: 28 03       jr   z,$A450
A44D: DD 35 05    dec  (ix+TABLE_Y_coord)
A450: DD 66 03    ld   h,(ix+TABLE_X_coord)
A453: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
A456: 1A          ld   a,(de)
A457: 13          inc  de
A458: 84          add  a,h
A459: FD 77 02    ld   (iy+sprite_x),a
A45C: FD 77 0A    ld   (iy+sprite3_x),a
A45F: 1A          ld   a,(de)
A460: 13          inc  de
A461: 85          add  a,l
A462: FD 77 03    ld   (iy+sprite_y),a
A465: FD 77 07    ld   (iy+sprite2_y),a
A468: 1A          ld   a,(de)
A469: 13          inc  de
A46A: 84          add  a,h
A46B: FD 77 06    ld   (iy+sprite2_x),a
A46E: FD 77 0E    ld   (iy+sprite4_x),a
A471: 1A          ld   a,(de)
A472: 13          inc  de
A473: 85          add  a,l
A474: FD 77 0B    ld   (iy+sprite3_y),a
A477: FD 77 0F    ld   (iy+sprite4_y),a
A47A: C3 12 A5    jp   $A512

; Signed bounds used by the scenery blast test.
SCENERY_BLAST:
A47D:   db  $F9,$13,$17,$FE
A481:   db  $F2,$14,$1E,$FB

A485: DD 36 00 10 ld   (ix+TABLE_STATUS),$10
A489: 16 05       ld   d,$05
A48B: 1E 02       ld   e,$02
A48D: FF          rst  ADD_DE_TO_EVENT
A48E: C3 12 A5    jp   $A512
A491: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
A495: C3 12 A5    jp   $A512

A498: DD 7E 06    ld   a,(ix+TABLE_Y_low)	; if the sprite is 2x1
A49B: FE 01       cp   $01
A49D: 38 05       jr   c,$A4A4	; must be a 2x2 sprite in table
A49F: CA 23 A5    jp   z,$A523
A4A2: 18 7F       jr   $A523

A4A4: DD CB 08 5E bit  3,(ix+TABLE_new_X_low)
A4A8: 28 13       jr   z,$A4BD
A4AA: DD 7E 03    ld   a,(ix+TABLE_X_coord)
A4AD: FD 77 06    ld   (iy+sprite2_x),a
A4B0: FD 77 0E    ld   (iy+sprite4_x),a
A4B3: C6 10       add  a,$10
A4B5: FD 77 02    ld   (iy+sprite_x),a
A4B8: FD 77 0A    ld   (iy+sprite3_x),a
A4BB: 18 11       jr   $A4CE
A4BD: DD 7E 03    ld   a,(ix+TABLE_X_coord)
A4C0: FD 77 02    ld   (iy+sprite_x),a
A4C3: FD 77 0A    ld   (iy+sprite3_x),a
A4C6: C6 10       add  a,$10
A4C8: FD 77 06    ld   (iy+sprite2_x),a
A4CB: FD 77 0E    ld   (iy+sprite4_x),a
A4CE: DD 66 04    ld   h,(ix+TABLE_X_low)
A4D1: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
A4D4: FD 75 03    ld   (iy+sprite_y),l
A4D7: FD 75 07    ld   (iy+sprite2_y),l
A4DA: 7D          ld   a,l
A4DB: C6 10       add  a,$10
A4DD: FD 77 0B    ld   (iy+sprite3_y),a
A4E0: FD 77 0F    ld   (iy+sprite4_y),a
A4E3: DD 7E 07    ld   a,(ix+TABLE_new_X_high)
A4E6: FD 77 00    ld   (iy+sprite_number),a
A4E9: 3C          inc  a
A4EA: FD 77 04    ld   (iy+sprite2_number),a
A4ED: C6 F7       add  a,$F7
A4EF: FD 77 08    ld   (iy+sprite3_number),a
A4F2: 3C          inc  a
A4F3: FD 77 0C    ld   (iy+sprite4_number),a
A4F6: 7C          ld   a,h
A4F7: E6 01       and  $01
A4F9: DD 86 08    add  a,(ix+TABLE_new_X_low)
A4FC: FD 77 01    ld   (iy+sprite_flags),a
A4FF: FD 77 05    ld   (iy+sprite2_flags),a
A502: 01 10 00    ld   bc,$0010
A505: 09          add  hl,bc
A506: 7C          ld   a,h
A507: E6 01       and  $01
A509: DD 86 08    add  a,(ix+TABLE_new_X_low)
A50C: FD 77 09    ld   (iy+sprite3_flags),a
A50F: FD 77 0D    ld   (iy+sprite4_flags),a
A512: D9          exx
A513: EB          ex   de,hl
A514: FD 19       add  iy,de
A516: 0D          dec  c
A517: CA 6E A5    jp   z,$A56E
A51A: FD 19       add  iy,de
A51C: EB          ex   de,hl
A51D: 0D          dec  c
A51E: CA 6E A5    jp   z,$A56E
A521: D9          exx
A522: C9          ret

		; handles 2 x 1 sprites for background
A523: DD CB 08 5E bit  3,(ix+TABLE_new_X_low)	; checks if sprite is reversed
A527: 28 0D       jr   z,$A536	; yes if so
A529: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; x coordinate of sprite in table reversed
A52C: FD 77 06    ld   (iy+sprite2_x),a	; save to physical sprite 2nd as left
A52F: C6 10       add  a,$10	; now 2nd sprite is + 16
A531: FD 77 02    ld   (iy+sprite_x),a	; save to physical sprite 1st as right
A534: 18 0B       jr   DO_SPRITES_Y	; now move on to y cords

A536: DD 7E 03    ld   a,(ix+TABLE_X_coord)	; x cord in table
A539: FD 77 02    ld   (iy+sprite_x),a	; hardware sprite X cord
A53C: C6 10       add  a,$10	; 2nd sprite 16 pixels on
A53E: FD 77 06    ld   (iy+sprite2_x),a	; 2nd hardware sprite+1 X cord

DO_SPRITES_Y:
A541: DD 66 04    ld   h,(ix+TABLE_X_low)	; msb for x (but Y visually)
A544: DD 6E 05    ld   l,(ix+TABLE_Y_coord)	; y cord in table
A547: FD 75 03    ld   (iy+sprite_y),l	; hardware sprite y cord
A54A: FD 75 07    ld   (iy+sprite2_y),l	; and the 2nd sprites same y
A54D: DD 7E 07    ld   a,(ix+TABLE_new_X_high)	; Sprite number in table
A550: FD 77 00    ld   (iy+sprite_number),a	; hardware sprite number
A553: 3C          inc  a	; +1 for sprite nuber
A554: FD 77 04    ld   (iy+sprite2_number),a	; sprite number for 2nd sprite
A557: 7C          ld   a,h	; get back from h
A558: E6 01       and  $01	; get the single bit
A55A: DD 86 08    add  a,(ix+TABLE_new_X_low)	; add the msb to the attributes
A55D: FD 77 01    ld   (iy+sprite_flags),a	; save into
A560: FD 77 05    ld   (iy+sprite2_flags),a
A563: D9          exx
A564: EB          ex   de,hl
A565: FD 19       add  iy,de	; advance table pointer
A567: EB          ex   de,hl
A568: 0D          dec  c	; process all data
A569: CA 6E A5    jp   z,$A56E
A56C: D9          exx
A56D: C9          ret

A56E: E1          pop  hl
A56F: C9          ret

SETUP_BG_SPRITES:				; Reset character map pointers
A570: 21 00 40    ld   hl,TREES_ROCKS_TABLE	; Background sprite table start, looks like they padded this start
A573: 22 5E E0    ld   (TREE_ROCK_TABLE),hl	; so it fits perfectly at $4000 a nice round number for tables.
A576: 21 AE 71    ld   hl,BG_EVENT_TABLE	; Control items, bridge, cars, pickup etc
A579: 22 8F E0    ld   (BG_EVENT_POINTER),hl
A57C: 21 B1 AF    ld   hl,$AFB1
A57F: 22 96 E0    ld   (SPAWN_POSITION),hl
A582: 21 00 00    ld   hl,$0000	; Begining area of game
A585: 22 A2 ED    ld   (MAP_OFFSET_HIGH),hl	; Map position in pixels low and high
A588: AF          xor  a
A589: 32 A4 ED    ld   (GAME_LEVEL),a	; EDA4 is game level position from 0 - 7 which indicated the area
A58C: 18 6A       jr   $A5F8

			; This is the master background or pickups, for trees and enemy
			; The table is a list of events and types which are inserted to an active event tableset
			; The handler for the table will display and draw, items as needed whereever inside the map pointers

UPDATE_OVERLAY_OBJECTS:
A58E: DD 21 AE 71 ld   ix,BG_EVENT_TABLE	; Table of positions
A592: 01 06 00    ld   bc,$0006	; Table length is 6 bytes / entry
A595: ED 5B A2 ED ld   de,(MAP_OFFSET_HIGH)

FIND_START1:
A599: DD 66 01    ld   h,(ix+$01)	; y position high 2nd byte
A59C: DD 6E 00    ld   l,(ix+$00)	; y position low 1st byte
A59F: A7          and  a
A5A0: ED 52       sbc  hl,de
A5A2: 7C          ld   a,h
A5A3: A7          and  a
A5A4: 28 09       jr   z,$A5AF
A5A6: CB 7F       bit  7,a
A5A8: 28 05       jr   z,$A5AF
A5AA: DD 09       add  ix,bc	; advance to next table entry
A5AC: C3 99 A5    jp   FIND_START1

A5AF: DD 22 8F E0 ld   (BG_EVENT_POINTER),ix	; save the table pointer
A5B3: DD 21 00 40 ld   ix,TREES_ROCKS_TABLE	; Offset Area tables in ROM
A5B7: 01 04 00    ld   bc,$0004

FIND_START2:
A5BA: DD 66 03    ld   h,(ix+$03)	; high byte coordinate
A5BD: DD 7E 02    ld   a,(ix+$02)	; low byte coordinate
A5C0: E6 F0       and  $F0	; ignore the lower bits as sprites are to each 16 pixels in y position
A5C2: 6F          ld   l,a	; save y cordinatw
A5C3: A7          and  a
A5C4: ED 52       sbc  hl,de	; subtract current map position
A5C6: 7C          ld   a,h
A5C7: A7          and  a
A5C8: 28 09       jr   z,$A5D3
A5CA: CB 7F       bit  7,a
A5CC: 28 05       jr   z,$A5D3
A5CE: DD 09       add  ix,bc	; next table entry advance.
A5D0: C3 BA A5    jp   FIND_START2

A5D3: DD 22 5E E0 ld   (TREE_ROCK_TABLE),ix	; save new position check
A5D7: DD 21 B1 AF ld   ix,$AFB1	; table start
A5DB: 01 04 00    ld   bc,$0004

FIND_START3:
A5DE: DD 66 01    ld   h,(ix+$01)
A5E1: DD 6E 00    ld   l,(ix+$00)	; x position
A5E4: A7          and  a
A5E5: ED 52       sbc  hl,de
A5E7: 7C          ld   a,h
A5E8: A7          and  a
A5E9: 28 09       jr   z,$A5F4
A5EB: CB 7F       bit  7,a
A5ED: 28 05       jr   z,$A5F4
A5EF: DD 09       add  ix,bc
A5F1: C3 DE A5    jp   FIND_START3

A5F4: DD 22 96 E0 ld   (SPAWN_POSITION),ix	; Init

A5F8: 21 00 E8    ld   hl,TREE_ROCK_SPRITES	; clear out e800 36 bytes
A5FB: 11 08 00    ld   de,$0008	; There is 8 sets max of trees or rocks at one time.
A5FE: 06 24       ld   b,$24
A600: 36 00       ld   (hl),$00	; first byte in table set is 0 for not active.
A602: 19          add  hl,de	; next table entry
A603: 10 FB       djnz $A600
A605: DD 21 00 EF ld   ix,TILE_POINTERS_RAM	; init ix offset address for pointers
A609: 21 00 F8    ld   hl,$F800	; $f800 seems to be detection map for background objects
A60C: DD 74 0A    ld   (ix+$0a),h
A60F: DD 75 0B    ld   (ix+$0b),l
A612: DD 74 10    ld   (ix+$10),h
A615: DD 75 11    ld   (ix+$11),l
A618: CD 5B A6    call SETUP_DECODE_OFFSETS
A61B: 11 00 D8    ld   de,VIDEO_RAM
A61E: 3A 5B E0    ld   a,(MAP_OFFSET)	; position
A621: E6 01       and  $01	; 0 or 1
A623: 67          ld   h,a
A624: 3A 5C E0    ld   a,(MAP_OFFSET_H)
A627: 6F          ld   l,a
A628: 29          add  hl,hl
A629: 19          add  hl,de
A62A: DD 74 0E    ld   (ix+$0e),h
A62D: DD 75 0F    ld   (ix+$0f),l
A630: CD 8B 9F    call BACKGROUND_TILE_STRIP	; tile strip 1 ( 4 rows) bottom to top
A633: CD 8B 9F    call BACKGROUND_TILE_STRIP	; tile strip 2 ( 5 6 7 8)
A636: CD 8B 9F    call BACKGROUND_TILE_STRIP	; tile strip 3 ( 9 10 11 12)
A639: CD 8B 9F    call BACKGROUND_TILE_STRIP	; tile strip 4 ( 13 14 15 16)
A63C: CD 8B 9F    call BACKGROUND_TILE_STRIP	; tile strip 5 ( 17 18 19 20) this is off display for scroll area.
A63F: CD 18 A3    call TREES_AND_ROCKS
A642: CD 18 A3    call TREES_AND_ROCKS	; We process 8 lots of trees / rock tip sprites
A645: CD 18 A3    call TREES_AND_ROCKS
A648: CD 18 A3    call TREES_AND_ROCKS
A64B: CD 18 A3    call TREES_AND_ROCKS
A64E: CD 18 A3    call TREES_AND_ROCKS
A651: CD 18 A3    call TREES_AND_ROCKS
A654: CD 18 A3    call TREES_AND_ROCKS
A657: CD 99 A3    call $A399
A65A: C9          ret

SETUP_DECODE_OFFSETS:
A65B: 11 34 41    ld   de,AREA1_MAP	; Map Data for Area 1 - 8 in R
A65E: 2A A2 ED    ld   hl,(MAP_OFFSET_HIGH)	; Initial value is $0800
A661: CB 74       bit  6,h	; Check the bit 6 this is AREA 5 - 8 data
A663: 28 03       jr   z,$A668	; if zero keep my de pointer as above
A665: 11 74 43    ld   de,AREA2_MAP	; Map Areas 5-8 start location decoding
A668: 7D          ld   a,l
A669: 32 5C E0    ld   (MAP_OFFSET_H),a	; Hardware scroll Y value starts at 0 of course
A66C: DD 77 01    ld   (ix+$01),a
A66F: 7C          ld   a,h
A670: 32 5B E0    ld   (MAP_OFFSET),a
A673: DD 77 00    ld   (ix+$00),a
A676: 3E 00       ld   a,$00
A678: 32 5D E0    ld   ($E05D),a	; Redunant storage, never used anywhere. 0 40 80 c0 only
A67B: DD 77 02    ld   (ix+$02),a
A67E: DD 77 05    ld   (ix+$05),a
A681: 7C          ld   a,h	; divide the high y position by 16
A682: E6 3F       and  $3F	; making sure we wrap around right data set
A684: 67          ld   h,a	; So we're adding offset address into the table
A685: CB 3C       srl  h	; With each area is a multiple of $80 bytes
A687: CB 1D       rr   l
A689: CB 3C       srl  h
A68B: CB 1D       rr   l
A68D: CB 3C       srl  h
A68F: CB 1D       rr   l
A691: CB 3C       srl  h
A693: CB 1D       rr   l
A695: 19          add  hl,de	; add start of table to value
A696: DD 74 03    ld   (ix+$03),h
A699: DD 75 04    ld   (ix+$04),l
A69C: 21 60 F0    ld   hl,TILE_POINTERS_RAM+$60	; init save address for map decode
A69F: DD 74 06    ld   (ix+$06),h
A6A2: DD 75 07    ld   (ix+$07),l
A6A5: 21 00 F0    ld   hl,TILE_DECODE_RAM	; start of map decode save address
A6A8: DD 74 08    ld   (ix+$08),h
A6AB: DD 75 09    ld   (ix+$09),l
A6AE: DD 74 0C    ld   (ix+$0c),h
A6B1: DD 75 0D    ld   (ix+$0d),l
A6B4: DD 36 12 00 ld   (ix+$12),$00
A6B8: DD 36 13 B0 ld   (ix+$13),$B0
A6BC: C9          ret

		  ; Tiles start from $45c4
		  ; Tile draw 4 x 4 for 16 byte but use 2 one for char.ram and other for colour ram, hence * 32
		  ; charcter tiles are 16x16 pixels, with this being tiled as 4 x 4 for pixel size of 64x64
		  ; with screen only 256 x 256 visble screen is only 16 bytes! (minus 16 pixels left - right that is)
PLOT_TILE_4X4:
A6BD: 06 04       ld   b,$04	; decode map data 4 is the amount of strips?
; Column Loop
A6BF: D9          exx	; keep the registers for later
A6C0: DD 66 03    ld   h,(ix+$03)	; read current map data position this starts at $41b4
A6C3: DD 6E 04    ld   l,(ix+$04)
A6C6: 7E          ld   a,(hl)	; read the Tile number byte number here
A6C7: 23          inc  hl	; advance the address source map data
A6C8: DD 74 03    ld   (ix+$03),h
A6CB: DD 75 04    ld   (ix+$04),l	; save the advanced address
A6CE: 6F          ld   l,a	; move to l for multiply
A6CF: 26 00       ld   h,$00	; source tile 0-255 only well we only read one byte!)
A6D1: 29          add  hl,hl
A6D2: 29          add  hl,hl
A6D3: 29          add  hl,hl
A6D4: 29          add  hl,hl
A6D5: 29          add  hl,hl	; now value * 32
A6D6: 11 C4 45    ld   de,TILE_DATA	; tile data is 32 bytes  and we add get start address
A6D9: 19          add  hl,de	; add tile start offset to get base data
A6DA: DD 56 06    ld   d,(ix+$06)	; get save address in RAM $f060 (starting value)
A6DD: DD 5E 07    ld   e,(ix+$07)
A6E0: 3E 04       ld   a,$04
; Row loop
A6E2: 08          ex   af,af'
A6E3: D5          push de
A6E4: 01 08 00    ld   bc,$0008	; now add 8 to memory address
A6E7: ED B0       ldir
A6E9: D1          pop  de
A6EA: EB          ex   de,hl
A6EB: 3E E0       ld   a,$E0	; Add address is four rows down from memory address ie 4 * 32 bytes
A6ED: 85          add  a,l
A6EE: 6F          ld   l,a
A6EF: EB          ex   de,hl
A6F0: 08          ex   af,af'	; swap register set
A6F1: 3D          dec  a
A6F2: 20 EE       jr   nz,$A6E2	; tile across

A6F4: DD 66 06    ld   h,(ix+$06)
A6F7: DD 6E 07    ld   l,(ix+$07)
A6FA: 01 08 00    ld   bc,$0008	; add to save address 8 bytes as tiles is 4 lot of 2 bytes
A6FD: 09          add  hl,bc
A6FE: DD 74 06    ld   (ix+$06),h	; save back the data to the pointers low and high
A701: DD 75 07    ld   (ix+$07),l
A704: D9          exx	; get registers back basically the count for each row
A705: 10 B8       djnz $A6BF

A707: D9          exx
A708: 01 60 00    ld   bc,$0060	; if we started at $f000 plots from $f060 then next big tile memory is 4 lines below so $f0c0
A70B: 09          add  hl,bc
A70C: 7C          ld   a,h
A70D: E6 F3       and  $F3
A70F: DD 77 06    ld   (ix+$06),a
A712: DD 75 07    ld   (ix+$07),l
A715: C9          ret

		; Called after decode to update the display and memory pointers, and keep within the memory ranges in a constant circular buffer space
		; basically when the screen display is exhausted it will want to update the memory what can't be seen.
		; so tiles and positions are tracks as is the memory places.
UPDATE_PLOT_POINTERS:
A716: DD 56 08    ld   d,(ix+$08)	; Read address for background tile data plotted
A719: DD 5E 09    ld   e,(ix+$09)
A71C: D9          exx	; preserve address
A71D: DD 56 0A    ld   d,(ix+$0a)	; our character map for the plotted characters
A720: DD 5E 0B    ld   e,(ix+$0b)
A723: 06 40       ld   b,$40	; 64 count this is one chunk strip of tile data plotted

A725: D9          exx	; get back original offset
A726: 1A          ld   a,(de)	; Read first plot character memory (first was $3a for example)
A727: 13          inc  de	; advance memory
A728: 21 64 60    ld   hl,CHARACTER_LOOKUP	; now lookup the index table for character offset
A72B: DF          rst	ADD_A_TO_HL	; call ADD_A_TO_HL
A72C: 1A          ld   a,(de)	; read the value here that's colour info info and
A72D: 4F          ld   c,a	; save the value to A
A72E: 13          inc  de	; skip attribute to next screen character memory address
A72F: 07          rlca
A730: 07          rlca
A731: E6 03       and  $03
A733: 84          add  a,h
A734: 67          ld   h,a
A735: 7E          ld   a,(hl)
A736: D9          exx
A737: 12          ld   (de),a
A738: 13          inc  de
A739: D9          exx
A73A: 79          ld   a,c
A73B: 07          rlca
A73C: 07          rlca
A73D: 07          rlca
A73E: E6 01       and  $01
A740: D9          exx
A741: 12          ld   (de),a
A742: 13          inc  de
A743: 10 E0       djnz $A725

A745: 7A          ld   a,d
A746: E6 FB       and  $FB
A748: DD 77 0A    ld   (ix+$0a),a
A74B: DD 73 0B    ld   (ix+$0b),e
A74E: D9          exx
A74F: 7A          ld   a,d
A750: E6 F3       and  $F3
A752: DD 77 08    ld   (ix+$08),a
A755: DD 73 09    ld   (ix+$09),e
A758: C9          ret

		; this draws a strip of tile characters across, the system draws 4 rows of them at a time, and it's just 16 across.
		; ix is index to the current strip of data, de being the screen memory.
		; Source and Destination are pre-setup at index locations in IX which seems always $ef00 scratch ram
		; once the chunk of characters has been written, all locations are updated and saved back.
		; This acts as a circular buffer so it's constantly rotating around the source - destination memory.
DRAW_TILE_BLOCK:
A759: 0E 04       ld   c,$04	; This is y row counter
A75B: DD 66 0C    ld   h,(ix+$0c)	; Source character tile map buffer High
A75E: DD 6E 0D    ld   l,(ix+$0d)	; and Low bytes
A761: DD 56 0E    ld   d,(ix+$0e)	; Destination Hi
A764: DD 5E 0F    ld   e,(ix+$0f)
A767: 06 10       ld   b,$10	; setup the x counter
A769: 7E          ld   a,(hl)	; get tile data
A76A: 12          ld   (de),a	; save to screen
A76B: 23          inc  hl	; add 1 to source
A76C: 7E          ld   a,(hl)	; get palette and other character bits
A76D: CB D2       set  2,d	; add $400 setting the high bit 2 does this trick
A76F: 12          ld   (de),a	; save the color RAM data
A770: CB 92       res  2,d	; back to video RAM values
A772: 23          inc  hl	; move source on
A773: 13          inc  de	; move destination on
A774: 10 F3       djnz $A769	; count all 16 across
A776: EB          ex   de,hl	; swap destination and source for the add function.
A777: 3E 10       ld   a,$10	; now add on to next line. remember one line is actually 32 ($20) but pointers already at halfway
A779: DF          rst	ADD_A_TO_HL	; call ADD_A_TO_HL
A77A: EB          ex   de,hl	; swap back source and destination
A77B: 0D          dec  c	; now do all in the y position
A77C: 20 E9       jr   nz,$A767	; loop until completed.
A77E: 7C          ld   a,h
A77F: E6 F3       and  $F3	; Keep source data in a circular buffer so it's always $f000 - $f300 masking
A781: DD 77 0C    ld   (ix+$0c),a	; save HL positions back to indexed data
A784: DD 75 0D    ld   (ix+$0d),l	; save the low
A787: EB          ex   de,hl	; swap over
A788: 7C          ld   a,h	; now keep destination address as $d800 - $db00
A789: E6 DB       and  $DB
A78B: DD 77 0E    ld   (ix+$0e),a	; save the destination screen memory High
A78E: DD 75 0F    ld   (ix+$0f),l	; and save low
A791: C9          ret	; Get out of here.

CLEAR_BACKGROUND:
A792: 21 00 D8    ld   hl,VIDEO_RAM
A795: 11 01 D8    ld   de,VIDEO_RAM+1
A798: 01 FF 03    ld   bc,$03FF	; 1k of video memory
A79B: 36 F8       ld   (hl),$F8	; $f8 is blank
A79D: ED B0       ldir
A79F: 01 00 04    ld   bc,$0400	; 1k colour memory
A7A2: 36 00       ld   (hl),$00
A7A4: ED B0       ldir
A7A6: C9          ret


		; Helicopter sprite table, pairs of sprite numbers and attributes
		; Each table entry is pointed too by table at $AC7E first bytes are low high order for this table set


; One code and flags pair per blade piece. Row placement comes from the $AC54 directory.
ROTOR_PIECES:
A7A7:   db  $C4,$80,$C5,$80,$CA,$80,$CB,$80,$CC,$80,$CD,$80,$CE,$80   ; size 0 phase 0  descriptor $AC7E
A7B5:   db  $D2,$88,$CD,$8C,$CC,$8C,$CB,$8C,$CA,$8C,$D3,$88,$DA,$88,$D9,$88,$D8,$88   ; size 0 phase 1  descriptor $AC87
A7C7:   db  $CA,$84,$CB,$84,$CC,$84,$CD,$84,$D2,$80,$D8,$80,$D9,$80,$DA,$80,$D3,$80   ; size 0 phase 2  descriptor $AC93
A7D9:   db  $C5,$88,$C4,$88,$CE,$88,$CD,$88,$CC,$88,$CB,$88,$CA,$88   ; size 0 phase 3  descriptor $AC9F
A7E7:   db  $C8,$84,$D0,$88,$D0,$80,$DD,$88,$DC,$80,$DC,$80,$DD,$80   ; size 0 phase 4  descriptor $ACA8
A7F5:   db  $C0,$88,$C0,$80,$C8,$80   ; size 0 phase 5  descriptor $ACB4
A7FB:   db  $CA,$80,$CB,$80,$C6,$80,$C7,$80   ; size 1 phase 0  descriptor $ACBD
A803:   db  $D5,$88,$CD,$8C,$CC,$8C,$CB,$8C,$CA,$8C,$D4,$88,$D8,$88   ; size 1 phase 1  descriptor $ACC3
A811:   db  $CA,$84,$CB,$84,$CC,$84,$CD,$84,$D5,$80,$D8,$80,$D4,$80   ; size 1 phase 2  descriptor $ACCF
A81F:   db  $C7,$88,$C6,$88,$CB,$88,$CA,$88   ; size 1 phase 3  descriptor $ACDB
A827:   db  $C8,$8C,$D0,$88,$D0,$80   ; size 1 phase 4  descriptor $ACE1
A82D:   db  $DE,$88,$DE,$80,$C8,$80   ; size 1 phase 5  descriptor $ACEA
A833:   db  $CA,$80,$DB,$80,$DF,$80,$D7,$80   ; size 2 phase 0  descriptor $ACF3
A83B:   db  $D6,$88,$C3,$88,$CC,$8C,$CB,$8C,$CA,$8C,$C1,$88,$CF,$88   ; size 2 phase 1  descriptor $ACF9
A849:   db  $CA,$84,$CB,$84,$CC,$84,$C3,$80,$D6,$80,$CF,$80,$C1,$80   ; size 2 phase 2  descriptor $AD05
A857:   db  $D7,$88,$DF,$88,$DB,$88,$CA,$88   ; size 2 phase 3  descriptor $AD11
A85F:   db  $C8,$8C,$C9,$88,$C9,$80   ; size 2 phase 4  descriptor $AD17
A865:   db  $C8,$80   ; size 2 phase 5  descriptor $AD20

HELICOPTER_RIDE:
A867: DD 21 60 E1 ld   ix,HELICOPTER_DATA	; Helicopter Data table
A86B: FD 21 4C FE ld   iy,HW_SPRITE_19	; sprite address
A86F: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
A873: DD 36 03 80 ld   (ix+TABLE_X_coord),$80
A877: DD 36 04 00 ld   (ix+TABLE_X_low),$00
A87B: DD 36 05 30 ld   (ix+TABLE_Y_coord),$30
A87F: DD 36 06 00 ld   (ix+TABLE_Y_low),$00
A883: 21 00 01    ld   hl,$0100
A886: DD 74 07    ld   (ix+TABLE_new_X_high),h
A889: DD 75 08    ld   (ix+TABLE_new_X_low),l
A88C: 21 FC FF    ld   hl,$FFFC
A88F: DD 74 09    ld   (ix+TABLE_new_Y_high),h
A892: DD 75 0A    ld   (ix+TABLE_new_Y_low),l
A895: DD 36 0B 80 ld   (ix+TABLE_X_Add_low),$80
A899: DD 36 13 00 ld   (ix+ITEM_TYPE),$00
A89D: DD 36 14 00 ld   (ix+$14),$00
A8A1: 21 00 01    ld   hl,$0100	; Countdown passed
A8A4: CD 0F AB    call $AB0F
A8A7: C9          ret

A8A8: CD 63 AD    call $AD63
A8AB: DD 21 60 E1 ld   ix,HELICOPTER_DATA
A8AF: FD 21 4C FE ld   iy,HW_SPRITE_19
A8B3: CD C1 A8    call $A8C1
A8B6: DD 7E 00    ld   a,(ix+TABLE_STATUS)
A8B9: A7          and  a
A8BA: C8          ret  z
A8BB: CD 27 AB    call $AB27
A8BE: C3 CE AB    jp   $ABCE
A8C1: DD 66 15    ld   h,(ix+TABLE_COUNTDOWN)
A8C4: DD 6E 16    ld   l,(ix+$16)
A8C7: 2B          dec  hl
A8C8: DD 74 15    ld   (ix+TABLE_COUNTDOWN),h
A8CB: DD 75 16    ld   (ix+$16),l
A8CE: 7C          ld   a,h
A8CF: B5          or   l
A8D0: CC F9 A8    call z,$A8F9
A8D3: DD 7E 14    ld   a,(ix+$14)
A8D6: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$a8f1	; Table 0
		dw	$a8f4	; Table 1
		dw	$a8f4	; Table 2
		dw	$a8f4	; Table 3
		dw	$a8f4	; Table 4
		dw	$a8f4	; Table 5
		dw	$a8f4	; Table 6
		dw	$a8f4	; Table 7
		dw	$a8f4	; Table 8
		dw	$a8f4	; Table 9
		dw	$a8f4	; Table A
		dw	$a8f4	; Table B
		dw	$a8f5	; Table C

A8F1: C3 46 AA    jp   $AA46
A8F4: C9          ret
A8F5: C3 46 AA    jp   $AA46

A8F8: C9          ret
A8F9: DD 7E 14    ld   a,(ix+$14)
A8FC: DD 34 14    inc  (ix+$14)
A8FF: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$a91a	; Table 0
		dw	$a91d	; Table 1
		dw	$a92c	; Table 2
		dw	$a92f	; Table 3
		dw	$a955	; Table 4
		dw	$a958	; Table 5
		dw	$a95e	; Table 6
		dw	$a972	; Table 7
		dw	$a975	; Table 8
		dw	$a978	; Table 9
		dw	$a97b	; Table A
		dw	$a97e	; Table B

A918: 09          add  hl,bc
A919: 8B          adc  a,e
A91A: C3 97 AA    jp   $AA97

A91D: DD 34 13    inc  (ix+ITEM_TYPE)
A920: 21 E8 FF    ld   hl,$FFE8
A923: CD 01 AB    call $AB01
A926: 21 18 00    ld   hl,ADD_A_TO_HL
A929: C3 0F AB    jp   $AB0F

A92C: C3 BB AA    jp   $AABB

A92F: 3A 00 E1    ld   a,(PLAYER_DATA)
A932: FE FE       cp   $FE
A934: C2 4B A9    jp   nz,$A94B
A937: AF          xor  a
A938: 32 00 E1    ld   (PLAYER_DATA),a
A93B: 32 3A FF    ld   ($FF3A),a
A93E: 32 3E FF    ld   ($FF3E),a
A941: 32 42 FF    ld   ($FF42),a
A944: 3C          inc  a
A945: 32 B7 E0    ld   ($E0B7),a
A948: C3 C1 AA    jp   $AAC1
A94B: DD 36 14 03 ld   (ix+$14),$03
A94F: 21 07 00    ld   hl,$0007
A952: C3 0F AB    jp   $AB0F

A955: C3 C7 AA    jp   $AAC7

A958: CD 93 86    call SFX_HELI_RIDE
A95B: C3 D9 AA    jp   $AAD9

A95E: 3A B7 E0    ld   a,($E0B7)
A961: FE 02       cp   $02
A963: 20 03       jr   nz,$A968
A965: C3 97 AA    jp   $AA97
A968: DD 36 14 06 ld   (ix+$14),$06
A96C: 21 07 00    ld   hl,$0007
A96F: C3 0F AB    jp   $AB0F

A972: C3 A9 AA    jp   $AAA9

A975: C3 BB AA    jp   $AABB

A978: C3 C1 AA    jp   $AAC1

A97B: C3 C7 AA    jp   $AAC7

A97E: C3 D9 AA    jp   $AAD9

A981: E1          pop  hl
A982: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
A986: CD A3 A9    call $A9A3
A989: C9          ret

A98A: 21 30 FE    ld   hl,HW_SPRITE_12	; Large sprite 1
A98D: 11 AC FE    ld   de,HW_SPRITE_43
A990: 01 80 00    ld   bc,$0080
A993: ED B0       ldir
A995: 21 3C FE    ld   hl,HW_SPRITE_15	; $FE3C
A998: 11 3D FE    ld   de,$FE3D
A99B: 36 00       ld   (hl),$00
A99D: 01 0F 00    ld   bc,$000F
A9A0: ED B0       ldir
A9A2: C9          ret

A9A3: 11 30 FE    ld   de,HW_SPRITE_12	; Large sprite 1
A9A6: 21 AC FE    ld   hl,HW_SPRITE_43
A9A9: 01 80 00    ld   bc,$0080
A9AC: ED B0       ldir
A9AE: 21 AC FE    ld   hl,HW_SPRITE_43
A9B1: 11 AD FE    ld   de,$FEAD
A9B4: 36 00       ld   (hl),$00
A9B6: 01 7F 00    ld   bc,$007F
A9B9: ED B0       ldir
A9BB: C9          ret

A9BC: CD 84 86    call SFX_HELI_ARRIVE
A9BF: CD 8A A9    call $A98A
A9C2: DD 21 60 E1 ld   ix,HELICOPTER_DATA	; large sprite data table for heli-ride
A9C6: FD 21 4C FE ld   iy,HW_SPRITE_19	; Used for helicopter ride
A9CA: DD 36 00 FF ld   (ix+TABLE_STATUS),$FF
A9CE: DD 36 03 80 ld   (ix+TABLE_X_coord),$80
A9D2: DD 36 04 00 ld   (ix+TABLE_X_low),$00
A9D6: DD 36 05 30 ld   (ix+TABLE_Y_coord),$30
A9DA: DD 36 06 00 ld   (ix+TABLE_Y_low),$00
A9DE: 21 00 01    ld   hl,$0100
A9E1: DD 74 07    ld   (ix+TABLE_new_X_high),h
A9E4: DD 75 08    ld   (ix+TABLE_new_X_low),l
A9E7: 21 FC FF    ld   hl,$FFFC
A9EA: DD 74 09    ld   (ix+TABLE_new_Y_high),h
A9ED: DD 75 0A    ld   (ix+TABLE_new_Y_low),l
A9F0: DD 36 0B 80 ld   (ix+TABLE_X_Add_low),$80
A9F4: DD 36 13 00 ld   (ix+ITEM_TYPE),$00
A9F8: DD 36 14 00 ld   (ix+$14),$00
A9FC: 21 00 01    ld   hl,$0100
A9FF: CD 0F AB    call $AB0F
AA02: C9          ret

AA03: CD 63 AD    call $AD63
AA06: DD 21 60 E1 ld   ix,HELICOPTER_DATA	; Helicopter table
AA0A: FD 21 4C FE ld   iy,HW_SPRITE_19	; start with this sprite as there is a bucket load needed
AA0E: CD 17 AA    call $AA17
AA11: CD 27 AB    call $AB27
AA14: C3 1F AB    jp   $AB1F

AA17: DD 66 15    ld   h,(ix+TABLE_COUNTDOWN)	; used for a countdown timer two bytes
AA1A: DD 6E 16    ld   l,(ix+$16)
AA1D: 2B          dec  hl	; -1
AA1E: DD 74 15    ld   (ix+TABLE_COUNTDOWN),h
AA21: DD 75 16    ld   (ix+$16),l	; save back
AA24: 7C          ld   a,h
AA25: B5          or   l	; check if reached 0
AA26: CC 7F AA    call z,$AA7F	; if so then call next phase of animation
AA29: DD 7E 14    ld   a,(ix+$14)	; jump action number
AA2C: E6 07       and  $07	; keep it real 0-7 (actually just 6)
AA2E: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$aa3d	; Table 0
		dw	$aa41	; Table 1
		dw	$aa41	; Table 2
		dw	$aa41	; Table 3
		dw	$aa41	; Table 4
		dw	$aa41	; Table 5
		dw	$aa42	; Table 6

AA3D: CD 46 AA    call $AA46
AA40: C9          ret
AA41: C9          ret
AA42: CD 46 AA    call $AA46
AA45: C9          ret
AA46: DD 66 07    ld   h,(ix+TABLE_new_X_high)
AA49: DD 6E 08    ld   l,(ix+TABLE_new_X_low)
AA4C: 3A 02 E0    ld   a,(FRAME_SYNC)
AA4F: E6 03       and  $03
AA51: 20 16       jr   nz,$AA69
AA53: DD 7E 0B    ld   a,(ix+TABLE_X_Add_low)
AA56: A7          and  a
AA57: 28 10       jr   z,$AA69
AA59: DD 35 0B    dec  (ix+TABLE_X_Add_low)
AA5C: DD 56 09    ld   d,(ix+TABLE_new_Y_high)
AA5F: DD 5E 0A    ld   e,(ix+TABLE_new_Y_low)
AA62: 19          add  hl,de
AA63: DD 74 07    ld   (ix+TABLE_new_X_high),h
AA66: DD 75 08    ld   (ix+TABLE_new_X_low),l
AA69: DD 7E 04    ld   a,(ix+TABLE_X_low)
AA6C: DD 56 05    ld   d,(ix+TABLE_Y_coord)
AA6F: DD 5E 06    ld   e,(ix+TABLE_Y_low)
AA72: 19          add  hl,de
AA73: DD 74 05    ld   (ix+TABLE_Y_coord),h
AA76: DD 75 06    ld   (ix+TABLE_Y_low),l
AA79: CE 00       adc  a,$00
AA7B: DD 77 04    ld   (ix+TABLE_X_low),a
AA7E: C9          ret

AA7F: DD 7E 14    ld   a,(ix+$14)	; jump table current value
AA82: DD 34 14    inc  (ix+$14)
AA85: FE 06       cp   $06
AA87: CA 16 AB    jp   z,$AB16
AA8A: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$aa97	; Table 0
		dw	$aaa9	; Table 1
		dw	$aabb	; Table 2
		dw	$aac1	; Table 3
		dw	$aac7	; Table 4
		dw	$aad9	; Table 5

AA97: CD 89 86    call SFX_HELI_LAND	; Helicopter Sound
AA9A: DD 34 13    inc  (ix+ITEM_TYPE)
AA9D: 21 E8 FF    ld   hl,$FFE8
AAA0: CD 01 AB    call $AB01
AAA3: 21 18 00    ld   hl,$0018
AAA6: C3 0F AB    jp   $AB0F

AAA9: DD 34 13    inc  (ix+ITEM_TYPE)
AAAC: 21 E8 FF    ld   hl,$FFE8
AAAF: CD 01 AB    call $AB01
AAB2: CD 54 AD    call $AD54
AAB5: 21 18 00    ld   hl,$0018
AAB8: C3 0F AB    jp   $AB0F

AABB: 21 01 00    ld   hl,$0001
AABE: C3 0F AB    jp   $AB0F

AAC1: 21 10 00    ld   hl,$0010
AAC4: C3 0F AB    jp   $AB0F

AAC7: CD 8E 86    call SFX_HELI_LIFT
AACA: DD 35 13    dec  (ix+ITEM_TYPE)
AACD: 21 18 00    ld   hl,$0018
AAD0: CD 01 AB    call $AB01
AAD3: 21 10 00    ld   hl,$0010
AAD6: C3 0F AB    jp   $AB0F

AAD9: DD 35 13    dec  (ix+ITEM_TYPE)
AADC: 21 18 00    ld   hl,$0018
AADF: CD 01 AB    call $AB01
AAE2: 21 00 00    ld   hl,$0000
AAE5: DD 74 07    ld   (ix+TABLE_new_X_high),h
AAE8: DD 75 08    ld   (ix+TABLE_new_X_low),l
AAEB: 21 11 00    ld   hl,$0011
AAEE: DD 74 09    ld   (ix+TABLE_new_Y_high),h
AAF1: DD 75 0A    ld   (ix+TABLE_new_Y_low),l
AAF4: DD 36 0B 80 ld   (ix+TABLE_X_Add_low),$80
AAF8: 21 80 00    ld   hl,$0080
AAFB: C3 0F AB    jp   $AB0F

AAFE: 21 E8 FF    ld   hl,$FFE8
AB01: DD 56 04    ld   d,(ix+TABLE_X_low)
AB04: DD 5E 05    ld   e,(ix+TABLE_Y_coord)
AB07: 19          add  hl,de
AB08: DD 74 04    ld   (ix+TABLE_X_low),h
AB0B: DD 75 05    ld   (ix+TABLE_Y_coord),l
AB0E: C9          ret

AB0F: DD 74 15    ld   (ix+TABLE_COUNTDOWN),h
AB12: DD 75 16    ld   (ix+$16),l
AB15: C9          ret

AB16: E1          pop  hl
AB17: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
AB1B: CD A3 A9    call $A9A3
AB1E: C9          ret
AB1F: DD 7E 00    ld   a,(ix+TABLE_STATUS)
AB22: A7          and  a
AB23: C8          ret  z
AB24: C3 CE AB    jp   $ABCE
AB27: DD 7E 13    ld   a,(ix+ITEM_TYPE)
AB2A: 21 34 AB    ld   hl,$AB34
AB2D: EF          rst	INDEX_ED_AT_2A_PLUS_HL
AB2E: CD 88 2B    call HW_SPRITE_UPDATER	; do one set
AB31: C3 88 2B    jp   HW_SPRITE_UPDATER	; then do another set sprites below table


; Two groups per size. $AB27 calls the group plotter twice. $FF in a code slot leaves a gap.
HELI_BODY_PTRS:
AB34:   dw  $AB3A,$AB6A,$AB9A   ; size -> body
AB3A:   db  $0B,$90   ; size 0 half 0, 11 positions, common flags
AB3C:   db  $F0,$E7   ; dx=-16 dy=+0
AB3E:   db  $EF,$EE   ; dx=-32 dy=-16
AB40:   db  $FF,$EF   ; dx=-16 dy=-16
AB42:   db  $EE,$E4   ; dx=-32 dy=-32
AB44:   db  $FE,$E5   ; dx=-16 dy=-32
AB46:   db  $ED,$EC   ; dx=-32 dy=-48
AB48:   db  $FD,$ED   ; dx=-16 dy=-48
AB4A:   db  $EC,$F4   ; dx=-32 dy=-64
AB4C:   db  $FC,$F5   ; dx=-16 dy=-64
AB4E:   db  $EB,$FC   ; dx=-32 dy=-80
AB50:   db  $FB,$FD   ; dx=-16 dy=-80
AB52:   db  $0B,$98   ; size 0 half 1, 11 positions, common flags
AB54:   db  $00,$E7   ; dx=+0 dy=+0
AB56:   db  $1F,$EE   ; dx=+16 dy=-16
AB58:   db  $0F,$EF   ; dx=+0 dy=-16
AB5A:   db  $1E,$E4   ; dx=+16 dy=-32
AB5C:   db  $0E,$E5   ; dx=+0 dy=-32
AB5E:   db  $1D,$EC   ; dx=+16 dy=-48
AB60:   db  $0D,$ED   ; dx=+0 dy=-48
AB62:   db  $1C,$F4   ; dx=+16 dy=-64
AB64:   db  $0C,$F5   ; dx=+0 dy=-64
AB66:   db  $1B,$FC   ; dx=+16 dy=-80
AB68:   db  $0B,$FD   ; dx=+0 dy=-80
AB6A:   db  $0B,$90   ; size 1 half 0, 11 positions, common flags
AB6C:   db  $F0,$E6   ; dx=-16 dy=+0
AB6E:   db  $EF,$E2   ; dx=-32 dy=-16
AB70:   db  $FF,$E3   ; dx=-16 dy=-16
AB72:   db  $EE,$EA   ; dx=-32 dy=-32
AB74:   db  $FE,$EB   ; dx=-16 dy=-32
AB76:   db  $ED,$F2   ; dx=-32 dy=-48
AB78:   db  $FD,$F3   ; dx=-16 dy=-48
AB7A:   db  $EC,$FA   ; dx=-32 dy=-64
AB7C:   db  $FC,$FB   ; dx=-16 dy=-64
AB7E:   db  $ED,$FF   ; dx=-32 dy=-48 skip
AB80:   db  $ED,$FF   ; dx=-32 dy=-48 skip
AB82:   db  $0B,$98   ; size 1 half 1, 11 positions, common flags
AB84:   db  $00,$E6   ; dx=+0 dy=+0
AB86:   db  $1F,$E2   ; dx=+16 dy=-16
AB88:   db  $0F,$E3   ; dx=+0 dy=-16
AB8A:   db  $1E,$EA   ; dx=+16 dy=-32
AB8C:   db  $0E,$EB   ; dx=+0 dy=-32
AB8E:   db  $1D,$F2   ; dx=+16 dy=-48
AB90:   db  $0D,$F3   ; dx=+0 dy=-48
AB92:   db  $1C,$FA   ; dx=+16 dy=-64
AB94:   db  $0C,$FB   ; dx=+0 dy=-64
AB96:   db  $1D,$FF   ; dx=+16 dy=-48 skip
AB98:   db  $1D,$FF   ; dx=+16 dy=-48 skip
AB9A:   db  $0B,$90   ; size 2 half 0, 11 positions, common flags
AB9C:   db  $E0,$E0   ; dx=-32 dy=+0
AB9E:   db  $F0,$E1   ; dx=-16 dy=+0
ABA0:   db  $EF,$E8   ; dx=-32 dy=-16
ABA2:   db  $FF,$E9   ; dx=-16 dy=-16
ABA4:   db  $EE,$F0   ; dx=-32 dy=-32
ABA6:   db  $FE,$F1   ; dx=-16 dy=-32
ABA8:   db  $ED,$F8   ; dx=-32 dy=-48
ABAA:   db  $FD,$F9   ; dx=-16 dy=-48
ABAC:   db  $ED,$FF   ; dx=-32 dy=-48 skip
ABAE:   db  $ED,$FF   ; dx=-32 dy=-48 skip
ABB0:   db  $ED,$FF   ; dx=-32 dy=-48 skip
ABB2:   db  $0B,$98   ; size 2 half 1, 11 positions, common flags
ABB4:   db  $10,$E0   ; dx=+16 dy=+0
ABB6:   db  $00,$E1   ; dx=+0 dy=+0
ABB8:   db  $1F,$E8   ; dx=+16 dy=-16
ABBA:   db  $0F,$E9   ; dx=+0 dy=-16
ABBC:   db  $1E,$F0   ; dx=+16 dy=-32
ABBE:   db  $0E,$F1   ; dx=+0 dy=-32
ABC0:   db  $1D,$F8   ; dx=+16 dy=-48
ABC2:   db  $0D,$F9   ; dx=+0 dy=-48
ABC4:   db  $1D,$FF   ; dx=+16 dy=-48 skip
ABC6:   db  $1D,$FF   ; dx=+16 dy=-48 skip
ABC8:   db  $1D,$FF   ; dx=+16 dy=-48 skip

ABCA: DD 21 60 E1 ld   ix,HELICOPTER_DATA
ABCE: CD 26 AD    call $AD26
ABD1: DD 7E 00    ld   a,(ix+TABLE_STATUS)
ABD4: A7          and  a
ABD5: C8          ret  z

; The stack supplies a synthetic return to $A2CF. A search for CALL alone misses the palm animation.
ABD6: 21 CF A2    ld   hl,$A2CF
ABD9: E5          push hl
ABDA: DD 34 17    inc  (ix+$17)
ABDD: DD 7E 17    ld   a,(ix+$17)
ABE0: FE 06       cp   $06
ABE2: 38 05       jr   c,$ABE9
ABE4: 3E 00       ld   a,$00
ABE6: DD 77 17    ld   (ix+$17),a
ABE9: DD 66 04    ld   h,(ix+TABLE_X_low)
ABEC: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
ABEF: 11 F6 FF    ld   de,$FFF6
ABF2: 19          add  hl,de
ABF3: DD 74 0C    ld   (ix+TABLE_X_Add_high),h
ABF6: DD 75 0D    ld   (ix+$0d),l
ABF9: FD 21 18 FE ld   iy,HW_SPRITE_6
ABFD: 47          ld   b,a
ABFE: DD 7E 13    ld   a,(ix+ITEM_TYPE)
AC01: E6 03       and  $03
AC03: 21 54 AC    ld   hl,$AC54
AC06: EF          rst	INDEX_ED_AT_2A_PLUS_HL
AC07: DD 66 03    ld   h,(ix+TABLE_X_coord)
AC0A: DD 6E 0D    ld   l,(ix+$0d)
AC0D: DD 7E 0C    ld   a,(ix+TABLE_X_Add_high)
AC10: E6 01       and  $01
AC12: 4F          ld   c,a
AC13: E5          push hl
AC14: 78          ld   a,b
AC15: EB          ex   de,hl
AC16: EF          rst	INDEX_ED_AT_2A_PLUS_HL
AC17: D5          push de	; transfer de to IX
AC18: DD E1       pop  ix
AC1A: DD 5E 00    ld   e,(ix+TABLE_STATUS)	; get mast sprite data table low byte
AC1D: DD 56 01    ld   d,(ix+$01)	; get master sprite data table entry high byte starts @ $a7a7
AC20: DD 7E 02    ld   a,(ix+$02)	; how many sprites in the y direction to plot
AC23: 08          ex   af,af'
AC24: E1          pop  hl

AC25: DD 46 03    ld   b,(ix+TABLE_X_coord)	; how many sprites across the x direction to plot
AC28: 7C          ld   a,h
AC29: DD 86 04    add  a,(ix+TABLE_X_low)
AC2C: 67          ld   h,a
AC2D: 7D          ld   a,l
AC2E: E5          push hl
AC2F: D5          push de
AC30: 61          ld   h,c
AC31: DD 5E 05    ld   e,(ix+TABLE_Y_coord)
AC34: 16 00       ld   d,$00
AC36: CB 7B       bit  7,e
AC38: 28 01       jr   z,$AC3B
AC3A: 14          inc  d
AC3B: 19          add  hl,de
AC3C: 7C          ld   a,h
AC3D: E6 01       and  $01
AC3F: 4F          ld   c,a
AC40: 7D          ld   a,l
AC41: D1          pop  de
AC42: E1          pop  hl
AC43: 6F          ld   l,a
AC44: CD 34 AD    call $AD34
AC47: DD 23       inc  ix
AC49: DD 23       inc  ix
AC4B: DD 23       inc  ix
AC4D: 08          ex   af,af'
AC4E: 3D          dec  a
AC4F: C8          ret  z
AC50: 08          ex   af,af'
AC51: C3 25 AC    jp   $AC25


; $ABCE uses size, then rotor phase. Each pose starts with a sprite list address and a row count.
; Each row holds count, signed dx, signed dy. Offsets start at the previous row END after 16 pixels per piece.
ROTOR_POSE_PTRS:
AC54:   dw  $AC5A,$AC66,$AC72   ; size -> phase directory
AC5A:   dw  $AC7E,$AC87,$AC93,$AC9F,$ACA8,$ACB4   ; size 0, phases 0-5
AC66:   dw  $ACBD,$ACC3,$ACCF,$ACDB,$ACE1,$ACEA   ; size 1, phases 0-5
AC72:   dw  $ACF3,$ACF9,$AD05,$AD11,$AD17,$AD20   ; size 2, phases 0-5

ROTOR_0_0:
AC7E:   dw  $A7A7   ; code and flags stream
AC80:   db  $02   ; row count
AC81:   db  $02,$20,$20   ; 2 pieces dx=+32 dy=+32 from $A7A7
AC84:   db  $05,$C0,$F0   ; 5 pieces dx=-64 dy=-16 from $A7AB

ROTOR_0_1:
AC87:   dw  $A7B5   ; code and flags stream
AC89:   db  $03   ; row count
AC8A:   db  $05,$B0,$00   ; 5 pieces dx=-80 dy=+0 from $A7B5
AC8D:   db  $01,$A0,$F3   ; 1 pieces dx=-96 dy=-13 from $A7BF
AC90:   db  $03,$00,$FD   ; 3 pieces dx=+0 dy=-3 from $A7C1

ROTOR_0_2:
AC93:   dw  $A7C7   ; code and flags stream
AC95:   db  $03   ; row count
AC96:   db  $05,$00,$00   ; 5 pieces dx=+0 dy=+0 from $A7C7
AC99:   db  $03,$D0,$F0   ; 3 pieces dx=-48 dy=-16 from $A7D1
AC9C:   db  $01,$00,$03   ; 1 pieces dx=+0 dy=+3 from $A7D7

ROTOR_0_3:
AC9F:   dw  $A7D9   ; code and flags stream
ACA1:   db  $02   ; row count
ACA2:   db  $02,$C0,$20   ; 2 pieces dx=-64 dy=+32 from $A7D9
ACA5:   db  $05,$D0,$F0   ; 5 pieces dx=-48 dy=-16 from $A7DD

ROTOR_0_4:
ACA8:   dw  $A7E7   ; code and flags stream
ACAA:   db  $03   ; row count
ACAB:   db  $01,$F8,$00   ; 1 pieces dx=-8 dy=+0 from $A7E7
ACAE:   db  $02,$E8,$F0   ; 2 pieces dx=-24 dy=-16 from $A7E9
ACB1:   db  $04,$D0,$F0   ; 4 pieces dx=-48 dy=-16 from $A7ED

ROTOR_0_5:
ACB4:   dw  $A7F5   ; code and flags stream
ACB6:   db  $02   ; row count
ACB7:   db  $02,$F0,$20   ; 2 pieces dx=-16 dy=+32 from $A7F5
ACBA:   db  $01,$E8,$F0   ; 1 pieces dx=-24 dy=-16 from $A7F9

ROTOR_1_0:
ACBD:   dw  $A7FB   ; code and flags stream
ACBF:   db  $01   ; row count
ACC0:   db  $04,$00,$10   ; 4 pieces dx=+0 dy=+16 from $A7FB

ROTOR_1_1:
ACC3:   dw  $A803   ; code and flags stream
ACC5:   db  $03   ; row count
ACC6:   db  $01,$B0,$F8   ; 1 pieces dx=-80 dy=-8 from $A803
ACC9:   db  $04,$00,$08   ; 4 pieces dx=+0 dy=+8 from $A805
ACCC:   db  $02,$C0,$F0   ; 2 pieces dx=-64 dy=-16 from $A80D

ROTOR_1_2:
ACCF:   dw  $A811   ; code and flags stream
ACD1:   db  $03   ; row count
ACD2:   db  $04,$00,$00   ; 4 pieces dx=+0 dy=+0 from $A811
ACD5:   db  $01,$00,$F8   ; 1 pieces dx=+0 dy=-8 from $A819
ACD8:   db  $02,$D0,$F8   ; 2 pieces dx=-48 dy=-8 from $A81B

ROTOR_1_3:
ACDB:   dw  $A81F   ; code and flags stream
ACDD:   db  $01   ; row count
ACDE:   db  $04,$C0,$10   ; 4 pieces dx=-64 dy=+16 from $A81F

ROTOR_1_4:
ACE1:   dw  $A827   ; code and flags stream
ACE3:   db  $02   ; row count
ACE4:   db  $01,$F8,$00   ; 1 pieces dx=-8 dy=+0 from $A827
ACE7:   db  $02,$E8,$F0   ; 2 pieces dx=-24 dy=-16 from $A829

ROTOR_1_5:
ACEA:   dw  $A82D   ; code and flags stream
ACEC:   db  $02   ; row count
ACED:   db  $02,$F0,$20   ; 2 pieces dx=-16 dy=+32 from $A82D
ACF0:   db  $01,$E8,$F0   ; 1 pieces dx=-24 dy=-16 from $A831

ROTOR_2_0:
ACF3:   dw  $A833   ; code and flags stream
ACF5:   db  $01   ; row count
ACF6:   db  $04,$00,$10   ; 4 pieces dx=+0 dy=+16 from $A833

ROTOR_2_1:
ACF9:   dw  $A83B   ; code and flags stream
ACFB:   db  $03   ; row count
ACFC:   db  $01,$B0,$F8   ; 1 pieces dx=-80 dy=-8 from $A83B
ACFF:   db  $04,$00,$08   ; 4 pieces dx=+0 dy=+8 from $A83D
AD02:   db  $02,$C0,$F0   ; 2 pieces dx=-64 dy=-16 from $A845

ROTOR_2_2:
AD05:   dw  $A849   ; code and flags stream
AD07:   db  $03   ; row count
AD08:   db  $04,$00,$00   ; 4 pieces dx=+0 dy=+0 from $A849
AD0B:   db  $01,$00,$F8   ; 1 pieces dx=+0 dy=-8 from $A851
AD0E:   db  $02,$D0,$F8   ; 2 pieces dx=-48 dy=-8 from $A853

ROTOR_2_3:
AD11:   dw  $A857   ; code and flags stream
AD13:   db  $01   ; row count
AD14:   db  $04,$C0,$10   ; 4 pieces dx=-64 dy=+16 from $A857

ROTOR_2_4:
AD17:   dw  $A85F   ; code and flags stream
AD19:   db  $02   ; row count
AD1A:   db  $01,$F8,$00   ; 1 pieces dx=-8 dy=+0 from $A85F
AD1D:   db  $02,$E8,$F0   ; 2 pieces dx=-24 dy=-16 from $A861

ROTOR_2_5:
AD20:   dw  $A865   ; code and flags stream
AD22:   db  $01   ; row count
AD23:   db  $01,$F8,$10   ; 1 pieces dx=-8 dy=+16 from $A865

AD26: 21 1A FE    ld   hl,$FE1A
AD29: 11 04 00    ld   de,$0004
AD2C: 06 09       ld   b,$09
AD2E: 36 00       ld   (hl),$00
AD30: 19          add  hl,de
AD31: 10 FB       djnz $AD2E
AD33: C9          ret

AD34: FD 74 02    ld   (iy+sprite_x),h	; x increased per hw sprite used
AD37: FD 75 03    ld   (iy+sprite_y),l	; y is same for this loop
AD3A: 1A          ld   a,(de)	; read data table entry
AD3B: 13          inc  de
AD3C: FD 77 00    ld   (iy+sprite_number),a	; use as sprite number
AD3F: 1A          ld   a,(de)	; now get flags
AD40: 13          inc  de	; advance pointer
AD41: 81          add  a,c	; c was current flag point to add to
AD42: FD 77 01    ld   (iy+sprite_flags),a	; save to sprite HW
AD45: 7C          ld   a,h
AD46: C6 10       add  a,$10	; add 16 to sprite x
AD48: 67          ld   h,a
AD49: FD 23       inc  iy	; IY + 4 is next sprite
AD4B: FD 23       inc  iy
AD4D: FD 23       inc  iy
AD4F: FD 23       inc  iy
AD51: 10 E1       djnz $AD34	; b was the count do do as many as requested
AD53: C9          ret

AD54: 3E FF       ld   a,$FF
AD56: 32 20 E4    ld   ($E420),a
AD59: 3C          inc  a
AD5A: 32 34 E4    ld   ($E434),a
AD5D: 3E 18       ld   a,$18
AD5F: 32 35 E4    ld   ($E435),a
AD62: C9          ret


AD63: DD 21 20 E4 ld   ix,$E420
AD67: FD 21 3C FE ld   iy,HW_SPRITE_15
AD6B: DD 7E 00    ld   a,(ix+TABLE_STATUS)
AD6E: A7          and  a
AD6F: C8          ret  z
AD70: DD 35 15    dec  (ix+TABLE_COUNTDOWN)
AD73: CA 6B AE    jp   z,$AE6B
AD76: DD 7E 14    ld   a,(ix+$14)
AD79: E6 03       and  $03

; Passenger sequence: attached, jumping, landing, then walking. $AE6B advances to the next phase.
AD7B: F7          rst  JUMP_TABLE	; Jump table from count a

		dw	$ad84	; Table 0
		dw	$ada3	; Table 1
		dw	$ae08	; Table 2
		dw	$ae32	; Table 3

AD84: 3A 63 E1    ld   a,($E163)
AD87: C6 10       add  a,$10
AD89: FD 77 02    ld   (iy+sprite_x),a
AD8C: DD 77 03    ld   (ix+TABLE_X_coord),a
AD8F: 3A 65 E1    ld   a,($E165)
AD92: C6 F2       add  a,$F2
AD94: FD 77 03    ld   (iy+sprite_y),a
AD97: DD 77 05    ld   (ix+TABLE_Y_coord),a
AD9A: FD 36 00 CE ld   (iy+sprite_number),$CE
AD9E: FD 36 01 00 ld   (iy+sprite_flags),$00
ADA2: C9          ret

ADA3: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
ADA6: 0F          rrca
ADA7: 0F          rrca
ADA8: 0F          rrca
ADA9: E6 07       and  $07
ADAB: 47          ld   b,a
ADAC: 21 E8 AD    ld   hl,$ADE8
ADAF: EF          rst	INDEX_ED_AT_2A_PLUS_HL
ADB0: 1A          ld   a,(de)
ADB1: 13          inc  de
ADB2: DD 77 1E    ld   (ix+$1e),a
ADB5: DD 72 09    ld   (ix+TABLE_new_Y_high),d
ADB8: DD 73 0A    ld   (ix+TABLE_new_Y_low),e
ADBB: 78          ld   a,b
ADBC: 21 FE AD    ld   hl,$ADFE
ADBF: EF          rst	INDEX_ED_AT_2A_PLUS_HL
ADC0: 01 78 00    ld   bc,$0078
ADC3: DD 66 03    ld   h,(ix+TABLE_X_coord)
ADC6: DD 6E 04    ld   l,(ix+TABLE_X_low)
ADC9: 09          add  hl,bc
ADCA: DD 74 03    ld   (ix+TABLE_X_coord),h
ADCD: DD 75 04    ld   (ix+TABLE_X_low),l
ADD0: DD 66 05    ld   h,(ix+TABLE_Y_coord)
ADD3: DD 6E 06    ld   l,(ix+TABLE_Y_low)
ADD6: 19          add  hl,de
ADD7: DD 74 05    ld   (ix+TABLE_Y_coord),h
ADDA: DD 75 06    ld   (ix+TABLE_Y_low),l
ADDD: 0E 00       ld   c,$00
ADDF: DD 66 09    ld   h,(ix+TABLE_new_Y_high)
ADE2: DD 6E 0A    ld   l,(ix+TABLE_new_Y_low)
ADE5: C3 C2 8D    jp   $8DC2


; Helicopter dismount. Step 1 counts down from $28 ticks. Use remaining time >> 3 for pose and signed Y step.
JUMP_OUT_PTRS:
ADE8:   dw  $ADFA,$ADF6,$ADF6,$ADF2,$ADF2   ; pose addresses
ADF2:   db  $00,$C4,$CC,$00   ; layout, codes
ADF6:   db  $00,$C5,$CD,$00
ADFA:   db  $01,$13,$1A,$1B

JUMP_OUT_DY:
ADFE:   dw  $FF20   ; -0.87500 pixels/tick
AE00:   dw  $FF70   ; -0.56250 pixels/tick
AE02:   dw  $FFB0   ; -0.31250 pixels/tick
AE04:   dw  $0040   ; +0.25000 pixels/tick
AE06:   dw  $0080   ; +0.50000 pixels/tick

AE08: 21 20 AE    ld   hl,$AE20
AE0B: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
AE0E: 0F          rrca
AE0F: 0F          rrca
AE10: 0F          rrca
AE11: 0F          rrca
AE12: E6 03       and  $03
AE14: EF          rst	INDEX_ED_AT_2A_PLUS_HL
AE15: EB          ex   de,hl
AE16: 7E          ld   a,(hl)
AE17: 23          inc  hl
AE18: DD 77 1E    ld   (ix+$1e),a
AE1B: 0E 40       ld   c,$40
AE1D: C3 C2 8D    jp   $8DC2

AE20: 		dw	$ae2f	; Table 0
		dw	$ae2c	; Table 1
		dw	$ae2f	; Table 2
		dw	$ae2c	; Table 3

		; first byte is spirites extra, when throw a grenade it's a 2 otherwise it's a 0
AE28:		db      $02, $45, $46, $4f

AE2C: 		db	$00, $46, $4f
ae2f:		db	$00, $47, $4f

AE32: DD 7E 15    ld   a,(ix+TABLE_COUNTDOWN)
AE35: 0F          rrca
AE36: 0F          rrca
AE37: 0F          rrca
AE38: 0F          rrca
AE39: E6 0F       and  $0F
AE3B: 21 63 AE    ld   hl,$AE63
AE3E: EF          rst	INDEX_ED_AT_2A_PLUS_HL
AE3F: DD 73 01    ld   (ix+$01),e
AE42: DD 72 02    ld   (ix+$02),d
AE45: CD 3B 8B    call $8B3B
AE48: DD 66 07    ld   h,(ix+TABLE_new_X_high)
AE4B: DD 6E 08    ld   l,(ix+TABLE_new_X_low)
AE4E: DD 56 09    ld   d,(ix+TABLE_new_Y_high)
AE51: DD 5E 0A    ld   e,(ix+TABLE_new_Y_low)
AE54: DD 74 03    ld   (ix+TABLE_X_coord),h
AE57: DD 75 04    ld   (ix+TABLE_X_low),l
AE5A: DD 72 05    ld   (ix+TABLE_Y_coord),d
AE5D: DD 73 06    ld   (ix+TABLE_Y_low),e
AE60: C3 B1 8C    jp   $8CB1

; Final passenger step. Movement heading and facing by countdown >> 4.
LANDING_WALK:
AE63:   db  $A0,$40
AE65:   db  $B0,$40
AE67:   db  $B0,$40
AE69:   db  $C0,$40

AE6B: DD 34 14    inc  (ix+$14)
AE6E: DD 7E 14    ld   a,(ix+$14)
AE71: FE 04       cp   $04
AE73: 28 0C       jr   z,$AE81
AE75: 21 7D AE    ld   hl,$AE7D	; TABLE below
AE78: E7          rst	INDEX_A_PLUS_HL
AE79: DD 77 15    ld   (ix+TABLE_COUNTDOWN),a
AE7C: C9          ret

; Passenger step durations. Step 1 jumps out, step 2 lands, step 3 walks.
AE7D: 			DB 00,$28,$40,$40

AE81: DD 36 00 00 ld   (ix+TABLE_STATUS),$00
AE85: FD 36 02 00 ld   (iy+sprite_x),$00
AE89: FD 36 06 00 ld   (iy+sprite2_x),$00
AE8D: FD 36 0A 00 ld   (iy+sprite3_x),$00
AE91: CD 06 89    call $8906
AE94: C9          ret
AE95: 3A 02 E0    ld   a,(FRAME_SYNC)
AE98: E6 01       and  $01
AE9A: CA 23 AF    jp   z,$AF23
AE9D: CD E5 AE    call $AEE5
AEA0: C3 A3 AE    jp   $AEA3	; jmp to next address! errrr Joey code!


AEA3: 3A 00 E1    ld   a,(PLAYER_DATA)
AEA6: 3C          inc  a
AEA7: C0          ret  nz
AEA8: DD 21 C0 E2 ld   ix,ENEMY_BULLETS
AEAC: 3A 03 E1    ld   a,(PLAYER_X)
AEAF: 67          ld   h,a
AEB0: 3A 05 E1    ld   a,(PLAYER_Y)
AEB3: 6F          ld   l,a
AEB4: 06 08       ld   b,$08
AEB6: D9          exx
AEB7: 11 20 00    ld   de,$0020
AEBA: D9          exx
AEBB: 16 06       ld   d,$06
AEBD: 1E 0D       ld   e,$0D
AEBF: DD 7E 00    ld   a,(ix+TABLE_STATUS)
AEC2: 3C          inc  a
AEC3: 20 19       jr   nz,$AEDE
AEC5: DD 7E 05    ld   a,(ix+TABLE_Y_coord)
AEC8: 95          sub  l
AEC9: BB          cp   e
AECA: 30 12       jr   nc,$AEDE
AECC: DD 7E 03    ld   a,(ix+TABLE_X_coord)
AECF: 94          sub  h
AED0: 82          add  a,d
AED1: BB          cp   e
AED2: 30 0A       jr   nc,$AEDE
AED4: 3E 3F       ld   a,$3F
AED6: 32 00 E1    ld   (PLAYER_DATA),a
AED9: DD 36 00 01 ld   (ix+TABLE_STATUS),$01
AEDD: C9          ret

AEDE: D9          exx
AEDF: DD 19       add  ix,de
AEE1: D9          exx
AEE2: 10 DB       djnz $AEBF
AEE4: C9          ret

AEE5: 3A 00 E1    ld   a,(PLAYER_DATA)
AEE8: 3C          inc  a
AEE9: C0          ret  nz
AEEA: DD 21 00 E6 ld   ix,ENEMY_SPRITES
AEEE: 3A 03 E1    ld   a,(PLAYER_X)
AEF1: 67          ld   h,a
AEF2: 3A 05 E1    ld   a,(PLAYER_Y)
AEF5: 6F          ld   l,a
AEF6: 06 08       ld   b,$08
AEF8: D9          exx
AEF9: 11 20 00    ld   de,$0020
AEFC: D9          exx
AEFD: 16 06       ld   d,$06
AEFF: 1E 0D       ld   e,$0D
AF01: DD 7E 00    ld   a,(ix+TABLE_STATUS)
AF04: 3C          inc  a
AF05: 20 15       jr   nz,$AF1C
AF07: 7D          ld   a,l
AF08: DD 96 05    sub  (ix+TABLE_Y_coord)
AF0B: BB          cp   e
AF0C: 30 0E       jr   nc,$AF1C
AF0E: DD 7E 03    ld   a,(ix+TABLE_X_coord)
AF11: 94          sub  h
AF12: 82          add  a,d
AF13: BB          cp   e
AF14: 30 06       jr   nc,$AF1C
AF16: 3E 3F       ld   a,$3F
AF18: 32 00 E1    ld   (PLAYER_DATA),a
AF1B: C9          ret
AF1C: D9          exx
AF1D: DD 19       add  ix,de
AF1F: D9          exx
AF20: 10 DF       djnz $AF01
AF22: C9          ret
AF23: 16 0C       ld   d,$0C
AF25: C3 38 00    jp   ADD_DE_TO_EVENT

AF28: DD 21 00 E2 ld   ix,PLAYER_BULLETS
AF2C: 0E 06       ld   c,$06
AF2E: D9          exx
AF2F: 01 20 00    ld   bc,$0020
AF32: D9          exx
AF33: 16 07       ld   d,$07
AF35: 1E 0F       ld   e,$0F
AF37: DD 7E 00    ld   a,(ix+TABLE_STATUS)
AF3A: 3C          inc  a
AF3B: 20 34       jr   nz,$AF71
AF3D: DD 66 03    ld   h,(ix+TABLE_X_coord)
AF40: DD 6E 05    ld   l,(ix+TABLE_Y_coord)
AF43: FD 21 00 E6 ld   iy,ENEMY_SPRITES
AF47: 06 08       ld   b,$08
AF49: FD 7E 00    ld   a,(iy+sprite_number)
AF4C: 3C          inc  a
AF4D: 20 1C       jr   nz,$AF6B
AF4F: 7D          ld   a,l
AF50: FD 96 05    sub  (iy+sprite2_flags)
AF53: C6 04       add  a,$04
AF55: FE 15       cp   $15
AF57: 30 12       jr   nc,$AF6B
AF59: FD 7E 03    ld   a,(iy+sprite_y)
AF5C: 94          sub  h
AF5D: 82          add  a,d
AF5E: BB          cp   e
AF5F: 30 0A       jr   nc,$AF6B
AF61: DD 36 00 01 ld   (ix+TABLE_STATUS),$01
AF65: FD 36 00 3F ld   (iy+sprite_number),$3F
AF69: 18 06       jr   $AF71
AF6B: D9          exx
AF6C: FD 09       add  iy,bc
AF6E: D9          exx
AF6F: 10 D8       djnz $AF49
AF71: D9          exx
AF72: DD 09       add  ix,bc
AF74: D9          exx
AF75: 0D          dec  c
AF76: C8          ret  z
AF77: 18 BE       jr   $AF37
AF79: 3A 40 E1    ld   a,(grenade_TABLE)
AF7C: 3C          inc  a
AF7D: C0          ret  nz
AF7E: 3A 43 E1    ld   a,(grenade_X_coordinate)
AF81: 67          ld   h,a
AF82: 3A 45 E1    ld   a,(grenade_Y_coordinate)
AF85: 6F          ld   l,a
AF86: FD 21 00 E6 ld   iy,ENEMY_SPRITES
AF8A: 06 08       ld   b,$08	; 8 sprites
AF8C: 11 20 00    ld   de,$0020	; table size / sprite
AF8F: FD 7E 00    ld   a,(iy+$00)	; is sprite active
AF92: 3C          inc  a
AF93: 20 17       jr   nz,$AFAC
AF95: 7D          ld   a,l
AF96: FD 96 05    sub  (iy+$05)
AF99: FE 0C       cp   $0C	; withing 12 pixels in y
AF9B: 30 0F       jr   nc,$AFAC
AF9D: FD 7E 03    ld   a,(iy+$03)
AFA0: 94          sub  h
AFA1: C6 05       add  a,$05
AFA3: FE 0B       cp   $0B	; and 11 pixels in x
AFA5: 30 05       jr   nc,$AFAC
AFA7: FD 36 00 3F ld   (iy+$00),$3F	; set to kill
AFAB: C9          ret
AFAC: FD 19       add  iy,de
AFAE: 10 DF       djnz $AF8F
AFB0: C9          ret



; 32 target Y / selector pairs. See $94FA. Gap $40..$FF enables selection, smaller moves past the row.
; Each selector has eight rotating choices. Repeated words weight routes. Some selectors serve several targets.
; X and packed Y offset precede commands. Bit 0 tests terrain AND remains part of the Y addition.
; Command boundaries below are for reading. The board has no general end-of-record check.
ROUTE_DIRECTORY:
AFB1:   dw  $0180,$B031   ; row 00  Y, selector
AFB5:   dw  $0280,$B07C   ; row 01  Y, selector
AFB9:   dw  $0438,$B0D2   ; row 02  Y, selector
AFBD:   dw  $07FF,$B200   ; row 03  Y, selector
AFC1:   dw  $0C38,$B11A   ; row 04  Y, selector
AFC5:   dw  $0DC0,$B15E   ; row 05  Y, selector
AFC9:   dw  $0FFF,$B274   ; row 06  Y, selector
AFCD:   dw  $1438,$B1AE   ; row 07  Y, selector
AFD1:   dw  $17FF,$B2BB   ; row 08  Y, selector
AFD5:   dw  $18B8,$B38D   ; row 09  Y, selector
AFD9:   dw  $1938,$B3E8   ; row 10  Y, selector
AFDD:   dw  $19F8,$B447   ; row 11  Y, selector
AFE1:   dw  $1FFF,$B329   ; row 12  Y, selector
AFE5:   dw  $4100,$B4A6   ; row 13  Y, selector
AFE9:   dw  $4180,$B4F8   ; row 14  Y, selector
AFED:   dw  $4280,$B55D   ; row 15  Y, selector
AFF1:   dw  $4360,$B5B6   ; row 16  Y, selector
AFF5:   dw  $4437,$B613   ; row 17  Y, selector
AFF9:   dw  $47FF,$B2BB   ; row 18  Y, selector
AFFD:   dw  $4AA0,$B661   ; row 19  Y, selector
B001:   dw  $4AE0,$B661   ; row 20  Y, selector
B005:   dw  $4B20,$B661   ; row 21  Y, selector
B009:   dw  $4B60,$B661   ; row 22  Y, selector
B00D:   dw  $4BA0,$B6B5   ; row 23  Y, selector
B011:   dw  $4C37,$B613   ; row 24  Y, selector
B015:   dw  $4D80,$B6E8   ; row 25  Y, selector
B019:   dw  $4F00,$B729   ; row 26  Y, selector
B01D:   dw  $4FFF,$B2BB   ; row 27  Y, selector
B021:   dw  $5437,$B613   ; row 28  Y, selector
B025:   dw  $57FF,$B2BB   ; row 29  Y, selector
B029:   dw  $58B8,$B76A   ; row 30  Y, selector
B02D:   dw  $5FFF,$B329   ; row 31  Y, selector

CHOICES_B031:
B031:   dw  $B041,$B04D,$B05B,$B069,$B075,$B041,$B04D,$B05B   ; targets $0180

ROUTE_B041:
B041:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B031[0], $B031[5]
B043:   db  $80,$20   ; move $80 for 32 ticks
B045:   db  $BF   ; jump (64 ticks)
B046:   db  $5F   ; enable terrain checks
B047:   db  $C0,$40   ; move $C0 for 64 ticks
B049:   db  $7F,$20   ; aim once at Joe, move 32 ticks
B04B:   db  $C0,$FF   ; move $C0 for 255 ticks

ROUTE_B04D:
B04D:   db  $F0,$10   ; X=$F0  add $10  terrain=0  choices=$B031[1], $B031[6]
B04F:   db  $80,$10   ; move $80 for 16 ticks
B051:   db  $DF,$40   ; hold and test fire for 64 ticks
B053:   db  $80,$20   ; move $80 for 32 ticks
B055:   db  $BF   ; jump (64 ticks)
B056:   db  $5F   ; enable terrain checks
B057:   db  $80,$20   ; move $80 for 32 ticks
B059:   db  $40,$FF   ; move $40 for 255 ticks

ROUTE_B05B:
B05B:   db  $F0,$20   ; X=$F0  add $20  terrain=0  choices=$B031[2], $B031[7]
B05D:   db  $80,$20   ; move $80 for 32 ticks
B05F:   db  $BF   ; jump (64 ticks)
B060:   db  $5F   ; enable terrain checks
B061:   db  $90,$30   ; move $90 for 48 ticks
B063:   db  $F0,$20   ; move $F0 for 32 ticks
B065:   db  $90,$10   ; move $90 for 16 ticks
B067:   db  $E0,$FF   ; move $E0 for 255 ticks

ROUTE_B069:
B069:   db  $F0,$D1   ; X=$F0  add $D1  terrain=1  choices=$B031[3]
B06B:   db  $80,$30   ; move $80 for 48 ticks
B06D:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B06F:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B071:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B073:   db  $40,$FF   ; move $40 for 255 ticks

ROUTE_B075:
B075:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B031[4]
B077:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B079:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B07B:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B07C:
B07C:   dw  $B08C,$B099,$B0A4,$B0B5,$B0C2,$B08C,$B099,$B0A4   ; targets $0280

ROUTE_B08C:
B08C:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B07C[0], $B07C[5]
B08E:   db  $80,$30   ; move $80 for 48 ticks
B090:   db  $DF,$30   ; hold and test fire for 48 ticks
B092:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B094:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B096:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B098:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B099:
B099:   db  $00,$00   ; X=$00  add $00  terrain=0  choices=$B07C[1], $B07C[6]
B09B:   db  $00,$28   ; move $00 for 40 ticks
B09D:   db  $BF   ; jump (64 ticks)
B09E:   db  $5F   ; enable terrain checks
B09F:   db  $7F,$70   ; aim once at Joe, move 112 ticks
B0A1:   db  $40,$20   ; move $40 for 32 ticks
B0A3:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B0A4:
B0A4:   db  $00,$10   ; X=$00  add $10  terrain=0  choices=$B07C[2], $B07C[7]
B0A6:   db  $00,$20   ; move $00 for 32 ticks
B0A8:   db  $DF,$40   ; hold and test fire for 64 ticks
B0AA:   db  $00,$08   ; move $00 for 8 ticks
B0AC:   db  $BF   ; jump (64 ticks)
B0AD:   db  $5F   ; enable terrain checks
B0AE:   db  $E0,$60   ; move $E0 for 96 ticks
B0B0:   db  $7F,$50   ; aim once at Joe, move 80 ticks
B0B2:   db  $C0,$50   ; move $C0 for 80 ticks
B0B4:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B0B5:
B0B5:   db  $F0,$11   ; X=$F0  add $11  terrain=1  choices=$B07C[3]
B0B7:   db  $80,$30   ; move $80 for 48 ticks
B0B9:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B0BB:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B0BD:   db  $9F   ; throw grenade (24 ticks)
B0BE:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B0C0:   db  $40,$FF   ; move $40 for 255 ticks

ROUTE_B0C2:
B0C2:   db  $00,$20   ; X=$00  add $20  terrain=0  choices=$B07C[4]
B0C4:   db  $00,$28   ; move $00 for 40 ticks
B0C6:   db  $BF   ; jump (64 ticks)
B0C7:   db  $5F   ; enable terrain checks
B0C8:   db  $00,$30   ; move $00 for 48 ticks
B0CA:   db  $B0,$30   ; move $B0 for 48 ticks
B0CC:   db  $C0,$50   ; move $C0 for 80 ticks
B0CE:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B0D0:   db  $40,$FF   ; move $40 for 255 ticks

CHOICES_B0D2:
B0D2:   dw  $B0E2,$B0ED,$B0FA,$B104,$B10D,$B0E2,$B0ED,$B0FA   ; targets $0438

ROUTE_B0E2:
B0E2:   db  $00,$1B   ; X=$00  add $1B  terrain=1  choices=$B0D2[0], $B0D2[5]
B0E4:   db  $00,$68   ; move $00 for 104 ticks
B0E6:   db  $C0,$60   ; move $C0 for 96 ticks
B0E8:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B0EA:   db  $C0,$FF   ; move $C0 for 255 ticks
B0EC:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B0ED:
B0ED:   db  $00,$1B   ; X=$00  add $1B  terrain=1  choices=$B0D2[1], $B0D2[6]
B0EF:   db  $00,$70   ; move $00 for 112 ticks
B0F1:   db  $C0,$60   ; move $C0 for 96 ticks
B0F3:   db  $80,$40   ; move $80 for 64 ticks
B0F5:   db  $E8,$80   ; move $E8 for 128 ticks
B0F7:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B0F9:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B0FA:
B0FA:   db  $F0,$1B   ; X=$F0  add $1B  terrain=1  choices=$B0D2[2], $B0D2[7]
B0FC:   db  $80,$18   ; move $80 for 24 ticks
B0FE:   db  $9F   ; throw grenade (24 ticks)
B0FF:   db  $9F   ; throw grenade (24 ticks)
B100:   db  $9F   ; throw grenade (24 ticks)
B101:   db  $9F   ; throw grenade (24 ticks)
B102:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B104:
B104:   db  $F0,$1B   ; X=$F0  add $1B  terrain=1  choices=$B0D2[3]
B106:   db  $80,$70   ; move $80 for 112 ticks
B108:   db  $C0,$60   ; move $C0 for 96 ticks
B10A:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B10C:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B10D:
B10D:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B0D2[4]
B10F:   db  $80,$60   ; move $80 for 96 ticks
B111:   db  $9F   ; throw grenade (24 ticks)
B112:   db  $DF,$20   ; hold and test fire for 32 ticks
B114:   db  $9F   ; throw grenade (24 ticks)
B115:   db  $00,$20   ; move $00 for 32 ticks
B117:   db  $9F   ; throw grenade (24 ticks)
B118:   db  $00,$FF   ; move $00 for 255 ticks

CHOICES_B11A:
B11A:   dw  $B12A,$B134,$B13E,$B145,$B14C,$B155,$B134,$B14C   ; targets $0C38

ROUTE_B12A:
B12A:   db  $00,$00   ; X=$00  add $00  terrain=0  choices=$B11A[0]
B12C:   db  $00,$28   ; move $00 for 40 ticks
B12E:   db  $9F   ; throw grenade (24 ticks)
B12F:   db  $00,$20   ; move $00 for 32 ticks
B131:   db  $9F   ; throw grenade (24 ticks)
B132:   db  $80,$FF   ; move $80 for 255 ticks

ROUTE_B134:
B134:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B11A[1], $B11A[6]
B136:   db  $80,$28   ; move $80 for 40 ticks
B138:   db  $9F   ; throw grenade (24 ticks)
B139:   db  $80,$20   ; move $80 for 32 ticks
B13B:   db  $9F   ; throw grenade (24 ticks)
B13C:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B13E:
B13E:   db  $00,$10   ; X=$00  add $10  terrain=0  choices=$B11A[2]
B140:   db  $00,$38   ; move $00 for 56 ticks
B142:   db  $9F   ; throw grenade (24 ticks)
B143:   db  $80,$FF   ; move $80 for 255 ticks

ROUTE_B145:
B145:   db  $F0,$10   ; X=$F0  add $10  terrain=0  choices=$B11A[3]
B147:   db  $80,$38   ; move $80 for 56 ticks
B149:   db  $9F   ; throw grenade (24 ticks)
B14A:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B14C:
B14C:   db  $F0,$1B   ; X=$F0  add $1B  terrain=1  choices=$B11A[4], $B11A[7]
B14E:   db  $80,$68   ; move $80 for 104 ticks
B150:   db  $C0,$60   ; move $C0 for 96 ticks
B152:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B154:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B155:
B155:   db  $00,$1B   ; X=$00  add $1B  terrain=1  choices=$B11A[5]
B157:   db  $00,$68   ; move $00 for 104 ticks
B159:   db  $C0,$60   ; move $C0 for 96 ticks
B15B:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B15D:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B15E:
B15E:   dw  $B16E,$B179,$B182,$B18D,$B198,$B1A3,$B179,$B198   ; targets $0DC0

ROUTE_B16E:
B16E:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B15E[0]
B170:   db  $80,$28   ; move $80 for 40 ticks
B172:   db  $9F   ; throw grenade (24 ticks)
B173:   db  $80,$40   ; move $80 for 64 ticks
B175:   db  $DF,$80   ; hold and test fire for 128 ticks
B177:   db  $C0,$FF   ; move $C0 for 255 ticks

ROUTE_B179:
B179:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B15E[1], $B15E[6]
B17B:   db  $80,$70   ; move $80 for 112 ticks
B17D:   db  $C0,$20   ; move $C0 for 32 ticks
B17F:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B181:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B182:
B182:   db  $F0,$11   ; X=$F0  add $11  terrain=1  choices=$B15E[2]
B184:   db  $80,$38   ; move $80 for 56 ticks
B186:   db  $9F   ; throw grenade (24 ticks)
B187:   db  $9F   ; throw grenade (24 ticks)
B188:   db  $9F   ; throw grenade (24 ticks)
B189:   db  $9F   ; throw grenade (24 ticks)
B18A:   db  $9F   ; throw grenade (24 ticks)
B18B:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B18D:
B18D:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B15E[3]
B18F:   db  $80,$80   ; move $80 for 128 ticks
B191:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B193:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B195:   db  $40,$30   ; move $40 for 48 ticks
B197:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B198:
B198:   db  $F0,$11   ; X=$F0  add $11  terrain=1  choices=$B15E[4], $B15E[7]
B19A:   db  $70,$28   ; move $70 for 40 ticks
B19C:   db  $9F   ; throw grenade (24 ticks)
B19D:   db  $9F   ; throw grenade (24 ticks)
B19E:   db  $9F   ; throw grenade (24 ticks)
B19F:   db  $9F   ; throw grenade (24 ticks)
B1A0:   db  $9F   ; throw grenade (24 ticks)
B1A1:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B1A3:
B1A3:   db  $F0,$11   ; X=$F0  add $11  terrain=1  choices=$B15E[5]
B1A5:   db  $68,$28   ; move $68 for 40 ticks
B1A7:   db  $9F   ; throw grenade (24 ticks)
B1A8:   db  $9F   ; throw grenade (24 ticks)
B1A9:   db  $9F   ; throw grenade (24 ticks)
B1AA:   db  $9F   ; throw grenade (24 ticks)
B1AB:   db  $9F   ; throw grenade (24 ticks)
B1AC:   db  $00,$FF   ; move $00 for 255 ticks

CHOICES_B1AE:
B1AE:   dw  $B1BE,$B1C9,$B1D4,$B1E1,$B1EC,$B1F7,$B1C9,$B1EC   ; targets $1438

ROUTE_B1BE:
B1BE:   db  $00,$1B   ; X=$00  add $1B  terrain=1  choices=$B1AE[0]
B1C0:   db  $00,$68   ; move $00 for 104 ticks
B1C2:   db  $C0,$60   ; move $C0 for 96 ticks
B1C4:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B1C6:   db  $C0,$FF   ; move $C0 for 255 ticks
B1C8:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B1C9:
B1C9:   db  $00,$1B   ; X=$00  add $1B  terrain=1  choices=$B1AE[1], $B1AE[6]
B1CB:   db  $00,$70   ; move $00 for 112 ticks
B1CD:   db  $C0,$60   ; move $C0 for 96 ticks
B1CF:   db  $80,$40   ; move $80 for 64 ticks
B1D1:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B1D3:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B1D4:
B1D4:   db  $F0,$1B   ; X=$F0  add $1B  terrain=1  choices=$B1AE[2]
B1D6:   db  $80,$70   ; move $80 for 112 ticks
B1D8:   db  $C0,$60   ; move $C0 for 96 ticks
B1DA:   db  $00,$40   ; move $00 for 64 ticks
B1DC:   db  $9F   ; throw grenade (24 ticks)
B1DD:   db  $9F   ; throw grenade (24 ticks)
B1DE:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B1E0:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B1E1:
B1E1:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B1AE[3]
B1E3:   db  $80,$30   ; move $80 for 48 ticks
B1E5:   db  $9F   ; throw grenade (24 ticks)
B1E6:   db  $9F   ; throw grenade (24 ticks)
B1E7:   db  $9F   ; throw grenade (24 ticks)
B1E8:   db  $9F   ; throw grenade (24 ticks)
B1E9:   db  $9F   ; throw grenade (24 ticks)
B1EA:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B1EC:
B1EC:   db  $00,$00   ; X=$00  add $00  terrain=0  choices=$B1AE[4], $B1AE[7]
B1EE:   db  $00,$30   ; move $00 for 48 ticks
B1F0:   db  $9F   ; throw grenade (24 ticks)
B1F1:   db  $9F   ; throw grenade (24 ticks)
B1F2:   db  $9F   ; throw grenade (24 ticks)
B1F3:   db  $9F   ; throw grenade (24 ticks)
B1F4:   db  $9F   ; throw grenade (24 ticks)
B1F5:   db  $80,$FF   ; move $80 for 255 ticks

ROUTE_B1F7:
B1F7:   db  $F0,$1B   ; X=$F0  add $1B  terrain=1  choices=$B1AE[5]
B1F9:   db  $80,$68   ; move $80 for 104 ticks
B1FB:   db  $C0,$60   ; move $C0 for 96 ticks
B1FD:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B1FF:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B200:
B200:   dw  $B210,$B221,$B232,$B240,$B247,$B255,$B263,$B26D   ; targets $07FF

ROUTE_B210:
B210:   db  $60,$E1   ; X=$60  add $E1  terrain=1  choices=$B200[0]
B212:   db  $1F   ; signal door
B213:   db  $DF,$10   ; hold and test fire for 16 ticks
B215:   db  $C0,$20   ; move $C0 for 32 ticks
B217:   db  $A0,$50   ; move $A0 for 80 ticks
B219:   db  $9F   ; throw grenade (24 ticks)
B21A:   db  $DF,$30   ; hold and test fire for 48 ticks
B21C:   db  $F0,$80   ; move $F0 for 128 ticks
B21E:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B220:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B221:
B221:   db  $90,$E1   ; X=$90  add $E1  terrain=1  choices=$B200[1]
B223:   db  $1F   ; signal door
B224:   db  $DF,$10   ; hold and test fire for 16 ticks
B226:   db  $C0,$20   ; move $C0 for 32 ticks
B228:   db  $E0,$50   ; move $E0 for 80 ticks
B22A:   db  $9F   ; throw grenade (24 ticks)
B22B:   db  $DF,$30   ; hold and test fire for 48 ticks
B22D:   db  $40,$18   ; move $40 for 24 ticks
B22F:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B231:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B232:
B232:   db  $78,$E1   ; X=$78  add $E1  terrain=1  choices=$B200[2]
B234:   db  $1F   ; signal door
B235:   db  $DF,$10   ; hold and test fire for 16 ticks
B237:   db  $C0,$20   ; move $C0 for 32 ticks
B239:   db  $A0,$28   ; move $A0 for 40 ticks
B23B:   db  $E0,$28   ; move $E0 for 40 ticks
B23D:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B23F:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B240:
B240:   db  $F0,$C1   ; X=$F0  add $C1  terrain=1  choices=$B200[3]
B242:   db  $80,$30   ; move $80 for 48 ticks
B244:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B246:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B247:
B247:   db  $60,$E1   ; X=$60  add $E1  terrain=1  choices=$B200[4]
B249:   db  $1F   ; signal door
B24A:   db  $DF,$10   ; hold and test fire for 16 ticks
B24C:   db  $C0,$20   ; move $C0 for 32 ticks
B24E:   db  $A0,$50   ; move $A0 for 80 ticks
B250:   db  $E0,$50   ; move $E0 for 80 ticks
B252:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B254:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B255:
B255:   db  $90,$E1   ; X=$90  add $E1  terrain=1  choices=$B200[5]
B257:   db  $1F   ; signal door
B258:   db  $DF,$10   ; hold and test fire for 16 ticks
B25A:   db  $C0,$20   ; move $C0 for 32 ticks
B25C:   db  $E0,$50   ; move $E0 for 80 ticks
B25E:   db  $A0,$50   ; move $A0 for 80 ticks
B260:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B262:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B263:
B263:   db  $78,$E1   ; X=$78  add $E1  terrain=1  choices=$B200[6]
B265:   db  $1F   ; signal door
B266:   db  $DF,$10   ; hold and test fire for 16 ticks
B268:   db  $C0,$20   ; move $C0 for 32 ticks
B26A:   db  $7F,$F0   ; aim once at Joe, move 240 ticks
B26C:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B26D:
B26D:   db  $00,$C1   ; X=$00  add $C1  terrain=1  choices=$B200[7]
B26F:   db  $00,$30   ; move $00 for 48 ticks
B271:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B273:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B274:
B274:   dw  $B284,$B28E,$B296,$B2A0,$B2AA,$B2B4,$B284,$B28E   ; targets $0FFF

ROUTE_B284:
B284:   db  $20,$60   ; X=$20  add $60  terrain=0  choices=$B274[0], $B274[6]
B286:   db  $00,$40   ; move $00 for 64 ticks
B288:   db  $9F   ; throw grenade (24 ticks)
B289:   db  $00,$60   ; move $00 for 96 ticks
B28B:   db  $9F   ; throw grenade (24 ticks)
B28C:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B28E:
B28E:   db  $20,$A0   ; X=$20  add $A0  terrain=0  choices=$B274[1], $B274[7]
B290:   db  $00,$60   ; move $00 for 96 ticks
B292:   db  $C0,$38   ; move $C0 for 56 ticks
B294:   db  $80,$FF   ; move $80 for 255 ticks

ROUTE_B296:
B296:   db  $20,$A0   ; X=$20  add $A0  terrain=0  choices=$B274[2]
B298:   db  $00,$30   ; move $00 for 48 ticks
B29A:   db  $D0,$84   ; move $D0 for 132 ticks
B29C:   db  $80,$40   ; move $80 for 64 ticks
B29E:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B2A0:
B2A0:   db  $E0,$A0   ; X=$E0  add $A0  terrain=0  choices=$B274[3]
B2A2:   db  $80,$40   ; move $80 for 64 ticks
B2A4:   db  $9F   ; throw grenade (24 ticks)
B2A5:   db  $80,$60   ; move $80 for 96 ticks
B2A7:   db  $9F   ; throw grenade (24 ticks)
B2A8:   db  $80,$FF   ; move $80 for 255 ticks

ROUTE_B2AA:
B2AA:   db  $E0,$60   ; X=$E0  add $60  terrain=0  choices=$B274[4]
B2AC:   db  $80,$40   ; move $80 for 64 ticks
B2AE:   db  $40,$50   ; move $40 for 80 ticks
B2B0:   db  $A8,$60   ; move $A8 for 96 ticks
B2B2:   db  $80,$FF   ; move $80 for 255 ticks

ROUTE_B2B4:
B2B4:   db  $20,$60   ; X=$20  add $60  terrain=0  choices=$B274[5]
B2B6:   db  $80,$40   ; move $80 for 64 ticks
B2B8:   db  $9F   ; throw grenade (24 ticks)
B2B9:   db  $A0,$FF   ; move $A0 for 255 ticks

CHOICES_B2BB:
B2BB:   dw  $B2CB,$B2DC,$B2ED,$B2F7,$B301,$B30B,$B315,$B31F   ; targets $17FF, $47FF, $4FFF, $57FF

ROUTE_B2CB:
B2CB:   db  $60,$E1   ; X=$60  add $E1  terrain=1  choices=$B2BB[0]
B2CD:   db  $1F   ; signal door
B2CE:   db  $DF,$10   ; hold and test fire for 16 ticks
B2D0:   db  $C0,$20   ; move $C0 for 32 ticks
B2D2:   db  $80,$30   ; move $80 for 48 ticks
B2D4:   db  $9F   ; throw grenade (24 ticks)
B2D5:   db  $9F   ; throw grenade (24 ticks)
B2D6:   db  $9F   ; throw grenade (24 ticks)
B2D7:   db  $E0,$40   ; move $E0 for 64 ticks
B2D9:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B2DB:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B2DC:
B2DC:   db  $90,$E1   ; X=$90  add $E1  terrain=1  choices=$B2BB[1]
B2DE:   db  $1F   ; signal door
B2DF:   db  $DF,$10   ; hold and test fire for 16 ticks
B2E1:   db  $C0,$20   ; move $C0 for 32 ticks
B2E3:   db  $00,$30   ; move $00 for 48 ticks
B2E5:   db  $9F   ; throw grenade (24 ticks)
B2E6:   db  $9F   ; throw grenade (24 ticks)
B2E7:   db  $9F   ; throw grenade (24 ticks)
B2E8:   db  $A0,$40   ; move $A0 for 64 ticks
B2EA:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B2EC:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B2ED:
B2ED:   db  $78,$E1   ; X=$78  add $E1  terrain=1  choices=$B2BB[2]
B2EF:   db  $1F   ; signal door
B2F0:   db  $DF,$10   ; hold and test fire for 16 ticks
B2F2:   db  $C0,$20   ; move $C0 for 32 ticks
B2F4:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B2F6:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B2F7:
B2F7:   db  $F0,$C1   ; X=$F0  add $C1  terrain=1  choices=$B2BB[3]
B2F9:   db  $80,$30   ; move $80 for 48 ticks
B2FB:   db  $9F   ; throw grenade (24 ticks)
B2FC:   db  $9F   ; throw grenade (24 ticks)
B2FD:   db  $9F   ; throw grenade (24 ticks)
B2FE:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B300:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B301:
B301:   db  $00,$C1   ; X=$00  add $C1  terrain=1  choices=$B2BB[4]
B303:   db  $00,$30   ; move $00 for 48 ticks
B305:   db  $9F   ; throw grenade (24 ticks)
B306:   db  $9F   ; throw grenade (24 ticks)
B307:   db  $9F   ; throw grenade (24 ticks)
B308:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B30A:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B30B:
B30B:   db  $60,$E1   ; X=$60  add $E1  terrain=1  choices=$B2BB[5]
B30D:   db  $1F   ; signal door
B30E:   db  $DF,$10   ; hold and test fire for 16 ticks
B310:   db  $C0,$20   ; move $C0 for 32 ticks
B312:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B314:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B315:
B315:   db  $78,$E1   ; X=$78  add $E1  terrain=1  choices=$B2BB[6]
B317:   db  $1F   ; signal door
B318:   db  $DF,$10   ; hold and test fire for 16 ticks
B31A:   db  $C0,$20   ; move $C0 for 32 ticks
B31C:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B31E:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B31F:
B31F:   db  $90,$E1   ; X=$90  add $E1  terrain=1  choices=$B2BB[7]
B321:   db  $1F   ; signal door
B322:   db  $DF,$10   ; hold and test fire for 16 ticks
B324:   db  $C0,$20   ; move $C0 for 32 ticks
B326:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B328:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B329:
B329:   dw  $B339,$B34A,$B35B,$B367,$B373,$B367,$B373,$B383   ; targets $1FFF, $5FFF

ROUTE_B339:
B339:   db  $70,$A1   ; X=$70  add $A1  terrain=1  choices=$B329[0]
B33B:   db  $1F   ; signal door
B33C:   db  $DF,$10   ; hold and test fire for 16 ticks
B33E:   db  $C0,$20   ; move $C0 for 32 ticks
B340:   db  $80,$30   ; move $80 for 48 ticks
B342:   db  $9F   ; throw grenade (24 ticks)
B343:   db  $9F   ; throw grenade (24 ticks)
B344:   db  $9F   ; throw grenade (24 ticks)
B345:   db  $C0,$40   ; move $C0 for 64 ticks
B347:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B349:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B34A:
B34A:   db  $80,$A1   ; X=$80  add $A1  terrain=1  choices=$B329[1]
B34C:   db  $1F   ; signal door
B34D:   db  $DF,$10   ; hold and test fire for 16 ticks
B34F:   db  $C0,$20   ; move $C0 for 32 ticks
B351:   db  $00,$30   ; move $00 for 48 ticks
B353:   db  $9F   ; throw grenade (24 ticks)
B354:   db  $9F   ; throw grenade (24 ticks)
B355:   db  $9F   ; throw grenade (24 ticks)
B356:   db  $C0,$40   ; move $C0 for 64 ticks
B358:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B35A:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B35B:
B35B:   db  $78,$A1   ; X=$78  add $A1  terrain=1  choices=$B329[2]
B35D:   db  $1F   ; signal door
B35E:   db  $DF,$10   ; hold and test fire for 16 ticks
B360:   db  $C0,$20   ; move $C0 for 32 ticks
B362:   db  $A0,$50   ; move $A0 for 80 ticks
B364:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B366:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B367:
B367:   db  $78,$A1   ; X=$78  add $A1  terrain=1  choices=$B329[3], $B329[5]
B369:   db  $1F   ; signal door
B36A:   db  $DF,$10   ; hold and test fire for 16 ticks
B36C:   db  $C0,$20   ; move $C0 for 32 ticks
B36E:   db  $E0,$50   ; move $E0 for 80 ticks
B370:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B372:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B373:
B373:   db  $78,$A1   ; X=$78  add $A1  terrain=1  choices=$B329[4], $B329[6]
B375:   db  $1F   ; signal door
B376:   db  $DF,$10   ; hold and test fire for 16 ticks
B378:   db  $C0,$20   ; move $C0 for 32 ticks
B37A:   db  $90,$60   ; move $90 for 96 ticks
B37C:   db  $F0,$80   ; move $F0 for 128 ticks
B37E:   db  $40,$40   ; move $40 for 64 ticks
B380:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B382:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B383:
B383:   db  $78,$A1   ; X=$78  add $A1  terrain=1  choices=$B329[7]
B385:   db  $1F   ; signal door
B386:   db  $DF,$10   ; hold and test fire for 16 ticks
B388:   db  $C0,$60   ; move $C0 for 96 ticks
B38A:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B38C:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B38D:
B38D:   dw  $B39D,$B3AB,$B3B9,$B3C4,$B3CE,$B3DA,$B3AB,$B3B9   ; targets $18B8

ROUTE_B39D:
B39D:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B38D[0]
B39F:   db  $80,$20   ; move $80 for 32 ticks
B3A1:   db  $9F   ; throw grenade (24 ticks)
B3A2:   db  $80,$20   ; move $80 for 32 ticks
B3A4:   db  $C0,$40   ; move $C0 for 64 ticks
B3A6:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B3A8:   db  $C0,$FF   ; move $C0 for 255 ticks
B3AA:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B3AB:
B3AB:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B38D[1], $B38D[6]
B3AD:   db  $80,$50   ; move $80 for 80 ticks
B3AF:   db  $C0,$40   ; move $C0 for 64 ticks
B3B1:   db  $9F   ; throw grenade (24 ticks)
B3B2:   db  $A0,$40   ; move $A0 for 64 ticks
B3B4:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B3B6:   db  $80,$FF   ; move $80 for 255 ticks
B3B8:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B3B9:
B3B9:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B38D[2], $B38D[7]
B3BB:   db  $00,$80   ; move $00 for 128 ticks
B3BD:   db  $C0,$40   ; move $C0 for 64 ticks
B3BF:   db  $9F   ; throw grenade (24 ticks)
B3C0:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B3C2:   db  $C0,$FF   ; move $C0 for 255 ticks

ROUTE_B3C4:
B3C4:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B38D[3]
B3C6:   db  $00,$80   ; move $00 for 128 ticks
B3C8:   db  $9F   ; throw grenade (24 ticks)
B3C9:   db  $C0,$40   ; move $C0 for 64 ticks
B3CB:   db  $7F,$90   ; aim once at Joe, move 144 ticks
B3CD:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B3CE:
B3CE:   db  $00,$41   ; X=$00  add $41  terrain=1  choices=$B38D[4]
B3D0:   db  $00,$28   ; move $00 for 40 ticks
B3D2:   db  $9F   ; throw grenade (24 ticks)
B3D3:   db  $00,$40   ; move $00 for 64 ticks
B3D5:   db  $00,$28   ; move $00 for 40 ticks
B3D7:   db  $9F   ; throw grenade (24 ticks)
B3D8:   db  $00,$40   ; move $00 for 64 ticks

ROUTE_B3DA:
B3DA:   db  $F0,$21   ; X=$F0  add $21  terrain=1  choices=$B38D[5]
B3DC:   db  $80,$40   ; move $80 for 64 ticks
B3DE:   db  $9F   ; throw grenade (24 ticks)
B3DF:   db  $50,$40   ; move $50 for 64 ticks
B3E1:   db  $DF,$28   ; hold and test fire for 40 ticks
B3E3:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B3E5:   db  $00,$40   ; move $00 for 64 ticks
B3E7:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B3E8:
B3E8:   dw  $B3F8,$B404,$B417,$B424,$B42D,$B439,$B404,$B417   ; targets $1938

ROUTE_B3F8:
B3F8:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B3E8[0]
B3FA:   db  $80,$60   ; move $80 for 96 ticks
B3FC:   db  $9F   ; throw grenade (24 ticks)
B3FD:   db  $C0,$40   ; move $C0 for 64 ticks
B3FF:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B401:   db  $C0,$FF   ; move $C0 for 255 ticks
B403:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B404:
B404:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B3E8[1], $B3E8[6]
B406:   db  $80,$30   ; move $80 for 48 ticks
B408:   db  $DF,$30   ; hold and test fire for 48 ticks
B40A:   db  $80,$40   ; move $80 for 64 ticks
B40C:   db  $9F   ; throw grenade (24 ticks)
B40D:   db  $C0,$40   ; move $C0 for 64 ticks
B40F:   db  $9F   ; throw grenade (24 ticks)
B410:   db  $A0,$40   ; move $A0 for 64 ticks
B412:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B414:   db  $80,$FF   ; move $80 for 255 ticks
B416:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B417:
B417:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B3E8[2], $B3E8[7]
B419:   db  $00,$30   ; move $00 for 48 ticks
B41B:   db  $9F   ; throw grenade (24 ticks)
B41C:   db  $00,$30   ; move $00 for 48 ticks
B41E:   db  $C0,$40   ; move $C0 for 64 ticks
B420:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B422:   db  $C0,$FF   ; move $C0 for 255 ticks

ROUTE_B424:
B424:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B3E8[3]
B426:   db  $00,$28   ; move $00 for 40 ticks
B428:   db  $9F   ; throw grenade (24 ticks)
B429:   db  $DF,$80   ; hold and test fire for 128 ticks
B42B:   db  $80,$60   ; move $80 for 96 ticks

ROUTE_B42D:
B42D:   db  $00,$41   ; X=$00  add $41  terrain=1  choices=$B3E8[4]
B42F:   db  $00,$28   ; move $00 for 40 ticks
B431:   db  $9F   ; throw grenade (24 ticks)
B432:   db  $00,$40   ; move $00 for 64 ticks
B434:   db  $00,$28   ; move $00 for 40 ticks
B436:   db  $9F   ; throw grenade (24 ticks)
B437:   db  $00,$40   ; move $00 for 64 ticks

ROUTE_B439:
B439:   db  $F0,$21   ; X=$F0  add $21  terrain=1  choices=$B3E8[5]
B43B:   db  $80,$40   ; move $80 for 64 ticks
B43D:   db  $9F   ; throw grenade (24 ticks)
B43E:   db  $50,$40   ; move $50 for 64 ticks
B440:   db  $DF,$28   ; hold and test fire for 40 ticks
B442:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B444:   db  $00,$40   ; move $00 for 64 ticks
B446:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B447:
B447:   dw  $B457,$B465,$B476,$B480,$B48C,$B498,$B465,$B476   ; targets $19F8

ROUTE_B457:
B457:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B447[0]
B459:   db  $80,$40   ; move $80 for 64 ticks
B45B:   db  $9F   ; throw grenade (24 ticks)
B45C:   db  $80,$50   ; move $80 for 80 ticks
B45E:   db  $C0,$40   ; move $C0 for 64 ticks
B460:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B462:   db  $C0,$FF   ; move $C0 for 255 ticks
B464:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B465:
B465:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B447[1], $B447[6]
B467:   db  $80,$70   ; move $80 for 112 ticks
B469:   db  $9F   ; throw grenade (24 ticks)
B46A:   db  $80,$30   ; move $80 for 48 ticks
B46C:   db  $C0,$40   ; move $C0 for 64 ticks
B46E:   db  $9F   ; throw grenade (24 ticks)
B46F:   db  $A0,$40   ; move $A0 for 64 ticks
B471:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B473:   db  $80,$FF   ; move $80 for 255 ticks
B475:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B476:
B476:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B447[2], $B447[7]
B478:   db  $00,$40   ; move $00 for 64 ticks
B47A:   db  $C0,$40   ; move $C0 for 64 ticks
B47C:   db  $7F,$60   ; aim once at Joe, move 96 ticks
B47E:   db  $C0,$FF   ; move $C0 for 255 ticks

ROUTE_B480:
B480:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B447[3]
B482:   db  $00,$32   ; move $00 for 50 ticks
B484:   db  $9F   ; throw grenade (24 ticks)
B485:   db  $C0,$40   ; move $C0 for 64 ticks
B487:   db  $40,$40   ; move $40 for 64 ticks
B489:   db  $9F   ; throw grenade (24 ticks)
B48A:   db  $00,$80   ; move $00 for 128 ticks

ROUTE_B48C:
B48C:   db  $00,$41   ; X=$00  add $41  terrain=1  choices=$B447[4]
B48E:   db  $00,$28   ; move $00 for 40 ticks
B490:   db  $9F   ; throw grenade (24 ticks)
B491:   db  $00,$40   ; move $00 for 64 ticks
B493:   db  $00,$28   ; move $00 for 40 ticks
B495:   db  $9F   ; throw grenade (24 ticks)
B496:   db  $00,$40   ; move $00 for 64 ticks

ROUTE_B498:
B498:   db  $F0,$21   ; X=$F0  add $21  terrain=1  choices=$B447[5]
B49A:   db  $80,$28   ; move $80 for 40 ticks
B49C:   db  $9F   ; throw grenade (24 ticks)
B49D:   db  $50,$40   ; move $50 for 64 ticks
B49F:   db  $DF,$28   ; hold and test fire for 40 ticks
B4A1:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B4A3:   db  $00,$40   ; move $00 for 64 ticks
B4A5:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B4A6:
B4A6:   dw  $B4B6,$B4C5,$B4D2,$B4E0,$B4EC,$B4B6,$B4C5,$B4D2   ; targets $4100

ROUTE_B4B6:
B4B6:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B4A6[0], $B4A6[5]
B4B8:   db  $80,$10   ; move $80 for 16 ticks
B4BA:   db  $9F   ; throw grenade (24 ticks)
B4BB:   db  $80,$10   ; move $80 for 16 ticks
B4BD:   db  $BF   ; jump (64 ticks)
B4BE:   db  $5F   ; enable terrain checks
B4BF:   db  $C0,$40   ; move $C0 for 64 ticks
B4C1:   db  $7F,$20   ; aim once at Joe, move 32 ticks
B4C3:   db  $C0,$FF   ; move $C0 for 255 ticks

ROUTE_B4C5:
B4C5:   db  $F0,$10   ; X=$F0  add $10  terrain=0  choices=$B4A6[1], $B4A6[6]
B4C7:   db  $80,$20   ; move $80 for 32 ticks
B4C9:   db  $BF   ; jump (64 ticks)
B4CA:   db  $5F   ; enable terrain checks
B4CB:   db  $80,$20   ; move $80 for 32 ticks
B4CD:   db  $9F   ; throw grenade (24 ticks)
B4CE:   db  $DF,$20   ; hold and test fire for 32 ticks
B4D0:   db  $40,$FF   ; move $40 for 255 ticks

ROUTE_B4D2:
B4D2:   db  $F0,$20   ; X=$F0  add $20  terrain=0  choices=$B4A6[2], $B4A6[7]
B4D4:   db  $80,$20   ; move $80 for 32 ticks
B4D6:   db  $BF   ; jump (64 ticks)
B4D7:   db  $5F   ; enable terrain checks
B4D8:   db  $90,$30   ; move $90 for 48 ticks
B4DA:   db  $F0,$20   ; move $F0 for 32 ticks
B4DC:   db  $90,$10   ; move $90 for 16 ticks
B4DE:   db  $E0,$FF   ; move $E0 for 255 ticks

ROUTE_B4E0:
B4E0:   db  $F0,$D1   ; X=$F0  add $D1  terrain=1  choices=$B4A6[3]
B4E2:   db  $80,$30   ; move $80 for 48 ticks
B4E4:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B4E6:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B4E8:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B4EA:   db  $40,$FF   ; move $40 for 255 ticks

ROUTE_B4EC:
B4EC:   db  $F0,$41   ; X=$F0  add $41  terrain=1  choices=$B4A6[4]
B4EE:   db  $80,$30   ; move $80 for 48 ticks
B4F0:   db  $B0,$30   ; move $B0 for 48 ticks
B4F2:   db  $C0,$50   ; move $C0 for 80 ticks
B4F4:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B4F6:   db  $40,$FF   ; move $40 for 255 ticks

CHOICES_B4F8:
B4F8:   dw  $B508,$B51A,$B52B,$B53E,$B54A,$B508,$B51A,$B52B   ; targets $4180

ROUTE_B508:
B508:   db  $F0,$40   ; X=$F0  add $40  terrain=0  choices=$B4F8[0], $B4F8[5]
B50A:   db  $80,$10   ; move $80 for 16 ticks
B50C:   db  $9F   ; throw grenade (24 ticks)
B50D:   db  $DF,$30   ; hold and test fire for 48 ticks
B50F:   db  $80,$10   ; move $80 for 16 ticks
B511:   db  $BF   ; jump (64 ticks)
B512:   db  $5F   ; enable terrain checks
B513:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B515:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B517:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B519:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B51A:
B51A:   db  $00,$00   ; X=$00  add $00  terrain=0  choices=$B4F8[1], $B4F8[6]
B51C:   db  $00,$60   ; move $00 for 96 ticks
B51E:   db  $BF   ; jump (64 ticks)
B51F:   db  $5F   ; enable terrain checks
B520:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B522:   db  $9F   ; throw grenade (24 ticks)
B523:   db  $DF,$20   ; hold and test fire for 32 ticks
B525:   db  $C0,$30   ; move $C0 for 48 ticks
B527:   db  $60,$40   ; move $60 for 64 ticks
B529:   db  $20,$FF   ; move $20 for 255 ticks

ROUTE_B52B:
B52B:   db  $00,$10   ; X=$00  add $10  terrain=0  choices=$B4F8[2], $B4F8[7]
B52D:   db  $00,$30   ; move $00 for 48 ticks
B52F:   db  $9F   ; throw grenade (24 ticks)
B530:   db  $DF,$20   ; hold and test fire for 32 ticks
B532:   db  $00,$30   ; move $00 for 48 ticks
B534:   db  $BF   ; jump (64 ticks)
B535:   db  $5F   ; enable terrain checks
B536:   db  $40,$20   ; move $40 for 32 ticks
B538:   db  $7F,$50   ; aim once at Joe, move 80 ticks
B53A:   db  $C0,$50   ; move $C0 for 80 ticks
B53C:   db  $D0,$FF   ; move $D0 for 255 ticks

ROUTE_B53E:
B53E:   db  $F0,$11   ; X=$F0  add $11  terrain=1  choices=$B4F8[3]
B540:   db  $80,$30   ; move $80 for 48 ticks
B542:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B544:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B546:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B548:   db  $40,$FF   ; move $40 for 255 ticks

ROUTE_B54A:
B54A:   db  $00,$20   ; X=$00  add $20  terrain=0  choices=$B4F8[4]
B54C:   db  $00,$60   ; move $00 for 96 ticks
B54E:   db  $BF   ; jump (64 ticks)
B54F:   db  $5F   ; enable terrain checks
B550:   db  $00,$30   ; move $00 for 48 ticks
B552:   db  $B0,$30   ; move $B0 for 48 ticks
B554:   db  $9F   ; throw grenade (24 ticks)
B555:   db  $DF,$20   ; hold and test fire for 32 ticks
B557:   db  $C0,$50   ; move $C0 for 80 ticks
B559:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B55B:   db  $40,$FF   ; move $40 for 255 ticks

CHOICES_B55D:
B55D:   dw  $B56D,$B57E,$B58B,$B598,$B5A4,$B56D,$B57E,$B58B   ; targets $4280

ROUTE_B56D:
B56D:   db  $F0,$20   ; X=$F0  add $20  terrain=0  choices=$B55D[0], $B55D[5]
B56F:   db  $80,$10   ; move $80 for 16 ticks
B571:   db  $9F   ; throw grenade (24 ticks)
B572:   db  $DF,$20   ; hold and test fire for 32 ticks
B574:   db  $80,$10   ; move $80 for 16 ticks
B576:   db  $BF   ; jump (64 ticks)
B577:   db  $5F   ; enable terrain checks
B578:   db  $D0,$60   ; move $D0 for 96 ticks
B57A:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B57C:   db  $C0,$FF   ; move $C0 for 255 ticks

ROUTE_B57E:
B57E:   db  $F0,$10   ; X=$F0  add $10  terrain=0  choices=$B55D[1], $B55D[6]
B580:   db  $80,$20   ; move $80 for 32 ticks
B582:   db  $DF,$90   ; hold and test fire for 144 ticks
B584:   db  $BF   ; jump (64 ticks)
B585:   db  $5F   ; enable terrain checks
B586:   db  $80,$70   ; move $80 for 112 ticks
B588:   db  $9F   ; throw grenade (24 ticks)
B589:   db  $40,$FF   ; move $40 for 255 ticks

ROUTE_B58B:
B58B:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B55D[2], $B55D[7]
B58D:   db  $80,$20   ; move $80 for 32 ticks
B58F:   db  $BF   ; jump (64 ticks)
B590:   db  $5F   ; enable terrain checks
B591:   db  $E0,$20   ; move $E0 for 32 ticks
B593:   db  $C0,$40   ; move $C0 for 64 ticks
B595:   db  $7F,$40   ; aim once at Joe, move 64 ticks
B597:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B598:
B598:   db  $F0,$D1   ; X=$F0  add $D1  terrain=1  choices=$B55D[3]
B59A:   db  $80,$30   ; move $80 for 48 ticks
B59C:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B59E:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B5A0:   db  $7F,$30   ; aim once at Joe, move 48 ticks
B5A2:   db  $40,$FF   ; move $40 for 255 ticks

ROUTE_B5A4:
B5A4:   db  $F0,$41   ; X=$F0  add $41  terrain=1  choices=$B55D[4]
B5A6:   db  $80,$10   ; move $80 for 16 ticks
B5A8:   db  $9F   ; throw grenade (24 ticks)
B5A9:   db  $DF,$20   ; hold and test fire for 32 ticks
B5AB:   db  $9F   ; throw grenade (24 ticks)
B5AC:   db  $DF,$20   ; hold and test fire for 32 ticks
B5AE:   db  $9F   ; throw grenade (24 ticks)
B5AF:   db  $DF,$20   ; hold and test fire for 32 ticks
B5B1:   db  $9F   ; throw grenade (24 ticks)
B5B2:   db  $DF,$20   ; hold and test fire for 32 ticks
B5B4:   db  $00,$FF   ; move $00 for 255 ticks

CHOICES_B5B6:
B5B6:   dw  $B5C6,$B5D4,$B5E2,$B5F7,$B602,$B5C6,$B5D4,$B5E2   ; targets $4360

ROUTE_B5C6:
B5C6:   db  $00,$00   ; X=$00  add $00  terrain=0  choices=$B5B6[0], $B5B6[5]
B5C8:   db  $00,$10   ; move $00 for 16 ticks
B5CA:   db  $DF,$60   ; hold and test fire for 96 ticks
B5CC:   db  $00,$18   ; move $00 for 24 ticks
B5CE:   db  $BF   ; jump (64 ticks)
B5CF:   db  $5F   ; enable terrain checks
B5D0:   db  $7F,$20   ; aim once at Joe, move 32 ticks
B5D2:   db  $C0,$FF   ; move $C0 for 255 ticks

ROUTE_B5D4:
B5D4:   db  $F0,$20   ; X=$F0  add $20  terrain=0  choices=$B5B6[1], $B5B6[6]
B5D6:   db  $80,$20   ; move $80 for 32 ticks
B5D8:   db  $9F   ; throw grenade (24 ticks)
B5D9:   db  $80,$40   ; move $80 for 64 ticks
B5DB:   db  $BF   ; jump (64 ticks)
B5DC:   db  $5F   ; enable terrain checks
B5DD:   db  $80,$10   ; move $80 for 16 ticks
B5DF:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B5E1:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B5E2:
B5E2:   db  $F0,$30   ; X=$F0  add $30  terrain=0  choices=$B5B6[2], $B5B6[7]
B5E4:   db  $80,$30   ; move $80 for 48 ticks
B5E6:   db  $9F   ; throw grenade (24 ticks)
B5E7:   db  $80,$30   ; move $80 for 48 ticks
B5E9:   db  $BF   ; jump (64 ticks)
B5EA:   db  $5F   ; enable terrain checks
B5EB:   db  $78,$40   ; move $78 for 64 ticks
B5ED:   db  $9F   ; throw grenade (24 ticks)
B5EE:   db  $DF,$10   ; hold and test fire for 16 ticks
B5F0:   db  $9F   ; throw grenade (24 ticks)
B5F1:   db  $DF,$30   ; hold and test fire for 48 ticks
B5F3:   db  $9F   ; throw grenade (24 ticks)
B5F4:   db  $DF,$70   ; hold and test fire for 112 ticks
B5F6:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B5F7:
B5F7:   db  $F0,$40   ; X=$F0  add $40  terrain=0  choices=$B5B6[3]
B5F9:   db  $80,$30   ; move $80 for 48 ticks
B5FB:   db  $DF,$60   ; hold and test fire for 96 ticks
B5FD:   db  $80,$20   ; move $80 for 32 ticks
B5FF:   db  $9F   ; throw grenade (24 ticks)
B600:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B602:
B602:   db  $00,$21   ; X=$00  add $21  terrain=1  choices=$B5B6[4]
B604:   db  $00,$20   ; move $00 for 32 ticks
B606:   db  $DF,$20   ; hold and test fire for 32 ticks
B608:   db  $9F   ; throw grenade (24 ticks)
B609:   db  $DF,$20   ; hold and test fire for 32 ticks
B60B:   db  $9F   ; throw grenade (24 ticks)
B60C:   db  $DF,$20   ; hold and test fire for 32 ticks
B60E:   db  $9F   ; throw grenade (24 ticks)
B60F:   db  $DF,$20   ; hold and test fire for 32 ticks
B611:   db  $80,$FF   ; move $80 for 255 ticks

CHOICES_B613:
B613:   dw  $B623,$B62E,$B63E,$B649,$B654,$B623,$B62E,$B63E   ; targets $4437, $4C37, $5437

ROUTE_B623:
B623:   db  $00,$1B   ; X=$00  add $1B  terrain=1  choices=$B613[0], $B613[5]
B625:   db  $00,$68   ; move $00 for 104 ticks
B627:   db  $C0,$60   ; move $C0 for 96 ticks
B629:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B62B:   db  $C0,$FF   ; move $C0 for 255 ticks
B62D:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B62E:
B62E:   db  $00,$1B   ; X=$00  add $1B  terrain=1  choices=$B613[1], $B613[6]
B630:   db  $00,$30   ; move $00 for 48 ticks
B632:   db  $9F   ; throw grenade (24 ticks)
B633:   db  $00,$40   ; move $00 for 64 ticks
B635:   db  $C0,$60   ; move $C0 for 96 ticks
B637:   db  $80,$40   ; move $80 for 64 ticks
B639:   db  $E8,$80   ; move $E8 for 128 ticks
B63B:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B63D:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B63E:
B63E:   db  $F0,$1B   ; X=$F0  add $1B  terrain=1  choices=$B613[2], $B613[7]
B640:   db  $80,$68   ; move $80 for 104 ticks
B642:   db  $C0,$60   ; move $C0 for 96 ticks
B644:   db  $E8,$40   ; move $E8 for 64 ticks
B646:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B648:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B649:
B649:   db  $F0,$1B   ; X=$F0  add $1B  terrain=1  choices=$B613[3]
B64B:   db  $80,$30   ; move $80 for 48 ticks
B64D:   db  $80,$40   ; move $80 for 64 ticks
B64F:   db  $C0,$60   ; move $C0 for 96 ticks
B651:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B653:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B654:
B654:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B613[4]
B656:   db  $80,$60   ; move $80 for 96 ticks
B658:   db  $9F   ; throw grenade (24 ticks)
B659:   db  $DF,$20   ; hold and test fire for 32 ticks
B65B:   db  $9F   ; throw grenade (24 ticks)
B65C:   db  $00,$20   ; move $00 for 32 ticks
B65E:   db  $9F   ; throw grenade (24 ticks)
B65F:   db  $00,$FF   ; move $00 for 255 ticks

CHOICES_B661:
B661:   dw  $B671,$B6B1,$B6A7,$B68F,$B693,$B69E,$B685,$B67C   ; targets $4AA0, $4AE0, $4B20, $4B60

ROUTE_B671:
B671:   db  $00,$00   ; X=$00  add $00  terrain=0  choices=$B661[0]
B673:   db  $00,$40   ; move $00 for 64 ticks
B675:   db  $7F,$40   ; aim once at Joe, move 64 ticks
B677:   db  $C0,$80   ; move $C0 for 128 ticks
B679:   db  $40,$80   ; move $40 for 128 ticks
B67B:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B67C:
B67C:   db  $00,$00   ; X=$00  add $00  terrain=0  choices=$B661[7]
B67E:   db  $00,$40   ; move $00 for 64 ticks
B680:   db  $9F   ; throw grenade (24 ticks)
B681:   db  $DF,$20   ; hold and test fire for 32 ticks
B683:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B685:
B685:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B661[6]
B687:   db  $80,$68   ; move $80 for 104 ticks
B689:   db  $7F,$20   ; aim once at Joe, move 32 ticks
B68B:   db  $9F   ; throw grenade (24 ticks)
B68C:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B68E:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B68F:
B68F:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B661[3]
B691:   db  $80,$FF   ; move $80 for 255 ticks

ROUTE_B693:
B693:   db  $00,$40   ; X=$00  add $40  terrain=0  choices=$B661[4]
B695:   db  $00,$40   ; move $00 for 64 ticks
B697:   db  $7F,$40   ; aim once at Joe, move 64 ticks
B699:   db  $C0,$80   ; move $C0 for 128 ticks
B69B:   db  $40,$80   ; move $40 for 128 ticks
B69D:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B69E:
B69E:   db  $00,$40   ; X=$00  add $40  terrain=0  choices=$B661[5]
B6A0:   db  $00,$40   ; move $00 for 64 ticks
B6A2:   db  $9F   ; throw grenade (24 ticks)
B6A3:   db  $DF,$20   ; hold and test fire for 32 ticks
B6A5:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B6A7:
B6A7:   db  $F0,$40   ; X=$F0  add $40  terrain=0  choices=$B661[2]
B6A9:   db  $80,$68   ; move $80 for 104 ticks
B6AB:   db  $7F,$20   ; aim once at Joe, move 32 ticks
B6AD:   db  $9F   ; throw grenade (24 ticks)
B6AE:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B6B0:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B6B1:
B6B1:   db  $F0,$40   ; X=$F0  add $40  terrain=0  choices=$B661[1]
B6B3:   db  $80,$FF   ; move $80 for 255 ticks

CHOICES_B6B5:
B6B5:   dw  $B6C5,$B6D1,$B6DA,$B6E4,$B6D1,$B6DA,$B6C5,$B6E4   ; targets $4BA0

ROUTE_B6C5:
B6C5:   db  $00,$00   ; X=$00  add $00  terrain=0  choices=$B6B5[0], $B6B5[6]
B6C7:   db  $00,$40   ; move $00 for 64 ticks
B6C9:   db  $5F   ; enable terrain checks
B6CA:   db  $7F,$40   ; aim once at Joe, move 64 ticks
B6CC:   db  $C0,$80   ; move $C0 for 128 ticks
B6CE:   db  $40,$80   ; move $40 for 128 ticks
B6D0:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B6D1:
B6D1:   db  $00,$00   ; X=$00  add $00  terrain=0  choices=$B6B5[1], $B6B5[4]
B6D3:   db  $00,$40   ; move $00 for 64 ticks
B6D5:   db  $9F   ; throw grenade (24 ticks)
B6D6:   db  $DF,$20   ; hold and test fire for 32 ticks
B6D8:   db  $00,$FF   ; move $00 for 255 ticks

ROUTE_B6DA:
B6DA:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B6B5[2], $B6B5[5]
B6DC:   db  $80,$68   ; move $80 for 104 ticks
B6DE:   db  $7F,$20   ; aim once at Joe, move 32 ticks
B6E0:   db  $9F   ; throw grenade (24 ticks)
B6E1:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B6E3:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B6E4:
B6E4:   db  $F0,$00   ; X=$F0  add $00  terrain=0  choices=$B6B5[3], $B6B5[7]
B6E6:   db  $80,$FF   ; move $80 for 255 ticks

CHOICES_B6E8:
B6E8:   dw  $B6F8,$B701,$B70C,$B716,$B720,$B70C,$B6F8,$B716   ; targets $4D80

ROUTE_B6F8:
B6F8:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B6E8[0], $B6E8[6]
B6FA:   db  $80,$40   ; move $80 for 64 ticks
B6FC:   db  $7F,$40   ; aim once at Joe, move 64 ticks
B6FE:   db  $C0,$80   ; move $C0 for 128 ticks
B700:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B701:
B701:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B6E8[1]
B703:   db  $80,$30   ; move $80 for 48 ticks
B705:   db  $9F   ; throw grenade (24 ticks)
B706:   db  $C0,$60   ; move $C0 for 96 ticks
B708:   db  $9F   ; throw grenade (24 ticks)
B709:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B70B:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B70C:
B70C:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B6E8[2], $B6E8[5]
B70E:   db  $80,$20   ; move $80 for 32 ticks
B710:   db  $C0,$40   ; move $C0 for 64 ticks
B712:   db  $9F   ; throw grenade (24 ticks)
B713:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B715:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B716:
B716:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B6E8[3], $B6E8[7]
B718:   db  $80,$50   ; move $80 for 80 ticks
B71A:   db  $C0,$40   ; move $C0 for 64 ticks
B71C:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B71E:   db  $C0,$40   ; move $C0 for 64 ticks

ROUTE_B720:
B720:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B6E8[4]
B722:   db  $00,$80   ; move $00 for 128 ticks
B724:   db  $C0,$70   ; move $C0 for 112 ticks
B726:   db  $98,$80   ; move $98 for 128 ticks
B728:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B729:
B729:   dw  $B739,$B742,$B74D,$B757,$B761,$B74D,$B739,$B757   ; targets $4F00

ROUTE_B739:
B739:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B729[0], $B729[6]
B73B:   db  $00,$08   ; move $00 for 8 ticks
B73D:   db  $7F,$40   ; aim once at Joe, move 64 ticks
B73F:   db  $C0,$80   ; move $C0 for 128 ticks
B741:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B742:
B742:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B729[1]
B744:   db  $00,$18   ; move $00 for 24 ticks
B746:   db  $9F   ; throw grenade (24 ticks)
B747:   db  $C0,$60   ; move $C0 for 96 ticks
B749:   db  $9F   ; throw grenade (24 ticks)
B74A:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B74C:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B74D:
B74D:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B729[2], $B729[5]
B74F:   db  $00,$28   ; move $00 for 40 ticks
B751:   db  $C0,$40   ; move $C0 for 64 ticks
B753:   db  $9F   ; throw grenade (24 ticks)
B754:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B756:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B757:
B757:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B729[3], $B729[7]
B759:   db  $00,$38   ; move $00 for 56 ticks
B75B:   db  $C0,$40   ; move $C0 for 64 ticks
B75D:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B75F:   db  $C0,$40   ; move $C0 for 64 ticks

ROUTE_B761:
B761:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B729[4]
B763:   db  $00,$28   ; move $00 for 40 ticks
B765:   db  $C0,$70   ; move $C0 for 112 ticks
B767:   db  $98,$80   ; move $98 for 128 ticks
B769:   db  $FF   ; repeat current course in 255-tick legs

CHOICES_B76A:
B76A:   dw  $B77A,$B780,$B786,$B78F,$B798,$B7A5,$B7B8,$B780   ; targets $58B8

ROUTE_B77A:
B77A:   db  $00,$01   ; X=$00  add $01  terrain=1  choices=$B76A[0]
B77C:   db  $00,$3F   ; move $00 for 63 ticks
B77E:   db  $9F   ; throw grenade (24 ticks)
B77F:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B780:
B780:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B76A[1], $B76A[7]
B782:   db  $80,$3F   ; move $80 for 63 ticks
B784:   db  $9F   ; throw grenade (24 ticks)
B785:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B786:
B786:   db  $00,$41   ; X=$00  add $41  terrain=1  choices=$B76A[2]
B788:   db  $00,$40   ; move $00 for 64 ticks
B78A:   db  $DF,$30   ; hold and test fire for 48 ticks
B78C:   db  $00,$FF   ; move $00 for 255 ticks
B78E:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B78F:
B78F:   db  $F0,$41   ; X=$F0  add $41  terrain=1  choices=$B76A[3]
B791:   db  $80,$40   ; move $80 for 64 ticks
B793:   db  $DF,$30   ; hold and test fire for 48 ticks
B795:   db  $80,$FF   ; move $80 for 255 ticks
B797:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B798:
B798:   db  $F0,$01   ; X=$F0  add $01  terrain=1  choices=$B76A[4]
B79A:   db  $80,$60   ; move $80 for 96 ticks
B79C:   db  $C0,$38   ; move $C0 for 56 ticks
B79E:   db  $F0,$40   ; move $F0 for 64 ticks
B7A0:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B7A2:   db  $C0,$FF   ; move $C0 for 255 ticks
B7A4:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B7A5:
B7A5:   db  $F0,$41   ; X=$F0  add $41  terrain=1  choices=$B76A[5]
B7A7:   db  $80,$40   ; move $80 for 64 ticks
B7A9:   db  $C0,$38   ; move $C0 for 56 ticks
B7AB:   db  $80,$30   ; move $80 for 48 ticks
B7AD:   db  $C0,$40   ; move $C0 for 64 ticks
B7AF:   db  $80,$50   ; move $80 for 80 ticks
B7B1:   db  $C0,$30   ; move $C0 for 48 ticks
B7B3:   db  $7F,$80   ; aim once at Joe, move 128 ticks
B7B5:   db  $C0,$FF   ; move $C0 for 255 ticks
B7B7:   db  $FF   ; repeat current course in 255-tick legs

ROUTE_B7B8:
B7B8:   db  $00,$41   ; X=$00  add $41  terrain=1  choices=$B76A[6]
B7BA:   db  $00,$40   ; move $00 for 64 ticks
B7BC:   db  $C0,$38   ; move $C0 for 56 ticks
B7BE:   db  $00,$30   ; move $00 for 48 ticks
B7C0:   db  $C0,$30   ; move $C0 for 48 ticks
B7C2:   db  $9F   ; throw grenade (24 ticks)
B7C3:   db  $40,$30   ; move $40 for 48 ticks
B7C5:   db  $9F   ; throw grenade (24 ticks)
B7C6:   db  $80,$FF   ; move $80 for 255 ticks

GROUP_PTRS:
; $9776 checks frame & $1F and needs fewer than two counted men. $9786 indexes via $E0BA.
; All seven pointers select $B7D6. The low nibble at settings offset +9 is zero throughout both settings banks.
; Selector 7 occurs at $A091 but has no eighth pointer here. No active call with this index confirmed.
B7C8:   dw  $B7D6,$B7D6,$B7D6,$B7D6,$B7D6,$B7D6,$B7D6   ; identical addresses

FORMATION_B7D6:
B7D6:   db  $05   ; member count
B7D7:   db  $50,$F0,$37,$B8,$01   ; X, Y, script $B837, type
B7DC:   db  $68,$F0,$3E,$B8,$01   ; X, Y, script $B83E, type
B7E1:   db  $80,$F0,$45,$B8,$01   ; X, Y, script $B845, type
B7E6:   db  $98,$F0,$3E,$B8,$01   ; X, Y, script $B83E, type
B7EB:   db  $B0,$F0,$37,$B8,$01   ; X, Y, script $B837, type

FORMATION_B7F0:
B7F0:   db  $05   ; member count (second block inferred from identical structure, no direct directory entry)
B7F1:   db  $10,$C0,$0A,$B8,$01   ; X, Y, script $B80A, type
B7F6:   db  $10,$C0,$13,$B8,$01   ; X, Y, script $B813, type
B7FB:   db  $10,$C0,$1C,$B8,$01   ; X, Y, script $B81C, type
B800:   db  $10,$C0,$25,$B8,$01   ; X, Y, script $B825, type
B805:   db  $10,$C0,$2E,$B8,$01   ; X, Y, script $B82E, type

GROUP_SCRIPT_B80A:
B80A:   db  $DF,$01   ; hold and test fire for 1 ticks
B80C:   db  $00,$C0   ; move $00 for 192 ticks
B80E:   db  $DF,$30   ; hold and test fire for 48 ticks
B810:   db  $7F,$10   ; aim once at Joe, move 16 ticks
B812:   db  $FF   ; repeat current course in 255-tick legs

GROUP_SCRIPT_B813:
B813:   db  $DF,$21   ; hold and test fire for 33 ticks
B815:   db  $00,$A0   ; move $00 for 160 ticks
B817:   db  $DF,$30   ; hold and test fire for 48 ticks
B819:   db  $7F,$10   ; aim once at Joe, move 16 ticks
B81B:   db  $FF   ; repeat current course in 255-tick legs

GROUP_SCRIPT_B81C:
B81C:   db  $DF,$41   ; hold and test fire for 65 ticks
B81E:   db  $00,$80   ; move $00 for 128 ticks
B820:   db  $DF,$30   ; hold and test fire for 48 ticks
B822:   db  $7F,$10   ; aim once at Joe, move 16 ticks
B824:   db  $FF   ; repeat current course in 255-tick legs

GROUP_SCRIPT_B825:
B825:   db  $DF,$61   ; hold and test fire for 97 ticks
B827:   db  $00,$60   ; move $00 for 96 ticks
B829:   db  $DF,$30   ; hold and test fire for 48 ticks
B82B:   db  $7F,$10   ; aim once at Joe, move 16 ticks
B82D:   db  $FF   ; repeat current course in 255-tick legs

GROUP_SCRIPT_B82E:
B82E:   db  $DF,$81   ; hold and test fire for 129 ticks
B830:   db  $00,$40   ; move $00 for 64 ticks
B832:   db  $DF,$30   ; hold and test fire for 48 ticks
B834:   db  $7F,$10   ; aim once at Joe, move 16 ticks
B836:   db  $FF   ; repeat current course in 255-tick legs

GROUP_SCRIPT_B837:
B837:   db  $C0,$80   ; move $C0 for 128 ticks
B839:   db  $DF,$30   ; hold and test fire for 48 ticks
B83B:   db  $7F,$10   ; aim once at Joe, move 16 ticks
B83D:   db  $FF   ; repeat current course in 255-tick legs

GROUP_SCRIPT_B83E:
B83E:   db  $C0,$60   ; move $C0 for 96 ticks
B840:   db  $DF,$20   ; hold and test fire for 32 ticks
B842:   db  $7F,$10   ; aim once at Joe, move 16 ticks
B844:   db  $FF   ; repeat current course in 255-tick legs

GROUP_SCRIPT_B845:
B845:   db  $C0,$40   ; move $C0 for 64 ticks
B847:   db  $DF,$10   ; hold and test fire for 16 ticks
B849:   db  $7F,$10   ; aim once at Joe, move 16 ticks
B84B:   db  $FF   ; repeat current course in 255-tick legs
B84C:   db  $DF,$61,$00,$60,$DF,$30,$7F,$10,$FF   ; repeated command bytes. No entry via the two blocks above established.
B855:   db  $DF,$81,$00,$40,$DF,$30,$7F,$10,$FF
B85E:   db  $C0,$80,$DF,$30,$7F,$10,$FF,$C0,$60
B867:   db  $DF,$20,$7F,$10,$FF,$C0,$40,$DF,$10
B870:   db  $7F,$10,$FF
; End of annotated data. $B873-$BFFF is outside the identified records.


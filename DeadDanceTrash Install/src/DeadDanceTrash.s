;*---------------------------------------------------------------------------
;  :Program.	DeadDanceTrash.s
;  :Contents.	WHDLoad slave for "Dead Dance Trash" by NorthStar (1990)
;  :Requires.	WHDLoad 17+
;  :Language.	68000 Assembler (vasm, Motorola syntax)
;  :History.
;
;  The original disk is a trackdisk.device based demo:
;
;    bootblock  copies itself to $7f000 and DoIO()s three stages:
;      stage 1  $16400 bytes from $1800  to $65000 (crunched intro, unpacks
;               to $20000); the intro loads a picture itself
;      stage 2  $a600  bytes from $18800 to $30000 (crunched main code,
;               unpacks to $3c000)
;      stage 3  $2bc00 bytes from $44600 to $10000 (main data), jmp $3c000
;    the main part has its own trackdisk loader for ten IFF pictures.
;
;  The slave replaces all OS/disk access with resload_DiskLoad and fixes
;  everything that breaks on faster CPUs or with caches:
;
;  - self-modifying jmp in the effect sequencer ($3c1ca)
;  - self-modifying jmp to the old level 3 vector in the main VBI ($3f446)
;  - frame loops that wait for a single rasterline would run several times
;    per frame on fast CPUs; they now wait for the line to be left first.
;    Two loops rely on the 68000 calling a short delay routine several
;    times per window (the intro twice on line $1e, the picture display
;    about 3.6 times per frame), this is reproduced
;  - blitter registers were written while the blitter was still running
;    (on a 68000 the CPU work overlaps the blits); waits added
;  - the frame loop and blitter patches are only applied on a 68020 or
;    better: on a 68000 the original code gives the original timing, the
;    blitter waits would make two effects drop to half frame rate there
;  - INTREQ acknowledged right before RTE in the music level 6 handlers
;    (retriggers on 68040/68060)
;  - the picture at the end of the intro was visible for 4 seconds while
;    the original loaded stage 2, it is kept on screen for that long
;  - keyboard handler added for the quit key (the demo has none), default
;    handlers for all interrupt levels
;---------------------------------------------------------------------------*

	INCDIR	include
	INCLUDE	whdload.i

EXPMEM		= $2000			;slave stack lives in ExpMem

DBGCOL		MACRO			;debug builds show progress in COLOR00
		IFD	DEBUG
		move.w	#\1,$dff180
		ENDC
		ENDM

; exec/execbase.i
AFF_68020	= 1<<1
AFF_68030	= 1<<2
AFF_68040	= 1<<3
AFF_68060	= 1<<7

; hardware/intbits.i
INTF_SETCLR	= $8000
INTF_INTEN	= $4000
INTF_EXTER	= $2000
INTF_DSKSYNC	= $1000
INTF_RBF	= $0800
INTF_AUD3	= $0400
INTF_AUD2	= $0200
INTF_AUD1	= $0100
INTF_AUD0	= $0080
INTF_BLIT	= $0040
INTF_VERTB	= $0020
INTF_COPER	= $0010
INTF_PORTS	= $0008
INTF_SOFTINT	= $0004
INTF_DSKBLK	= $0002
INTF_TBE	= $0001

;============================================================================
; The music replayer (intro at $20cce, a copy in the main part at
; $20cce+RPL_MAIN) keeps its state in the immediate operands of its own
; instructions. All writers are left alone, the instructions reading these
; immediates are replaced by code reading them as data:
;   $20e01 tick counter	(moveq #x,d0 at $20e00)
;   $20e05 speed		(cmp.b #x,d0 at $20e02)
;   $20e25 song position	(move.b #x,d0 at $20e22)
;   $20e30 pattern position	(add.w #x,d1 at $20e2e)
;   $20e6a dma bits		(move.w #x,d0 at $20e68)
;   $20edf break flag		(move.b #x,d0 at $20edc, a branch target so the
;				whole tail $20eb2-$20ee2 is replaced)

RPL_MAIN	= $2871a

RPL_PATCH	MACRO			;\1 = offset of copy, \2 = label suffix
		PL_PS	($20dfa+\1),rp_cnt\2
		PL_PS	($20e1a+\1),rp_pos\2
		PL_PS	($20e26+\1),rp_pat\2
		PL_PSS	($20e60+\1),rp_dma\2,2
		PL_P	($20eb2+\1),rp_tail1\2
		PL_P	($20ec0+\1),rp_tail2\2
		ENDM

RPL_STUBS	MACRO			;\1 = offset, \2 = module, \3 = suffix
rp_cnt\3	addq.l	#6,(a7)			;continue at $20e06 (blt)
		lea	\2,a0
		move.b	$20e01+\1,d0
		ext.w	d0
		ext.l	d0
		cmp.b	$20e05+\1,d0
		rts
rp_pos\3	addq.l	#6,(a7)			;continue at $20e26
		lea	$43c(a0),a0
		moveq	#0,d1
		moveq	#0,d0
		move.b	$20e25+\1,d0
		rts
rp_pat\3	addq.l	#6,(a7)			;continue at $20e32
		move.b	(a2,d0.w),d1
		swap	d1
		lsr.l	#6,d1
		add.w	$20e30+\1,d1
		rts
rp_dma\3	lea	$216fe+\1,a4
		jsr	$20f8e+\1
		addq.l	#6,(a7)			;continue at $20e6c (beq)
		move.w	$20e6a+\1,d0
		rts
rp_tail1\3	addi.w	#$10,$20e30+\1
		cmpi.w	#$400,$20e30+\1
		bne.b	rp_tail3\3
rp_tail2\3	move.w	d7,$20e30+\1
		move.b	d7,$20edf+\1
		addq.b	#1,$20e25+\1
		move.b	-2(a2),d0
		cmp.b	$20e25+\1,d0
		bne.b	rp_tail3\3
		move.b	-1(a2),$20e25+\1
rp_tail3\3	move.b	$20edf+\1,d0
		bne.b	rp_tail2\3
		rts
		ENDM

;============================================================================

_base		SLAVE_HEADER			;ws_Security + ws_ID
		dc.w	17			;ws_Version
		dc.w	WHDLF_NoError|WHDLF_EmulDivZero|WHDLF_ClearMem ;ws_Flags
		dc.l	$80000			;ws_BaseMemSize (512K chip)
		dc.l	0			;ws_ExecInstall
		dc.w	_start-_base		;ws_GameLoader
		dc.w	0			;ws_CurrentDir
		dc.w	0			;ws_DontCache
_keydebug	dc.b	0			;ws_keydebug
_keyexit	dc.b	$59			;ws_keyexit = F10
_expmem		dc.l	EXPMEM			;ws_ExpMem
		dc.w	_name-_base		;ws_name
		dc.w	_copy-_base		;ws_copy
		dc.w	_info-_base		;ws_info
		dc.w	0			;ws_kickname
		dc.l	0			;ws_kicksize
		dc.w	0			;ws_kickcrc
		dc.w	0			;ws_config

_name		dc.b	"Dead Dance Trash",0
_copy		dc.b	"1990 NorthStar",0
_info		dc.b	"installed by Claude",10
		dc.b	"Version 1.0 (24.12.2026)",0
		EVEN

_resload	dc.l	0
_tags		dc.l	WHDLTAG_ATTNFLAGS_GET
_attnflags	dc.l	0
		dc.l	TAG_DONE
_picacc		dc.w	0

;============================================================================
; entry, a0 = resload

_start		lea	_resload(pc),a1
		move.l	a0,(a1)

		bsr	setstack
		DBGCOL	$f00

	;which CPU?
		lea	_tags(pc),a0
		move.l	_resload(pc),a2
		jsr	resload_Control(a2)

	;instruction cache on, data cache off for chip memory
		move.l	#WCPUF_Base_WT|WCPUF_Exp_CB|WCPUF_IC,d0
		move.l	#WCPUF_Base|WCPUF_Exp|WCPUF_IC|WCPUF_DC,d1
		move.l	_resload(pc),a2
		jsr	resload_SetCPU(a2)

		bsr	install_ints
		DBGCOL	$f80

	;stage 1 (what the bootblock loads first)
		move.l	#$1800,d0
		move.l	#$16400,d1
		lea	$65000,a0
		bsr	diskload
		DBGCOL	$ff0
		lea	pl_boot(pc),a0
		bsr	patch
		DBGCOL	$fff

		move.w	#$2000,sr		;supervisor, all interrupt levels
		jmp	$65000			;hunk header is harmless code

;----------------------------------------
; intro has been unpacked to $20000

after_intro_unpack
		DBGCOL	$f0f
		lea	pl_intro(pc),a0
		bsr	patch
		bsr	fastcpu
		beq.b	.slow
		lea	pl_intro_fast(pc),a0
		bsr	patch
.slow
		DBGCOL	$00f
		jmp	$20000

;----------------------------------------
; replacement for the bootblock stub at $7f100 (end of intro)

stage2		bsr	setstack
	;the intro has just shown a picture, it stays on screen while the
	;original loads stage 2 from floppy: keep it for these 4 seconds.
	;The intro restored the DMA it found at its start, which was the
	;OS setting on the original, but nothing under WHDLoad
		move.w	#$8380,$dff096		;master, bitplane and copper DMA on
		move.w	#2*200-1,d1		;wait_v0 returns twice a frame
.hold		bsr	wait_v0
		dbf	d1,.hold
		move.l	#$18800,d0
		move.l	#$a600,d1
		lea	$30000,a0
		bsr	diskload
		move.w	#$0080,$dff096		;as the original stub did
		move.w	#$0200,$dff100
		lea	pl_stage2(pc),a0
		bsr	patch
		jmp	$30000

;----------------------------------------
; replacement for the bootblock stub at $7f144 (main code is unpacked)

stage3		bsr	setstack
		move.l	#$44600,d0
		move.l	#$2bc00,d1
		lea	$10000,a0
		bsr	diskload
		lea	pl_main(pc),a0
		bsr	patch
		bsr	fastcpu
		beq.b	.slow
		lea	pl_main_fast(pc),a0
		bsr	patch
.slow		jmp	$3c000

; Z clear if the CPU is a 68020 or better
fastcpu		move.l	_attnflags(pc),d0
		and.w	#AFF_68020|AFF_68030|AFF_68040|AFF_68060,d0
		rts

;============================================================================

pl_boot		PL_START
		PL_P	$651a8,after_intro_unpack	;jmp $20000
		PL_END

pl_stage2	PL_START
		PL_P	$301a8,stage3			;jmp $7f144
		PL_END

pl_intro	PL_START
		PL_NOPS	$20b4a,5			;Forbid()
		PL_P	$20a04,intro_load		;trackdisk loader
		PL_P	$209fe,stage2			;jmp $7f100
		PL_P	$20efa,ack_exter_rte		;level 6 (music)
		RPL_PATCH 0,_i				;replayer SMC
		PL_END

pl_intro_fast	PL_START
		PL_PS	$2005c,intro_frame		;frame loop
		PL_S	$20062,$20072-$20062
		PL_END

pl_main		PL_START
		PL_NOPS	$3f456,5			;Forbid()
		PL_NOPS	$3c00c,5			;store old VBI into jmp
		PL_P	$3f446,vbi_chain		;jmp <old VBI>
		PL_W	$3c1ca,$2050			;move.l (a0),a0
		PL_W	$3c1cc,$4ed0			;jmp (a0)
		PL_P	$48e36,main_load		;trackdisk loader
		PL_P	$49614,ack_exter_rte		;level 6 (music)
		RPL_PATCH RPL_MAIN,_m			;replayer SMC
		PL_END

pl_main_fast	PL_START
	;frame loops
		PL_PS	$3c0a8,wait_38
		PL_S	$3c0ae,$3c0be-$3c0ae
		PL_PS	$41120,wait_28
		PL_S	$41126,$41136-$41126
		PL_PS	$48f7a,wait_78
		PL_S	$48f80,$48f8e-$48f80
		PL_PSS	$4542e,wait_v0,2
		PL_PSS	$46240,wait_v0,2
		PL_PSS	$48ae2,pic_frame,2		;picture display

	;blitter waits
		PL_PSS	$3edd6,bw_44_ffff0000,4
		PL_PS	$3ee78,bw_40_d3
		PL_PS	$3eec2,bw_66_clr
		PL_PSS	$4162e,bw_44_ffffffff,4
		PL_PSS	$416a2,bw_50_a1d3,2
		PL_PS	$4188a,bw_64_clr
		PL_PSS	$418da,bw_66_2,2
		PL_PSS	$41906,bw_64_2,2
		PL_PS	$41946,bw_50_a1
		PL_PSS	$460bc,bw_40_0,4
		PL_PS	$46120,bw_46120
		PL_PS	$46136,bw_66_clr
		PL_PSS	$46a1e,bw_72_ffff8000,4
		PL_PSS	$46e16,bw_40_09f00012,4
		PL_PSS	$46e68,bw_40_01000000,4
		PL_PSS	$490b4,bw_44_ffffffff,4
		PL_PSS	$490ee,bw_40a5_09f00000,2
		PL_PSS	$49108,bw_49108,2
		PL_PSS	$49124,bw_49124,2
		PL_PS	$49136,bw_40a5_0100
		PL_PSS	$4914a,bw_4914a,2
		PL_END

;============================================================================
; loaders

intro_load	move.l	$209ca,d0		;offset
		move.l	$209c6,d1		;size
		move.l	$209c2,a0		;destination
		bsr	diskload
		move.l	d1,d6			;io_Actual
		rts

main_load	move.l	$48e32,d0		;offset
		move.l	$48e2e,d1		;size
		move.l	$48e2a,a0		;destination
		bsr	diskload
		move.l	d1,d6			;io_Actual
		rts

;============================================================================
; interrupts

; the main VBI jumps to the previous level 3 vector if a blitter request is
; pending (the OS handler would clear it)
vbi_chain	move.l	(a7)+,d0
		move.w	#INTF_BLIT,$dff09c
		move.w	#INTF_BLIT,$dff09c
		rte

ack_exter_rte	move.w	#INTF_EXTER,$dff09c
		move.w	#INTF_EXTER,$dff09c
		rte

install_ints	lea	def_l1(pc),a0
		move.l	a0,$64.w
		lea	kbint(pc),a0
		move.l	a0,$68.w
		lea	def_l3(pc),a0
		move.l	a0,$6c.w
		lea	def_l4(pc),a0
		move.l	a0,$70.w
		lea	def_l5(pc),a0
		move.l	a0,$74.w
		lea	def_l6(pc),a0
		move.l	a0,$78.w
		move.b	#$7f,$bfed01		;CIA-A: all interrupts off
		tst.b	$bfed01
		and.b	#$bf,$bfee01		;serial port input
		move.b	#$88,$bfed01		;keyboard interrupt on
		move.w	#$7fff,$dff09c
		move.w	#INTF_SETCLR|INTF_INTEN|INTF_PORTS,$dff09a
		rts

def_l1		move.w	#INTF_TBE|INTF_DSKBLK|INTF_SOFTINT,$dff09c
		move.w	#INTF_TBE|INTF_DSKBLK|INTF_SOFTINT,$dff09c
		rte
def_l3		move.w	#INTF_COPER|INTF_VERTB|INTF_BLIT,$dff09c
		move.w	#INTF_COPER|INTF_VERTB|INTF_BLIT,$dff09c
		rte
def_l4		move.w	#INTF_AUD0|INTF_AUD1|INTF_AUD2|INTF_AUD3,$dff09c
		move.w	#INTF_AUD0|INTF_AUD1|INTF_AUD2|INTF_AUD3,$dff09c
		rte
def_l5		move.w	#INTF_RBF|INTF_DSKSYNC,$dff09c
		move.w	#INTF_RBF|INTF_DSKSYNC,$dff09c
		rte
def_l6		tst.b	$bfdd00
		move.w	#INTF_EXTER,$dff09c
		move.w	#INTF_EXTER,$dff09c
		rte

; keyboard, the demo itself never reads it
kbint		movem.l	d0-d1/a0-a1,-(a7)
		lea	$bfe001,a1
		btst	#3,$d00(a1)		;ICR: serial port?
		beq.b	.end
		move.b	$c00(a1),d0		;SDR
		or.b	#$40,$e00(a1)		;handshake start
		not.b	d0
		ror.b	#1,d0
		cmp.b	_keyexit(pc),d0
		beq.b	.quit
		moveq	#3-1,d1			;3 rasterlines (> 85 us)
.line		move.b	$dff006,d0
.same		cmp.b	$dff006,d0
		beq.b	.same
		dbf	d1,.line
		and.b	#$bf,$e00(a1)		;handshake end
.end		move.w	#INTF_PORTS,$dff09c
		move.w	#INTF_PORTS,$dff09c
		movem.l	(a7)+,d0-d1/a0-a1
		rte

.quit		pea	(TDREASON_OK).w
		move.l	_resload(pc),-(a7)
		addq.l	#resload_Abort,(a7)
		rts

;============================================================================
; frame loops: the original waits until the beam is on line N, on a fast
; CPU the work is done before the line is over and repeated; leave line N
; first, then wait for it

wait_1e		moveq	#$1e,d0
		bra.b	waitline
wait_28		moveq	#$28,d0
		bra.b	waitline
wait_38		moveq	#$38,d0
		bra.b	waitline
wait_78		moveq	#$78,d0

waitline	move.l	d1,-(a7)
.leave		move.l	$dff004,d1
		lsr.l	#8,d1
		and.w	#$1ff,d1
		cmp.w	d0,d1
		beq.b	.leave
.wait		move.l	$dff004,d1
		lsr.l	#8,d1
		and.w	#$1ff,d1
		cmp.w	d0,d1
		bne.b	.wait
		move.l	(a7)+,d1
		rts

; intro: on a 68000 the delay path of the frame routine is short enough
; (about 250 of 454 cycles) to be called twice while the beam is on line
; $1e, all intro delays count at double speed
intro_frame	moveq	#$1e,d0
		bsr.b	waitline
		tst.w	$20478			;delay running?
		beq.b	.once
		jsr	$20522			;first call, the loop does the second
.once		rts

; picture display: the delay routine at $48af0 is only a few instructions,
; on a 68000 it runs about 3.6 times per frame (measured: the 2000 count
; delay shows a picture for 11.1 seconds), on lines 0 and 256; per window
; the loop calls it once, here it is called 0.82 times more on average.
; The extra call is only made while the count is not zero, so the switch
; to the next effect always happens from the loop itself
pic_frame	bsr.b	wait_v0
		movem.l	d0/a0,-(a7)
		lea	_picacc(pc),a0
		move.w	(a0),d0
		add.w	#82,d0
		cmp.w	#100,d0
		blo.b	.no
		sub.w	#100,d0
		tst.w	$48aee			;count
		beq.b	.no
		subq.w	#1,$48aee		;what the routine does then
.no		move.w	d0,(a0)
		movem.l	(a7)+,d0/a0
		rts

; "tst.b $dff006 / bne" loops (lines 0 and 256)
wait_v0
.leave		tst.b	$dff006
		beq.b	.leave
.wait		tst.b	$dff006
		bne.b	.wait
		rts

;============================================================================
; blitter waits, each stub waits and then executes the replaced instruction

bwait		tst.b	$dff002			;old Agnus needs a dummy read
.wait		btst	#6,$dff002
		bne.b	.wait
		rts

bw_44_ffff0000	bsr	bwait
		move.l	#$ffff0000,$dff044
		rts
bw_44_ffffffff	bsr	bwait
		move.l	#$ffffffff,$dff044
		rts
bw_40_d3	bsr	bwait
		move.w	d3,$dff040
		rts
bw_66_clr	bsr	bwait
		clr.w	$dff066
		rts
bw_64_clr	bsr	bwait
		clr.w	$dff064
		rts
bw_66_2		bsr	bwait
		move.w	#2,$dff066
		rts
bw_64_2		bsr	bwait
		move.w	#2,$dff064
		rts
bw_50_a1d3	bsr	bwait
		move.l	(a1,d3.w),$dff050
		rts
bw_50_a1	bsr	bwait
		move.l	a1,$dff050
		rts
bw_40_0		bsr	bwait
		move.l	#0,$dff040
		rts
bw_46120	bsr	bwait
		move.w	(a1)+,(a2)		;BLTCON0
		move.l	(a0)+,d1
		move.l	d1,(a3)			;BLTDPT
		rts
bw_72_ffff8000	bsr	bwait
		move.l	#$ffff8000,$dff072
		rts
bw_40_09f00012	bsr	bwait
		move.l	#$09f00012,$dff040
		rts
bw_40_01000000	bsr	bwait
		move.l	#$01000000,$dff040
		rts
bw_40a5_09f00000 bsr	bwait
		move.l	#$09f00000,$40(a5)
		rts
bw_49108	bsr	bwait
		move.l	a3,$50(a5)
		move.l	a0,$54(a5)
		rts
bw_49124	bsr	bwait
		move.l	d6,$50(a5)
		move.l	a0,$54(a5)
		rts
bw_40a5_0100	bsr	bwait
		move.w	#$100,$40(a5)
		rts
bw_4914a	bsr	bwait
		move.l	a0,$54(a5)
		move.w	d4,$58(a5)
		rts

;============================================================================
; music replayer

		RPL_STUBS 0,$4ef80,_i
		RPL_STUBS RPL_MAIN,$10000,_m

;============================================================================
; helpers

; set the stack to the end of ExpMem (keeps it out of the demo's memory)
setstack	move.l	(a7)+,a0
		move.l	_expmem(pc),a7
		add.l	#EXPMEM,a7
		jmp	(a0)

; d0 = offset, d1 = size, a0 = destination
diskload	movem.l	d0-d2/a0-a2,-(a7)
		moveq	#1,d2
		move.l	_resload(pc),a2
		jsr	resload_DiskLoad(a2)
		movem.l	(a7)+,d0-d2/a0-a2
		rts

; a0 = patchlist, applies to absolute addresses, flushes the caches
patch		movem.l	d0-d1/a0-a2,-(a7)
		sub.l	a1,a1
		move.l	_resload(pc),a2
		jsr	resload_Patch(a2)
		movem.l	(a7)+,d0-d1/a0-a2
		rts

		END

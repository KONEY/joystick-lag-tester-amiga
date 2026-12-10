;==============================================================================
; JOYLAGTEST - Amiga joystick port dropped-frame tester
; by KONEY 2026
;
; Full hardware takeover, 320x256 PAL lowres, 4 bitplanes: planes 0-2 hold the
; text colour (0-7), plane 3 holds a 1px black drop shadow (down + right).
; A copper gradient (gradient.s) is written to COLOR00 on every raster line.
; A level 3 (VERTB) interrupt samples the selected port once per frame and
; also reads the keyboard from CIA-A. The main loop only redraws the screen.
;
; Assemble: vasmm68k_mot -Fhunkexe -kick1hunks -nosym -Isrc -o joylagtest.exe joylagtest.s
;==============================================================================

; --- exec ---
_LVOSupervisor	equ	-30
_LVOForbid	equ	-132
_LVOPermit	equ	-138
_LVOCloseLibrary	equ	-414
_LVOOpenLibrary	equ	-552
AttnFlags		equ	296

; --- graphics ---
_LVOOpenFont	equ	-72
_LVOCloseFont	equ	-78
_LVOLoadView	equ	-222
_LVOWaitBlit	equ	-228
_LVOWaitTOF	equ	-270
_LVOOwnBlitter	equ	-456
_LVODisownBlitter	equ	-462
gb_ActiView	equ	34
gb_copinit	equ	38

; --- TextFont ---
tf_YSize		equ	20
tf_LoChar		equ	32
tf_HiChar		equ	33
tf_CharData	equ	34
tf_Modulo		equ	38
tf_CharLoc	equ	40

; --- custom chips ---
CUSTOM		equ	$dff000
DMACONR		equ	$002
VHPOSR		equ	$006
JOY0DAT		equ	$00a
JOY1DAT		equ	$00c
POTGOR		equ	$016
INTENAR		equ	$01c
INTREQR		equ	$01e
COP1LC		equ	$080
COPJMP1		equ	$088
POTGO		equ	$034
DMACON		equ	$096
INTENA		equ	$09a
INTREQ		equ	$09c
SPR0POS		equ	$140

; --- CIA ---
CIAA_PRA		equ	$bfe001
CIAA_SDR		equ	$bfec01
CIAA_ICR		equ	$bfed01
CIAA_CRA		equ	$bfee01
CIAB_PRB		equ	$bfd100

; --- raw key codes ---
KEY_ESC		equ	$45
KEY_F1		equ	$50
KEY_F2		equ	$51
KEY_HELP		equ	$5f

; --- screen ---
SCR_W		equ	40		; bytes per line
SCR_H		equ	256
PLSIZE		equ	SCR_W*SCR_H

; --- test parameters ---
IDLE_FRAMES	equ	25		; no change for this many frames = idle
SEC_FRAMES	equ	50		; result window (1s PAL)

; --- stats block (longs) ---
ST_SECCH		equ	0		; changes in last second
ST_SECREP		equ	4		; same-value (dropped) frames in last second
ST_TACT		equ	8		; total active frames (inside measured intervals)
ST_TCH		equ	12		; total changes
ST_TREP		equ	16		; total same-value (dropped) frames
ST_H1		equ	20		; interval histogram: 1 frame
ST_H2		equ	24		; 2 frames
ST_H3		equ	28		; 3 frames
ST_H4		equ	32		; 4+ frames
ST_MIN		equ	36		; min interval (0 = none yet)
ST_MAX		equ	40		; max interval
ST_SIZE		equ	44

; colours
WHITE		equ	1
GRAY		equ	2
RED		equ	3
YELLOW		equ	4

; --- copper gradient ---
GRAD_N		equ	(GradientEnd-Gradient)/2
GRAD_START	equ	$1d		; first raster line; GRAD_START+GRAD_N must be <= 312

	section	code,code

;------------------------------------------------------------------------------
start:
	move.l	4.w,a6
	move.l	a6,execbase

	lea	gfxname(pc),a1
	moveq	#0,d0
	jsr	_LVOOpenLibrary(a6)
	move.l	d0,gfxbase
	beq	nogfx

	move.l	d0,a6
	lea	topazattr(pc),a0
	jsr	_LVOOpenFont(a6)
	move.l	d0,fontptr
	beq	nofont
	bsr	buildfont

	; VBR (68010+)
	move.l	execbase,a6
	moveq	#0,d0
	btst	#0,AttnFlags+1(a6)
	beq.s	.novbr
	lea	getvbr(pc),a5
	jsr	_LVOSupervisor(a6)
.novbr:	move.l	d0,vbrbase

	; ---- take over ----
	move.l	gfxbase,a6
	move.l	gb_ActiView(a6),oldview
	sub.l	a1,a1
	jsr	_LVOLoadView(a6)
	jsr	_LVOWaitTOF(a6)
	jsr	_LVOWaitTOF(a6)
	jsr	_LVOOwnBlitter(a6)
	jsr	_LVOWaitBlit(a6)
	move.l	execbase,a6
	jsr	_LVOForbid(a6)

	lea	CUSTOM,a6
	move.w	DMACONR(a6),olddma
	move.w	INTENAR(a6),oldint
	move.w	#$7fff,INTENA(a6)
	move.w	#$7fff,INTREQ(a6)
	move.w	#$7fff,INTREQ(a6)
	bsr	waitvb
	move.w	#$7fff,DMACON(a6)

	; floppy motors off (drive light would otherwise stay on)
	or.b	#$f8,CIAB_PRB
	and.b	#$87,CIAB_PRB
	or.b	#$78,CIAB_PRB

	; kill sprites
	lea	SPR0POS(a6),a0
	moveq	#8*2-1,d0
.spr:	clr.l	(a0)+
	dbf	d0,.spr

	; POTGO: drive the POTGOR button pins so the second fire buttons can be read
	move.w	#$ff00,POTGO(a6)

	; bitplane pointers into copperlist
	move.l	#plane0,d0
	move.w	d0,cop_bpl0+6
	swap	d0
	move.w	d0,cop_bpl0+2
	move.l	#plane0+PLSIZE,d0
	move.w	d0,cop_bpl1+6
	swap	d0
	move.w	d0,cop_bpl1+2
	move.l	#plane0+PLSIZE*2,d0
	move.w	d0,cop_bpl2+6
	swap	d0
	move.w	d0,cop_bpl2+2
	move.l	#plane0+PLSIZE*3,d0
	move.w	d0,cop_bpl3+6
	swap	d0
	move.w	d0,cop_bpl3+2
	bsr	buildgrad

	; screen content before display is enabled
	bsr	drawstatic
	bsr	clearstats
	bsr	drawport
	bsr	drawresults
	move.w	#-1,drawnstatus
	move.w	#-1,drawnlive

	move.l	vbrbase,a0
	move.l	$6c(a0),oldvec
	move.l	#vblirq,$6c(a0)

	move.l	#copper,COP1LC(a6)
	move.w	d0,COPJMP1(a6)
	move.w	#$8380,DMACON(a6)	; SET|DMAEN|BPLEN|COPEN
	move.w	#$c020,INTENA(a6)	; SET|INTEN|VERTB

;------------------------------------------------------------------------------
mainloop:
	move.l	framecnt,d7
.wait:	tst.w	quitflag
	bne.s	exit
	cmp.l	framecnt,d7
	beq.s	.wait

	tst.w	redrawflag
	beq.s	.noredraw
	clr.w	redrawflag
	clr.w	newresflag
	bsr	drawport
	bsr	drawresults
.noredraw:
	tst.w	newresflag
	beq.s	.nonew
	clr.w	newresflag
	bsr	drawresults
.nonew:
	; status ACTIVE / IDLE
	moveq	#0,d0
	cmp.w	#IDLE_FRAMES,since
	bhs.s	.idle
	moveq	#1,d0
.idle:	cmp.w	drawnstatus,d0
	beq.s	.samestat
	move.w	d0,drawnstatus
	bsr	drawstatus
.samestat:
	moveq	#0,d0
	move.b	livestate,d0
	cmp.w	drawnlive,d0
	beq.s	mainloop
	move.w	d0,drawnlive
	bsr	drawlive
	bra.s	mainloop

;------------------------------------------------------------------------------
exit:
	lea	CUSTOM,a6
	move.w	#$7fff,INTENA(a6)
	move.w	#$7fff,INTREQ(a6)
	move.w	#$7fff,INTREQ(a6)
	bsr	waitvb
	move.w	#$7fff,DMACON(a6)

	move.l	vbrbase,a0
	move.l	oldvec,$6c(a0)

	move.l	gfxbase,a0
	move.l	gb_copinit(a0),COP1LC(a6)
	move.w	d0,COPJMP1(a6)
	move.w	olddma,d0
	or.w	#$8000,d0
	move.w	d0,DMACON(a6)
	move.w	oldint,d0
	or.w	#$c000,d0
	move.w	d0,INTENA(a6)

	move.l	execbase,a6
	jsr	_LVOPermit(a6)

	move.l	gfxbase,a6
	move.l	oldview,a1
	jsr	_LVOLoadView(a6)
	jsr	_LVOWaitTOF(a6)
	jsr	_LVOWaitTOF(a6)
	jsr	_LVODisownBlitter(a6)

	move.l	fontptr,a1
	jsr	_LVOCloseFont(a6)
nofont:
	move.l	execbase,a6
	move.l	gfxbase,a1
	jsr	_LVOCloseLibrary(a6)
nogfx:
	moveq	#0,d0
	rts

; supervisor: d0 = VBR
getvbr:	dc.w	$4e7a,$0801		; movec vbr,d0
	rte

; wait for start of vertical blank (line 0..)
waitvb:
.w1:	move.l	4(a6),d0		; VPOSR+VHPOSR
	and.l	#$1ff00,d0
	cmp.l	#$00100,d0		; line 1 (exists on PAL and NTSC)
	bne.s	.w1
.w2:	move.l	4(a6),d0
	and.l	#$1ff00,d0
	cmp.l	#$00100,d0
	beq.s	.w2
	rts

;------------------------------------------------------------------------------
; Level 3 interrupt: keyboard + joystick sampling, once per frame
;------------------------------------------------------------------------------
vblirq:
	movem.l	d0-d7/a0-a6,-(sp)
	lea	CUSTOM,a6
	btst	#5,INTREQR+1(a6)
	beq	.out

	; ---------- keyboard ----------
	move.b	CIAA_ICR,d0		; read clears flags
	btst	#3,d0
	beq.s	.nokey
	move.b	CIAA_SDR,d0
	bset	#6,CIAA_CRA		; SP output = handshake low
	moveq	#3-1,d2			; >= 85us: wait 3 raster lines
.hs:	move.b	VHPOSR(a6),d1
.hs1:	cmp.b	VHPOSR(a6),d1
	beq.s	.hs1
	dbf	d2,.hs
	bclr	#6,CIAA_CRA
	not.b	d0
	ror.b	#1,d0
	bmi.s	.nokey			; key up
	cmp.b	#KEY_ESC,d0
	bne.s	.k1
	move.w	#1,quitflag
	bra.s	.nokey
.k1:	cmp.b	#KEY_F1,d0
	bne.s	.k2
	clr.w	port
	bsr	resetall
	bra.s	.nokey
.k2:	cmp.b	#KEY_F2,d0
	bne.s	.k3
	move.w	#1,port
	bsr	resetall
	bra.s	.nokey
.k3:	cmp.b	#KEY_HELP,d0
	bne.s	.nokey
	bsr	resetall
.nokey:

	; ---------- second fire button of active port = reset ----------
	move.w	POTGOR(a6),d0
	moveq	#10,d1			; DATLY (mouse port)
	tst.w	port
	beq.s	.pb
	moveq	#14,d1			; DATRY (joystick port)
.pb:	btst	d1,d0
	seq	d0			; $ff = pressed (active low)
	move.b	fire2prev,d2
	move.b	d0,fire2prev
	tst.b	d0
	beq.s	.f2n
	tst.b	d2
	bne.s	.f2n			; was already held
	bsr	resetall
.f2n:
	; ---------- joystick ----------
	bsr	readport		; d1 = state
	move.b	d1,livestate
	lea	stats,a0
	cmp.b	prevstate,d1
	beq.s	.same

	; value changed
	move.b	d1,prevstate
	moveq	#0,d0
	move.w	since,d0
	cmp.w	#IDLE_FRAMES,d0
	bhs.s	.burststart		; was idle: no interval to measure
	addq.l	#1,d0			; interval in frames (1 = full 50Hz)
	add.l	d0,ST_TACT(a0)
	move.l	d0,d2
	subq.l	#1,d2			; frames that repeated the previous value
	add.l	d2,ST_TREP(a0)
	add.l	d2,ST_SECREP(a0)
	moveq	#3,d2
	cmp.l	#4,d0
	bhs.s	.h
	move.l	d0,d2
	subq.l	#1,d2
.h:	lsl.w	#2,d2
	addq.l	#1,ST_H1(a0,d2.w)
	tst.l	ST_MIN(a0)
	beq.s	.setmin
	cmp.l	ST_MIN(a0),d0
	bhs.s	.nomin
.setmin:
	move.l	d0,ST_MIN(a0)
.nomin:	cmp.l	ST_MAX(a0),d0
	bls.s	.burststart
	move.l	d0,ST_MAX(a0)
.burststart:
	addq.l	#1,ST_TCH(a0)
	addq.l	#1,ST_SECCH(a0)
	move.w	#1,secactive
	clr.w	since
	bra.s	.tick
.same:	cmp.w	#255,since
	bhs.s	.tick
	addq.w	#1,since

.tick:	addq.l	#1,framecnt
	addq.w	#1,tick
	cmp.w	#SEC_FRAMES,tick
	blo.s	.out
	clr.w	tick
	tst.w	secactive
	beq.s	.nosnap
	clr.w	secactive
	lea	stats,a0
	lea	snap,a1
	moveq	#ST_SIZE/4-1,d0
.cp:	move.l	(a0)+,(a1)+
	dbf	d0,.cp
	move.w	#1,newresflag
.nosnap:
	lea	stats,a0
	clr.l	ST_SECCH(a0)
	clr.l	ST_SECREP(a0)

.out:	move.w	#$0070,INTREQ(a6)
	move.w	#$0070,INTREQ(a6)
	movem.l	(sp)+,d0-d7/a0-a6
	rte

; read selected port -> d1 = %F U D L R
readport:
	lea	CUSTOM+JOY0DAT,a0
	moveq	#6,d3
	tst.w	port
	beq.s	.p
	lea	CUSTOM+JOY1DAT,a0
	moveq	#7,d3
.p:	move.w	(a0),d0
	moveq	#0,d1
	btst	#1,d0
	beq.s	.r
	bset	#0,d1			; right
.r:	btst	#9,d0
	beq.s	.l
	bset	#1,d1			; left
.l:	move.w	d0,d2
	lsr.w	#1,d2
	eor.w	d0,d2
	btst	#0,d2
	beq.s	.d
	bset	#2,d1			; down
.d:	btst	#8,d2
	beq.s	.u
	bset	#3,d1			; up
.u:	btst	d3,CIAA_PRA
	bne.s	.f
	bset	#4,d1			; fire (active low)
.f:	rts

; reset counters, resync to current port value (called from interrupt)
resetall:
	bsr	clearstats
	bsr	readport
	move.b	d1,prevstate
	move.w	#1,redrawflag
	rts

clearstats:
	lea	stats,a0
	moveq	#(ST_SIZE*2)/4-1,d0	; stats + snap are contiguous
.c:	clr.l	(a0)+
	dbf	d0,.c
	move.w	#255,since
	clr.w	tick
	clr.w	secactive
	rts

;------------------------------------------------------------------------------
; Font: build 8 bytes per char table (256 chars) from ROM topaz 8
;------------------------------------------------------------------------------
buildfont:
	move.l	fontptr,a0
	moveq	#0,d6
	move.b	tf_LoChar(a0),d6	; current char
	moveq	#0,d7
	move.b	tf_HiChar(a0),d7
	move.l	tf_CharData(a0),a2
	move.w	tf_Modulo(a0),d5
	move.l	tf_CharLoc(a0),a3
	move.w	tf_YSize(a0),d4
	cmp.w	#8,d4
	bls.s	.ys
	moveq	#8,d4
.ys:	subq.w	#1,d4			; rows-1
.char:	move.l	(a3)+,d0		; hi = bit offset, lo = width
	moveq	#0,d1
	move.w	d0,d1			; width
	swap	d0			; bit offset (word)
	move.w	#$ff00,d2
	lsr.w	d1,d2			; mask = ($ff00 >> width) & $ff
	cmp.w	#8,d1
	blo.s	.mk
	move.w	#$ff,d2
.mk:	lea	fonttab,a4
	move.w	d6,d3
	lsl.w	#3,d3
	add.w	d3,a4
	move.l	a2,a5
	move.w	d0,d3
	lsr.w	#3,d3
	add.w	d3,a5			; byte address of glyph in row 0
	and.w	#7,d0			; bit shift
	move.w	d4,d3
.row:	move.b	(a5),d1
	lsl.w	#8,d1
	move.b	1(a5),d1
	lsl.w	d0,d1
	lsr.w	#8,d1
	and.b	d2,d1
	move.b	d1,(a4)+
	add.w	d5,a5
	dbf	d3,.row
	addq.w	#1,d6
	cmp.w	d7,d6
	bls.s	.char
	rts

;------------------------------------------------------------------------------
; print: a0 = string (0 terminated), d0 = column, d1 = row, d2 = colour
;------------------------------------------------------------------------------
print:
	movem.l	d0-d7/a0-a3,-(sp)
	lea	plane0,a1
	mulu	#SCR_W*8,d1
	add.l	d1,a1
	add.w	d0,a1
	moveq	#0,d5
	moveq	#0,d6
	moveq	#0,d7
	btst	#0,d2
	beq.s	.c0
	moveq	#-1,d5
.c0:	btst	#1,d2
	beq.s	.c1
	moveq	#-1,d6
.c1:	btst	#2,d2
	beq.s	.c2
	moveq	#-1,d7
.c2:	lea	fonttab,a3
.ch:	moveq	#0,d3
	move.b	(a0)+,d3
	beq.s	.done
	lsl.w	#3,d3
	lea	(a3,d3.w),a2
	moveq	#8-1,d4
.row:	move.b	(a2)+,d3
	move.b	d3,d0
	and.b	d5,d0
	move.b	d0,(a1)
	move.b	d3,d0
	and.b	d6,d0
	move.b	d0,PLSIZE(a1)
	and.b	d7,d3
	move.b	d3,PLSIZE*2(a1)
	lea	SCR_W(a1),a1
	dbf	d4,.row
	lea	-SCR_W*8+1(a1),a1
	bra.s	.ch
.done:	move.l	a0,d2
	sub.l	32(sp),d2
	subq.l	#1,d2			; string length
	beq.s	.nos
	movem.l	(sp),d0-d1		; original column, row
	bsr	shadow
.nos:	movem.l	(sp)+,d0-d7/a0-a3
	rts

;------------------------------------------------------------------------------
; shadow: d0 = column, d1 = row, d2 = length in chars. Recomputes plane 3
; (1px down + 1px right shadow of planes 0-2) for the touched area.
; shadow(y,x) = (m(y-1,x) >> 1) | ((m(y-1,x-1) & 1) << 7)
;------------------------------------------------------------------------------
shadow:
	movem.l	d0-d7/a0-a1,-(sp)
	move.w	d0,d3			; first byte column
	add.w	d2,d0			; last = col+len, clipped to SCR_W-1
	cmp.w	#SCR_W-1,d0
	bls.s	.xl
	moveq	#SCR_W-1,d0
.xl:	sub.w	d3,d0			; byte count-1
	lsl.w	#3,d1			; first line
	move.w	d1,d4
	addq.w	#8,d4			; last line, clipped to SCR_H-1
	cmp.w	#SCR_H-1,d4
	bls.s	.yl
	move.w	#SCR_H-1,d4
.yl:	tst.w	d1
	bne.s	.y0
	moveq	#1,d1			; line 0 has no line above
.y0:	sub.w	d1,d4			; line count-1
	mulu	#SCR_W,d1
	lea	plane0,a0
	add.l	d1,a0
	add.w	d3,a0
.line:	moveq	#0,d5			; carried previous byte
	tst.w	d3
	beq.s	.nc
	move.b	-SCR_W-1(a0),d5
	or.b	PLSIZE-SCR_W-1(a0),d5
	or.b	PLSIZE*2-SCR_W-1(a0),d5
.nc:	move.w	d0,d6
	move.l	a0,a1
.x:	move.b	-SCR_W(a1),d7
	or.b	PLSIZE-SCR_W(a1),d7
	or.b	PLSIZE*2-SCR_W(a1),d7
	move.b	d7,d2
	lsr.b	#1,d2
	lsl.b	#7,d5			; bit 0 of previous byte -> bit 7
	or.b	d5,d2
	move.b	d2,PLSIZE*3(a1)
	move.b	d7,d5
	addq.l	#1,a1
	dbf	d6,.x
	lea	SCR_W(a0),a0
	dbf	d4,.line
	movem.l	(sp)+,d0-d7/a0-a1
	rts

;------------------------------------------------------------------------------
; buildgrad: fill cop_grad with WAIT + MOVE COLOR00 pairs from Gradient
;------------------------------------------------------------------------------
buildgrad:
	lea	cop_grad,a0
	lea	Gradient(pc),a1
	move.w	#GRAD_START,d1
	move.w	#GRAD_N-1,d0
.g:	cmp.w	#256,d1
	bne.s	.n
	move.l	#$ffdffffe,(a0)+	; wait past line 255
.n:	move.w	d1,d2
	lsl.w	#8,d2
	or.w	#$07,d2
	move.w	d2,(a0)+
	move.w	#$fffe,(a0)+
	move.w	#$0180,(a0)+
	move.w	(a1)+,(a0)+
	addq.w	#1,d1
	dbf	d0,.g
	move.l	#$fffffffe,(a0)+
	rts

; print a table of strings: a4 -> {dc.b col,row,colour,0 / string,0} ..., col=$ff ends
printtab:
.n:	moveq	#0,d0
	move.b	(a4)+,d0
	cmp.b	#$ff,d0
	beq.s	.e
	moveq	#0,d1
	move.b	(a4)+,d1
	moveq	#0,d2
	move.b	(a4)+,d2
	addq.l	#1,a4
	move.l	a4,a0
	bsr	print
.s:	tst.b	(a4)+
	bne.s	.s
	bra.s	.n
.e:	rts

; utoa8: d0 = value -> numbuf, 8 chars right aligned
utoa8:
	movem.l	d0-d4/a0-a1,-(sp)
	cmp.l	#99999999,d0
	bls.s	.ok
	move.l	#99999999,d0
.ok:	lea	numbuf,a0
	lea	pow10(pc),a1
	moveq	#0,d3			; started
	moveq	#8-1,d4
.dig:	move.l	(a1)+,d1
	moveq	#0,d2
.sub:	cmp.l	d1,d0
	blo.s	.dn
	sub.l	d1,d0
	addq.w	#1,d2
	bra.s	.sub
.dn:	tst.w	d2
	bne.s	.put
	tst.w	d3
	bne.s	.put
	tst.w	d4
	beq.s	.put
	move.b	#' ',(a0)+
	bra.s	.nx
.put:	moveq	#1,d3
	add.b	#'0',d2
	move.b	d2,(a0)+
.nx:	dbf	d4,.dig
	clr.b	(a0)
	movem.l	(sp)+,d0-d4/a0-a1
	rts

; printnum: d0 = value, d1 = row (column fixed at VALCOL), white
VALCOL	equ	19
printnum:
	bsr	utoa8
	lea	numbuf,a0
	moveq	#VALCOL,d0
	moveq	#WHITE,d2
	bra	print

; div32u: d0 / d1 -> d0 quotient, d1 remainder (d1 <> 0)
div32u:
	movem.l	d2-d3,-(sp)
	move.l	d1,d2
	moveq	#0,d1
	moveq	#31,d3
.l:	add.l	d0,d0
	addx.l	d1,d1
	cmp.l	d2,d1
	blo.s	.n
	sub.l	d2,d1
	addq.l	#1,d0
.n:	dbf	d3,.l
	movem.l	(sp)+,d2-d3
	rts

;------------------------------------------------------------------------------
; screen sections
;------------------------------------------------------------------------------
drawstatic:
	lea	statictab(pc),a4
	bra	printtab

drawport:
	lea	txt_port1(pc),a0
	tst.w	port
	beq.s	.p
	lea	txt_port2(pc),a0
.p:	moveq	#9,d0
	moveq	#ROW_PORT,d1
	moveq	#WHITE,d2
	bra	print

drawstatus:			; d0 = 1 active, 0 idle
	lea	txt_idle(pc),a0
	moveq	#GRAY,d2
	tst.w	d0
	beq.s	.s
	lea	txt_active(pc),a0
	moveq	#WHITE,d2
.s:	moveq	#9,d0
	moveq	#ROW_STATUS,d1
	bra	print

drawlive:			; d0 = state bits
	move.w	d0,d7
	lea	livetab(pc),a4
.n:	move.b	(a4)+,d3	; bit
	bmi.s	.e
	moveq	#0,d0
	move.b	(a4)+,d0	; column
	moveq	#ROW_INPUT,d1
	moveq	#GRAY,d2
	btst	d3,d7
	beq.s	.g
	moveq	#WHITE,d2
.g:	move.l	a4,a0
	bsr	print
.s:	tst.b	(a4)+
	bne.s	.s
	bra.s	.n
.e:	rts

drawresults:
	lea	snap,a3
	move.l	ST_SECCH(a3),d0
	moveq	#ROW_SECCH,d1
	bsr	printnum
	move.l	ST_SECREP(a3),d0
	moveq	#ROW_SECREP,d1
	bsr	printnum
	move.l	ST_TACT(a3),d0
	moveq	#ROW_TACT,d1
	bsr	printnum
	move.l	ST_TCH(a3),d0
	moveq	#ROW_TCH,d1
	bsr	printnum
	move.l	ST_TREP(a3),d0
	moveq	#ROW_TREP,d1
	bsr	printnum

	; drop rate in permille = rep*1000/act
	moveq	#0,d0
	move.l	ST_TACT(a3),d1
	beq.s	.nr
	move.l	ST_TREP(a3),d0
	move.l	d0,d2
	lsl.l	#3,d2			; *8
	move.l	d0,d3
	lsl.l	#4,d3			; *16
	lsl.l	#8,d0
	lsl.l	#2,d0			; *1024
	sub.l	d2,d0
	sub.l	d3,d0			; *1000
	bsr	div32u
.nr:	moveq	#YELLOW,d5		; colour by permille
	cmp.l	#150,d0
	bls.s	.cd
	moveq	#WHITE,d5
	cmp.l	#310,d0
	bls.s	.cd
	moveq	#GRAY,d5
	cmp.l	#420,d0
	bls.s	.cd
	moveq	#RED,d5
.cd:	divu	#10,d0
	move.l	d0,d4
	and.l	#$ffff,d0
	bsr	utoa8
	lea	numbuf+2,a0		; 6 digits: cols VALCOL-1..
	moveq	#VALCOL-1,d0
	moveq	#ROW_RATE,d1
	move.l	d5,d2
	bsr	print
	swap	d4
	add.b	#'0',d4
	lea	ratebuf,a0
	move.b	#'.',(a0)
	move.b	d4,1(a0)
	move.b	#'%',2(a0)
	clr.b	3(a0)
	moveq	#VALCOL+5,d0
	bsr	print

	; min / max interval
	move.l	ST_MIN(a3),d0
	moveq	#ROW_MIN,d1
	bsr	printnumdash
	move.l	ST_MAX(a3),d0
	moveq	#ROW_MAX,d1
	bsr	printnumdash

	; histogram
	moveq	#ROW_HIST1,d1
	move.l	ST_H1(a3),d0
	moveq	#11,d3
	bsr	printnumat
	move.l	ST_H2(a3),d0
	moveq	#31,d3
	bsr	printnumat
	moveq	#ROW_HIST2,d1
	move.l	ST_H3(a3),d0
	moveq	#11,d3
	bsr	printnumat
	move.l	ST_H4(a3),d0
	moveq	#31,d3
	bsr	printnumat

	; verdict
	lea	txt_blank(pc),a0
	moveq	#0,d0
	moveq	#ROW_RESULT,d1
	moveq	#WHITE,d2
	bsr	print
	lea	txt_wait(pc),a0
	tst.l	ST_TCH(a3)
	beq.s	.v
	lea	txt_toggle(pc),a0
	tst.l	ST_TACT(a3)
	beq.s	.v
	lea	txt_full(pc),a0
	tst.l	ST_TREP(a3)
	beq.s	.v
	lea	txt_drops(pc),a0
	moveq	#0,d0
	bsr	print
	move.l	ST_TREP(a3),d0
	bsr	utoa8
	lea	numbuf,a0
.sk:	cmp.b	#' ',(a0)+		; left align
	beq.s	.sk
	subq.l	#1,a0
	moveq	#23,d0
.v:	bsr	print
	rts

printnumdash:			; d0 value (0 -> "-"), d1 row
	tst.l	d0
	bne	printnum
	lea	txt_dash(pc),a0
	moveq	#VALCOL,d0
	moveq	#WHITE,d2
	bra	print

printnumat:			; d0 value, d1 row, d3 column
	bsr	utoa8
	lea	numbuf,a0
	move.w	d3,d0
	moveq	#WHITE,d2
	bra	print

;------------------------------------------------------------------------------
; data
;------------------------------------------------------------------------------
gfxname:		dc.b	"graphics.library",0
topazname:	dc.b	"topaz.font",0
	even
topazattr:	dc.l	topazname
		dc.w	8
		dc.b	0,0

pow10:		dc.l	10000000,1000000,100000,10000,1000,100,10,1

ROW_PORT		equ	4
ROW_STATUS	equ	5
ROW_INPUT		equ	6
ROW_SECCH		equ	9
ROW_SECREP	equ	10
ROW_TACT		equ	13
ROW_TCH		equ	14
ROW_TREP		equ	15
ROW_RATE		equ	16
ROW_MIN		equ	17
ROW_MAX		equ	18
ROW_HIST1		equ	21
ROW_HIST2		equ	22
ROW_RESULT	equ	24

;		col,row,colour,pad,"text",0
statictab:
	dc.b	7,1,WHITE,0,"AMIGA JOYLAGTEST - 2026 WWW.KONEY.ORG",0
	dc.b	0,2,GRAY,0,"50HZ JOYSTICK POLL / DROPPED FRAME TEST",0
	dc.b	0,ROW_PORT,GRAY,0,"PORT   :",0
	dc.b	0,ROW_STATUS,GRAY,0,"STATUS :",0
	dc.b	0,ROW_INPUT,GRAY,0,"INPUT  :",0
	dc.b	0,8,WHITE,0,"LAST SECOND",0
	dc.b	2,ROW_SECCH,GRAY,0,"CHANGES (HZ)",0
	dc.b	2,ROW_SECREP,GRAY,0,"SAME (DROPPED)",0
	dc.b	0,12,WHITE,0,"TOTAL SINCE RESET",0
	dc.b	2,ROW_TACT,GRAY,0,"ACTIVE FRAMES",0
	dc.b	2,ROW_TCH,GRAY,0,"CHANGES",0
	dc.b	2,ROW_TREP,GRAY,0,"SAME (DROPPED)",0
	dc.b	2,ROW_RATE,GRAY,0,"DROP RATE",0
	dc.b	2,ROW_MIN,GRAY,0,"MIN INTERVAL",0
	dc.b	2,ROW_MAX,GRAY,0,"MAX INTERVAL",0
	dc.b	0,20,WHITE,0,"FRAMES BETWEEN CHANGES",0
	dc.b	2,ROW_HIST1,GRAY,0,"1 FRAME",0
	dc.b	22,ROW_HIST1,GRAY,0,"2 FRAMES",0
	dc.b	2,ROW_HIST2,GRAY,0,"3 FRAMES",0
	dc.b	22,ROW_HIST2,GRAY,0,"4+FRAMES",0
	dc.b	0,26,GRAY,0,"USE MOUSE. 50 CHANGES/S = FULL 50FPS.",0
	dc.b	0,27,GRAY,0,"SAME VALUE ON 2 ACTIVE FRAMES = DROPPED.",0
	dc.b	0,28,GRAY,0,"IDLE AFTER 0.5S WITHOUT CHANGES.",0
	dc.b	0,29,GRAY,0,"FIRE 2 OF ACTIVE PORT ALSO RESETS.",0
	dc.b	0,30,WHITE,0,"F1",0
	dc.b	3,30,GRAY,0,"PORT1",0
	dc.b	10,30,WHITE,0,"F2",0
	dc.b	13,30,GRAY,0,"PORT2",0
	dc.b	20,30,WHITE,0,"HELP",0
	dc.b	25,30,GRAY,0,"RESET",0
	dc.b	32,30,WHITE,0,"ESC",0
	dc.b	36,30,GRAY,0,"EXIT",0
	dc.b	$ff

;		bit,col,"text",0
livetab:
	dc.b	3,9,"UP",0
	dc.b	2,12,"DOWN",0
	dc.b	1,17,"LEFT",0
	dc.b	0,22,"RIGHT",0
	dc.b	4,28,"FIRE",0
	dc.b	-1

txt_port1:	dc.b	"1 (MOUSE PORT)   ",0
txt_port2:	dc.b	"2 (JOYSTICK PORT)",0
txt_active:	dc.b	"ACTIVE",0
txt_idle:		dc.b	"IDLE  ",0
txt_dash:		dc.b	"       -",0
txt_blank:	dc.b	"                                        ",0
txt_wait:		dc.b	"RESULT: WAITING FOR INPUT",0
txt_toggle:	dc.b	"RESULT: KEEP TOGGLING (USE AUTOFIRE)",0
txt_full:		dc.b	"RESULT: FULL 50 FPS - NO DROPPED FRAMES",0
txt_drops:	dc.b	"RESULT: DROPPED FRAMES",0
	even
	include	"gradient.s"
GradientEnd:

;------------------------------------------------------------------------------
	section	copper,data_c
copper:
	dc.w	$0100,$4200
	dc.w	$0102,$0000
	dc.w	$0104,$0000
	dc.w	$0106,$0000
	dc.w	$0108,$0000
	dc.w	$010a,$0000
	dc.w	$01fc,$0000
	dc.w	$008e,$2c81
	dc.w	$0090,$2cc1
	dc.w	$0092,$0038
	dc.w	$0094,$00d0
	dc.w	$0180,$0000
	dc.w	$0182,$0fff
	dc.w	$0184,$0999
	dc.w	$0186,$0f00
	dc.w	$0188,$0ff0
	dc.w	$018a,$0fff
	dc.w	$018c,$0fff
	dc.w	$018e,$0fff
	dc.w	$0190,$0000
	dc.w	$0192,$0fff
	dc.w	$0194,$0999
	dc.w	$0196,$0f00
	dc.w	$0198,$0ff0
	dc.w	$019a,$0fff
	dc.w	$019c,$0fff
	dc.w	$019e,$0fff
cop_bpl0:
	dc.w	$00e0,$0000,$00e2,$0000
cop_bpl1:
	dc.w	$00e4,$0000,$00e6,$0000
cop_bpl2:
	dc.w	$00e8,$0000,$00ea,$0000
cop_bpl3:
	dc.w	$00ec,$0000,$00ee,$0000
cop_grad:
	ds.l	GRAD_N*2+2		; WAIT/MOVE pairs + end, built by buildgrad

;------------------------------------------------------------------------------
	section	planes,bss_c
plane0:	ds.b	PLSIZE*4

;------------------------------------------------------------------------------
	section	vars,bss
execbase:		ds.l	1
gfxbase:		ds.l	1
fontptr:		ds.l	1
vbrbase:		ds.l	1
oldview:		ds.l	1
oldvec:		ds.l	1
framecnt:		ds.l	1
stats:		ds.b	ST_SIZE
snap:		ds.b	ST_SIZE
olddma:		ds.w	1
oldint:		ds.w	1
port:		ds.w	1
since:		ds.w	1
tick:		ds.w	1
secactive:	ds.w	1
quitflag:		ds.w	1
redrawflag:	ds.w	1
newresflag:	ds.w	1
drawnstatus:	ds.w	1
drawnlive:	ds.w	1
prevstate:	ds.b	1
livestate:	ds.b	1
fire2prev:	ds.b	1
numbuf:		ds.b	10
ratebuf:		ds.b	4
fonttab:		ds.b	256*8

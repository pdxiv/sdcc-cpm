; Start of MPMLDR, which runs without an operating system. It calls the small BDOS that is
; joined to it at 0D00H, so the program must end below that. Link this module first: it
; sets the order of the areas.
;
; The loader reads the system data page to 005CH-015BH, over the start of the program.
; So this part holds only what is not needed any more by then.
	.module	loader
	.globl	_plm_main

	.ifndef	STACK_SIZE
STACK_SIZE	=	64
	.endif

	.area	_CODE
base:
	ld	sp, #_plm_stack
	call	_plm_main		; does not return
1$:	di
	halt
	jr	1$
	.ds	0x5C - (. - base)

; ldmon1, ldmon2 (func, info): func is in A, info in DE; the result is a BYTE in A.
_ldmon1::
_ldmon2::
	push	ix
	ld	c, a
	call	0x0D06
	pop	ix
	ret

_fcb	==	0x5C
_fcb16	==	0x6C
_tbuff	==	0x80

	.area	_HOME
	.area	_GSINIT
	.area	_GSFINAL
	.area	_DATA
	.ds	STACK_SIZE
_plm_stack::			; grows down from here
	.area	_INITIALIZED
	.area	_BSEG
	.area	_BSS
	.area	_PLM_MEMORY
_plm_memory::
	.area	_INITIALIZER		; the values of _INITIALIZED; plmimage moves them there

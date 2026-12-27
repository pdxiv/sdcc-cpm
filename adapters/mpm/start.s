; Start of a program for MP/M II, for a .PRL file or a .COM file. Link this module
; first: it sets the order of the areas. Everything is relative to the page before
; the program, where the system keeps the command line and the entry to the BDOS.
	.module	start
	.ifdef	C_MAIN
	.globl	_main
	.else
	.globl	_plm_main
	.endif

; tools/plmlink.sh puts another size in front of this.
	.ifndef	STACK_SIZE
STACK_SIZE	=	256
	.endif

	.area	_CODE
base:
	.ifdef	NEED_plm_leave
	ld	(caller), sp
	.endif
	ld	sp, #_plm_stack
	.ifdef	C_MAIN
	call	_main
	jp	_plm_leave
	.else
	call	_plm_main
1$:	ei				; what the original does at the end
	halt
	jr	1$
	.endif

page	=	base - 0x100
bdos	=	page + 5

; mon1, mon2, mon2a, mon3 (func, info): func is in A, info in DE; the first two
; return a BYTE in A, the others an ADDRESS in DE.
; SDCC keeps values in IX, and the system does not promise to preserve it.
_mon1::
_mon2::
	push	ix
	ld	c, a
	call	bdos
	pop	ix
	ret
_mon2a::
_mon3::
	push	ix
	ld	c, a
	call	bdos
	pop	ix
	ex	de, hl
	ret

	.ifdef	NEED_plm_leave
_plm_leave::				; return to the system, which called the program
	ld	sp, (caller)
	ret
	.area	_BSS
caller:	.ds	2
	.area	_CODE
	.endif

_boot	==	page
_bdisk	==	page + 0x04
_maxb	==	page + 0x06
_cmdrv	==	page + 0x50
_pass0	==	page + 0x51
_len0	==	page + 0x53
_pass1	==	page + 0x54
_len1	==	page + 0x56
_fcb	==	page + 0x5C
_fcb16	==	page + 0x6C
_tbuff	==	page + 0x80
_buff	==	page + 0x80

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
_plm_memory::			; MEMORY: everything behind the program
	.area	_INITIALIZER		; the values of _INITIALIZED; plmimage moves them there

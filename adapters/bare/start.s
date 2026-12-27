; Start of a program without an operating system, for tests in a simulator.
; Link this module first: it sets the order of the areas. The original main
; program ends with EI and HLT.
	.module start
	.globl	_plm_main
	.globl	s__INITIALIZER, l__INITIALIZER, s__INITIALIZED
	.area	_HEADER (ABS)
	.org	0
	ld	sp, #0		; the first PUSH goes to FFFEH
	ld	bc, #l__INITIALIZER	; the values of INITIAL
	ld	a, b
	or	a, c
	jr	Z, 1$
	ld	de, #s__INITIALIZED
	ld	hl, #s__INITIALIZER
	ldir
1$:	call	_plm_main
_plm_leave::			; there is no caller to return to
	ei
	halt
	.area	_CODE
	.area	_HOME
	.area	_INITIALIZER
	.area	_GSINIT
	.area	_GSFINAL
	.area	_DATA
	.area	_INITIALIZED
	.area	_BSEG
	.area	_BSS
	.area	_PLM_MEMORY
_plm_memory::			; MEMORY: everything behind the program

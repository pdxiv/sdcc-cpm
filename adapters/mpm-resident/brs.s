; The banked part of a system process, a .BRS file. The system fills in the address of the
; resident part at the start and takes the stack pointer from the word behind it. Link this
; module first: it sets the order of the areas.
	.module	brs
	.globl	_os			; PUBLIC in the program: the word at the start

; tools/plmlink.sh puts another size in front of this. With 0 the program keeps the
; stack that its source has, which was made for the code of the original compiler.
	.ifndef	STACK_SIZE
STACK_SIZE	=	256
	.endif

	.area	_CODE			; DATA only, that of the first module at the start
	.area	_PLM_CODE

; mon1, mon2, mon2a (func, info): func is in A, info in DE; the first two return a BYTE
; in A, the last an ADDRESS in DE. The resident part starts with the address to call, as
; in BRSPBI.ASM. SDCC keeps values in IX, and the system does not promise to preserve it.
_mon1::
_mon2::
	push	ix
	call	system
	pop	ix
	ret
_mon2a::
	push	ix
	call	system
	pop	ix
	ex	de, hl
	ret
system:	ld	c, a
	ld	hl, (_os)
	ld	a, (hl)
	inc	hl
	ld	h, (hl)
	ld	l, a
	jp	(hl)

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

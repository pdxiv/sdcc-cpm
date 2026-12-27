; The resident part of a system process, a .RSP file: only data, which the system knows by
; its place. Link this module first: it sets the order of the areas.
	.module	rsp
	.area	_CODE			; DATA only, that of the first module at the start
	.area	_PLM_CODE
	.area	_HOME
	.area	_GSINIT
	.area	_GSFINAL
	.area	_DATA
	.area	_INITIALIZED
	.area	_BSEG
	.area	_BSS
	.area	_PLM_MEMORY
_plm_memory::
	.area	_INITIALIZER		; the values of _INITIALIZED; plmimage moves them there

; WARNING: This code may not match what actually runs.
	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__merge_cell!_5494"      ; -- Begin function julia__merge_cell!_5494
	.p2align	2
"_julia__merge_cell!_5494":             ; @"julia__merge_cell!_5494"
; Function Signature: _merge_cell!(Redstone.StagingCell{B} where B, NTuple{4, Int64}, Tuple{Pair{String, Float64}, Pair{String, StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}}, Pair{String, Int64}, Pair{String, Bool}})
; %bb.0:                                ; %top
	;DEBUG_VALUE: _merge_cell!:cell <- [$x0+0]
	;DEBUG_VALUE: _merge_cell!:positions <- [$x1+0]
	;DEBUG_VALUE: _merge_cell!:writes <- [$x2+0]
	sub	sp, sp, #192
	stp	x28, x27, [sp, #96]             ; 16-byte Folded Spill
	stp	x26, x25, [sp, #112]            ; 16-byte Folded Spill
	stp	x24, x23, [sp, #128]            ; 16-byte Folded Spill
	stp	x22, x21, [sp, #144]            ; 16-byte Folded Spill
	stp	x20, x19, [sp, #160]            ; 16-byte Folded Spill
	stp	x29, x30, [sp, #176]            ; 16-byte Folded Spill
	add	x29, sp, #176
	mov	x26, x2
	;DEBUG_VALUE: _merge_cell!:writes <- [$x26+0]
	mov	x20, x1
	;DEBUG_VALUE: _merge_cell!:positions <- [$x20+0]
	mov	x19, x0
	;DEBUG_VALUE: _merge_cell!:cell <- [$x19+0]
	movi.2d	v0, #0000000000000000
	str	q0, [sp, #64]
	str	q0, [sp, #48]
	mov	x8, #34408                      ; =0x8668
	movk	x8, #1054, lsl #16
	movk	x8, #1, lsl #32
	add	x0, x8, #36
	blr	x8
	mov	x22, x0
	mov	w8, #8                          ; =0x8
	str	x8, [sp, #48]
	ldr	x8, [x0]
	str	x8, [sp, #56]
	add	x8, sp, #48
	str	x8, [x0]
	ldur	x8, [x19, #-8]
	and	x23, x8, #0xfffffffffffffff0
Lloh0:
	adrp	x24, "l_jl_global#5496.jit"@PAGE
Lloh1:
	add	x24, x24, "l_jl_global#5496.jit"@PAGEOFF
	stp	x23, x24, [sp, #80]
	add	x1, sp, #80
	mov	x0, #0                          ; =0x0
	mov	w2, #2                          ; =0x2
	bl	_jl_f_fieldtype
	mov	x21, x0
	ldur	x8, [x0, #-8]
	and	x8, x8, #0xfffffffffffffff0
	cmp	x8, #32
	b.ne	LBB0_22
; %bb.1:                                ; %guard_exit
	str	x21, [sp, #64]
	mov	x0, x23
	mov	w1, #2                          ; =0x2
	bl	l_jlplt_jl_get_field_offset_5498_got.jit
	str	x0, [sp, #40]                   ; 8-byte Folded Spill
	tbnz	x0, #63, LBB0_23
; %bb.2:                                ; %L22
Lloh2:
	adrp	x8, "l_jl_global#5501.jit"@PAGE
Lloh3:
	add	x8, x8, "l_jl_global#5501.jit"@PAGEOFF
	stp	x21, x8, [sp, #80]
	add	x1, sp, #80
	mov	x0, #0                          ; =0x0
	mov	w2, #2                          ; =0x2
	bl	_jl_f_fieldtype
	mov	x25, x0
	ldur	x8, [x0, #-8]
	and	x8, x8, #0xfffffffffffffff0
	cmp	x8, #32
	b.ne	LBB0_24
; %bb.3:                                ; %guard_exit10
	str	x25, [sp, #72]
	mov	x0, x21
	mov	w1, #1                          ; =0x1
	bl	l_jlplt_jl_get_field_offset_5498_got.jit
	mov	x23, x0
	tbnz	x0, #63, LBB0_25
; %bb.4:                                ; %L42
	mov	x0, x21
	mov	w1, #2                          ; =0x2
	bl	l_jlplt_jl_get_field_offset_5498_got.jit
	mov	x27, x0
	tbnz	x0, #63, LBB0_26
; %bb.5:                                ; %L60
	stp	x21, x24, [sp, #80]
	add	x1, sp, #80
	mov	x0, #0                          ; =0x0
	mov	w2, #2                          ; =0x2
	bl	_jl_f_fieldtype
	mov	x2, x0
	ldur	x8, [x0, #-8]
	and	x8, x8, #0xfffffffffffffff0
	cmp	x8, #32
	b.ne	LBB0_27
; %bb.6:                                ; %guard_exit27
	str	x2, [sp, #64]
	str	x2, [sp, #80]
	add	x1, sp, #80
	mov	x0, #0                          ; =0x0
	mov	w2, #1                          ; =0x1
	bl	_jl_f_sizeof
	ldr	x24, [x0]
	tbnz	x24, #63, LBB0_28
; %bb.7:                                ; %L72
	ldr	x2, [x20]
	cmp	x2, w2, sxtw
	b.ne	LBB0_29
; %bb.8:                                ; %L89
	mov	x21, x22
	str	xzr, [sp, #64]
	mov	x0, x25
	mov	x1, x2
	bl	l_jlplt_jl_get_field_offset_5498_got.jit
	mov	x2, x0
	tbnz	x0, #63, LBB0_30
; %bb.9:                                ; %L101
	str	x2, [sp, #32]                   ; 8-byte Folded Spill
	ldr	x28, [x20, #8]
	cmp	x28, w28, sxtw
	b.ne	LBB0_31
; %bb.10:                               ; %L115
	mov	x22, x27
	str	x24, [sp]                       ; 8-byte Folded Spill
	mov	x0, x25
	mov	x1, x28
	bl	l_jlplt_jl_get_field_offset_5498_got.jit
	mov	x27, x0
	tbnz	x0, #63, LBB0_32
; %bb.11:                               ; %L127
	str	x26, [sp, #24]                  ; 8-byte Folded Spill
	ldr	x24, [x20, #16]
	cmp	x24, w24, sxtw
	b.ne	LBB0_33
; %bb.12:                               ; %L141
	str	x23, [sp, #16]                  ; 8-byte Folded Spill
	mov	x0, x25
	mov	x1, x24
	bl	l_jlplt_jl_get_field_offset_5498_got.jit
	mov	x26, x0
	tbnz	x0, #63, LBB0_34
; %bb.13:                               ; %L153
	ldr	x23, [x20, #24]
	cmp	x23, w23, sxtw
	b.ne	LBB0_35
; %bb.14:                               ; %L167
	str	x21, [sp, #8]                   ; 8-byte Folded Spill
	mov	x21, x20
	mov	x0, x25
	mov	x1, x23
	bl	l_jlplt_jl_get_field_offset_5498_got.jit
	mov	x25, x0
	tbnz	x0, #63, LBB0_36
; %bb.15:
	ldr	x8, [sp, #40]                   ; 8-byte Folded Reload
	add	x20, x22, x8
	mov	w22, #2                         ; =0x2
	b	LBB0_17
LBB0_16:                                ; %L196
                                        ;   in Loop: Header=BB0_17 Depth=1
	bl	_j_yield_5504
LBB0_17:                                ; %L187
                                        ; =>This Inner Loop Header: Depth=1
	ldrb	w8, [x19]
	cmp	w8, #2
	b.eq	LBB0_16
; %bb.18:                               ; %L191
                                        ;   in Loop: Header=BB0_17 Depth=1
	mov	x9, x8
	casab	w9, w22, [x19]
	cmp	w9, w8
	b.ne	LBB0_16
; %bb.19:                               ; %L198
	cbnz	w8, LBB0_21
; %bb.20:                               ; %L200
	add	x0, x19, x20
	ldr	x1, [sp]                        ; 8-byte Folded Reload
	bl	_bzero
LBB0_21:                                ; %L204
	ldp	x8, x11, [sp, #16]              ; 16-byte Folded Reload
	add	x8, x19, x8
	ldp	x10, x9, [sp, #32]              ; 16-byte Folded Reload
	add	x8, x8, x9
	ldr	x9, [x11, #8]
	str	x9, [x8, x10]
	add	x9, x8, x27
	ldur	q0, [x11, #24]
	ldr	x10, [x11, #40]
	str	x10, [x9, #16]
	str	q0, [x9]
	ldr	x9, [x11, #56]
	str	x9, [x8, x26]
	ldrb	w9, [x11, #72]
	and	w9, w9, #0x1
	strb	w9, [x8, x25]
	ldr	x8, [x21]
	add	x9, x19, x20
	sub	x9, x9, #1
	mov	w10, #1                         ; =0x1
	strb	w10, [x9, x8]
	strb	w10, [x9, x28]
	strb	w10, [x9, x24]
	strb	w10, [x9, x23]
	stlrb	w10, [x19]
	ldr	x8, [sp, #56]
	ldr	x9, [sp, #8]                    ; 8-byte Folded Reload
	str	x8, [x9]
	ldp	x29, x30, [sp, #176]            ; 16-byte Folded Reload
	ldp	x20, x19, [sp, #160]            ; 16-byte Folded Reload
	ldp	x22, x21, [sp, #144]            ; 16-byte Folded Reload
	ldp	x24, x23, [sp, #128]            ; 16-byte Folded Reload
	ldp	x26, x25, [sp, #112]            ; 16-byte Folded Reload
	ldp	x28, x27, [sp, #96]             ; 16-byte Folded Reload
	add	sp, sp, #192
	ret
LBB0_22:                                ; %fail
Lloh4:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh5:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh6:
	ldr	x1, [x8, #32]
Lloh7:
	adrp	x0, "l__j_str_typeassert#1"@PAGE
Lloh8:
	add	x0, x0, "l__j_str_typeassert#1"@PAGEOFF
	mov	x2, x21
	bl	_ijl_type_error
LBB0_23:                                ; %L16
Lloh9:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh10:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh11:
	ldr	x1, [x8, #272]
	str	xzr, [sp, #64]
Lloh12:
	adrp	x0, "l_jl_sym#convert#5500.jit"@PAGE
Lloh13:
	add	x0, x0, "l_jl_sym#convert#5500.jit"@PAGEOFF
	ldr	x2, [sp, #40]                   ; 8-byte Folded Reload
	bl	_j_throw_inexacterror_5499
LBB0_24:                                ; %fail7
Lloh14:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh15:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh16:
	ldr	x1, [x8, #32]
	str	xzr, [sp, #64]
Lloh17:
	adrp	x0, "l__j_str_typeassert#1"@PAGE
Lloh18:
	add	x0, x0, "l__j_str_typeassert#1"@PAGEOFF
	mov	x2, x25
	bl	_ijl_type_error
LBB0_25:                                ; %L36
Lloh19:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh20:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh21:
	ldr	x1, [x8, #272]
	stp	xzr, xzr, [sp, #64]
Lloh22:
	adrp	x0, "l_jl_sym#convert#5500.jit"@PAGE
Lloh23:
	add	x0, x0, "l_jl_sym#convert#5500.jit"@PAGEOFF
	mov	x2, x23
	bl	_j_throw_inexacterror_5499
LBB0_26:                                ; %L54
Lloh24:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh25:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh26:
	ldr	x1, [x8, #272]
	stp	xzr, xzr, [sp, #64]
Lloh27:
	adrp	x0, "l_jl_sym#convert#5500.jit"@PAGE
Lloh28:
	add	x0, x0, "l_jl_sym#convert#5500.jit"@PAGEOFF
	mov	x2, x27
	bl	_j_throw_inexacterror_5499
LBB0_27:                                ; %fail24
Lloh29:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh30:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh31:
	ldr	x1, [x8, #32]
	stp	xzr, xzr, [sp, #64]
Lloh32:
	adrp	x0, "l__j_str_typeassert#1"@PAGE
Lloh33:
	add	x0, x0, "l__j_str_typeassert#1"@PAGEOFF
	bl	_ijl_type_error
LBB0_28:                                ; %L69
Lloh34:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh35:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh36:
	ldr	x1, [x8, #336]
	stp	xzr, xzr, [sp, #64]
Lloh37:
	adrp	x0, "l_jl_sym#convert#5500.jit"@PAGE
Lloh38:
	add	x0, x0, "l_jl_sym#convert#5500.jit"@PAGEOFF
	mov	x2, x24
	bl	_j_throw_inexacterror_5502
LBB0_29:                                ; %L83
Lloh39:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh40:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh41:
	ldr	x1, [x8, #256]
	stp	xzr, xzr, [sp, #64]
Lloh42:
	adrp	x0, "l_jl_sym#trunc#5505.jit"@PAGE
Lloh43:
	add	x0, x0, "l_jl_sym#trunc#5505.jit"@PAGEOFF
	bl	_j_throw_inexacterror_5502
LBB0_30:                                ; %L95
Lloh44:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh45:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh46:
	ldr	x1, [x8, #272]
	str	xzr, [sp, #72]
Lloh47:
	adrp	x0, "l_jl_sym#convert#5500.jit"@PAGE
Lloh48:
	add	x0, x0, "l_jl_sym#convert#5500.jit"@PAGEOFF
	bl	_j_throw_inexacterror_5499
LBB0_31:                                ; %L109
Lloh49:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh50:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh51:
	ldr	x1, [x8, #256]
	str	xzr, [sp, #72]
Lloh52:
	adrp	x0, "l_jl_sym#trunc#5505.jit"@PAGE
Lloh53:
	add	x0, x0, "l_jl_sym#trunc#5505.jit"@PAGEOFF
	mov	x2, x28
	bl	_j_throw_inexacterror_5502
LBB0_32:                                ; %L121
Lloh54:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh55:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh56:
	ldr	x1, [x8, #272]
	str	xzr, [sp, #72]
Lloh57:
	adrp	x0, "l_jl_sym#convert#5500.jit"@PAGE
Lloh58:
	add	x0, x0, "l_jl_sym#convert#5500.jit"@PAGEOFF
	mov	x2, x27
	bl	_j_throw_inexacterror_5499
LBB0_33:                                ; %L135
Lloh59:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh60:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh61:
	ldr	x1, [x8, #256]
	str	xzr, [sp, #72]
Lloh62:
	adrp	x0, "l_jl_sym#trunc#5505.jit"@PAGE
Lloh63:
	add	x0, x0, "l_jl_sym#trunc#5505.jit"@PAGEOFF
	mov	x2, x24
	bl	_j_throw_inexacterror_5502
LBB0_34:                                ; %L147
Lloh64:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh65:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh66:
	ldr	x1, [x8, #272]
	str	xzr, [sp, #72]
Lloh67:
	adrp	x0, "l_jl_sym#convert#5500.jit"@PAGE
Lloh68:
	add	x0, x0, "l_jl_sym#convert#5500.jit"@PAGEOFF
	mov	x2, x26
	bl	_j_throw_inexacterror_5499
LBB0_35:                                ; %L161
Lloh69:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh70:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh71:
	ldr	x1, [x8, #256]
	str	xzr, [sp, #72]
Lloh72:
	adrp	x0, "l_jl_sym#trunc#5505.jit"@PAGE
Lloh73:
	add	x0, x0, "l_jl_sym#trunc#5505.jit"@PAGEOFF
	mov	x2, x23
	bl	_j_throw_inexacterror_5502
LBB0_36:                                ; %L173
Lloh74:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh75:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh76:
	ldr	x1, [x8, #272]
	str	xzr, [sp, #72]
Lloh77:
	adrp	x0, "l_jl_sym#convert#5500.jit"@PAGE
Lloh78:
	add	x0, x0, "l_jl_sym#convert#5500.jit"@PAGEOFF
	mov	x2, x25
	bl	_j_throw_inexacterror_5499
	.loh AdrpAdd	Lloh0, Lloh1
	.loh AdrpAdd	Lloh2, Lloh3
	.loh AdrpAdd	Lloh7, Lloh8
	.loh AdrpLdrGotLdr	Lloh4, Lloh5, Lloh6
	.loh AdrpAdd	Lloh12, Lloh13
	.loh AdrpLdrGotLdr	Lloh9, Lloh10, Lloh11
	.loh AdrpAdd	Lloh17, Lloh18
	.loh AdrpLdrGotLdr	Lloh14, Lloh15, Lloh16
	.loh AdrpAdd	Lloh22, Lloh23
	.loh AdrpLdrGotLdr	Lloh19, Lloh20, Lloh21
	.loh AdrpAdd	Lloh27, Lloh28
	.loh AdrpLdrGotLdr	Lloh24, Lloh25, Lloh26
	.loh AdrpAdd	Lloh32, Lloh33
	.loh AdrpLdrGotLdr	Lloh29, Lloh30, Lloh31
	.loh AdrpAdd	Lloh37, Lloh38
	.loh AdrpLdrGotLdr	Lloh34, Lloh35, Lloh36
	.loh AdrpAdd	Lloh42, Lloh43
	.loh AdrpLdrGotLdr	Lloh39, Lloh40, Lloh41
	.loh AdrpAdd	Lloh47, Lloh48
	.loh AdrpLdrGotLdr	Lloh44, Lloh45, Lloh46
	.loh AdrpAdd	Lloh52, Lloh53
	.loh AdrpLdrGotLdr	Lloh49, Lloh50, Lloh51
	.loh AdrpAdd	Lloh57, Lloh58
	.loh AdrpLdrGotLdr	Lloh54, Lloh55, Lloh56
	.loh AdrpAdd	Lloh62, Lloh63
	.loh AdrpLdrGotLdr	Lloh59, Lloh60, Lloh61
	.loh AdrpAdd	Lloh67, Lloh68
	.loh AdrpLdrGotLdr	Lloh64, Lloh65, Lloh66
	.loh AdrpAdd	Lloh72, Lloh73
	.loh AdrpLdrGotLdr	Lloh69, Lloh70, Lloh71
	.loh AdrpAdd	Lloh77, Lloh78
	.loh AdrpLdrGotLdr	Lloh74, Lloh75, Lloh76
                                        ; -- End function
	.section	__TEXT,__cstring,cstring_literals
"l__j_str_typeassert#1":                ; @"_j_str_typeassert#1"
	.asciz	"typeassert"

.set "l_jl_global#5501.jit", 4444242464
.set "l_jl_global#5496.jit", 4444242944
.set "l_jl_sym#convert#5500.jit", 4444519888
.set "l_jl_sym#trunc#5505.jit", 4444709848
.set l_jlplt_jl_get_field_offset_5498_got.jit, 4447587876
.subsections_via_symbols

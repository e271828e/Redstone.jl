; WARNING: This code may not match what actually runs.
	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__merge_cell!_5519"      ; -- Begin function julia__merge_cell!_5519
	.p2align	2
"_julia__merge_cell!_5519":             ; @"julia__merge_cell!_5519"
; Function Signature: _merge_cell!(Redstone.StagingCell{B} where B, Tuple{Int64}, Tuple{Pair{String, Float64}})
; %bb.0:                                ; %top
	;DEBUG_VALUE: _merge_cell!:cell <- [$x0+0]
	;DEBUG_VALUE: _merge_cell!:positions <- [$x1+0]
	;DEBUG_VALUE: _merge_cell!:writes <- [$x2+0]
	sub	sp, sp, #144
	stp	x28, x27, [sp, #48]             ; 16-byte Folded Spill
	stp	x26, x25, [sp, #64]             ; 16-byte Folded Spill
	stp	x24, x23, [sp, #80]             ; 16-byte Folded Spill
	stp	x22, x21, [sp, #96]             ; 16-byte Folded Spill
	stp	x20, x19, [sp, #112]            ; 16-byte Folded Spill
	stp	x29, x30, [sp, #128]            ; 16-byte Folded Spill
	add	x29, sp, #128
	mov	x20, x2
	;DEBUG_VALUE: _merge_cell!:writes <- [$x20+0]
	mov	x23, x1
	;DEBUG_VALUE: _merge_cell!:positions <- [$x23+0]
	mov	x19, x0
	;DEBUG_VALUE: _merge_cell!:cell <- [$x19+0]
	movi.2d	v0, #0000000000000000
	str	q0, [sp, #16]
	str	q0, [sp]
	mov	x8, #34408                      ; =0x8668
	movk	x8, #1054, lsl #16
	movk	x8, #1, lsl #32
	add	x0, x8, #36
	blr	x8
	mov	x21, x0
	mov	w8, #8                          ; =0x8
	str	x8, [sp]
	ldr	x8, [x0]
	str	x8, [sp, #8]
	mov	x8, sp
	str	x8, [x0]
	ldur	x8, [x19, #-8]
	and	x22, x8, #0xfffffffffffffff0
Lloh0:
	adrp	x28, "l_jl_global#5521.jit"@PAGE
Lloh1:
	add	x28, x28, "l_jl_global#5521.jit"@PAGEOFF
	stp	x22, x28, [sp, #32]
	add	x1, sp, #32
	mov	x0, #0                          ; =0x0
	mov	w2, #2                          ; =0x2
	bl	_jl_f_fieldtype
	mov	x27, x0
	ldur	x8, [x0, #-8]
	and	x8, x8, #0xfffffffffffffff0
	cmp	x8, #32
	b.ne	LBB0_16
; %bb.1:                                ; %guard_exit
	str	x27, [sp, #16]
	mov	x0, x22
	mov	w1, #2                          ; =0x2
	bl	l_jlplt_jl_get_field_offset_5523_got.jit
	mov	x22, x0
	tbnz	x0, #63, LBB0_17
; %bb.2:                                ; %L22
Lloh2:
	adrp	x8, "l_jl_global#5526.jit"@PAGE
Lloh3:
	add	x8, x8, "l_jl_global#5526.jit"@PAGEOFF
	stp	x27, x8, [sp, #32]
	add	x1, sp, #32
	mov	x0, #0                          ; =0x0
	mov	w2, #2                          ; =0x2
	bl	_jl_f_fieldtype
	mov	x25, x0
	ldur	x8, [x0, #-8]
	and	x8, x8, #0xfffffffffffffff0
	cmp	x8, #32
	b.ne	LBB0_18
; %bb.3:                                ; %guard_exit10
	str	x25, [sp, #24]
	mov	x0, x27
	mov	w1, #1                          ; =0x1
	bl	l_jlplt_jl_get_field_offset_5523_got.jit
	mov	x24, x0
	tbnz	x0, #63, LBB0_19
; %bb.4:                                ; %L42
	mov	x0, x27
	mov	w1, #2                          ; =0x2
	bl	l_jlplt_jl_get_field_offset_5523_got.jit
	mov	x26, x0
	tbnz	x0, #63, LBB0_20
; %bb.5:                                ; %L60
	stp	x27, x28, [sp, #32]
	add	x1, sp, #32
	mov	x0, #0                          ; =0x0
	mov	w2, #2                          ; =0x2
	bl	_jl_f_fieldtype
	mov	x2, x0
	ldur	x8, [x0, #-8]
	and	x8, x8, #0xfffffffffffffff0
	cmp	x8, #32
	b.ne	LBB0_21
; %bb.6:                                ; %guard_exit27
	str	x2, [sp, #16]
	str	x2, [sp, #32]
	add	x1, sp, #32
	mov	x0, #0                          ; =0x0
	mov	w2, #1                          ; =0x1
	bl	_jl_f_sizeof
	ldr	x27, [x0]
	tbnz	x27, #63, LBB0_22
; %bb.7:                                ; %L72
	ldr	x23, [x23]
	cmp	x23, w23, sxtw
	b.ne	LBB0_23
; %bb.8:                                ; %L89
	str	xzr, [sp, #16]
	mov	x0, x25
	mov	x1, x23
	bl	l_jlplt_jl_get_field_offset_5523_got.jit
	mov	x25, x0
	tbnz	x0, #63, LBB0_24
; %bb.9:
	add	x26, x26, x22
	mov	w28, #2                         ; =0x2
	b	LBB0_11
LBB0_10:                                ; %L118
                                        ;   in Loop: Header=BB0_11 Depth=1
	bl	_j_yield_5528
LBB0_11:                                ; %L109
                                        ; =>This Inner Loop Header: Depth=1
	ldrb	w8, [x19]
	cmp	w8, #2
	b.eq	LBB0_10
; %bb.12:                               ; %L113
                                        ;   in Loop: Header=BB0_11 Depth=1
	mov	x9, x8
	casab	w9, w28, [x19]
	cmp	w9, w8
	b.ne	LBB0_10
; %bb.13:                               ; %L120
	cbnz	w8, LBB0_15
; %bb.14:                               ; %L122
	add	x0, x19, x26
	mov	x1, x27
	bl	_bzero
LBB0_15:                                ; %L126
	add	x8, x19, x22
	add	x8, x8, x24
	ldr	x9, [x20, #8]
	str	x9, [x8, x25]
	add	x8, x19, x26
	add	x8, x8, x23
	mov	w9, #1                          ; =0x1
	sturb	w9, [x8, #-1]
	stlrb	w9, [x19]
	ldr	x8, [sp, #8]
	str	x8, [x21]
	ldp	x29, x30, [sp, #128]            ; 16-byte Folded Reload
	ldp	x20, x19, [sp, #112]            ; 16-byte Folded Reload
	ldp	x22, x21, [sp, #96]             ; 16-byte Folded Reload
	ldp	x24, x23, [sp, #80]             ; 16-byte Folded Reload
	ldp	x26, x25, [sp, #64]             ; 16-byte Folded Reload
	ldp	x28, x27, [sp, #48]             ; 16-byte Folded Reload
	add	sp, sp, #144
	ret
LBB0_16:                                ; %fail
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
	mov	x2, x27
	bl	_ijl_type_error
LBB0_17:                                ; %L16
Lloh9:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh10:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh11:
	ldr	x1, [x8, #272]
	str	xzr, [sp, #16]
Lloh12:
	adrp	x0, "l_jl_sym#convert#5525.jit"@PAGE
Lloh13:
	add	x0, x0, "l_jl_sym#convert#5525.jit"@PAGEOFF
	mov	x2, x22
	bl	_j_throw_inexacterror_5524
LBB0_18:                                ; %fail7
Lloh14:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh15:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh16:
	ldr	x1, [x8, #32]
	str	xzr, [sp, #16]
Lloh17:
	adrp	x0, "l__j_str_typeassert#1"@PAGE
Lloh18:
	add	x0, x0, "l__j_str_typeassert#1"@PAGEOFF
	mov	x2, x25
	bl	_ijl_type_error
LBB0_19:                                ; %L36
Lloh19:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh20:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh21:
	ldr	x1, [x8, #272]
	stp	xzr, xzr, [sp, #16]
Lloh22:
	adrp	x0, "l_jl_sym#convert#5525.jit"@PAGE
Lloh23:
	add	x0, x0, "l_jl_sym#convert#5525.jit"@PAGEOFF
	mov	x2, x24
	bl	_j_throw_inexacterror_5524
LBB0_20:                                ; %L54
Lloh24:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh25:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh26:
	ldr	x1, [x8, #272]
	stp	xzr, xzr, [sp, #16]
Lloh27:
	adrp	x0, "l_jl_sym#convert#5525.jit"@PAGE
Lloh28:
	add	x0, x0, "l_jl_sym#convert#5525.jit"@PAGEOFF
	mov	x2, x26
	bl	_j_throw_inexacterror_5524
LBB0_21:                                ; %fail24
Lloh29:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh30:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh31:
	ldr	x1, [x8, #32]
	stp	xzr, xzr, [sp, #16]
Lloh32:
	adrp	x0, "l__j_str_typeassert#1"@PAGE
Lloh33:
	add	x0, x0, "l__j_str_typeassert#1"@PAGEOFF
	bl	_ijl_type_error
LBB0_22:                                ; %L69
Lloh34:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh35:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh36:
	ldr	x1, [x8, #336]
	stp	xzr, xzr, [sp, #16]
Lloh37:
	adrp	x0, "l_jl_sym#convert#5525.jit"@PAGE
Lloh38:
	add	x0, x0, "l_jl_sym#convert#5525.jit"@PAGEOFF
	mov	x2, x27
	bl	_j_throw_inexacterror_5527
LBB0_23:                                ; %L83
Lloh39:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh40:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh41:
	ldr	x1, [x8, #256]
	stp	xzr, xzr, [sp, #16]
Lloh42:
	adrp	x0, "l_jl_sym#trunc#5529.jit"@PAGE
Lloh43:
	add	x0, x0, "l_jl_sym#trunc#5529.jit"@PAGEOFF
	mov	x2, x23
	bl	_j_throw_inexacterror_5527
LBB0_24:                                ; %L95
Lloh44:
	adrp	x8, _jl_small_typeof@GOTPAGE
Lloh45:
	ldr	x8, [x8, _jl_small_typeof@GOTPAGEOFF]
Lloh46:
	ldr	x1, [x8, #272]
	str	xzr, [sp, #24]
Lloh47:
	adrp	x0, "l_jl_sym#convert#5525.jit"@PAGE
Lloh48:
	add	x0, x0, "l_jl_sym#convert#5525.jit"@PAGEOFF
	mov	x2, x25
	bl	_j_throw_inexacterror_5524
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
                                        ; -- End function
	.section	__TEXT,__cstring,cstring_literals
"l__j_str_typeassert#1":                ; @"_j_str_typeassert#1"
	.asciz	"typeassert"

.set "l_jl_global#5526.jit", 4444242464
.set "l_jl_global#5521.jit", 4444242944
.set "l_jl_sym#convert#5525.jit", 4444519888
.set "l_jl_sym#trunc#5529.jit", 4444709848
.set l_jlplt_jl_get_field_offset_5523_got.jit, 4447587876
.subsections_via_symbols

	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__drain!_5574"           ; -- Begin function julia__drain!_5574
	.p2align	2
"_julia__drain!_5574":                  ; @"julia__drain!_5574"
; Function Signature: _drain!(Redstone.SignalTable{NamedTuple{(:var"Core.Float64",), Tuple{Array{Float64, 1}}}}, Redstone.Writer{Redstone.Batch{NTuple{300, Float64}, NTuple{300, Bool}}, NTuple{300, Redstone.CellAddr{Float64, 1}}}, Redstone.RunTrace, Int64)
; %bb.0:                                ; %top
	;DEBUG_VALUE: _drain!:table <- [$x0+0]
	;DEBUG_VALUE: _drain!:writer <- [$x1+0]
	;DEBUG_VALUE: _drain!:trc <- [$x3+0]
	;DEBUG_VALUE: _drain!:writer_index <- $x4
	;DEBUG_VALUE: _drain!:writer_index <- $x4
	;DEBUG_VALUE: _drain!:trc <- [$x3+0]
	;DEBUG_VALUE: _drain!:table <- [$x0+0]
	;DEBUG_VALUE: _drain!:writer <- [$x1+0]
	stp	x24, x23, [sp, #-64]!           ; 16-byte Folded Spill
	stp	x22, x21, [sp, #16]             ; 16-byte Folded Spill
	stp	x20, x19, [sp, #32]             ; 16-byte Folded Spill
	stp	x29, x30, [sp, #48]             ; 16-byte Folded Spill
	add	x29, sp, #48
	sub	sp, sp, #2704
	str	xzr, [sp]
	ldr	x23, [x2, #16]
	mov	w8, #2                          ; =0x2
	mov	w9, #1                          ; =0x1
	casab	w9, w8, [x23]
	cmp	w9, #1
	b.ne	LBB0_2
; %bb.1:                                ; %L9
	mov	x20, x4
	;DEBUG_VALUE: _drain!:writer_index <- $x20
	mov	x21, x3
	;DEBUG_VALUE: _drain!:trc <- [$x21+0]
	mov	x19, x1
	;DEBUG_VALUE: _drain!:writer <- [$x19+0]
	mov	x22, x0
	mov	x0, sp
	add	x1, x23, #8
	mov	w2, #2704                       ; =0xa90
	bl	_memcpy
	stlrb	wzr, [x23]
	mov	x2, sp
	mov	x0, x21
	mov	x1, x20
	bl	"_j__record!_5576"
	add	x1, x19, #16
	mov	x2, sp
	mov	x0, x22
	bl	"_j__apply!_5577"
	mov	w0, #1                          ; =0x1
	b	LBB0_3
LBB0_2:
	mov	w0, #0                          ; =0x0
LBB0_3:                                 ; %common.ret
	add	sp, sp, #2704
	ldp	x29, x30, [sp, #48]             ; 16-byte Folded Reload
	ldp	x20, x19, [sp, #32]             ; 16-byte Folded Reload
	ldp	x22, x21, [sp, #16]             ; 16-byte Folded Reload
	ldp	x24, x23, [sp], #64             ; 16-byte Folded Reload
	ret
                                        ; -- End function
.subsections_via_symbols

	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__drain!_5564"           ; -- Begin function julia__drain!_5564
	.p2align	2
"_julia__drain!_5564":                  ; @"julia__drain!_5564"
; Function Signature: _drain!(Redstone.SignalTable{NamedTuple{(:var"Core.Bool", :var"Core.Float64", :var"Core.Int64"), Tuple{Array{Bool, 1}, Array{Float64, 1}, Array{Int64, 1}}}}, Redstone.Writer{Redstone.Batch{Tuple{Float64, StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}, Int64, Bool}, NTuple{4, Bool}}, Tuple{Redstone.CellAddr{Float64, 1}, Redstone.CellAddr{StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}, 1}, Redstone.CellAddr{Int64, 1}, Redstone.CellAddr{Bool, 1}}}, Redstone.RunTrace, Int64)
; %bb.0:                                ; %top
	;DEBUG_VALUE: _drain!:table <- [$x0+0]
	;DEBUG_VALUE: _drain!:writer <- [$x1+0]
	;DEBUG_VALUE: _drain!:trc <- [$x3+0]
	;DEBUG_VALUE: _drain!:trc <- [$x3+0]
	;DEBUG_VALUE: _drain!:writer_index <- $x4
	;DEBUG_VALUE: _drain!:writer_index <- $x4
	;DEBUG_VALUE: _drain!:writer <- [$x1+0]
	;DEBUG_VALUE: _drain!:table <- [$x0+0]
	sub	sp, sp, #96
	stp	x20, x19, [sp, #64]             ; 16-byte Folded Spill
	stp	x29, x30, [sp, #80]             ; 16-byte Folded Spill
	add	x29, sp, #80
	ldr	x8, [x2, #16]
	mov	w9, #2                          ; =0x2
	mov	w10, #1                         ; =0x1
	casab	w10, w9, [x8]
	cmp	w10, #1
	b.ne	LBB0_6
; %bb.1:                                ; %L9
	mov	x19, x1
	;DEBUG_VALUE: _drain!:writer <- [$x19+0]
	mov	x20, x0
	;DEBUG_VALUE: _drain!:table <- [$x20+0]
	ldur	q0, [x8, #8]
	ldur	q1, [x8, #24]
	stp	q0, q1, [sp]
	ldur	q0, [x8, #40]
	str	q0, [sp, #32]
	ldr	x9, [x8, #56]
	str	x9, [sp, #48]
	stlrb	wzr, [x8]
	mov	x2, sp
	mov	x0, x3
	mov	x1, x4
	bl	"_j__record!_5566"
	ldrb	w8, [sp, #48]
	tbnz	w8, #0, LBB0_7
; %bb.2:                                ; %L59
	ldrb	w8, [sp, #49]
	tbnz	w8, #0, LBB0_8
LBB0_3:                                 ; %L142
	ldrb	w8, [sp, #50]
	tbnz	w8, #0, LBB0_9
LBB0_4:                                 ; %L177
	ldrb	w8, [sp, #51]
	tbz	w8, #0, LBB0_10
LBB0_5:                                 ; %L181
	ldr	x8, [x20]
	ldr	x9, [x19, #40]
	ldr	x8, [x8]
	ldrb	w10, [sp, #40]
	strb	w10, [x8, x9]
	mov	w0, #1                          ; =0x1
	b	LBB0_11
LBB0_6:
	mov	w0, #0                          ; =0x0
	b	LBB0_11
LBB0_7:                                 ; %L28
	ldr	x8, [x20, #8]
	ldr	x9, [x19, #16]
	ldr	x8, [x8]
	ldr	x10, [sp]
	str	x10, [x8, x9, lsl #3]
	ldrb	w8, [sp, #49]
	tbz	w8, #0, LBB0_3
LBB0_8:                                 ; %L63
	ldr	x8, [x20, #8]
	ldr	x9, [x19, #24]
	ldr	x8, [x8]
	add	x8, x8, x9, lsl #3
	ldur	q0, [sp, #8]
	str	q0, [x8]
	ldr	x9, [sp, #24]
	str	x9, [x8, #16]
	ldrb	w8, [sp, #50]
	tbz	w8, #0, LBB0_4
LBB0_9:                                 ; %L146
	ldr	x8, [x20, #16]
	ldr	x9, [x19, #32]
	ldr	x8, [x8]
	ldr	x10, [sp, #32]
	str	x10, [x8, x9, lsl #3]
	ldrb	w8, [sp, #51]
	tbnz	w8, #0, LBB0_5
LBB0_10:
	mov	w0, #1                          ; =0x1
LBB0_11:                                ; %common.ret
	ldp	x29, x30, [sp, #80]             ; 16-byte Folded Reload
	ldp	x20, x19, [sp, #64]             ; 16-byte Folded Reload
	add	sp, sp, #96
	ret
                                        ; -- End function
.subsections_via_symbols

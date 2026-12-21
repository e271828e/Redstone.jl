	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__discard_staged!_5680"  ; -- Begin function julia__discard_staged!_5680
	.p2align	2
"_julia__discard_staged!_5680":         ; @"julia__discard_staged!_5680"
; Function Signature: _discard_staged!(Redstone.Writer{Redstone.Batch{NTuple{300, Float64}, NTuple{300, Bool}}, NTuple{300, Redstone.CellAddr{Float64, 1}}}, Redstone.DiagCell, Int64)
; %bb.0:                                ; %top
	stp	x28, x27, [sp, #-96]!           ; 16-byte Folded Spill
	stp	x26, x25, [sp, #16]             ; 16-byte Folded Spill
	stp	x24, x23, [sp, #32]             ; 16-byte Folded Spill
	stp	x22, x21, [sp, #48]             ; 16-byte Folded Spill
	stp	x20, x19, [sp, #64]             ; 16-byte Folded Spill
	stp	x29, x30, [sp, #80]             ; 16-byte Folded Spill
	add	x29, sp, #80
	sub	sp, sp, #1, lsl #12             ; =4096
	str	xzr, [sp]
	sub	sp, sp, #1, lsl #12             ; =4096
	str	xzr, [sp], #-32
	mov	x20, x3
	;DEBUG_VALUE: _discard_staged!:frame <- $x20
	mov	x19, x2
	;DEBUG_VALUE: _discard_staged!:cell <- [$x19+0]
	mov	x22, x1
	mov	x23, x0
	;DEBUG_VALUE: _discard_staged!:writer <- [$x23+0]
	sub	x24, x29, #128
	;DEBUG_VALUE: _discard_staged!:frame <- $x3
	;DEBUG_VALUE: _discard_staged!:cell <- [$x2+0]
	;DEBUG_VALUE: _discard_staged!:writer <- [$x0+0]
	movi.2d	v0, #0000000000000000
	str	q0, [x24, #32]
	str	q0, [x24, #16]
	str	q0, [x24]
	mov	x8, #34408                      ; =0x8668
	movk	x8, #1054, lsl #16
	movk	x8, #1, lsl #32
	add	x0, x8, #36
	blr	x8
	mov	x21, x0
	mov	w8, #16                         ; =0x10
	stur	x8, [x29, #-128]
	ldr	x8, [x0]
	stur	x8, [x29, #-120]
	str	x24, [x0]
	ldr	x25, [x22, #16]
	mov	w8, #2                          ; =0x2
	mov	w9, #1                          ; =0x1
	casab	w9, w8, [x25]
	cmp	w9, #1
	b.ne	LBB0_2
; %bb.1:                                ; %L9
	add	x26, sp, #1, lsl #12            ; =4096
	add	x26, x26, #1376
	add	x0, sp, #1, lsl #12             ; =4096
	add	x0, x0, #1376
	add	x1, x25, #8
	mov	w2, #2704                       ; =0xa90
	bl	_memcpy
	stlrb	wzr, [x25]
	add	x27, sp, #24
	add	x0, sp, #24
	mov	x1, x23
	mov	w2, #5120                       ; =0x1400
	bl	_memcpy
	mov	w8, #5128                       ; =0x1408
	mov	w23, #300                       ; =0x12c
	add	x0, x27, x8
	add	x1, x26, #2400
	mov	w2, #300                        ; =0x12c
	bl	_memcpy
	mov	w8, #1                          ; =0x1
	str	x8, [sp, #5456]
	str	x23, [sp, #5464]
	ldr	q0, [x22]
	str	q0, [x24, #16]
	stur	x25, [x29, #-96]
	add	x0, sp, #24
	add	x1, x24, #16
	bl	_j__collect_5682
	str	x20, [sp, #16]
	stur	x0, [x29, #-88]
	add	x1, sp, #8
	add	x2, x24, #40
	mov	x0, x19
	bl	"_j_report_cell!_5683"
LBB0_2:                                 ; %L31
	ldur	x8, [x29, #-120]
	str	x8, [x21]
	add	sp, sp, #2, lsl #12             ; =8192
	add	sp, sp, #32
	ldp	x29, x30, [sp, #80]             ; 16-byte Folded Reload
	ldp	x20, x19, [sp, #64]             ; 16-byte Folded Reload
	ldp	x22, x21, [sp, #48]             ; 16-byte Folded Reload
	ldp	x24, x23, [sp, #32]             ; 16-byte Folded Reload
	ldp	x26, x25, [sp, #16]             ; 16-byte Folded Reload
	ldp	x28, x27, [sp], #96             ; 16-byte Folded Reload
	ret
                                        ; -- End function
.subsections_via_symbols

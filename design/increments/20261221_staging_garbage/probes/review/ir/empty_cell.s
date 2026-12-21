; WARNING: This code may not match what actually runs.
	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__empty_cell!_5753"      ; -- Begin function julia__empty_cell!_5753
	.p2align	2
"_julia__empty_cell!_5753":             ; @"julia__empty_cell!_5753"
; Function Signature: _empty_cell!(Redstone.StagingCell{B} where B)
; %bb.0:                                ; %top
	;DEBUG_VALUE: _empty_cell!:cell <- [$x0+0]
	;DEBUG_VALUE: _empty_cell!:cell <- [$x0+0]
	ldrb	w8, [x0]
	cbz	w8, LBB0_7
; %bb.1:                                ; %L8.preheader
	stp	x20, x19, [sp, #-32]!           ; 16-byte Folded Spill
	stp	x29, x30, [sp, #16]             ; 16-byte Folded Spill
	add	x29, sp, #16
	mov	x19, x0
	;DEBUG_VALUE: _empty_cell!:cell <- [$x19+0]
	mov	w20, #2                         ; =0x2
	b	LBB0_3
LBB0_2:                                 ; %L15
                                        ;   in Loop: Header=BB0_3 Depth=1
	bl	_j_yield_5755
	ldrb	w8, [x19]
	cbz	w8, LBB0_6
LBB0_3:                                 ; %L8
                                        ; =>This Inner Loop Header: Depth=1
	cmp	w8, #1
	b.ne	LBB0_2
; %bb.4:                                ; %L10
                                        ;   in Loop: Header=BB0_3 Depth=1
	casab	w8, w20, [x19]
	cmp	w8, #1
	b.ne	LBB0_2
; %bb.5:                                ; %L19
	stlrb	wzr, [x19]
LBB0_6:
	ldp	x29, x30, [sp, #16]             ; 16-byte Folded Reload
	ldp	x20, x19, [sp], #32             ; 16-byte Folded Reload
LBB0_7:                                 ; %L24
	ret
                                        ; -- End function
.subsections_via_symbols

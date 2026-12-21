; WARNING: This code may not match what actually runs.
	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__wait_busy!_5787"       ; -- Begin function julia__wait_busy!_5787
	.p2align	2
"_julia__wait_busy!_5787":              ; @"julia__wait_busy!_5787"
; Function Signature: _wait_busy!(Redstone.StagingCell{B} where B)
; %bb.0:                                ; %top
	;DEBUG_VALUE: _wait_busy!:cell <- [$x0+0]
	stp	x20, x19, [sp, #-32]!           ; 16-byte Folded Spill
	stp	x29, x30, [sp, #16]             ; 16-byte Folded Spill
	add	x29, sp, #16
	mov	x19, x0
	;DEBUG_VALUE: _wait_busy!:cell <- [$x19+0]
	mov	w20, #2                         ; =0x2
	b	LBB0_2
LBB0_1:                                 ; %L14
                                        ;   in Loop: Header=BB0_2 Depth=1
	bl	_j_yield_5789
LBB0_2:                                 ; %L4
                                        ; =>This Inner Loop Header: Depth=1
	ldrb	w0, [x19]
	cmp	w0, #2
	b.eq	LBB0_1
; %bb.3:                                ; %L9
                                        ;   in Loop: Header=BB0_2 Depth=1
	mov	x8, x0
	casab	w8, w20, [x19]
	cmp	w8, w0
	b.ne	LBB0_1
; %bb.4:                                ; %L12
	ldp	x29, x30, [sp, #16]             ; 16-byte Folded Reload
	ldp	x20, x19, [sp], #32             ; 16-byte Folded Reload
	ret
                                        ; -- End function
.subsections_via_symbols

; WARNING: This code may not match what actually runs.
	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__wait_pending!_5821"    ; -- Begin function julia__wait_pending!_5821
	.p2align	2
"_julia__wait_pending!_5821":           ; @"julia__wait_pending!_5821"
; Function Signature: _wait_pending!(Redstone.StagingCell{B} where B)
; %bb.0:                                ; %top
	;DEBUG_VALUE: _wait_pending!:cell <- [$x0+0]
	;DEBUG_VALUE: _wait_pending!:cell <- [$x0+0]
	ldrb	w8, [x0]
	cbz	w8, LBB0_7
; %bb.1:
	stp	x20, x19, [sp, #-32]!           ; 16-byte Folded Spill
	stp	x29, x30, [sp, #16]             ; 16-byte Folded Spill
	add	x29, sp, #16
	mov	x19, x0
	;DEBUG_VALUE: _wait_pending!:cell <- [$x19+0]
	mov	w20, #2                         ; =0x2
	b	LBB0_3
LBB0_2:                                 ; %L16
                                        ;   in Loop: Header=BB0_3 Depth=1
	bl	_j_yield_5823
	ldrb	w8, [x19]
	cbz	w8, LBB0_5
LBB0_3:                                 ; %L9
                                        ; =>This Inner Loop Header: Depth=1
	cmp	w8, #1
	b.ne	LBB0_2
; %bb.4:                                ; %L11
                                        ;   in Loop: Header=BB0_3 Depth=1
	mov	w0, #1                          ; =0x1
	casab	w8, w20, [x19]
	cmp	w8, #1
	b.ne	LBB0_2
	b	LBB0_6
LBB0_5:
	mov	w0, #0                          ; =0x0
LBB0_6:
	ldp	x29, x30, [sp, #16]             ; 16-byte Folded Reload
	ldp	x20, x19, [sp], #32             ; 16-byte Folded Reload
	ret
LBB0_7:
	mov	w0, #0                          ; =0x0
	ret
                                        ; -- End function
.subsections_via_symbols

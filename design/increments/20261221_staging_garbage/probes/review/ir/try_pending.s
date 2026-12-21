; WARNING: This code may not match what actually runs.
	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__try_pending!_5854"     ; -- Begin function julia__try_pending!_5854
	.p2align	2
"_julia__try_pending!_5854":            ; @"julia__try_pending!_5854"
; Function Signature: _try_pending!(Redstone.StagingCell{B} where B)
; %bb.0:                                ; %top
	;DEBUG_VALUE: _try_pending!:cell <- [$x0+0]
	;DEBUG_VALUE: _try_pending!:cell <- [$x0+0]
	stp	x29, x30, [sp, #-16]!           ; 16-byte Folded Spill
	mov	x29, sp
	mov	w8, #2                          ; =0x2
	mov	w9, #1                          ; =0x1
	casab	w9, w8, [x0]
	cmp	w9, #1
	cset	w0, eq
	ldp	x29, x30, [sp], #16             ; 16-byte Folded Reload
	ret
                                        ; -- End function
.subsections_via_symbols

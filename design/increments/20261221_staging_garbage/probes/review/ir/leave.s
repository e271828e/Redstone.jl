; WARNING: This code may not match what actually runs.
	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__leave!_5886"           ; -- Begin function julia__leave!_5886
	.p2align	2
"_julia__leave!_5886":                  ; @"julia__leave!_5886"
; Function Signature: _leave!(Redstone.StagingCell{B} where B, UInt8)
; %bb.0:                                ; %top
	;DEBUG_VALUE: _leave!:cell <- [$x0+0]
	;DEBUG_VALUE: _leave!:cell <- [$x0+0]
	;DEBUG_VALUE: _leave!:state <- $w1
	;DEBUG_VALUE: _leave!:state <- $w1
	stp	x29, x30, [sp, #-16]!           ; 16-byte Folded Spill
	mov	x29, sp
	stlrb	w1, [x0]
	ldp	x29, x30, [sp], #16             ; 16-byte Folded Reload
	ret
                                        ; -- End function
.subsections_via_symbols

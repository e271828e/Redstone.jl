; WARNING: This code may not match what actually runs.
	.build_version macos, 18, 0
	.section	__TEXT,__text,regular,pure_instructions
	.globl	"_julia__copy_slot!_5609"       ; -- Begin function julia__copy_slot!_5609
	.p2align	2
"_julia__copy_slot!_5609":              ; @"julia__copy_slot!_5609"
; Function Signature: _copy_slot!(Redstone.StagingCell{B} where B, Int64, Int64, Ptr{UInt8}, UInt64)
; %bb.0:                                ; %top
	;DEBUG_VALUE: _copy_slot!:cell <- [$x0+0]
	;DEBUG_VALUE: _copy_slot!:bit_at <- $x1
	;DEBUG_VALUE: _copy_slot!:value_at <- $x2
	;DEBUG_VALUE: _copy_slot!:destination <- $x3
	;DEBUG_VALUE: _copy_slot!:value_size <- $x4
	;DEBUG_VALUE: _copy_slot!:value_size <- $x4
	;DEBUG_VALUE: _copy_slot!:destination <- $x3
	;DEBUG_VALUE: _copy_slot!:value_at <- $x2
	;DEBUG_VALUE: _copy_slot!:bit_at <- $x1
	;DEBUG_VALUE: _copy_slot!:cell <- [$x0+0]
	ldrb	w8, [x0]
	cbz	w8, LBB0_10
; %bb.1:                                ; %L9.preheader
	stp	x24, x23, [sp, #-64]!           ; 16-byte Folded Spill
	stp	x22, x21, [sp, #16]             ; 16-byte Folded Spill
	stp	x20, x19, [sp, #32]             ; 16-byte Folded Spill
	stp	x29, x30, [sp, #48]             ; 16-byte Folded Spill
	add	x29, sp, #48
	mov	x20, x4
	;DEBUG_VALUE: _copy_slot!:value_size <- $x20
	mov	x21, x3
	;DEBUG_VALUE: _copy_slot!:destination <- $x21
	mov	x22, x2
	;DEBUG_VALUE: _copy_slot!:value_at <- $x22
	mov	x23, x1
	;DEBUG_VALUE: _copy_slot!:bit_at <- $x23
	mov	x19, x0
	;DEBUG_VALUE: _copy_slot!:cell <- [$x19+0]
	mov	w24, #2                         ; =0x2
	b	LBB0_3
LBB0_2:                                 ; %L16
                                        ;   in Loop: Header=BB0_3 Depth=1
	bl	_j_yield_5611
	ldrb	w8, [x19]
	cbz	w8, LBB0_8
LBB0_3:                                 ; %L9
                                        ; =>This Inner Loop Header: Depth=1
	cmp	w8, #1
	b.ne	LBB0_2
; %bb.4:                                ; %L11
                                        ;   in Loop: Header=BB0_3 Depth=1
	casab	w8, w24, [x19]
	cmp	w8, #1
	b.ne	LBB0_2
; %bb.5:                                ; %L20
	ldrb	w23, [x19, x23]
	cmp	w23, #0
	ccmp	x21, #0, #4, ne
	b.eq	LBB0_7
; %bb.6:                                ; %L33
	add	x1, x19, x22
	mov	x0, x21
	mov	x2, x20
	bl	_memmove
LBB0_7:                                 ; %L40
	cmp	w23, #0
	cset	w0, ne
	mov	w8, #1                          ; =0x1
	stlrb	w8, [x19]
	b	LBB0_9
LBB0_8:
	mov	w0, #0                          ; =0x0
LBB0_9:
	ldp	x29, x30, [sp, #48]             ; 16-byte Folded Reload
	ldp	x20, x19, [sp, #32]             ; 16-byte Folded Reload
	ldp	x22, x21, [sp, #16]             ; 16-byte Folded Reload
	ldp	x24, x23, [sp], #64             ; 16-byte Folded Reload
	ret
LBB0_10:
	mov	w0, #0                          ; =0x0
	ret
                                        ; -- End function
.subsections_via_symbols

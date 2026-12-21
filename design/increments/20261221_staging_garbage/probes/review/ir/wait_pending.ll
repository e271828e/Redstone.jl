; WARNING: This code may not match what actually runs.
; Function Signature: _wait_pending!(Redstone.StagingCell{B} where B)
define range(i8 0, 2) i8 @"julia__wait_pending!_5807"(ptr noundef nonnull %"cell::<unknown type>") local_unnamed_addr #0 {
top:
  %atomic_pointerref2 = load atomic i8, ptr %"cell::<unknown type>" monotonic, align 1
  %.not3 = icmp eq i8 %atomic_pointerref2, 0
  br i1 %.not3, label %common.ret, label %L9

common.ret:                                       ; preds = %L16, %L11, %top
  %common.ret.op = phi i8 [ 0, %top ], [ 1, %L11 ], [ 0, %L16 ]
  ret i8 %common.ret.op

L9:                                               ; preds = %L16, %top
  %atomic_pointerref4 = phi i8 [ %atomic_pointerref, %L16 ], [ %atomic_pointerref2, %top ]
  %.not1 = icmp eq i8 %atomic_pointerref4, 1
  br i1 %.not1, label %L11, label %L16

L11:                                              ; preds = %L9
  %0 = cmpxchg ptr %"cell::<unknown type>", i8 1, i8 2 acquire monotonic, align 1
  %1 = extractvalue { i8, i1 } %0, 1
  br i1 %1, label %common.ret, label %L16

L16:                                              ; preds = %L11, %L9
  %2 = call nonnull ptr @j_yield_5809()
  %atomic_pointerref = load atomic i8, ptr %"cell::<unknown type>" monotonic, align 1
  %.not = icmp eq i8 %atomic_pointerref, 0
  br i1 %.not, label %common.ret, label %L9
}

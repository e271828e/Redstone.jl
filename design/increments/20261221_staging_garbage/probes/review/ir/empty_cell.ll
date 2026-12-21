; WARNING: This code may not match what actually runs.
; Function Signature: _empty_cell!(Redstone.StagingCell{B} where B)
define void @"julia__empty_cell!_5739"(ptr noundef nonnull %"cell::<unknown type>") local_unnamed_addr #0 {
top:
  %atomic_pointerref2 = load atomic i8, ptr %"cell::<unknown type>" monotonic, align 1
  %.not3 = icmp eq i8 %atomic_pointerref2, 0
  br i1 %.not3, label %L24, label %L8

L8:                                               ; preds = %L15, %top
  %atomic_pointerref4 = phi i8 [ %atomic_pointerref, %L15 ], [ %atomic_pointerref2, %top ]
  %.not1 = icmp eq i8 %atomic_pointerref4, 1
  br i1 %.not1, label %L10, label %L15

L10:                                              ; preds = %L8
  %0 = cmpxchg ptr %"cell::<unknown type>", i8 1, i8 2 acquire monotonic, align 1
  %1 = extractvalue { i8, i1 } %0, 1
  br i1 %1, label %L19, label %L15

L15:                                              ; preds = %L10, %L8
  %2 = call nonnull ptr @j_yield_5741()
  %atomic_pointerref = load atomic i8, ptr %"cell::<unknown type>" monotonic, align 1
  %.not = icmp eq i8 %atomic_pointerref, 0
  br i1 %.not, label %L24, label %L8

L19:                                              ; preds = %L10
  store atomic i8 0, ptr %"cell::<unknown type>" release, align 1
  br label %L24

L24:                                              ; preds = %L19, %L15, %top
  ret void
}

; WARNING: This code may not match what actually runs.
; Function Signature: _wait_busy!(Redstone.StagingCell{B} where B)
define range(i8 3, 2) i8 @"julia__wait_busy!_5773"(ptr noundef nonnull %"cell::<unknown type>") local_unnamed_addr #0 {
top:
  br label %L4

L4:                                               ; preds = %L14, %top
  %atomic_pointerref = load atomic i8, ptr %"cell::<unknown type>" monotonic, align 1
  %0 = icmp eq i8 %atomic_pointerref, 2
  br i1 %0, label %L14, label %L9

L9:                                               ; preds = %L4
  %1 = cmpxchg ptr %"cell::<unknown type>", i8 %atomic_pointerref, i8 2 acquire monotonic, align 1
  %2 = extractvalue { i8, i1 } %1, 1
  br i1 %2, label %L12, label %L14

L12:                                              ; preds = %L9
  ret i8 %atomic_pointerref

L14:                                              ; preds = %L9, %L4
  %3 = call nonnull ptr @j_yield_5775()
  br label %L4
}

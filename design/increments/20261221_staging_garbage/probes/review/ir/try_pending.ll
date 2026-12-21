; WARNING: This code may not match what actually runs.
; Function Signature: _try_pending!(Redstone.StagingCell{B} where B)
define range(i8 0, 2) i8 @"julia__try_pending!_5841"(ptr noundef nonnull %"cell::<unknown type>") local_unnamed_addr #0 {
top:
  %0 = cmpxchg ptr %"cell::<unknown type>", i8 1, i8 2 acquire monotonic, align 1
  %1 = extractvalue { i8, i1 } %0, 1
  %2 = zext i1 %1 to i8
  ret i8 %2
}

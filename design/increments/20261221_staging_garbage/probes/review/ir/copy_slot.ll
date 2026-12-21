; WARNING: This code may not match what actually runs.
; Function Signature: _copy_slot!(Redstone.StagingCell{B} where B, Int64, Int64, Ptr{UInt8}, UInt64)
define range(i8 0, 2) i8 @"julia__copy_slot!_5595"(ptr noundef nonnull %"cell::<unknown type>", i64 signext %"bit_at::Int64", i64 signext %"value_at::Int64", ptr %"destination::Ptr", i64 zeroext %"value_size::UInt64") local_unnamed_addr #0 {
top:
  %atomic_pointerref2 = load atomic i8, ptr %"cell::<unknown type>" monotonic, align 1
  %.not3 = icmp eq i8 %atomic_pointerref2, 0
  br i1 %.not3, label %common.ret, label %L9

L9:                                               ; preds = %L16, %top
  %atomic_pointerref4 = phi i8 [ %atomic_pointerref, %L16 ], [ %atomic_pointerref2, %top ]
  %.not1 = icmp eq i8 %atomic_pointerref4, 1
  br i1 %.not1, label %L11, label %L16

L11:                                              ; preds = %L9
  %0 = cmpxchg ptr %"cell::<unknown type>", i8 1, i8 2 acquire monotonic, align 1
  %1 = extractvalue { i8, i1 } %0, 1
  br i1 %1, label %L20, label %L16

L16:                                              ; preds = %L11, %L9
  %2 = call nonnull ptr @j_yield_5597()
  %atomic_pointerref = load atomic i8, ptr %"cell::<unknown type>" monotonic, align 1
  %.not = icmp eq i8 %atomic_pointerref, 0
  br i1 %.not, label %common.ret, label %L9

L20:                                              ; preds = %L11
  %3 = getelementptr i8, ptr %"cell::<unknown type>", i64 %"bit_at::Int64"
  %pointerref = load i8, ptr %3, align 1
  %4 = icmp ne i8 %pointerref, 0
  %5 = icmp ne ptr %"destination::Ptr", null
  %or.cond.not = select i1 %4, i1 %5, i1 false
  br i1 %or.cond.not, label %L33, label %L40

L33:                                              ; preds = %L20
  %6 = getelementptr i8, ptr %"cell::<unknown type>", i64 %"value_at::Int64"
  call void @llvm.memmove.p0.p0.i64(ptr nonnull align 1 %"destination::Ptr", ptr align 1 %6, i64 %"value_size::UInt64", i1 false)
  br label %L40

common.ret:                                       ; preds = %L40, %L16, %top
  %common.ret.op = phi i8 [ %7, %L40 ], [ 0, %top ], [ 0, %L16 ]
  ret i8 %common.ret.op

L40:                                              ; preds = %L33, %L20
  store atomic i8 1, ptr %"cell::<unknown type>" release, align 1
  %7 = zext i1 %4 to i8
  br label %common.ret
}

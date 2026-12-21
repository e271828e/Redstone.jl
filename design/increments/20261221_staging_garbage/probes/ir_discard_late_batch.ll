; Function Signature: _discard_late_batch!(Redstone.Writer{Redstone.Batch{Tuple{Float64, Float64, StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}, Float64}, NTuple{4, Bool}}, Tuple{Redstone.CellAddr{Float64, 1}, Redstone.CellAddr{Float64, 1}, Redstone.CellAddr{StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}, 1}, Redstone.CellAddr{Float64, 1}}}, Redstone.DiagCell, Int64)
define void @"julia__discard_late_batch!_5851"(ptr nocapture noundef nonnull readonly align 8 dereferenceable(112) %"writer::Writer", ptr nocapture noundef nonnull readonly align 8 dereferenceable(24) %.roots.writer, ptr noundef nonnull align 8 dereferenceable(152) %"cell::DiagCell", i64 signext %"frame::Int64") local_unnamed_addr #0 {
top:
  %gcframe1 = alloca [7 x ptr], align 16
  call void @llvm.memset.p0.i64(ptr align 16 %gcframe1, i8 0, i64 56, i1 true)
  %"new::Generator" = alloca [17 x i64], align 8
  %"new::ReplayDiscardedStaging" = alloca [2 x i64], align 8
  %pgcstack = call ptr inttoptr (i64 4310730344 to ptr)(i64 4310730380) #11
  store i64 20, ptr %gcframe1, align 8
  %task.gcstack = load ptr, ptr %pgcstack, align 8
  %frame.prev = getelementptr inbounds nuw i8, ptr %gcframe1, i64 8
  store ptr %task.gcstack, ptr %frame.prev, align 8
  store ptr %gcframe1, ptr %pgcstack, align 8
  %0 = getelementptr inbounds nuw i8, ptr %.roots.writer, i64 16
  %1 = load ptr, ptr %0, align 8
  %atomic_pointerref4 = load atomic i8, ptr %1 monotonic, align 1
  %.not5 = icmp eq i8 %atomic_pointerref4, 0
  br i1 %.not5, label %L42, label %L9

L9:                                               ; preds = %L16, %top
  %atomic_pointerref6 = phi i8 [ %atomic_pointerref, %L16 ], [ %atomic_pointerref4, %top ]
  %.not3 = icmp eq i8 %atomic_pointerref6, 1
  br i1 %.not3, label %L11, label %L16

L11:                                              ; preds = %L9
  %2 = cmpxchg ptr %1, i8 1, i8 2 acquire monotonic, align 1
  %3 = extractvalue { i8, i1 } %2, 1
  br i1 %3, label %L20, label %L16

L16:                                              ; preds = %L11, %L9
  %gc_slot_addr_4 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 48
  store ptr %1, ptr %gc_slot_addr_4, align 8
  %4 = call nonnull ptr @j_yield_5855()
  %atomic_pointerref = load atomic i8, ptr %1 monotonic, align 1
  %.not = icmp eq i8 %atomic_pointerref, 0
  br i1 %.not, label %L42, label %L9

L20:                                              ; preds = %L11
  %5 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 40
  %6 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 16
  %pointerref.sroa.1.0..sroa_idx = getelementptr i8, ptr %1, i64 56
  %pointerref.sroa.1.0.copyload = load i32, ptr %pointerref.sroa.1.0..sroa_idx, align 1
  store atomic i8 0, ptr %1 release, align 1
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(104) %"new::Generator", ptr noundef nonnull align 8 dereferenceable(104) %"writer::Writer", i64 104, i1 false)
  %7 = getelementptr inbounds nuw i8, ptr %"new::Generator", i64 112
  store i32 %pointerref.sroa.1.0.copyload, ptr %7, align 8
  %"new::Filter.sroa.22.0..sroa_idx" = getelementptr inbounds nuw i8, ptr %"new::Generator", i64 120
  store <2 x i64> <i64 1, i64 4>, ptr %"new::Filter.sroa.22.0..sroa_idx", align 8
  %8 = load <2 x ptr>, ptr %.roots.writer, align 8
  store <2 x ptr> %8, ptr %6, align 8
  %9 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 32
  store ptr %1, ptr %9, align 8
  %gc_slot_addr_49 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 48
  store ptr %1, ptr %gc_slot_addr_49, align 8
  %10 = call nonnull ptr @j__collect_5853(ptr nocapture nonnull readonly %"new::Generator", ptr nocapture nonnull readonly %6)
  %11 = getelementptr inbounds nuw i8, ptr %"new::ReplayDiscardedStaging", i64 8
  store i64 %"frame::Int64", ptr %11, align 8
  store ptr %10, ptr %5, align 8
  call void @"j_report_cell!_5854"(ptr nonnull %"cell::DiagCell", ptr nocapture nonnull readonly %"new::ReplayDiscardedStaging", ptr nocapture nonnull readonly %5)
  br label %L42

L42:                                              ; preds = %L20, %L16, %top
  %frame.prev14 = load ptr, ptr %frame.prev, align 8
  store ptr %frame.prev14, ptr %pgcstack, align 8
  ret void
}

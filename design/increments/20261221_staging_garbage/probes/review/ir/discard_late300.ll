; Function Signature: _discard_late_batch!(Redstone.Writer{Redstone.Batch{NTuple{300, Float64}, NTuple{300, Bool}}, NTuple{300, Redstone.CellAddr{Float64, 1}}}, Redstone.DiagCell, Int64)
define void @"julia__discard_late_batch!_5701"(ptr nocapture noundef nonnull readonly align 8 dereferenceable(5128) %"writer::Writer", ptr nocapture noundef nonnull readonly align 8 dereferenceable(24) %.roots.writer, ptr noundef nonnull align 8 dereferenceable(152) %"cell::DiagCell", i64 signext %"frame::Int64") local_unnamed_addr #0 {
top:
  %gcframe1 = alloca [7 x ptr], align 16
  call void @llvm.memset.p0.i64(ptr align 16 %gcframe1, i8 0, i64 56, i1 true)
  %pointerref = alloca [338 x i64], align 8
  %"new::Generator" = alloca [681 x i64], align 8
  %"new::ReplayDiscardedStaging" = alloca [2 x i64], align 8
  %pgcstack = call ptr inttoptr (i64 4364076648 to ptr)(i64 4364076684) #11
  store i64 20, ptr %gcframe1, align 8
  %task.gcstack = load ptr, ptr %pgcstack, align 8
  %frame.prev = getelementptr inbounds nuw i8, ptr %gcframe1, i64 8
  store ptr %task.gcstack, ptr %frame.prev, align 8
  store ptr %gcframe1, ptr %pgcstack, align 8
  %0 = getelementptr inbounds nuw i8, ptr %.roots.writer, i64 16
  %1 = load ptr, ptr %0, align 8
  %atomic_pointerref3 = load atomic i8, ptr %1 monotonic, align 1
  %.not4 = icmp eq i8 %atomic_pointerref3, 0
  br i1 %.not4, label %L42, label %L9

L9:                                               ; preds = %L16, %top
  %atomic_pointerref5 = phi i8 [ %atomic_pointerref, %L16 ], [ %atomic_pointerref3, %top ]
  %.not2 = icmp eq i8 %atomic_pointerref5, 1
  br i1 %.not2, label %L11, label %L16

L11:                                              ; preds = %L9
  %2 = cmpxchg ptr %1, i8 1, i8 2 acquire monotonic, align 1
  %3 = extractvalue { i8, i1 } %2, 1
  br i1 %3, label %L20, label %L16

L16:                                              ; preds = %L11, %L9
  %gc_slot_addr_4 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 48
  store ptr %1, ptr %gc_slot_addr_4, align 8
  %4 = call nonnull ptr @j_yield_5705()
  %atomic_pointerref = load atomic i8, ptr %1 monotonic, align 1
  %.not = icmp eq i8 %atomic_pointerref, 0
  br i1 %.not, label %L42, label %L9

L20:                                              ; preds = %L11
  %5 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 24
  %6 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 16
  %7 = getelementptr i8, ptr %1, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(2704) %pointerref, ptr noundef nonnull align 1 dereferenceable(2704) %7, i64 2704, i1 false)
  %pointerref.mask_ptr = getelementptr inbounds nuw i8, ptr %pointerref, i64 2400
  store atomic i8 0, ptr %1 release, align 1
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(5120) %"new::Generator", ptr noundef nonnull align 8 dereferenceable(5120) %"writer::Writer", i64 5120, i1 false)
  %8 = getelementptr inbounds nuw i8, ptr %"new::Generator", i64 5128
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(300) %8, ptr noundef nonnull align 8 dereferenceable(300) %pointerref.mask_ptr, i64 300, i1 false)
  %"new::Filter.sroa.2.0..sroa_idx" = getelementptr inbounds nuw i8, ptr %"new::Generator", i64 5432
  store i64 1, ptr %"new::Filter.sroa.2.0..sroa_idx", align 8
  %"new::Filter.sroa.3.0..sroa_idx" = getelementptr inbounds nuw i8, ptr %"new::Generator", i64 5440
  store i64 300, ptr %"new::Filter.sroa.3.0..sroa_idx", align 8
  %9 = load <2 x ptr>, ptr %.roots.writer, align 8
  store <2 x ptr> %9, ptr %5, align 8
  %10 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 40
  store ptr %1, ptr %10, align 8
  %gc_slot_addr_48 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 48
  store ptr %1, ptr %gc_slot_addr_48, align 8
  %11 = call nonnull ptr @j__collect_5703(ptr nocapture nonnull readonly %"new::Generator", ptr nocapture nonnull readonly %5)
  %12 = getelementptr inbounds nuw i8, ptr %"new::ReplayDiscardedStaging", i64 8
  store i64 %"frame::Int64", ptr %12, align 8
  store ptr %11, ptr %6, align 8
  call void @"j_report_cell!_5704"(ptr nonnull %"cell::DiagCell", ptr nocapture nonnull readonly %"new::ReplayDiscardedStaging", ptr nocapture nonnull readonly %6)
  br label %L42

L42:                                              ; preds = %L20, %L16, %top
  %frame.prev13 = load ptr, ptr %frame.prev, align 8
  store ptr %frame.prev13, ptr %pgcstack, align 8
  ret void
}

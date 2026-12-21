; Function Signature: _discard_staged!(Redstone.Writer{Redstone.Batch{NTuple{300, Float64}, NTuple{300, Bool}}, NTuple{300, Redstone.CellAddr{Float64, 1}}}, Redstone.DiagCell, Int64)
define void @"julia__discard_staged!_5665"(ptr nocapture noundef nonnull readonly align 8 dereferenceable(5128) %"writer::Writer", ptr nocapture noundef nonnull readonly align 8 dereferenceable(24) %.roots.writer, ptr noundef nonnull align 8 dereferenceable(152) %"cell::DiagCell", i64 signext %"frame::Int64") local_unnamed_addr #0 {
top:
  %gcframe1 = alloca [6 x ptr], align 16
  call void @llvm.memset.p0.i64(ptr align 16 %gcframe1, i8 0, i64 48, i1 true)
  %pointerref = alloca [338 x i64], align 8
  %"new::Generator" = alloca [681 x i64], align 8
  %"new::ReplayDiscardedStaging" = alloca [2 x i64], align 8
  %pgcstack = call ptr inttoptr (i64 4364076648 to ptr)(i64 4364076684) #10
  store i64 16, ptr %gcframe1, align 8
  %task.gcstack = load ptr, ptr %pgcstack, align 8
  %frame.prev = getelementptr inbounds nuw i8, ptr %gcframe1, i64 8
  store ptr %task.gcstack, ptr %frame.prev, align 8
  store ptr %gcframe1, ptr %pgcstack, align 8
  %0 = getelementptr inbounds nuw i8, ptr %.roots.writer, i64 16
  %1 = load ptr, ptr %0, align 8
  %2 = cmpxchg ptr %1, i8 1, i8 2 acquire monotonic, align 1
  %3 = extractvalue { i8, i1 } %2, 1
  br i1 %3, label %L9, label %L31

L9:                                               ; preds = %top
  %4 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 40
  %5 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 16
  %6 = getelementptr i8, ptr %1, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(2704) %pointerref, ptr noundef nonnull align 1 dereferenceable(2704) %6, i64 2704, i1 false)
  %pointerref.mask_ptr = getelementptr inbounds nuw i8, ptr %pointerref, i64 2400
  store atomic i8 0, ptr %1 release, align 1
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(5120) %"new::Generator", ptr noundef nonnull align 8 dereferenceable(5120) %"writer::Writer", i64 5120, i1 false)
  %7 = getelementptr inbounds nuw i8, ptr %"new::Generator", i64 5128
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(300) %7, ptr noundef nonnull align 8 dereferenceable(300) %pointerref.mask_ptr, i64 300, i1 false)
  %"new::Filter.sroa.2.0..sroa_idx" = getelementptr inbounds nuw i8, ptr %"new::Generator", i64 5432
  store i64 1, ptr %"new::Filter.sroa.2.0..sroa_idx", align 8
  %"new::Filter.sroa.3.0..sroa_idx" = getelementptr inbounds nuw i8, ptr %"new::Generator", i64 5440
  store i64 300, ptr %"new::Filter.sroa.3.0..sroa_idx", align 8
  %8 = load <2 x ptr>, ptr %.roots.writer, align 8
  store <2 x ptr> %8, ptr %5, align 8
  %9 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 32
  store ptr %1, ptr %9, align 8
  %10 = call nonnull ptr @j__collect_5667(ptr nocapture nonnull readonly %"new::Generator", ptr nocapture nonnull readonly %5)
  %11 = getelementptr inbounds nuw i8, ptr %"new::ReplayDiscardedStaging", i64 8
  store i64 %"frame::Int64", ptr %11, align 8
  store ptr %10, ptr %4, align 8
  call void @"j_report_cell!_5668"(ptr nonnull %"cell::DiagCell", ptr nocapture nonnull readonly %"new::ReplayDiscardedStaging", ptr nocapture nonnull readonly %4)
  br label %L31

L31:                                              ; preds = %L9, %top
  %frame.prev4 = load ptr, ptr %frame.prev, align 8
  store ptr %frame.prev4, ptr %pgcstack, align 8
  ret void
}

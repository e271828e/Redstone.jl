; Function Signature: _drain!(Redstone.SignalTable{NamedTuple{(:var"Core.Float64",), Tuple{Array{Float64, 1}}}}, Redstone.Writer{Redstone.Batch{NTuple{300, Float64}, NTuple{300, Bool}}, NTuple{300, Redstone.CellAddr{Float64, 1}}}, Redstone.RunTrace, Int64)
define range(i8 0, 2) i8 @"julia__drain!_5570"(ptr nocapture noundef nonnull readonly align 8 dereferenceable(8) %"table::SignalTable", ptr nocapture noundef nonnull readonly align 8 dereferenceable(5128) %"writer::Writer", ptr nocapture noundef nonnull readonly align 8 dereferenceable(24) %.roots.writer, ptr noundef nonnull align 8 dereferenceable(48) %"trc::RunTrace", i64 signext %"writer_index::Int64") local_unnamed_addr #0 {
top:
  %pointerref = alloca [338 x i64], align 8
  %0 = getelementptr inbounds nuw i8, ptr %.roots.writer, i64 16
  %1 = load ptr, ptr %0, align 8
  %2 = cmpxchg ptr %1, i8 1, i8 2 acquire monotonic, align 1
  %3 = extractvalue { i8, i1 } %2, 1
  br i1 %3, label %L9, label %common.ret

common.ret:                                       ; preds = %L9, %top
  %common.ret.op = phi i8 [ 1, %L9 ], [ 0, %top ]
  ret i8 %common.ret.op

L9:                                               ; preds = %top
  %4 = getelementptr i8, ptr %1, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(2704) %pointerref, ptr noundef nonnull align 1 dereferenceable(2704) %4, i64 2704, i1 false)
  store atomic i8 0, ptr %1 release, align 1
  %5 = getelementptr inbounds nuw i8, ptr %"writer::Writer", i64 16
  call void @"j__record!_5572"(ptr nonnull %"trc::RunTrace", i64 signext %"writer_index::Int64", ptr nocapture nonnull readonly %pointerref)
  call void @"j__apply!_5573"(ptr nocapture nonnull readonly %"table::SignalTable", ptr nocapture nonnull readonly %5, ptr nocapture nonnull readonly %pointerref)
  br label %common.ret
}

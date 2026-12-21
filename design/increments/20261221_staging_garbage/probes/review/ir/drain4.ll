; Function Signature: _drain!(Redstone.SignalTable{NamedTuple{(:var"Core.Bool", :var"Core.Float64", :var"Core.Int64"), Tuple{Array{Bool, 1}, Array{Float64, 1}, Array{Int64, 1}}}}, Redstone.Writer{Redstone.Batch{Tuple{Float64, StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}, Int64, Bool}, NTuple{4, Bool}}, Tuple{Redstone.CellAddr{Float64, 1}, Redstone.CellAddr{StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}, 1}, Redstone.CellAddr{Int64, 1}, Redstone.CellAddr{Bool, 1}}}, Redstone.RunTrace, Int64)
define range(i8 0, 2) i8 @"julia__drain!_5547"(ptr nocapture noundef nonnull readonly align 8 dereferenceable(24) %"table::SignalTable", ptr nocapture noundef nonnull readonly align 8 dereferenceable(112) %"writer::Writer", ptr nocapture noundef nonnull readonly align 8 dereferenceable(24) %.roots.writer, ptr noundef nonnull align 8 dereferenceable(48) %"trc::RunTrace", i64 signext %"writer_index::Int64") local_unnamed_addr #0 {
top:
  %pointerref = alloca [7 x i64], align 8
  %0 = getelementptr inbounds nuw i8, ptr %.roots.writer, i64 16
  %1 = load ptr, ptr %0, align 8
  %2 = cmpxchg ptr %1, i8 1, i8 2 acquire monotonic, align 1
  %3 = extractvalue { i8, i1 } %2, 1
  br i1 %3, label %L9, label %common.ret

L9:                                               ; preds = %top
  %4 = getelementptr i8, ptr %1, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(56) %pointerref, ptr noundef nonnull align 1 dereferenceable(56) %4, i64 56, i1 false)
  store atomic i8 0, ptr %1 release, align 1
  call void @"j__record!_5549"(ptr nonnull %"trc::RunTrace", i64 signext %"writer_index::Int64", ptr nocapture nonnull readonly %pointerref)
  %pointerref.mask_ptr = getelementptr inbounds nuw i8, ptr %pointerref, i64 48
  %pointerref.mask_ptr.unbox = load i8, ptr %pointerref.mask_ptr, align 1
  %5 = trunc nuw i8 %pointerref.mask_ptr.unbox to i1
  br i1 %5, label %L28, label %L59

L28:                                              ; preds = %L9
  %6 = getelementptr inbounds nuw i8, ptr %"writer::Writer", i64 16
  %"table::SignalTable.Core.Float64_ptr" = getelementptr inbounds nuw i8, ptr %"table::SignalTable", i64 8
  %"table::SignalTable.Core.Float64" = load atomic ptr, ptr %"table::SignalTable.Core.Float64_ptr" unordered, align 8
  %.unbox = load i64, ptr %6, align 8
  %memoryref_data = load ptr, ptr %"table::SignalTable.Core.Float64", align 8
  %memoryref_byteoffset = shl i64 %.unbox, 3
  %memoryref_data1 = getelementptr inbounds i8, ptr %memoryref_data, i64 %memoryref_byteoffset
  %pointerref.copyload = load i64, ptr %pointerref, align 8
  store i64 %pointerref.copyload, ptr %memoryref_data1, align 8
  br label %L59

L59:                                              ; preds = %L28, %L9
  %"pointerref.mask_ptr2[2]_ptr" = getelementptr inbounds nuw i8, ptr %pointerref, i64 49
  %"pointerref.mask_ptr2[2]_ptr.unbox" = load i8, ptr %"pointerref.mask_ptr2[2]_ptr", align 1
  %7 = trunc nuw i8 %"pointerref.mask_ptr2[2]_ptr.unbox" to i1
  br i1 %7, label %L63, label %L142

L63:                                              ; preds = %L59
  %"[2]_ptr" = getelementptr inbounds nuw i8, ptr %"writer::Writer", i64 24
  %"pointerref[2]_ptr" = getelementptr inbounds nuw i8, ptr %pointerref, i64 8
  %"table::SignalTable.Core.Float64_ptr3" = getelementptr inbounds nuw i8, ptr %"table::SignalTable", i64 8
  %"table::SignalTable.Core.Float644" = load atomic ptr, ptr %"table::SignalTable.Core.Float64_ptr3" unordered, align 8
  %"[2]_ptr.unbox" = load i64, ptr %"[2]_ptr", align 8
  %memoryref_data6 = load ptr, ptr %"table::SignalTable.Core.Float644", align 8
  %memoryref_byteoffset9 = shl i64 %"[2]_ptr.unbox", 3
  %memoryref_data14 = getelementptr i8, ptr %memoryref_data6, i64 %memoryref_byteoffset9
  %8 = load <2 x i64>, ptr %"pointerref[2]_ptr", align 8
  store <2 x i64> %8, ptr %memoryref_data14, align 8
  %"pointerref[2]_ptr[3]_ptr" = getelementptr inbounds nuw i8, ptr %pointerref, i64 24
  %memoryref_data42 = getelementptr i8, ptr %memoryref_data14, i64 16
  %"pointerref[2]_ptr[3]_ptr.copyload" = load i64, ptr %"pointerref[2]_ptr[3]_ptr", align 8
  store i64 %"pointerref[2]_ptr[3]_ptr.copyload", ptr %memoryref_data42, align 8
  br label %L142

L142:                                             ; preds = %L63, %L59
  %"pointerref.mask_ptr43[3]_ptr" = getelementptr inbounds nuw i8, ptr %pointerref, i64 50
  %"pointerref.mask_ptr43[3]_ptr.unbox" = load i8, ptr %"pointerref.mask_ptr43[3]_ptr", align 1
  %9 = trunc nuw i8 %"pointerref.mask_ptr43[3]_ptr.unbox" to i1
  br i1 %9, label %L146, label %L177

L146:                                             ; preds = %L142
  %"[3]_ptr" = getelementptr inbounds nuw i8, ptr %"writer::Writer", i64 32
  %"pointerref[3]_ptr" = getelementptr inbounds nuw i8, ptr %pointerref, i64 32
  %"table::SignalTable.Core.Int64_ptr" = getelementptr inbounds nuw i8, ptr %"table::SignalTable", i64 16
  %"table::SignalTable.Core.Int64" = load atomic ptr, ptr %"table::SignalTable.Core.Int64_ptr" unordered, align 8
  %"[3]_ptr.unbox" = load i64, ptr %"[3]_ptr", align 8
  %memoryref_data45 = load ptr, ptr %"table::SignalTable.Core.Int64", align 8
  %memoryref_byteoffset48 = shl i64 %"[3]_ptr.unbox", 3
  %memoryref_data53 = getelementptr inbounds i8, ptr %memoryref_data45, i64 %memoryref_byteoffset48
  %"pointerref[3]_ptr.copyload" = load i64, ptr %"pointerref[3]_ptr", align 8
  store i64 %"pointerref[3]_ptr.copyload", ptr %memoryref_data53, align 8
  br label %L177

L177:                                             ; preds = %L146, %L142
  %"pointerref.mask_ptr54[4]_ptr" = getelementptr inbounds nuw i8, ptr %pointerref, i64 51
  %"pointerref.mask_ptr54[4]_ptr.unbox" = load i8, ptr %"pointerref.mask_ptr54[4]_ptr", align 1
  %10 = trunc nuw i8 %"pointerref.mask_ptr54[4]_ptr.unbox" to i1
  br i1 %10, label %L181, label %common.ret

L181:                                             ; preds = %L177
  %"[4]_ptr" = getelementptr inbounds nuw i8, ptr %"writer::Writer", i64 40
  %"pointerref[4]_ptr" = getelementptr inbounds nuw i8, ptr %pointerref, i64 40
  %"table::SignalTable.Core.Bool" = load atomic ptr, ptr %"table::SignalTable" unordered, align 8
  %"[4]_ptr.unbox" = load i64, ptr %"[4]_ptr", align 8
  %memoryref_data56 = load ptr, ptr %"table::SignalTable.Core.Bool", align 8
  %memoryref_data64 = getelementptr inbounds i8, ptr %memoryref_data56, i64 %"[4]_ptr.unbox"
  %"pointerref[4]_ptr.copyload" = load i8, ptr %"pointerref[4]_ptr", align 1
  store i8 %"pointerref[4]_ptr.copyload", ptr %memoryref_data64, align 1
  br label %common.ret

common.ret:                                       ; preds = %L181, %L177, %top
  %common.ret.op = phi i8 [ 1, %L181 ], [ 1, %L177 ], [ 0, %top ]
  ret i8 %common.ret.op
}

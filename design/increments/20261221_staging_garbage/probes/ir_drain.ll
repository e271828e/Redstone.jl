; Function Signature: _drain!(Redstone.SignalTable{NamedTuple{(:var"Core.Float64",), Tuple{Array{Float64, 1}}}}, Redstone.Writer{Redstone.Batch{Tuple{Float64, Float64, StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}, Float64}, NTuple{4, Bool}}, Tuple{Redstone.CellAddr{Float64, 1}, Redstone.CellAddr{Float64, 1}, Redstone.CellAddr{StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}, 1}, Redstone.CellAddr{Float64, 1}}}, Nothing, Int64)
define range(i8 0, 2) i8 @"julia__drain!_5321"(ptr nocapture noundef nonnull readonly align 8 dereferenceable(8) %"table::SignalTable", ptr nocapture noundef nonnull readonly align 8 dereferenceable(112) %"writer::Writer", ptr nocapture noundef nonnull readonly align 8 dereferenceable(24) %.roots.writer, i64 signext %"writer_index::Int64") local_unnamed_addr #0 {
top:
  %0 = getelementptr inbounds nuw i8, ptr %.roots.writer, i64 16
  %1 = load ptr, ptr %0, align 8
  %2 = cmpxchg ptr %1, i8 1, i8 2 acquire monotonic, align 1
  %3 = extractvalue { i8, i1 } %2, 1
  br i1 %3, label %L9, label %common.ret

L9:                                               ; preds = %top
  %4 = getelementptr i8, ptr %1, i64 8
  %pointerref.sroa.0.0.copyload = load i64, ptr %4, align 1
  %pointerref.sroa.2.0..sroa_idx = getelementptr i8, ptr %1, i64 16
  %pointerref.sroa.2.0.copyload = load i64, ptr %pointerref.sroa.2.0..sroa_idx, align 1
  %pointerref.sroa.3.0..sroa_idx = getelementptr i8, ptr %1, i64 24
  %pointerref.sroa.3.0.copyload = load i64, ptr %pointerref.sroa.3.0..sroa_idx, align 1
  %pointerref.sroa.4.0..sroa_idx = getelementptr i8, ptr %1, i64 32
  %pointerref.sroa.4.0.copyload = load i64, ptr %pointerref.sroa.4.0..sroa_idx, align 1
  %pointerref.sroa.5.0..sroa_idx = getelementptr i8, ptr %1, i64 40
  %pointerref.sroa.5.0.copyload = load i64, ptr %pointerref.sroa.5.0..sroa_idx, align 1
  %pointerref.sroa.6.0..sroa_idx = getelementptr i8, ptr %1, i64 48
  %pointerref.sroa.6.0.copyload = load i64, ptr %pointerref.sroa.6.0..sroa_idx, align 1
  %pointerref.sroa.7.0..sroa_idx = getelementptr i8, ptr %1, i64 56
  %pointerref.sroa.7.0.copyload = load i8, ptr %pointerref.sroa.7.0..sroa_idx, align 1
  %pointerref.sroa.8.0..sroa_idx = getelementptr i8, ptr %1, i64 57
  %pointerref.sroa.8.0.copyload = load i8, ptr %pointerref.sroa.8.0..sroa_idx, align 1
  %pointerref.sroa.9.0..sroa_idx = getelementptr i8, ptr %1, i64 58
  %pointerref.sroa.9.0.copyload = load i8, ptr %pointerref.sroa.9.0..sroa_idx, align 1
  %pointerref.sroa.10.0..sroa_idx = getelementptr i8, ptr %1, i64 59
  %pointerref.sroa.10.0.copyload = load i8, ptr %pointerref.sroa.10.0..sroa_idx, align 1
  store atomic i8 0, ptr %1 release, align 1
  %5 = trunc i8 %pointerref.sroa.7.0.copyload to i1
  br i1 %5, label %L27, label %L58

L27:                                              ; preds = %L9
  %6 = getelementptr inbounds nuw i8, ptr %"writer::Writer", i64 16
  %"table::SignalTable.Core.Float64" = load atomic ptr, ptr %"table::SignalTable" unordered, align 8
  %.unbox = load i64, ptr %6, align 8
  %memoryref_data = load ptr, ptr %"table::SignalTable.Core.Float64", align 8
  %memoryref_byteoffset = shl i64 %.unbox, 3
  %memoryref_data1 = getelementptr inbounds i8, ptr %memoryref_data, i64 %memoryref_byteoffset
  store i64 %pointerref.sroa.0.0.copyload, ptr %memoryref_data1, align 8
  br label %L58

L58:                                              ; preds = %L27, %L9
  %7 = trunc i8 %pointerref.sroa.8.0.copyload to i1
  br i1 %7, label %L62, label %L93

L62:                                              ; preds = %L58
  %"[2]_ptr" = getelementptr inbounds nuw i8, ptr %"writer::Writer", i64 24
  %"table::SignalTable.Core.Float643" = load atomic ptr, ptr %"table::SignalTable" unordered, align 8
  %"[2]_ptr.unbox" = load i64, ptr %"[2]_ptr", align 8
  %memoryref_data5 = load ptr, ptr %"table::SignalTable.Core.Float643", align 8
  %memoryref_byteoffset8 = shl i64 %"[2]_ptr.unbox", 3
  %memoryref_data13 = getelementptr inbounds i8, ptr %memoryref_data5, i64 %memoryref_byteoffset8
  store i64 %pointerref.sroa.2.0.copyload, ptr %memoryref_data13, align 8
  br label %L93

L93:                                              ; preds = %L62, %L58
  %8 = trunc i8 %pointerref.sroa.9.0.copyload to i1
  br i1 %8, label %L97, label %L176

L97:                                              ; preds = %L93
  %"[3]_ptr" = getelementptr inbounds nuw i8, ptr %"writer::Writer", i64 32
  %"table::SignalTable.Core.Float6415" = load atomic ptr, ptr %"table::SignalTable" unordered, align 8
  %"[3]_ptr.unbox" = load i64, ptr %"[3]_ptr", align 8
  %memoryref_data17 = load ptr, ptr %"table::SignalTable.Core.Float6415", align 8
  %memoryref_byteoffset20 = shl i64 %"[3]_ptr.unbox", 3
  %memoryref_data25 = getelementptr i8, ptr %memoryref_data17, i64 %memoryref_byteoffset20
  store i64 %pointerref.sroa.3.0.copyload, ptr %memoryref_data25, align 8
  %memoryref_data39 = getelementptr i8, ptr %memoryref_data25, i64 8
  store i64 %pointerref.sroa.4.0.copyload, ptr %memoryref_data39, align 8
  %memoryref_data53 = getelementptr i8, ptr %memoryref_data25, i64 16
  store i64 %pointerref.sroa.5.0.copyload, ptr %memoryref_data53, align 8
  br label %L176

L176:                                             ; preds = %L97, %L93
  %9 = trunc i8 %pointerref.sroa.10.0.copyload to i1
  br i1 %9, label %L180, label %common.ret

L180:                                             ; preds = %L176
  %"[4]_ptr" = getelementptr inbounds nuw i8, ptr %"writer::Writer", i64 40
  %"table::SignalTable.Core.Float6455" = load atomic ptr, ptr %"table::SignalTable" unordered, align 8
  %"[4]_ptr.unbox" = load i64, ptr %"[4]_ptr", align 8
  %memoryref_data57 = load ptr, ptr %"table::SignalTable.Core.Float6455", align 8
  %memoryref_byteoffset60 = shl i64 %"[4]_ptr.unbox", 3
  %memoryref_data65 = getelementptr inbounds i8, ptr %memoryref_data57, i64 %memoryref_byteoffset60
  store i64 %pointerref.sroa.6.0.copyload, ptr %memoryref_data65, align 8
  br label %common.ret

common.ret:                                       ; preds = %L180, %L176, %top
  %common.ret.op = phi i8 [ 1, %L180 ], [ 1, %L176 ], [ 0, %top ]
  ret i8 %common.ret.op
}

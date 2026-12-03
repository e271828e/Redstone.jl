BODY sweep_1 interior chunks 1 entries [1]
BODY sweep_2 interior chunks 1 entries [6]
BODY rhs interior chunks 1 entries [1]
ENTRIES Tuple{DataType, Int64}[(Main.W_v5.Plant, 1), (Main.W_v5.CallGain, 2), (Main.W_v5.Gain, 3), (Main.W_v5.CallGain, 4), (Main.W_v5.Gain, 5), (Main.W_v5.Gain, 6)]
; Function Signature: (::W_v5.Redstone.Chunk{Tuple{W_v5.Redstone.StageEntry{typeof(W_v5.Redstone.y_feedthrough), W_v5.Plant, NamedTuple{(:q,), Tuple{StaticArraysCore.SArray{Tuple{2}, Float64, 1, 2}}}, (:x, :u, :y_x, :t), NamedTuple{(:u,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, NamedTuple{(:y,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, NamedTuple{(:power,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, W_v5.Redstone.Clock{Float64}, Nothing, Nothing, Nothing}, W_v5.Redstone.StageEntry{typeof(W_v5.Redstone.y_feedthrough), W_v5.CallGain, Nothing, (:u, :t), NamedTuple{(:e,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, NamedTuple{(), Tuple{}}, NamedTuple{(:out,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, W_v5.Redstone.Clock{Float64}, Nothing, Nothing, Nothing}, W_v5.Redstone.StageEntry{typeof(W_v5.Redstone.y_feedthrough), W_v5.Gain, Nothing, (:u, :t), NamedTuple{(:e,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, NamedTuple{(), Tuple{}}, NamedTuple{(:out,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, W_v5.Redstone.Clock{Float64}, Nothing, Nothing, Nothing}, W_v5.Redstone.StageEntry{typeof(W_v5.Redstone.y_feedthrough), W_v5.CallGain, Nothing, (:u, :t), NamedTuple{(:e,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, NamedTuple{(), Tuple{}}, NamedTuple{(:out,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, W_v5.Redstone.Clock{Float64}, Nothing, Nothing, Nothing}, W_v5.Redstone.StageEntry{typeof(W_v5.Redstone.y_feedthrough), W_v5.Gain, Nothing, (:u, :t), NamedTuple{(:e,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, NamedTuple{(), Tuple{}}, NamedTuple{(:out,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, W_v5.Redstone.Clock{Float64}, Nothing, Nothing, Nothing}, W_v5.Redstone.StageEntry{typeof(W_v5.Redstone.y_feedthrough), W_v5.Gain, Nothing, (:u, :t), NamedTuple{(:e,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, NamedTuple{(), Tuple{}}, NamedTuple{(:out,), Tuple{W_v5.Redstone.CellAddr{Float64, 1}}}, W_v5.Redstone.Clock{Float64}, Nothing, Nothing, Nothing}}, W_v5.Redstone.StoreBundle{NamedTuple{(:var"Core.Float64",), Tuple{W_v5.Redstone.CellStore{Float64}}}}, Array{Float64, 1}})()
; Function Attrs: noinline
define void @julia_Chunk_10564(ptr noundef nonnull align 8 dereferenceable(496) %"chunk::Chunk") local_unnamed_addr #0 {
top:
  %gcframe1 = alloca [5 x ptr], align 16
  call void @llvm.memset.p0.i64(ptr align 16 %gcframe1, i8 0, i64 40, i1 true)
  %"chunk::Chunk.entries" = alloca [57 x i64], align 8
  %"new::NamedTuple54" = alloca { [1 x double], double }, align 8
  %"new::NamedTuple127" = alloca { [1 x double], double }, align 8
  %pgcstack = call ptr inttoptr (i64 4329358952 to ptr)(i64 4329358988) #9
  store i64 12, ptr %gcframe1, align 8
  %task.gcstack = load ptr, ptr %pgcstack, align 8
  %frame.prev = getelementptr inbounds nuw i8, ptr %gcframe1, i64 8
  store ptr %task.gcstack, ptr %frame.prev, align 8
  store ptr %gcframe1, ptr %pgcstack, align 8
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(64) %"chunk::Chunk.entries", ptr noundef nonnull align 8 dereferenceable(64) %"chunk::Chunk", i64 64, i1 false)
  %0 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 64
  store i64 -1, ptr %0, align 8
  %1 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 72
  %2 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 72
  %3 = load i64, ptr %2, align 8
  store i64 %3, ptr %1, align 8
  %4 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 80
  store i64 -1, ptr %4, align 8
  %5 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 88
  %6 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 88
  %7 = load i64, ptr %6, align 8
  store i64 %7, ptr %5, align 8
  %8 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 96
  store i64 -1, ptr %8, align 8
  %9 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 104
  %10 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 104
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(32) %9, ptr noundef nonnull align 8 dereferenceable(32) %10, i64 32, i1 false)
  %11 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 136
  %12 = load atomic ptr, ptr %11 unordered, align 8
  %13 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 136
  store i64 -1, ptr %13, align 8
  %14 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 144
  %15 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 144
  %16 = load i64, ptr %15, align 8
  store i64 %16, ptr %14, align 8
  %17 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 152
  store i64 -1, ptr %17, align 8
  %18 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 160
  %19 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 160
  %20 = load i64, ptr %19, align 8
  store i64 %20, ptr %18, align 8
  %21 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 168
  store i64 -1, ptr %21, align 8
  %22 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 176
  %23 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 176
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(32) %22, ptr noundef nonnull align 8 dereferenceable(32) %23, i64 32, i1 false)
  %24 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 208
  store i64 -1, ptr %24, align 8
  %25 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 216
  %26 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 216
  %27 = load i64, ptr %26, align 8
  store i64 %27, ptr %25, align 8
  %28 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 224
  store i64 -1, ptr %28, align 8
  %29 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 232
  %30 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 232
  %31 = load i64, ptr %30, align 8
  store i64 %31, ptr %29, align 8
  %32 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 240
  store i64 -1, ptr %32, align 8
  %33 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 248
  %34 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 248
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(32) %33, ptr noundef nonnull align 8 dereferenceable(32) %34, i64 32, i1 false)
  %35 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 280
  %36 = load atomic ptr, ptr %35 unordered, align 8
  %37 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 280
  store i64 -1, ptr %37, align 8
  %38 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 288
  %39 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 288
  %40 = load i64, ptr %39, align 8
  store i64 %40, ptr %38, align 8
  %41 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 296
  store i64 -1, ptr %41, align 8
  %42 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 304
  %43 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 304
  %44 = load i64, ptr %43, align 8
  store i64 %44, ptr %42, align 8
  %45 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 312
  store i64 -1, ptr %45, align 8
  %46 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 320
  %47 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 320
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(32) %46, ptr noundef nonnull align 8 dereferenceable(32) %47, i64 32, i1 false)
  %48 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 352
  store i64 -1, ptr %48, align 8
  %49 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 360
  %50 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 360
  %51 = load i64, ptr %50, align 8
  store i64 %51, ptr %49, align 8
  %52 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 368
  store i64 -1, ptr %52, align 8
  %53 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 376
  %54 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 376
  %55 = load i64, ptr %54, align 8
  store i64 %55, ptr %53, align 8
  %56 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 384
  store i64 -1, ptr %56, align 8
  %57 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 392
  %58 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 392
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 8 dereferenceable(32) %57, ptr noundef nonnull align 8 dereferenceable(32) %58, i64 32, i1 false)
  %59 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 424
  store i64 -1, ptr %59, align 8
  %60 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 432
  %61 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 432
  %62 = load i64, ptr %61, align 8
  store i64 %62, ptr %60, align 8
  %63 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 440
  store i64 -1, ptr %63, align 8
  %64 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 448
  %65 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 448
  %66 = load i64, ptr %65, align 8
  store i64 %66, ptr %64, align 8
  %"chunk::Chunk.store_ptr" = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 464
  %67 = load atomic ptr, ptr %"chunk::Chunk.store_ptr" unordered, align 8
  %"chunk::Chunk.xbuf_ptr" = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 472
  %"chunk::Chunk.xbuf" = load atomic ptr, ptr %"chunk::Chunk.xbuf_ptr" unordered, align 8
  %"chunk::Chunk.cursor_ptr" = getelementptr inbounds nuw i8, ptr %"chunk::Chunk", i64 488
  %"chunk::Chunk.cursor" = load atomic ptr, ptr %"chunk::Chunk.cursor_ptr" unordered, align 8
  %"chunk::Chunk.cursor.fn_ptr" = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.cursor", i64 8
  %68 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 56
  %.unbox = load i64, ptr %68, align 8
  %memoryref_data = load ptr, ptr %"chunk::Chunk.xbuf", align 8
  %memoryref_offset = shl i64 %.unbox, 3
  %69 = getelementptr i8, ptr %memoryref_data, i64 %memoryref_offset
  %memoryref_data5 = getelementptr i8, ptr %69, i64 8
  %70 = load double, ptr %memoryref_data5, align 8
  %71 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 32
  %.unbox6 = load i64, ptr %71, align 8
  %memoryref_data8 = load ptr, ptr %67, align 8
  %memoryref_byteoffset11 = shl i64 %.unbox6, 3
  %memoryref_data16 = getelementptr inbounds i8, ptr %memoryref_data8, i64 %memoryref_byteoffset11
  %72 = load double, ptr %memoryref_data16, align 8
  %73 = fmul double %70, %72
  %74 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 48
  %.unbox21 = load i64, ptr %74, align 8
  %memoryref_byteoffset29 = shl i64 %.unbox21, 3
  %memoryref_data34 = getelementptr inbounds i8, ptr %memoryref_data8, i64 %memoryref_byteoffset29
  store double %73, ptr %memoryref_data34, align 8
  store i64 %20, ptr %"chunk::Chunk.cursor", align 8
  store i64 2, ptr %"chunk::Chunk.cursor.fn_ptr", align 8
  %75 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 112
  %.unbox40 = load i64, ptr %75, align 8
  %memoryref_byteoffset48 = shl i64 %.unbox40, 3
  %memoryref_data53 = getelementptr inbounds i8, ptr %memoryref_data8, i64 %memoryref_byteoffset48
  %76 = load i64, ptr %memoryref_data53, align 8
  %.t = load double, ptr %12, align 16
  store i64 %76, ptr %"new::NamedTuple54", align 8
  %77 = getelementptr inbounds nuw i8, ptr %"new::NamedTuple54", i64 8
  store double %.t, ptr %77, align 8
  %gc_slot_addr_2 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 32
  store ptr %"chunk::Chunk.cursor", ptr %gc_slot_addr_2, align 8
  %gc_slot_addr_1 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 24
  store ptr %67, ptr %gc_slot_addr_1, align 8
  %gc_slot_addr_0 = getelementptr inbounds nuw i8, ptr %gcframe1, i64 16
  store ptr %36, ptr %gc_slot_addr_0, align 8
  %78 = call [1 x double] @j_y_feedthrough_10566(ptr nocapture nonnull readonly %9, ptr nocapture nonnull readonly %"new::NamedTuple54")
  %.fca.0.extract244 = extractvalue [1 x double] %78, 0
  %79 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 120
  %.unbox55 = load i64, ptr %79, align 8
  %memoryref_data60 = load ptr, ptr %67, align 8
  %memoryref_byteoffset63 = shl i64 %.unbox55, 3
  %memoryref_data68 = getelementptr inbounds i8, ptr %memoryref_data60, i64 %memoryref_byteoffset63
  store double %.fca.0.extract244, ptr %memoryref_data68, align 8
  %80 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 184
  %.unbox76 = load i64, ptr %80, align 8
  %memoryref_byteoffset84 = shl i64 %.unbox76, 3
  %memoryref_data89 = getelementptr inbounds i8, ptr %memoryref_data60, i64 %memoryref_byteoffset84
  %81 = load double, ptr %memoryref_data89, align 8
  %.unbox90 = load double, ptr %22, align 8
  %82 = fmul double %81, %.unbox90
  %83 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 192
  %.unbox91 = load i64, ptr %83, align 8
  %memoryref_byteoffset99 = shl i64 %.unbox91, 3
  %memoryref_data104 = getelementptr inbounds i8, ptr %memoryref_data60, i64 %memoryref_byteoffset99
  store double %82, ptr %memoryref_data104, align 8
  store i64 %44, ptr %"chunk::Chunk.cursor", align 8
  store i64 2, ptr %"chunk::Chunk.cursor.fn_ptr", align 8
  %84 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 256
  %.unbox111 = load i64, ptr %84, align 8
  %memoryref_byteoffset119 = shl i64 %.unbox111, 3
  %memoryref_data124 = getelementptr inbounds i8, ptr %memoryref_data60, i64 %memoryref_byteoffset119
  %85 = load i64, ptr %memoryref_data124, align 8
  %.t126 = load double, ptr %36, align 16
  store i64 %85, ptr %"new::NamedTuple127", align 8
  %86 = getelementptr inbounds nuw i8, ptr %"new::NamedTuple127", i64 8
  store double %.t126, ptr %86, align 8
  store ptr null, ptr %gc_slot_addr_0, align 8
  %87 = call [1 x double] @j_y_feedthrough_10566(ptr nocapture nonnull readonly %33, ptr nocapture nonnull readonly %"new::NamedTuple127")
  %.fca.0.extract = extractvalue [1 x double] %87, 0
  %88 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 264
  %.unbox128 = load i64, ptr %88, align 8
  %memoryref_data133 = load ptr, ptr %67, align 8
  %memoryref_byteoffset136 = shl i64 %.unbox128, 3
  %memoryref_data141 = getelementptr inbounds i8, ptr %memoryref_data133, i64 %memoryref_byteoffset136
  store double %.fca.0.extract, ptr %memoryref_data141, align 8
  %89 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 328
  %.unbox149 = load i64, ptr %89, align 8
  %memoryref_byteoffset157 = shl i64 %.unbox149, 3
  %memoryref_data162 = getelementptr inbounds i8, ptr %memoryref_data133, i64 %memoryref_byteoffset157
  %90 = load double, ptr %memoryref_data162, align 8
  %.unbox163 = load double, ptr %46, align 8
  %91 = fmul double %90, %.unbox163
  %92 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 336
  %.unbox164 = load i64, ptr %92, align 8
  %memoryref_byteoffset172 = shl i64 %.unbox164, 3
  %memoryref_data177 = getelementptr inbounds i8, ptr %memoryref_data133, i64 %memoryref_byteoffset172
  store double %91, ptr %memoryref_data177, align 8
  store i64 %66, ptr %"chunk::Chunk.cursor", align 8
  store i64 2, ptr %"chunk::Chunk.cursor.fn_ptr", align 8
  %93 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 400
  %.unbox184 = load i64, ptr %93, align 8
  %memoryref_byteoffset192 = shl i64 %.unbox184, 3
  %memoryref_data197 = getelementptr inbounds i8, ptr %memoryref_data133, i64 %memoryref_byteoffset192
  %94 = load double, ptr %memoryref_data197, align 8
  %.unbox198 = load double, ptr %57, align 8
  %95 = fmul double %94, %.unbox198
  %96 = getelementptr inbounds nuw i8, ptr %"chunk::Chunk.entries", i64 408
  %.unbox199 = load i64, ptr %96, align 8
  %memoryref_byteoffset207 = shl i64 %.unbox199, 3
  %memoryref_data212 = getelementptr inbounds i8, ptr %memoryref_data133, i64 %memoryref_byteoffset207
  store double %95, ptr %memoryref_data212, align 8
  call void @llvm.memset.p0.i64(ptr noundef nonnull align 8 dereferenceable(16) %"chunk::Chunk.cursor", i8 0, i64 16, i1 false)
  %frame.prev253 = load ptr, ptr %frame.prev, align 8
  store ptr %frame.prev253, ptr %pgcstack, align 8
  ret void
}


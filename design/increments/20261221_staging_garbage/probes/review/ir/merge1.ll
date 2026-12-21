; WARNING: This code may not match what actually runs.
; Function Signature: _merge_cell!(Redstone.StagingCell{B} where B, Tuple{Int64}, Tuple{Pair{String, Float64}})
define void @"julia__merge_cell!_5508"(ptr noundef nonnull %"cell::<unknown type>", ptr nocapture noundef nonnull readonly align 8 dereferenceable(8) %"positions::Tuple", ptr nocapture noundef nonnull readonly align 8 dereferenceable(16) %"writes::Tuple", ptr nocapture noundef nonnull readonly align 8 dereferenceable(8) %.roots.writes) local_unnamed_addr #0 {
top:
  %jlcallframe1 = alloca [2 x ptr], align 8
  %gcframe2 = alloca [4 x ptr], align 16
  call void @llvm.memset.p0.i64(ptr align 16 %gcframe2, i8 0, i64 32, i1 true)
  %pgcstack = call ptr inttoptr (i64 4364076648 to ptr)(i64 4364076684) #12
  store i64 8, ptr %gcframe2, align 8
  %task.gcstack = load ptr, ptr %pgcstack, align 8
  %frame.prev = getelementptr inbounds nuw i8, ptr %gcframe2, i64 8
  store ptr %task.gcstack, ptr %frame.prev, align 8
  store ptr %gcframe2, ptr %pgcstack, align 8
  %"cell::<unknown type>.tag_addr" = getelementptr inbounds i8, ptr %"cell::<unknown type>", i64 -8
  %"cell::<unknown type>.tag" = load atomic volatile i64, ptr %"cell::<unknown type>.tag_addr" unordered, align 8
  %0 = and i64 %"cell::<unknown type>.tag", -16
  %1 = inttoptr i64 %0 to ptr
  store ptr %1, ptr %jlcallframe1, align 8
  %2 = getelementptr inbounds nuw i8, ptr %jlcallframe1, i64 8
  store ptr @"jl_global#5510.jit", ptr %2, align 8
  %jl_f_fieldtype_ret = call nonnull ptr @jl_f_fieldtype(ptr null, ptr nonnull %jlcallframe1, i32 2)
  %jl_f_fieldtype_ret.tag_addr = getelementptr inbounds i8, ptr %jl_f_fieldtype_ret, i64 -8
  %jl_f_fieldtype_ret.tag = load atomic volatile i64, ptr %jl_f_fieldtype_ret.tag_addr unordered, align 8
  %3 = and i64 %jl_f_fieldtype_ret.tag, -16
  %exactly_isa = icmp eq i64 %3, 32
  br i1 %exactly_isa, label %guard_exit, label %fail

L16:                                              ; preds = %guard_exit
  %4 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_058, align 8
  call void @j_throw_inexacterror_5513(ptr nonnull @"jl_sym#convert#5514.jit", ptr nonnull %4, i64 zeroext %31) #5
  unreachable

L22:                                              ; preds = %guard_exit
  store ptr %jl_f_fieldtype_ret, ptr %jlcallframe1, align 8
  store ptr @"jl_global#5515.jit", ptr %2, align 8
  %jl_f_fieldtype_ret4 = call nonnull ptr @jl_f_fieldtype(ptr null, ptr nonnull %jlcallframe1, i32 2)
  %jl_f_fieldtype_ret4.tag_addr = getelementptr inbounds i8, ptr %jl_f_fieldtype_ret4, i64 -8
  %jl_f_fieldtype_ret4.tag = load atomic volatile i64, ptr %jl_f_fieldtype_ret4.tag_addr unordered, align 8
  %5 = and i64 %jl_f_fieldtype_ret4.tag, -16
  %exactly_isa6 = icmp eq i64 %5, 32
  br i1 %exactly_isa6, label %guard_exit10, label %fail7

L36:                                              ; preds = %guard_exit10
  %6 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_058, align 8
  store ptr null, ptr %gc_slot_addr_160, align 8
  call void @j_throw_inexacterror_5513(ptr nonnull @"jl_sym#convert#5514.jit", ptr nonnull %6, i64 zeroext %33) #5
  unreachable

L42:                                              ; preds = %guard_exit10
  %7 = call i64 @jlplt_jl_get_field_offset_5512_got.jit(ptr nonnull %jl_f_fieldtype_ret, i32 2)
  %.not43 = icmp sgt i64 %7, -1
  br i1 %.not43, label %L60, label %L54

L54:                                              ; preds = %L42
  %8 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_058, align 8
  store ptr null, ptr %gc_slot_addr_160, align 8
  call void @j_throw_inexacterror_5513(ptr nonnull @"jl_sym#convert#5514.jit", ptr nonnull %8, i64 zeroext %7) #5
  unreachable

L60:                                              ; preds = %L42
  %9 = add nuw i64 %7, %31
  store ptr %jl_f_fieldtype_ret, ptr %jlcallframe1, align 8
  store ptr @"jl_global#5510.jit", ptr %2, align 8
  %jl_f_fieldtype_ret21 = call nonnull ptr @jl_f_fieldtype(ptr null, ptr nonnull %jlcallframe1, i32 2)
  %jl_f_fieldtype_ret21.tag_addr = getelementptr inbounds i8, ptr %jl_f_fieldtype_ret21, i64 -8
  %jl_f_fieldtype_ret21.tag = load atomic volatile i64, ptr %jl_f_fieldtype_ret21.tag_addr unordered, align 8
  %10 = and i64 %jl_f_fieldtype_ret21.tag, -16
  %exactly_isa23 = icmp eq i64 %10, 32
  br i1 %exactly_isa23, label %guard_exit27, label %fail24

L69:                                              ; preds = %guard_exit27
  %11 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 336), align 8
  store ptr null, ptr %gc_slot_addr_058, align 8
  store ptr null, ptr %gc_slot_addr_160, align 8
  call void @j_throw_inexacterror_5516(ptr nonnull @"jl_sym#convert#5514.jit", ptr nonnull %11, i64 signext %jl_f_sizeof_ret.unbox) #5
  unreachable

L72:                                              ; preds = %guard_exit27
  %"positions::Tuple.unbox" = load i64, ptr %"positions::Tuple", align 8
  %12 = add i64 %"positions::Tuple.unbox", -2147483648
  %13 = icmp ult i64 %12, -4294967296
  br i1 %13, label %L83, label %L89

L83:                                              ; preds = %L72
  %14 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 256), align 8
  store ptr null, ptr %gc_slot_addr_058, align 8
  store ptr null, ptr %gc_slot_addr_160, align 8
  call void @j_throw_inexacterror_5516(ptr nonnull @"jl_sym#trunc#5518.jit", ptr nonnull %14, i64 signext %"positions::Tuple.unbox") #5
  unreachable

L89:                                              ; preds = %L72
  %15 = trunc i64 %"positions::Tuple.unbox" to i32
  store ptr null, ptr %gc_slot_addr_058, align 8
  %16 = call i64 @jlplt_jl_get_field_offset_5512_got.jit(ptr nonnull %jl_f_fieldtype_ret4, i32 %15)
  %.not45 = icmp sgt i64 %16, -1
  br i1 %.not45, label %L109, label %L95

L95:                                              ; preds = %L89
  %17 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_160, align 8
  call void @j_throw_inexacterror_5513(ptr nonnull @"jl_sym#convert#5514.jit", ptr nonnull %17, i64 zeroext %16) #5
  unreachable

L109:                                             ; preds = %L118, %L89
  %atomic_pointerref = load atomic i8, ptr %"cell::<unknown type>" monotonic, align 1
  %18 = icmp eq i8 %atomic_pointerref, 2
  br i1 %18, label %L118, label %L113

L113:                                             ; preds = %L109
  %19 = cmpxchg ptr %"cell::<unknown type>", i8 %atomic_pointerref, i8 2 acquire monotonic, align 1
  %20 = extractvalue { i8, i1 } %19, 1
  br i1 %20, label %L120, label %L118

L118:                                             ; preds = %L113, %L109
  %21 = call nonnull ptr @j_yield_5517()
  br label %L109

L120:                                             ; preds = %L113
  %.not46 = icmp eq i8 %atomic_pointerref, 0
  br i1 %.not46, label %L122, label %L126

L122:                                             ; preds = %L120
  %22 = getelementptr i8, ptr %"cell::<unknown type>", i64 %9
  call void @llvm.memset.p0.i64(ptr align 1 %22, i8 0, i64 %jl_f_sizeof_ret.unbox, i1 false)
  br label %L126

L126:                                             ; preds = %L122, %L120
  %23 = getelementptr i8, ptr %"cell::<unknown type>", i64 %31
  %24 = getelementptr i8, ptr %23, i64 %33
  %25 = getelementptr i8, ptr %24, i64 %16
  %26 = getelementptr inbounds nuw i8, ptr %"writes::Tuple", i64 8
  %.copyload = load i64, ptr %26, align 8
  store i64 %.copyload, ptr %25, align 1
  %27 = getelementptr i8, ptr %"cell::<unknown type>", i64 %9
  %28 = getelementptr i8, ptr %27, i64 %"positions::Tuple.unbox"
  %29 = getelementptr i8, ptr %28, i64 -1
  store i8 1, ptr %29, align 1
  store atomic i8 1, ptr %"cell::<unknown type>" release, align 1
  %frame.prev85 = load ptr, ptr %frame.prev, align 8
  store ptr %frame.prev85, ptr %pgcstack, align 8
  ret void

fail:                                             ; preds = %top
  %30 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 32), align 8
  call void @ijl_type_error(ptr nonnull @"_j_str_typeassert#1", ptr nonnull %30, ptr nonnull %jl_f_fieldtype_ret)
  unreachable

guard_exit:                                       ; preds = %top
  %gc_slot_addr_058 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 16
  store ptr %jl_f_fieldtype_ret, ptr %gc_slot_addr_058, align 8
  %31 = call i64 @jlplt_jl_get_field_offset_5512_got.jit(ptr nonnull %1, i32 2)
  %.not = icmp sgt i64 %31, -1
  br i1 %.not, label %L22, label %L16

fail7:                                            ; preds = %L22
  %32 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 32), align 8
  store ptr null, ptr %gc_slot_addr_058, align 8
  call void @ijl_type_error(ptr nonnull @"_j_str_typeassert#1", ptr nonnull %32, ptr nonnull %jl_f_fieldtype_ret4)
  unreachable

guard_exit10:                                     ; preds = %L22
  %gc_slot_addr_160 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 24
  store ptr %jl_f_fieldtype_ret4, ptr %gc_slot_addr_160, align 8
  %33 = call i64 @jlplt_jl_get_field_offset_5512_got.jit(ptr nonnull %jl_f_fieldtype_ret, i32 1)
  %.not42 = icmp sgt i64 %33, -1
  br i1 %.not42, label %L42, label %L36

fail24:                                           ; preds = %L60
  %34 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 32), align 8
  store ptr null, ptr %gc_slot_addr_058, align 8
  store ptr null, ptr %gc_slot_addr_160, align 8
  call void @ijl_type_error(ptr nonnull @"_j_str_typeassert#1", ptr nonnull %34, ptr nonnull %jl_f_fieldtype_ret21)
  unreachable

guard_exit27:                                     ; preds = %L60
  store ptr %jl_f_fieldtype_ret21, ptr %gc_slot_addr_058, align 8
  store ptr %jl_f_fieldtype_ret21, ptr %jlcallframe1, align 8
  %jl_f_sizeof_ret = call nonnull ptr @jl_f_sizeof(ptr null, ptr nonnull %jlcallframe1, i32 1)
  %jl_f_sizeof_ret.unbox = load i64, ptr %jl_f_sizeof_ret, align 8
  %.not44 = icmp sgt i64 %jl_f_sizeof_ret.unbox, -1
  br i1 %.not44, label %L72, label %L69
}

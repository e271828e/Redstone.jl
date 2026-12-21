; WARNING: This code may not match what actually runs.
; Function Signature: _merge_cell!(Redstone.StagingCell{B} where B, NTuple{4, Int64}, Tuple{Pair{String, Float64}, Pair{String, Float64}, Pair{String, StaticArraysCore.SArray{Tuple{3}, Float64, 1, 3}}, Pair{String, Float64}})
define void @"julia__merge_cell!_5239"(ptr noundef nonnull %"cell::<unknown type>", ptr nocapture noundef nonnull readonly align 8 dereferenceable(32) %"positions::Tuple", ptr nocapture noundef nonnull readonly align 8 dereferenceable(80) %"writes::Tuple", ptr nocapture noundef nonnull readonly align 8 dereferenceable(32) %.roots.writes) local_unnamed_addr #0 {
top:
  %jlcallframe1 = alloca [2 x ptr], align 8
  %gcframe2 = alloca [4 x ptr], align 16
  call void @llvm.memset.p0.i64(ptr align 16 %gcframe2, i8 0, i64 32, i1 true)
  %pgcstack = call ptr inttoptr (i64 4306093672 to ptr)(i64 4306093708) #13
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
  store ptr @"jl_global#5241.jit", ptr %2, align 8
  %jl_f_fieldtype_ret = call nonnull ptr @jl_f_fieldtype(ptr null, ptr nonnull %jlcallframe1, i32 2)
  %jl_f_fieldtype_ret.tag_addr = getelementptr inbounds i8, ptr %jl_f_fieldtype_ret, i64 -8
  %jl_f_fieldtype_ret.tag = load atomic volatile i64, ptr %jl_f_fieldtype_ret.tag_addr unordered, align 8
  %3 = and i64 %jl_f_fieldtype_ret.tag, -16
  %exactly_isa = icmp eq i64 %3, 32
  br i1 %exactly_isa, label %guard_exit, label %fail

L16:                                              ; preds = %guard_exit
  %4 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_0127, align 8
  call void @j_throw_inexacterror_5244(ptr nonnull @"jl_sym#convert#5245.jit", ptr nonnull %4, i64 zeroext %50) #5
  unreachable

L22:                                              ; preds = %guard_exit
  store ptr %jl_f_fieldtype_ret, ptr %jlcallframe1, align 8
  store ptr @"jl_global#5246.jit", ptr %2, align 8
  %jl_f_fieldtype_ret4 = call nonnull ptr @jl_f_fieldtype(ptr null, ptr nonnull %jlcallframe1, i32 2)
  %jl_f_fieldtype_ret4.tag_addr = getelementptr inbounds i8, ptr %jl_f_fieldtype_ret4, i64 -8
  %jl_f_fieldtype_ret4.tag = load atomic volatile i64, ptr %jl_f_fieldtype_ret4.tag_addr unordered, align 8
  %5 = and i64 %jl_f_fieldtype_ret4.tag, -16
  %exactly_isa6 = icmp eq i64 %5, 32
  br i1 %exactly_isa6, label %guard_exit10, label %fail7

L36:                                              ; preds = %guard_exit10
  %6 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_0127, align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5244(ptr nonnull @"jl_sym#convert#5245.jit", ptr nonnull %6, i64 zeroext %52) #5
  unreachable

L42:                                              ; preds = %guard_exit10
  %7 = call i64 @jlplt_jl_get_field_offset_5243_got.jit(ptr nonnull %jl_f_fieldtype_ret, i32 2)
  %.not98 = icmp sgt i64 %7, -1
  br i1 %.not98, label %L60, label %L54

L54:                                              ; preds = %L42
  %8 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_0127, align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5244(ptr nonnull @"jl_sym#convert#5245.jit", ptr nonnull %8, i64 zeroext %7) #5
  unreachable

L60:                                              ; preds = %L42
  %9 = add nuw i64 %7, %50
  store ptr %jl_f_fieldtype_ret, ptr %jlcallframe1, align 8
  store ptr @"jl_global#5241.jit", ptr %2, align 8
  %jl_f_fieldtype_ret21 = call nonnull ptr @jl_f_fieldtype(ptr null, ptr nonnull %jlcallframe1, i32 2)
  %jl_f_fieldtype_ret21.tag_addr = getelementptr inbounds i8, ptr %jl_f_fieldtype_ret21, i64 -8
  %jl_f_fieldtype_ret21.tag = load atomic volatile i64, ptr %jl_f_fieldtype_ret21.tag_addr unordered, align 8
  %10 = and i64 %jl_f_fieldtype_ret21.tag, -16
  %exactly_isa23 = icmp eq i64 %10, 32
  br i1 %exactly_isa23, label %guard_exit27, label %fail24

L69:                                              ; preds = %guard_exit27
  %11 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 336), align 8
  store ptr null, ptr %gc_slot_addr_0127, align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5247(ptr nonnull @"jl_sym#convert#5245.jit", ptr nonnull %11, i64 signext %jl_f_sizeof_ret.unbox) #5
  unreachable

L72:                                              ; preds = %guard_exit27
  %"positions::Tuple.unbox" = load i64, ptr %"positions::Tuple", align 8
  %12 = add i64 %"positions::Tuple.unbox", -2147483648
  %13 = icmp ult i64 %12, -4294967296
  br i1 %13, label %L83, label %L89

L83:                                              ; preds = %L72
  %14 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 256), align 8
  store ptr null, ptr %gc_slot_addr_0127, align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5247(ptr nonnull @"jl_sym#trunc#5250.jit", ptr nonnull %14, i64 signext %"positions::Tuple.unbox") #5
  unreachable

L89:                                              ; preds = %L72
  %15 = trunc i64 %"positions::Tuple.unbox" to i32
  store ptr null, ptr %gc_slot_addr_0127, align 8
  %16 = call i64 @jlplt_jl_get_field_offset_5243_got.jit(ptr nonnull %jl_f_fieldtype_ret4, i32 %15)
  %.not100 = icmp sgt i64 %16, -1
  br i1 %.not100, label %L101, label %L95

L95:                                              ; preds = %L89
  %17 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5244(ptr nonnull @"jl_sym#convert#5245.jit", ptr nonnull %17, i64 zeroext %16) #5
  unreachable

L101:                                             ; preds = %L89
  %"positions::Tuple[2]_ptr" = getelementptr inbounds nuw i8, ptr %"positions::Tuple", i64 8
  %"positions::Tuple[2]_ptr.unbox" = load i64, ptr %"positions::Tuple[2]_ptr", align 8
  %18 = add i64 %"positions::Tuple[2]_ptr.unbox", -2147483648
  %19 = icmp ult i64 %18, -4294967296
  br i1 %19, label %L109, label %L115

L109:                                             ; preds = %L101
  %20 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 256), align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5247(ptr nonnull @"jl_sym#trunc#5250.jit", ptr nonnull %20, i64 signext %"positions::Tuple[2]_ptr.unbox") #5
  unreachable

L115:                                             ; preds = %L101
  %21 = trunc i64 %"positions::Tuple[2]_ptr.unbox" to i32
  %22 = call i64 @jlplt_jl_get_field_offset_5243_got.jit(ptr nonnull %jl_f_fieldtype_ret4, i32 %21)
  %.not101 = icmp sgt i64 %22, -1
  br i1 %.not101, label %L127, label %L121

L121:                                             ; preds = %L115
  %23 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5244(ptr nonnull @"jl_sym#convert#5245.jit", ptr nonnull %23, i64 zeroext %22) #5
  unreachable

L127:                                             ; preds = %L115
  %"positions::Tuple[3]_ptr" = getelementptr inbounds nuw i8, ptr %"positions::Tuple", i64 16
  %"positions::Tuple[3]_ptr.unbox" = load i64, ptr %"positions::Tuple[3]_ptr", align 8
  %24 = add i64 %"positions::Tuple[3]_ptr.unbox", -2147483648
  %25 = icmp ult i64 %24, -4294967296
  br i1 %25, label %L135, label %L141

L135:                                             ; preds = %L127
  %26 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 256), align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5247(ptr nonnull @"jl_sym#trunc#5250.jit", ptr nonnull %26, i64 signext %"positions::Tuple[3]_ptr.unbox") #5
  unreachable

L141:                                             ; preds = %L127
  %27 = trunc i64 %"positions::Tuple[3]_ptr.unbox" to i32
  %28 = call i64 @jlplt_jl_get_field_offset_5243_got.jit(ptr nonnull %jl_f_fieldtype_ret4, i32 %27)
  %.not102 = icmp sgt i64 %28, -1
  br i1 %.not102, label %L153, label %L147

L147:                                             ; preds = %L141
  %29 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5244(ptr nonnull @"jl_sym#convert#5245.jit", ptr nonnull %29, i64 zeroext %28) #5
  unreachable

L153:                                             ; preds = %L141
  %"positions::Tuple[4]_ptr" = getelementptr inbounds nuw i8, ptr %"positions::Tuple", i64 24
  %"positions::Tuple[4]_ptr.unbox" = load i64, ptr %"positions::Tuple[4]_ptr", align 8
  %30 = add i64 %"positions::Tuple[4]_ptr.unbox", -2147483648
  %31 = icmp ult i64 %30, -4294967296
  br i1 %31, label %L161, label %L167

L161:                                             ; preds = %L153
  %32 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 256), align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5247(ptr nonnull @"jl_sym#trunc#5250.jit", ptr nonnull %32, i64 signext %"positions::Tuple[4]_ptr.unbox") #5
  unreachable

L167:                                             ; preds = %L153
  %33 = trunc i64 %"positions::Tuple[4]_ptr.unbox" to i32
  %34 = call i64 @jlplt_jl_get_field_offset_5243_got.jit(ptr nonnull %jl_f_fieldtype_ret4, i32 %33)
  %.not103 = icmp sgt i64 %34, -1
  br i1 %.not103, label %L179, label %L173

L173:                                             ; preds = %L167
  %35 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @j_throw_inexacterror_5244(ptr nonnull @"jl_sym#convert#5245.jit", ptr nonnull %35, i64 zeroext %34) #5
  unreachable

L179:                                             ; preds = %L167
  store ptr null, ptr %gc_slot_addr_1129, align 8
  %ptls_field = getelementptr inbounds nuw i8, ptr %pgcstack, i64 16
  %ptls_load = load ptr, ptr %ptls_field, align 8
  %defer_signal_ptr = getelementptr inbounds nuw i8, ptr %ptls_load, i64 4416
  %defer_signal = load i32, ptr %defer_signal_ptr, align 4
  %defer_signal_inc = add i32 %defer_signal, 1
  store i32 %defer_signal_inc, ptr %defer_signal_ptr, align 4
  fence syncscope("singlethread") seq_cst
  %36 = call i8 @"j__wait_busy!_5248"(ptr nonnull %"cell::<unknown type>")
  %.not104 = icmp eq i8 %36, 0
  br i1 %.not104, label %L188, label %L192

L188:                                             ; preds = %L179
  %37 = getelementptr i8, ptr %"cell::<unknown type>", i64 %9
  call void @llvm.memset.p0.i64(ptr align 1 %37, i8 0, i64 %jl_f_sizeof_ret.unbox, i1 false)
  br label %L192

L192:                                             ; preds = %L188, %L179
  %38 = getelementptr i8, ptr %"cell::<unknown type>", i64 %52
  %39 = getelementptr i8, ptr %38, i64 %50
  %40 = getelementptr i8, ptr %39, i64 %16
  %41 = getelementptr inbounds nuw i8, ptr %"writes::Tuple", i64 8
  %.copyload = load i64, ptr %41, align 8
  store i64 %.copyload, ptr %40, align 1
  %42 = getelementptr i8, ptr %39, i64 %22
  %43 = getelementptr inbounds nuw i8, ptr %"writes::Tuple", i64 24
  %.copyload51 = load i64, ptr %43, align 8
  store i64 %.copyload51, ptr %42, align 1
  %44 = getelementptr i8, ptr %39, i64 %28
  %45 = getelementptr inbounds nuw i8, ptr %"writes::Tuple", i64 40
  call void @llvm.memcpy.p0.p0.i64(ptr noundef nonnull align 1 dereferenceable(24) %44, ptr noundef nonnull align 8 dereferenceable(24) %45, i64 24, i1 false)
  %46 = getelementptr i8, ptr %39, i64 %34
  %47 = getelementptr inbounds nuw i8, ptr %"writes::Tuple", i64 72
  %.copyload54 = load i64, ptr %47, align 8
  store i64 %.copyload54, ptr %46, align 1
  %"positions::Tuple.unbox89" = load i64, ptr %"positions::Tuple", align 8
  %48 = getelementptr i8, ptr %"cell::<unknown type>", i64 %9
  %invariant.gep = getelementptr i8, ptr %48, i64 -1
  %gep109 = getelementptr i8, ptr %invariant.gep, i64 %"positions::Tuple.unbox89"
  store i8 1, ptr %gep109, align 1
  %gep = getelementptr i8, ptr %invariant.gep, i64 %"positions::Tuple[2]_ptr.unbox"
  store i8 1, ptr %gep, align 1
  %gep.1 = getelementptr i8, ptr %invariant.gep, i64 %"positions::Tuple[3]_ptr.unbox"
  store i8 1, ptr %gep.1, align 1
  %gep.2 = getelementptr i8, ptr %invariant.gep, i64 %"positions::Tuple[4]_ptr.unbox"
  store i8 1, ptr %gep.2, align 1
  store atomic i8 1, ptr %"cell::<unknown type>" release, align 1
  %ptls_load65 = load ptr, ptr %ptls_field, align 8
  %defer_signal_ptr66 = getelementptr inbounds nuw i8, ptr %ptls_load65, i64 4416
  %defer_signal67 = load i32, ptr %defer_signal_ptr66, align 4
  fence syncscope("singlethread") seq_cst
  %.not105 = icmp eq i32 %defer_signal67, 0
  br i1 %.not105, label %fail68, label %pass69

fail:                                             ; preds = %top
  %49 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 32), align 8
  call void @ijl_type_error(ptr nonnull @"_j_str_typeassert#1", ptr nonnull %49, ptr nonnull %jl_f_fieldtype_ret)
  unreachable

guard_exit:                                       ; preds = %top
  %gc_slot_addr_0127 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 16
  store ptr %jl_f_fieldtype_ret, ptr %gc_slot_addr_0127, align 8
  %50 = call i64 @jlplt_jl_get_field_offset_5243_got.jit(ptr nonnull %1, i32 2)
  %.not = icmp sgt i64 %50, -1
  br i1 %.not, label %L22, label %L16

fail7:                                            ; preds = %L22
  %51 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 32), align 8
  store ptr null, ptr %gc_slot_addr_0127, align 8
  call void @ijl_type_error(ptr nonnull @"_j_str_typeassert#1", ptr nonnull %51, ptr nonnull %jl_f_fieldtype_ret4)
  unreachable

guard_exit10:                                     ; preds = %L22
  %gc_slot_addr_1129 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 24
  store ptr %jl_f_fieldtype_ret4, ptr %gc_slot_addr_1129, align 8
  %52 = call i64 @jlplt_jl_get_field_offset_5243_got.jit(ptr nonnull %jl_f_fieldtype_ret, i32 1)
  %.not97 = icmp sgt i64 %52, -1
  br i1 %.not97, label %L42, label %L36

fail24:                                           ; preds = %L60
  %53 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 32), align 8
  store ptr null, ptr %gc_slot_addr_0127, align 8
  store ptr null, ptr %gc_slot_addr_1129, align 8
  call void @ijl_type_error(ptr nonnull @"_j_str_typeassert#1", ptr nonnull %53, ptr nonnull %jl_f_fieldtype_ret21)
  unreachable

guard_exit27:                                     ; preds = %L60
  store ptr %jl_f_fieldtype_ret21, ptr %gc_slot_addr_0127, align 8
  store ptr %jl_f_fieldtype_ret21, ptr %jlcallframe1, align 8
  %jl_f_sizeof_ret = call nonnull ptr @jl_f_sizeof(ptr null, ptr nonnull %jlcallframe1, i32 1)
  %jl_f_sizeof_ret.unbox = load i64, ptr %jl_f_sizeof_ret, align 8
  %.not99 = icmp sgt i64 %jl_f_sizeof_ret.unbox, -1
  br i1 %.not99, label %L72, label %L69

fail68:                                           ; preds = %L192
  call void @ijl_error(ptr nonnull @"_j_str_sigatomic_end called in n...#4")
  unreachable

pass69:                                           ; preds = %L192
  %defer_signal_dec = add i32 %defer_signal67, -1
  store i32 %defer_signal_dec, ptr %defer_signal_ptr66, align 4
  %deferred.not = icmp eq i32 %defer_signal_dec, 0
  br i1 %deferred.not, label %check, label %cont

check:                                            ; preds = %pass69
  %ptls_load72 = load ptr, ptr %ptls_field, align 8
  %54 = getelementptr inbounds nuw i8, ptr %ptls_load72, i64 16
  %safepoint = load atomic ptr, ptr %54 monotonic, align 8
  %55 = getelementptr inbounds i8, ptr %safepoint, i64 -8
  %signal_page_load = load volatile i64, ptr %55, align 8
  br label %cont

cont:                                             ; preds = %check, %pass69
  %frame.prev161 = load ptr, ptr %frame.prev, align 8
  store ptr %frame.prev161, ptr %pgcstack, align 8
  ret void
}

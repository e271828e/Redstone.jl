; WARNING: This code may not match what actually runs.
; Function Signature: _pending_slot(Redstone.Writer{B, A} where A<:Tuple where B<:(Redstone.Batch{V, M} where M<:Tuple where V<:Tuple), Int64)
define nonnull ptr @julia__pending_slot_5271(ptr noundef nonnull %"writer::<unknown type>", i64 signext %"slot::Int64") local_unnamed_addr #0 {
top:
  %jlcallframe1 = alloca [3 x ptr], align 8
  %gcframe2 = alloca [7 x ptr], align 16
  call void @llvm.memset.p0.i64(ptr align 16 %gcframe2, i8 0, i64 56, i1 true)
  %sret_box = alloca [4 x i64], align 8
  %"new::Tuple43" = alloca [1 x i64], align 8
  %pgcstack = call ptr inttoptr (i64 4306093672 to ptr)(i64 4306093708) #20
  store i64 20, ptr %gcframe2, align 8
  %task.gcstack = load ptr, ptr %pgcstack, align 8
  %frame.prev = getelementptr inbounds nuw i8, ptr %gcframe2, i64 8
  store ptr %task.gcstack, ptr %frame.prev, align 8
  store ptr %gcframe2, ptr %pgcstack, align 8
  store ptr %"writer::<unknown type>", ptr %jlcallframe1, align 8
  %0 = getelementptr inbounds nuw i8, ptr %jlcallframe1, i64 8
  store ptr @"jl_sym#types#5273.jit", ptr %0, align 8
  %jl_f_getfield_ret = call nonnull ptr @jl_f_getfield(ptr null, ptr nonnull %jlcallframe1, i32 2)
  %1 = add i64 %"slot::Int64", -1
  %jl_f_getfield_ret.size_ptr = getelementptr inbounds nuw i8, ptr %jl_f_getfield_ret, i64 16
  %jl_f_getfield_ret.size_ptr.copyload = load i64, ptr %jl_f_getfield_ret.size_ptr, align 8
  %.not = icmp ult i64 %1, %jl_f_getfield_ret.size_ptr.copyload
  br i1 %.not, label %L16, label %L12

L12:                                              ; preds = %top
  store i64 %"slot::Int64", ptr %"new::Tuple43", align 8
  %gc_slot_addr_1 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 24
  store ptr %jl_f_getfield_ret, ptr %gc_slot_addr_1, align 8
  call void @j_throw_boundserror_5291(ptr nonnull %jl_f_getfield_ret, ptr nocapture nonnull readonly %"new::Tuple43") #3
  unreachable

L16:                                              ; preds = %top
  %memoryref_data = load ptr, ptr %jl_f_getfield_ret, align 8
  %memoryref_byteoffset = shl i64 %1, 3
  %memoryref_data1 = getelementptr inbounds i8, ptr %memoryref_data, i64 %memoryref_byteoffset
  %2 = load atomic ptr, ptr %memoryref_data1 unordered, align 8
  %.not45 = icmp eq ptr %2, null
  br i1 %.not45, label %fail, label %pass

L27:                                              ; preds = %guard_exit
  %3 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 336), align 8
  store ptr null, ptr %gc_slot_addr_370, align 8
  call void @j_throw_inexacterror_5275(ptr nonnull @"jl_sym#convert#5276.jit", ptr nonnull %3, i64 signext %.unbox) #3
  unreachable

L43:                                              ; preds = %guard_exit
  switch i64 %.unbox, label %pass11 [
    i64 0, label %retval
    i64 9223372036854775807, label %fail10
  ]

L61:                                              ; preds = %guard_exit18
  %4 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 256), align 8
  store ptr null, ptr %gc_slot_addr_174, align 8
  store ptr null, ptr %gc_slot_addr_273, align 8
  store ptr null, ptr %gc_slot_addr_370, align 8
  call void @j_throw_inexacterror_5275(ptr nonnull @"jl_sym#trunc#5289.jit", ptr nonnull %4, i64 signext %"slot::Int64") #3
  unreachable

L67:                                              ; preds = %guard_exit18
  %5 = trunc i64 %"slot::Int64" to i32
  %gc_slot_addr_4 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 48
  store ptr %24, ptr %gc_slot_addr_4, align 8
  %6 = call i64 @jlplt_jl_get_field_offset_5284_got.jit(ptr %24, i32 %5)
  %.not52 = icmp sgt i64 %6, -1
  br i1 %.not52, label %L82, label %L76

L70:                                              ; preds = %retval
  store ptr null, ptr %gc_slot_addr_174, align 8
  store ptr null, ptr %gc_slot_addr_273, align 8
  store ptr null, ptr %gc_slot_addr_370, align 8
  %gc_slot_addr_460 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 48
  store ptr %24, ptr %gc_slot_addr_460, align 8
  %box_Int64 = call nonnull align 8 dereferenceable(8) ptr @ijl_box_int64(i64 signext %"slot::Int64") #21
  store ptr %box_Int64, ptr %gc_slot_addr_174, align 8
  store ptr @"jl_global#5290.jit", ptr %jlcallframe1, align 8
  store ptr %24, ptr %0, align 8
  %7 = getelementptr inbounds nuw i8, ptr %jlcallframe1, i64 16
  store ptr %box_Int64, ptr %7, align 8
  %jl_f_throw_methoderror_ret = call nonnull ptr @jl_f_throw_methoderror(ptr null, ptr nonnull %jlcallframe1, i32 3)
  call void @llvm.trap()
  unreachable

L76:                                              ; preds = %L67
  %8 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  call void @llvm.memset.p0.i64(ptr noundef nonnull align 8 dereferenceable(32) %gc_slot_addr_174, i8 0, i64 32, i1 false)
  call void @j_throw_inexacterror_5277(ptr nonnull @"jl_sym#convert#5276.jit", ptr nonnull %8, i64 zeroext %6) #3
  unreachable

L82:                                              ; preds = %L67
  %.unbox24 = load i64, ptr %25, align 8
  store ptr null, ptr %gc_slot_addr_4, align 8
  %ptls_field26 = getelementptr inbounds nuw i8, ptr %pgcstack, i64 16
  %ptls_load27 = load ptr, ptr %ptls_field26, align 8
  %defer_signal_ptr = getelementptr inbounds nuw i8, ptr %ptls_load27, i64 4416
  %defer_signal = load i32, ptr %defer_signal_ptr, align 4
  %defer_signal_inc = add i32 %defer_signal, 1
  store i32 %defer_signal_inc, ptr %defer_signal_ptr, align 4
  fence syncscope("singlethread") seq_cst
  %9 = call i8 @"j__wait_pending!_5285"(ptr nonnull %jl_f_getfield_ret14)
  %10 = trunc i8 %9 to i1
  br i1 %10, label %L92, label %L112

L92:                                              ; preds = %L82
  %bitcast28 = load i64, ptr %26, align 8
  %11 = getelementptr i8, ptr %jl_f_getfield_ret14, i64 %bitcast28
  %12 = getelementptr i8, ptr %11, i64 %"slot::Int64"
  %13 = getelementptr i8, ptr %12, i64 -1
  %pointerref = load i8, ptr %13, align 1
  %14 = icmp eq i8 %pointerref, 0
  br i1 %14, label %L107, label %L101

L101:                                             ; preds = %L92
  %15 = getelementptr i8, ptr %jl_f_getfield_ret14, i64 %.unbox24
  %16 = getelementptr i8, ptr %15, i64 %6
  call void @llvm.memmove.p0.p0.i64(ptr nonnull align 1 %memory_data, ptr align 1 %16, i64 %.unbox, i1 false)
  br label %L107

L107:                                             ; preds = %L101, %L92
  store atomic i8 1, ptr %jl_f_getfield_ret14 release, align 1
  br label %L112

L112:                                             ; preds = %L107, %L82
  %value_phi.off0 = phi i1 [ %14, %L107 ], [ true, %L82 ]
  %ptls_load31 = load ptr, ptr %ptls_field26, align 8
  %defer_signal_ptr32 = getelementptr inbounds nuw i8, ptr %ptls_load31, i64 4416
  %defer_signal33 = load i32, ptr %defer_signal_ptr32, align 4
  fence syncscope("singlethread") seq_cst
  %.not53 = icmp eq i32 %defer_signal33, 0
  br i1 %.not53, label %fail34, label %pass35

common.ret:                                       ; preds = %L125, %L116
  %common.ret.op = phi ptr [ %18, %L116 ], [ %jl_nothing, %L125 ]
  %frame.prev109 = load ptr, ptr %frame.prev, align 8
  store ptr %frame.prev109, ptr %pgcstack, align 8
  ret ptr %common.ret.op

L116:                                             ; preds = %cont
  store ptr null, ptr %gc_slot_addr_174, align 8
  %ptls_load94 = load ptr, ptr %ptls_field26, align 8
  %"new::RefValue" = call noalias nonnull align 8 dereferenceable(16) ptr @ijl_gc_small_alloc(ptr %ptls_load94, i32 424, i32 16, i64 4739091664) #16
  %"new::RefValue.tag_addr" = getelementptr inbounds i8, ptr %"new::RefValue", i64 -8
  store atomic i64 4739091664, ptr %"new::RefValue.tag_addr" unordered, align 8
  store ptr %memory_data, ptr %"new::RefValue", align 8
  store ptr %"new::RefValue", ptr %gc_slot_addr_174, align 8
  store ptr %2, ptr %jlcallframe1, align 8
  store ptr %"new::RefValue", ptr %0, align 8
  %17 = call nonnull ptr @ijl_apply_generic(ptr nonnull @"jl_global#5287.jit", ptr nonnull %jlcallframe1, i32 2)
  store ptr null, ptr %gc_slot_addr_273, align 8
  store ptr null, ptr %gc_slot_addr_370, align 8
  store ptr %17, ptr %gc_slot_addr_174, align 8
  store ptr %17, ptr %jlcallframe1, align 8
  %18 = call nonnull ptr @ijl_apply_generic(ptr nonnull @"jl_global#5288.jit", ptr nonnull %jlcallframe1, i32 1)
  br label %common.ret

L125:                                             ; preds = %cont
  %jl_nothing = load ptr, ptr @jl_nothing, align 8
  br label %common.ret

fail:                                             ; preds = %L16
  %jl_undefref_exception = load ptr, ptr @jl_undefref_exception, align 8
  call void @ijl_throw(ptr nonnull %jl_undefref_exception)
  unreachable

pass:                                             ; preds = %L16
  %gc_slot_addr_370 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 40
  store ptr %2, ptr %gc_slot_addr_370, align 8
  store ptr %2, ptr %jlcallframe1, align 8
  %19 = call nonnull ptr @ijl_apply_generic(ptr nonnull @"jl_global#5274.jit", ptr nonnull %jlcallframe1, i32 1)
  %.tag_addr = getelementptr inbounds i8, ptr %19, i64 -8
  %.tag = load atomic volatile i64, ptr %.tag_addr unordered, align 8
  %20 = and i64 %.tag, -16
  %exactly_isa = icmp eq i64 %20, 272
  br i1 %exactly_isa, label %guard_exit, label %fail2

fail2:                                            ; preds = %pass
  %21 = load ptr, ptr getelementptr inbounds nuw (i8, ptr @jl_small_typeof, i64 272), align 8
  store ptr null, ptr %gc_slot_addr_370, align 8
  call void @ijl_type_error(ptr nonnull @"_j_str_typeassert#1", ptr nonnull %21, ptr nonnull %19)
  unreachable

guard_exit:                                       ; preds = %pass
  %.unbox = load i64, ptr %19, align 8
  %.not46 = icmp sgt i64 %.unbox, -1
  br i1 %.not46, label %L43, label %L27

fail10:                                           ; preds = %L43
  store ptr null, ptr %gc_slot_addr_370, align 8
  call void @jl_argument_error(ptr nonnull @"_j_str_invalid GenericMemory siz...#2")
  unreachable

pass11:                                           ; preds = %L43
  %ptls_field = getelementptr inbounds nuw i8, ptr %pgcstack, i64 16
  %ptls_load = load ptr, ptr %ptls_field, align 8
  %"Memory{UInt8}[]" = call noalias nonnull align 16 ptr @jl_alloc_genericmemory_unchecked(ptr %ptls_load, i64 %.unbox, ptr nonnull @"+Core.GenericMemory#5279.jit") #22
  store i64 %.unbox, ptr %"Memory{UInt8}[]", align 8
  br label %retval

retval:                                           ; preds = %pass11, %L43
  %22 = phi ptr [ %"Memory{UInt8}[]", %pass11 ], [ @"jl_global#5278.jit", %L43 ]
  %23 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 16
  %memory_data_ptr = getelementptr inbounds nuw i8, ptr %22, i64 8
  %memory_data = load ptr, ptr %memory_data_ptr, align 8
  %gc_slot_addr_273 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 32
  store ptr %22, ptr %gc_slot_addr_273, align 8
  store ptr %"writer::<unknown type>", ptr %jlcallframe1, align 8
  store ptr @"jl_sym#cell#5281.jit", ptr %0, align 8
  %jl_f_getfield_ret14 = call nonnull ptr @jl_f_getfield(ptr null, ptr nonnull %jlcallframe1, i32 2)
  %gc_slot_addr_174 = getelementptr inbounds nuw i8, ptr %gcframe2, i64 24
  store ptr %jl_f_getfield_ret14, ptr %gc_slot_addr_174, align 8
  call void @j__batch_layout_5282(ptr noalias nocapture noundef nonnull sret({ ptr, i64, i64, i64 }) align 8 %sret_box, ptr noalias nocapture noundef nonnull %23, ptr nonnull %jl_f_getfield_ret14)
  %24 = load ptr, ptr %23, align 8
  %25 = getelementptr inbounds nuw i8, ptr %sret_box, i64 8
  %26 = getelementptr inbounds nuw i8, ptr %sret_box, i64 16
  %.tag_addr106 = getelementptr inbounds i8, ptr %24, i64 -8
  %.tag107 = load atomic volatile i64, ptr %.tag_addr106 unordered, align 8
  %27 = and i64 %.tag107, -16
  %exactly_isa16.not = icmp eq i64 %27, 32
  br i1 %exactly_isa16.not, label %guard_exit18, label %L70

guard_exit18:                                     ; preds = %retval
  %28 = add i64 %"slot::Int64", -2147483648
  %29 = icmp ult i64 %28, -4294967296
  br i1 %29, label %L61, label %L67

fail34:                                           ; preds = %L112
  store ptr null, ptr %gc_slot_addr_370, align 8
  call void @ijl_error(ptr nonnull @"_j_str_sigatomic_end called in n...#4")
  unreachable

pass35:                                           ; preds = %L112
  %defer_signal_dec = add i32 %defer_signal33, -1
  store i32 %defer_signal_dec, ptr %defer_signal_ptr32, align 4
  %deferred.not = icmp eq i32 %defer_signal_dec, 0
  br i1 %deferred.not, label %check, label %cont

check:                                            ; preds = %pass35
  %ptls_load38 = load ptr, ptr %ptls_field26, align 8
  %30 = getelementptr inbounds nuw i8, ptr %ptls_load38, i64 16
  %safepoint = load atomic ptr, ptr %30 monotonic, align 8
  %31 = getelementptr inbounds i8, ptr %safepoint, i64 -8
  %signal_page_load = load volatile i64, ptr %31, align 8
  br label %cont

cont:                                             ; preds = %check, %pass35
  br i1 %value_phi.off0, label %L125, label %L116
}

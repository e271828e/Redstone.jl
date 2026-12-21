; WARNING: This code may not match what actually runs.
; Function Signature: _leave!(Redstone.StagingCell{B} where B, UInt8)
define void @"julia__leave!_5873"(ptr noundef nonnull %"cell::<unknown type>", i8 zeroext %"state::UInt8") local_unnamed_addr #0 {
top:
  store atomic i8 %"state::UInt8", ptr %"cell::<unknown type>" release, align 1
  ret void
}

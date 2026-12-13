// formats.s - AArch64 port of src/formats.inc (see ABI.md)
// MODE_AAC=1, MODE_IOS=3. NEON string-skip in scan_objects (v0-v3 only).

    .text
    .macro GA reg, sym
    adrp    \reg, \sym
    add     \reg, \reg, :lo12:\sym
    .endm
    .macro GL reg, sym
    adrp    \reg, \sym
    ldr     \reg, [\reg, :lo12:\sym]
    .endm
    .macro GS reg, sym, tmp
    adrp    \tmp, \sym
    str     \reg, [\tmp, :lo12:\sym]
    .endm

// scan_objects(): collect top-level objects of "adaptiveFormats":[...]
    .globl  scan_objects
scan_objects:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    GS      xzr, obj_count, x9
    GL      x0, resp_buf
    GL      x9, resp_len
    add     x1, x0, x9
    GA      x2, k_formats
    bl      find_sub
    cbz     x0, .Lso_done
    add     x19, x0, #18           // past '"adaptiveFormats":'
.Lso_find_bracket:
    ldrb    w9, [x19]
    cmp     w9, #'['
    b.eq    .Lso_bracket_found
    cbz     w9, .Lso_done
    add     x19, x19, #1
    b       .Lso_find_bracket
.Lso_bracket_found:
    add     x19, x19, #1           // cur
    GL      x20, resp_buf
    GL      x9, resp_len
    add     x20, x20, x9           // end
    mov     x21, #1                // depth (1 = inside array)
    mov     x22, #0                // current obj start
    mov     w9, #0x22              // '"'
    dup     v0.16b, w9
    mov     w9, #0x5C              // '\'
    dup     v1.16b, w9
.Lso_loop:
    cmp     x19, x20
    b.hs    .Lso_done
    ldrb    w9, [x19]
    cmp     w9, #'"'
    b.eq    .Lso_enter_str
    cmp     w9, #'{'
    b.eq    .Lso_open
    cmp     w9, #'}'
    b.eq    .Lso_close
    cmp     w9, #']'
    b.eq    .Lso_maybe_end
    add     x19, x19, #1
    b       .Lso_loop
.Lso_enter_str:
    add     x19, x19, #1
.Lso_str_vec:
    add     x9, x19, #16
    cmp     x9, x20
    b.hi    .Lso_str_tail
    ldr     q2, [x19]
    cmeq    v3.16b, v2.16b, v0.16b
    cmeq    v2.16b, v2.16b, v1.16b
    orr     v2.16b, v2.16b, v3.16b
    shrn    v2.8b, v2.8h, #4       // movemask nibbles
    umov    x9, v2.d[0]
    cbz     x9, .Lso_str_advance
    rbit    x10, x9
    clz     x10, x10
    lsr     x10, x10, #2
    add     x19, x19, x10
    ldrb    w9, [x19]
    cmp     w9, #'"'
    b.eq    .Lso_exit_str
    add     x19, x19, #2           // skip '\' + escaped char
    cmp     x19, x20
    b.hs    .Lso_done
    b       .Lso_str_vec
.Lso_str_advance:
    add     x19, x19, #16
    b       .Lso_str_vec
.Lso_str_tail:
    cmp     x19, x20
    b.hs    .Lso_done
    ldrb    w9, [x19]
    cmp     w9, #'"'
    b.eq    .Lso_exit_str
    cmp     w9, #'\\'
    b.ne    .Lso_str_tail_next
    add     x19, x19, #2
    b       .Lso_str_tail
.Lso_str_tail_next:
    add     x19, x19, #1
    b       .Lso_str_tail
.Lso_exit_str:
    add     x19, x19, #1
    b       .Lso_loop
.Lso_open:
    cmp     x21, #1
    b.ne    .Lso_open_deep
    mov     x22, x19
.Lso_open_deep:
    add     x21, x21, #1
    add     x19, x19, #1
    b       .Lso_loop
.Lso_close:
    sub     x21, x21, #1
    cmp     x21, #1
    b.ne    .Lso_close_next
    cbz     x22, .Lso_close_next
    GL      x9, obj_count
    cmp     x9, #512
    b.hs    .Lso_close_next        // x86: obj start not cleared here
    GA      x10, obj_starts
    str     x22, [x10, x9, lsl #3]
    GA      x10, obj_ends
    add     x11, x19, #1
    str     x11, [x10, x9, lsl #3]
    add     x9, x9, #1
    GS      x9, obj_count, x10
    mov     x22, #0
.Lso_close_next:
    add     x19, x19, #1
    b       .Lso_loop
.Lso_maybe_end:
    cmp     x21, #1
    b.eq    .Lso_done
    add     x19, x19, #1
    b       .Lso_loop
.Lso_done:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x29, x30, [sp], #48
    ret

// obj_range(x0=index) -> x0 start, x1 end   (ABI.md; x86: rdi/rsi)
    .globl  obj_range
obj_range:
    mov     x3, x0
    GA      x2, obj_ends
    ldr     x1, [x2, x3, lsl #3]
    GA      x2, obj_starts
    ldr     x0, [x2, x3, lsl #3]
    ret

// is_original(x0=obj index) -> x0 1/0
//   Zero-copy base64url decode of xtags via b64_lut; looks for xtag_pair
//   (15 bytes: 0x05 "acont" 0x12 0x08 "original").
    .globl  is_original
is_original:
    stp     x29, x30, [sp, #-80]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    str     x25, [sp, #64]
    bl      obj_range
    mov     x20, x1                // obj end
    GA      x2, k_xtags
    bl      find_sub
    cbz     x0, .Lio_no
    add     x19, x0, #8            // past '"xtags":'
.Lio_skip_ws:
    cmp     x19, x20
    b.hs    .Lio_no
    ldrb    w9, [x19]
    cmp     w9, #' '
    b.eq    .Lio_skip1
    cmp     w9, #'"'
    b.ne    .Lio_dec_start
.Lio_skip1:
    add     x19, x19, #1
    b       .Lio_skip_ws
.Lio_dec_start:
    GA      x24, b64_lut
    GA      x25, dec_buf
    mov     x21, #0                // out len
    mov     x22, #0                // bit accumulator
    mov     x23, #0                // bits held
.Lio_decode:
    cmp     x19, x20
    b.hs    .Lio_decoded
    ldrb    w9, [x19]
    cmp     w9, #'"'
    b.eq    .Lio_decoded
    cmp     w9, #'='
    b.eq    .Lio_decoded
    ldrb    w9, [x24, x9]
    cmp     w9, #0xFF
    b.eq    .Lio_next_char
    lsl     x22, x22, #6
    orr     x22, x22, x9
    add     x23, x23, #6
    cmp     x23, #8
    b.lo    .Lio_next_char
    sub     x23, x23, #8
    lsr     x9, x22, x23
    cmp     x21, #760
    b.hs    .Lio_next_char
    strb    w9, [x25, x21]
    add     x21, x21, #1
.Lio_next_char:
    add     x19, x19, #1
    b       .Lio_decode
.Lio_decoded:
    cmp     x21, #15
    b.lo    .Lio_no
    GA      x10, xtag_pair
    mov     x9, #0                 // pos
.Lio_search:
    sub     x11, x21, #15
    cmp     x9, x11
    b.hi    .Lio_no
    mov     x12, #0                // j
.Lio_cmp:
    cmp     x12, #15
    b.hs    .Lio_yes
    add     x13, x9, x12
    ldrb    w14, [x25, x13]
    ldrb    w15, [x10, x12]
    cmp     w14, w15
    b.ne    .Lio_next_pos
    add     x12, x12, #1
    b       .Lio_cmp
.Lio_next_pos:
    add     x9, x9, #1
    b       .Lio_search
.Lio_yes:
    mov     x0, #1
    b       .Lio_out
.Lio_no:
    mov     x0, #0
.Lio_out:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x23, x24, [sp, #48]
    ldr     x25, [sp, #64]
    ldp     x29, x30, [sp], #80
    ret

// obj_has_url_and_size(x0=index) -> x0 1/0
    .globl  obj_has_url_and_size
obj_has_url_and_size:
    stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    str     x19, [sp, #16]
    mov     x19, x0
    bl      obj_range
    GA      x2, k_url
    bl      find_sub
    cbz     x0, .Loh_no
    mov     x0, x19
    bl      obj_range
    GA      x2, k_contentlen
    bl      extract_u64_field
    GL      x9, field_found
    cbz     x9, .Loh_no
    mov     x0, #1
    b       .Loh_out
.Loh_no:
    mov     x0, #0
.Loh_out:
    ldr     x19, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret

// pick_audio() -> x0 obj index or -1; sel_itag set.
//   Single-pass O(N): (original, default, first) candidate per itag slot;
//   lower-priority itags skipped once a higher slot has any candidate.
    .globl  pick_audio
pick_audio:
    stp     x29, x30, [sp, #-96]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    stp     x25, x26, [sp, #64]
    GL      x9, mode
    cmp     x9, #1                 // MODE_AAC
    b.eq    .Lpa_aac
    cmp     x9, #3                 // MODE_IOS
    b.eq    .Lpa_aac
    GA      x19, prefs_opus
    b       .Lpa_init_cands
.Lpa_aac:
    GA      x19, prefs_aac
.Lpa_init_cands:
    GA      x20, audio_cands
    mov     x9, #-1
    mov     x10, #0
.Lpa_clr:
    str     x9, [x20, x10, lsl #3]
    add     x10, x10, #1
    cmp     x10, #9
    b.lo    .Lpa_clr
    mov     x21, #0                // obj index i
.Lpa_obj_loop:
    GL      x9, obj_count
    cmp     x21, x9
    b.hs    .Lpa_resolve
    mov     x0, x21
    bl      obj_range
    GA      x2, k_itag
    bl      extract_u64_field
    GL      x9, field_found
    cbz     x9, .Lpa_next_obj
    mov     x24, x0                // itag
    mov     x22, #0                // slot
.Lpa_match_pref:
    ldr     x9, [x19, x22, lsl #3]
    cbz     x9, .Lpa_next_obj
    cmp     x24, x9
    b.eq    .Lpa_pref_ok
    // higher slot already has a candidate -> lower itags can never win
    add     x23, x22, x22, lsl #1  // slot*3
    add     x10, x23, #2
    ldr     x10, [x20, x10, lsl #3]
    cmn     x10, #1
    b.ne    .Lpa_next_obj
    add     x22, x22, #1
    b       .Lpa_match_pref
.Lpa_pref_ok:
    mov     x0, x21
    bl      obj_has_url_and_size
    cbz     x0, .Lpa_next_obj
    add     x23, x22, x22, lsl #1  // base = slot*3
    add     x10, x23, #2
    ldr     x11, [x20, x10, lsl #3]
    cmn     x11, #1
    b.ne    .Lpa_chk_orig
    str     x21, [x20, x10, lsl #3] // first
.Lpa_chk_orig:
    ldr     x11, [x20, x23, lsl #3]
    cmn     x11, #1
    b.ne    .Lpa_chk_def
    mov     x0, x21
    bl      is_original
    cbz     x0, .Lpa_chk_def
    str     x21, [x20, x23, lsl #3] // original
    cbz     x22, .Lpa_win_slot0
.Lpa_chk_def:
    add     x10, x23, #1
    ldr     x11, [x20, x10, lsl #3]
    cmn     x11, #1
    b.ne    .Lpa_next_obj
    mov     x0, x21
    bl      obj_range
    mov     x25, x1                // obj end
    GA      x2, k_default
    bl      find_sub
    cbz     x0, .Lpa_next_obj
    add     x26, x0, #17           // past '"audioIsDefault":'
.Lpa_skip_sp:
    ldrb    w9, [x26]
    cmp     w9, #' '
    b.ne    .Lpa_chk_true
    add     x26, x26, #1
    b       .Lpa_skip_sp
.Lpa_chk_true:
    mov     x0, x26
    mov     x1, x25
    GA      x2, s_true
    bl      starts_with
    cbz     x0, .Lpa_next_obj
    add     x10, x23, #1
    str     x21, [x20, x10, lsl #3] // default
.Lpa_next_obj:
    add     x21, x21, #1
    b       .Lpa_obj_loop
.Lpa_win_slot0:
    ldr     x9, [x19]
    GS      x9, sel_itag, x10
    mov     x0, x21
    b       .Lpa_out
.Lpa_resolve:
    mov     x22, #0                // slot
.Lpa_res_slot:
    ldr     x9, [x19, x22, lsl #3]
    cbz     x9, .Lpa_none
    add     x23, x22, x22, lsl #1
    mov     x10, #0                // pass
.Lpa_res_pass:
    add     x11, x23, x10
    ldr     x0, [x20, x11, lsl #3]
    cmn     x0, #1
    b.ne    .Lpa_found
    add     x10, x10, #1
    cmp     x10, #3
    b.lo    .Lpa_res_pass
    add     x22, x22, #1
    b       .Lpa_res_slot
.Lpa_found:
    GS      x9, sel_itag, x10
    b       .Lpa_out
.Lpa_none:
    mov     x0, #-1
.Lpa_out:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x23, x24, [sp, #48]
    ldp     x25, x26, [sp, #64]
    ldp     x29, x30, [sp], #96
    ret

// print_audio(x0=obj index)
    .globl  print_audio
print_audio:
    stp     x29, x30, [sp, #-64]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    mov     x19, x0
    bl      obj_range
    GA      x2, k_url
    GA      x3, url_buf
    mov     x4, #8192
    bl      extract_string_field
    GL      x9, url_only
    cbz     x9, .Lpra_full
    GA      x0, url_buf
    bl      it_puts
    b       .Lpra_out
.Lpra_full:
    mov     x0, x19
    bl      obj_range
    GA      x2, k_contentlen
    bl      extract_u64_field
    mov     x20, x0                // size
    mov     x0, x19
    bl      obj_range
    GA      x2, k_duration
    bl      extract_u64_field
    mov     x21, x0                // duration
    mov     x22, #0                // opus flag
    GL      x9, sel_itag
    cmp     x9, #251
    b.ne    .Lpra_print
    mov     x22, #1
.Lpra_print:
    GA      x0, fmt_audio
    GL      x1, sel_itag
    mov     x2, x20
    mov     x3, x21
    mov     x4, x22
    bl      it_printf
    mov     x0, x19
    bl      obj_range
    GA      x2, k_loudness
    GA      x3, str_buf
    mov     x4, #512
    bl      extract_token_field
    cmp     x0, #0
    b.lt    .Lpra_url
    GA      x0, fmt_loud
    GA      x1, str_buf
    bl      it_printf
.Lpra_url:
    GA      x0, fmt_url
    GA      x1, url_buf
    bl      it_printf
.Lpra_out:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x29, x30, [sp], #64
    ret

// extract_range_value(x0=obj index, x1=range key, x2=value key) -> x0
    .globl  extract_range_value
extract_range_value:
    stp     x29, x30, [sp, #-64]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    str     x21, [sp, #32]
    mov     x19, x1                // range key
    mov     x20, x2                // value key
    bl      obj_range
    mov     x21, x1                // obj end
    mov     x2, x19
    bl      find_sub
    cbz     x0, .Lerv_not_found
    mov     x1, x21
    mov     x2, x20
    bl      extract_u64_field
    b       .Lerv_out
.Lerv_not_found:
    GS      xzr, field_found, x9
    mov     x0, #0
.Lerv_out:
    ldp     x19, x20, [sp, #16]
    ldr     x21, [sp, #32]
    ldp     x29, x30, [sp], #64
    ret

// pick_video() -> x0 obj index or -1
//   H.264 MP4 only, height <= max_height, tallest wins, lower fps ties.
    .globl  pick_video
pick_video:
    stp     x29, x30, [sp, #-96]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    str     x25, [sp, #64]
    mov     x22, #-1               // best index
    mov     x23, #0                // best height
    mov     x24, #-1               // best fps (unsigned, as x86)
    mov     x19, #0                // i
.Lpv_loop:
    GL      x9, obj_count
    cmp     x19, x9
    b.hs    .Lpv_done
    mov     x0, x19
    bl      obj_range
    GA      x2, k_height
    bl      extract_u64_field
    GL      x9, field_found
    cbz     x9, .Lpv_next
    mov     x20, x0                // height
    GL      x9, max_height
    cmp     x20, x9
    b.hi    .Lpv_next
    cmp     x20, x23
    b.lo    .Lpv_next
    mov     x0, x19
    bl      obj_range
    GA      x2, k_mime
    GA      x3, mime_buf
    mov     x4, #512
    bl      extract_string_field
    cmp     x0, #0
    b.lt    .Lpv_next
    mov     x25, x0                // mime len
    GA      x0, mime_buf
    add     x1, x0, #512
    GA      x2, s_video_mp4
    bl      starts_with
    cbz     x0, .Lpv_next
    GA      x0, mime_buf
    add     x1, x0, x25
    GA      x2, s_avc1
    bl      find_sub
    cbz     x0, .Lpv_next
    mov     x0, x19
    bl      obj_range
    GA      x2, k_fps
    bl      extract_u64_field
    mov     x21, x0                // fps
    cmp     x20, x23
    b.hi    .Lpv_take
    cmp     x21, x24
    b.hs    .Lpv_next
.Lpv_take:
    mov     x22, x19
    mov     x23, x20
    mov     x24, x21
.Lpv_next:
    add     x19, x19, #1
    b       .Lpv_loop
.Lpv_done:
    mov     x0, x22
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x23, x24, [sp, #48]
    ldr     x25, [sp, #64]
    ldp     x29, x30, [sp], #96
    ret

// print_video(x0=obj index)
// NOTE: fmt_video has FIVE conversions; x86 passes 5 varargs to the
// true-varargs it_printf. Passed here in x1..x5 - ffi.s must forward x5
// (ABI.md documents only 4 varargs; see report).
    .globl  print_video
print_video:
    stp     x29, x30, [sp, #-80]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    mov     x19, x0
    bl      obj_range
    GA      x2, k_url
    GA      x3, url_buf
    mov     x4, #8192
    bl      extract_string_field
    GL      x9, url_only
    cbz     x9, .Lprv_full
    GA      x0, url_buf
    bl      it_puts
    b       .Lprv_out
.Lprv_full:
    mov     x0, x19
    bl      obj_range
    GA      x2, k_width
    bl      extract_u64_field
    mov     x20, x0                // width
    mov     x0, x19
    bl      obj_range
    GA      x2, k_height
    bl      extract_u64_field
    mov     x21, x0                // height
    mov     x0, x19
    GA      x1, k_initrange
    GA      x2, k_end
    bl      extract_range_value
    mov     x22, x0                // init_end
    mov     x0, x19
    GA      x1, k_indexrange
    GA      x2, k_start
    bl      extract_range_value
    mov     x23, x0                // index_start
    mov     x0, x19
    GA      x1, k_indexrange
    GA      x2, k_end
    bl      extract_range_value
    mov     x24, x0                // index_end
    GA      x0, fmt_video
    mov     x1, x20
    mov     x2, x21
    mov     x3, x22
    mov     x4, x23
    mov     x5, x24
    bl      it_printf
    GA      x0, fmt_url
    GA      x1, url_buf
    bl      it_printf
.Lprv_out:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x23, x24, [sp, #48]
    ldp     x29, x30, [sp], #80
    ret


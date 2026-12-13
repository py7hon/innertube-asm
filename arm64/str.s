// str.s - AArch64 port of src/str.inc (see ABI.md)
// find_sub/starts_with/parse_u64_at/hexval are leaves; NEON only v0-v7.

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

// find_sub(x0=start, x1=end, x2=needle_cstr) -> x0 ptr or 0
//   NEON-accelerated leaf (16 bytes/iter), never reads past end.
    .globl  find_sub
find_sub:
    ldrb    w3, [x2]
    cbz     w3, .Lfs_ret           // empty needle -> start
    dup     v0.16b, w3
.Lfs_vec:
    add     x4, x0, #16
    cmp     x4, x1
    b.hi    .Lfs_tail_prep
    ldr     q1, [x0]
    cmeq    v1.16b, v1.16b, v0.16b
    shrn    v1.8b, v1.8h, #4       // movemask: 0xF nibble per match
    umov    x5, v1.d[0]
.Lfs_hit:
    cbz     x5, .Lfs_advance
    rbit    x6, x5
    clz     x6, x6                 // ctz(mask)
    lsr     x6, x6, #2             // byte index of first hit
    add     x7, x0, x6             // candidate
    mov     x8, #1
.Lfs_vcmp:
    ldrb    w9, [x2, x8]
    cbz     w9, .Lfs_found_cand
    add     x10, x7, x8
    cmp     x10, x1
    b.hs    .Lfs_not_found
    ldrb    w11, [x10]
    cmp     w11, w9
    b.ne    .Lfs_next_bit
    add     x8, x8, #1
    b       .Lfs_vcmp
.Lfs_next_bit:
    mov     x12, #0xF
    lsl     x13, x6, #2
    lsl     x12, x12, x13
    bic     x5, x5, x12            // clear this hit, try next
    b       .Lfs_hit
.Lfs_advance:
    add     x0, x0, #16
    b       .Lfs_vec
.Lfs_tail_prep:
    ldrb    w3, [x2]
.Lfs_scan:
    cmp     x0, x1
    b.hs    .Lfs_not_found
    ldrb    w4, [x0]
    cmp     w4, w3
    b.eq    .Lfs_check_rest
    add     x0, x0, #1
    b       .Lfs_scan
.Lfs_check_rest:
    mov     x8, #1
.Lfs_cmp:
    ldrb    w9, [x2, x8]
    cbz     w9, .Lfs_ret
    add     x10, x0, x8
    cmp     x10, x1
    b.hs    .Lfs_not_found
    ldrb    w11, [x10]
    cmp     w11, w9
    b.ne    .Lfs_next
    add     x8, x8, #1
    b       .Lfs_cmp
.Lfs_next:
    add     x0, x0, #1
    b       .Lfs_scan
.Lfs_found_cand:
    mov     x0, x7
    ret
.Lfs_not_found:
    mov     x0, #0
.Lfs_ret:
    ret

// starts_with(x0=ptr, x1=end, x2=prefix) -> x0 1/0
    .globl  starts_with
starts_with:
    mov     x3, #0
.Lsw_cmp:
    ldrb    w4, [x2, x3]
    cbz     w4, .Lsw_yes
    add     x5, x0, x3
    cmp     x5, x1
    b.hs    .Lsw_no
    ldrb    w6, [x5]
    cmp     w6, w4
    b.ne    .Lsw_no
    add     x3, x3, #1
    b       .Lsw_cmp
.Lsw_yes:
    mov     x0, #1
    ret
.Lsw_no:
    mov     x0, #0
    ret

// parse_u64_at(x0=ptr, x1=end) -> x0 value (skips spaces and quotes)
    .globl  parse_u64_at
parse_u64_at:
    mov     x2, #0                 // value
.Lpu_skip:
    cmp     x0, x1
    b.hs    .Lpu_done
    ldrb    w3, [x0]
    cmp     w3, #' '
    b.eq    .Lpu_skip1
    cmp     w3, #'"'
    b.ne    .Lpu_digits
.Lpu_skip1:
    add     x0, x0, #1
    b       .Lpu_skip
.Lpu_digits:
    cmp     x0, x1
    b.hs    .Lpu_done
    ldrb    w3, [x0]
    cmp     w3, #'0'
    b.lo    .Lpu_done
    cmp     w3, #'9'
    b.hi    .Lpu_done
    mov     x4, #10
    mul     x2, x2, x4
    sub     w3, w3, #'0'
    add     x2, x2, x3
    add     x0, x0, #1
    b       .Lpu_digits
.Lpu_done:
    mov     x0, x2
    ret

// hexval(w0) -> w0 value or 0xFF
    .globl  hexval
hexval:
    cmp     w0, #'0'
    b.lo    .Lhv_bad
    cmp     w0, #'9'
    b.ls    .Lhv_digit
    cmp     w0, #'a'
    b.lo    .Lhv_upper
    cmp     w0, #'f'
    b.hi    .Lhv_bad
    sub     w0, w0, #('a' - 10)
    ret
.Lhv_upper:
    cmp     w0, #'A'
    b.lo    .Lhv_bad
    cmp     w0, #'F'
    b.hi    .Lhv_bad
    sub     w0, w0, #('A' - 10)
    ret
.Lhv_digit:
    sub     w0, w0, #'0'
    ret
.Lhv_bad:
    mov     w0, #0xFF
    ret

// extract_string_field(x0=start,x1=end,x2=key,x3=out,x4=cap)
//   -> x0 length written, or -1 if key not found. JSON-unescapes value.
//   \uXXXX: x86 emits the byte if < 128, else '?' (no UTF-8/surrogates).
    .globl  extract_string_field
extract_string_field:
    stp     x29, x30, [sp, #-80]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    stp     x25, x26, [sp, #64]
    mov     x19, x1                // end
    mov     x20, x2                // key cursor
    mov     x21, x3                // out
    mov     x22, x4                // cap
    bl      find_sub
    cbz     x0, .Lesf_not_found
    mov     x23, x0                // pos
.Lesf_klen:
    ldrb    w9, [x20]
    cbz     w9, .Lesf_skip_ws
    add     x20, x20, #1
    add     x23, x23, #1
    b       .Lesf_klen
.Lesf_skip_ws:
    cmp     x23, x19
    b.hs    .Lesf_finish0
    ldrb    w9, [x23]
    cmp     w9, #' '
    b.eq    .Lesf_skip_ws1
    cmp     w9, #'"'
    b.ne    .Lesf_value_ready
    add     x23, x23, #1        // opening quote only, so "" stays empty
    b       .Lesf_value_ready
.Lesf_skip_ws1:
    add     x23, x23, #1
    b       .Lesf_skip_ws
.Lesf_value_ready:
    mov     x24, #0                // len
.Lesf_copy:
    cmp     x23, x19
    b.hs    .Lesf_finish
    ldrb    w9, [x23]
    cmp     w9, #'"'
    b.eq    .Lesf_finish
    cmp     w9, #'\\'
    b.eq    .Lesf_escape
    sub     x10, x22, #1
    cmp     x24, x10
    b.hs    .Lesf_skip_plain
    strb    w9, [x21, x24]
    add     x24, x24, #1
.Lesf_skip_plain:
    add     x23, x23, #1
    b       .Lesf_copy
.Lesf_escape:
    add     x23, x23, #1
    cmp     x23, x19
    b.hs    .Lesf_finish
    ldrb    w9, [x23]
    cmp     w9, #'u'
    b.eq    .Lesf_unicode
    cmp     w9, #'n'
    b.eq    .Lesf_esc_n
    cmp     w9, #'r'
    b.eq    .Lesf_esc_r
    cmp     w9, #'t'
    b.eq    .Lesf_esc_t
    cmp     w9, #'b'
    b.eq    .Lesf_esc_b
    cmp     w9, #'f'
    b.ne    .Lesf_emit
    mov     w9, #12
    b       .Lesf_emit
.Lesf_esc_n:
    mov     w9, #10
    b       .Lesf_emit
.Lesf_esc_r:
    mov     w9, #13
    b       .Lesf_emit
.Lesf_esc_t:
    mov     w9, #9
    b       .Lesf_emit
.Lesf_esc_b:
    mov     w9, #8
.Lesf_emit:
    sub     x10, x22, #1
    cmp     x24, x10
    b.hs    .Lesf_skip_emit
    strb    w9, [x21, x24]
    add     x24, x24, #1
.Lesf_skip_emit:
    add     x23, x23, #1
    b       .Lesf_copy
.Lesf_unicode:
    mov     x25, #0                // codepoint value
    mov     x26, #1                // i
.Lesf_uloop:
    cmp     x26, #5
    b.hs    .Lesf_udone
    add     x9, x23, x26
    cmp     x9, x19
    b.hs    .Lesf_udone
    ldrb    w0, [x23, x26]
    bl      hexval
    cmp     w0, #0xFF
    b.eq    .Lesf_udone
    lsl     x25, x25, #4
    orr     x25, x25, x0
    add     x26, x26, #1
    b       .Lesf_uloop
.Lesf_udone:
    add     x23, x23, #5           // x86 always advances 5
    cmp     x25, #128
    b.lo    .Lesf_uascii
    mov     w25, #'?'
.Lesf_uascii:
    sub     x10, x22, #1
    cmp     x24, x10
    b.hs    .Lesf_copy
    strb    w25, [x21, x24]
    add     x24, x24, #1
    b       .Lesf_copy
.Lesf_finish0:
    mov     x24, #0
.Lesf_finish:
    strb    wzr, [x21, x24]
    mov     x0, x24
    b       .Lesf_out
.Lesf_not_found:
    strb    wzr, [x21]
    mov     x0, #-1
.Lesf_out:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x23, x24, [sp, #48]
    ldp     x25, x26, [sp, #64]
    ldp     x29, x30, [sp], #80
    ret

// extract_u64_field(x0=start,x1=end,x2=key) -> x0 value; field_found=1/0
    .globl  extract_u64_field
extract_u64_field:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    str     x21, [sp, #32]
    mov     x19, x1                // end
    mov     x20, x2                // key cursor
    GS      xzr, field_found, x9
    bl      find_sub
    cbz     x0, .Leuf_not_found
    mov     x21, x0
.Leuf_klen:
    ldrb    w9, [x20]
    cbz     w9, .Leuf_parse
    add     x20, x20, #1
    add     x21, x21, #1
    b       .Leuf_klen
.Leuf_parse:
    mov     x0, x21
    mov     x1, x19
    bl      parse_u64_at
    mov     x9, #1
    GS      x9, field_found, x10
    b       .Leuf_out
.Leuf_not_found:
    mov     x0, #0
.Leuf_out:
    ldp     x19, x20, [sp, #16]
    ldr     x21, [sp, #32]
    ldp     x29, x30, [sp], #48
    ret

// extract_token_field(x0=start,x1=end,x2=key,x3=out,x4=cap) -> x0 len/-1
    .globl  extract_token_field
extract_token_field:
    stp     x29, x30, [sp, #-64]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    mov     x19, x1                // end
    mov     x20, x2                // key cursor
    mov     x21, x3                // out
    mov     x22, x4                // cap
    bl      find_sub
    cbz     x0, .Letf_not_found
    mov     x23, x0                // pos
.Letf_klen:
    ldrb    w9, [x20]
    cbz     w9, .Letf_skip
    add     x20, x20, #1
    add     x23, x23, #1
    b       .Letf_klen
.Letf_skip:
    cmp     x23, x19
    b.hs    .Letf_finish0
    ldrb    w9, [x23]
    cmp     w9, #' '
    b.ne    .Letf_copy
    add     x23, x23, #1
    b       .Letf_skip
.Letf_copy:
    mov     x24, #0                // len
.Letf_loop:
    cmp     x23, x19
    b.hs    .Letf_finish
    ldrb    w9, [x23]
    cmp     w9, #','
    b.eq    .Letf_finish
    cmp     w9, #'}'
    b.eq    .Letf_finish
    cmp     w9, #']'
    b.eq    .Letf_finish
    cmp     w9, #' '
    b.eq    .Letf_finish
    sub     x10, x22, #1
    cmp     x24, x10
    b.hs    .Letf_skipc
    strb    w9, [x21, x24]
    add     x24, x24, #1
.Letf_skipc:
    add     x23, x23, #1
    b       .Letf_loop
.Letf_finish:
    strb    wzr, [x21, x24]
    mov     x0, x24
    b       .Letf_out
.Letf_finish0:
    strb    wzr, [x21]
    mov     x0, #0
    b       .Letf_out
.Letf_not_found:
    strb    wzr, [x21]
    mov     x0, #-1
.Letf_out:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x23, x24, [sp, #48]
    ldp     x29, x30, [sp], #64
    ret

// append_body(x0=cstr)
    .globl  append_body
append_body:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    mov     x19, x0
    bl      strlen
    mov     x20, x0                // len
    GL      x9, body_len
    add     x9, x9, x20
    cmp     x9, #16384             // BODY_CAP, keep room for the NUL
    b.hs    .Lab_full
    GA      x0, body_buf
    GL      x9, body_len
    add     x0, x0, x9
    mov     x1, x19
    mov     x2, x20
    bl      memcpy
    GL      x9, body_len
    add     x9, x9, x20
    GS      x9, body_len, x10
    GA      x10, body_buf
    strb    wzr, [x10, x9]
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret
.Lab_full:
    mov     x9, #1
    GS      x9, too_long, x10
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

// append_body_escaped(x0=cstr) - JSON string escaping: quote, backslash,
// control chars as \n/\r/\t/\u00XX; UTF-8 bytes pass through.
    .globl  append_body_escaped
append_body_escaped:
    stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    str     x19, [sp, #16]
    mov     x19, x0
.Labe_loop:
    ldrb    w9, [x19]
    cbz     w9, .Labe_done
    GL      x11, body_len
    mov     x12, #16376            // BODY_CAP-8, longest escape is 6 bytes
    cmp     x11, x12
    b.hs    .Labe_full
    cmp     w9, #'"'
    b.eq    .Labe_esc
    cmp     w9, #'\\'
    b.eq    .Labe_esc
    cmp     w9, #10
    b.eq    .Labe_esc_n
    cmp     w9, #13
    b.eq    .Labe_esc_r
    cmp     w9, #9
    b.eq    .Labe_esc_t
    cmp     w9, #0x20
    b.lo    .Labe_esc_u
    b       .Labe_put
.Labe_esc_n:
    mov     w9, #'n'
    b       .Labe_esc2
.Labe_esc_r:
    mov     w9, #'r'
    b       .Labe_esc2
.Labe_esc_t:
    mov     w9, #'t'
.Labe_esc2:
    GA      x10, body_buf
    GL      x11, body_len
    add     x10, x10, x11
    mov     w12, #'\\'
    strb    w12, [x10]
    strb    w9, [x10, #1]
    add     x11, x11, #2
    GS      x11, body_len, x12
    add     x19, x19, #1
    b       .Labe_loop
.Labe_esc_u:
    GA      x10, body_buf
    GL      x11, body_len
    add     x10, x10, x11          // dst
    mov     w12, #'\\'
    strb    w12, [x10]
    mov     w12, #'u'
    strb    w12, [x10, #1]
    mov     w12, #'0'
    strb    w12, [x10, #2]
    strb    w12, [x10, #3]
    GA      x13, hex_digits
    lsr     w14, w9, #4
    ldrb    w14, [x13, x14]
    strb    w14, [x10, #4]
    and     w14, w9, #15
    ldrb    w14, [x13, x14]
    strb    w14, [x10, #5]
    add     x11, x11, #6
    GS      x11, body_len, x12
    add     x19, x19, #1
    b       .Labe_loop
.Labe_esc:
    GA      x10, body_buf
    GL      x11, body_len
    add     x10, x10, x11
    mov     w12, #'\\'
    strb    w12, [x10]
    add     x11, x11, #1
    GS      x11, body_len, x12
.Labe_put:
    ldrb    w9, [x19]
    GA      x10, body_buf
    GL      x11, body_len
    add     x10, x10, x11
    strb    w9, [x10]
    add     x11, x11, #1
    GS      x11, body_len, x12
    add     x19, x19, #1
    b       .Labe_loop
.Labe_full:
    mov     x9, #1
    GS      x9, too_long, x10
.Labe_done:
    GA      x10, body_buf
    GL      x11, body_len
    strb    wzr, [x10, x11]
    ldr     x19, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret

// set_header(x0=index, x1=prefix, x2=value or 0)
    .globl  set_header
set_header:
    stp     x29, x30, [sp, #-64]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    mov     x19, x0                // index
    mov     x20, x1                // prefix
    mov     x21, x2                // value
    GA      x22, hdr_bufs
    add     x22, x22, x19, lsl #13 // buf = hdr_bufs + index*8192
    mov     x0, x22
    mov     x1, x20
    bl      strcpy
    cbz     x21, .Lsh_store
    mov     x0, x20
    bl      strlen
    mov     x9, x0                 // prefix length
    mov     x0, x21
    bl      strlen
    add     x0, x0, x9
    cmp     x0, #8192              // HDR_CAP
    b.hs    .Lsh_full
    mov     x0, x22
    mov     x1, x21
    bl      strcat
    b       .Lsh_store
.Lsh_full:
    mov     x9, #1
    GS      x9, too_long, x10
.Lsh_store:
    GA      x9, hdr_ptrs
    str     x22, [x9, x19, lsl #3]
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x29, x30, [sp], #64
    ret

// term_headers(x0=count)
    .globl  term_headers
term_headers:
    GA      x1, hdr_ptrs
    str     xzr, [x1, x0, lsl #3]
    ret

// read_file(x0=path) -> x0 0 ok / 1 fail. Fills resp_buf/resp_len/resp_cap.
    .globl  read_file
read_file:
    stp     x29, x30, [sp, #-48]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    GA      x1, mode_rb
    bl      fopen
    cbz     x0, .Lrf_fail
    mov     x19, x0                // FILE*
    mov     x1, #0
    mov     x2, #2                 // SEEK_END
    bl      fseek
    mov     x0, x19
    bl      ftell
    mov     x20, x0                // size
    mov     x0, x19
    bl      rewind
    add     x0, x20, #1
    bl      malloc
    cbz     x0, .Lrf_fail_close
    GS      x0, resp_buf, x9
    add     x9, x20, #1
    GS      x9, resp_cap, x10
    GL      x0, resp_buf
    mov     x1, #1
    mov     x2, x20
    mov     x3, x19
    bl      fread
    GS      x0, resp_len, x9
    GL      x9, resp_buf
    strb    wzr, [x9, x0]
    mov     x0, x19
    bl      fclose
    mov     x0, #0
    b       .Lrf_out
.Lrf_fail_close:
    mov     x0, x19
    bl      fclose
.Lrf_fail:
    mov     x0, #1
.Lrf_out:
    ldp     x19, x20, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret


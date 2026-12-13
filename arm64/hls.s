// hls.s - AArch64 port of src/hls.inc (see ABI.md)
// NOTE: find_hls_rendition's x1 is the master END POINTER, as in x86
// (ABI.md says master_len - x86 semantics kept; do_hls is the only caller).
// MODE_AAC=1.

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
    .macro LD_STDERR reg
    adrp    \reg, it_stderr
    add     \reg, \reg, :lo12:it_stderr
    ldr     \reg, [\reg]
    .endm

// parse_extinf_ms(x0=ptr after "#EXTINF:", x1=end) -> x0 milliseconds
    .globl  parse_extinf_ms
parse_extinf_ms:
    mov     x2, #0                 // value
.Lpe_int_loop:
    cmp     x0, x1
    b.hs    .Lpe_done_int
    ldrb    w3, [x0]
    cmp     w3, #'0'
    b.lo    .Lpe_frac_check
    cmp     w3, #'9'
    b.hi    .Lpe_frac_check
    mov     x4, #10
    mul     x2, x2, x4
    sub     w3, w3, #'0'
    add     x2, x2, x3
    add     x0, x0, #1
    b       .Lpe_int_loop
.Lpe_frac_check:
    mov     x4, #1000
    mul     x2, x2, x4
    cmp     x0, x1
    b.hs    .Lpe_done
    ldrb    w3, [x0]
    cmp     w3, #'.'
    b.ne    .Lpe_done
    add     x0, x0, #1
    mov     x5, #100               // scale
.Lpe_frac_loop:
    cbz     x5, .Lpe_done
    cmp     x0, x1
    b.hs    .Lpe_done
    ldrb    w3, [x0]
    cmp     w3, #'0'
    b.lo    .Lpe_done
    cmp     w3, #'9'
    b.hi    .Lpe_done
    sub     w3, w3, #'0'
    mul     x3, x3, x5
    add     x2, x2, x3
    mov     x4, #10
    udiv    x5, x5, x4
    add     x0, x0, #1
    b       .Lpe_frac_loop
.Lpe_done_int:
    mov     x4, #1000
    mul     x2, x2, x4
.Lpe_done:
    mov     x0, x2
    ret

// line_contains(x0=line start, x1=line end, x2=needle) -> x0 1/0
    .globl  line_contains
line_contains:
    stp     x29, x30, [sp, #-16]!
    mov     x29, sp
    bl      find_sub
    cmp     x0, #0
    cset    x0, ne
    ldp     x29, x30, [sp], #16
    ret

// find_hls_rendition(x0=master, x1=master_end, x2=prefer_track 1/0)
//   -> x0 1 and media_buf filled, or 0
    .globl  find_hls_rendition
find_hls_rendition:
    stp     x29, x30, [sp, #-64]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    mov     x19, x0                // line start
    mov     x20, x1                // master end
    mov     x21, x2                // prefer track
.Lfhr_line_loop:
    cmp     x19, x20
    b.hs    .Lfhr_not_found
    mov     x22, x19               // line end
.Lfhr_eol:
    cmp     x22, x20
    b.hs    .Lfhr_have_line
    ldrb    w9, [x22]
    cmp     w9, #10
    b.eq    .Lfhr_have_line
    add     x22, x22, #1
    b       .Lfhr_eol
.Lfhr_have_line:
    mov     x0, x19
    mov     x1, x22
    GA      x2, hls_media
    bl      starts_with
    cbz     x0, .Lfhr_next_line
    mov     x0, x19
    mov     x1, x22
    GA      x2, hls_typeaudio
    bl      line_contains
    cbz     x0, .Lfhr_next_line
    mov     x0, x19
    mov     x1, x22
    GA      x2, hls_group234
    bl      line_contains
    cbz     x0, .Lfhr_next_line
    mov     x0, x19
    mov     x1, x22
    GA      x2, hls_uri
    bl      line_contains
    cbz     x0, .Lfhr_next_line
    cbz     x21, .Lfhr_take
    mov     x0, x19
    mov     x1, x22
    GA      x2, needle_buf
    bl      line_contains
    cbz     x0, .Lfhr_next_line
.Lfhr_take:
    mov     x0, x19
    mov     x1, x22
    GA      x2, hls_uri
    bl      find_sub
    add     x0, x0, #5             // past URI="
    GA      x10, media_buf
    mov     x9, #0                 // i
.Lfhr_copy_uri:
    add     x11, x0, x9
    cmp     x11, x22
    b.hs    .Lfhr_uri_done
    ldrb    w12, [x0, x9]
    cmp     w12, #'"'
    b.eq    .Lfhr_uri_done
    mov     x13, #8190
    cmp     x9, x13
    b.hs    .Lfhr_uri_done
    strb    w12, [x10, x9]
    add     x9, x9, #1
    b       .Lfhr_copy_uri
.Lfhr_uri_done:
    strb    wzr, [x10, x9]
    mov     x0, #1
    b       .Lfhr_out
.Lfhr_next_line:
    add     x19, x22, #1
    b       .Lfhr_line_loop
.Lfhr_not_found:
    mov     x0, #0
.Lfhr_out:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x29, x30, [sp], #64
    ret

// do_hls() -> x0 exit code. resp_buf holds the player response on entry.
    .globl  do_hls
do_hls:
    stp     x29, x30, [sp, #-96]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    stp     x25, x26, [sp, #64]
    GL      x0, resp_buf
    GL      x9, resp_len
    add     x1, x0, x9
    GA      x2, k_hlsmanifest
    GA      x3, manifest_buf
    mov     x4, #8192
    bl      extract_string_field
    cmp     x0, #0
    b.lt    .Ldh_no_manifest
    GA      x9, track_buf
    strb    wzr, [x9]
    GL      x26, mode              // saved mode
    mov     x9, #1                 // MODE_AAC
    GS      x9, mode, x10
    bl      pick_audio
    GS      x26, mode, x9
    cmp     x0, #0
    b.lt    .Ldh_fetch_master
    GL      x9, sel_itag
    cmp     x9, #140
    b.ne    .Ldh_fetch_master
    mov     x19, x0                // obj index
    bl      obj_range
    mov     x20, x1                // obj end
    GA      x2, k_audiotrack
    bl      find_sub
    cbz     x0, .Ldh_fetch_master
    mov     x1, x20
    GA      x2, k_id
    GA      x3, track_buf
    mov     x4, #256
    bl      extract_string_field
.Ldh_fetch_master:
    mov     x0, #0
    GA      x1, h_ua
    GL      x2, cli_ua
    bl      set_header
    mov     x0, #1
    bl      term_headers
    GA      x0, manifest_buf
    mov     x1, #0
    mov     x2, #0
    GA      x3, hdr_ptrs
    bl      http_request
    cbnz    w0, .Ldh_curl_err
    GL      x9, http_status
    cmp     x9, #200
    b.ne    .Ldh_http_err
    GL      x0, resp_len
    add     x0, x0, #1
    bl      malloc
    GS      x0, master_ptr, x9
    GL      x9, resp_len
    GS      x9, master_len, x10
    GL      x0, master_ptr
    GL      x1, resp_buf
    GL      x2, resp_len
    bl      memcpy
    GL      x9, master_ptr
    GL      x10, master_len
    strb    wzr, [x9, x10]
    GA      x9, track_buf
    ldrb    w9, [x9]
    cbz     w9, .Ldh_find_any
    GA      x0, needle_buf
    GA      x1, hls_track_pre
    bl      strcpy
    GA      x0, needle_buf
    GA      x1, track_buf
    bl      strcat
    GA      x0, needle_buf
    GA      x1, s_quote
    bl      strcat
    GL      x0, master_ptr
    GL      x9, master_len
    add     x1, x0, x9             // master end (x86 semantics)
    mov     x2, #1
    bl      find_hls_rendition
    cbnz    x0, .Ldh_fetch_media
.Ldh_find_any:
    GL      x0, master_ptr
    GL      x9, master_len
    add     x1, x0, x9
    mov     x2, #0
    bl      find_hls_rendition
    cbz     x0, .Ldh_no_audio
.Ldh_fetch_media:
    mov     x0, #0
    GA      x1, h_ua
    GL      x2, cli_ua
    bl      set_header
    mov     x0, #1
    bl      term_headers
    GA      x0, media_buf
    mov     x1, #0
    mov     x2, #0
    GA      x3, hdr_ptrs
    bl      http_request
    cbnz    w0, .Ldh_curl_err
    GL      x9, http_status
    cmp     x9, #200
    b.ne    .Ldh_http_err
    GL      x23, resp_buf           // cur
    GL      x9, resp_len
    add     x24, x23, x9           // end
    mov     x21, #0                // at_ms
    mov     x22, #0                // pending dur_ms
    mov     x25, #0                // segment count
.Ldh_seg_line:
    cmp     x23, x24
    b.hs    .Ldh_seg_done
    mov     x20, x23               // line end
.Ldh_eol:
    cmp     x20, x24
    b.hs    .Ldh_have
    ldrb    w9, [x20]
    cmp     w9, #10
    b.eq    .Ldh_have
    add     x20, x20, #1
    b       .Ldh_eol
.Ldh_have:
    cmp     x20, x23
    b.ls    .Ldh_check
    sub     x9, x20, #1
    ldrb    w9, [x9]
    cmp     w9, #13
    b.ne    .Ldh_check
    sub     x20, x20, #1           // strip CR (x86 quirk kept)
.Ldh_check:
    cmp     x20, x23
    b.eq    .Ldh_next_seg
    mov     x0, x23
    mov     x1, x20
    GA      x2, hls_extinf
    bl      starts_with
    cbnz    x0, .Ldh_extinf
    ldrb    w9, [x23]
    cmp     w9, #'#'
    b.eq    .Ldh_next_seg
    GA      x10, seg_buf
    mov     x9, #0                 // i
.Ldh_copy_seg:
    add     x11, x23, x9
    cmp     x11, x20
    b.hs    .Ldh_seg_copied
    ldrb    w12, [x23, x9]
    mov     x13, #8190
    cmp     x9, x13
    b.hs    .Ldh_seg_copied
    strb    w12, [x10, x9]
    add     x9, x9, #1
    b       .Ldh_copy_seg
.Ldh_seg_copied:
    strb    wzr, [x10, x9]
    GA      x0, fmt_seg
    mov     x1, x21
    GA      x2, seg_buf
    bl      it_printf
    add     x21, x21, x22
    mov     x22, #0
    add     x25, x25, #1
    b       .Ldh_next_seg
.Ldh_extinf:
    add     x0, x23, #8            // past "#EXTINF:"
    mov     x1, x20
    bl      parse_extinf_ms
    mov     x22, x0
.Ldh_next_seg:
    add     x23, x20, #1
    cmp     x20, x24
    b.hs    .Ldh_seg_done
    b       .Ldh_seg_line
.Ldh_seg_done:
    GA      x0, fmt_hls_total
    mov     x1, x25
    mov     x2, x21
    bl      it_printf
    cbz     x25, .Ldh_no_audio
    mov     x0, #0
    b       .Ldh_out
.Ldh_no_manifest:
    GA      x1, msg_no_hls
    LD_STDERR x0
    bl      it_fprintf
    mov     x0, #3
    b       .Ldh_out
.Ldh_no_audio:
    GA      x1, msg_no_hls_audio
    LD_STDERR x0
    bl      it_fprintf
    mov     x0, #3
    b       .Ldh_out
.Ldh_curl_err:
    bl      curl_easy_strerror      // w0 = curl code in
    mov     x2, x0
    GA      x1, fmt_curl_err
    LD_STDERR x0
    bl      it_fprintf
    mov     x0, #4
    b       .Ldh_out
.Ldh_http_err:
    GL      x2, http_status
    GA      x1, fmt_http_err
    LD_STDERR x0
    bl      it_fprintf
    mov     x0, #4
.Ldh_out:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x23, x24, [sp, #48]
    ldp     x25, x26, [sp, #64]
    ldp     x29, x30, [sp], #96
    ret


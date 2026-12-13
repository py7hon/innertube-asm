// api.s - AArch64 port of src/api.inc (player/album requests, playability,
// visitor cache, id validation, HTTP error reporting). See ABI.md.
// GNU as, AAPCS64, PIC (extern globals + it_stderr via GOT).

    // All ADR/LDG/STG targets in this file are extern globals from
    // data.s, so address them through the GOT (adrp :got:/ldr
    // :got_lo12:): plain adrp/add :lo12: against a preemptible symbol
    // cannot link into a shared object without -Bsymbolic.
    .macro ADR reg, sym
        adrp \reg, \sym
        add  \reg, \reg, :lo12:\sym
    .endm
    .macro LDG reg, sym
        adrp x16, \sym
        add  x16, x16, :lo12:\sym
        ldr  \reg, [x16]
    .endm
    .macro STG reg, sym
        adrp x16, \sym
        add  x16, x16, :lo12:\sym
        str  \reg, [x16]
    .endm
    .macro LDSTDERR reg
        adrp \reg, it_stderr
        add  \reg, \reg, :lo12:it_stderr
        ldr  \reg, [\reg]
    .endm

    .text
    .align 2

// player_request() -> w0 curl code. POST /player.
    .globl player_request
player_request:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    STG xzr, too_long
    STG xzr, body_len
    ADR x16, body_buf
    strb wzr, [x16]
    ADR x0, body_p1
    bl append_body
    LDG x0, cli_name
    bl append_body
    ADR x0, body_p2
    bl append_body
    LDG x0, cli_version
    bl append_body
    ADR x0, body_p3
    bl append_body
    LDG x0, cli_model
    bl append_body
    ADR x0, body_p4
    bl append_body
    LDG x0, cli_ua
    bl append_body
    ADR x0, body_p5
    bl append_body
    LDG x0, cli_os
    bl append_body
    ADR x0, body_p6
    bl append_body
    LDG x0, cli_osver
    bl append_body
    ADR x0, body_p7
    bl append_body
    LDG x0, visitor_ptr
    bl append_body_escaped
    ADR x0, body_p8
    bl append_body
    LDG x0, id_ptr
    bl append_body_escaped
    ADR x0, body_p9
    bl append_body

    mov x0, 0
    ADR x1, h_ua
    LDG x2, cli_ua
    bl set_header
    mov x0, 1
    ADR x1, h_name
    LDG x2, cli_id
    bl set_header
    mov x0, 2
    ADR x1, h_version
    LDG x2, cli_version
    bl set_header
    mov x0, 3
    ADR x1, h_visitor
    LDG x2, visitor_ptr
    bl set_header
    mov x0, 4
    ADR x1, h_origin
    mov x2, 0
    bl set_header
    mov x0, 5
    ADR x1, h_ct
    mov x2, 0
    bl set_header
    mov x0, 6
    bl term_headers
    LDG x9, too_long
    cbnz x9, .Lpr_too_long

    ADR x0, url_player
    ADR x1, body_buf
    LDG x2, body_len
    ADR x3, hdr_ptrs
    bl http_request
    ldp x29, x30, [sp], 16
    ret
.Lpr_too_long:
    mov w0, #-2                 // E_TOO_LONG
    ldp x29, x30, [sp], 16
    ret

// album_request() -> w0 curl code. POST /next as ANDROID_VR.
    .globl album_request
album_request:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    STG xzr, too_long
    STG xzr, body_len
    ADR x16, body_buf
    strb wzr, [x16]
    ADR x0, album_p1
    bl append_body
    LDG x0, id_ptr
    bl append_body_escaped
    ADR x0, album_p2
    bl append_body

    mov x0, 0
    ADR x1, h_ua
    ADR x2, ua_androidvr
    bl set_header
    mov x0, 1
    ADR x1, h_name
    ADR x2, s_28
    bl set_header
    mov x0, 2
    ADR x1, h_version
    ADR x2, s_androidvr_ver
    bl set_header
    mov x0, 3
    ADR x1, h_ct
    mov x2, 0
    bl set_header
    mov x0, 4
    bl term_headers
    LDG x9, too_long
    cbnz x9, .Lar_too_long

    ADR x0, url_next
    ADR x1, body_buf
    LDG x2, body_len
    ADR x3, hdr_ptrs
    bl http_request
    ldp x29, x30, [sp], 16
    ret
.Lar_too_long:
    mov w0, #-2                 // E_TOO_LONG
    ldp x29, x30, [sp], 16
    ret

// check_playability() -> w0 0 if OK (or absent), 3 if refused.
// Fills status_buf/reason_buf.
    .globl check_playability
check_playability:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADR x2, k_playability
    bl find_sub
    cbz x0, .Lcp_ok
    mov x19, x0                 // playability ptr
    LDG x20, resp_buf
    LDG x9, resp_len
    add x20, x20, x9            // end
    mov x0, x19
    mov x1, x20
    ADR x2, k_status
    ADR x3, status_buf
    mov x4, 128
    bl extract_string_field
    cmp x0, 0
    b.lt .Lcp_ok
    ADR x0, status_buf
    ADR x1, s_ok
    bl strcmp
    cbz w0, .Lcp_ok
    mov x0, x19
    mov x1, x20
    ADR x2, k_reason
    ADR x3, reason_buf
    mov x4, 1024
    bl extract_string_field
    mov w0, 3
    b .Lcp_ret
.Lcp_ok:
    mov w0, 0
.Lcp_ret:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// print_refused(): print status/reason captured by check_playability.
    .globl print_refused
print_refused:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    LDSTDERR x0
    ADR x1, fmt_refused
    ADR x2, status_buf
    ADR x3, reason_buf
    bl it_fprintf
    ldp x29, x30, [sp], 16
    ret

// load_cache_file(x0=path, x1=out, x2=cap) -> w0 0 ok / 1 none.
// --no-cache (no_cache != 0) disables. Trims at first byte <= 32;
// '"' or '\\' anywhere before that makes it invalid.
    .globl load_cache_file
load_cache_file:
    stp x29, x30, [sp, -48]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    stp x21, x22, [sp, 32]
    LDG x9, no_cache
    cbnz x9, .Llcf_none
    mov x19, x1                 // out
    mov x20, x2                 // cap
    ADR x1, mode_rb
    bl fopen
    cbz x0, .Llcf_none
    mov x21, x0                 // FILE*
    mov x0, x19
    mov x1, 1
    sub x2, x20, 1
    mov x3, x21
    bl fread
    mov x22, x0                 // n
    mov x0, x21
    bl fclose
    cmp x22, 0
    b.le .Llcf_none
    strb wzr, [x19, x22]
    mov x9, 0                   // i
.Llcf_scan:
    cmp x9, x22
    b.hs .Llcf_ok
    ldrb w10, [x19, x9]
    cmp w10, 32
    b.ls .Llcf_trim
    cmp w10, '"'
    b.eq .Llcf_none
    cmp w10, 92                 // backslash
    b.eq .Llcf_none
    add x9, x9, 1
    b .Llcf_scan
.Llcf_trim:
    cbz x9, .Llcf_none
    strb wzr, [x19, x9]
.Llcf_ok:
    mov w0, 0
    b .Llcf_ret
.Llcf_none:
    mov w0, 1
.Llcf_ret:
    ldp x21, x22, [sp, 32]
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 48
    ret

// save_cache_file(x0=path, x1=value)
    .globl save_cache_file
save_cache_file:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    LDG x9, no_cache
    cbnz x9, .Lscf_done
    ldrb w9, [x1]
    cbz w9, .Lscf_done
    mov x19, x1                 // value
    ADR x1, mode_wb
    bl fopen
    cbz x0, .Lscf_done
    mov x20, x0                 // FILE*
    mov x0, x19
    bl strlen
    mov x2, x0                  // len
    mov x0, x19
    mov x1, 1
    mov x3, x20
    bl it_fwrite
    mov x0, x20
    bl fclose
.Lscf_done:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// load_visitor_cache() -> w0 0 loaded / 1 none
    .globl load_visitor_cache
load_visitor_cache:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    ADR x0, cache_file
    ADR x1, visitor_buf
    mov x2, 1024
    bl load_cache_file
    cbnz w0, .Llvc_none
    ADR x9, visitor_buf
    STG x9, visitor_ptr
    mov w0, 0
    b .Llvc_ret
.Llvc_none:
    mov w0, 1
.Llvc_ret:
    ldp x29, x30, [sp], 16
    ret

// save_visitor_cache()
    .globl save_visitor_cache
save_visitor_cache:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    ADR x0, cache_file
    LDG x1, visitor_ptr
    bl save_cache_file
    ldp x29, x30, [sp], 16
    ret

// fetch_visitor() -> w0 0 ok / 1 fail. Sets visitor_ptr to visitor_buf.
    .globl fetch_visitor
fetch_visitor:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    mov x0, 0
    ADR x1, h_ua
    ADR x2, ua_chrome
    bl set_header
    mov x0, 1
    ADR x1, h_cookie
    ADR x2, s_consent
    bl set_header
    mov x0, 2
    bl term_headers
    ADR x0, url_music
    mov x1, 0
    mov x2, 0
    ADR x3, hdr_ptrs
    bl http_request
    cbnz w0, .Lfv_fail
    LDG x9, http_status
    cmp x9, 200
    b.ne .Lfv_fail
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADR x2, k_visitor_page
    ADR x3, visitor_buf
    mov x4, 1024
    bl extract_string_field
    cmp x0, 0
    b.le .Lfv_fail
    ADR x9, visitor_buf
    STG x9, visitor_ptr
    bl save_visitor_cache
    mov w0, 0
    b .Lfv_ret
.Lfv_fail:
    mov w0, 1
.Lfv_ret:
    ldp x29, x30, [sp], 16
    ret

// valid_id(x0=cstr) -> w0 1/0 ([A-Za-z0-9_-]+). Leaf.
    .globl valid_id
valid_id:
    mov x1, 0                   // i
.Lvi_loop:
    ldrb w2, [x0, x1]
    cbz w2, .Lvi_end
    sub w3, w2, 'A'
    cmp w3, 25
    b.ls .Lvi_ok_char
    sub w3, w2, 'a'
    cmp w3, 25
    b.ls .Lvi_ok_char
    sub w3, w2, '0'
    cmp w3, 9
    b.ls .Lvi_ok_char
    cmp w2, '-'
    b.eq .Lvi_ok_char
    cmp w2, '_'
    b.eq .Lvi_ok_char
    mov w0, 0
    ret
.Lvi_ok_char:
    add x1, x1, 1
    b .Lvi_loop
.Lvi_end:
    cbz x1, .Lvi_empty
    mov w0, 1
    ret
.Lvi_empty:
    mov w0, 0
    ret

// report_http(x0=curl code) -> w0 exit code (0 if ok, else prints + 4)
    .globl report_http
report_http:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    cmp w0, #-2                 // E_TOO_LONG
    b.eq .Lrh_too_long
    cbnz w0, .Lrh_curl_err
    LDG x9, http_status
    cmp x9, 200
    b.ne .Lrh_http_err
    mov w0, 0
    b .Lrh_ret
.Lrh_curl_err:
    bl curl_easy_strerror       // x0 = curl code in, strerror out
    mov x2, x0
    LDSTDERR x0
    ADR x1, fmt_curl_err
    bl it_fprintf
    mov w0, 4
    b .Lrh_ret
.Lrh_http_err:
    LDG x2, http_status
    LDSTDERR x0
    ADR x1, fmt_http_err
    bl it_fprintf
    mov w0, 4
.Lrh_too_long:
    LDSTDERR x0
    ADR x1, msg_too_long
    bl it_fprintf
    mov w0, 2
.Lrh_ret:
    ldp x29, x30, [sp], 16
    ret


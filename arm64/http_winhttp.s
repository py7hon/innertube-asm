// http_winhttp.s - Windows ARM64 WinHTTP transport for innertube-asm.
// Mirror of src/http_winhttp.inc (x86): persistent session,
// WINHTTP_ACCESS_TYPE_DEFAULT_PROXY first (avoids WPAD lookup) with
// AUTOMATIC_PROXY fallback, 8s timeouts, gzip/deflate decompression
// option, ASCII->UTF16 widening, lazy winhttp.dll load via
// LoadLibraryA/GetProcAddress (KERNEL32-only imports).
// Contract (same as http_curl.s): http_request(url, body/0, body_len,
// hdr_ptrs) -> 0 ok, else WinHTTP/GetLastError code; resp_buf/resp_len
// filled (NUL-terminated), http_status filled. Core report_http
// treats 0 as ok and anything else as a transport error.
// Externs: resp_buf resp_len resp_cap http_status cli_ua (data.s),
// malloc realloc strlen (win32_runtime.s).
// GNU as syntax, clang --target=aarch64-pc-windows-msvc. x18 untouched.

    .section .rdata,"dr"
    .align 1
wh_verb_get:  .short 'G', 'E', 'T', 0
wh_verb_post: .short 'P', 'O', 'S', 'T', 0
    .align 2
wh_decomp_flags: .word 3             // WINHTTP_DECOMPRESSION_FLAG_GZIP|DEFLATE
wh_s_crlf:    .asciz "\r\n"
wh_h_accept_gzip: .asciz "Accept-Encoding: gzip\r\n"
wh_s_winhttp_dll: .asciz "winhttp.dll"
wh_n0:  .asciz "WinHttpOpen"
wh_n1:  .asciz "WinHttpConnect"
wh_n2:  .asciz "WinHttpOpenRequest"
wh_n3:  .asciz "WinHttpSendRequest"
wh_n4:  .asciz "WinHttpReceiveResponse"
wh_n5:  .asciz "WinHttpQueryHeaders"
wh_n6:  .asciz "WinHttpQueryDataAvailable"
wh_n7:  .asciz "WinHttpReadData"
wh_n8:  .asciz "WinHttpCloseHandle"
wh_n9:  .asciz "WinHttpSetTimeouts"
wh_n10: .asciz "WinHttpSetOption"

    .data
    .align 3
wh_winhttp_names:
    .quad wh_n0, wh_n1, wh_n2, wh_n3, wh_n4, wh_n5
    .quad wh_n6, wh_n7, wh_n8, wh_n9, wh_n10, 0

    .bss
    .align 4
wh_host_buf:  .skip 512
wh_path_buf:  .skip 8192
wh_hdr_block: .skip 32768
wh_host_w:    .skip 1024             // 512 wide chars
wh_path_w:    .skip 16384            // 8192 wide chars
wh_hdr_w:     .skip 65536            // 32768 wide chars (widen caps 8192)
wh_ua_w:      .skip 1024
    .align 3
wh_url_port:   .skip 8
wh_url_secure: .skip 8
wh_g_hSession: .skip 8
wh_h_winhttp:  .skip 8
wh_winhttp_ptrs:
wh_p_open:        .skip 8
wh_p_connect:     .skip 8
wh_p_open_req:    .skip 8
wh_p_send:        .skip 8
wh_p_receive:     .skip 8
wh_p_query_hdr:   .skip 8
wh_p_query_avail: .skip 8
wh_p_read:        .skip 8
wh_p_close:       .skip 8
wh_p_timeouts:    .skip 8
wh_p_set_option:  .skip 8

    .text

// ensure_winhttp -> w0 0 ok / 1 fail (lazy, once)
ensure_winhttp:
    adrp x9, wh_h_winhttp
    add  x9, x9, :lo12:wh_h_winhttp
    ldr  x10, [x9]
    cbnz x10, .Lwh_ensure_ok
    stp  x29, x30, [sp, #-48]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    str  x21, [sp, #32]
    adrp x0, wh_s_winhttp_dll
    add  x0, x0, :lo12:wh_s_winhttp_dll
    bl   LoadLibraryA
    cbz  x0, .Lwh_ensure_fail
    mov  x19, x0                     // hModule
    adrp x9, wh_h_winhttp
    add  x9, x9, :lo12:wh_h_winhttp
    str  x19, [x9]
    adrp x20, wh_winhttp_names
    add  x20, x20, :lo12:wh_winhttp_names
    adrp x21, wh_winhttp_ptrs
    add  x21, x21, :lo12:wh_winhttp_ptrs
    mov  x9, #0                      // index (kept in stack slot)
    str  x9, [sp, #40]
.Lwh_ensure_loop:
    ldr  x9, [sp, #40]
    ldr  x1, [x20, x9, lsl #3]
    cbz  x1, .Lwh_ensure_done
    mov  x0, x19
    bl   GetProcAddress
    cbz  x0, .Lwh_ensure_fail
    ldr  x9, [sp, #40]
    str  x0, [x21, x9, lsl #3]
    add  x9, x9, #1
    str  x9, [sp, #40]
    b    .Lwh_ensure_loop
.Lwh_ensure_done:
    mov  w0, #0
    b    .Lwh_ensure_out
.Lwh_ensure_fail:
    mov  w0, #1
.Lwh_ensure_out:
    ldr  x21, [sp, #32]
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #48
    ret
.Lwh_ensure_ok:
    mov  w0, #0
    ret

// widen(x0=narrow cstr, x1=wide out, x2=max chars incl NUL) ASCII only
widen:
    mov  x9, #0
    sub  x10, x2, #1
.Lwiden_loop:
    cmp  x9, x10
    b.hs .Lwiden_term
    ldrb w11, [x0, x9]
    cbz  w11, .Lwiden_term
    strh w11, [x1, x9, lsl #1]
    add  x9, x9, #1
    b    .Lwiden_loop
.Lwiden_term:
    strh wzr, [x1, x9, lsl #1]
    ret

// append_bounded(x0=dst, x1=cap incl NUL, x2=src): bounded strcat.
// (x86 used unbounded w_strcat into the 32K hdr_block; bounding is a
// deliberate hardening, header content is unchanged when it fits.)
append_bounded:
    mov  x9, #0                      // dst length
.Lab_scan:
    ldrb w10, [x0, x9]
    cbz  w10, .Lab_copy
    add  x9, x9, #1
    b    .Lab_scan
.Lab_copy:
    sub  x10, x1, #1                 // max index
    mov  x11, #0
.Lab_loop:
    cmp  x9, x10
    b.hs .Lab_term
    ldrb w12, [x2, x11]
    cbz  w12, .Lab_term
    strb w12, [x0, x9]
    add  x9, x9, #1
    add  x11, x11, #1
    b    .Lab_loop
.Lab_term:
    strb wzr, [x0, x9]
    ret

// parse_url(x0=url) -> w0 0 ok / 1 bad. Fills wh_host_buf, wh_path_buf,
// wh_url_port, wh_url_secure. Mirror of x86 parse_url.
parse_url:
    mov  x9, x0                      // cursor
    ldrb w10, [x9]
    cmp  w10, #'h'
    b.ne .Lpu_bad
    ldrb w10, [x9, #1]
    cmp  w10, #'t'
    b.ne .Lpu_bad
    ldrb w10, [x9, #2]
    cmp  w10, #'t'
    b.ne .Lpu_bad
    ldrb w10, [x9, #3]
    cmp  w10, #'p'
    b.ne .Lpu_bad
    ldrb w10, [x9, #4]
    cmp  w10, #'s'
    b.eq .Lpu_https
    cmp  w10, #':'
    b.ne .Lpu_bad
    ldrb w10, [x9, #5]
    cmp  w10, #'/'
    b.ne .Lpu_bad
    ldrb w10, [x9, #6]
    cmp  w10, #'/'
    b.ne .Lpu_bad
    add  x9, x9, #7
    mov  x11, #80
    mov  x12, #0
    b    .Lpu_store
.Lpu_https:
    ldrb w10, [x9, #5]
    cmp  w10, #':'
    b.ne .Lpu_bad
    ldrb w10, [x9, #6]
    cmp  w10, #'/'
    b.ne .Lpu_bad
    ldrb w10, [x9, #7]
    cmp  w10, #'/'
    b.ne .Lpu_bad
    add  x9, x9, #8
    mov  x11, #443
    mov  x12, #1
.Lpu_store:
    adrp x13, wh_url_port
    add  x13, x13, :lo12:wh_url_port
    str  x11, [x13]
    adrp x13, wh_url_secure
    add  x13, x13, :lo12:wh_url_secure
    str  x12, [x13]
    adrp x13, wh_host_buf
    add  x13, x13, :lo12:wh_host_buf
    mov  x14, #0                     // host idx
.Lpu_host_loop:
    ldrb w10, [x9]
    cbz  w10, .Lpu_host_done
    cmp  w10, #'/'
    b.eq .Lpu_host_done
    cmp  w10, #':'
    b.eq .Lpu_port
    cmp  x14, #510
    b.hs .Lpu_host_next
    strb w10, [x13, x14]
    add  x14, x14, #1
.Lpu_host_next:
    add  x9, x9, #1
    b    .Lpu_host_loop
.Lpu_port:
    strb wzr, [x13, x14]
    add  x9, x9, #1
    mov  x11, #0                     // port value
.Lpu_port_loop:
    ldrb w10, [x9]
    sub  w15, w10, #'0'
    cmp  w15, #9
    b.hi .Lpu_port_done
    mov  x12, #10
    mul  x11, x11, x12
    add  x11, x11, x15
    add  x9, x9, #1
    b    .Lpu_port_loop
.Lpu_port_done:
    cbz  x11, .Lpu_path
    adrp x13, wh_url_port
    add  x13, x13, :lo12:wh_url_port
    str  x11, [x13]
    b    .Lpu_path
.Lpu_host_done:
    strb wzr, [x13, x14]
.Lpu_path:
    adrp x13, wh_host_buf
    add  x13, x13, :lo12:wh_host_buf
    ldrb w10, [x13]
    cbz  w10, .Lpu_bad               // empty host
    adrp x13, wh_path_buf
    add  x13, x13, :lo12:wh_path_buf
    ldrb w10, [x9]
    cbnz w10, .Lpu_path_copy
    mov  w10, #'/'
    strb w10, [x13]
    strb wzr, [x13, #1]
    mov  w0, #0
    ret
.Lpu_path_copy:
    mov  x14, #0
.Lpu_path_loop:
    ldrb w10, [x9]
    cbz  w10, .Lpu_path_done
    mov  x15, #8190
    cmp  x14, x15
    b.hs .Lpu_path_next
    strb w10, [x13, x14]
    add  x14, x14, #1
.Lpu_path_next:
    add  x9, x9, #1
    b    .Lpu_path_loop
.Lpu_path_done:
    strb wzr, [x13, x14]
    mov  w0, #0
    ret
.Lpu_bad:
    mov  w0, #1
    ret

// http_request(x0=url, x1=body/0, x2=body_len, x3=hdr_ptrs)
//   -> x0 0 ok, else WinHTTP/GetLastError code.
// Frame locals: [sp+32] hConnect, [sp+40] hRequest, [sp+48] err,
// [sp+56] hdr_len, [sp+64] status, [sp+72] status_len,
// [sp+80] avail, [sp+88] readn. All WinHTTP calls take <=7 args,
// so everything travels in x0-x6 (AAPCS64, no shadow space).
    .globl http_request
http_request:
    sub  sp, sp, #192
    stp  x29, x30, [sp, #176]
    mov  x29, sp
    stp  x19, x20, [sp, #160]
    stp  x21, x22, [sp, #144]
    stp  x23, x24, [sp, #128]
    stp  x25, x26, [sp, #112]
    stp  x27, x28, [sp, #96]
    mov  x19, x0                     // url
    mov  x20, x1                     // body
    mov  x21, x2                     // body_len
    mov  x22, x3                     // hdr_ptrs
    str  xzr, [sp, #32]              // hConnect
    str  xzr, [sp, #40]              // hRequest
    str  xzr, [sp, #48]              // err
    bl   ensure_winhttp
    cbnz w0, .Lhr_fail_last
    adrp x9, resp_len
    add  x9, x9, :lo12:resp_len
    str  xzr, [x9]
    adrp x9, http_status
    add  x9, x9, :lo12:http_status
    str  xzr, [x9]
    adrp x9, resp_buf
    add  x9, x9, :lo12:resp_buf
    ldr  x10, [x9]
    cbnz x10, .Lhr_have_buf
    mov  x0, #524288                 // 512K initial response buffer
    bl   malloc
    cbz  x0, .Lhr_fail_mem
    adrp x9, resp_buf
    add  x9, x9, :lo12:resp_buf
    str  x0, [x9]
    adrp x9, resp_cap
    add  x9, x9, :lo12:resp_cap
    mov  x10, #524288
    str  x10, [x9]
.Lhr_have_buf:
    adrp x9, resp_buf
    add  x9, x9, :lo12:resp_buf
    ldr  x9, [x9]
    strb wzr, [x9]
    mov  x0, x19
    bl   parse_url
    cbz  w0, .Lhr_parsed
    mov  x9, #87                     // ERROR_INVALID_PARAMETER
    str  x9, [sp, #48]
    b    .Lhr_cleanup
.Lhr_parsed:
    adrp x0, wh_host_buf
    add  x0, x0, :lo12:wh_host_buf
    adrp x1, wh_host_w
    add  x1, x1, :lo12:wh_host_w
    mov  x2, #512
    bl   widen
    adrp x0, wh_path_buf
    add  x0, x0, :lo12:wh_path_buf
    adrp x1, wh_path_w
    add  x1, x1, :lo12:wh_path_w
    mov  x2, #8192
    bl   widen
    adrp x9, cli_ua
    add  x9, x9, :lo12:cli_ua
    ldr  x0, [x9]
    adrp x1, wh_ua_w
    add  x1, x1, :lo12:wh_ua_w
    mov  x2, #512
    bl   widen
    // header block: each hdr_ptrs[i] + CRLF, then Accept-Encoding
    adrp x9, wh_hdr_block
    add  x9, x9, :lo12:wh_hdr_block
    strb wzr, [x9]
    mov  x24, #0                     // header index
.Lhr_hdr_loop:
    ldr  x9, [x22, x24, lsl #3]
    cbz  x9, .Lhr_hdr_done
    adrp x0, wh_hdr_block
    add  x0, x0, :lo12:wh_hdr_block
    mov  x1, #32768
    mov  x2, x9
    bl   append_bounded
    adrp x0, wh_hdr_block
    add  x0, x0, :lo12:wh_hdr_block
    mov  x1, #32768
    adrp x2, wh_s_crlf
    add  x2, x2, :lo12:wh_s_crlf
    bl   append_bounded
    add  x24, x24, #1
    b    .Lhr_hdr_loop
.Lhr_hdr_done:
    adrp x0, wh_hdr_block
    add  x0, x0, :lo12:wh_hdr_block
    mov  x1, #32768
    adrp x2, wh_h_accept_gzip
    add  x2, x2, :lo12:wh_h_accept_gzip
    bl   append_bounded
    adrp x0, wh_hdr_block
    add  x0, x0, :lo12:wh_hdr_block
    bl   strlen
    str  x0, [sp, #56]               // hdr_len (chars)
    adrp x0, wh_hdr_block
    add  x0, x0, :lo12:wh_hdr_block
    adrp x1, wh_hdr_w
    add  x1, x1, :lo12:wh_hdr_w
    mov  x2, #8192
    bl   widen
    // persistent session
    adrp x9, wh_g_hSession
    add  x9, x9, :lo12:wh_g_hSession
    ldr  x23, [x9]
    cbnz x23, .Lhr_session_ok
    adrp x0, wh_ua_w
    add  x0, x0, :lo12:wh_ua_w
    mov  w1, #0                      // WINHTTP_ACCESS_TYPE_DEFAULT_PROXY
    mov  x2, #0
    mov  x3, #0
    mov  x4, #0                      // dwFlags
    adrp x16, wh_p_open
    add  x16, x16, :lo12:wh_p_open
    ldr  x16, [x16]
    blr  x16
    cbnz x0, .Lhr_store_session
    adrp x0, wh_ua_w
    add  x0, x0, :lo12:wh_ua_w
    mov  w1, #4                      // WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY
    mov  x2, #0
    mov  x3, #0
    mov  x4, #0                      // dwFlags
    adrp x16, wh_p_open
    add  x16, x16, :lo12:wh_p_open
    ldr  x16, [x16]
    blr  x16
    cbz  x0, .Lhr_fail_last
.Lhr_store_session:
    mov  x23, x0
    adrp x9, wh_g_hSession
    add  x9, x9, :lo12:wh_g_hSession
    str  x23, [x9]
    mov  x0, x23
    mov  w1, #8000                   // resolve timeout
    mov  w2, #8000                   // connect timeout
    mov  w3, #8000                   // send timeout
    mov  w4, #8000                   // receive timeout
    adrp x16, wh_p_timeouts
    add  x16, x16, :lo12:wh_p_timeouts
    ldr  x16, [x16]
    blr  x16
.Lhr_session_ok:
    mov  x0, x23
    adrp x1, wh_host_w
    add  x1, x1, :lo12:wh_host_w
    adrp x9, wh_url_port
    add  x9, x9, :lo12:wh_url_port
    ldr  w2, [x9]
    mov  x3, #0
    adrp x16, wh_p_connect
    add  x16, x16, :lo12:wh_p_connect
    ldr  x16, [x16]
    blr  x16
    cbz  x0, .Lhr_fail_last
    str  x0, [sp, #32]               // hConnect
    adrp x1, wh_verb_get
    add  x1, x1, :lo12:wh_verb_get
    cbz  x20, .Lhr_verb_ok
    adrp x1, wh_verb_post
    add  x1, x1, :lo12:wh_verb_post
.Lhr_verb_ok:
    ldr  x0, [sp, #32]
    adrp x2, wh_path_w
    add  x2, x2, :lo12:wh_path_w
    mov  x3, #0                      // pwszVersion
    mov  x4, #0                      // pwszReferrer
    mov  x5, #0                      // ppwszAcceptTypes
    // AAPCS64: args 5..7 in x4,x5,x6 (no shadow space on ARM64)
    mov  x6, #0                      // dwFlags
    adrp x9, wh_url_secure
    add  x9, x9, :lo12:wh_url_secure
    ldr  x9, [x9]
    cbz  x9, .Lhr_open_req
    mov  x6, #0x800000               // WINHTTP_FLAG_SECURE
.Lhr_open_req:
    adrp x16, wh_p_open_req
    add  x16, x16, :lo12:wh_p_open_req
    ldr  x16, [x16]
    blr  x16
    cbz  x0, .Lhr_fail_last
    str  x0, [sp, #40]               // hRequest
    // gzip/deflate decompression (result ignored, as x86)
    ldr  x0, [sp, #40]
    mov  w1, #118                    // WINHTTP_OPTION_DECOMPRESSION
    adrp x2, wh_decomp_flags
    add  x2, x2, :lo12:wh_decomp_flags
    mov  w3, #4
    adrp x16, wh_p_set_option
    add  x16, x16, :lo12:wh_p_set_option
    ldr  x16, [x16]
    blr  x16
    ldr  x0, [sp, #40]
    adrp x1, wh_hdr_w
    add  x1, x1, :lo12:wh_hdr_w
    ldr  w2, [sp, #56]               // dwHeadersLength (chars)
    mov  x3, x20                     // lpOptional (body)
    mov  x4, x21                     // dwOptionalLength
    mov  x5, x21                     // dwTotalLength
    mov  x6, #0                      // dwContext
    adrp x16, wh_p_send
    add  x16, x16, :lo12:wh_p_send
    ldr  x16, [x16]
    blr  x16
    cbz  w0, .Lhr_fail_last
    ldr  x0, [sp, #40]
    mov  x1, #0
    adrp x16, wh_p_receive
    add  x16, x16, :lo12:wh_p_receive
    ldr  x16, [x16]
    blr  x16
    cbz  w0, .Lhr_fail_last
    str  wzr, [sp, #64]              // status
    mov  w9, #4
    str  w9, [sp, #72]               // status_len
    ldr  x0, [sp, #40]
    mov  w1, #0x0013
    movk w1, #0x2000, lsl #16        // STATUS_CODE | FLAG_NUMBER
    mov  x2, #0                      // pwszName
    add  x3, sp, #64                 // lpBuffer
    add  x4, sp, #72                 // lpdwBufferLength
    mov  x5, #0                      // lpdwIndex
    adrp x16, wh_p_query_hdr
    add  x16, x16, :lo12:wh_p_query_hdr
    ldr  x16, [x16]
    blr  x16
    ldr  w9, [sp, #64]
    adrp x10, http_status
    add  x10, x10, :lo12:http_status
    str  x9, [x10]
.Lhr_read_loop:
    str  wzr, [sp, #80]              // avail
    ldr  x0, [sp, #40]
    add  x1, sp, #80
    adrp x16, wh_p_query_avail
    add  x16, x16, :lo12:wh_p_query_avail
    ldr  x16, [x16]
    blr  x16
    cbz  w0, .Lhr_fail_last
    ldr  w9, [sp, #80]
    cbz  w9, .Lhr_done_read
    // ensure resp_cap >= resp_len + avail + 1 (double from current)
    adrp x10, resp_len
    add  x10, x10, :lo12:resp_len
    ldr  x10, [x10]
    add  x10, x10, x9
    add  x10, x10, #1                // needed
    adrp x11, resp_cap
    add  x11, x11, :lo12:resp_cap
    ldr  x11, [x11]
    cmp  x10, x11
    b.ls .Lhr_have_cap
    mov  x24, x11                    // new cap
    cbnz x24, .Lhr_grow
    mov  x24, #65536
.Lhr_grow:
    cmp  x24, x10
    b.hs .Lhr_realloc
    lsl  x24, x24, #1
    b    .Lhr_grow
.Lhr_realloc:
    adrp x9, resp_buf
    add  x9, x9, :lo12:resp_buf
    ldr  x0, [x9]
    mov  x1, x24
    bl   realloc
    cbz  x0, .Lhr_fail_mem
    adrp x9, resp_buf
    add  x9, x9, :lo12:resp_buf
    str  x0, [x9]
    adrp x9, resp_cap
    add  x9, x9, :lo12:resp_cap
    str  x24, [x9]
.Lhr_have_cap:
    str  wzr, [sp, #88]              // readn
    ldr  x0, [sp, #40]
    adrp x9, resp_buf
    add  x9, x9, :lo12:resp_buf
    ldr  x1, [x9]
    adrp x9, resp_len
    add  x9, x9, :lo12:resp_len
    ldr  x9, [x9]
    add  x1, x1, x9
    ldr  w2, [sp, #80]               // avail
    add  x3, sp, #88                 // &readn
    adrp x16, wh_p_read
    add  x16, x16, :lo12:wh_p_read
    ldr  x16, [x16]
    blr  x16
    cbz  w0, .Lhr_fail_last
    ldr  w9, [sp, #88]
    cbz  w9, .Lhr_done_read
    adrp x10, resp_len
    add  x10, x10, :lo12:resp_len
    ldr  x11, [x10]
    add  x11, x11, x9
    str  x11, [x10]
    adrp x9, resp_buf
    add  x9, x9, :lo12:resp_buf
    ldr  x9, [x9]
    strb wzr, [x9, x11]
    b    .Lhr_read_loop
.Lhr_done_read:
    str  xzr, [sp, #48]              // err = 0
    b    .Lhr_cleanup
.Lhr_fail_mem:
    mov  x9, #8                      // ERROR_NOT_ENOUGH_MEMORY
    str  x9, [sp, #48]
    b    .Lhr_cleanup
.Lhr_fail_last:
    bl   GetLastError
    cbnz w0, .Lhr_fail_store
    mov  w0, #1
.Lhr_fail_store:
    str  x0, [sp, #48]
.Lhr_cleanup:
    ldr  x0, [sp, #40]
    cbz  x0, .Lhr_close2
    adrp x16, wh_p_close
    add  x16, x16, :lo12:wh_p_close
    ldr  x16, [x16]
    blr  x16
.Lhr_close2:
    ldr  x0, [sp, #32]
    cbz  x0, .Lhr_out
    adrp x16, wh_p_close
    add  x16, x16, :lo12:wh_p_close
    ldr  x16, [x16]
    blr  x16
.Lhr_out:
    ldr  x0, [sp, #48]
    ldp  x27, x28, [sp, #96]
    ldp  x25, x26, [sp, #112]
    ldp  x23, x24, [sp, #128]
    ldp  x21, x22, [sp, #144]
    ldp  x19, x20, [sp, #160]
    ldp  x29, x30, [sp, #176]
    add  sp, sp, #192
    ret

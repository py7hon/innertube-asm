// http_curl.s - libcurl transport, AArch64 port of src/http_curl.inc.

    .equ CURLOPT_URL,             10002
    .equ CURLOPT_WRITEDATA,       10001
    .equ CURLOPT_WRITEFUNCTION,   20011
    .equ CURLOPT_HTTPHEADER,      10023
    .equ CURLOPT_POSTFIELDS,      10015
    .equ CURLOPT_POSTFIELDSIZE,   60
    .equ CURLOPT_TIMEOUT,         13
    .equ CURLOPT_FOLLOWLOCATION,  52
    .equ CURLOPT_ACCEPT_ENCODING, 10102
    .equ CURLOPT_POST,            47
    .equ CURLOPT_HTTPGET,         80
    .equ CURLINFO_RESPONSE_CODE,  2097154

    .macro ADR reg, sym
    adrp \reg, \sym
    add  \reg, \reg, :lo12:\sym
    .endm
    .macro LDG reg, sym
    adrp \reg, \sym
    ldr  \reg, [\reg, :lo12:\sym]
    .endm
    .macro STG reg, sym, tmp
    adrp \tmp, \sym
    str  \reg, [\tmp, :lo12:\sym]
    .endm
    // curl_easy_setopt(curl=x23, opt, value) - variadic, register args.
    .macro SETOPT opt, val
    mov  x0, x23
    mov  w1, #\opt
    mov  x2, \val
    bl   curl_easy_setopt
    .endm
    .macro SETOPTI opt, imm
    mov  x0, x23
    mov  w1, #\opt
    mov  x2, #\imm
    bl   curl_easy_setopt
    .endm

    .text

// write_cb(x0=ptr, x1=size, x2=nmemb, x3=userdata) -> bytes consumed.
// Appends to resp_buf, growing it via realloc (doubling, 64 KiB start).
write_cb:
    stp  x19, x20, [sp, #-48]!
    stp  x21, x22, [sp, #16]
    stp  x29, x30, [sp, #32]
    add  x29, sp, #32
    mov  x19, x0                // ptr
    mul  x20, x1, x2            // total = size * nmemb
    LDG  x9, resp_len
    add  x21, x9, x20
    add  x21, x21, #1           // need = resp_len + total + 1
    LDG  x10, resp_cap
    cmp  x21, x10
    b.ls .Lwc_have_cap
    mov  x22, x10               // newcap = resp_cap ?: 65536
    cbnz x22, .Lwc_grow
    mov  x22, #65536
.Lwc_grow:
    cmp  x22, x21
    b.hs .Lwc_realloc
    lsl  x22, x22, #1
    b    .Lwc_grow
.Lwc_realloc:
    LDG  x0, resp_buf
    mov  x1, x22
    bl   realloc
    cbz  x0, .Lwc_fail
    STG  x0, resp_buf, x9
    STG  x22, resp_cap, x9
.Lwc_have_cap:
    LDG  x0, resp_buf
    LDG  x9, resp_len
    add  x0, x0, x9             // dst = resp_buf + resp_len
    mov  x1, x19
    mov  x2, x20
    bl   memcpy
    LDG  x9, resp_len
    add  x9, x9, x20
    STG  x9, resp_len, x10
    LDG  x10, resp_buf
    strb wzr, [x10, x9]         // NUL-terminate
    mov  x0, x20
    b    .Lwc_ret
.Lwc_fail:
    mov  x0, #0
.Lwc_ret:
    ldp  x19, x20, [sp]
    ldp  x21, x22, [sp, #16]
    ldp  x29, x30, [sp, #32]
    add  sp, sp, #48
    ret

// http_request(x0=url, x1=body or 0, x2=body_len, x3=hdr_ptrs)
//   -> x0 curl code; http_status filled. Response in resp_buf/resp_len.
    .globl http_request
http_request:
    stp  x19, x20, [sp, #-80]!
    stp  x21, x22, [sp, #16]
    stp  x23, x24, [sp, #32]
    stp  x25, x26, [sp, #48]
    stp  x29, x30, [sp, #64]
    add  x29, sp, #64
    mov  x19, x0                // url
    mov  x20, x1                // body
    mov  x21, x2                // body_len
    mov  x22, x3                // hdr_ptrs
    mov  x9, #0
    STG  x9, resp_len, x10
    STG  x9, http_status, x10
    LDG  x9, resp_buf
    cbnz x9, .Lhr_init
    mov  x0, #65536
    bl   malloc
    cbz  x0, .Lhr_fail
    STG  x0, resp_buf, x9
    mov  x9, #65536
    STG  x9, resp_cap, x10
.Lhr_init:
    LDG  x9, resp_buf
    strb wzr, [x9]              // resp_buf[0] = 0
    bl   curl_easy_init
    cbz  x0, .Lhr_fail
    mov  x23, x0                // curl handle
    mov  x24, #0                // header slist
    mov  x25, #0                // header index
.Lhr_hdr_loop:
    ldr  x9, [x22, x25, lsl #3]
    cbz  x9, .Lhr_hdr_done
    mov  x0, x24
    mov  x1, x9
    bl   curl_slist_append
    mov  x24, x0
    add  x25, x25, #1
    b    .Lhr_hdr_loop
.Lhr_hdr_done:
    SETOPT  CURLOPT_URL, x19
    ADR  x9, write_cb
    SETOPT  CURLOPT_WRITEFUNCTION, x9
    SETOPTI CURLOPT_WRITEDATA, 0
    SETOPT  CURLOPT_HTTPHEADER, x24
    SETOPTI CURLOPT_TIMEOUT, 8
    SETOPTI CURLOPT_FOLLOWLOCATION, 1
    ADR  x9, empty_str
    SETOPT  CURLOPT_ACCEPT_ENCODING, x9
    cbz  x20, .Lhr_get
    SETOPTI CURLOPT_POST, 1
    SETOPT  CURLOPT_POSTFIELDS, x20
    SETOPT  CURLOPT_POSTFIELDSIZE, x21
    b    .Lhr_perform
.Lhr_get:
    SETOPTI CURLOPT_HTTPGET, 1
.Lhr_perform:
    mov  x0, x23
    bl   curl_easy_perform
    mov  x26, x0                // curl code
    mov  x0, x23
    ldr  w1, =CURLINFO_RESPONSE_CODE
    ADR  x2, http_status
    bl   curl_easy_getinfo
    mov  x0, x23
    bl   curl_easy_cleanup
    mov  x0, x24
    bl   curl_slist_free_all
    mov  x0, x26
    b    .Lhr_ret
.Lhr_fail:
    mov  x0, #-1
.Lhr_ret:
    ldp  x19, x20, [sp]
    ldp  x21, x22, [sp, #16]
    ldp  x23, x24, [sp, #32]
    ldp  x25, x26, [sp, #48]
    ldp  x29, x30, [sp, #64]
    add  sp, sp, #80
    ret


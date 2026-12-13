// http_curl_dlopen.s - Android/Termux transport shim (GPL-3.0).
// Bionic ships no libcurl; Termux provides it (`pkg install curl`).
// Defines the curl_easy_* symbols http_curl.s calls, resolving them via
// dlopen("libcurl.so")/dlsym on first use, then tail-branching (AAPCS64
// args, incl. variadic setopt/getinfo, pass through untouched).
// Include http_curl.s alongside this file; do not link -lcurl.
    .text
    .globl curl_easy_init, curl_easy_setopt, curl_easy_perform
    .globl curl_easy_cleanup, curl_slist_append, curl_slist_free_all
    .globl curl_easy_getinfo, curl_easy_strerror

    .macro TRAMP name, idx
\name:
    adrp    x16, curl_fns
    add     x16, x16, :lo12:curl_fns
    ldr     x17, [x16, #(\idx * 8)]
    cbnz    x17, 1f
    stp     x29, x30, [sp, #-16]!
    mov     x29, sp
    bl      curl_resolve
    ldp     x29, x30, [sp], #16
    adrp    x16, curl_fns
    add     x16, x16, :lo12:curl_fns
    ldr     x17, [x16, #(\idx * 8)]
    cbz     x17, 2f
1:  br      x17
2:  mov     x0, #0
    ret
    .endm

    TRAMP curl_easy_init, 0
    TRAMP curl_easy_setopt, 1
    TRAMP curl_easy_perform, 2
    TRAMP curl_easy_cleanup, 3
    TRAMP curl_slist_append, 4
    TRAMP curl_slist_free_all, 5
    TRAMP curl_easy_getinfo, 6
    TRAMP curl_easy_strerror, 7

// curl_resolve: dlopen libcurl, fill curl_fns. Preserves x0-x7 args? No:
// called only from trampolines BEFORE the real call, args must survive.
// Save/restore x0-x7 around dlopen/dlsym.
curl_resolve:
    stp     x29, x30, [sp, #-112]!
    stp     x19, x20, [sp, #80]
    stp     x21, x22, [sp, #96]
    mov     x29, sp
    stp     x0, x1, [sp, #16]
    stp     x2, x3, [sp, #32]
    stp     x4, x5, [sp, #48]
    stp     x6, x7, [sp, #64]
    adrp    x19, curl_fns
    add     x19, x19, :lo12:curl_fns
    ldr     x0, [x19]
    cbnz    x0, .Ldone
    adrp    x0, soname1
    add     x0, x0, :lo12:soname1
    mov     x1, #1              // RTLD_LAZY
    bl      dlopen
    cbnz    x0, .Lhave
    adrp    x0, soname2
    add     x0, x0, :lo12:soname2
    mov     x1, #1
    bl      dlopen
    cbz     x0, .Ldone
.Lhave:
    mov     x20, x0             // handle
    adrp    x21, curl_names
    add     x21, x21, :lo12:curl_names
    mov     x22, #0
.Lloop:
    cmp     x22, #8
    b.hs    .Ldone
    ldr     x1, [x21, x22, lsl #3]
    mov     x0, x20
    bl      dlsym
    str     x0, [x19, x22, lsl #3]
    add     x22, x22, #1
    b       .Lloop
.Ldone:
    ldp     x0, x1, [sp, #16]
    ldp     x2, x3, [sp, #32]
    ldp     x4, x5, [sp, #48]
    ldp     x6, x7, [sp, #64]
    ldp     x19, x20, [sp, #80]
    ldp     x21, x22, [sp, #96]
    ldp     x29, x30, [sp], #112
    ret

    .section .rodata
soname1: .asciz "libcurl.so"
soname2: .asciz "libcurl.so.4"
n0: .asciz "curl_easy_init"
n1: .asciz "curl_easy_setopt"
n2: .asciz "curl_easy_perform"
n3: .asciz "curl_easy_cleanup"
n4: .asciz "curl_slist_append"
n5: .asciz "curl_slist_free_all"
n6: .asciz "curl_easy_getinfo"
n7: .asciz "curl_easy_strerror"
    .section .data.rel.ro
    .balign 8
curl_names: .quad n0, n1, n2, n3, n4, n5, n6, n7

    .bss
    .balign 8
curl_fns: .skip 8*8

// sha1.s - AArch64 port of src/sha1.inc. SHA-1 (FIPS 180-1), SAPISIDHASH.
// sha1_hash(x0=data, x1=len, x2=out[20]) - len must be < 8000 (as x86).
// sha1_hex(x0=data, x1=len, x2=out[41]) - lowercase hex + NUL.
// Signatures match both x86 and ABI.md exactly.

    .bss
    .align  3
sha_buf:    .skip 8192
    .align  2
sha_w:      .skip 80*4
sha_h:      .skip 5*4
sha_digest: .skip 20

    .text
    .macro GA reg, sym
    adrp    \reg, \sym
    add     \reg, \reg, :lo12:\sym
    .endm

    .globl  sha1_hash
sha1_hash:
    stp     x29, x30, [sp, #-80]!
    mov     x29, sp
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    mov     x19, x0                // data
    mov     x20, x1                // len
    mov     x21, x2                // out
    GA      x22, sha_buf
    mov     x0, x22
    mov     x1, x19
    mov     x2, x20
    bl      memcpy
    mov     w9, #0x80
    strb    w9, [x22, x20]
    add     x23, x20, #9
    add     x23, x23, #63
    and     x23, x23, #-64         // total padded length
    add     x9, x20, #1
.Lsha_zero:
    cmp     x9, x23
    b.hs    .Lsha_len_bits
    strb    wzr, [x22, x9]
    add     x9, x9, #1
    b       .Lsha_zero
.Lsha_len_bits:
    lsl     x9, x20, #3            // bit length
    rev     x9, x9
    sub     x10, x23, #8
    str     x9, [x22, x10]
    GA      x10, sha_h
    ldr     w9, =0x67452301
    str     w9, [x10]
    ldr     w9, =0xEFCDAB89
    str     w9, [x10, #4]
    ldr     w9, =0x98BADCFE
    str     w9, [x10, #8]
    ldr     w9, =0x10325476
    str     w9, [x10, #12]
    ldr     w9, =0xC3D2E1F0
    str     w9, [x10, #16]
    mov     x24, #0                // block offset
.Lsha_block:
    cmp     x24, x23
    b.hs    .Lsha_output
    GA      x14, sha_w
    add     x15, x22, x24          // block ptr
    mov     x9, #0                 // i
.Lsha_w16:
    cmp     x9, #16
    b.hs    .Lsha_w_rest
    ldr     w10, [x15, x9, lsl #2]
    rev     w10, w10
    str     w10, [x14, x9, lsl #2]
    add     x9, x9, #1
    b       .Lsha_w16
.Lsha_w_rest:
    cmp     x9, #80
    b.hs    .Lsha_rounds_init
    add     x10, x14, x9, lsl #2   // &w[i]
    ldr     w11, [x10, #-12]       // w[i-3]
    ldr     w12, [x10, #-32]       // w[i-8]
    eor     w11, w11, w12
    ldr     w12, [x10, #-56]       // w[i-14]
    eor     w11, w11, w12
    ldr     w12, [x10, #-64]       // w[i-16]
    eor     w11, w11, w12
    ror     w11, w11, #31          // rol 1
    str     w11, [x10]
    add     x9, x9, #1
    b       .Lsha_w_rest
.Lsha_rounds_init:
    GA      x15, sha_h
    ldr     w9,  [x15]             // a
    ldr     w10, [x15, #4]         // b
    ldr     w11, [x15, #8]         // c
    ldr     w12, [x15, #12]        // d
    ldr     w13, [x15, #16]        // e
    mov     x16, #0                // i
.Lsha_round:
    cmp     x16, #80
    b.hs    .Lsha_add_state
    cmp     x16, #20
    b.lo    .Lsha_f0
    cmp     x16, #40
    b.lo    .Lsha_f1
    cmp     x16, #60
    b.lo    .Lsha_f2
    eor     w14, w10, w11          // f = b ^ c ^ d
    eor     w14, w14, w12
    ldr     w17, =0xCA62C1D6
    b       .Lsha_step
.Lsha_f0:                          // f = (b & c) | (~b & d)
    and     w14, w10, w11
    bic     w17, w12, w10
    orr     w14, w14, w17
    ldr     w17, =0x5A827999
    b       .Lsha_step
.Lsha_f1:                          // f = b ^ c ^ d
    eor     w14, w10, w11
    eor     w14, w14, w12
    ldr     w17, =0x6ED9EBA1
    b       .Lsha_step
.Lsha_f2:                          // f = (b&c)|(b&d)|(c&d)
    and     w14, w10, w11
    and     w0, w10, w12
    orr     w14, w14, w0
    and     w0, w11, w12
    orr     w14, w14, w0
    ldr     w17, =0x8F1BBCDC
.Lsha_step:
    add     w14, w14, w17          // f + k
    add     w14, w14, w13          // + e
    GA      x0, sha_w
    ldr     w0, [x0, x16, lsl #2]  // w[i]
    add     w14, w14, w0
    ror     w0, w9, #27            // rol(a,5)
    add     w14, w14, w0           // temp
    mov     w13, w12               // e = d
    mov     w12, w11               // d = c
    ror     w11, w10, #2           // c = rol(b,30)
    mov     w10, w9                // b = a
    mov     w9, w14                // a = temp
    add     x16, x16, #1
    b       .Lsha_round
.Lsha_add_state:
    GA      x15, sha_h
    ldr     w0, [x15]
    add     w0, w0, w9
    str     w0, [x15]
    ldr     w0, [x15, #4]
    add     w0, w0, w10
    str     w0, [x15, #4]
    ldr     w0, [x15, #8]
    add     w0, w0, w11
    str     w0, [x15, #8]
    ldr     w0, [x15, #12]
    add     w0, w0, w12
    str     w0, [x15, #12]
    ldr     w0, [x15, #16]
    add     w0, w0, w13
    str     w0, [x15, #16]
    add     x24, x24, #64
    b       .Lsha_block
.Lsha_output:
    GA      x10, sha_h
    mov     x9, #0
.Lsha_out_loop:
    cmp     x9, #5
    b.hs    .Lsha_done
    ldr     w11, [x10, x9, lsl #2]
    rev     w11, w11
    str     w11, [x21, x9, lsl #2]
    add     x9, x9, #1
    b       .Lsha_out_loop
.Lsha_done:
    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x23, x24, [sp, #48]
    ldp     x29, x30, [sp], #80
    ret

    .globl  sha1_hex
sha1_hex:
    stp     x29, x30, [sp, #-32]!
    mov     x29, sp
    str     x19, [sp, #16]
    mov     x19, x2                // out
    GA      x2, sha_digest
    bl      sha1_hash
    GA      x10, sha_digest
    GA      x11, hex_digits
    mov     x9, #0                 // i
.Lshx_hex:
    cmp     x9, #20
    b.hs    .Lshx_done
    ldrb    w12, [x10, x9]
    lsr     w13, w12, #4
    ldrb    w13, [x11, x13]
    add     x14, x9, x9
    strb    w13, [x19, x14]
    and     w13, w12, #15
    ldrb    w13, [x11, x13]
    add     x14, x14, #1
    strb    w13, [x19, x14]
    add     x9, x9, #1
    b       .Lshx_hex
.Lshx_done:
    strb    wzr, [x19, #40]
    ldr     x19, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret


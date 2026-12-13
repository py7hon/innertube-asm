; sha1.inc - SHA-1 (FIPS 180-1), for SAPISIDHASH authorization.
; sha1_hash(rdi=data, rsi=len, rdx=out[20]) - len must be < 8000.
; sha1_hex(rdi=data, rsi=len, rdx=out[41]) - lowercase hex + NUL.

section .bss
    sha_buf     resb 8192
    sha_w       resd 80
    sha_h       resd 5
    sha_digest  resb 20

section .text

sha1_hash:
    PROLOGUE
    mov r12, rdi            ; data
    mov r13, rsi            ; len
    mov r14, rdx            ; out
    ; copy + pad into sha_buf
    lea rdi, [sha_buf]
    mov rsi, r12
    mov rdx, r13
    call memcpy wrt ..plt
    lea rbx, [sha_buf]
    mov byte [rbx + r13], 0x80
    lea rax, [r13 + 9]
    add rax, 63
    and rax, -64            ; total padded length
    mov r15, rax
    lea rcx, [r13 + 1]
.zero:
    cmp rcx, r15
    jae .len_bits
    mov byte [rbx + rcx], 0
    inc rcx
    jmp .zero
.len_bits:
    mov rax, r13
    shl rax, 3              ; bit length
    bswap rax
    mov [rbx + r15 - 8], rax
    ; initial state
    lea rdi, [sha_h]
    mov dword [rdi],      0x67452301
    mov dword [rdi + 4],  0xEFCDAB89
    mov dword [rdi + 8],  0x98BADCFE
    mov dword [rdi + 12], 0x10325476
    mov dword [rdi + 16], 0xC3D2E1F0
    xor r12, r12            ; block offset
.block:
    cmp r12, r15
    jae .output
    ; w[0..16) big-endian from block
    xor rcx, rcx
.w16:
    cmp rcx, 16
    jae .w_rest
    lea rax, [rbx + r12]
    mov eax, [rax + rcx*4]
    bswap eax
    lea rdx, [sha_w]
    mov [rdx + rcx*4], eax
    inc rcx
    jmp .w16
.w_rest:
    cmp rcx, 80
    jae .rounds_init
    lea rdx, [sha_w]
    mov eax, [rdx + rcx*4 - 12]     ; w[i-3]
    xor eax, [rdx + rcx*4 - 32]     ; w[i-8]
    xor eax, [rdx + rcx*4 - 56]     ; w[i-14]
    xor eax, [rdx + rcx*4 - 64]     ; w[i-16]
    rol eax, 1
    mov [rdx + rcx*4], eax
    inc rcx
    jmp .w_rest
.rounds_init:
    lea rdi, [sha_h]
    mov r8d,  [rdi]         ; a
    mov r9d,  [rdi + 4]     ; b
    mov r10d, [rdi + 8]     ; c
    mov r11d, [rdi + 12]    ; d
    ; e kept in [rbp-48]
    mov eax, [rdi + 16]
    mov [rbp-48], eax
    xor rcx, rcx            ; i
.round:
    cmp rcx, 80
    jae .add_state
    cmp rcx, 20
    jb .f0
    cmp rcx, 40
    jb .f1
    cmp rcx, 60
    jb .f2
    ; f = b ^ c ^ d, k = 0xCA62C1D6
    mov eax, r9d
    xor eax, r10d
    xor eax, r11d
    mov edx, 0xCA62C1D6
    jmp .step
.f0:                        ; f = (b & c) | (~b & d), k = 0x5A827999
    mov eax, r9d
    and eax, r10d
    mov esi, r9d
    not esi
    and esi, r11d
    or eax, esi
    mov edx, 0x5A827999
    jmp .step
.f1:                        ; f = b ^ c ^ d, k = 0x6ED9EBA1
    mov eax, r9d
    xor eax, r10d
    xor eax, r11d
    mov edx, 0x6ED9EBA1
    jmp .step
.f2:                        ; f = (b&c)|(b&d)|(c&d), k = 0x8F1BBCDC
    mov eax, r9d
    and eax, r10d
    mov esi, r9d
    and esi, r11d
    or eax, esi
    mov esi, r10d
    and esi, r11d
    or eax, esi
    mov edx, 0x8F1BBCDC
.step:
    add eax, edx            ; f + k
    add eax, [rbp-48]       ; + e
    lea rdx, [sha_w]
    add eax, [rdx + rcx*4]  ; + w[i]
    mov esi, r8d
    rol esi, 5
    add eax, esi            ; temp = rol(a,5) + ...
    mov esi, r11d
    mov [rbp-48], esi       ; e = d
    mov r11d, r10d          ; d = c
    mov r10d, r9d
    rol r10d, 30            ; c = rol(b,30)
    mov r9d, r8d            ; b = a
    mov r8d, eax            ; a = temp
    inc rcx
    jmp .round
.add_state:
    lea rdi, [sha_h]
    add [rdi], r8d
    add [rdi + 4], r9d
    add [rdi + 8], r10d
    add [rdi + 12], r11d
    mov eax, [rbp-48]
    add [rdi + 16], eax
    add r12, 64
    jmp .block
.output:
    xor rcx, rcx
.out_loop:
    cmp rcx, 5
    jae .done
    lea rdi, [sha_h]
    mov eax, [rdi + rcx*4]
    bswap eax
    mov [r14 + rcx*4], eax
    inc rcx
    jmp .out_loop
.done:
    EPILOGUE

sha1_hex:
    PROLOGUE
    mov r12, rdx            ; out
    lea rdx, [sha_digest]
    call sha1_hash
    xor rcx, rcx
.hex:
    cmp rcx, 20
    jae .done
    lea rax, [sha_digest]
    movzx eax, byte [rax + rcx]
    mov rdx, rax
    shr rdx, 4
    lea r8, [hex_digits]
    mov dl, [r8 + rdx]
    mov [r12 + rcx*2], dl
    and eax, 15
    mov al, [r8 + rax]
    mov [r12 + rcx*2 + 1], al
    inc rcx
    jmp .hex
.done:
    mov byte [r12 + 40], 0
    EPILOGUE

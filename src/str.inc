; find_sub(rdi=start, rsi=end, rdx=needle) -> rax = ptr or 0
;   SSE2-accelerated leaf function (16 bytes/iter).
find_sub:
    movzx r8d, byte [rdx]
    test r8b, r8b
    jz .found_start
    movd xmm0, r8d
    punpcklbw xmm0, xmm0
    punpcklwd xmm0, xmm0
    pshufd xmm0, xmm0, 0
.vec_loop:
    lea r9, [rdi + 16]
    cmp r9, rsi
    ja .tail_prep
    movdqu xmm1, [rdi]
    pcmpeqb xmm1, xmm0
    pmovmskb eax, xmm1
    test eax, eax
    jnz .hit_vec
    add rdi, 16
    jmp .vec_loop
.hit_vec:
    bsf ecx, eax
    lea r10, [rdi + rcx]
    mov r11, 1
.vcmp:
    mov r8b, [rdx + r11]
    test r8b, r8b
    jz .found_r10
    lea r9, [r10 + r11]
    cmp r9, rsi
    jae .not_found
    cmp [r9], r8b
    jne .next_bit
    inc r11
    jmp .vcmp
.next_bit:
    btc eax, ecx
    test eax, eax
    jnz .hit_vec
    add rdi, 16
    jmp .vec_loop
.tail_prep:
    mov r8b, [rdx]
.scan:
    cmp rdi, rsi
    jae .not_found
    cmp [rdi], r8b
    je .check_rest
    inc rdi
    jmp .scan
.check_rest:
    mov rcx, 1
.cmp:
    mov al, [rdx + rcx]
    test al, al
    jz .found
    lea r9, [rdi + rcx]
    cmp r9, rsi
    jae .not_found
    cmp [r9], al
    jne .next
    inc rcx
    jmp .cmp
.next:
    inc rdi
    jmp .scan
.found_r10:
    mov rax, r10
    ret
.found:
    mov rax, rdi
    ret
.found_start:
    mov rax, rdi
    ret
.not_found:
    xor eax, eax
    ret

; starts_with(rdi=ptr, rsi=end, rdx=prefix) -> eax 1/0
starts_with:
    xor rcx, rcx
.cmp:
    mov al, [rdx + rcx]
    test al, al
    jz .yes
    lea r8, [rdi + rcx]
    cmp r8, rsi
    jae .no
    cmp [r8], al
    jne .no
    inc rcx
    jmp .cmp
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; parse_u64_at(rdi=ptr, rsi=end) -> rax value (skips spaces and one quote)
parse_u64_at:
    xor eax, eax
.skip:
    cmp rdi, rsi
    jae .done
    mov cl, [rdi]
    cmp cl, ' '
    je .skip1
    cmp cl, '"'
    je .skip1
    jmp .digits
.skip1:
    inc rdi
    jmp .skip
.digits:
    cmp rdi, rsi
    jae .done
    mov cl, [rdi]
    cmp cl, '0'
    jb .done
    cmp cl, '9'
    ja .done
    imul rax, rax, 10
    movzx rcx, cl
    sub rcx, '0'
    add rax, rcx
    inc rdi
    jmp .digits
.done:
    ret

; hexval(al) -> al value or 0xFF
hexval:
    cmp al, '0'
    jb .bad
    cmp al, '9'
    jbe .digit
    cmp al, 'a'
    jb .upper
    cmp al, 'f'
    ja .bad
    sub al, 'a' - 10
    ret
.upper:
    cmp al, 'A'
    jb .bad
    cmp al, 'F'
    ja .bad
    sub al, 'A' - 10
    ret
.digit:
    sub al, '0'
    ret
.bad:
    mov al, 0xFF
    ret

; extract_string_field(rdi=start, rsi=end, rdx=key, rcx=out, r8=cap)
;   -> rax = length written, or -1 if key not found. JSON-unescapes value.
extract_string_field:
    PROLOGUE
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov rbx, rcx
    mov [rbp-48], r8
    call find_sub
    test rax, rax
    jz .not_found
    mov r15, rax
.klen:
    cmp byte [r14], 0
    je .skip_ws
    inc r14
    inc r15
    jmp .klen
.skip_ws:
    cmp r15, r13
    jae .finish0
    cmp byte [r15], ' '
    je .skip_ws1
    cmp byte [r15], '"'
    jne .value_ready
    inc r15                     ; opening quote only, so "" stays empty
    jmp .value_ready
.skip_ws1:
    inc r15
    jmp .skip_ws
.value_ready:
    xor rcx, rcx
.copy:
    cmp r15, r13
    jae .finish
    mov al, [r15]
    cmp al, '"'
    je .finish
    cmp al, '\'
    je .escape
    mov rdx, [rbp-48]
    dec rdx
    cmp rcx, rdx
    jae .skip_plain
    mov [rbx + rcx], al
    inc rcx
.skip_plain:
    inc r15
    jmp .copy
.escape:
    inc r15
    cmp r15, r13
    jae .finish
    mov al, [r15]
    cmp al, 'u'
    je .unicode
    cmp al, 'n'
    je .esc_n
    cmp al, 'r'
    je .esc_r
    cmp al, 't'
    je .esc_t
    cmp al, 'b'
    je .esc_b
    cmp al, 'f'
    je .esc_f
    jmp .emit
.esc_n:
    mov al, 10
    jmp .emit
.esc_r:
    mov al, 13
    jmp .emit
.esc_t:
    mov al, 9
    jmp .emit
.esc_b:
    mov al, 8
    jmp .emit
.esc_f:
    mov al, 12
.emit:
    mov rdx, [rbp-48]
    dec rdx
    cmp rcx, rdx
    jae .skip_emit
    mov [rbx + rcx], al
    inc rcx
.skip_emit:
    inc r15
    jmp .copy
.unicode:
    xor rdx, rdx
    mov r8, 1
.uloop:
    cmp r8, 5
    jae .udone
    lea rax, [r15 + r8]
    cmp rax, r13
    jae .udone
    mov al, [r15 + r8]
    call hexval
    cmp al, 0xFF
    je .udone
    shl rdx, 4
    movzx rax, al
    or rdx, rax
    inc r8
    jmp .uloop
.udone:
    add r15, 5
    cmp rdx, 128
    jb .uascii
    mov dl, '?'
.uascii:
    mov rax, [rbp-48]
    dec rax
    cmp rcx, rax
    jae .copy
    mov [rbx + rcx], dl
    inc rcx
    jmp .copy
.finish0:
    xor rcx, rcx
.finish:
    mov byte [rbx + rcx], 0
    mov rax, rcx
    EPILOGUE
.not_found:
    mov byte [rbx], 0
    mov rax, -1
    EPILOGUE

; extract_u64_field(rdi=start, rsi=end, rdx=key) -> rax value, field_found = 1/0
extract_u64_field:
    PROLOGUE
    mov r12, rsi
    mov r14, rdx
    mov qword [field_found], 0
    call find_sub
    test rax, rax
    jz .not_found
    mov r15, rax
.klen:
    cmp byte [r14], 0
    je .parse
    inc r14
    inc r15
    jmp .klen
.parse:
    mov rdi, r15
    mov rsi, r12
    call parse_u64_at
    mov qword [field_found], 1
    EPILOGUE
.not_found:
    xor eax, eax
    EPILOGUE

; extract_token_field(rdi=start, rsi=end, rdx=key, rcx=out, r8=cap) -> rax len or -1
extract_token_field:
    PROLOGUE
    mov r12, rsi
    mov r14, rdx
    mov rbx, rcx
    mov [rbp-48], r8
    call find_sub
    test rax, rax
    jz .not_found
    mov r15, rax
.klen:
    cmp byte [r14], 0
    je .skip
    inc r14
    inc r15
    jmp .klen
.skip:
    cmp r15, r12
    jae .finish0
    cmp byte [r15], ' '
    jne .copy
    inc r15
    jmp .skip
.copy:
    xor rcx, rcx
.loop:
    cmp r15, r12
    jae .finish
    mov al, [r15]
    cmp al, ','
    je .finish
    cmp al, '}'
    je .finish
    cmp al, ']'
    je .finish
    cmp al, ' '
    je .finish
    mov rdx, [rbp-48]
    dec rdx
    cmp rcx, rdx
    jae .skipc
    mov [rbx + rcx], al
    inc rcx
.skipc:
    inc r15
    jmp .loop
.finish:
    mov byte [rbx + rcx], 0
    mov rax, rcx
    EPILOGUE
.finish0:
    mov byte [rbx], 0
    xor eax, eax
    EPILOGUE
.not_found:
    mov byte [rbx], 0
    mov rax, -1
    EPILOGUE

; append_body(rdi=cstr)
append_body:
    PROLOGUE
    mov r12, rdi
    call strlen wrt ..plt
    mov r13, rax
    add rax, [body_len]
    cmp rax, BODY_CAP           ; keep room for the NUL
    jae .full
    lea rdi, [body_buf]
    add rdi, [body_len]
    mov rsi, r12
    mov rdx, r13
    call memcpy wrt ..plt
    add [body_len], r13
    lea rax, [body_buf]
    add rax, [body_len]
    mov byte [rax], 0
    EPILOGUE
.full:
    mov qword [too_long], 1
    EPILOGUE

; append_body_escaped(rdi=cstr) - JSON string escaping: quote, backslash,
; control chars as \n/\r/\t/\u00XX; UTF-8 bytes pass through.
append_body_escaped:
    PROLOGUE
    mov r12, rdi
.loop:
    mov al, [r12]
    test al, al
    jz .done
    cmp qword [body_len], BODY_CAP - 8   ; longest escape is 6 bytes
    jae .full
    cmp al, '"'
    je .esc
    cmp al, '\'
    je .esc
    cmp al, 10
    je .esc_n
    cmp al, 13
    je .esc_r
    cmp al, 9
    je .esc_t
    cmp al, 0x20
    jb .esc_u
    jmp .put
.esc_n:
    mov al, 'n'
    jmp .esc2
.esc_r:
    mov al, 'r'
    jmp .esc2
.esc_t:
    mov al, 't'
.esc2:
    lea rdx, [body_buf]
    add rdx, [body_len]
    mov byte [rdx], '\'
    mov [rdx + 1], al
    add qword [body_len], 2
    inc r12
    jmp .loop
.esc_u:
    lea rdx, [body_buf]
    add rdx, [body_len]
    mov byte [rdx], '\'
    mov byte [rdx + 1], 'u'
    mov byte [rdx + 2], '0'
    mov byte [rdx + 3], '0'
    movzx eax, byte [r12]
    mov rcx, rax
    shr rcx, 4
    lea r8, [hex_digits]
    mov cl, [r8 + rcx]
    mov [rdx + 4], cl
    and eax, 15
    mov al, [r8 + rax]
    mov [rdx + 5], al
    add qword [body_len], 6
    inc r12
    jmp .loop
.esc:
    lea rax, [body_buf]
    add rax, [body_len]
    mov byte [rax], '\'
    inc qword [body_len]
.put:
    mov al, [r12]
    lea rdx, [body_buf]
    add rdx, [body_len]
    mov [rdx], al
    inc qword [body_len]
    inc r12
    jmp .loop
.full:
    mov qword [too_long], 1
.done:
    lea rax, [body_buf]
    add rax, [body_len]
    mov byte [rax], 0
    EPILOGUE

; set_header(rdi=index, rsi=prefix, rdx=value or 0)
set_header:
    PROLOGUE
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    lea rbx, [hdr_bufs]
    mov rax, r12
    shl rax, 13
    add rbx, rax
    mov rdi, rbx
    mov rsi, r13
    call strcpy wrt ..plt
    test r14, r14
    jz .store
    mov rdi, r13
    call strlen wrt ..plt
    mov r13, rax                ; prefix length
    mov rdi, r14
    call strlen wrt ..plt
    add rax, r13
    cmp rax, HDR_CAP
    jae .full
    mov rdi, rbx
    mov rsi, r14
    call strcat wrt ..plt
.store:
    lea rax, [hdr_ptrs]
    mov [rax + r12*8], rbx
    EPILOGUE
.full:
    mov qword [too_long], 1
    jmp .store

; term_headers(rdi=count)
term_headers:
    lea rax, [hdr_ptrs]
    mov qword [rax + rdi*8], 0
    ret

; read_file(rdi=path) -> eax 0 ok / 1 fail. Fills resp_buf.
read_file:
    PROLOGUE
    lea rsi, [mode_rb]
    call fopen wrt ..plt
    test rax, rax
    jz .fail
    mov rbx, rax
    mov rdi, rax
    xor esi, esi
    mov edx, 2              ; SEEK_END
    call fseek wrt ..plt
    mov rdi, rbx
    call ftell wrt ..plt
    mov r12, rax
    mov rdi, rbx
    call rewind wrt ..plt
    lea rdi, [r12 + 1]
    call malloc wrt ..plt
    test rax, rax
    jz .fail_close
    mov [resp_buf], rax
    lea rax, [r12 + 1]
    mov [resp_cap], rax
    mov rdi, [resp_buf]
    mov esi, 1
    mov rdx, r12
    mov rcx, rbx
    call fread wrt ..plt
    mov [resp_len], rax
    mov rcx, [resp_buf]
    add rcx, rax
    mov byte [rcx], 0
    mov rdi, rbx
    call fclose wrt ..plt
    xor eax, eax
    EPILOGUE
.fail_close:
    mov rdi, rbx
    call fclose wrt ..plt
.fail:
    mov eax, 1
    EPILOGUE

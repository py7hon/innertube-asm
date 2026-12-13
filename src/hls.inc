; parse_extinf_ms(rdi=ptr after "#EXTINF:", rsi=end) -> rax milliseconds
parse_extinf_ms:
    xor eax, eax
.int_loop:
    cmp rdi, rsi
    jae .done_int
    mov cl, [rdi]
    cmp cl, '0'
    jb .frac_check
    cmp cl, '9'
    ja .frac_check
    imul rax, rax, 10
    movzx rcx, cl
    sub rcx, '0'
    add rax, rcx
    inc rdi
    jmp .int_loop
.frac_check:
    imul rax, rax, 1000
    cmp rdi, rsi
    jae .done
    cmp byte [rdi], '.'
    jne .done
    inc rdi
    mov rdx, 100
.frac_loop:
    test rdx, rdx
    jz .done
    cmp rdi, rsi
    jae .done
    mov cl, [rdi]
    cmp cl, '0'
    jb .done
    cmp cl, '9'
    ja .done
    movzx rcx, cl
    sub rcx, '0'
    imul rcx, rdx
    add rax, rcx
    push rax
    mov rax, rdx
    xor edx, edx
    mov r8, 10
    div r8
    mov rdx, rax
    pop rax
    inc rdi
    jmp .frac_loop
.done_int:
    imul rax, rax, 1000
.done:
    ret

; line_contains(rdi=line start, rsi=line end, rdx=needle) -> eax 1/0
line_contains:
    PROLOGUE
    call find_sub
    test rax, rax
    jz .no
    mov eax, 1
    EPILOGUE
.no:
    xor eax, eax
    EPILOGUE

; find_hls_rendition(rdi=master, rsi=master_end, rdx=prefer_track 1/0)
;   -> eax 1 and media_buf filled, or 0
find_hls_rendition:
    PROLOGUE
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
.line_loop:
    cmp r12, r13
    jae .not_found
    mov r15, r12
.eol:
    cmp r15, r13
    jae .have_line
    cmp byte [r15], 10
    je .have_line
    inc r15
    jmp .eol
.have_line:
    mov rdi, r12
    mov rsi, r15
    lea rdx, [hls_media]
    call starts_with
    test eax, eax
    jz .next_line
    mov rdi, r12
    mov rsi, r15
    lea rdx, [hls_typeaudio]
    call line_contains
    test eax, eax
    jz .next_line
    mov rdi, r12
    mov rsi, r15
    lea rdx, [hls_group234]
    call line_contains
    test eax, eax
    jz .next_line
    mov rdi, r12
    mov rsi, r15
    lea rdx, [hls_uri]
    call line_contains
    test eax, eax
    jz .next_line
    cmp r14, 0
    je .take
    mov rdi, r12
    mov rsi, r15
    lea rdx, [needle_buf]
    call line_contains
    test eax, eax
    jz .next_line
.take:
    mov rdi, r12
    mov rsi, r15
    lea rdx, [hls_uri]
    call find_sub
    add rax, 5              ; past URI="
    xor rcx, rcx
.copy_uri:
    lea rdx, [rax + rcx]
    cmp rdx, r15
    jae .uri_done
    mov dl, [rax + rcx]
    cmp dl, '"'
    je .uri_done
    cmp rcx, 8190
    jae .uri_done
    lea rsi, [media_buf]
    mov [rsi + rcx], dl
    inc rcx
    jmp .copy_uri
.uri_done:
    lea rsi, [media_buf]
    mov byte [rsi + rcx], 0
    mov eax, 1
    EPILOGUE
.next_line:
    lea r12, [r15 + 1]
    jmp .line_loop
.not_found:
    xor eax, eax
    EPILOGUE

; do_hls -> eax exit code. resp_buf holds the player response on entry.
do_hls:
    PROLOGUE
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [k_hlsmanifest]
    lea rcx, [manifest_buf]
    mov r8, 8192
    call extract_string_field
    cmp rax, 0
    jl .no_manifest
    mov byte [track_buf], 0
    mov rax, [mode]
    mov [rbp-48], rax
    mov qword [mode], MODE_AAC
    call pick_audio
    mov rcx, [rbp-48]
    mov [mode], rcx
    cmp rax, 0
    jl .fetch_master
    cmp qword [sel_itag], 140
    jne .fetch_master
    mov r12, rax
    mov rdi, rax
    call obj_range
    mov r13, rsi
    lea rdx, [k_audiotrack]
    call find_sub
    test rax, rax
    jz .fetch_master
    mov rdi, rax
    mov rsi, r13
    lea rdx, [k_id]
    lea rcx, [track_buf]
    mov r8, 256
    call extract_string_field
.fetch_master:
    xor edi, edi
    lea rsi, [h_ua]
    mov rdx, [cli_ua]
    call set_header
    mov edi, 1
    call term_headers
    lea rdi, [manifest_buf]
    xor esi, esi
    xor edx, edx
    lea rcx, [hdr_ptrs]
    call http_request
    test eax, eax
    jnz .curl_err
    cmp qword [http_status], 200
    jne .http_err
    mov rdi, [resp_len]
    inc rdi
    call malloc wrt ..plt
    mov [master_ptr], rax
    mov rax, [resp_len]
    mov [master_len], rax
    mov rdi, [master_ptr]
    mov rsi, [resp_buf]
    mov rdx, [resp_len]
    call memcpy wrt ..plt
    mov rax, [master_ptr]
    add rax, [master_len]
    mov byte [rax], 0
    cmp byte [track_buf], 0
    je .find_any
    lea rdi, [needle_buf]
    lea rsi, [hls_track_pre]
    call strcpy wrt ..plt
    lea rdi, [needle_buf]
    lea rsi, [track_buf]
    call strcat wrt ..plt
    lea rdi, [needle_buf]
    lea rsi, [s_quote]
    call strcat wrt ..plt
    mov rdi, [master_ptr]
    mov rsi, rdi
    add rsi, [master_len]
    mov edx, 1
    call find_hls_rendition
    test eax, eax
    jnz .fetch_media
.find_any:
    mov rdi, [master_ptr]
    mov rsi, rdi
    add rsi, [master_len]
    xor edx, edx
    call find_hls_rendition
    test eax, eax
    jz .no_audio
.fetch_media:
    xor edi, edi
    lea rsi, [h_ua]
    mov rdx, [cli_ua]
    call set_header
    mov edi, 1
    call term_headers
    lea rdi, [media_buf]
    xor esi, esi
    xor edx, edx
    lea rcx, [hdr_ptrs]
    call http_request
    test eax, eax
    jnz .curl_err
    cmp qword [http_status], 200
    jne .http_err
    mov r12, [resp_buf]
    mov r13, r12
    add r13, [resp_len]
    xor r14, r14            ; at_ms
    xor r15, r15            ; pending dur_ms
    mov qword [rbp-56], 0   ; segment count
.seg_line:
    cmp r12, r13
    jae .seg_done
    mov rbx, r12
.eol:
    cmp rbx, r13
    jae .have
    cmp byte [rbx], 10
    je .have
    inc rbx
    jmp .eol
.have:
    mov rax, rbx
    cmp rax, r12
    jbe .check
    cmp byte [rax - 1], 13
    jne .check
    dec rbx
.check:
    cmp rbx, r12
    je .next_seg
    mov rdi, r12
    mov rsi, rbx
    lea rdx, [hls_extinf]
    call starts_with
    test eax, eax
    jnz .extinf
    cmp byte [r12], '#'
    je .next_seg
    xor rcx, rcx
.copy_seg:
    lea rax, [r12 + rcx]
    cmp rax, rbx
    jae .seg_copied
    mov al, [r12 + rcx]
    cmp rcx, 8190
    jae .seg_copied
    lea rdx, [seg_buf]
    mov [rdx + rcx], al
    inc rcx
    jmp .copy_seg
.seg_copied:
    lea rdx, [seg_buf]
    mov byte [rdx + rcx], 0
    lea rdi, [fmt_seg]
    mov rsi, r14
    lea rdx, [seg_buf]
    xor eax, eax
    call printf wrt ..plt
    add r14, r15
    xor r15, r15
    inc qword [rbp-56]
    jmp .next_seg
.extinf:
    lea rdi, [r12 + 8]      ; past "#EXTINF:"
    mov rsi, rbx
    call parse_extinf_ms
    mov r15, rax
.next_seg:
    lea r12, [rbx + 1]
    cmp rbx, r13
    jae .seg_done
    jmp .seg_line
.seg_done:
    lea rdi, [fmt_hls_total]
    mov rsi, [rbp-56]
    mov rdx, r14
    xor eax, eax
    call printf wrt ..plt
    cmp qword [rbp-56], 0
    je .no_audio
    xor eax, eax
    EPILOGUE
.no_manifest:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_no_hls]
    xor eax, eax
    call fprintf wrt ..plt
    mov eax, 3
    EPILOGUE
.no_audio:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_no_hls_audio]
    xor eax, eax
    call fprintf wrt ..plt
    mov eax, 3
    EPILOGUE
.curl_err:
    mov edi, eax
    call curl_easy_strerror wrt ..plt
    mov rdx, rax
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [fmt_curl_err]
    xor eax, eax
    call fprintf wrt ..plt
    mov eax, 4
    EPILOGUE
.http_err:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [fmt_http_err]
    mov rdx, [http_status]
    xor eax, eax
    call fprintf wrt ..plt
    mov eax, 4
    EPILOGUE

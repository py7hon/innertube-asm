; player_request: POST /player -> eax curl code
player_request:
    PROLOGUE
    mov qword [too_long], 0
    mov qword [body_len], 0
    mov byte [body_buf], 0
    lea rdi, [body_p1]
    call append_body
    mov rdi, [cli_name]
    call append_body
    lea rdi, [body_p2]
    call append_body
    mov rdi, [cli_version]
    call append_body
    lea rdi, [body_p3]
    call append_body
    mov rdi, [cli_model]
    call append_body
    lea rdi, [body_p4]
    call append_body
    mov rdi, [cli_ua]
    call append_body
    lea rdi, [body_p5]
    call append_body
    mov rdi, [cli_os]
    call append_body
    lea rdi, [body_p6]
    call append_body
    mov rdi, [cli_osver]
    call append_body
    lea rdi, [body_p7]
    call append_body
    mov rdi, [visitor_ptr]
    call append_body_escaped
    lea rdi, [body_p8]
    call append_body
    mov rdi, [id_ptr]
    call append_body_escaped
    lea rdi, [body_p9]
    call append_body

    xor edi, edi
    lea rsi, [h_ua]
    mov rdx, [cli_ua]
    call set_header
    mov edi, 1
    lea rsi, [h_name]
    mov rdx, [cli_id]
    call set_header
    mov edi, 2
    lea rsi, [h_version]
    mov rdx, [cli_version]
    call set_header
    mov edi, 3
    lea rsi, [h_visitor]
    mov rdx, [visitor_ptr]
    call set_header
    mov edi, 4
    lea rsi, [h_origin]
    xor edx, edx
    call set_header
    mov edi, 5
    lea rsi, [h_ct]
    xor edx, edx
    call set_header
    mov edi, 6
    call term_headers
    cmp qword [too_long], 0
    jne .too_long

    lea rdi, [url_player]
    lea rsi, [body_buf]
    mov rdx, [body_len]
    lea rcx, [hdr_ptrs]
    call http_request
    EPILOGUE
.too_long:
    mov eax, E_TOO_LONG
    EPILOGUE

; album_request: POST /next as ANDROID_VR -> eax curl code
album_request:
    PROLOGUE
    mov qword [too_long], 0
    mov qword [body_len], 0
    mov byte [body_buf], 0
    lea rdi, [album_p1]
    call append_body
    mov rdi, [id_ptr]
    call append_body_escaped
    lea rdi, [album_p2]
    call append_body

    xor edi, edi
    lea rsi, [h_ua]
    lea rdx, [ua_androidvr]
    call set_header
    mov edi, 1
    lea rsi, [h_name]
    lea rdx, [s_28]
    call set_header
    mov edi, 2
    lea rsi, [h_version]
    lea rdx, [s_androidvr_ver]
    call set_header
    mov edi, 3
    lea rsi, [h_ct]
    xor edx, edx
    call set_header
    mov edi, 4
    call term_headers
    cmp qword [too_long], 0
    jne .too_long

    lea rdi, [url_next]
    lea rsi, [body_buf]
    mov rdx, [body_len]
    lea rcx, [hdr_ptrs]
    call http_request
    EPILOGUE
.too_long:
    mov eax, E_TOO_LONG
    EPILOGUE

; check_playability -> eax 0 if OK (or absent), 3 if refused
check_playability:
    PROLOGUE
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [k_playability]
    call find_sub
    test rax, rax
    jz .ok
    mov r12, rax
    mov r13, [resp_buf]
    add r13, [resp_len]
    mov rdi, r12
    mov rsi, r13
    lea rdx, [k_status]
    lea rcx, [status_buf]
    mov r8, 128
    call extract_string_field
    cmp rax, 0
    jl .ok
    lea rdi, [status_buf]
    lea rsi, [s_ok]
    call strcmp wrt ..plt
    test eax, eax
    jz .ok
    mov rdi, r12
    mov rsi, r13
    lea rdx, [k_reason]
    lea rcx, [reason_buf]
    mov r8, 1024
    call extract_string_field
    mov eax, 3
    EPILOGUE
.ok:
    xor eax, eax
    EPILOGUE

; print_refused: print status/reason captured by check_playability
print_refused:
    PROLOGUE
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [fmt_refused]
    lea rdx, [status_buf]
    lea rcx, [reason_buf]
    xor eax, eax
    call it_fprintf
    EPILOGUE


; Visitor/version cache: visitorData in .innertube-visitor and the WEB_REMIX
; client version in .innertube-version (working directory; cached
; both), so later runs skip the music.youtube.com fetch. --no-cache disables.
; load_cache_file(rdi=path, rsi=out buf, rdx=cap) -> eax 0 ok / 1 none
load_cache_file:
    PROLOGUE
    cmp qword [no_cache], 0
    jne .none
    mov r12, rsi
    mov r13, rdx
    lea rsi, [mode_rb]
    call fopen wrt ..plt
    test rax, rax
    jz .none
    mov rbx, rax
    mov rdi, r12
    mov esi, 1
    lea rdx, [r13 - 1]
    mov rcx, rbx
    call fread wrt ..plt
    mov r14, rax
    mov rdi, rbx
    call fclose wrt ..plt
    cmp r14, 0
    jle .none
    mov byte [r12 + r14], 0
    xor rcx, rcx
.scan:
    cmp rcx, r14
    jae .ok
    mov al, [r12 + rcx]
    cmp al, 32
    jbe .trim
    cmp al, '"'
    je .bad
    cmp al, 92
    je .bad
    inc rcx
    jmp .scan
.trim:
    test rcx, rcx
    jz .none
    mov byte [r12 + rcx], 0
.ok:
    xor eax, eax
    EPILOGUE
.bad:
.none:
    mov eax, 1
    EPILOGUE

; save_cache_file(rdi=path, rsi=value)
save_cache_file:
    PROLOGUE
    cmp qword [no_cache], 0
    jne .done
    cmp byte [rsi], 0
    je .done
    mov r12, rsi
    lea rsi, [mode_wb]
    call fopen wrt ..plt
    test rax, rax
    jz .done
    mov r13, rax
    mov rdi, r12
    call strlen wrt ..plt
    mov rdx, rax
    mov rdi, r12
    mov esi, 1
    mov rcx, r13
    call it_fwrite
    mov rdi, r13
    call fclose wrt ..plt
.done:
    EPILOGUE

load_visitor_cache:
    PROLOGUE
    lea rdi, [cache_file]
    lea rsi, [visitor_buf]
    mov edx, 1024
    call load_cache_file
    test eax, eax
    jnz .none
    lea rax, [visitor_buf]
    mov [visitor_ptr], rax
    xor eax, eax
    EPILOGUE
.none:
    mov eax, 1
    EPILOGUE

save_visitor_cache:
    PROLOGUE
    lea rdi, [cache_file]
    mov rsi, [visitor_ptr]
    call save_cache_file
    EPILOGUE

; fetch_visitor -> eax 0 ok / 1 fail. Sets visitor_ptr to visitor_buf.
fetch_visitor:
    PROLOGUE
    xor edi, edi
    lea rsi, [h_ua]
    lea rdx, [ua_chrome]
    call set_header
    mov edi, 1
    lea rsi, [h_cookie]
    lea rdx, [s_consent]
    call set_header
    mov edi, 2
    call term_headers
    lea rdi, [url_music]
    xor esi, esi
    xor edx, edx
    lea rcx, [hdr_ptrs]
    call http_request
    test eax, eax
    jnz .fail
    cmp qword [http_status], 200
    jne .fail
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [k_visitor_page]
    lea rcx, [visitor_buf]
    mov r8, 1024
    call extract_string_field
    cmp rax, 0
    jle .fail
    lea rax, [visitor_buf]
    mov [visitor_ptr], rax
    call save_visitor_cache
    xor eax, eax
    EPILOGUE
.fail:
    mov eax, 1
    EPILOGUE

; valid_id(rdi=cstr) -> eax 1/0 ([A-Za-z0-9_-]+)
valid_id:
    xor rcx, rcx
.loop:
    mov al, [rdi + rcx]
    test al, al
    jz .end
    cmp al, 'A'
    jb .digit
    cmp al, 'Z'
    jbe .ok_char
    cmp al, 'a'
    jb .sym
    cmp al, 'z'
    jbe .ok_char
    jmp .sym
.digit:
    cmp al, '0'
    jb .sym
    cmp al, '9'
    jbe .ok_char
.sym:
    cmp al, '-'
    je .ok_char
    cmp al, '_'
    je .ok_char
    xor eax, eax
    ret
.ok_char:
    inc rcx
    jmp .loop
.end:
    test rcx, rcx
    jz .empty
    mov eax, 1
    ret
.empty:
    xor eax, eax
    ret

; report_http(rdi=curl code) -> eax exit code (0 if ok, else prints + 4)
report_http:
    PROLOGUE
    cmp edi, E_TOO_LONG
    je .too_long
    test edi, edi
    jnz .curl_err
    cmp qword [http_status], 200
    jne .http_err
    xor eax, eax
    EPILOGUE
.curl_err:
    call curl_easy_strerror wrt ..plt
    mov rdx, rax
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [fmt_curl_err]
    xor eax, eax
    call it_fprintf
    mov eax, 4
    EPILOGUE
.http_err:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [fmt_http_err]
    mov rdx, [http_status]
    xor eax, eax
    call it_fprintf
    mov eax, 4
    EPILOGUE
.too_long:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_too_long]
    xor eax, eax
    call it_fprintf
    mov eax, 2
    EPILOGUE

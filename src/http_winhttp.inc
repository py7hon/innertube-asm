; widen(rdi=narrow cstr, rsi=wide out, rdx=max chars incl NUL) [ASCII only]
widen:
    xor rcx, rcx
    lea rax, [rdx - 1]
.loop:
    cmp rcx, rax
    jae .term
    movzx eax, byte [rdi + rcx]
    test al, al
    jz .term
    mov [rsi + rcx*2], ax
    inc rcx
    lea rax, [rdx - 1]
    jmp .loop
.term:
    mov word [rsi + rcx*2], 0
    ret

; parse_url(rdi=url) -> eax 0 ok / 1 bad. Fills host_buf, path_buf, url_port, url_secure.
parse_url:
    PROLOGUE
    mov r12, rdi
    cmp dword [r12], 0x70747468     ; "http"
    jne .bad
    cmp byte [r12 + 4], 's'
    je .https
    cmp byte [r12 + 4], ':'
    jne .bad
    cmp word [r12 + 5], 0x2f2f      ; "//"
    jne .bad
    lea rbx, [r12 + 7]
    mov qword [url_port], 80
    mov qword [url_secure], 0
    jmp .host
.https:
    cmp byte [r12 + 5], ':'
    jne .bad
    cmp word [r12 + 6], 0x2f2f
    jne .bad
    lea rbx, [r12 + 8]
    mov qword [url_port], 443
    mov qword [url_secure], 1
.host:
    xor rcx, rcx
.host_loop:
    mov al, [rbx]
    test al, al
    jz .host_done
    cmp al, '/'
    je .host_done
    cmp al, ':'
    je .port
    cmp rcx, 510
    jae .host_next
    lea rdx, [host_buf]
    mov [rdx + rcx], al
    inc rcx
.host_next:
    inc rbx
    jmp .host_loop
.port:
    lea rdx, [host_buf]
    mov byte [rdx + rcx], 0
    inc rbx
    xor rax, rax
.port_loop:
    mov cl, [rbx]
    cmp cl, '0'
    jb .port_done
    cmp cl, '9'
    ja .port_done
    imul rax, rax, 10
    movzx rcx, cl
    sub rcx, '0'
    add rax, rcx
    inc rbx
    jmp .port_loop
.port_done:
    test rax, rax
    jz .path
    mov [url_port], rax
    jmp .path
.host_done:
    lea rdx, [host_buf]
    mov byte [rdx + rcx], 0
.path:
    cmp byte [host_buf], 0
    je .bad
    xor rcx, rcx
    cmp byte [rbx], 0
    jne .path_loop
    lea rdx, [path_buf]
    mov word [rdx], 0x002f          ; "/" + NUL
    xor eax, eax
    EPILOGUE
.path_loop:
    mov al, [rbx]
    test al, al
    jz .path_done
    cmp rcx, 8190
    jae .path_next
    lea rdx, [path_buf]
    mov [rdx + rcx], al
    inc rcx
.path_next:
    inc rbx
    jmp .path_loop
.path_done:
    lea rdx, [path_buf]
    mov byte [rdx + rcx], 0
    xor eax, eax
    EPILOGUE
.bad:
    mov eax, 1
    EPILOGUE

; http_request(rdi=url, rsi=body or 0, rdx=body_len, rcx=hdr_ptrs)
;   -> eax 0 ok, else WinHTTP/GetLastError code. http_status filled.
http_request:
    PROLOGUE
    sub rsp, 64                     ; Win64 shadow space + stack args
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    mov qword [rbp-56], 0           ; hConnect
    mov qword [rbp-64], 0           ; hRequest
    mov qword [rbp-72], 0           ; error code
    mov qword [resp_len], 0
    mov qword [http_status], 0
    cmp qword [resp_buf], 0
    jne .have_buf
    mov edi, 524288
    call w_malloc
    mov [resp_buf], rax
    mov qword [resp_cap], 524288
.have_buf:
    mov rax, [resp_buf]
    mov byte [rax], 0
    mov rdi, r12
    call parse_url
    test eax, eax
    jz .parsed
    mov qword [rbp-72], 87          ; ERROR_INVALID_PARAMETER
    jmp .cleanup
.parsed:
    lea rdi, [host_buf]
    lea rsi, [host_w]
    mov edx, 512
    call widen
    lea rdi, [path_buf]
    lea rsi, [path_w]
    mov edx, 8192
    call widen
    mov rdi, [cli_ua]
    lea rsi, [ua_w]
    mov edx, 512
    call widen
    mov byte [hdr_block], 0
    xor ebx, ebx
.hdr_loop:
    mov rax, [r15 + rbx*8]
    test rax, rax
    jz .hdr_done
    lea rdi, [hdr_block]
    mov rsi, rax
    call w_strcat
    lea rdi, [hdr_block]
    lea rsi, [s_crlf]
    call w_strcat
    inc rbx
    jmp .hdr_loop
.hdr_done:
    lea rdi, [hdr_block]
    lea rsi, [h_accept_gzip]
    call w_strcat
    lea rdi, [hdr_block]
    call w_strlen
    mov [rbp-104], rax
    lea rdi, [hdr_block]
    lea rsi, [hdr_w]
    mov edx, 8192
    call widen
    mov rax, [g_hSession]
    test rax, rax
    jnz .session_ok
    lea rcx, [ua_w]
    xor edx, edx                    ; WINHTTP_ACCESS_TYPE_DEFAULT_PROXY (avoids WPAD lookup)
    xor r8, r8
    xor r9, r9
    mov qword [rsp+32], 0
    call WinHttpOpen
    test rax, rax
    jnz .store_session
    lea rcx, [ua_w]
    mov edx, 4                      ; WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY fallback
    xor r8, r8
    xor r9, r9
    mov qword [rsp+32], 0
    call WinHttpOpen
    test rax, rax
    jz .fail_last
.store_session:
    mov [g_hSession], rax
    mov rcx, rax
    mov edx, 8000
    mov r8d, 8000
    mov r9d, 8000
    mov qword [rsp+32], 8000
    call WinHttpSetTimeouts
    mov rax, [g_hSession]
.session_ok:
    mov [rbp-48], rax
    mov rcx, rax
    mov rcx, [rbp-48]
    lea rdx, [host_w]
    mov r8, [url_port]
    xor r9, r9
    call WinHttpConnect
    test rax, rax
    jz .fail_last
    mov [rbp-56], rax
    lea rdx, [verb_get]
    test r13, r13
    jz .verb_ok
    lea rdx, [verb_post]
.verb_ok:
    mov rcx, [rbp-56]
    lea r8, [path_w]
    xor r9, r9
    mov qword [rsp+32], 0
    mov qword [rsp+40], 0
    mov qword [rsp+48], 0
    cmp qword [url_secure], 0
    je .open_req
    mov qword [rsp+48], 0x800000    ; WINHTTP_FLAG_SECURE
.open_req:
    call WinHttpOpenRequest
    test rax, rax
    jz .fail_last
    mov [rbp-64], rax
    mov rcx, rax
    mov edx, 118                    ; WINHTTP_OPTION_DECOMPRESSION
    lea r8, [decomp_flags]
    mov r9d, 4
    call WinHttpSetOption
    mov rcx, [rbp-64]
    lea rdx, [hdr_w]
    mov r8, [rbp-104]
    mov r9, r13
    mov [rsp+32], r14
    mov [rsp+40], r14
    mov qword [rsp+48], 0
    call WinHttpSendRequest
    test eax, eax
    jz .fail_last
    mov rcx, [rbp-64]
    xor edx, edx
    call WinHttpReceiveResponse
    test eax, eax
    jz .fail_last
    mov dword [rbp-80], 0
    mov dword [rbp-88], 4
    mov rcx, [rbp-64]
    mov edx, 0x20000013             ; STATUS_CODE | FLAG_NUMBER
    xor r8, r8
    lea r9, [rbp-80]
    lea rax, [rbp-88]
    mov [rsp+32], rax
    mov qword [rsp+40], 0
    call WinHttpQueryHeaders
    mov eax, [rbp-80]
    mov [http_status], rax
.read_loop:
    mov dword [rbp-80], 0
    mov rcx, [rbp-64]
    lea rdx, [rbp-80]
    call WinHttpQueryDataAvailable
    test eax, eax
    jz .fail_last
    mov eax, [rbp-80]
    test eax, eax
    jz .done_read
    mov [rbp-88], rax
    mov rax, [resp_len]
    add rax, [rbp-88]
    inc rax
    cmp rax, [resp_cap]
    jbe .have_cap
    mov rbx, [resp_cap]
    test rbx, rbx
    jnz .grow
    mov rbx, 65536
.grow:
    cmp rbx, rax
    jae .realloc
    shl rbx, 1
    jmp .grow
.realloc:
    mov rdi, [resp_buf]
    mov rsi, rbx
    call w_realloc
    test rax, rax
    jz .fail_mem
    mov [resp_buf], rax
    mov [resp_cap], rbx
.have_cap:
    mov dword [rbp-96], 0
    mov rcx, [rbp-64]
    mov rdx, [resp_buf]
    add rdx, [resp_len]
    mov r8, [rbp-88]
    lea r9, [rbp-96]
    call WinHttpReadData
    test eax, eax
    jz .fail_last
    mov eax, [rbp-96]
    test eax, eax
    jz .done_read
    add [resp_len], rax
    mov rcx, [resp_buf]
    add rcx, [resp_len]
    mov byte [rcx], 0
    jmp .read_loop
.done_read:
    mov qword [rbp-72], 0
    jmp .cleanup
.fail_mem:
    mov qword [rbp-72], 8           ; ERROR_NOT_ENOUGH_MEMORY
    jmp .cleanup
.fail_last:
    call GetLastError
    mov [rbp-72], rax
    cmp qword [rbp-72], 0
    jne .cleanup
    mov qword [rbp-72], 1
.cleanup:
    cmp qword [rbp-64], 0
    je .close2
    mov rcx, [rbp-64]
    call WinHttpCloseHandle
.close2:
    cmp qword [rbp-56], 0
    je .out
    mov rcx, [rbp-56]
    call WinHttpCloseHandle
.out:
    mov rax, [rbp-72]
    add rsp, 64
    EPILOGUE

section .data
    verb_get  dw 'G', 'E', 'T', 0
    verb_post dw 'P', 'O', 'S', 'T', 0
    decomp_flags dd 3               ; GZIP | DEFLATE
    s_crlf    db 13, 10, 0
    h_accept_gzip db "Accept-Encoding: gzip", 13, 10, 0
section .text

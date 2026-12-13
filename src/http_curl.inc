; curl write callback: appends to resp_buf (grows via realloc)
write_cb:
    PROLOGUE
    mov r12, rdi
    mov rax, rsi
    imul rax, rdx
    mov r13, rax
    mov rax, [resp_len]
    add rax, r13
    inc rax
    cmp rax, [resp_cap]
    jbe .have_cap
    mov r14, [resp_cap]
    test r14, r14
    jnz .grow
    mov r14, 65536
.grow:
    cmp r14, rax
    jae .realloc
    shl r14, 1
    jmp .grow
.realloc:
    mov rdi, [resp_buf]
    mov rsi, r14
    call realloc wrt ..plt
    test rax, rax
    jz .fail
    mov [resp_buf], rax
    mov [resp_cap], r14
.have_cap:
    mov rdi, [resp_buf]
    add rdi, [resp_len]
    mov rsi, r12
    mov rdx, r13
    call memcpy wrt ..plt
    add [resp_len], r13
    mov rax, [resp_buf]
    add rax, [resp_len]
    mov byte [rax], 0
    mov rax, r13
    EPILOGUE
.fail:
    xor eax, eax
    EPILOGUE

%macro SETOPT 2
    mov rdi, rbx
    mov esi, %1
    mov rdx, %2
    xor eax, eax
    call curl_easy_setopt wrt ..plt
%endmacro

; http_request(rdi=url, rsi=body or 0, rdx=body_len, rcx=hdr_ptrs)
;   -> eax curl code; http_status filled. Response in resp_buf/resp_len.
http_request:
    PROLOGUE
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    mov qword [resp_len], 0
    mov qword [http_status], 0
    cmp qword [resp_buf], 0
    jne .init
    mov edi, 65536
    call malloc wrt ..plt
    mov [resp_buf], rax
    mov qword [resp_cap], 65536
.init:
    mov rax, [resp_buf]
    mov byte [rax], 0
    call curl_easy_init wrt ..plt
    test rax, rax
    jz .fail
    mov rbx, rax
    mov qword [rbp-48], 0
    xor rcx, rcx
.hdr_loop:
    mov rax, [r15 + rcx*8]
    test rax, rax
    jz .hdr_done
    mov [rbp-56], rcx
    mov rdi, [rbp-48]
    mov rsi, rax
    call curl_slist_append wrt ..plt
    mov [rbp-48], rax
    mov rcx, [rbp-56]
    inc rcx
    jmp .hdr_loop
.hdr_done:
    SETOPT CURLOPT_URL, r12
    lea rax, [write_cb]
    SETOPT CURLOPT_WRITEFUNCTION, rax
    SETOPT CURLOPT_WRITEDATA, 0
    SETOPT CURLOPT_HTTPHEADER, [rbp-48]
    SETOPT CURLOPT_TIMEOUT, 8
    SETOPT CURLOPT_FOLLOWLOCATION, 1
    lea rax, [empty_str]
    SETOPT CURLOPT_ACCEPT_ENCODING, rax
    test r13, r13
    jz .get
    SETOPT CURLOPT_POST, 1
    SETOPT CURLOPT_POSTFIELDS, r13
    SETOPT CURLOPT_POSTFIELDSIZE, r14
    jmp .perform
.get:
    SETOPT CURLOPT_HTTPGET, 1
.perform:
    mov rdi, rbx
    call curl_easy_perform wrt ..plt
    mov [rbp-64], rax
    mov rdi, rbx
    mov esi, CURLINFO_RESPONSE_CODE
    lea rdx, [http_status]
    xor eax, eax
    call curl_easy_getinfo wrt ..plt
    mov rdi, rbx
    call curl_easy_cleanup wrt ..plt
    mov rdi, [rbp-48]
    call curl_slist_free_all wrt ..plt
    mov rax, [rbp-64]
    EPILOGUE
.fail:
    mov eax, -1
    EPILOGUE

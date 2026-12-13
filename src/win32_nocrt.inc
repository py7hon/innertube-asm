; win32_nocrt.inc - Pure KERNEL32.dll runtime (zero CRT, zero UCRT).
; All w_* helpers use SysV register args (rdi, rsi, rdx, rcx, r8, r9).

main:
    sub rsp, 40
    mov ecx, 65001                  ; CP_UTF8
    call SetConsoleOutputCP
    mov ecx, -10                    ; STD_INPUT_HANDLE
    call GetStdHandle
    mov [h_stdin], rax
    mov ecx, -11                    ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov [h_stdout], rax
    mov ecx, -12                    ; STD_ERROR_HANDLE
    call GetStdHandle
    mov [h_stderr], rax
    call GetProcessHeap
    mov [h_heap], rax
    call GetCommandLineA
    mov rdi, rax
    call parse_cmdline              ; rax = argc, argv_ptrs filled
    mov rdi, rax
    lea rsi, [argv_ptrs]
    call main_sysv
    mov ecx, eax
    call ExitProcess

; parse_cmdline(rdi=cmdline) -> rax = argc, fills argv_ptrs & cmdline_buf
parse_cmdline:
    lea rsi, [cmdline_buf]
    lea r8, [argv_ptrs]
    xor r9d, r9d                    ; argc
    xor ecx, ecx                    ; out idx
.skip_ws:
    mov al, [rdi]
    test al, al
    jz .done
    cmp al, ' '
    je .ws1
    cmp al, 9
    je .ws1
    jmp .arg_start
.ws1:
    inc rdi
    jmp .skip_ws
.arg_start:
    cmp r9d, 63
    jae .done
    lea rax, [rsi + rcx]
    mov [r8 + r9*8], rax
    inc r9d
    xor edx, edx                    ; in_quote = 0
.arg_loop:
    mov al, [rdi]
    test al, al
    jz .arg_end
    test edx, edx
    jnz .in_q
    cmp al, ' '
    je .arg_end
    cmp al, 9
    je .arg_end
    cmp al, '"'
    je .toggle_q
    jmp .put
.in_q:
    cmp al, '"'
    je .toggle_q
.put:
    cmp rcx, 4094
    jae .next_ch
    mov [rsi + rcx], al
    inc rcx
.next_ch:
    inc rdi
    jmp .arg_loop
.toggle_q:
    xor edx, 1
    inc rdi
    jmp .arg_loop
.arg_end:
    mov byte [rsi + rcx], 0
    inc rcx
    cmp byte [rdi], 0
    je .done
    inc rdi
    jmp .skip_ws
.done:
    mov qword [r8 + r9*8], 0
    mov eax, r9d
    ret

get_stdin:
    mov rax, [h_stdin]
    ret
get_stdout:
    mov rax, [h_stdout]
    ret
get_stderr:
    mov rax, [h_stderr]
    ret

; --- String & memory primitives (pure assembly) ---
w_strlen:
    xor eax, eax
.loop:
    cmp byte [rdi + rax], 0
    je .done
    inc rax
    jmp .loop
.done:
    ret

w_strcmp:
    xor ecx, ecx
.loop:
    mov al, [rdi + rcx]
    mov dl, [rsi + rcx]
    cmp al, dl
    jne .diff
    test al, al
    jz .eq
    inc rcx
    jmp .loop
.eq:
    xor eax, eax
    ret
.diff:
    movzx eax, al
    movzx edx, dl
    sub eax, edx
    ret

w_strcpy:
    mov rax, rdi
    xor ecx, ecx
.loop:
    mov dl, [rsi + rcx]
    mov [rdi + rcx], dl
    test dl, dl
    jz .done
    inc rcx
    jmp .loop
.done:
    ret

w_strcat:
    mov rax, rdi
    xor ecx, ecx
.find_end:
    cmp byte [rdi + rcx], 0
    je .copy
    inc rcx
    jmp .find_end
.copy:
    xor edx, edx
.cloop:
    mov r8b, [rsi + rdx]
    mov [rdi + rcx], r8b
    test r8b, r8b
    jz .done
    inc rcx
    inc rdx
    jmp .cloop
.done:
    ret

w_memcpy:
    mov rax, rdi
    mov rcx, rdx
    rep movsb
    ret

; --- Heap primitives (KERNEL32 ProcessHeap) ---
w_malloc:
    sub rsp, 40
    mov r8, rdi
    mov rcx, [h_heap]
    xor edx, edx
    call HeapAlloc
    add rsp, 40
    ret

w_realloc:
    test rdi, rdi
    jnz .do_realloc
    mov rdi, rsi
    jmp w_malloc
.do_realloc:
    sub rsp, 40
    mov r9, rsi
    mov r8, rdi
    mov rcx, [h_heap]
    xor edx, edx
    call HeapReAlloc
    add rsp, 40
    ret

w_free:
    test rdi, rdi
    jz .done
    sub rsp, 40
    mov r8, rdi
    mov rcx, [h_heap]
    xor edx, edx
    call HeapFree
    add rsp, 40
.done:
    ret

; --- I/O primitives ---
; w_fwrite(rdi=ptr, rsi=size, rdx=nmemb, rcx=handle) -> rax bytes
; While the it_call sink is active, stdout/stderr writes go to the sink
; buffer instead of the console (file writes, e.g. visitor cache, pass
; through: their handle is neither h_stdout nor h_stderr).
w_fwrite:
    cmp qword [sink_active], 0
    je .console
    cmp rcx, [h_stdout]
    je .sink
    cmp rcx, [h_stderr]
    jne .console
.sink:
    mov rax, rsi
    imul rax, rdx
    push rax
    mov rsi, rax
    call sink_append
    pop rax
    ret
.console:
    push rbp
    mov rbp, rsp
    sub rsp, 48
    mov rax, rsi
    imul rax, rdx
    mov r8d, eax                    ; nBytes
    mov rdx, rdi                    ; lpBuffer
    ; rcx already hFile
    lea r9, [rbp - 8]               ; lpNumberOfBytesWritten
    mov qword [rsp + 32], 0
    call WriteFile
    mov eax, [rbp - 8]
    add rsp, 48
    pop rbp
    ret

; w_fopen(rdi=path, rsi=mode) -> rax handle or 0  (mode[0]=='w' -> write)
w_fopen:
    push rbp
    mov rbp, rsp
    sub rsp, 72
    mov rcx, rdi                    ; lpFileName
    cmp byte [rsi], 'w'
    je .write
    mov edx, 0x80000000             ; GENERIC_READ
    mov qword [rsp + 32], 3        ; OPEN_EXISTING
    jmp .go
.write:
    mov edx, 0x40000000             ; GENERIC_WRITE
    mov qword [rsp + 32], 2        ; CREATE_ALWAYS
.go:
    mov r8d, 1                      ; FILE_SHARE_READ
    xor r9d, r9d                    ; lpSecurityAttributes
    mov qword [rsp + 40], 0x80     ; FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 48], 0        ; hTemplateFile
    call CreateFileA
    cmp rax, -1
    jne .ok
    xor eax, eax
.ok:
    add rsp, 72
    pop rbp
    ret

; w_fread(rdi=buf, rsi=size, rdx=nmemb, rcx=handle) -> rax bytes read
w_fread:
    push rbp
    mov rbp, rsp
    sub rsp, 48
    mov rax, rsi
    imul rax, rdx
    mov r8d, eax                    ; nBytes
    mov rdx, rdi                    ; lpBuffer
    lea r9, [rbp - 8]
    mov qword [rbp - 8], 0
    mov qword [rsp + 32], 0
    call ReadFile
    mov eax, [rbp - 8]
    add rsp, 48
    pop rbp
    ret

; w_fclose(rdi=handle)
w_fclose:
    sub rsp, 40
    mov rcx, rdi
    call CloseHandle
    add rsp, 40
    ret

; w_time(rdi=ignored) -> rax unix seconds via GetSystemTimeAsFileTime
w_time:
    sub rsp, 40
    lea rcx, [rsp + 32]
    call GetSystemTimeAsFileTime
    mov rax, [rsp + 32]
    mov rcx, 116444736000000000     ; 1601 -> 1970 epoch, 100ns units
    sub rax, rcx
    xor edx, edx
    mov rcx, 10000000
    div rcx
    add rsp, 40
    ret

; w_puts(rdi=cstr)
w_puts:
    PROLOGUE
    mov r12, rdi
    call w_strlen
    mov r13, rax
    mov rdi, r12
    mov esi, 1
    mov rdx, r13
    mov rcx, [h_stdout]
    call w_fwrite
    lea rdi, [nl_char]
    mov esi, 1
    mov rdx, 1
    mov rcx, [h_stdout]
    call w_fwrite
    EPILOGUE

; w_fgets(rdi=buf, rsi=cap, rdx=handle) -> rax buf or 0 on EOF
w_fgets:
    PROLOGUE
    mov r12, rdi                    ; buf
    mov r13, rsi                    ; cap
    mov r14, rdx                    ; handle
    xor r15, r15                    ; count
    dec r13                         ; max chars
    sub rsp, 48
.loop:
    cmp r15, r13
    jae .done
    mov rcx, r14
    lea rdx, [rsp + 40]             ; 1-byte buf
    mov r8d, 1
    lea r9, [rsp + 44]              ; bytesRead
    mov qword [rsp + 32], 0
    call ReadFile
    test eax, eax
    jz .eof_chk
    mov eax, [rsp + 44]
    test eax, eax
    jz .eof_chk
    mov al, [rsp + 40]
    mov [r12 + r15], al
    inc r15
    cmp al, 10
    je .done
    jmp .loop
.eof_chk:
    test r15, r15
    jz .ret_null
.done:
    add rsp, 48
    mov byte [r12 + r15], 0
    mov rax, r12
    EPILOGUE
.ret_null:
    add rsp, 48
    xor eax, eax
    EPILOGUE

; --- Minimal printf/fprintf supporting %s, %llu, %ld ---
; fmt_out(rdi=handle, rsi=fmt, rdx=a0, rcx=a1, r8=a2, r9=a3, [rbp+16]=a4)
fmt_out:
    PROLOGUE
    ; Save args in [rbp-48..rbp-88] (PROLOGUE reserves 72 bytes: rbp-48..rbp-112)
    mov [rbp - 48], rdx
    mov [rbp - 56], rcx
    mov [rbp - 64], r8
    mov [rbp - 72], r9
    mov rax, [rbp + 16]             ; optional 5th vararg (for fmt_video)
    mov [rbp - 80], rax
    mov r12, rdi                    ; handle
    mov r13, rsi                    ; fmt
    lea r14, [fmt_buf]              ; out
    xor r15d, r15d                  ; out len
    xor ebx, ebx                    ; arg idx 0..4
.loop:
    mov al, [r13]
    test al, al
    jz .flush
    cmp al, '%'
    je .spec
    cmp r15d, 16380
    jae .next_ch
    mov [r14 + r15], al
    inc r15d
.next_ch:
    inc r13
    jmp .loop
.spec:
    inc r13
    mov al, [r13]
    cmp al, 's'
    je .do_str
    cmp al, 'l'
    je .do_long
    jmp .next_ch
.do_long:
    inc r13
    mov al, [r13]
    cmp al, 'l'
    je .do_llu
    cmp al, 'd'
    je .do_ld
    jmp .next_ch
.do_llu:
    inc r13                         ; skip 'u'
    mov rax, rbx
    neg rax
    mov rax, [rbp - 48 + rax*8]
    inc ebx
    call .append_u64
    jmp .next_ch
.do_ld:
    mov rax, rbx
    neg rax
    mov rax, [rbp - 48 + rax*8]
    inc ebx
    test rax, rax
    jns .ld_pos
    neg rax
    cmp r15d, 16380
    jae .ld_pos
    mov byte [r14 + r15], '-'
    inc r15d
.ld_pos:
    call .append_u64
    jmp .next_ch
.do_str:
    mov rax, rbx
    neg rax
    mov rsi, [rbp - 48 + rax*8]
    inc ebx
.sloop:
    mov al, [rsi]
    test al, al
    jz .next_ch
    cmp r15d, 16380
    jae .next_ch
    mov [r14 + r15], al
    inc r15d
    inc rsi
    jmp .sloop
.append_u64:
    ; converts rax to decimal into fmt_buf + r15
    lea rcx, [num_tmp]
    xor r8d, r8d
    mov r9, 10
.dloop:
    xor edx, edx
    div r9
    add dl, '0'
    mov [rcx + r8], dl
    inc r8d
    test rax, rax
    jnz .dloop
.rev:
    dec r8d
    mov al, [rcx + r8]
    cmp r15d, 16380
    jae .rev_skip
    mov [r14 + r15], al
    inc r15d
.rev_skip:
    test r8d, r8d
    jnz .rev
    ret
.flush:
    mov rdi, r14
    mov esi, 1
    mov rdx, r15
    mov rcx, r12
    call w_fwrite
    xor eax, eax
    EPILOGUE

it_printf:
    jmp w_printf
it_fprintf:
    jmp w_fprintf
it_puts:
    jmp w_puts
it_fwrite:
    jmp w_fwrite

w_printf:
    ; rdi=fmt, rsi=a0, rdx=a1, rcx=a2, r8=a3, r9=a4 -> shift to fmt_out
    push r9                         ; becomes [rbp+16] inside fmt_out? No, call pushes retaddr!
    mov r9, r8
    mov r8, rcx
    mov rcx, rdx
    mov rdx, rsi
    mov rsi, rdi
    mov rdi, [h_stdout]
    call fmt_out
    add rsp, 8
    ret

w_fprintf:
    ; rdi=handle, rsi=fmt, rdx=a0, rcx=a1, r8=a2, r9=a3
    sub rsp, 8                      ; dummy slot for [rbp+16]
    call fmt_out
    add rsp, 8
    ret

; --- Fast Win32 read_file(rdi=path) -> eax 0 ok / 1 fail (reuses resp_buf!) ---
read_file:
    PROLOGUE
    sub rsp, 48
    mov rcx, rdi                    ; lpFileName
    mov edx, 0x80000000             ; GENERIC_READ
    mov r8d, 1                      ; FILE_SHARE_READ
    xor r9d, r9d
    mov qword [rsp + 32], 3         ; OPEN_EXISTING
    mov qword [rsp + 40], 0x80      ; FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .fail
    mov r12, rax                    ; hFile
    mov rcx, r12
    lea rdx, [rbp - 48]             ; LARGE_INTEGER size
    call GetFileSizeEx
    test eax, eax
    jz .fail_close
    mov r13, [rbp - 48]             ; size
    lea rax, [r13 + 1]
    cmp rax, [resp_cap]
    jbe .have_buf
    mov rdi, [resp_buf]
    mov rsi, rax
    call w_realloc
    test rax, rax
    jz .fail_close
    mov [resp_buf], rax
    lea rax, [r13 + 1]
    mov [resp_cap], rax
.have_buf:
    mov rcx, r12
    mov rdx, [resp_buf]
    mov r8d, r13d
    lea r9, [rbp - 56]              ; bytesRead
    mov qword [rsp + 32], 0
    call ReadFile
    test eax, eax
    jz .fail_close
    mov eax, [rbp - 56]
    mov [resp_len], rax
    mov rcx, [resp_buf]
    add rcx, rax
    mov byte [rcx], 0
    mov rcx, r12
    call CloseHandle
    xor eax, eax
    add rsp, 48
    EPILOGUE
.fail_close:
    mov rcx, r12
    call CloseHandle
.fail:
    mov eax, 1
    add rsp, 48
    EPILOGUE

; --- Lazy loader for winhttp.dll (skipped entirely in --file mode) ---
ensure_winhttp:
    cmp qword [h_winhttp], 0
    jne .ok
    PROLOGUE
    sub rsp, 32
    lea rcx, [s_winhttp_dll]
    call LoadLibraryA
    test rax, rax
    jz .fail
    mov [h_winhttp], rax
    mov r12, rax
    lea r13, [winhttp_names]
    lea r14, [winhttp_ptrs]
    xor r15d, r15d
.loop:
    mov rdx, [r13 + r15*8]
    test rdx, rdx
    jz .done
    mov rcx, r12
    call GetProcAddress
    test rax, rax
    jz .fail
    mov [r14 + r15*8], rax
    inc r15d
    jmp .loop
.done:
    xor eax, eax
    add rsp, 32
    EPILOGUE
.fail:
    mov eax, 1
    add rsp, 32
    EPILOGUE
.ok:
    xor eax, eax
    ret

; --- DLL entry & in-process C ABI exports ---
global DllMain, it_pick_audio, it_pick_video, it_call
DllMain:
    cmp edx, 1                      ; DLL_PROCESS_ATTACH
    jne .ok
    sub rsp, 40
    call GetProcessHeap
    mov [h_heap], rax
    mov ecx, -10
    call GetStdHandle
    mov [h_stdin], rax
    mov ecx, -11
    call GetStdHandle
    mov [h_stdout], rax
    mov ecx, -12
    call GetStdHandle
    mov [h_stderr], rax
    add rsp, 40
.ok:
    mov eax, 1
    ret

; int it_pick_audio(const char* json, uint64_t len, int mode, char* url_out, uint64_t cap)
; Win64 callers expect rdi/rsi preserved; the SysV-style body clobbers them.
it_pick_audio:
    push rdi
    push rsi
    sub  rsp, 56
    mov  rax, [rsp + 112]           ; 5th argument (cap)
    mov  [rsp + 32], rax
    call it_pick_audio_impl
    add  rsp, 56
    pop  rsi
    pop  rdi
    ret

it_pick_audio_impl:
    PROLOGUE
    mov [resp_buf], rcx
    mov [resp_len], rdx
    movsxd rax, r8d
    mov [mode], rax
    mov r12, r9
    mov r13, [rbp + 48]
    call check_playability
    test eax, eax
    jz .playable
    mov eax, -3
    EPILOGUE
.playable:
    call scan_objects
    call pick_audio
    cmp rax, 0
    jl .no_audio
    mov rdi, rax
    call obj_range
    lea rdx, [k_url]
    mov rcx, r12
    mov r8, r13
    call extract_string_field
    mov rax, [sel_itag]
    EPILOGUE
.no_audio:
    mov eax, -1
    EPILOGUE

; int it_pick_video(const char* json, uint64_t len, uint64_t max_h, char* url_out, uint64_t cap)
; Win64 callers expect rdi/rsi preserved; the SysV-style body clobbers them.
it_pick_video:
    push rdi
    push rsi
    sub  rsp, 56
    mov  rax, [rsp + 112]           ; 5th argument (cap)
    mov  [rsp + 32], rax
    call it_pick_video_impl
    add  rsp, 56
    pop  rsi
    pop  rdi
    ret

it_pick_video_impl:
    PROLOGUE
    mov [resp_buf], rcx
    mov [resp_len], rdx
    mov [max_height], r8
    mov r12, r9
    mov r13, [rbp + 48]
    call check_playability
    test eax, eax
    jz .playable
    mov eax, -3
    EPILOGUE
.playable:
    call scan_objects
    call pick_video
    cmp rax, 0
    jl .no_video
    mov rdi, rax
    call obj_range
    lea rdx, [k_url]
    mov rcx, r12
    mov r8, r13
    call extract_string_field
    xor eax, eax
    EPILOGUE
.no_video:
    mov eax, -1
    EPILOGUE

; int64_t it_call(const char* mode, const char* arg1, const char* arg2,
;                 const char* cookie_file, char* out, uint64_t cap)
; Win64 ABI -> SysV internal (see src/ffi.inc / innertube.h).
it_call:
    push rdi
    push rsi
    sub  rsp, 56
    call it_call_win64
    add  rsp, 56
    pop  rsi
    pop  rdi
    ret

it_call_win64:
    PROLOGUE
    mov rdi, rcx
    mov rsi, rdx
    mov rdx, r8
    mov rcx, r9
    mov r8, [rbp + 128]         ; 5th argument (out), past the wrapper frame
    mov r9, [rbp + 136]         ; 6th argument (cap)
    call it_call_sysv
    EPILOGUE

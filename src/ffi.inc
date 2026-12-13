; ffi.inc - in-process C ABI (see innertube.h).
;
; it_call(mode, arg1, arg2, cookie_file, out, cap) runs one CLI feature
; in-process and captures everything it would print (stdout and stderr)
; into out[0..cap), NUL-terminated. Returns bytes written (>= 0) on
; success, or the negative CLI exit code (-2 usage/auth, -3 refused,
; -4 HTTP) with the error text still in out.
;
; Capture works through an output sink: it_printf/it_fprintf/it_puts/
; it_fwrite (Linux, below) and w_fwrite (Windows no-CRT) append to the
; sink instead of the console while it is active. The CLI never activates
; the sink, so CLI behaviour is unchanged. Not thread-safe: the whole
; client keeps state in globals, like the CLI. One call at a time.
;
; Modes: every --<mode> from ytm.inc without the dashes (search, suggest,
; home, moods, mood, charts, new, browse, artist, album-page, playlist,
; radio, related, lyrics, credits, continuation, library, history,
; uploads, account, like, dislike, unlike, subscribe, unsubscribe,
; create-playlist, delete-playlist, add-to, edit-playlist), plus player
; modes: "player" (best audio), "player-aac", "player-opus", "player-ios",
; "player-url" (URL only), "video" (arg2 = max height, default 720),
; "hls", "album" (raw /next JSON). arg1/arg2 mirror the CLI arguments;
; for "search" arg2 is the filter name, for "home"/"browse"/"artist"/
; "album-page"/"playlist" arg2 is browse params, for "create-playlist"
; arg2 is an optional videoId. cookie_file may be NULL/"" for anonymous.

section .bss
    sink_buf    resq 1
    sink_cap    resq 1
    sink_len    resq 1
    sink_active resq 1
    ffi_opt_buf resb 64

section .data
    ffi_m_player  db "player", 0
    ffi_m_paac    db "player-aac", 0
    ffi_m_popus   db "player-opus", 0
    ffi_m_pios    db "player-ios", 0
    ffi_m_purl    db "player-url", 0
    ffi_m_video   db "video", 0
    ffi_m_hls     db "hls", 0
    ffi_m_album   db "album", 0
    ffi_m_search  db "search", 0
    ffi_m_home    db "home", 0
    ffi_m_browse  db "browse", 0
    ffi_m_artist  db "artist", 0
    ffi_m_albumpg db "album-page", 0
    ffi_m_playlist db "playlist", 0
    ffi_m_createpl db "create-playlist", 0
    ffi_dashes    db "--", 0
    ffi_msg_mode  db "unknown it_call mode", 10, 0

section .text

; sink_append(rdi=ptr, rsi=len): bounded append to the active sink.
sink_append:
    cmp qword [sink_active], 0
    je .done
    mov rax, [sink_cap]
    test rax, rax
    jz .done
    dec rax                     ; reserve room for NUL
    sub rax, [sink_len]
    jbe .done                   ; full (or cap < len+1)
    cmp rsi, rax
    jbe .len_ok
    mov rsi, rax
.len_ok:
    mov rcx, [sink_buf]
    add rcx, [sink_len]
    xor edx, edx
.copy:
    cmp rdx, rsi
    jae .copied
    mov al, [rdi + rdx]
    mov [rcx + rdx], al
    inc rdx
    jmp .copy
.copied:
    add [sink_len], rsi
    mov rcx, [sink_buf]
    add rcx, [sink_len]
    mov byte [rcx], 0
.done:
    ret

; __LINUX_ONLY_BEGIN__
; Linux output wrappers: libc when the sink is inactive (CLI), sink when
; active (it_call). it_printf/it_fprintf forward varargs via a hand-built
; SysV va_list into vsnprintf/vprintf/vfprintf.

; build_va: called with rbp frame of it_printf/it_fprintf set up as:
;   push rbp; mov rbp,rsp; push rbx; push r12; sub rsp,208
;   reg_save_area at rsp, va_list at rsp+176, stack args at rbp+16.
; Saves rdi..r9 into reg_save_area. Clobbers rax only.
%macro BUILD_VA 1
    mov [rsp], rdi
    mov [rsp + 8], rsi
    mov [rsp + 16], rdx
    mov [rsp + 24], rcx
    mov [rsp + 32], r8
    mov [rsp + 40], r9
    mov dword [rsp + 176], %1   ; gp_offset
    mov dword [rsp + 180], 48   ; fp_offset (no FP varargs used)
    lea rax, [rbp + 16]
    mov [rsp + 184], rax        ; overflow_arg_area
    mov [rsp + 192], rsp        ; reg_save_area
%endmacro

it_printf:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 208
    mov r12, rdi                ; fmt
    BUILD_VA 8
    cmp qword [sink_active], 0
    jne .sink
    mov rdi, r12
    lea rsi, [rsp + 176]
    xor eax, eax
    call vprintf wrt ..plt
    jmp .out
.sink:
    mov rdi, [sink_buf]
    add rdi, [sink_len]
    mov rsi, [sink_cap]
    sub rsi, [sink_len]
    mov rdx, r12
    lea rcx, [rsp + 176]
    xor eax, eax
    call vsnprintf wrt ..plt
    ; rax = would-be length; advance by what fit
    mov rcx, [sink_cap]
    sub rcx, [sink_len]
    test rcx, rcx
    jz .out
    dec rcx
    cmp rax, rcx
    jbe .adv
    mov rax, rcx
.adv:
    add [sink_len], rax
.out:
    add rsp, 208
    pop r12
    pop rbx
    pop rbp
    ret

it_fprintf:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 208
    mov rbx, rdi                ; FILE*
    mov r12, rsi                ; fmt
    BUILD_VA 16
    cmp qword [sink_active], 0
    jne .sink
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rsp + 176]
    xor eax, eax
    call vfprintf wrt ..plt
    jmp .out
.sink:
    mov rdi, [sink_buf]
    add rdi, [sink_len]
    mov rsi, [sink_cap]
    sub rsi, [sink_len]
    mov rdx, r12
    lea rcx, [rsp + 176]
    xor eax, eax
    call vsnprintf wrt ..plt
    mov rcx, [sink_cap]
    sub rcx, [sink_len]
    test rcx, rcx
    jz .out
    dec rcx
    cmp rax, rcx
    jbe .adv
    mov rax, rcx
.adv:
    add [sink_len], rax
.out:
    add rsp, 208
    pop r12
    pop rbx
    pop rbp
    ret

it_puts:
    cmp qword [sink_active], 0
    jne .sink
    jmp puts wrt ..plt
.sink:
    PROLOGUE
    mov r12, rdi
    call strlen wrt ..plt
    mov rdi, r12
    mov rsi, rax
    call sink_append
    lea rdi, [ffi_nl]
    mov esi, 1
    call sink_append
    xor eax, eax
    EPILOGUE

it_fwrite:
    cmp qword [sink_active], 0
    je .libc
    mov rax, [rel stdout wrt ..gotpc]
    cmp rcx, [rax]
    je .sink
    mov rax, [rel stderr wrt ..gotpc]
    cmp rcx, [rax]
    je .sink
.libc:                          ; files (visitor/version cache)
    jmp fwrite wrt ..plt
.sink:
    mov rax, rsi
    imul rax, rdx
    mov rsi, rax
    push rax
    call sink_append
    pop rax
    ret

section .data
    ffi_nl db 10, 0
section .text

; Linux SysV exports (libinnertube.so). Windows equivalents with the
; Win64 ABI live in src/win32_nocrt.inc.
global it_call, it_pick_audio, it_pick_video
it_call:
    jmp it_call_sysv

; int it_pick_audio(const char* json, uint64_t len, int mode, char* url_out, uint64_t cap)
it_pick_audio:
    PROLOGUE
    mov [resp_buf], rdi
    mov [resp_len], rsi
    movsxd rax, edx
    mov [mode], rax
    mov r12, rcx
    mov r13, r8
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
it_pick_video:
    PROLOGUE
    mov [resp_buf], rdi
    mov [resp_len], rsi
    mov [max_height], rdx
    mov r12, rcx
    mov r13, r8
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
; __LINUX_ONLY_END__

; ffi_reset: clear per-call globals back to CLI defaults.
ffi_reset:
    mov qword [mode], MODE_AUDIO
    mov qword [max_height], 720
    mov qword [id_ptr], 0
    lea rax, [empty_str]
    mov [visitor_ptr], rax
    mov qword [file_ptr], 0
    mov qword [url_only], 0
    mov qword [batch_mode], 0
    mov qword [no_cache], 0
    lea rax, [s_visionos]
    mov [cli_name], rax
    lea rax, [s_101]
    mov [cli_id], rax
    lea rax, [s_102]
    mov [cli_version], rax
    lea rax, [ua_visionos]
    mov [cli_ua], rax
    lea rax, [s_reality]
    mov [cli_model], rax
    lea rax, [s_visionos_os]
    mov [cli_os], rax
    lea rax, [s_visionos_ver]
    mov [cli_osver], rax
    mov qword [ytm_mode], 0
    mov qword [ytm_auth], 0
    mov qword [ytm_raw], 0
    lea rax, [empty_str]
    mov [ytm_arg1], rax
    mov [ytm_arg2], rax
    mov [ytm_arg3], rax
    mov qword [ytm_filter_params], 0
    mov qword [ytm_params_arg], 0
    mov qword [ytm_cookie_file], 0
    ret

; it_call_sysv(rdi=mode, rsi=arg1, rdx=arg2, rcx=cookie_file, r8=out, r9=cap)
; -> rax bytes written or negative exit code.
it_call_sysv:
    PROLOGUE
    mov r12, rdi                ; mode
    mov r13, rsi                ; arg1
    mov r14, rdx                ; arg2
    mov r15, rcx                ; cookie
    test r12, r12
    jz .bad_args
    test r8, r8
    jz .bad_args
    cmp r9, 2
    jb .bad_args
    mov [sink_buf], r8
    mov [sink_cap], r9
    mov qword [sink_len], 0
    mov byte [r8], 0
    mov qword [sink_active], 1
    call ffi_reset
    test r13, r13
    jz .arg1_empty
    cmp byte [r13], 0
    jne .arg1_ok
.arg1_empty:
    lea r13, [empty_str]
.arg1_ok:
    test r14, r14
    jz .arg2_empty
    cmp byte [r14], 0
    jne .arg2_ok
.arg2_empty:
    lea r14, [empty_str]
.arg2_ok:
    test r15, r15
    jz .cookie_done
    cmp byte [r15], 0
    je .cookie_done
    mov [ytm_cookie_file], r15
.cookie_done:
    ; player-family modes first
    mov rdi, r12
    lea rsi, [ffi_m_player]
    call strcmp wrt ..plt
    test eax, eax
    jz .p_audio
    mov rdi, r12
    lea rsi, [ffi_m_paac]
    call strcmp wrt ..plt
    test eax, eax
    jz .p_aac
    mov rdi, r12
    lea rsi, [ffi_m_popus]
    call strcmp wrt ..plt
    test eax, eax
    jz .p_opus
    mov rdi, r12
    lea rsi, [ffi_m_pios]
    call strcmp wrt ..plt
    test eax, eax
    jz .p_ios
    mov rdi, r12
    lea rsi, [ffi_m_purl]
    call strcmp wrt ..plt
    test eax, eax
    jz .p_url
    mov rdi, r12
    lea rsi, [ffi_m_video]
    call strcmp wrt ..plt
    test eax, eax
    jz .p_video
    mov rdi, r12
    lea rsi, [ffi_m_hls]
    call strcmp wrt ..plt
    test eax, eax
    jz .p_hls
    mov rdi, r12
    lea rsi, [ffi_m_album]
    call strcmp wrt ..plt
    test eax, eax
    jz .p_album
    jmp .ytm_mode

.p_aac:
    mov qword [mode], MODE_AAC
    jmp .player
.p_opus:
    mov qword [mode], MODE_OPUS
    jmp .player
.p_ios:
    mov qword [mode], MODE_IOS
    lea rax, [s_ios]
    mov [cli_name], rax
    lea rax, [s_92]
    mov [cli_id], rax
    lea rax, [s_ios_ver]
    mov [cli_version], rax
    lea rax, [ua_ios]
    mov [cli_ua], rax
    lea rax, [s_iphone]
    mov [cli_model], rax
    lea rax, [s_iphone_os]
    mov [cli_os], rax
    lea rax, [s_ios_osver]
    mov [cli_osver], rax
    jmp .player
.p_url:
    mov qword [url_only], 1
    jmp .player
.p_video:
    mov qword [mode], MODE_VIDEO
    cmp byte [r14], '0'
    jb .player
    cmp byte [r14], '9'
    ja .player
    mov rdi, r14
    lea rsi, [r14 + 32]
    call parse_u64_at
    test rax, rax
    jz .player
    mov [max_height], rax
    jmp .player
.p_hls:
    mov qword [mode], MODE_HLS
    jmp .player
.p_album:
    mov qword [mode], MODE_ALBUM
    jmp .player
.p_audio:
.player:
    mov [id_ptr], r13
    call ffi_player
    jmp .finish

.ytm_mode:
    ; build "--" + mode and reuse the CLI option table
    mov rdi, r12
    call strlen wrt ..plt
    cmp rax, 60                 ; "--" + mode must fit ffi_opt_buf[64]
    ja .unknown
    lea rdi, [ffi_opt_buf]
    lea rsi, [ffi_dashes]
    call strcpy wrt ..plt
    lea rdi, [ffi_opt_buf]
    mov rsi, r12
    call strcat wrt ..plt
    lea rdi, [ffi_opt_buf]
    call ytm_match_opt
    test rax, rax
    jz .unknown
    cmp rax, 100
    jb .unknown                 ; specials (raw/filter/params/cookie) not modes
    mov [ytm_mode], rax
    mov [ytm_auth], rcx
    mov [ytm_arg1], r13
    mov [ytm_arg2], r14
    ; arg2 roles per mode
    mov rdi, r12
    lea rsi, [ffi_m_search]
    call strcmp wrt ..plt
    test eax, eax
    jz .search_filter
    mov rdi, r12
    lea rsi, [ffi_m_createpl]
    call strcmp wrt ..plt
    test eax, eax
    jz .createpl_arg
    ; browse-params modes: home/browse/artist/album-page/playlist
    lea rbx, [ffi_params_modes]
.params_loop:
    mov rax, [rbx]
    test rax, rax
    jz .run_ytm
    mov rdi, r12
    mov rsi, rax
    call strcmp wrt ..plt
    test eax, eax
    jz .params_arg
    add rbx, 8
    jmp .params_loop
.params_arg:
    cmp byte [r14], 0
    je .run_ytm
    mov [ytm_params_arg], r14
    jmp .run_ytm
.search_filter:
    cmp byte [r14], 0
    je .run_ytm
    mov edi, YM_FILTER
    mov rsi, r14
    call ytm_apply_special
    test eax, eax
    jnz .finish
    jmp .run_ytm
.createpl_arg:
    cmp byte [r14], 0
    je .run_ytm
    mov [id_ptr], r14
.run_ytm:
    call ytm_run
    jmp .finish

.unknown:
    lea rdi, [ffi_msg_mode]
    mov esi, 21
    call sink_append
    mov eax, 2
    jmp .finish
.bad_args:
    mov rax, -2
    EPILOGUE
.finish:
    mov qword [sink_active], 0
    test eax, eax
    jnz .neg
    mov rax, [sink_len]
    EPILOGUE
.neg:
    neg rax
    EPILOGUE

section .data
    ffi_params_modes:
        dq ffi_m_home, ffi_m_browse, ffi_m_artist, ffi_m_albumpg, ffi_m_playlist, 0
section .text

; ffi_player -> eax exit code. Same flow as main's .run_one (no --file,
; no batch): visitor cache/fetch, request, one retry on refusal, print.
ffi_player:
    PROLOGUE
    mov rdi, [id_ptr]
    call valid_id
    test eax, eax
    jz .bad_id
    cmp qword [mode], MODE_ALBUM
    je .album_net
    call load_visitor_cache
    test eax, eax
    jz .player_net
    call fetch_visitor
.player_net:
    call player_request
    mov edi, eax
    call report_http
    test eax, eax
    jnz .ret
    call check_playability
    test eax, eax
    jz .playable
    ; retry once with visitorData from the refused response or fresh fetch
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [k_visitor_resp]
    lea rcx, [str_buf]
    mov r8, 1024
    call extract_string_field
    cmp rax, 0
    jle .refetch
    lea rdi, [str_buf]
    mov rsi, [visitor_ptr]
    call strcmp wrt ..plt
    test eax, eax
    jz .refetch
    lea rdi, [visitor_buf]
    lea rsi, [str_buf]
    call strcpy wrt ..plt
    lea rax, [visitor_buf]
    mov [visitor_ptr], rax
    call save_visitor_cache
    jmp .retry
.refetch:
    call fetch_visitor
    test eax, eax
    jnz .refused
.retry:
    call player_request
    mov edi, eax
    call report_http
    test eax, eax
    jnz .ret
    call check_playability
    test eax, eax
    jz .playable
.refused:
    call print_refused
    mov eax, 3
    EPILOGUE
.playable:
    call scan_objects
    mov rax, [mode]
    cmp rax, MODE_VIDEO
    je .do_video
    cmp rax, MODE_HLS
    je .do_hls
    call pick_audio
    cmp rax, 0
    jl .no_audio
    mov rdi, rax
    call print_audio
    xor eax, eax
    EPILOGUE
.do_video:
    call pick_video
    cmp rax, 0
    jl .no_video
    mov rdi, rax
    call print_video
    xor eax, eax
    EPILOGUE
.do_hls:
    call do_hls
    EPILOGUE
.album_net:
    call album_request
    mov edi, eax
    call report_http
    test eax, eax
    jnz .ret
    mov rdi, [resp_buf]
    mov rsi, [resp_len]
    call sink_append
    lea rdi, [empty_str]
    call it_puts
    xor eax, eax
    EPILOGUE
.no_audio:
    lea rdi, [msg_no_audio]
    call strlen wrt ..plt
    mov rsi, rax
    lea rdi, [msg_no_audio]
    call sink_append
    mov eax, 3
    EPILOGUE
.no_video:
    lea rdi, [msg_no_video]
    call strlen wrt ..plt
    mov rsi, rax
    lea rdi, [msg_no_video]
    call sink_append
    mov eax, 3
    EPILOGUE
.bad_id:
    lea rdi, [msg_bad_id]
    call strlen wrt ..plt
    mov rsi, rax
    lea rdi, [msg_bad_id]
    call sink_append
    mov eax, 2
    EPILOGUE
.ret:
    EPILOGUE

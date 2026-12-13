; scan_objects: collect top-level objects of "adaptiveFormats":[...]
scan_objects:
    PROLOGUE
    mov qword [obj_count], 0
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [k_formats]
    call find_sub
    test rax, rax
    jz .done
    mov r12, rax
    add r12, 18             ; past '"adaptiveFormats":'
.find_bracket:
    cmp byte [r12], '['
    je .bracket_found
    cmp byte [r12], 0
    je .done
    inc r12
    jmp .find_bracket
.bracket_found:
    inc r12
    mov r13, [resp_buf]
    add r13, [resp_len]
    mov r14, 1              ; depth (1 = inside array)
    mov qword [rbp-48], 0   ; current obj start
    ; Broadcast '"' (0x22) -> xmm0, '\' (0x5C) -> xmm1 for fast string skip
    mov eax, 0x22222222
    movd xmm0, eax
    pshufd xmm0, xmm0, 0
    mov eax, 0x5C5C5C5C
    movd xmm1, eax
    pshufd xmm1, xmm1, 0
.loop:
    cmp r12, r13
    jae .done
    mov al, [r12]
    cmp al, '"'
    je .enter_str
    cmp al, '{'
    je .open
    cmp al, '}'
    je .close
    cmp al, ']'
    je .maybe_end
    inc r12
    jmp .loop
.enter_str:
    inc r12
.str_vec:
    lea rax, [r12 + 16]
    cmp rax, r13
    ja .str_tail
    movdqu xmm2, [r12]
    movdqa xmm3, xmm2
    pcmpeqb xmm2, xmm0
    pcmpeqb xmm3, xmm1
    por xmm2, xmm3
    pmovmskb eax, xmm2
    test eax, eax
    jnz .str_hit
    add r12, 16
    jmp .str_vec
.str_hit:
    bsf ecx, eax
    add r12, rcx
    cmp byte [r12], '"'
    je .exit_str
    add r12, 2              ; skip '\' + escaped char
    cmp r12, r13
    jae .done
    jmp .str_vec
.str_tail:
    cmp r12, r13
    jae .done
    mov al, [r12]
    cmp al, '"'
    je .exit_str
    cmp al, '\'
    jne .str_tail_next
    add r12, 2
    jmp .str_tail
.str_tail_next:
    inc r12
    jmp .str_tail
.exit_str:
    inc r12
    jmp .loop
.open:
    cmp r14, 1
    jne .open_deep
    mov [rbp-48], r12
.open_deep:
    inc r14
    inc r12
    jmp .loop
.close:
    dec r14
    cmp r14, 1
    jne .close_next
    cmp qword [rbp-48], 0
    je .close_next
    mov rax, [obj_count]
    cmp rax, 512
    jae .close_next
    lea rcx, [obj_starts]
    mov rdx, [rbp-48]
    mov [rcx + rax*8], rdx
    lea rcx, [obj_ends]
    lea rdx, [r12 + 1]
    mov [rcx + rax*8], rdx
    inc qword [obj_count]
    mov qword [rbp-48], 0
.close_next:
    inc r12
    jmp .loop
.maybe_end:
    cmp r14, 1
    je .done
    inc r12
    jmp .loop
.done:
    EPILOGUE

; obj_range(rdi=index) -> rdi=start, rsi=end
obj_range:
    lea rax, [obj_starts]
    mov rdx, [rax + rdi*8]
    lea rax, [obj_ends]
    mov rsi, [rax + rdi*8]
    mov rdi, rdx
    ret

; is_original(rdi=obj index) -> eax 1/0
;   Zero-copy base64url decode of xtags via b64_lut; looks for acont=original.
is_original:
    PROLOGUE
    call obj_range
    mov r13, rsi            ; obj end
    lea rdx, [k_xtags]
    call find_sub
    test rax, rax
    jz .no
    lea r12, [rax + 8]      ; past '"xtags":'
.skip_ws:
    cmp r12, r13
    jae .no
    mov al, [r12]
    cmp al, ' '
    je .skip1
    cmp al, '"'
    je .skip1
    jmp .dec_start
.skip1:
    inc r12
    jmp .skip_ws
.dec_start:
    lea r8, [b64_lut]
    lea r9, [dec_buf]
    xor r14, r14            ; out len
    xor r15, r15            ; bit accumulator
    xor ebx, ebx            ; bits held
.decode:
    cmp r12, r13
    jae .decoded
    movzx eax, byte [r12]
    cmp al, '"'
    je .decoded
    cmp al, '='
    je .decoded
    mov al, [r8 + rax]
    cmp al, 0xFF
    je .next_char
    shl r15, 6
    or r15, rax
    add ebx, 6
    cmp ebx, 8
    jb .next_char
    sub ebx, 8
    mov rax, r15
    mov rcx, rbx
    shr rax, cl
    cmp r14, 760
    jae .next_char
    mov [r9 + r14], al
    inc r14
.next_char:
    inc r12
    jmp .decode
.decoded:
    cmp r14, xtag_pair_len
    jb .no
    xor rcx, rcx
.search:
    mov rax, r14
    sub rax, xtag_pair_len
    cmp rcx, rax
    ja .no
    xor rdx, rdx
.cmp:
    cmp rdx, xtag_pair_len
    jae .yes
    lea rax, [r9 + rcx]
    mov al, [rax + rdx]
    lea rsi, [xtag_pair]
    cmp al, [rsi + rdx]
    jne .next_pos
    inc rdx
    jmp .cmp
.next_pos:
    inc rcx
    jmp .search
.yes:
    mov eax, 1
    EPILOGUE
.no:
    xor eax, eax
    EPILOGUE

; obj_has_url_and_size(rdi=index) -> eax 1/0
obj_has_url_and_size:
    PROLOGUE
    mov r12, rdi
    call obj_range
    lea rdx, [k_url]
    call find_sub
    test rax, rax
    jz .no
    mov rdi, r12
    call obj_range
    lea rdx, [k_contentlen]
    call extract_u64_field
    cmp qword [field_found], 0
    je .no
    mov eax, 1
    EPILOGUE
.no:
    xor eax, eax
    EPILOGUE

; pick_audio -> rax obj index or -1; sel_itag set.
;   Single-pass O(N): collects (original, default, first) per itag slot.
pick_audio:
    PROLOGUE
    mov rax, [mode]
    cmp rax, MODE_AAC
    je .aac
    cmp rax, MODE_IOS
    je .aac
    lea r12, [prefs_opus]
    jmp .init_cands
.aac:
    lea r12, [prefs_aac]
.init_cands:
    lea r14, [audio_cands]
    xor ecx, ecx
.clr:
    mov qword [r14 + rcx*8], -1
    inc rcx
    cmp rcx, 9
    jb .clr
    xor r15, r15
.obj_loop:
    cmp r15, [obj_count]
    jae .resolve
    mov rdi, r15
    call obj_range
    lea rdx, [k_itag]
    call extract_u64_field
    cmp qword [field_found], 0
    je .next_obj
    xor r13, r13
.match_pref:
    mov rcx, [r12 + r13*8]
    test rcx, rcx
    jz .next_obj
    cmp rax, rcx
    je .pref_ok
    ; If current slot already has any valid candidate, lower-priority itags can never win
    lea rbx, [r13 + r13*2]
    cmp qword [r14 + rbx*8 + 16], -1
    jne .next_obj
    inc r13
    jmp .match_pref
.pref_ok:
    mov rdi, r15
    call obj_has_url_and_size
    test eax, eax
    jz .next_obj
    lea rbx, [r13 + r13*2]
    cmp qword [r14 + rbx*8 + 16], -1
    jne .chk_orig
    mov [r14 + rbx*8 + 16], r15
.chk_orig:
    cmp qword [r14 + rbx*8], -1
    jne .chk_def
    mov rdi, r15
    call is_original
    test eax, eax
    jz .chk_def
    mov [r14 + rbx*8], r15
    test r13, r13
    jz .win_slot0
.chk_def:
    cmp qword [r14 + rbx*8 + 8], -1
    jne .next_obj
    mov rdi, r15
    call obj_range
    mov [rbp-48], rsi
    lea rdx, [k_default]
    call find_sub
    test rax, rax
    jz .next_obj
    lea rdi, [rax + 17]     ; past '"audioIsDefault":'
.skip_sp:
    cmp byte [rdi], ' '
    jne .chk_true
    inc rdi
    jmp .skip_sp
.chk_true:
    mov rsi, [rbp-48]
    lea rdx, [s_true]
    call starts_with
    test eax, eax
    jz .next_obj
    mov [r14 + rbx*8 + 8], r15
.next_obj:
    inc r15
    jmp .obj_loop
.win_slot0:
    mov rax, [r12]
    mov [sel_itag], rax
    mov rax, r15
    EPILOGUE
.resolve:
    xor r13, r13
.res_slot:
    mov rcx, [r12 + r13*8]
    test rcx, rcx
    jz .none
    lea rbx, [r13 + r13*2]
    xor rdx, rdx
.res_pass:
    lea rax, [rbx + rdx]
    mov rax, [r14 + rax*8]
    cmp rax, -1
    jne .found
    inc rdx
    cmp rdx, 3
    jb .res_pass
    inc r13
    jmp .res_slot
.found:
    mov [sel_itag], rcx
    EPILOGUE
.none:
    mov rax, -1
    EPILOGUE

; print_audio(rdi=obj index)
print_audio:
    PROLOGUE
    mov r12, rdi
    call obj_range
    lea rdx, [k_url]
    lea rcx, [url_buf]
    mov r8, 8192
    call extract_string_field
    cmp qword [url_only], 0
    je .full
    lea rdi, [url_buf]
    call puts wrt ..plt
    EPILOGUE
.full:
    mov rdi, r12
    call obj_range
    lea rdx, [k_contentlen]
    call extract_u64_field
    mov r13, rax
    mov rdi, r12
    call obj_range
    lea rdx, [k_duration]
    call extract_u64_field
    mov r14, rax
    xor r15, r15
    cmp qword [sel_itag], 251
    jne .print
    mov r15, 1
.print:
    lea rdi, [fmt_audio]
    mov rsi, [sel_itag]
    mov rdx, r13
    mov rcx, r14
    mov r8, r15
    xor eax, eax
    call printf wrt ..plt
    mov rdi, r12
    call obj_range
    lea rdx, [k_loudness]
    lea rcx, [str_buf]
    mov r8, 512
    call extract_token_field
    cmp rax, 0
    jl .url
    lea rdi, [fmt_loud]
    lea rsi, [str_buf]
    xor eax, eax
    call printf wrt ..plt
.url:
    lea rdi, [fmt_url]
    lea rsi, [url_buf]
    xor eax, eax
    call printf wrt ..plt
    EPILOGUE

; extract_range_value(rdi=obj index, rsi=range key, rdx=value key) -> rax
extract_range_value:
    PROLOGUE
    mov r12, rsi
    mov r13, rdx
    call obj_range
    mov r14, rsi
    mov rdx, r12
    call find_sub
    test rax, rax
    jz .not_found
    mov rdi, rax
    mov rsi, r14
    mov rdx, r13
    call extract_u64_field
    EPILOGUE
.not_found:
    mov qword [field_found], 0
    xor eax, eax
    EPILOGUE

; pick_video -> rax obj index or -1
;   H.264 MP4 only, height <= max_height, tallest wins, lower fps breaks ties.
pick_video:
    PROLOGUE
    mov qword [rbp-48], -1  ; best index
    mov qword [rbp-56], 0   ; best height
    mov qword [rbp-64], -1  ; best fps
    xor r12, r12
.loop:
    cmp r12, [obj_count]
    jae .done
    ; Check height first to skip non-matching resolutions before string copy
    mov rdi, r12
    call obj_range
    lea rdx, [k_height]
    call extract_u64_field
    cmp qword [field_found], 0
    je .next
    mov r13, rax
    cmp rax, [max_height]
    ja .next
    cmp r13, [rbp-56]
    jb .next
    mov rdi, r12
    call obj_range
    lea rdx, [k_mime]
    lea rcx, [mime_buf]
    mov r8, 512
    call extract_string_field
    cmp rax, 0
    jl .next
    mov r15, rax            ; mime len
    lea rdi, [mime_buf]
    lea rsi, [mime_buf + 512]
    lea rdx, [s_video_mp4]
    call starts_with
    test eax, eax
    jz .next
    lea rdi, [mime_buf]
    lea rsi, [mime_buf]
    add rsi, r15
    lea rdx, [s_avc1]
    call find_sub
    test rax, rax
    jz .next
    mov rdi, r12
    call obj_range
    lea rdx, [k_fps]
    call extract_u64_field
    mov r14, rax
    cmp r13, [rbp-56]
    ja .take
    cmp r14, [rbp-64]
    jae .next
.take:
    mov [rbp-48], r12
    mov [rbp-56], r13
    mov [rbp-64], r14
.next:
    inc r12
    jmp .loop
.done:
    mov rax, [rbp-48]
    EPILOGUE

; print_video(rdi=obj index)
print_video:
    PROLOGUE
    mov r12, rdi
    call obj_range
    lea rdx, [k_url]
    lea rcx, [url_buf]
    mov r8, 8192
    call extract_string_field
    cmp qword [url_only], 0
    je .full
    lea rdi, [url_buf]
    call puts wrt ..plt
    EPILOGUE
.full:
    mov rdi, r12
    call obj_range
    lea rdx, [k_width]
    call extract_u64_field
    mov r13, rax
    mov rdi, r12
    call obj_range
    lea rdx, [k_height]
    call extract_u64_field
    mov r14, rax
    mov rdi, r12
    lea rsi, [k_initrange]
    lea rdx, [k_end]
    call extract_range_value
    mov r15, rax
    mov rdi, r12
    lea rsi, [k_indexrange]
    lea rdx, [k_start]
    call extract_range_value
    mov [rbp-48], rax
    mov rdi, r12
    lea rsi, [k_indexrange]
    lea rdx, [k_end]
    call extract_range_value
    mov rcx, rax
    lea rdi, [fmt_video]
    mov rsi, r13
    mov rdx, r14
    mov rcx, r15
    mov r8, [rbp-48]
    mov r9, rax
    xor eax, eax
    call printf wrt ..plt
    lea rdi, [fmt_url]
    lea rsi, [url_buf]
    xor eax, eax
    call printf wrt ..plt
    EPILOGUE

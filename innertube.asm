; innertube.asm - YouTube Music InnerTube client, hand-written x86-64 assembly
; (GPL-3.0). Linux, NASM syntax, System V AMD64 ABI.
;
; Build: nasm -f elf64 innertube.asm -o innertube.o
;        gcc innertube.o -o innertube-asm -l:libcurl.so.4

default rel
bits 64

extern printf, fprintf, fwrite, puts, strlen, strcmp, strcpy, strcat, memcpy
extern vsnprintf, vprintf, vfprintf
extern malloc, realloc, free, fopen, fclose, fseek, ftell, rewind, fread, fgets
extern time
extern stdout, stderr, stdin
extern curl_easy_init, curl_easy_setopt, curl_easy_perform, curl_easy_cleanup
extern curl_slist_append, curl_slist_free_all, curl_easy_getinfo
extern curl_easy_strerror

%define BODY_CAP    16384
%define HDR_CAP     8192
%define E_TOO_LONG  -2

%define MODE_AUDIO 0
%define MODE_AAC   1
%define MODE_OPUS  2
%define MODE_IOS   3
%define MODE_VIDEO 4
%define MODE_HLS   5
%define MODE_ALBUM 6

%define CURLOPT_URL            10002
%define CURLOPT_WRITEDATA      10001
%define CURLOPT_WRITEFUNCTION  20011
%define CURLOPT_HTTPHEADER     10023
%define CURLOPT_POSTFIELDS     10015
%define CURLOPT_POSTFIELDSIZE  60
%define CURLOPT_TIMEOUT        13
%define CURLOPT_FOLLOWLOCATION 52
%define CURLOPT_ACCEPT_ENCODING 10102
%define CURLOPT_POST           47
%define CURLOPT_HTTPGET        80
%define CURLINFO_RESPONSE_CODE 2097154

; Standard prologue: keeps rsp 16-byte aligned at call sites.
%macro PROLOGUE 0
    push rbp
    mov  rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 72
%endmacro
%macro EPILOGUE 0
    add  rsp, 72
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    pop  rbp
    ret
%endmacro

section .data
    ua_visionos db "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15", 0
    ua_ios      db "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)", 0
    ua_androidvr db "com.google.android.apps.youtube.vr.pico/1.73.21 (Linux; U; Android 10; A8110 Build/QKQ1) gzip", 0

    cli_name    dq s_visionos
    cli_id      dq s_101
    cli_version dq s_102
    cli_ua      dq ua_visionos
    cli_model   dq s_reality
    cli_os      dq s_visionos_os
    cli_osver   dq s_visionos_ver

    s_visionos    db "VISIONOS", 0
    s_101         db "101", 0
    s_102         db "1.02", 0
    s_reality     db "RealityDevice17,1", 0
    s_visionos_os db "visionOS", 0
    s_visionos_ver db "26.5.23O471", 0

    s_ios         db "IOS_PRODUCER", 0
    s_92          db "92", 0
    s_ios_ver     db "0.147.945", 0
    s_iphone      db "iPhone16,2", 0
    s_iphone_os   db "iPhone", 0
    s_ios_osver   db "18.3.2.22D82", 0

    url_player db "https://www.youtube.com/youtubei/v1/player?prettyPrint=false", 0
    url_music  db "https://music.youtube.com/", 0
    ua_chrome  db "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36", 0
    h_cookie   db "Cookie: ", 0
    s_consent  db "SOCS=CAISAiAD", 0
    k_visitor_page db '"VISITOR_DATA":', 0
    k_visitor_resp db '"visitorData":', 0
    url_next   db "https://youtubei.googleapis.com/youtubei/v1/next?prettyPrint=false", 0
    empty_str  db 0
    hex_digits db "0123456789abcdef", 0
    mode_rb    db "rb", 0
    mode_wb    db "wb", 0
    cache_file db ".innertube-visitor", 0
    version_file db ".innertube-version", 0

    body_p1 db '{"context":{"client":{"clientName":"', 0
    body_p2 db '","clientVersion":"', 0
    body_p3 db '","deviceMake":"Apple","deviceModel":"', 0
    body_p4 db '","userAgent":"', 0
    body_p5 db '","osName":"', 0
    body_p6 db '","osVersion":"', 0
    body_p7 db '","hl":"en","gl":"US","visitorData":"', 0
    body_p8 db '"}},"videoId":"', 0
    body_p9 db '","contentCheckOk":true,"racyCheckOk":true}', 0

    album_p1 db '{"context":{"client":{"clientName":"ANDROID_VR","clientVersion":"1.73.21","deviceMake":"Pico","deviceModel":"A8110","osName":"Android","osVersion":"10","androidSdkVersion":29,"hl":"en","gl":"US"}},"playlistId":"', 0
    album_p2 db '","contentCheckOk":true,"racyCheckOk":true}', 0

    h_ua       db "User-Agent: ", 0
    h_name     db "X-YouTube-Client-Name: ", 0
    h_version  db "X-YouTube-Client-Version: ", 0
    h_visitor  db "X-Goog-Visitor-Id: ", 0
    h_origin   db "Origin: https://www.youtube.com", 0
    h_ct       db "Content-Type: application/json", 0
    s_28       db "28", 0
    s_androidvr_ver db "1.73.21", 0

    k_playability db '"playabilityStatus":', 0
    k_status      db '"status":', 0
    k_reason      db '"reason":', 0
    k_formats     db '"adaptiveFormats":', 0
    k_itag        db '"itag":', 0
    k_url         db '"url":', 0
    k_mime        db '"mimeType":', 0
    k_contentlen  db '"contentLength":', 0
    k_duration    db '"approxDurationMs":', 0
    k_loudness    db '"loudnessDb":', 0
    k_xtags       db '"xtags":', 0
    k_default     db '"audioIsDefault":', 0
    k_width       db '"width":', 0
    k_height      db '"height":', 0
    k_fps         db '"fps":', 0
    k_initrange   db '"initRange":', 0
    k_indexrange  db '"indexRange":', 0
    k_start       db '"start":', 0
    k_end         db '"end":', 0
    k_hlsmanifest db '"hlsManifestUrl":', 0
    k_audiotrack  db '"audioTrack":', 0
    k_id          db '"id":', 0

    s_ok          db "OK", 0
    s_true        db "true", 0
    s_quote       db '"', 0
    s_video_mp4   db "video/mp4", 0
    s_avc1        db "avc1", 0

    hls_media     db "#EXT-X-MEDIA:", 0
    hls_typeaudio db "TYPE=AUDIO", 0
    hls_group234  db 'GROUP-ID="234"', 0
    hls_uri       db 'URI="', 0
    hls_track_pre db 'YT-EXT-AUDIO-CONTENT-ID="', 0
    hls_extinf    db "#EXTINF:", 0

    ; xtags original marker: 0x05 "acont" 0x12 0x08 "original"
    xtag_pair db 0x05, "acont", 0x12, 0x08, "original"
    xtag_pair_len equ 15

    ; 256-byte base64/base64url lookup table (0xFF = invalid)
    b64_lut:
        times 43 db 0xFF
        db 62, 0xFF, 62, 0xFF, 63              ; '+' (43), '-' (45), '/' (47)
        db 52, 53, 54, 55, 56, 57, 58, 59, 60, 61 ; '0'-'9' (48-57)
        times 7 db 0xFF
        db 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25 ; 'A'-'Z'
        times 4 db 0xFF
        db 63, 0xFF                            ; '_' (95)
        db 26,27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,48,49,50,51 ; 'a'-'z'
        times 133 db 0xFF

    prefs_opus dq 251, 140, 139, 0
    prefs_aac  dq 140, 139, 0

    opt_aac     db "--aac", 0
    opt_opus    db "--opus", 0
    opt_ios     db "--ios", 0
    opt_hls     db "--hls", 0
    opt_video   db "--video", 0
    opt_album   db "--album", 0
    opt_visitor db "--visitor", 0
    opt_urlonly db "--url-only", 0
    opt_file    db "--file", 0
    opt_batch   db "--batch", 0
    opt_nocache db "--no-cache", 0
    opt_help    db "--help", 0
    opt_h       db "-h", 0

    fmt_audio  db "itag=%llu", 10, "size=%llu", 10, "duration_ms=%llu", 10, "opus=%llu", 10, 0
    fmt_loud   db "loudness_db=%s", 10, 0
    fmt_url    db "url=%s", 10, 0
    fmt_video  db "width=%llu", 10, "height=%llu", 10, "init_end=%llu", 10, "index_start=%llu", 10, "index_end=%llu", 10, 0
    fmt_seg    db "%llu", 9, "%s", 10, 0
    fmt_hls_total db "# segments=%llu total_ms=%llu", 10, 0
    fmt_str_nl db "%s", 10, 0
    fmt_refused db "%s: %s", 10, 0
    fmt_http_err db "HTTP %ld from InnerTube", 10, 0
    fmt_curl_err db "curl error: %s", 10, 0
    msg_no_audio db "no audio stream in player response", 10, 0
    msg_no_video db "no H.264 video in player response", 10, 0
    msg_no_hls   db "no HLS manifest in player response", 10, 0
    msg_no_hls_audio db "no AAC audio (234) in the HLS manifest", 10, 0
    msg_too_long db "input too long", 10, 0
    opt_endopts  db "--", 0
    msg_bad_id   db "invalid id (allowed: A-Za-z0-9_-)", 10, 0
    msg_no_file  db "cannot read file", 10, 0
    usage_text db "usage: innertube-asm <videoId> [--aac|--opus|--ios|--hls|--video <height>] [--visitor <data>] [--url-only] [--no-cache]", 10
               db "       innertube-asm --batch [--aac|--opus|--ios|--hls|--video <height>] [--visitor <data>] [--url-only] [--no-cache]", 10
               db "       innertube-asm --album <playlistId>", 10
               db "       innertube-asm <videoId> --file <player-response.json>", 10
               db "       innertube-asm --search <query> [--filter songs|videos|albums|artists|playlists|community|podcasts|episodes] [--raw]", 10
               db "       innertube-asm --suggest <input> | --home [--params <p>] | --moods | --mood <params> | --charts | --new", 10
               db "       innertube-asm --browse <browseId> [params] | --artist <id> | --album-page <id> | --playlist <id>", 10
               db "       innertube-asm --radio <videoId> | --related <videoId> | --lyrics <videoId> | --credits <videoId>", 10
               db "       innertube-asm --continuation <endpoint> <token>", 10
               db "       innertube-asm --cookie-file <file> --library playlists|albums|artists|podcasts|songs", 10
               db "       innertube-asm --cookie-file <file> --history|--uploads|--account", 10
               db "       innertube-asm --cookie-file <file> --like|--dislike|--unlike <videoId>", 10
               db "       innertube-asm --cookie-file <file> --subscribe|--unsubscribe <channelId>", 10
               db "       innertube-asm --cookie-file <file> --create-playlist <title> [videoId] | --delete-playlist <id>", 10
               db "       innertube-asm --cookie-file <file> --add-to <playlistId> <videoId> | --edit-playlist <id> <title>", 10, 0

section .bss
    mode        resq 1
    max_height  resq 1
    id_ptr      resq 1
    visitor_ptr resq 1
    file_ptr    resq 1
    url_only    resq 1
    batch_mode  resq 1
    no_cache    resq 1

    resp_buf    resq 1
    resp_len    resq 1
    resp_cap    resq 1
    http_status resq 1
    field_found resq 1

    body_buf    resb BODY_CAP
    body_len    resq 1
    too_long    resq 1
    end_opts    resq 1
    batch_rc    resq 1

    hdr_bufs    resb 16 * 8192
    hdr_ptrs    resq 17

    obj_starts  resq 512
    obj_ends    resq 512
    obj_count   resq 1
    sel_itag    resq 1
    audio_cands resq 9
    batch_buf   resb 256

    url_buf     resb 8192
    str_buf     resb 8192
    mime_buf    resb 512
    dec_buf     resb 768
    track_buf   resb 256
    needle_buf  resb 512
    manifest_buf resb 8192
    media_buf   resb 8192
    seg_buf     resb 8192
    visitor_buf resb 1024
    status_buf  resb 128
    reason_buf  resb 1024
    master_ptr  resq 1
    master_len  resq 1

section .text
global main

%include "src/str.inc"
%include "src/http_curl.inc"
%include "src/formats.inc"
%include "src/hls.inc"
%include "src/api.inc"
%include "src/sha1.inc"
%include "src/ytm.inc"
%include "src/ffi.inc"

main:
    PROLOGUE
    mov r12, rdi            ; argc
    mov r13, rsi            ; argv
    mov qword [mode], MODE_AUDIO
    mov qword [max_height], 720
    lea rax, [empty_str]
    mov [visitor_ptr], rax
    mov qword [id_ptr], 0
    mov qword [file_ptr], 0
    mov qword [url_only], 0
    mov qword [batch_mode], 0
    mov qword [no_cache], 0
    mov qword [end_opts], 0
    mov qword [batch_rc], 0

    mov r14, 1
.arg_loop:
    cmp r14, r12
    jae .args_done
    mov r15, [r13 + r14*8]
    cmp qword [end_opts], 0
    jne .positional

    mov rdi, r15
    lea rsi, [opt_endopts]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_endopts
    mov rdi, r15
    lea rsi, [opt_help]
    call strcmp wrt ..plt
    test eax, eax
    jz .usage0
    mov rdi, r15
    lea rsi, [opt_h]
    call strcmp wrt ..plt
    test eax, eax
    jz .usage0
    mov rdi, r15
    lea rsi, [opt_aac]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_aac
    mov rdi, r15
    lea rsi, [opt_opus]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_opus
    mov rdi, r15
    lea rsi, [opt_ios]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_ios
    mov rdi, r15
    lea rsi, [opt_hls]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_hls
    mov rdi, r15
    lea rsi, [opt_urlonly]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_urlonly
    mov rdi, r15
    lea rsi, [opt_album]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_album
    mov rdi, r15
    lea rsi, [opt_video]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_video
    mov rdi, r15
    lea rsi, [opt_visitor]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_visitor
    mov rdi, r15
    lea rsi, [opt_file]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_file
    mov rdi, r15
    lea rsi, [opt_batch]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_batch
    mov rdi, r15
    lea rsi, [opt_nocache]
    call strcmp wrt ..plt
    test eax, eax
    jz .set_nocache
    mov rdi, r15
    call ytm_match_opt
    test rax, rax
    jnz .ytm_opt
    cmp byte [r15], '-'
    je .usage2
.positional:
    mov [id_ptr], r15
    inc r14
    jmp .arg_loop
.set_endopts:
    mov qword [end_opts], 1
    inc r14
    jmp .arg_loop

.ytm_opt:
    ; rax=mode rdx=nargs rcx=auth; consume nargs into ytm_arg1/ytm_arg2
    mov [rbp-48], rax
    mov [rbp-56], rdx
    mov [rbp-64], rcx
    inc r14
    xor rbx, rbx
.ytm_consume:
    cmp rbx, [rbp-56]
    jae .ytm_consumed
    cmp r14, r12
    jae .usage2
    mov rax, [r13 + r14*8]
    cmp qword [rbp-48], 100
    jae .ytm_real_arg
    mov [ytm_arg3], rax
    jmp .ytm_arg_next
.ytm_real_arg:
    test rbx, rbx
    jnz .ytm_arg2_store
    mov [ytm_arg1], rax
    jmp .ytm_arg_next
.ytm_arg2_store:
    mov [ytm_arg2], rax
.ytm_arg_next:
    inc r14
    inc rbx
    jmp .ytm_consume
.ytm_consumed:
    cmp qword [rbp-48], 5
    je .ytm_set_mode
    cmp qword [rbp-48], 100
    jae .ytm_set_mode
    mov rdi, [rbp-48]
    mov rsi, [ytm_arg3]
    call ytm_apply_special
    test eax, eax
    jnz .exit
    jmp .arg_loop
.ytm_set_mode:
    mov rax, [rbp-48]
    mov [ytm_mode], rax
    mov rax, [rbp-64]
    mov [ytm_auth], rax
    jmp .arg_loop

.set_aac:
    mov qword [mode], MODE_AAC
    inc r14
    jmp .arg_loop
.set_opus:
    mov qword [mode], MODE_OPUS
    inc r14
    jmp .arg_loop
.set_ios:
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
    inc r14
    jmp .arg_loop
.set_hls:
    mov qword [mode], MODE_HLS
    inc r14
    jmp .arg_loop
.set_urlonly:
    mov qword [url_only], 1
    inc r14
    jmp .arg_loop
.set_album:
    mov qword [mode], MODE_ALBUM
    inc r14
    jmp .arg_loop
.set_video:
    mov qword [mode], MODE_VIDEO
    inc r14
    cmp r14, r12
    jae .arg_loop
    mov rax, [r13 + r14*8]
    xor ecx, ecx                ; a height is 1-5 digits and nothing else
.video_digits:
    mov dl, [rax + rcx]
    test dl, dl
    jz .video_digits_end
    cmp dl, '0'
    jb .arg_loop
    cmp dl, '9'
    ja .arg_loop
    inc ecx
    cmp ecx, 5
    ja .arg_loop
    jmp .video_digits
.video_digits_end:
    test ecx, ecx
    jz .arg_loop
    mov rdi, rax
    lea rsi, [rax + 32]
    call parse_u64_at
    test rax, rax
    jz .video_next
    mov [max_height], rax
.video_next:
    inc r14
    jmp .arg_loop
.set_visitor:
    inc r14
    cmp r14, r12
    jae .usage2
    mov rax, [r13 + r14*8]
    mov [visitor_ptr], rax
    inc r14
    jmp .arg_loop
.set_file:
    inc r14
    cmp r14, r12
    jae .usage2
    mov rax, [r13 + r14*8]
    mov [file_ptr], rax
    inc r14
    jmp .arg_loop
.set_nocache:
    mov qword [no_cache], 1
    inc r14
    jmp .arg_loop
.set_batch:
    mov qword [batch_mode], 1
    inc r14
    jmp .arg_loop

.args_done:
    cmp qword [ytm_mode], 0
    je .not_ytm
    call ytm_run
    jmp .exit
.not_ytm:
    cmp qword [batch_mode], 0
    jne .batch_start
    cmp qword [id_ptr], 0
    je .usage2
    mov rdi, [id_ptr]
    call valid_id
    test eax, eax
    jz .bad_id
    cmp qword [file_ptr], 0
    jne .run_one
    cmp qword [mode], MODE_ALBUM
    je .run_one
    mov rax, [visitor_ptr]
    cmp byte [rax], 0
    jne .run_one
    call load_visitor_cache
    test eax, eax
    jz .run_one
    call fetch_visitor
    jmp .run_one

.batch_start:
    cmp qword [file_ptr], 0
    jne .batch_loop
    cmp qword [mode], MODE_ALBUM
    je .batch_loop
    mov rax, [visitor_ptr]
    cmp byte [rax], 0
    jne .batch_loop
    call load_visitor_cache
    test eax, eax
    jz .batch_loop
    call fetch_visitor
.batch_loop:
    lea rdi, [batch_buf]
    mov esi, 256
    mov rdx, [rel stdin wrt ..gotpc]
    mov rdx, [rdx]
    call fgets wrt ..plt
    test rax, rax
    jz .batch_done
    ; Trim trailing CR/LF/spaces
    lea rdi, [batch_buf]
    call strlen wrt ..plt
    mov rcx, rax
.trim:
    test rcx, rcx
    jz .batch_loop
    lea rdx, [batch_buf]
    mov al, [rdx + rcx - 1]
    cmp al, 10
    je .trim1
    cmp al, 13
    je .trim1
    cmp al, ' '
    je .trim1
    cmp al, 9
    je .trim1
    jmp .trim_done
.trim1:
    dec rcx
    mov byte [rdx + rcx], 0
    jmp .trim
.trim_done:
    lea rax, [batch_buf]
    mov [id_ptr], rax
    mov rdi, rax
    call valid_id
    test eax, eax
    jz .batch_bad_id

.run_one:
    cmp qword [file_ptr], 0
    jne .from_file
    cmp qword [mode], MODE_ALBUM
    je .album_net
.player_net:
    call player_request
    mov edi, eax
    call report_http
    test eax, eax
    jnz .fail_one
    jmp .have_resp
.album_net:
    call album_request
    mov edi, eax
    call report_http
    test eax, eax
    jnz .fail_one
    jmp .have_resp
.from_file:
    mov rdi, [file_ptr]
    call read_file
    test eax, eax
    jnz .no_file

.have_resp:
    cmp qword [mode], MODE_ALBUM
    je .print_raw
    call check_playability
    test eax, eax
    jz .playable
    cmp qword [file_ptr], 0
    jne .refused
    ; Retry once with visitorData from the refused response or a fresh fetch.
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
    jmp .retry_player
.refetch:
    call fetch_visitor
    test eax, eax
    jnz .refused
.retry_player:
    call player_request
    mov edi, eax
    call report_http
    test eax, eax
    jnz .fail_one
    call check_playability
    test eax, eax
    jz .playable
.refused:
    call print_refused
    mov eax, 3
    jmp .fail_one
.playable:
    call scan_objects
    mov rax, [mode]
    cmp rax, MODE_VIDEO
    je .do_video
    cmp rax, MODE_HLS
    je .do_hls_mode
    call pick_audio
    cmp rax, 0
    jl .no_audio
    mov rdi, rax
    call print_audio
    xor eax, eax
    jmp .done_one
.do_video:
    call pick_video
    cmp rax, 0
    jl .no_video
    mov rdi, rax
    call print_video
    xor eax, eax
    jmp .done_one
.do_hls_mode:
    call do_hls
    jmp .done_one
.print_raw:
    mov rdi, [resp_buf]
    mov esi, 1
    mov rdx, [resp_len]
    mov rcx, [rel stdout wrt ..gotpc]
    mov rcx, [rcx]
    call it_fwrite
    lea rdi, [empty_str]
    call it_puts
    xor eax, eax
.done_one:
    cmp qword [batch_mode], 0
    je .exit
    test eax, eax
    jnz .fail_one
    jmp .batch_loop
.fail_one:
    cmp qword [batch_mode], 0
    je .exit
    mov [batch_rc], rax
.batch_failed:
    cmp qword [url_only], 0     ; blank line keeps output aligned with input
    je .batch_loop
    lea rdi, [empty_str]
    call it_puts
    jmp .batch_loop
.batch_bad_id:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_bad_id]
    xor eax, eax
    call it_fprintf
    mov qword [batch_rc], 2
    jmp .batch_failed
.batch_done:
    mov rax, [batch_rc]
    jmp .exit

.no_audio:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_no_audio]
    xor eax, eax
    call it_fprintf
    mov eax, 3
    jmp .fail_one
.no_video:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_no_video]
    xor eax, eax
    call it_fprintf
    mov eax, 3
    jmp .fail_one
.bad_id:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_bad_id]
    xor eax, eax
    call it_fprintf
    mov eax, 2
    jmp .exit
.no_file:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_no_file]
    xor eax, eax
    call it_fprintf
    mov eax, 2
    jmp .exit
.usage0:
    lea rdi, [usage_text]
    call it_puts
    xor eax, eax
    jmp .exit
.usage2:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [usage_text]
    xor eax, eax
    call it_fprintf
    mov eax, 2
.exit:
    EPILOGUE

section .note.GNU-stack noalloc noexec nowrite progbits

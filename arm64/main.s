// main.s - CLI entry point, AArch64 port of main in innertube.asm.
// Exit codes: 0 ok, 2 usage/bad id/file, 3 refused/no stream, 4 HTTP.

    .equ MODE_AUDIO, 0
    .equ MODE_AAC,   1
    .equ MODE_OPUS,  2
    .equ MODE_IOS,   3
    .equ MODE_VIDEO, 4
    .equ MODE_HLS,   5
    .equ MODE_ALBUM, 6
    .equ YM_SELFTEST, 5

    .macro ADR reg, sym
    adrp \reg, \sym
    add  \reg, \reg, :lo12:\sym
    .endm
    .macro LDG reg, sym
    adrp \reg, \sym
    ldr  \reg, [\reg, :lo12:\sym]
    .endm
    .macro STG reg, sym, tmp
    adrp \tmp, \sym
    str  \reg, [\tmp, :lo12:\sym]
    .endm
    .macro STI val, sym, tmp
    mov  \tmp, #\val
    adrp x16, \sym
    str  \tmp, [x16, :lo12:\sym]
    .endm
    // strcmp(current arg x22, sym) == 0 -> branch label
    .macro OPTCMP sym, label
    mov  x0, x22
    ADR  x1, \sym
    bl   strcmp
    cbz  w0, \label
    .endm
    // it_fprintf(it_stderr, sym, 0, 0, 0, 0)
    .macro ERRMSG sym
    adrp x0, it_stderr
    add  x0, x0, :lo12:it_stderr
    ldr  x0, [x0]
    ADR  x1, \sym
    mov  x2, #0
    mov  x3, #0
    mov  x4, #0
    mov  x5, #0
    bl   it_fprintf
    .endm

    .text
    .globl main
main:
    stp  x19, x20, [sp, #-96]!
    stp  x21, x22, [sp, #16]
    stp  x23, x24, [sp, #32]
    stp  x25, x26, [sp, #48]
    stp  x27, x28, [sp, #64]
    stp  x29, x30, [sp, #80]
    add  x29, sp, #80
    mov  x19, x0                // argc
    mov  x20, x1                // argv
    STI  MODE_AUDIO, mode, x9
    STI  720, max_height, x9
    ADR  x9, empty_str
    STG  x9, visitor_ptr, x10
    STI  0, id_ptr, x9
    STI  0, file_ptr, x9
    STI  0, url_only, x9
    STI  0, batch_mode, x9
    STI  0, no_cache, x9
    STI  0, end_opts, x9
    STI  0, batch_rc, x9
    mov  x21, #1                // i
.Lm_arg_loop:
    cmp  x21, x19
    b.hs .Lm_args_done
    ldr  x22, [x20, x21, lsl #3] // arg = argv[i]
    LDG  x9, end_opts
    cbnz x9, .Lm_positional
    OPTCMP opt_endopts, .Lm_set_endopts
    OPTCMP opt_help, .Lm_usage0
    OPTCMP opt_h, .Lm_usage0
    OPTCMP opt_aac, .Lm_set_aac
    OPTCMP opt_opus, .Lm_set_opus
    OPTCMP opt_ios, .Lm_set_ios
    OPTCMP opt_hls, .Lm_set_hls
    OPTCMP opt_urlonly, .Lm_set_urlonly
    OPTCMP opt_album, .Lm_set_album
    OPTCMP opt_video, .Lm_set_video
    OPTCMP opt_visitor, .Lm_set_visitor
    OPTCMP opt_file, .Lm_set_file
    OPTCMP opt_batch, .Lm_set_batch
    OPTCMP opt_nocache, .Lm_set_nocache
    mov  x0, x22
    bl   ytm_match_opt          // x0=mode, x1=nargs, x2=auth
    cbnz x0, .Lm_ytm_opt
    ldrb w9, [x22]
    cmp  w9, #'-'
    b.eq .Lm_usage2
.Lm_positional:
    STG  x22, id_ptr, x9
    add  x21, x21, #1
    b    .Lm_arg_loop

.Lm_set_endopts:
    STI  1, end_opts, x9
    add  x21, x21, #1
    b    .Lm_arg_loop

.Lm_ytm_opt:
    // x0=mode x1=nargs x2=auth; consume nargs into ytm_arg1/ytm_arg2
    // (specials < 100 take their value into ytm_arg3).
    mov  x23, x0                // ytm mode
    mov  x24, x1                // nargs
    mov  x25, x2                // auth
    add  x21, x21, #1
    mov  x26, #0                // consumed
.Lm_ytm_consume:
    cmp  x26, x24
    b.hs .Lm_ytm_consumed
    cmp  x21, x19
    b.hs .Lm_usage2
    ldr  x9, [x20, x21, lsl #3]
    cmp  x23, #100
    b.hs .Lm_ytm_real_arg
    STG  x9, ytm_arg3, x10
    b    .Lm_ytm_arg_next
.Lm_ytm_real_arg:
    cbnz x26, .Lm_ytm_arg2_store
    STG  x9, ytm_arg1, x10
    b    .Lm_ytm_arg_next
.Lm_ytm_arg2_store:
    STG  x9, ytm_arg2, x10
.Lm_ytm_arg_next:
    add  x21, x21, #1
    add  x26, x26, #1
    b    .Lm_ytm_consume
.Lm_ytm_consumed:
    cmp  x23, #YM_SELFTEST
    b.eq .Lm_ytm_set_mode
    cmp  x23, #100
    b.hs .Lm_ytm_set_mode
    mov  x0, x23
    LDG  x1, ytm_arg3
    bl   ytm_apply_special
    cbz  w0, .Lm_arg_loop
    sxtw x0, w0
    b    .Lm_exit
.Lm_ytm_set_mode:
    STG  x23, ytm_mode, x9
    STG  x25, ytm_auth, x9
    b    .Lm_arg_loop

.Lm_set_aac:
    STI  MODE_AAC, mode, x9
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_opus:
    STI  MODE_OPUS, mode, x9
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_ios:
    STI  MODE_IOS, mode, x9
    ADR  x9, s_ios
    STG  x9, cli_name, x10
    ADR  x9, s_92
    STG  x9, cli_id, x10
    ADR  x9, s_ios_ver
    STG  x9, cli_version, x10
    ADR  x9, ua_ios
    STG  x9, cli_ua, x10
    ADR  x9, s_iphone
    STG  x9, cli_model, x10
    ADR  x9, s_iphone_os
    STG  x9, cli_os, x10
    ADR  x9, s_ios_osver
    STG  x9, cli_osver, x10
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_hls:
    STI  MODE_HLS, mode, x9
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_urlonly:
    STI  1, url_only, x9
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_album:
    STI  MODE_ALBUM, mode, x9
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_video:
    STI  MODE_VIDEO, mode, x9
    add  x21, x21, #1
    cmp  x21, x19
    b.hs .Lm_arg_loop
    ldr  x9, [x20, x21, lsl #3]
    mov  x10, #0                // a height is 1-5 digits and nothing else
.Lm_video_digits:
    ldrb w11, [x9, x10]
    cbz  w11, .Lm_video_digits_end
    cmp  w11, #'0'
    b.lo .Lm_arg_loop           // not a height: reprocess as an argument
    cmp  w11, #'9'
    b.hi .Lm_arg_loop
    add  x10, x10, #1
    cmp  x10, #5
    b.hi .Lm_arg_loop
    b    .Lm_video_digits
.Lm_video_digits_end:
    cbz  x10, .Lm_arg_loop
    mov  x0, x9
    add  x1, x9, #32
    bl   parse_u64_at
    cbz  x0, .Lm_video_next
    STG  x0, max_height, x9
.Lm_video_next:
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_visitor:
    add  x21, x21, #1
    cmp  x21, x19
    b.hs .Lm_usage2
    ldr  x9, [x20, x21, lsl #3]
    STG  x9, visitor_ptr, x10
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_file:
    add  x21, x21, #1
    cmp  x21, x19
    b.hs .Lm_usage2
    ldr  x9, [x20, x21, lsl #3]
    STG  x9, file_ptr, x10
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_nocache:
    STI  1, no_cache, x9
    add  x21, x21, #1
    b    .Lm_arg_loop
.Lm_set_batch:
    STI  1, batch_mode, x9
    add  x21, x21, #1
    b    .Lm_arg_loop

.Lm_args_done:
    LDG  x9, ytm_mode
    cbz  x9, .Lm_not_ytm
    bl   ytm_run
    sxtw x0, w0
    b    .Lm_exit
.Lm_not_ytm:
    LDG  x9, batch_mode
    cbnz x9, .Lm_batch_start
    LDG  x9, id_ptr
    cbz  x9, .Lm_usage2
    mov  x0, x9
    bl   valid_id
    cbz  w0, .Lm_bad_id
    LDG  x9, file_ptr
    cbnz x9, .Lm_run_one
    LDG  x9, mode
    cmp  x9, #MODE_ALBUM
    b.eq .Lm_run_one
    LDG  x9, visitor_ptr
    ldrb w10, [x9]
    cbnz w10, .Lm_run_one
    bl   load_visitor_cache
    cbz  w0, .Lm_run_one
    bl   fetch_visitor
    b    .Lm_run_one

.Lm_batch_start:
    LDG  x9, file_ptr
    cbnz x9, .Lm_batch_loop
    LDG  x9, mode
    cmp  x9, #MODE_ALBUM
    b.eq .Lm_batch_loop
    LDG  x9, visitor_ptr
    ldrb w10, [x9]
    cbnz w10, .Lm_batch_loop
    bl   load_visitor_cache
    cbz  w0, .Lm_batch_loop
    bl   fetch_visitor
.Lm_batch_loop:
    ADR  x0, batch_buf
    mov  x1, #256
    adrp x2, it_stdin
    add  x2, x2, :lo12:it_stdin
    ldr  x2, [x2]
    bl   fgets
    cbz  x0, .Lm_batch_done
    ADR  x0, batch_buf
    bl   strlen
    mov  x9, x0                 // length; trim trailing CR/LF/space/tab
.Lm_trim:
    cbz  x9, .Lm_batch_loop
    ADR  x10, batch_buf
    sub  x11, x9, #1
    ldrb w12, [x10, x11]
    cmp  w12, #10
    b.eq .Lm_trim1
    cmp  w12, #13
    b.eq .Lm_trim1
    cmp  w12, #' '
    b.eq .Lm_trim1
    cmp  w12, #9
    b.eq .Lm_trim1
    b    .Lm_trim_done
.Lm_trim1:
    sub  x9, x9, #1
    strb wzr, [x10, x9]
    b    .Lm_trim
.Lm_trim_done:
    ADR  x9, batch_buf
    STG  x9, id_ptr, x10
    mov  x0, x9
    bl   valid_id
    cbz  w0, .Lm_batch_bad_id
    // fall through to run_one

.Lm_run_one:
    LDG  x9, file_ptr
    cbnz x9, .Lm_from_file
    LDG  x9, mode
    cmp  x9, #MODE_ALBUM
    b.eq .Lm_album_net
.Lm_player_net:
    bl   player_request
    mov  w0, w0
    bl   report_http
    sxtw x0, w0
    cbnz x0, .Lm_fail_one
    b    .Lm_have_resp
.Lm_album_net:
    bl   album_request
    mov  w0, w0
    bl   report_http
    sxtw x0, w0
    cbnz x0, .Lm_fail_one
    b    .Lm_have_resp
.Lm_from_file:
    LDG  x0, file_ptr
    bl   read_file
    cbnz w0, .Lm_no_file

.Lm_have_resp:
    LDG  x9, mode
    cmp  x9, #MODE_ALBUM
    b.eq .Lm_print_raw
    bl   check_playability
    cbz  w0, .Lm_playable
    LDG  x9, file_ptr
    cbnz x9, .Lm_refused
    // Retry once with visitorData from the refused response or fresh fetch.
    LDG  x0, resp_buf
    LDG  x9, resp_len
    add  x1, x0, x9
    ADR  x2, k_visitor_resp
    ADR  x3, str_buf
    mov  x4, #1024
    bl   extract_string_field
    cmp  x0, #0
    b.le .Lm_refetch
    ADR  x0, str_buf
    LDG  x1, visitor_ptr
    bl   strcmp
    cbz  w0, .Lm_refetch
    ADR  x0, visitor_buf
    ADR  x1, str_buf
    bl   strcpy
    ADR  x9, visitor_buf
    STG  x9, visitor_ptr, x10
    bl   save_visitor_cache
    b    .Lm_retry_player
.Lm_refetch:
    bl   fetch_visitor
    cbnz w0, .Lm_refused
.Lm_retry_player:
    bl   player_request
    mov  w0, w0
    bl   report_http
    sxtw x0, w0
    cbnz x0, .Lm_fail_one
    bl   check_playability
    cbz  w0, .Lm_playable
.Lm_refused:
    bl   print_refused
    mov  x0, #3
    b    .Lm_fail_one
.Lm_playable:
    bl   scan_objects
    LDG  x9, mode
    cmp  x9, #MODE_VIDEO
    b.eq .Lm_do_video
    cmp  x9, #MODE_HLS
    b.eq .Lm_do_hls
    bl   pick_audio
    cmp  x0, #0
    b.lt .Lm_no_audio
    bl   print_audio
    mov  x0, #0
    b    .Lm_done_one
.Lm_do_video:
    bl   pick_video
    cmp  x0, #0
    b.lt .Lm_no_video
    bl   print_video
    mov  x0, #0
    b    .Lm_done_one
.Lm_do_hls:
    bl   do_hls
    sxtw x0, w0
    b    .Lm_done_one
.Lm_print_raw:
    LDG  x0, resp_buf
    mov  x1, #1
    LDG  x2, resp_len
    adrp x3, it_stdout
    add  x3, x3, :lo12:it_stdout
    ldr  x3, [x3]
    bl   it_fwrite
    ADR  x0, empty_str
    bl   it_puts
    mov  x0, #0
.Lm_done_one:
    LDG  x9, batch_mode
    cbz  x9, .Lm_exit
    cbnz x0, .Lm_fail_one
    b    .Lm_batch_loop
.Lm_fail_one:
    LDG  x9, batch_mode
    cbz  x9, .Lm_exit
    STG  x0, batch_rc, x9
.Lm_batch_failed:
    LDG  x9, url_only           // blank line keeps output aligned with input
    cbz  x9, .Lm_batch_loop
    ADR  x0, empty_str
    bl   it_puts
    b    .Lm_batch_loop
.Lm_batch_bad_id:
    ERRMSG msg_bad_id
    STI  2, batch_rc, x9
    b    .Lm_batch_failed
.Lm_batch_done:
    LDG  x0, batch_rc
    b    .Lm_exit

.Lm_no_audio:
    ERRMSG msg_no_audio
    mov  x0, #3
    b    .Lm_fail_one
.Lm_no_video:
    ERRMSG msg_no_video
    mov  x0, #3
    b    .Lm_fail_one
.Lm_bad_id:
    ERRMSG msg_bad_id
    mov  x0, #2
    b    .Lm_exit
.Lm_no_file:
    ERRMSG msg_no_file
    mov  x0, #2
    b    .Lm_exit
.Lm_usage0:
    ADR  x0, usage_text
    bl   it_puts
    mov  x0, #0
    b    .Lm_exit
.Lm_usage2:
    ERRMSG usage_text
    mov  x0, #2
.Lm_exit:
    ldp  x19, x20, [sp]
    ldp  x21, x22, [sp, #16]
    ldp  x23, x24, [sp, #32]
    ldp  x25, x26, [sp, #48]
    ldp  x27, x28, [sp, #64]
    ldp  x29, x30, [sp, #80]
    add  sp, sp, #96
    ret


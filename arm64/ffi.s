// ffi.s - in-process C ABI (see innertube.h), AArch64 port of src/ffi.inc.
//
// it_call(mode, arg1, arg2, cookie_file, out, cap) runs one CLI feature
// in-process and captures everything it would print (it_stdout and it_stderr)
// into out[0..cap), NUL-terminated. Returns bytes written (>= 0) on
// success, or the negative CLI exit code (-2 usage/auth, -3 refused,
// -4 HTTP) with the error text still in out.
//
// Capture works through an output sink: it_printf/it_fprintf/it_puts/
// it_fwrite append to the sink instead of the console while it is active.
// The CLI never activates the sink, so CLI behaviour is unchanged.
// Not thread-safe: the whole client keeps state in globals, like the CLI.

    .equ MODE_AUDIO, 0
    .equ MODE_AAC,   1
    .equ MODE_OPUS,  2
    .equ MODE_IOS,   3
    .equ MODE_VIDEO, 4
    .equ MODE_HLS,   5
    .equ MODE_ALBUM, 6
    .equ YM_FILTER,  2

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
    .macro MODECMP str, label
    mov  x0, x19
    ADR  x1, \str
    bl   strcmp
    cbz  w0, \label
    .endm

    .bss
    .balign 8
    .globl sink_buf, sink_cap, sink_len, sink_active
sink_buf:    .skip 8
sink_cap:    .skip 8
sink_len:    .skip 8
sink_active: .skip 8
ffi_opt_buf: .skip 64

    .section .rodata
ffi_m_player:   .asciz "player"
ffi_m_paac:     .asciz "player-aac"
ffi_m_popus:    .asciz "player-opus"
ffi_m_pios:     .asciz "player-ios"
ffi_m_purl:     .asciz "player-url"
ffi_m_video:    .asciz "video"
ffi_m_hls:      .asciz "hls"
ffi_m_album:    .asciz "album"
ffi_m_search:   .asciz "search"
ffi_m_home:     .asciz "home"
ffi_m_browse:   .asciz "browse"
ffi_m_artist:   .asciz "artist"
ffi_m_albumpg:  .asciz "album-page"
ffi_m_playlist: .asciz "playlist"
ffi_m_createpl: .asciz "create-playlist"
ffi_dashes:     .asciz "--"
ffi_msg_mode:   .asciz "unknown it_call mode\n"
ffi_nl:         .asciz "\n"

    .text

// sink_append(x0=ptr, x1=len): bounded append to the active sink.
    .globl sink_append
sink_append:
    LDG  x9, sink_active
    cbz  x9, .Lsa_done
    LDG  x9, sink_cap
    cbz  x9, .Lsa_done
    LDG  x10, sink_len
    add  x11, x10, #1
    cmp  x11, x9
    b.hs .Lsa_done              // len+1 >= cap: full (room for NUL)
    sub  x9, x9, x11            // avail = cap-1-sink_len
    cmp  x1, x9
    csel x1, x1, x9, ls         // n = min(len, avail)
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    str  x1, [sp, #16]          // n
    mov  x2, x1                 // memcpy(dst, src, n)
    mov  x1, x0                 // src = ptr
    LDG  x0, sink_buf
    add  x0, x0, x10            // dst = sink_buf + sink_len
    bl   memcpy
    ldr  x1, [sp, #16]
    LDG  x9, sink_len
    add  x9, x9, x1
    STG  x9, sink_len, x10
    LDG  x10, sink_buf
    strb wzr, [x10, x9]         // NUL-terminate
    ldp  x29, x30, [sp], #32
.Lsa_done:
    ret

// sink_append_cstr(x0=cstr): append whole string to the sink.
sink_append_cstr:
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    str  x19, [sp, #16]
    mov  x19, x0
    bl   strlen
    mov  x1, x0
    mov  x0, x19
    bl   sink_append
    ldr  x19, [sp, #16]
    ldp  x29, x30, [sp], #32
    ret

// do_format(x0=stream or 0 for it_stdout, x1=fmt, x2..x5=a,b,c,d) -> x0 len.
// snprintf into a stack buffer (heap when the output is large), then
// sink_append when the sink is active, else fwrite to stream/it_stdout.
do_format:
    sub  sp, sp, #16384
    sub  sp, sp, #96
    stp  x19, x20, [sp]
    stp  x21, x22, [sp, #16]
    stp  x23, x24, [sp, #32]
    stp  x25, x26, [sp, #48]
    stp  x27, x28, [sp, #64]
    stp  x29, x30, [sp, #80]
    add  x29, sp, #80
    mov  x19, x0                // stream
    mov  x20, x1                // fmt
    mov  x21, x2                // a
    mov  x22, x3                // b
    mov  x23, x4                // c
    mov  x24, x5                // d
    mov  x28, x6                // e (5th vararg, e.g. fmt_video)
    mov  x0, #0                 // len = snprintf(NULL, 0, fmt, a, b, c, d)
    mov  x1, #0
    mov  x2, x20
    mov  x3, x21
    mov  x4, x22
    mov  x5, x23
    mov  x6, x24
    mov  x7, x28
    bl   snprintf
    sxtw x25, w0                // len
    cmp  x25, #0
    b.lt .Ldf_ret_len
    cmp  x25, #16384
    b.lo .Ldf_stack
    add  x0, x25, #1
    bl   malloc
    cbz  x0, .Ldf_oom
    mov  x26, x0                // buf (heap)
    mov  x27, #1                // malloc'd
    b    .Ldf_fmt
.Ldf_stack:
    add  x26, sp, #96           // buf (stack, 16384 bytes)
    mov  x27, #0
.Ldf_fmt:
    mov  x0, x26
    add  x1, x25, #1
    mov  x2, x20
    mov  x3, x21
    mov  x4, x22
    mov  x5, x23
    mov  x6, x24
    mov  x7, x28
    bl   snprintf
    LDG  x9, sink_active
    cbnz x9, .Ldf_sink
    mov  x0, x26                // fwrite(buf, 1, len, stream ?: it_stdout)
    mov  x1, #1
    mov  x2, x25
    cbnz x19, .Ldf_stream
    adrp x3, it_stdout
    add  x3, x3, :lo12:it_stdout
    ldr  x3, [x3]
    b    .Ldf_write
.Ldf_stream:
    mov  x3, x19
.Ldf_write:
    bl   fwrite
    b    .Ldf_free
.Ldf_sink:
    mov  x0, x26
    mov  x1, x25
    bl   sink_append
.Ldf_free:
    cbz  x27, .Ldf_done
    mov  x0, x26
    bl   free
.Ldf_done:
    mov  x0, x25
    b    .Ldf_out
.Ldf_oom:
    mov  x0, #-1
    b    .Ldf_out
.Ldf_ret_len:
    mov  x0, x25
.Ldf_out:
    ldp  x19, x20, [sp]
    ldp  x21, x22, [sp, #16]
    ldp  x23, x24, [sp, #32]
    ldp  x25, x26, [sp, #48]
    ldp  x27, x28, [sp, #64]
    ldp  x29, x30, [sp, #80]
    add  sp, sp, #16384
    add  sp, sp, #96
    ret

// it_printf(x0=fmt, x1..x5 = a..e): fixed 5 varargs.
    .globl it_printf
it_printf:
    mov  x6, x5
    mov  x5, x4
    mov  x4, x3
    mov  x3, x2
    mov  x2, x1
    mov  x1, x0
    mov  x0, #0                 // stream = it_stdout
    b    do_format

// it_fprintf(x0=stream, x1=fmt, x2..x6 = a..e)
    .globl it_fprintf
it_fprintf:
    b    do_format

// it_puts(x0=cstr)
    .globl it_puts
it_puts:
    LDG  x9, sink_active
    cbz  x9, .Lputs_libc
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    str  x19, [sp, #16]
    mov  x19, x0
    bl   strlen
    mov  x1, x0
    mov  x0, x19
    bl   sink_append
    ADR  x0, ffi_nl
    mov  x1, #1
    bl   sink_append
    mov  x0, #0
    ldr  x19, [sp, #16]
    ldp  x29, x30, [sp], #32
    ret
.Lputs_libc:
    b    puts

// it_fwrite(x0=ptr, x1=size, x2=nmemb, x3=stream) -> size*nmemb in sink
// mode (size is always 1 at call sites, as in the x86 version).
    .globl it_fwrite
it_fwrite:
    LDG  x9, sink_active
    cbz  x9, .Lfwrite_libc
    adrp x9, it_stdout          // capture console streams only
    ldr  x9, [x9, :lo12:it_stdout]
    cmp  x3, x9
    b.eq .Lfwrite_sink
    adrp x9, it_stderr
    ldr  x9, [x9, :lo12:it_stderr]
    cmp  x3, x9
    b.ne .Lfwrite_libc          // files (visitor/version cache)
.Lfwrite_sink:
    mul  x9, x1, x2             // total bytes
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    str  x19, [sp, #16]
    mov  x19, x9
    mov  x1, x9
    bl   sink_append            // x0 = ptr already
    mov  x0, x19
    ldr  x19, [sp, #16]
    ldp  x29, x30, [sp], #32
    ret
.Lfwrite_libc:
    b    fwrite

// int it_pick_audio(const char* json, uint64_t len, int mode,
//                   char* url_out, uint64_t cap)
    .globl it_pick_audio
it_pick_audio:
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    STG  x0, resp_buf, x9
    STG  x1, resp_len, x9
    sxtw x9, w2
    STG  x9, mode, x10
    mov  x19, x3                // url_out
    mov  x20, x4                // cap
    bl   check_playability
    cbnz w0, .Lpa_refused
    bl   scan_objects
    bl   pick_audio
    cmp  x0, #0
    b.lt .Lpa_none
    bl   obj_range              // x0=start, x1=end
    ADR  x2, k_url
    mov  x3, x19
    mov  x4, x20
    bl   extract_string_field
    LDG  x0, sel_itag
    b    .Lpa_ret
.Lpa_refused:
    mov  x0, #-3
    b    .Lpa_ret
.Lpa_none:
    mov  x0, #-1
.Lpa_ret:
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #32
    ret

// int it_pick_video(const char* json, uint64_t len, uint64_t max_h,
//                   char* url_out, uint64_t cap)
    .globl it_pick_video
it_pick_video:
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    STG  x0, resp_buf, x9
    STG  x1, resp_len, x9
    STG  x2, max_height, x9
    mov  x19, x3                // url_out
    mov  x20, x4                // cap
    bl   check_playability
    cbnz w0, .Lpv_refused
    bl   scan_objects
    bl   pick_video
    cmp  x0, #0
    b.lt .Lpv_none
    bl   obj_range              // x0=start, x1=end
    ADR  x2, k_url
    mov  x3, x19
    mov  x4, x20
    bl   extract_string_field
    mov  x0, #0
    b    .Lpv_ret
.Lpv_refused:
    mov  x0, #-3
    b    .Lpv_ret
.Lpv_none:
    mov  x0, #-1
.Lpv_ret:
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #32
    ret

// ffi_reset: clear per-call globals back to CLI defaults.
    .globl ffi_reset
ffi_reset:
    STI  MODE_AUDIO, mode, x9
    STI  720, max_height, x9
    STI  0, id_ptr, x9
    ADR  x9, empty_str
    STG  x9, visitor_ptr, x10
    STI  0, file_ptr, x9
    STI  0, url_only, x9
    STI  0, batch_mode, x9
    STI  0, no_cache, x9
    ADR  x9, s_visionos
    STG  x9, cli_name, x10
    ADR  x9, s_101
    STG  x9, cli_id, x10
    ADR  x9, s_102
    STG  x9, cli_version, x10
    ADR  x9, ua_visionos
    STG  x9, cli_ua, x10
    ADR  x9, s_reality
    STG  x9, cli_model, x10
    ADR  x9, s_visionos_os
    STG  x9, cli_os, x10
    ADR  x9, s_visionos_ver
    STG  x9, cli_osver, x10
    STI  0, ytm_mode, x9
    STI  0, ytm_auth, x9
    STI  0, ytm_raw, x9
    ADR  x9, empty_str
    STG  x9, ytm_arg1, x10
    STG  x9, ytm_arg2, x10
    STG  x9, ytm_arg3, x10
    STI  0, ytm_filter_params, x9
    STI  0, ytm_params_arg, x9
    STI  0, ytm_cookie_file, x9
    ret

// ffi_player -> x0 exit code. Same flow as main's run-one (no --file,
// no batch): visitor cache/fetch, request, one retry on refusal, print.
ffi_player:
    stp  x29, x30, [sp, #-16]!
    mov  x29, sp
    LDG  x0, id_ptr
    bl   valid_id
    cbz  w0, .Lfp_bad_id
    LDG  x9, mode
    cmp  x9, #MODE_ALBUM
    b.eq .Lfp_album
    bl   load_visitor_cache
    cbz  w0, .Lfp_player_net
    bl   fetch_visitor
.Lfp_player_net:
    bl   player_request
    mov  w0, w0
    bl   report_http
    sxtw x0, w0
    cbnz x0, .Lfp_ret
    bl   check_playability
    cbz  w0, .Lfp_playable
    // Retry once with visitorData from the refused response or fresh fetch.
    LDG  x0, resp_buf
    LDG  x9, resp_len
    add  x1, x0, x9
    ADR  x2, k_visitor_resp
    ADR  x3, str_buf
    mov  x4, #1024
    bl   extract_string_field
    cmp  x0, #0
    b.le .Lfp_refetch
    ADR  x0, str_buf
    LDG  x1, visitor_ptr
    bl   strcmp
    cbz  w0, .Lfp_refetch
    ADR  x0, visitor_buf
    ADR  x1, str_buf
    bl   strcpy
    ADR  x9, visitor_buf
    STG  x9, visitor_ptr, x10
    bl   save_visitor_cache
    b    .Lfp_retry
.Lfp_refetch:
    bl   fetch_visitor
    cbnz w0, .Lfp_refused
.Lfp_retry:
    bl   player_request
    mov  w0, w0
    bl   report_http
    sxtw x0, w0
    cbnz x0, .Lfp_ret
    bl   check_playability
    cbz  w0, .Lfp_playable
.Lfp_refused:
    bl   print_refused
    mov  x0, #3
    b    .Lfp_ret
.Lfp_playable:
    bl   scan_objects
    LDG  x9, mode
    cmp  x9, #MODE_VIDEO
    b.eq .Lfp_video
    cmp  x9, #MODE_HLS
    b.eq .Lfp_hls
    bl   pick_audio
    cmp  x0, #0
    b.lt .Lfp_no_audio
    bl   print_audio
    mov  x0, #0
    b    .Lfp_ret
.Lfp_video:
    bl   pick_video
    cmp  x0, #0
    b.lt .Lfp_no_video
    bl   print_video
    mov  x0, #0
    b    .Lfp_ret
.Lfp_hls:
    bl   do_hls
    sxtw x0, w0
    b    .Lfp_ret
.Lfp_album:
    bl   album_request
    mov  w0, w0
    bl   report_http
    sxtw x0, w0
    cbnz x0, .Lfp_ret
    LDG  x0, resp_buf
    LDG  x1, resp_len
    bl   sink_append
    ADR  x0, empty_str
    bl   it_puts
    mov  x0, #0
    b    .Lfp_ret
.Lfp_no_audio:
    ADR  x0, msg_no_audio
    bl   sink_append_cstr
    mov  x0, #3
    b    .Lfp_ret
.Lfp_no_video:
    ADR  x0, msg_no_video
    bl   sink_append_cstr
    mov  x0, #3
    b    .Lfp_ret
.Lfp_bad_id:
    ADR  x0, msg_bad_id
    bl   sink_append_cstr
    mov  x0, #2
.Lfp_ret:
    ldp  x29, x30, [sp], #16
    ret

// it_call(x0=mode, x1=arg1, x2=arg2, x3=cookie_file, x4=out, x5=cap)
//   -> x0 bytes written or negative exit code.
    .globl it_call
it_call:
    stp  x19, x20, [sp, #-48]!
    stp  x21, x22, [sp, #16]
    stp  x29, x30, [sp, #32]
    add  x29, sp, #32
    mov  x19, x0                // mode
    mov  x20, x1                // arg1
    mov  x21, x2                // arg2
    mov  x22, x3                // cookie
    cbz  x19, .Lic_bad
    cbz  x4, .Lic_bad
    cmp  x5, #2
    b.lo .Lic_bad
    STG  x4, sink_buf, x9
    STG  x5, sink_cap, x9
    STI  0, sink_len, x9
    strb wzr, [x4]
    STI  1, sink_active, x9
    bl   ffi_reset
    cbz  x20, .Lic_arg1_empty
    ldrb w9, [x20]
    cbnz w9, .Lic_arg1_ok
.Lic_arg1_empty:
    ADR  x20, empty_str
.Lic_arg1_ok:
    cbz  x21, .Lic_arg2_empty
    ldrb w9, [x21]
    cbnz w9, .Lic_arg2_ok
.Lic_arg2_empty:
    ADR  x21, empty_str
.Lic_arg2_ok:
    cbz  x22, .Lic_cookie_done
    ldrb w9, [x22]
    cbz  w9, .Lic_cookie_done
    STG  x22, ytm_cookie_file, x9
.Lic_cookie_done:
    // Player-family modes first.
    MODECMP ffi_m_player, .Lic_player
    MODECMP ffi_m_paac, .Lic_paac
    MODECMP ffi_m_popus, .Lic_popus
    MODECMP ffi_m_pios, .Lic_pios
    MODECMP ffi_m_purl, .Lic_purl
    MODECMP ffi_m_video, .Lic_pvideo
    MODECMP ffi_m_hls, .Lic_phls
    MODECMP ffi_m_album, .Lic_palbum
    b    .Lic_ytm
.Lic_paac:
    STI  MODE_AAC, mode, x9
    b    .Lic_player
.Lic_popus:
    STI  MODE_OPUS, mode, x9
    b    .Lic_player
.Lic_pios:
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
    b    .Lic_player
.Lic_purl:
    STI  1, url_only, x9
    b    .Lic_player
.Lic_pvideo:
    STI  MODE_VIDEO, mode, x9
    ldrb w9, [x21]
    cmp  w9, #'0'
    b.lo .Lic_player
    cmp  w9, #'9'
    b.hi .Lic_player
    mov  x0, x21
    add  x1, x21, #32
    bl   parse_u64_at
    cbz  x0, .Lic_player
    STG  x0, max_height, x9
    b    .Lic_player
.Lic_phls:
    STI  MODE_HLS, mode, x9
    b    .Lic_player
.Lic_palbum:
    STI  MODE_ALBUM, mode, x9
.Lic_player:
    STG  x20, id_ptr, x9
    bl   ffi_player
    b    .Lic_finish
.Lic_ytm:
    // Build "--" + mode and reuse the CLI option table.
    mov  x0, x19
    bl   strlen
    cmp  x0, #60                // "--" + mode must fit ffi_opt_buf[64]
    b.hi .Lic_unknown
    ADR  x0, ffi_opt_buf
    ADR  x1, ffi_dashes
    bl   strcpy
    ADR  x0, ffi_opt_buf
    mov  x1, x19
    bl   strcat
    ADR  x0, ffi_opt_buf
    bl   ytm_match_opt          // x0=mode, x1=nargs, x2=auth
    cbz  x0, .Lic_unknown
    cmp  x0, #100
    b.lo .Lic_unknown           // specials (raw/filter/params/cookie)
    STG  x0, ytm_mode, x9
    STG  x2, ytm_auth, x9
    STG  x20, ytm_arg1, x9
    STG  x21, ytm_arg2, x9
    // arg2 roles per mode.
    MODECMP ffi_m_search, .Lic_search
    MODECMP ffi_m_createpl, .Lic_createpl
    MODECMP ffi_m_home, .Lic_params
    MODECMP ffi_m_browse, .Lic_params
    MODECMP ffi_m_artist, .Lic_params
    MODECMP ffi_m_albumpg, .Lic_params
    MODECMP ffi_m_playlist, .Lic_params
    b    .Lic_run_ytm
.Lic_params:
    ldrb w9, [x21]
    cbz  w9, .Lic_run_ytm
    STG  x21, ytm_params_arg, x9
    b    .Lic_run_ytm
.Lic_search:
    ldrb w9, [x21]
    cbz  w9, .Lic_run_ytm
    mov  x0, #YM_FILTER
    mov  x1, x21
    bl   ytm_apply_special
    cbz  w0, .Lic_run_ytm
    sxtw x0, w0
    b    .Lic_finish
.Lic_createpl:
    ldrb w9, [x21]
    cbz  w9, .Lic_run_ytm
    STG  x21, id_ptr, x9
.Lic_run_ytm:
    bl   ytm_run
    sxtw x0, w0
.Lic_finish:
    STI  0, sink_active, x9
    cbnz x0, .Lic_neg
    LDG  x0, sink_len
    b    .Lic_ret
.Lic_neg:
    neg  x0, x0
    b    .Lic_ret
.Lic_unknown:
    ADR  x0, ffi_msg_mode
    bl   sink_append_cstr
    mov  x0, #2
    b    .Lic_finish
.Lic_bad:
    mov  x0, #-2
.Lic_ret:
    ldp  x19, x20, [sp]
    ldp  x21, x22, [sp, #16]
    ldp  x29, x30, [sp, #32]
    add  sp, sp, #48
    ret


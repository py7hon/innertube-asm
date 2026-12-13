# innertube-asm ARM64 internal ABI (all workers follow this)

GNU as syntax, AArch64, AAPCS64. Args x0..x7, return x0 (x1 = secondary
where noted). Callee-saved x19-x28, x29(fp), x30(lr). sp 16-byte aligned
at every `bl`. Leaf NEON allowed (v0-v7 caller-saved, v8-v15 callee-saved
low 64 bits — just avoid v8-v15).
Call libc/libcurl functions directly by name (`bl printf` etc.); they are
resolved at link. Do NOT use x18. PIC: use `adrp`/`add :lo12:` for globals
(shared lib must work). All cross-file symbols `.globl`.

## Globals (defined in data.s, all .globl) — do not redefine
Strings: ua_visionos ua_ios ua_androidvr ua_chrome s_visionos s_101 s_102
s_reality s_visionos_os s_visionos_ver s_ios s_92 s_ios_ver s_iphone
s_iphone_os s_ios_osver url_player url_music url_next h_cookie s_consent
k_visitor_page k_visitor_resp empty_str hex_digits mode_rb mode_wb
cache_file version_file body_p1..body_p9 album_p1 album_p2 h_ua h_name
h_version h_visitor h_origin h_ct s_28 s_androidvr_ver k_playability
k_status k_reason k_formats k_itag k_url k_mime k_contentlen k_duration
k_loudness k_xtags k_default k_width k_height k_fps k_initrange
k_indexrange k_start k_end k_hlsmanifest k_audiotrack k_id s_ok s_true
s_quote s_video_mp4 s_avc1 hls_media hls_typeaudio hls_group234 hls_uri
hls_track_pre hls_extinf xtag_pair (15 bytes) b64_lut (256) prefs_opus
prefs_aac (u64 arrays, 0-terminated) fmt_audio fmt_loud fmt_url fmt_video
fmt_seg fmt_hls_total fmt_str_nl fmt_refused fmt_http_err fmt_curl_err
msg_no_audio msg_no_video msg_no_hls msg_no_hls_audio msg_bad_id
msg_no_file usage_text opt_* (CLI option strings)
Pointers (u64, in .data): cli_name cli_id cli_version cli_ua cli_model
cli_os cli_osver (init = VISIONOS values)
BSS u64: mode max_height id_ptr visitor_ptr file_ptr url_only batch_mode
no_cache resp_buf resp_len resp_cap http_status field_found body_len
obj_count sel_itag master_ptr master_len
BSS buffers: body_buf[16384] hdr_bufs[16*8192] hdr_ptrs[17*8]
obj_starts[512*8] obj_ends[512*8] audio_cands[9*8] batch_buf[256]
url_buf[8192] str_buf[8192] mime_buf[512] dec_buf[768] track_buf[256]
needle_buf[512] manifest_buf[8192] media_buf[8192] seg_buf[8192]
visitor_buf[1024] status_buf[128] reason_buf[1024]
Modes: MODE_AUDIO=0 AAC=1 OPUS=2 IOS=3 VIDEO=4 HLS=5 ALBUM=6

## Functions (x86 rdi,rsi,rdx,rcx,r8 -> x0,x1,x2,x3,x4)
str.s:
  find_sub(x0=start,x1=end,x2=needle_cstr)->x0 ptr/0   [NEON 16B/iter]
  starts_with(x0=ptr,x1=end,x2=prefix)->x0 1/0
  parse_u64_at(x0=ptr,x1=end)->x0 value
  hexval(w0)->w0 value/0xFF
  extract_string_field(x0=start,x1=end,x2=key,x3=out,x4=cap)->x0 len/-1
  extract_u64_field(x0,x1,x2=key)->x0 value; field_found set
  extract_token_field(x0,x1,x2=key,x3=out,x4=cap)->x0 len/-1
  append_body(x0=cstr)  append_body_escaped(x0=cstr)
  set_header(x0=index,x1=prefix,x2=value_or_0)  term_headers(x0=count)
  read_file(x0=path)->x0 0 ok/1 fail (fills resp_buf/resp_len)
formats.s:
  scan_objects()  obj_range(x0=index)->x0 start,x1 end
  is_original(x0=index)->x0 1/0   obj_has_url_and_size(x0)->x0 1/0
  pick_audio()->x0 obj index/-1 (uses mode, prefs)  print_audio(x0=index)
  extract_range_value(x0=index,x1=range_key,x2=value_key)->x0
  pick_video()->x0 index/-1 (uses max_height)  print_video(x0=index)
  [NEON string-skip in scan_objects like SSE2 version]
hls.s:
  parse_extinf_ms(x0=ptr,x1=end)->x0 ms
  line_contains(x0=start,x1=end,x2=needle)->x0 1/0
  find_hls_rendition(x0=master,x1=master_len,x2=track_id_or_0)->x0 1/0 (media_buf)
  do_hls()->x0 exit code
sha1.s:
  sha1_hash(x0=data,x1=len,x2=out20)  sha1_hex(x0=data,x1=len,x2=out41)
api.s:
  player_request()->x0 curl code   album_request()->x0
  check_playability()->x0 0/3 (fills status_buf/reason_buf)
  print_refused()
  load_cache_file(x0=path,x1=out,x2=cap)->x0 0/1
  save_cache_file(x0=path,x1=value)
  load_visitor_cache()->x0 0 loaded/1 none   save_visitor_cache()
  fetch_visitor()->x0 0/1 (visitor_ptr=visitor_buf)
  valid_id(x0=cstr)->x0 1/0
  report_http(x0=curl code)->x0 exit code (0 or 4, prints)
ytm.s: (own data/bss inside file, .globl these)
  ytm_match_opt(x0=name)->x0 mode/0, x1 nargs, x2 auth
  ytm_apply_special(x0=mode,x1=value)->x0 0/err
  ytm_run()->x0 exit code
  globals: ytm_mode ytm_auth ytm_arg1 ytm_arg2 ytm_arg3 (u64, defined in ytm.s)
ffi.s:
  sink globals defined in ffi.s: sink_active sink_buf sink_cap sink_len
  sink_append(x0=ptr,x1=len)
  it_printf(x0=fmt,x1=a,x2=b,x3=c,x4=d)   ; fixed 4 varargs, snprintf-based
  it_fprintf(x0=stream,x1=fmt,x2=a,x3=b,x4=c,x5=d)
  it_puts(x0=cstr)  it_fwrite(x0=ptr,x1=1,x2=len,x3=stream)
  it_call(x0=mode,x1=arg1,x2=arg2,x3=cookie,x4=out,x5=cap)->x0
  it_pick_audio(x0=json,x1=len,x2=mode,x3=url_out,x4=cap)->x0 itag/-1/-3
  it_pick_video(x0=json,x1=len,x2=max_h,x3=url_out,x4=cap)->x0 0/-1/-3
http_curl.s:
  http_request(x0=url,x1=body/0,x2=body_len,x3=hdr_ptrs)->x0 curl code
main.s: main(x0=argc,x1=argv)->x0 exit code; --selftest handled where x86 does
  (check ffi.inc/ytm.inc for selftest; if in ytm, ytm worker owns it)

Output formats/exit codes/messages: EXACTLY as x86 spec files.
Assemble check: aarch64-linux-gnu-gcc -c file.s -o /tmp/x.o (warnings = fix).

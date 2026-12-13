// data.s - strings & globals for innertube-asm AArch64 port (GPL-3.0).
// Mirrors innertube.asm .data/.bss exactly.
    .section .rodata
    .globl ua_visionos, ua_ios, ua_androidvr, ua_chrome
ua_visionos:  .asciz "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
ua_ios:       .asciz "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
ua_androidvr: .asciz "com.google.android.apps.youtube.vr.pico/1.73.21 (Linux; U; Android 10; A8110 Build/QKQ1) gzip"
ua_chrome:    .asciz "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"
    .globl s_visionos, s_101, s_102, s_reality, s_visionos_os, s_visionos_ver
s_visionos:    .asciz "VISIONOS"
s_101:         .asciz "101"
s_102:         .asciz "1.02"
s_reality:     .asciz "RealityDevice17,1"
s_visionos_os: .asciz "visionOS"
s_visionos_ver:.asciz "26.5.23O471"
    .globl s_ios, s_92, s_ios_ver, s_iphone, s_iphone_os, s_ios_osver
s_ios:       .asciz "IOS_PRODUCER"
s_92:        .asciz "92"
s_ios_ver:   .asciz "0.147.945"
s_iphone:    .asciz "iPhone16,2"
s_iphone_os: .asciz "iPhone"
s_ios_osver: .asciz "18.3.2.22D82"
    .globl url_player, url_music, url_next, h_cookie, s_consent
    .globl k_visitor_page, k_visitor_resp, empty_str, hex_digits
    .globl mode_rb, mode_wb, cache_file, version_file
url_player: .asciz "https://www.youtube.com/youtubei/v1/player?prettyPrint=false"
url_music:  .asciz "https://music.youtube.com/"
url_next:   .asciz "https://youtubei.googleapis.com/youtubei/v1/next?prettyPrint=false"
h_cookie:   .asciz "Cookie: "
s_consent:  .asciz "SOCS=CAISAiAD"
k_visitor_page: .asciz "\"VISITOR_DATA\":"
k_visitor_resp: .asciz "\"visitorData\":"
empty_str:  .asciz ""
hex_digits: .asciz "0123456789abcdef"
mode_rb:    .asciz "rb"
mode_wb:    .asciz "wb"
cache_file: .asciz ".innertube-visitor"
version_file:.asciz ".innertube-version"
    .globl body_p1, body_p2, body_p3, body_p4, body_p5, body_p6, body_p7, body_p8, body_p9
body_p1: .asciz "{\"context\":{\"client\":{\"clientName\":\""
body_p2: .asciz "\",\"clientVersion\":\""
body_p3: .asciz "\",\"deviceMake\":\"Apple\",\"deviceModel\":\""
body_p4: .asciz "\",\"userAgent\":\""
body_p5: .asciz "\",\"osName\":\""
body_p6: .asciz "\",\"osVersion\":\""
body_p7: .asciz "\",\"hl\":\"en\",\"gl\":\"US\",\"visitorData\":\""
body_p8: .asciz "\"}},\"videoId\":\""
body_p9: .asciz "\",\"contentCheckOk\":true,\"racyCheckOk\":true}"
    .globl album_p1, album_p2
album_p1: .asciz "{\"context\":{\"client\":{\"clientName\":\"ANDROID_VR\",\"clientVersion\":\"1.73.21\",\"deviceMake\":\"Pico\",\"deviceModel\":\"A8110\",\"osName\":\"Android\",\"osVersion\":\"10\",\"androidSdkVersion\":29,\"hl\":\"en\",\"gl\":\"US\"}},\"playlistId\":\""
album_p2: .asciz "\",\"contentCheckOk\":true,\"racyCheckOk\":true}"
    .globl h_ua, h_name, h_version, h_visitor, h_origin, h_ct, s_28, s_androidvr_ver
h_ua:      .asciz "User-Agent: "
h_name:    .asciz "X-YouTube-Client-Name: "
h_version: .asciz "X-YouTube-Client-Version: "
h_visitor: .asciz "X-Goog-Visitor-Id: "
h_origin:  .asciz "Origin: https://www.youtube.com"
h_ct:      .asciz "Content-Type: application/json"
s_28:      .asciz "28"
s_androidvr_ver: .asciz "1.73.21"
    .globl k_playability, k_status, k_reason, k_formats, k_itag, k_url, k_mime
    .globl k_contentlen, k_duration, k_loudness, k_xtags, k_default
    .globl k_width, k_height, k_fps, k_initrange, k_indexrange, k_start, k_end
    .globl k_hlsmanifest, k_audiotrack, k_id
k_playability: .asciz "\"playabilityStatus\":"
k_status:      .asciz "\"status\":"
k_reason:      .asciz "\"reason\":"
k_formats:     .asciz "\"adaptiveFormats\":"
k_itag:        .asciz "\"itag\":"
k_url:         .asciz "\"url\":"
k_mime:        .asciz "\"mimeType\":"
k_contentlen:  .asciz "\"contentLength\":"
k_duration:    .asciz "\"approxDurationMs\":"
k_loudness:    .asciz "\"loudnessDb\":"
k_xtags:       .asciz "\"xtags\":"
k_default:     .asciz "\"audioIsDefault\":"
k_width:       .asciz "\"width\":"
k_height:      .asciz "\"height\":"
k_fps:         .asciz "\"fps\":"
k_initrange:   .asciz "\"initRange\":"
k_indexrange:  .asciz "\"indexRange\":"
k_start:       .asciz "\"start\":"
k_end:         .asciz "\"end\":"
k_hlsmanifest: .asciz "\"hlsManifestUrl\":"
k_audiotrack:  .asciz "\"audioTrack\":"
k_id:          .asciz "\"id\":"
    .globl s_ok, s_true, s_quote, s_video_mp4, s_avc1
s_ok:        .asciz "OK"
s_true:      .asciz "true"
s_quote:     .asciz "\""
s_video_mp4: .asciz "video/mp4"
s_avc1:      .asciz "avc1"
    .globl hls_media, hls_typeaudio, hls_group234, hls_uri, hls_track_pre, hls_extinf
hls_media:     .asciz "#EXT-X-MEDIA:"
hls_typeaudio: .asciz "TYPE=AUDIO"
hls_group234:  .asciz "GROUP-ID=\"234\""
hls_uri:       .asciz "URI=\""
hls_track_pre: .asciz "YT-EXT-AUDIO-CONTENT-ID=\""
hls_extinf:    .asciz "#EXTINF:"
    .globl xtag_pair, b64_lut, prefs_opus, prefs_aac
xtag_pair: .byte 0x05
           .ascii "acont"
           .byte 0x12, 0x08
           .ascii "original"
    .balign 8
b64_lut:
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,62,255,62,255,63
    .byte 52,53,54,55,56,57,58,59,60,61,255,255,255,255,255,255
    .byte 255,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14
    .byte 15,16,17,18,19,20,21,22,23,24,25,255,255,255,255,63
    .byte 255,26,27,28,29,30,31,32,33,34,35,36,37,38,39,40
    .byte 41,42,43,44,45,46,47,48,49,50,51,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .byte 255,255,255,255,255,255,255,255,255,255,255,255,255,255,255,255
    .balign 8
prefs_opus: .quad 251, 140, 139, 0
prefs_aac:  .quad 140, 139, 0
    .globl opt_aac, opt_opus, opt_ios, opt_hls, opt_video, opt_album
    .globl opt_visitor, opt_urlonly, opt_file, opt_batch, opt_nocache
    .globl opt_help, opt_h, opt_endopts
opt_aac:     .asciz "--aac"
opt_opus:    .asciz "--opus"
opt_ios:     .asciz "--ios"
opt_hls:     .asciz "--hls"
opt_video:   .asciz "--video"
opt_album:   .asciz "--album"
opt_visitor: .asciz "--visitor"
opt_urlonly: .asciz "--url-only"
opt_file:    .asciz "--file"
opt_batch:   .asciz "--batch"
opt_nocache: .asciz "--no-cache"
opt_help:    .asciz "--help"
opt_h:       .asciz "-h"
opt_endopts: .asciz "--"
    .globl fmt_audio, fmt_loud, fmt_url, fmt_video, fmt_seg, fmt_hls_total
    .globl fmt_str_nl, fmt_refused, fmt_http_err, fmt_curl_err
fmt_audio: .asciz "itag=%llu\nsize=%llu\nduration_ms=%llu\nopus=%llu\n"
fmt_loud:  .asciz "loudness_db=%s\n"
fmt_url:   .asciz "url=%s\n"
fmt_video: .asciz "width=%llu\nheight=%llu\ninit_end=%llu\nindex_start=%llu\nindex_end=%llu\n"
fmt_seg:   .asciz "%llu\t%s\n"
fmt_hls_total: .asciz "# segments=%llu total_ms=%llu\n"
fmt_str_nl:  .asciz "%s\n"
fmt_refused: .asciz "%s: %s\n"
fmt_http_err:.asciz "HTTP %ld from InnerTube\n"
fmt_curl_err:.asciz "curl error: %s\n"
    .globl msg_no_audio, msg_no_video, msg_no_hls, msg_no_hls_audio
    .globl msg_bad_id, msg_no_file, usage_text, msg_too_long
msg_no_audio:    .asciz "no audio stream in player response\n"
msg_no_video:    .asciz "no H.264 video in player response\n"
msg_no_hls:      .asciz "no HLS manifest in player response\n"
msg_no_hls_audio:.asciz "no AAC audio (234) in the HLS manifest\n"
msg_bad_id:      .asciz "invalid id (allowed: A-Za-z0-9_-)\n"
msg_no_file:     .asciz "cannot read file\n"
msg_too_long:    .asciz "input too long\n"
usage_text:
    .asciz "usage: innertube-asm <videoId> [--aac|--opus|--ios|--hls|--video <height>] [--visitor <data>] [--url-only] [--no-cache]\n       innertube-asm --batch [--aac|--opus|--ios|--hls|--video <height>] [--visitor <data>] [--url-only] [--no-cache]\n       innertube-asm --album <playlistId>\n       innertube-asm <videoId> --file <player-response.json>\n       innertube-asm --search <query> [--filter songs|videos|albums|artists|playlists|community|podcasts|episodes] [--raw]\n       innertube-asm --suggest <input> | --home [--params <p>] | --moods | --mood <params> | --charts | --new\n       innertube-asm --browse <browseId> [params] | --artist <id> | --album-page <id> | --playlist <id>\n       innertube-asm --radio <videoId> | --related <videoId> | --lyrics <videoId> | --credits <videoId>\n       innertube-asm --continuation <endpoint> <token>\n       innertube-asm --cookie-file <file> --library playlists|albums|artists|podcasts|songs\n       innertube-asm --cookie-file <file> --history|--uploads|--account\n       innertube-asm --cookie-file <file> --like|--dislike|--unlike <videoId>\n       innertube-asm --cookie-file <file> --subscribe|--unsubscribe <channelId>\n       innertube-asm --cookie-file <file> --create-playlist <title> [videoId] | --delete-playlist <id>\n       innertube-asm --cookie-file <file> --add-to <playlistId> <videoId> | --edit-playlist <id> <title>\n"

    .data
    .balign 8
    .globl cli_name, cli_id, cli_version, cli_ua, cli_model, cli_os, cli_osver
cli_name:    .quad s_visionos
cli_id:      .quad s_101
cli_version: .quad s_102
cli_ua:      .quad ua_visionos
cli_model:   .quad s_reality
cli_os:      .quad s_visionos_os
cli_osver:   .quad s_visionos_ver

    .bss
    .balign 8
    .globl mode, max_height, id_ptr, visitor_ptr, file_ptr, url_only
    .globl batch_mode, no_cache, resp_buf, resp_len, resp_cap, http_status
    .globl field_found, body_len, obj_count, sel_itag, master_ptr, master_len
    .globl too_long, end_opts, batch_rc
mode:        .skip 8
max_height:  .skip 8
id_ptr:      .skip 8
visitor_ptr: .skip 8
file_ptr:    .skip 8
url_only:    .skip 8
batch_mode:  .skip 8
no_cache:    .skip 8
resp_buf:    .skip 8
resp_len:    .skip 8
resp_cap:    .skip 8
http_status: .skip 8
field_found: .skip 8
body_len:    .skip 8
obj_count:   .skip 8
sel_itag:    .skip 8
master_ptr:  .skip 8
master_len:  .skip 8
too_long:    .skip 8
end_opts:    .skip 8
batch_rc:    .skip 8
    .globl body_buf, hdr_bufs, hdr_ptrs, obj_starts, obj_ends, audio_cands
    .globl batch_buf, url_buf, str_buf, mime_buf, dec_buf, track_buf
    .globl needle_buf, manifest_buf, media_buf, seg_buf, visitor_buf
    .globl status_buf, reason_buf
body_buf:     .skip 16384
hdr_bufs:     .skip 16*8192
hdr_ptrs:     .skip 17*8
obj_starts:   .skip 512*8
obj_ends:     .skip 512*8
audio_cands:  .skip 9*8
batch_buf:    .skip 256
url_buf:      .skip 8192
str_buf:      .skip 8192
mime_buf:     .skip 512
dec_buf:      .skip 768
track_buf:    .skip 256
needle_buf:   .skip 512
manifest_buf: .skip 8192
media_buf:    .skip 8192
seg_buf:      .skip 8192
visitor_buf:  .skip 1024
status_buf:   .skip 128
reason_buf:   .skip 1024

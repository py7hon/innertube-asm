// ytm.s - AArch64 port of src/ytm.inc: WEB_REMIX layer for
// music.youtube.com, anonymous or signed in via --cookie-file
// (SAPISIDHASH). Parsed output is a generic renderer scan:
// id <TAB> title <TAB> subtitle. See ABI.md.
// GNU as, AAPCS64, PIC (local labels adrp/add :lo12:; globals
// and it_stderr/it_stdout via GOT).

    .macro ADR reg, sym
        adrp \reg, \sym
        add  \reg, \reg, :lo12:\sym
    .endm
    // LDG/STG targets are .globl (ytm_* here, data.s globals), so go
    // through the GOT: plain adrp/add :lo12: against a preemptible
    // symbol cannot link into a shared object without -Bsymbolic.
    // ADR (adrp/add :lo12:) is for this file's local labels only;
    // ADRX is the GOT form for extern globals from data.s.
    .macro ADRX reg, sym
        adrp \reg, \sym
        add  \reg, \reg, :lo12:\sym
    .endm
    .macro LDG reg, sym
        adrp x16, \sym
        add  x16, x16, :lo12:\sym
        ldr  \reg, [x16]
    .endm
    .macro STG reg, sym
        adrp x16, \sym
        add  x16, x16, :lo12:\sym
        str  \reg, [x16]
    .endm
    // LDLOC/STLOC: adrp/add form for this file's local u64s
    // (ytm_version_ptr). GOT relocs against a local symbol carry the
    // offset as an addend that static linking drops, so never route
    // local symbols through the GOT.
    .macro LDLOC reg, sym
        adrp x16, \sym
        ldr  \reg, [x16, :lo12:\sym]
    .endm
    .macro STLOC reg, sym
        adrp x16, \sym
        str  \reg, [x16, :lo12:\sym]
    .endm
    .macro LDSTDERR reg
        adrp \reg, it_stderr
        add  \reg, \reg, :lo12:it_stderr
        ldr  \reg, [\reg]
    .endm
    .macro LDSTDOUT reg
        adrp \reg, it_stdout
        add  \reg, \reg, :lo12:it_stdout
        ldr  \reg, [\reg]
    .endm
    .macro STRCPY buf, sym
        ADR x0, \buf
        ADR x1, \sym
        bl strcpy
    .endm
    .macro STRCAT buf, sym
        ADR x0, \buf
        ADR x1, \sym
        bl strcat
    .endm
    .macro STRCATREG buf, reg
        ADR x0, \buf
        mov x1, \reg
        bl strcat
    .endm
    .macro APPEND sym
        ADR x0, \sym
        bl append_body
    .endm
    .macro FIELD prefix, reg
        ADR x0, \prefix
        mov x1, \reg
        bl append_field
    .endm
    // extract_string_field(start, endreg, key, out, cap) -> x0 len/-1
    .macro EXTRACT start, endreg, key, out, cap
        mov x0, \start
        mov x1, \endreg
        ADR x2, \key
        ADR x3, \out
        mov x4, \cap
        bl extract_string_field
    .endm

    .equ YM_RAW,      1
    .equ YM_FILTER,   2
    .equ YM_PARAMS,   3
    .equ YM_COOKIE,   4
    .equ YM_SELFTEST, 5

    .equ YM_SEARCH,   100
    .equ YM_SUGGEST,  101
    .equ YM_HOME,     102
    .equ YM_MOODS,    103
    .equ YM_MOOD,     104
    .equ YM_CHARTS,   105
    .equ YM_NEW,      106
    .equ YM_BROWSE,   107
    .equ YM_ARTIST,   108
    .equ YM_ALBUMPG,  109
    .equ YM_PLAYLIST, 110
    .equ YM_RADIO,    111
    .equ YM_RELATED,  112
    .equ YM_LYRICS,   113
    .equ YM_CREDITS,  114
    .equ YM_CONT,     115
    .equ YM_LIBRARY,  116
    .equ YM_HISTORY,  117
    .equ YM_UPLOADS,  118
    .equ YM_ACCOUNT,  119
    .equ YM_LIKE,     120
    .equ YM_DISLIKE,  121
    .equ YM_UNLIKE,   122
    .equ YM_SUB,      123
    .equ YM_UNSUB,    124
    .equ YM_CREATEPL, 125
    .equ YM_DELETEPL, 126
    .equ YM_ADDTO,    127
    .equ YM_EDITPL,   128

    .section .rodata
    .align 3
    // option table: .quad name, mode, nargs, auth_required
yo_search:   .asciz "--search"
yo_suggest:  .asciz "--suggest"
yo_home:     .asciz "--home"
yo_moods:    .asciz "--moods"
yo_mood:     .asciz "--mood"
yo_charts:   .asciz "--charts"
yo_new:      .asciz "--new"
yo_browse:   .asciz "--browse"
yo_artist:   .asciz "--artist"
yo_albumpg:  .asciz "--album-page"
yo_playlist: .asciz "--playlist"
yo_radio:    .asciz "--radio"
yo_related:  .asciz "--related"
yo_lyrics:   .asciz "--lyrics"
yo_credits:  .asciz "--credits"
yo_cont:     .asciz "--continuation"
yo_library:  .asciz "--library"
yo_history:  .asciz "--history"
yo_uploads:  .asciz "--uploads"
yo_account:  .asciz "--account"
yo_like:     .asciz "--like"
yo_dislike:  .asciz "--dislike"
yo_unlike:   .asciz "--unlike"
yo_sub:      .asciz "--subscribe"
yo_unsub:    .asciz "--unsubscribe"
yo_createpl: .asciz "--create-playlist"
yo_deletepl: .asciz "--delete-playlist"
yo_addto:    .asciz "--add-to"
yo_editpl:   .asciz "--edit-playlist"
yo_raw:      .asciz "--raw"
yo_filter:   .asciz "--filter"
yo_params:   .asciz "--params"
yo_cookie:   .asciz "--cookie-file"
yo_selftest: .asciz "--selftest"

    .section .data.rel.ro
    .align 3
ytm_opt_table:
    .quad yo_search,   YM_SEARCH,   1, 0
    .quad yo_suggest,  YM_SUGGEST,  1, 0
    .quad yo_home,     YM_HOME,     0, 0
    .quad yo_moods,    YM_MOODS,    0, 0
    .quad yo_mood,     YM_MOOD,     1, 0
    .quad yo_charts,   YM_CHARTS,   0, 0
    .quad yo_new,      YM_NEW,      0, 0
    .quad yo_browse,   YM_BROWSE,   1, 0
    .quad yo_artist,   YM_ARTIST,   1, 0
    .quad yo_albumpg,  YM_ALBUMPG,  1, 0
    .quad yo_playlist, YM_PLAYLIST, 1, 0
    .quad yo_radio,    YM_RADIO,    1, 0
    .quad yo_related,  YM_RELATED,  1, 0
    .quad yo_lyrics,   YM_LYRICS,   1, 0
    .quad yo_credits,  YM_CREDITS,  1, 0
    .quad yo_cont,     YM_CONT,     2, 0
    .quad yo_library,  YM_LIBRARY,  1, 1
    .quad yo_history,  YM_HISTORY,  0, 1
    .quad yo_uploads,  YM_UPLOADS,  0, 1
    .quad yo_account,  YM_ACCOUNT,  0, 1
    .quad yo_like,     YM_LIKE,     1, 1
    .quad yo_dislike,  YM_DISLIKE,  1, 1
    .quad yo_unlike,   YM_UNLIKE,   1, 1
    .quad yo_sub,      YM_SUB,      1, 1
    .quad yo_unsub,    YM_UNSUB,    1, 1
    .quad yo_createpl, YM_CREATEPL, 1, 1
    .quad yo_deletepl, YM_DELETEPL, 1, 1
    .quad yo_addto,    YM_ADDTO,    2, 1
    .quad yo_editpl,   YM_EDITPL,   2, 1
    .quad yo_raw,      YM_RAW,      0, 0
    .quad yo_filter,   YM_FILTER,   1, 0
    .quad yo_params,   YM_PARAMS,   1, 0
    .quad yo_cookie,   YM_COOKIE,   1, 0
    .quad yo_selftest, YM_SELFTEST, 0, 0
    .quad 0

    // search filter params
yf_songs:     .asciz "songs"
yf_videos:    .asciz "videos"
yf_albums:    .asciz "albums"
yf_artists:   .asciz "artists"
yf_playlists: .asciz "playlists"
yf_community: .asciz "community"
yf_podcasts:  .asciz "podcasts"
yf_episodes:  .asciz "episodes"
yp_songs:     .asciz "EgWKAQIIAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
yp_videos:    .asciz "EgWKAQIQAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
yp_albums:    .asciz "EgWKAQIYAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
yp_artists:   .asciz "EgWKAQIgAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
yp_playlists: .asciz "EgeKAQQoADgBahIQAxAEEAkQDhAKEAUQERAQEBU%3D"
yp_community: .asciz "EgeKAQQoAEABahIQAxAEEAkQDhAKEAUQERAQEBU%3D"
yp_podcasts:  .asciz "EgWKAQJQAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
yp_episodes:  .asciz "EgWKAQJIAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
    .align 3
ytm_filter_table:
    .quad yf_songs, yp_songs
    .quad yf_videos, yp_videos
    .quad yf_albums, yp_albums
    .quad yf_artists, yp_artists
    .quad yf_playlists, yp_playlists
    .quad yf_community, yp_community
    .quad yf_podcasts, yp_podcasts
    .quad yf_episodes, yp_episodes
    .quad 0

    // endpoints
ye_search:   .asciz "search"
ye_suggest:  .asciz "music/get_search_suggestions"
ye_browse:   .asciz "browse"
ye_next:     .asciz "next"
ye_account:  .asciz "account/account_menu"
ye_like:     .asciz "like/like"
ye_dislike:  .asciz "like/dislike"
ye_unlike:   .asciz "like/removelike"
ye_sub:      .asciz "subscription/subscribe"
ye_unsub:    .asciz "subscription/unsubscribe"
ye_createpl: .asciz "playlist/create"
ye_deletepl: .asciz "playlist/delete"
ye_editpl:   .asciz "browse/edit_playlist"

    // browse ids / fixed params
yb_home:     .asciz "FEmusic_home"
yb_moods:    .asciz "FEmusic_moods_and_genres"
yb_moodcat:  .asciz "FEmusic_moods_and_genres_category"
yb_charts:   .asciz "FEmusic_charts"
yp_charts:   .asciz "sgYPRkVtdXNpY19leHBsb3Jl"
yb_new:      .asciz "FEmusic_new_releases_albums"
yb_history:  .asciz "FEmusic_history"
yp_history:  .asciz "oggECgIIAQ%3D%3D"
yb_uploads:  .asciz "FEmusic_library_privately_owned_tracks"
yb_lib_songs:    .asciz "FEmusic_liked_videos"
yb_lib_artists:  .asciz "FEmusic_library_corpus_artists"
yb_lib_podcasts: .asciz "FEmusic_library_non_music_audio_list"
ytok_lib_playlists: .asciz "4qmFsgIrEhdGRW11c2ljX2xpa2VkX3BsYXlsaXN0cxoQZ2dNR0tnUUlBQkFCb0FZQg%3D%3D"
ytok_lib_albums:    .asciz "4qmFsgIoEhRGRW11c2ljX2xpa2VkX2FsYnVtcxoQZ2dNR0tnUUlBQkFCb0FZQg%3D%3D"
yl_playlists: .asciz "playlists"
yl_albums:    .asciz "albums"
yl_artists:   .asciz "artists"
yl_podcasts:  .asciz "podcasts"
yl_songs:     .asciz "songs"

y_url_pre:      .asciz "https://music.youtube.com/youtubei/v1/"
y_url_post:     .asciz "?prettyPrint=false"
y_origin:       .asciz "https://music.youtube.com"
y_fallback_ver: .asciz "1.20261006.10.00"
k_client_ver:   .asciz "\"INNERTUBE_CLIENT_VERSION\":"

    // context body pieces (tz fixed)
yc_p1: .asciz "{\"context\":{\"client\":{\"clientName\":\"WEB_REMIX\",\"clientVersion\":\""
yc_p2: .asciz "\",\"platform\":\"DESKTOP\",\"originalUrl\":\"https://music.youtube.com\",\"visitorData\":\""
yc_p3: .asciz "\",\"hl\":\"en\",\"gl\":\"US\",\"timeZone\":\"Asia/Jakarta\",\"utcOffsetMinutes\":420},\"request\":{\"useSsl\":true},\"user\":{\"lockedSafetyMode\":false}}"

    // field prefixes
yf_query:    .asciz ",\"query\":\""
yf_input:    .asciz ",\"input\":\""
yf_params:   .asciz ",\"params\":\""
yf_browse:   .asciz ",\"browseId\":\""
yf_video:    .asciz ",\"videoId\":\""
yf_playlist: .asciz ",\"playlistId\":\""
yf_cont:     .asciz ",\"continuation\":\""
yf_title:    .asciz ",\"title\":\""
y_quote:     .asciz "\""
y_close:     .asciz "}"
y_radio_params: .asciz ",\"params\":\"wAEB8gECeAE%3D\",\"enablePersistentPlaylistPanel\":true,\"isAudioOnly\":true,\"tunerSettingValue\":\"AUTOMIX_SETTING_NORMAL\""
y_next_flags:   .asciz ",\"enablePersistentPlaylistPanel\":true,\"isAudioOnly\":true"
y_charts_form:  .asciz ",\"formData\":{\"selectedValues\":[\"US\"]}"
y_target_pre:   .asciz ",\"target\":{\"videoId\":\""
y_target_post:  .asciz "\"}"
y_chan_pre:     .asciz ",\"channelIds\":[\""
y_chan_post:    .asciz "\"]"
y_create_mid:   .asciz "\",\"description\":\"\",\"privacyStatus\":\"PRIVATE\""
y_videoids_pre:  .asciz ",\"videoIds\":[\""
y_videoids_post: .asciz "\"]"
y_add_pre:   .asciz ",\"actions\":[{\"action\":\"ACTION_ADD_VIDEO\",\"addedVideoId\":\""
y_add_post:  .asciz "\",\"dedupeOption\":\"DEDUPE_OPTION_DROP_DUPLICATE\"}]"
y_edit_pre:  .asciz ",\"actions\":[{\"action\":\"ACTION_SET_PLAYLIST_NAME\",\"playlistName\":\""
y_edit_post: .asciz "\"}]"
y_rdammv:    .asciz "RDAMVM"
y_mptc:      .asciz "MPTC"
y_mply_pre:  .asciz "MPLY"
y_mptr_pre:  .asciz "MPTR"
y_vl:        .asciz "VL"
y_mpsp:      .asciz "MPSP"

    // headers
yh_origin:   .asciz "Origin: https://music.youtube.com"
yh_xorigin:  .asciz "X-Origin: https://music.youtube.com"
yh_referer:  .asciz "Referer: https://music.youtube.com"
yh_name67:   .asciz "67"
yh_auth:     .asciz "Authorization: "
yh_authuser: .asciz "X-Goog-AuthUser: 0"
y_cookie_pre: .asciz "Cookie:"

    // SAPISID schemes
ys_scheme1: .asciz "SAPISIDHASH"
ys_cookie1: .asciz "SAPISID"
ys_scheme2: .asciz "SAPISID1PHASH"
ys_cookie2: .asciz "__Secure-1PAPISID"
ys_scheme3: .asciz "SAPISID3PHASH"
ys_cookie3: .asciz "__Secure-3PAPISID"
    .align 3
ytm_sapisid_table:
    .quad ys_scheme1, ys_cookie1
    .quad ys_scheme2, ys_cookie2
    .quad ys_scheme3, ys_cookie3
    .quad 0

    // renderer scanner keys: .quad key, kind (1 item, 2 shelf, 3 chip/nav, 4 suggestion)
yr_list:    .asciz "\"musicResponsiveListItemRenderer\":"
yr_tworow:  .asciz "\"musicTwoRowItemRenderer\":"
yr_navbtn:  .asciz "\"musicNavigationButtonRenderer\":"
yr_panel:   .asciz "\"playlistPanelVideoRenderer\":"
yr_chip:    .asciz "\"chipCloudChipRenderer\":"
yr_shelf:   .asciz "\"musicCarouselShelfRenderer\":"
yr_mshelf:  .asciz "\"musicShelfRenderer\":"
yr_suggest: .asciz "\"searchSuggestionRenderer\":"
yr_history: .asciz "\"historySuggestionRenderer\":"
    .align 3
ytm_renderer_table:
    .quad yr_list, 1
    .quad yr_tworow, 1
    .quad yr_navbtn, 3
    .quad yr_panel, 1
    .quad yr_chip, 3
    .quad yr_shelf, 2
    .quad yr_mshelf, 2
    .quad yr_suggest, 4
    .quad yr_history, 4
    .quad 0

yk_text:     .asciz "\"text\":\""
yk_video:    .asciz "\"videoId\":"
yk_browse:   .asciz "\"browseId\":"
yk_playlist: .asciz "\"playlistId\":"
yk_params:   .asciz "\"params\":"
yk_menu:     .asciz "\"menu\":{"
yk_mply:     .asciz "\"browseId\":\"MPLY"
yk_mptr:     .asciz "\"browseId\":\"MPTR"
yk_lyrics_shelf:  .asciz "\"musicDescriptionShelfRenderer\":"
yk_credits_sec:   .asciz "\"dismissableDialogContentSectionRenderer\":"
yk_account_name:  .asciz "\"accountName\":"
yk_channel_handle: .asciz "\"channelHandle\":"
yk_status:   .asciz "\"status\":"
yk_message:  .asciz "\"message\":"
    .align 3
y_cont_keys:
    .quad yck1, yck2, yck3, yck4, 0
yck1: .asciz "\"nextContinuationData\":{\"continuation\":"
yck2: .asciz "\"nextRadioContinuationData\":{\"continuation\":"
yck3: .asciz "\"continuationCommand\":{\"token\":"
yck4: .asciz "\"continuations\":[{\"nextContinuationData\":{\"continuation\":"

y_fmt_item:   .asciz "%s\t%s\t%s\n"
y_fmt_shelf:  .asciz "# %s\n"
y_fmt_cont:   .asciz "# continuation=%s\n"
y_fmt_two:    .asciz "%s\t%s\n"
y_fmt_status: .asciz "status=%s\n"
y_fmt_sha:    .asciz "sha1(%s)=%s\n"
y_abc:        .asciz "abc"
y_msg_auth:   .asciz "this mode needs --cookie-file <file> (cookie header value in a local file; do not paste cookies in chat)\n"
y_msg_cookie: .asciz "cannot read cookie file, or no SAPISID cookie in it\n"
y_msg_filter: .asciz "unknown --filter (songs|videos|albums|artists|playlists|community|podcasts|episodes)\n"
y_msg_library: .asciz "unknown --library (playlists|albums|artists|podcasts|songs)\n"
y_msg_no_lyrics:  .asciz "no lyrics for this video\n"
y_msg_no_related: .asciz "no related page for this video\n"
y_msg_api_err: .asciz "API error: %s\n"
y_space:      .asciz " "
y_tab:        .asciz "\t"
y_underscore: .asciz "_"

    .bss
    .align 3
    .globl ytm_mode
ytm_mode:      .skip 8
    .globl ytm_auth
ytm_auth:      .skip 8
    // also .globl: ffi.s resets/sets these (as ffi.inc does in x86)
    .globl ytm_raw
ytm_raw:       .skip 8
    .globl ytm_arg1
ytm_arg1:      .skip 8
    .globl ytm_arg2
ytm_arg2:      .skip 8
    .globl ytm_arg3
ytm_arg3:      .skip 8
    .globl ytm_filter_params
ytm_filter_params: .skip 8
    .globl ytm_params_arg
ytm_params_arg:    .skip 8
    .globl ytm_cookie_file
ytm_cookie_file:   .skip 8
ytm_version_ptr:   .skip 8
ytm_version_buf:   .skip 64
ytm_url_buf:       .skip 512
ytm_id_buf:        .skip 512
ytm_cookie_buf:    .skip 8192
ytm_auth_buf:      .skip 1024
ytm_sha_in:        .skip 1024
ytm_sha_hex:       .skip 48
ytm_sid_buf:       .skip 512
ytm_ts_buf:        .skip 32
ytm_item_id:       .skip 512
ytm_title_buf:     .skip 1024
ytm_sub_buf:       .skip 2048
ytm_last_id:       .skip 512
ytm_last_title:    .skip 1024
ytm_tmp_buf:       .skip 2048
ytm_cont_buf:      .skip 4096

    .text
    .align 2

// ytm_match_opt(x0=name) -> x0 mode or 0, x1 nargs, x2 auth
    .globl ytm_match_opt
ytm_match_opt:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    mov x19, x0
    ADR x20, ytm_opt_table
.Lymo_loop:
    ldr x9, [x20]
    cbz x9, .Lymo_none
    mov x0, x19
    mov x1, x9
    bl strcmp
    cbz w0, .Lymo_found
    add x20, x20, 32
    b .Lymo_loop
.Lymo_found:
    ldr x0, [x20, 8]
    ldr x1, [x20, 16]
    ldr x2, [x20, 24]
    b .Lymo_ret
.Lymo_none:
    mov x0, 0
    mov x1, 0
    mov x2, 0
.Lymo_ret:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// ytm_apply_special(x0=mode, x1=arg) -> w0 0 ok / 2 usage
    .globl ytm_apply_special
ytm_apply_special:
    stp x29, x30, [sp, -48]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    str x21, [sp, 32]
    mov x19, x0
    mov x20, x1
    cmp x19, YM_RAW
    b.eq .Lyas_raw
    cmp x19, YM_PARAMS
    b.eq .Lyas_params
    cmp x19, YM_COOKIE
    b.eq .Lyas_cookie
    cmp x19, YM_FILTER
    b.eq .Lyas_filter
    mov w0, 0
    b .Lyas_ret
.Lyas_raw:
    mov x9, 1
    STG x9, ytm_raw
    mov w0, 0
    b .Lyas_ret
.Lyas_params:
    STG x20, ytm_params_arg
    mov w0, 0
    b .Lyas_ret
.Lyas_cookie:
    STG x20, ytm_cookie_file
    mov w0, 0
    b .Lyas_ret
.Lyas_filter:
    ADR x21, ytm_filter_table
.Lyas_floop:
    ldr x9, [x21]
    cbz x9, .Lyas_bad_filter
    mov x0, x20
    mov x1, x9
    bl strcmp
    cbz w0, .Lyas_ffound
    add x21, x21, 16
    b .Lyas_floop
.Lyas_ffound:
    ldr x9, [x21, 8]
    STG x9, ytm_filter_params
    mov w0, 0
    b .Lyas_ret
.Lyas_bad_filter:
    LDSTDERR x0
    ADR x1, y_msg_filter
    bl it_fprintf
    mov w0, 2
.Lyas_ret:
    ldr x21, [sp, 32]
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 48
    ret

// fmt_u64(x0=value, x1=out) -> x0 length, NUL-terminated. Leaf.
// Reversed digits staged in ytm_tmp_buf (as in x86).
fmt_u64:
    ADR x9, ytm_tmp_buf
    mov x10, 0                  // digit count
    mov x11, x0                 // value
    cbnz x11, .Lfu_digits
    mov w12, '0'
    strb w12, [x9]
    mov x10, 1
    b .Lfu_reverse
.Lfu_digits:
    cbz x11, .Lfu_reverse
    mov x12, 10
    udiv x13, x11, x12
    msub x14, x13, x12, x11     // remainder
    add w14, w14, '0'
    strb w14, [x9, x10]
    add x10, x10, 1
    mov x11, x13
    b .Lfu_digits
.Lfu_reverse:
    mov x13, 0                  // i
.Lfu_rev_loop:
    cmp x13, x10
    b.hs .Lfu_done
    sub x14, x10, 1
    sub x14, x14, x13
    ldrb w15, [x9, x14]
    strb w15, [x1, x13]
    add x13, x13, 1
    b .Lfu_rev_loop
.Lfu_done:
    strb wzr, [x1, x10]
    mov x0, x10
    ret

// load_cookie() -> w0 0 ok / 1 fail. Reads cookie header value from file.
load_cookie:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    LDG x0, ytm_cookie_file
    ADRX x1, mode_rb
    bl fopen
    cbz x0, .Llc_fail
    mov x20, x0                 // FILE*
    ADR x0, ytm_cookie_buf
    mov x1, 1
    mov x2, 8191
    mov x3, x20
    bl fread
    mov x19, x0                 // n
    mov x0, x20
    bl fclose
    cmp x19, 0
    b.le .Llc_fail
    ADR x10, ytm_cookie_buf
    strb wzr, [x10, x19]
.Llc_trim:                      // trim trailing whitespace/newlines
    cbz x19, .Llc_fail
    ADR x10, ytm_cookie_buf
    sub x11, x19, 1
    ldrb w9, [x10, x11]
    cmp w9, 32
    b.hi .Llc_trimmed
    sub x19, x19, 1
    strb wzr, [x10, x19]
    b .Llc_trim
.Llc_trimmed:
    // strip a leading "Cookie:" if the file holds a full header line
    ADR x0, ytm_cookie_buf
    add x1, x0, x19
    ADR x2, y_cookie_pre
    bl starts_with
    cbz w0, .Llc_ok
    ADR x19, ytm_cookie_buf
    add x19, x19, 7
.Llc_skip_sp:
    ldrb w9, [x19]
    cmp w9, ' '
    b.ne .Llc_shift
    add x19, x19, 1
    b .Llc_skip_sp
.Llc_shift:
    ADR x0, ytm_cookie_buf
    mov x1, x19
    bl strcpy
.Llc_ok:
    mov w0, 0
    b .Llc_ret
.Llc_fail:
    mov w0, 1
.Llc_ret:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// cookie_value(x0=name, x1=out, x2=cap) -> w0 1 found / 0
// Matches name at start or after ';'/' ', value up to ';' or end.
cookie_value:
    stp x29, x30, [sp, -64]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    stp x21, x22, [sp, 32]
    stp x23, x24, [sp, 48]
    mov x19, x0                 // name
    mov x20, x1                 // out
    mov x21, x2                 // cap
    mov x0, x19
    bl strlen
    mov x22, x0                 // name len
    ADR x23, ytm_cookie_buf     // scan ptr
.Lcv_scan:
    ldrb w9, [x23]
    cbz w9, .Lcv_not_found
    ADR x9, ytm_cookie_buf
    cmp x23, x9
    b.eq .Lcv_try
    ldrb w9, [x23, -1]
    cmp w9, ';'
    b.eq .Lcv_try
    cmp w9, ' '
    b.eq .Lcv_try
    b .Lcv_next
.Lcv_try:
    mov x10, 0
.Lcv_cmp:
    cmp x10, x22
    b.hs .Lcv_cmp_done
    ldrb w11, [x23, x10]
    ldrb w12, [x19, x10]
    cmp w11, w12
    b.ne .Lcv_next
    add x10, x10, 1
    b .Lcv_cmp
.Lcv_cmp_done:
    ldrb w11, [x23, x22]
    cmp w11, '='
    b.ne .Lcv_next
    add x24, x23, x22
    add x24, x24, 1             // value ptr
    mov x10, 0
.Lcv_copy:
    ldrb w11, [x24, x10]
    cbz w11, .Lcv_copied
    cmp w11, ';'
    b.eq .Lcv_copied
    sub x12, x21, 1
    cmp x10, x12
    b.hs .Lcv_copied
    strb w11, [x20, x10]
    add x10, x10, 1
    b .Lcv_copy
.Lcv_copied:
    strb wzr, [x20, x10]
    cbz x10, .Lcv_not_found
    mov w0, 1
    b .Lcv_ret
.Lcv_next:
    add x23, x23, 1
    b .Lcv_scan
.Lcv_not_found:
    strb wzr, [x20]
    mov w0, 0
.Lcv_ret:
    ldp x23, x24, [sp, 48]
    ldp x21, x22, [sp, 32]
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 64
    ret

// build_auth() -> w0 0 ok / 1 no SAPISID. Fills ytm_auth_buf.
build_auth:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    ADR x9, ytm_auth_buf
    strb wzr, [x9]
    mov x0, 0
    bl time
    ADR x1, ytm_ts_buf
    bl fmt_u64                  // x0 = timestamp
    ADR x19, ytm_sapisid_table
    mov x20, 0                  // any part?
.Lba_loop:
    ldr x9, [x19]
    cbz x9, .Lba_done
    ldr x0, [x19, 8]            // cookie name
    ADR x1, ytm_sid_buf
    mov x2, 512
    bl cookie_value
    cbz w0, .Lba_next
    // sha input: "<ts> <sid> https://music.youtube.com"
    STRCPY ytm_sha_in, ytm_ts_buf
    STRCAT ytm_sha_in, y_space
    STRCAT ytm_sha_in, ytm_sid_buf
    STRCAT ytm_sha_in, y_space
    STRCAT ytm_sha_in, y_origin
    ADR x0, ytm_sha_in
    bl strlen
    mov x1, x0
    ADR x0, ytm_sha_in
    ADR x2, ytm_sha_hex
    bl sha1_hex
    // append "SCHEME ts_hex" (space-separated) to auth buf
    cbz x20, .Lba_no_lead
    STRCAT ytm_auth_buf, y_space
.Lba_no_lead:
    ADR x0, ytm_auth_buf
    ldr x1, [x19]               // scheme
    bl strcat
    STRCAT ytm_auth_buf, y_space
    STRCAT ytm_auth_buf, ytm_ts_buf
    STRCAT ytm_auth_buf, y_underscore
    STRCAT ytm_auth_buf, ytm_sha_hex
    mov x20, 1
.Lba_next:
    add x19, x19, 16
    b .Lba_loop
.Lba_done:
    cbz x20, .Lba_fail
    mov w0, 0
    b .Lba_ret
.Lba_fail:
    mov w0, 1
.Lba_ret:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// ensure_web(): visitorData + client version, from cache or
// music.youtube.com.
ensure_web:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    ADR x9, y_fallback_ver
    STLOC x9, ytm_version_ptr
    ADRX x0, version_file
    ADR x1, ytm_version_buf
    mov x2, 64
    bl load_cache_file
    cbnz w0, .Lew_ver_missing
    ADR x9, ytm_version_buf
    STLOC x9, ytm_version_ptr
    mov x19, 1                  // have version
    b .Lew_visitor
.Lew_ver_missing:
    mov x19, 0
.Lew_visitor:
    LDG x9, visitor_ptr
    ldrb w10, [x9]
    cbnz w10, .Lew_have_visitor
    bl load_visitor_cache
    cbz w0, .Lew_have_visitor
    mov x20, 0
    b .Lew_maybe_fetch
.Lew_have_visitor:
    mov x20, 1
.Lew_maybe_fetch:
    cbz x19, .Lew_fetch
    cbz x20, .Lew_fetch
    b .Lew_done
.Lew_fetch:
    mov x0, 0
    ADRX x1, h_ua
    ADRX x2, ua_chrome
    bl set_header
    mov x0, 1
    ADRX x1, h_cookie
    LDG x9, ytm_cookie_file
    cbz x9, .Lew_consent
    ADR x2, ytm_cookie_buf
    b .Lew_set_cookie
.Lew_consent:
    ADRX x2, s_consent
.Lew_set_cookie:
    bl set_header
    mov x0, 2
    bl term_headers
    ADRX x0, url_music
    mov x1, 0
    mov x2, 0
    ADRX x3, hdr_ptrs
    bl http_request
    cbnz w0, .Lew_done
    LDG x9, http_status
    cmp x9, 200
    b.ne .Lew_done
    cbnz x20, .Lew_version
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADRX x2, k_visitor_page
    ADRX x3, visitor_buf
    mov x4, 1024
    bl extract_string_field
    cmp x0, 0
    b.le .Lew_version
    ADRX x9, visitor_buf
    STG x9, visitor_ptr
    bl save_visitor_cache
.Lew_version:
    cbnz x19, .Lew_done
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADR x2, k_client_ver
    ADR x3, ytm_version_buf
    mov x4, 64
    bl extract_string_field
    cmp x0, 0
    b.le .Lew_done
    ADR x9, ytm_version_buf
    STLOC x9, ytm_version_ptr
    ADRX x0, version_file
    ADR x1, ytm_version_buf
    bl save_cache_file
.Lew_done:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// append_context(): reset body, write context object (body left open).
append_context:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    STG xzr, too_long
    STG xzr, body_len
    ADRX x16, body_buf
    strb wzr, [x16]
    APPEND yc_p1
    LDLOC x0, ytm_version_ptr
    bl append_body_escaped
    APPEND yc_p2
    LDG x0, visitor_ptr
    bl append_body_escaped
    APPEND yc_p3
    ldp x29, x30, [sp], 16
    ret

// append_field(x0=prefix like ',"query":"', x1=value)
append_field:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    str x19, [sp, 16]
    mov x19, x1
    bl append_body              // x0 = prefix
    mov x0, x19
    bl append_body_escaped
    APPEND y_quote
    ldr x19, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// ytm_call(x0=endpoint) -> w0 0 ok / 4 http error. Body already built
// (context + fields, still open); closes it and POSTs like call_once.
ytm_call:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    mov x19, x0                 // endpoint
    APPEND y_close
    STRCPY ytm_url_buf, y_url_pre
    STRCATREG ytm_url_buf, x19
    STRCAT ytm_url_buf, y_url_post
    // headers
    mov x0, 0
    ADRX x1, h_ua
    ADRX x2, ua_chrome
    bl set_header
    mov x0, 1
    ADR x1, yh_origin
    mov x2, 0
    bl set_header
    mov x0, 2
    ADR x1, yh_xorigin
    mov x2, 0
    bl set_header
    mov x0, 3
    ADR x1, yh_referer
    mov x2, 0
    bl set_header
    mov x0, 4
    ADRX x1, h_name
    ADR x2, yh_name67
    bl set_header
    mov x0, 5
    ADRX x1, h_version
    LDLOC x2, ytm_version_ptr
    bl set_header
    mov x0, 6
    ADRX x1, h_ct
    mov x2, 0
    bl set_header
    mov x20, 7                  // next header index
    LDG x9, visitor_ptr
    ldrb w10, [x9]
    cbz w10, .Lyc_cookie
    mov x0, x20
    ADRX x1, h_visitor
    LDG x2, visitor_ptr
    bl set_header
    add x20, x20, 1
.Lyc_cookie:
    mov x0, x20
    ADRX x1, h_cookie
    LDG x9, ytm_cookie_file
    cbz x9, .Lyc_consent
    ADR x2, ytm_cookie_buf
    b .Lyc_set_cookie
.Lyc_consent:
    ADRX x2, s_consent
.Lyc_set_cookie:
    bl set_header
    add x20, x20, 1
    LDG x9, ytm_cookie_file
    cbz x9, .Lyc_term
    mov x0, x20
    ADR x1, yh_auth
    ADR x2, ytm_auth_buf
    bl set_header
    add x20, x20, 1
    mov x0, x20
    ADR x1, yh_authuser
    mov x2, 0
    bl set_header
    add x20, x20, 1
.Lyc_term:
    mov x0, x20
    bl term_headers
    LDG x9, too_long
    cbnz x9, .Lyc_too_long
    ADR x0, ytm_url_buf
    ADRX x1, body_buf
    LDG x2, body_len
    ADRX x3, hdr_ptrs
    bl http_request
    bl report_http              // x0 = curl code
    cbz w0, .Lyc_ok
    // surface the API error message when there is one
    LDG x9, resp_buf
    cbz x9, .Lyc_fail
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADR x2, yk_message
    ADR x3, ytm_tmp_buf
    mov x4, 2048
    bl extract_string_field
    cmp x0, 0
    b.le .Lyc_fail
    LDSTDERR x0
    ADR x1, y_msg_api_err
    ADR x2, ytm_tmp_buf
    bl it_fprintf
.Lyc_fail:
    mov w0, 4
    b .Lyc_ret
.Lyc_too_long:
    LDSTDERR x0
    ADR x1, msg_too_long
    bl it_fprintf
    mov w0, 2
    b .Lyc_ret
.Lyc_ok:
    mov w0, 0
.Lyc_ret:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// read_json_string(x0=ptr at opening quote, x1=end, x2=out, x3=cap)
//   -> x0 ptr after closing quote, or 0. Unescapes incl. \uXXXX -> UTF-8
//   (with surrogate pairs).
read_json_string:
    stp x29, x30, [sp, -80]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    stp x21, x22, [sp, 32]
    stp x23, x24, [sp, 48]
    stp x25, x26, [sp, 64]
    mov x19, x0                 // ptr
    mov x20, x1                 // end
    mov x21, x2                 // out
    mov x22, x3                 // cap
    mov x23, 0                  // out len
    add x19, x19, 1             // skip opening quote
.Lrjs_loop:
    cmp x19, x20
    b.hs .Lrjs_eof
    ldrb w9, [x19]
    cmp w9, '"'
    b.eq .Lrjs_done
    cmp w9, 92                  // backslash
    b.eq .Lrjs_escape
    bl .Lrjs_emit
    add x19, x19, 1
    b .Lrjs_loop
.Lrjs_emit:                     // w9 -> out if room (clobbers x10)
    sub x10, x22, 1
    cmp x23, x10
    b.hs .Lrjs_emit_ret
    strb w9, [x21, x23]
    add x23, x23, 1
.Lrjs_emit_ret:
    ret
.Lrjs_escape:
    add x19, x19, 1
    cmp x19, x20
    b.hs .Lrjs_eof
    ldrb w9, [x19]
    cmp w9, 'u'
    b.eq .Lrjs_unicode
    cmp w9, 'n'
    b.eq .Lrjs_esc_n
    cmp w9, 'r'
    b.eq .Lrjs_esc_r
    cmp w9, 't'
    b.eq .Lrjs_esc_t
    cmp w9, 'b'
    b.eq .Lrjs_esc_b
    cmp w9, 'f'
    b.eq .Lrjs_esc_f
    b .Lrjs_emit_esc
.Lrjs_esc_n:
    mov w9, 10
    b .Lrjs_emit_esc
.Lrjs_esc_r:
    mov w9, 13
    b .Lrjs_emit_esc
.Lrjs_esc_t:
    mov w9, 9
    b .Lrjs_emit_esc
.Lrjs_esc_b:
    mov w9, 8
    b .Lrjs_emit_esc
.Lrjs_esc_f:
    mov w9, 12
.Lrjs_emit_esc:
    bl .Lrjs_emit
    add x19, x19, 1
    b .Lrjs_loop
.Lrjs_unicode:
    // x19 at 'u'; parse 4 hex -> x24 codepoint
    mov x24, 0
    mov x25, 1
.Lrjs_uloop:
    cmp x25, 5
    b.hs .Lrjs_udone
    add x9, x19, x25
    cmp x9, x20
    b.hs .Lrjs_udone
    ldrb w0, [x19, x25]
    bl hexval
    cmp w0, 0xFF
    b.eq .Lrjs_udone
    lsl x24, x24, 4
    uxtw x9, w0
    orr x24, x24, x9
    add x25, x25, 1
    b .Lrjs_uloop
.Lrjs_udone:
    add x19, x19, 5             // past uXXXX
    // surrogate pair?
    mov x10, 0xFC00
    and x9, x24, x10
    mov x10, 0xD800
    cmp x9, x10
    b.ne .Lrjs_encode
    add x9, x19, 6
    cmp x9, x20
    b.hi .Lrjs_encode
    ldrb w9, [x19]
    cmp w9, 92
    b.ne .Lrjs_encode
    ldrb w9, [x19, 1]
    cmp w9, 'u'
    b.ne .Lrjs_encode
    mov x26, 0                  // low surrogate
    mov x25, 2
.Lrjs_sloop:
    cmp x25, 6
    b.hs .Lrjs_sdone
    ldrb w0, [x19, x25]
    bl hexval
    cmp w0, 0xFF
    b.eq .Lrjs_encode
    lsl x26, x26, 4
    uxtw x9, w0
    orr x26, x26, x9
    add x25, x25, 1
    b .Lrjs_sloop
.Lrjs_sdone:
    mov x10, 0xFC00
    and x9, x26, x10
    mov x10, 0xDC00
    cmp x9, x10
    b.ne .Lrjs_encode
    add x19, x19, 6
    mov x10, 0x3FF
    and x9, x24, x10
    lsl x9, x9, 10
    and x26, x26, x10
    orr x9, x9, x26
    mov x10, 0x10000
    add x24, x9, x10
.Lrjs_encode:
    cmp x24, 0x80
    b.lo .Lrjs_enc1
    cmp x24, 0x800
    b.lo .Lrjs_enc2
    mov x10, 0x10000
    cmp x24, x10
    b.lo .Lrjs_enc3
    lsr x9, x24, 18
    orr w9, w9, 0xF0
    bl .Lrjs_emit
    lsr x9, x24, 12
    and w9, w9, 0x3F
    orr w9, w9, 0x80
    bl .Lrjs_emit
    b .Lrjs_enc_tail2
.Lrjs_enc3:
    lsr x9, x24, 12
    orr w9, w9, 0xE0
    bl .Lrjs_emit
.Lrjs_enc_tail2:
    lsr x9, x24, 6
    and w9, w9, 0x3F
    orr w9, w9, 0x80
    bl .Lrjs_emit
    b .Lrjs_enc_tail1
.Lrjs_enc2:
    lsr x9, x24, 6
    orr w9, w9, 0xC0
    bl .Lrjs_emit
.Lrjs_enc_tail1:
    and w9, w24, 0x3F
    orr w9, w9, 0x80
    bl .Lrjs_emit
    b .Lrjs_loop
.Lrjs_enc1:
    mov w9, w24
    bl .Lrjs_emit
    b .Lrjs_loop
.Lrjs_done:
    strb wzr, [x21, x23]
    add x0, x19, 1
    b .Lrjs_ret
.Lrjs_eof:
    strb wzr, [x21, x23]
    mov x0, 0
.Lrjs_ret:
    ldp x25, x26, [sp, 64]
    ldp x23, x24, [sp, 48]
    ldp x21, x22, [sp, 32]
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 80
    ret

// next_text(x0=start, x1=end, x2=out, x3=cap) -> x0 ptr after the
//   "text":"..." value, or 0 if none.
next_text:
    stp x29, x30, [sp, -48]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    stp x21, x22, [sp, 32]
    mov x19, x1                 // end
    mov x20, x2                 // out
    mov x21, x3                 // cap
    ADR x2, yk_text             // x0=start, x1=end already
    bl find_sub
    cbz x0, .Lnt_none
    add x22, x0, 7              // past "text":
.Lnt_skip:
    cmp x22, x19
    b.hs .Lnt_none
    ldrb w9, [x22]
    cmp w9, ' '
    b.eq .Lnt_skip1
    cmp w9, '"'
    b.eq .Lnt_read
    b .Lnt_none
.Lnt_skip1:
    add x22, x22, 1
    b .Lnt_skip
.Lnt_read:
    mov x0, x22
    mov x1, x19
    mov x2, x20
    mov x3, x21
    bl read_json_string
    b .Lnt_ret
.Lnt_none:
    mov x0, 0
.Lnt_ret:
    ldp x21, x22, [sp, 32]
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 48
    ret

// find_next_renderer(x0=cursor, x1=end) -> x0 ptr or 0, x1 kind
find_next_renderer:
    stp x29, x30, [sp, -64]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    stp x21, x22, [sp, 32]
    str x23, [sp, 48]
    mov x19, x0                 // cursor
    mov x20, x1                 // end
    mov x21, 0                  // best ptr
    mov x22, 0                  // best kind
    ADR x23, ytm_renderer_table
.Lfnr_loop:
    ldr x9, [x23]
    cbz x9, .Lfnr_done
    mov x0, x19
    mov x1, x20
    mov x2, x9
    bl find_sub
    cbz x0, .Lfnr_next
    cbz x21, .Lfnr_take
    cmp x0, x21
    b.hs .Lfnr_next
.Lfnr_take:
    mov x21, x0
    ldr x22, [x23, 8]
.Lfnr_next:
    add x23, x23, 16
    b .Lfnr_loop
.Lfnr_done:
    mov x0, x21
    mov x1, x22
    ldr x23, [sp, 48]
    ldp x21, x22, [sp, 32]
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 64
    ret

// print_items(): generic renderer scan of resp_buf.
print_items:
    stp x29, x30, [sp, -96]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    stp x21, x22, [sp, 32]
    stp x23, x24, [sp, 48]
    stp x25, x26, [sp, 64]
    stp x27, x28, [sp, 80]
    LDG x19, resp_buf           // cursor
    LDG x9, resp_len
    add x20, x19, x9            // end
    ADR x9, ytm_last_id
    strb wzr, [x9]
    ADR x9, ytm_last_title
    strb wzr, [x9]
    mov x22, 0                  // printed count
.Lpi_loop:
    cmp x22, 300
    b.hs .Lpi_done
    mov x0, x19
    mov x1, x20
    bl find_next_renderer
    cbz x0, .Lpi_done
    mov x21, x0                 // item start
    mov x23, x1                 // kind
    // window end = next renderer or item+16384 or end
    add x0, x21, 1
    mov x1, x20
    bl find_next_renderer
    cbnz x0, .Lpi_have_next
    mov x0, x20
.Lpi_have_next:
    mov x9, 16384
    add x9, x21, x9
    cmp x0, x9
    b.ls .Lpi_win_ok
    mov x0, x9
.Lpi_win_ok:
    cmp x0, x20
    b.ls .Lpi_win_ok2
    mov x0, x20
.Lpi_win_ok2:
    mov x24, x0                 // window end
    mov x19, x24                // cursor = window end (nested items
                                // inside window are part of this one)
    cmp x23, 2
    b.eq .Lpi_shelf
    // ---- id: params for chip/nav, else videoId/browseId/playlistId
    ADR x9, ytm_item_id
    strb wzr, [x9]
    cmp x23, 3
    b.ne .Lpi_id_video
    EXTRACT x21, x24, yk_params, ytm_item_id, 512
    cmp x0, 0
    b.gt .Lpi_have_id
.Lpi_id_video:
    EXTRACT x21, x24, yk_video, ytm_item_id, 512
    cmp x0, 0
    b.gt .Lpi_have_id
    // last browseId in window = the item's own navigationEndpoint
    // (subtitle artist links come earlier)
    mov x27, x21                // browse cursor
.Lpi_browse_loop:
    EXTRACT x27, x24, yk_browse, ytm_tmp_buf, 2048
    cmp x0, 0
    b.le .Lpi_browse_done
    STRCPY ytm_item_id, ytm_tmp_buf
    mov x0, x27
    mov x1, x24
    ADR x2, yk_browse
    bl find_sub
    cbz x0, .Lpi_browse_done
    add x27, x0, 1
    b .Lpi_browse_loop
.Lpi_browse_done:
    ADR x9, ytm_item_id
    ldrb w10, [x9]
    cbnz w10, .Lpi_have_id
    EXTRACT x21, x24, yk_playlist, ytm_item_id, 512
    cmp x0, 0
    b.gt .Lpi_have_id
    cmp x23, 3
    b.ne .Lpi_have_id
    EXTRACT x21, x24, yk_params, ytm_item_id, 512
.Lpi_have_id:
    // ---- text window capped at "menu":{
    mov x25, x24                // text end
    mov x0, x21
    mov x1, x24
    ADR x2, yk_menu
    bl find_sub
    cbz x0, .Lpi_texts
    cmp x0, x21
    b.ls .Lpi_texts
    mov x25, x0
.Lpi_texts:
    // title = first text run
    mov x0, x21
    mov x1, x25
    ADR x2, ytm_title_buf
    mov x3, 1024
    bl next_text
    cbz x0, .Lpi_loop
    ADR x9, ytm_title_buf
    ldrb w10, [x9]
    cbz w10, .Lpi_loop
    mov x26, x0                 // text cursor
    ADR x9, ytm_sub_buf
    strb wzr, [x9]
    mov x27, 0                  // subtitle runs collected
.Lpi_sub_loop:
    cmp x27, 8
    b.hs .Lpi_print
    mov x0, x26
    mov x1, x25
    ADR x2, ytm_tmp_buf
    mov x3, 2048
    bl next_text
    cbz x0, .Lpi_print
    mov x26, x0
    ADR x9, ytm_tmp_buf
    ldrb w10, [x9]
    cbz w10, .Lpi_sub_loop
    ADR x0, ytm_tmp_buf
    ADR x1, ytm_title_buf
    bl strcmp
    cbz w0, .Lpi_sub_loop
    ADR x9, ytm_sub_buf
    ldrb w10, [x9]
    cbz w10, .Lpi_sub_add
    STRCAT ytm_sub_buf, y_space
.Lpi_sub_add:
    // append if room (sub cap 2048, tmp up to 2047: check lengths)
    ADR x0, ytm_sub_buf
    bl strlen
    mov x28, x0
    ADR x0, ytm_tmp_buf
    bl strlen
    add x0, x0, x28
    cmp x0, 2000
    b.hi .Lpi_print
    STRCAT ytm_sub_buf, ytm_tmp_buf
    add x27, x27, 1
    b .Lpi_sub_loop
.Lpi_print:
    cmp x23, 4
    b.ne .Lpi_dedupe
    ADR x0, ytm_title_buf
    bl strlen
    cmp x0, 900
    b.hi .Lpi_dedupe
    STRCAT ytm_title_buf, ytm_sub_buf
    ADR x9, ytm_sub_buf
    strb wzr, [x9]
.Lpi_dedupe:
    // dedupe consecutive id+title
    ADR x0, ytm_item_id
    ADR x1, ytm_last_id
    bl strcmp
    cbnz w0, .Lpi_do_print
    ADR x0, ytm_title_buf
    ADR x1, ytm_last_title
    bl strcmp
    cbz w0, .Lpi_loop
.Lpi_do_print:
    STRCPY ytm_last_id, ytm_item_id
    STRCPY ytm_last_title, ytm_title_buf
    ADR x0, y_fmt_item
    ADR x1, ytm_item_id
    ADR x2, ytm_title_buf
    ADR x3, ytm_sub_buf
    bl it_printf
    add x22, x22, 1
    b .Lpi_loop
.Lpi_shelf:
    mov x0, x21
    mov x1, x24
    ADR x2, ytm_title_buf
    mov x3, 1024
    bl next_text
    cbz x0, .Lpi_loop
    ADR x9, ytm_title_buf
    ldrb w10, [x9]
    cbz w10, .Lpi_loop
    ADR x0, ytm_title_buf
    ADR x1, ytm_last_title
    bl strcmp
    cbz w0, .Lpi_loop
    STRCPY ytm_last_title, ytm_title_buf
    ADR x9, ytm_last_id
    strb wzr, [x9]
    ADR x0, y_fmt_shelf
    ADR x1, ytm_title_buf
    bl it_printf
    b .Lpi_loop
.Lpi_done:
    // continuation token, if any
    ADR x27, y_cont_keys
.Lpi_cont_loop:
    ldr x9, [x27]
    cbz x9, .Lpi_ret
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    mov x2, x9
    ADR x3, ytm_cont_buf
    mov x4, 4096
    bl extract_string_field
    cmp x0, 0
    b.gt .Lpi_cont_found
    add x27, x27, 8
    b .Lpi_cont_loop
.Lpi_cont_found:
    ADR x0, y_fmt_cont
    ADR x1, ytm_cont_buf
    bl it_printf
.Lpi_ret:
    ldp x27, x28, [sp, 80]
    ldp x25, x26, [sp, 64]
    ldp x23, x24, [sp, 48]
    ldp x21, x22, [sp, 32]
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 96
    ret

// print_raw_resp()
print_raw_resp:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    LDG x0, resp_buf
    mov x1, 1
    LDG x2, resp_len
    LDSTDOUT x3
    bl it_fwrite
    ADRX x0, empty_str
    bl it_puts
    ldp x29, x30, [sp], 16
    ret

// print_status(): write modes - status field or OK
print_status:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADR x2, yk_status
    ADR x3, ytm_tmp_buf
    mov x4, 2048
    bl extract_string_field
    cmp x0, 0
    b.le .Lps_ok_only
    ADR x0, y_fmt_status
    ADR x1, ytm_tmp_buf
    bl it_printf
    b .Lps_ret
.Lps_ok_only:
    ADRX x0, s_ok
    bl it_puts
.Lps_ret:
    ldp x29, x30, [sp], 16
    ret

// browse_call(x0=browseId, x1=params or 0) -> w0
browse_call:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    mov x19, x0
    mov x20, x1
    bl append_context
    FIELD yf_browse, x19
    cbz x20, .Lbc_go
    ldrb w9, [x20]
    cbz w9, .Lbc_go
    FIELD yf_params, x20
.Lbc_go:
    ADR x0, ye_browse
    bl ytm_call
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// output_items_or_raw() -> w0 0
output_items_or_raw:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    LDG x9, ytm_raw
    cbnz x9, .Loior_raw
    bl print_items
    mov w0, 0
    b .Loior_ret
.Loior_raw:
    bl print_raw_resp
    mov w0, 0
.Loior_ret:
    ldp x29, x30, [sp], 16
    ret

// next_tab() -> w0: POST next {videoId=ytm_arg1} (related/lyrics tabs)
next_tab:
    stp x29, x30, [sp, -16]!
    mov x29, sp
    bl append_context
    LDG x9, ytm_arg1
    FIELD yf_video, x9
    ADR x0, ye_next
    bl ytm_call
    ldp x29, x30, [sp], 16
    ret

// ytm_run() -> w0 exit code
    .globl ytm_run
ytm_run:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    LDG x9, ytm_mode
    cmp x9, YM_SELFTEST
    b.eq .Lyr_selftest
    LDG x9, ytm_auth
    cbz x9, .Lyr_cookie_maybe
    LDG x9, ytm_cookie_file
    cbnz x9, .Lyr_cookie_maybe
    LDSTDERR x0
    ADR x1, y_msg_auth
    bl it_fprintf
    mov w0, 2
    b .Lyr_ret
.Lyr_cookie_maybe:
    LDG x9, ytm_cookie_file
    cbz x9, .Lyr_web
    bl load_cookie
    cbnz w0, .Lyr_cookie_bad
    bl build_auth
    cbnz w0, .Lyr_cookie_bad
.Lyr_web:
    LDG x9, ytm_mode            // endpoint name goes into ytm_url_buf
    cmp x9, YM_PLAYLIST
    b.eq .Lyr_check_len
    cmp x9, YM_RADIO
    b.eq .Lyr_check_len
    cmp x9, YM_CREDITS
    b.eq .Lyr_check_len
    cmp x9, YM_CONT
    b.ne .Lyr_len_ok
.Lyr_check_len:
    LDG x0, ytm_arg1
    bl strlen
    cmp x0, #400
    b.hi .Lyr_arg_too_long
.Lyr_len_ok:
    bl ensure_web
    LDG x9, ytm_mode
    cmp x9, YM_SEARCH
    b.eq .Lyr_m_search
    cmp x9, YM_SUGGEST
    b.eq .Lyr_m_suggest
    cmp x9, YM_HOME
    b.eq .Lyr_m_home
    cmp x9, YM_MOODS
    b.eq .Lyr_m_moods
    cmp x9, YM_MOOD
    b.eq .Lyr_m_mood
    cmp x9, YM_CHARTS
    b.eq .Lyr_m_charts
    cmp x9, YM_NEW
    b.eq .Lyr_m_new
    cmp x9, YM_BROWSE
    b.eq .Lyr_m_browse
    cmp x9, YM_ARTIST
    b.eq .Lyr_m_browse_arg
    cmp x9, YM_ALBUMPG
    b.eq .Lyr_m_browse_arg
    cmp x9, YM_PLAYLIST
    b.eq .Lyr_m_playlist
    cmp x9, YM_RADIO
    b.eq .Lyr_m_radio
    cmp x9, YM_RELATED
    b.eq .Lyr_m_related
    cmp x9, YM_LYRICS
    b.eq .Lyr_m_lyrics
    cmp x9, YM_CREDITS
    b.eq .Lyr_m_credits
    cmp x9, YM_CONT
    b.eq .Lyr_m_cont
    cmp x9, YM_LIBRARY
    b.eq .Lyr_m_library
    cmp x9, YM_HISTORY
    b.eq .Lyr_m_history
    cmp x9, YM_UPLOADS
    b.eq .Lyr_m_uploads
    cmp x9, YM_ACCOUNT
    b.eq .Lyr_m_account
    cmp x9, YM_LIKE
    b.eq .Lyr_m_like
    cmp x9, YM_DISLIKE
    b.eq .Lyr_m_dislike
    cmp x9, YM_UNLIKE
    b.eq .Lyr_m_unlike
    cmp x9, YM_SUB
    b.eq .Lyr_m_sub
    cmp x9, YM_UNSUB
    b.eq .Lyr_m_unsub
    cmp x9, YM_CREATEPL
    b.eq .Lyr_m_createpl
    cmp x9, YM_DELETEPL
    b.eq .Lyr_m_deletepl
    cmp x9, YM_ADDTO
    b.eq .Lyr_m_addto
    cmp x9, YM_EDITPL
    b.eq .Lyr_m_editpl
    mov w0, 2
    b .Lyr_ret

.Lyr_arg_too_long:
    LDSTDERR x0
    ADR x1, msg_too_long
    bl it_fprintf
    mov w0, 2
    b .Lyr_ret

.Lyr_cookie_bad:
    LDSTDERR x0
    ADR x1, y_msg_cookie
    bl it_fprintf
    mov w0, 2
    b .Lyr_ret

.Lyr_selftest:
    ADR x0, y_abc
    mov x1, 3
    ADR x2, ytm_sha_hex
    bl sha1_hex
    ADR x0, y_fmt_sha
    ADR x1, y_abc
    ADR x2, ytm_sha_hex
    bl it_printf
    ADRX x0, empty_str
    mov x1, 0
    ADR x2, ytm_sha_hex
    bl sha1_hex
    ADR x0, y_fmt_sha
    ADRX x1, empty_str
    ADR x2, ytm_sha_hex
    bl it_printf
    mov w0, 0
    b .Lyr_ret

.Lyr_m_search:
    bl append_context
    LDG x9, ytm_arg1
    FIELD yf_query, x9
    LDG x19, ytm_filter_params
    cbnz x19, .Lyr_search_params
    LDG x19, ytm_params_arg
    cbz x19, .Lyr_search_go
.Lyr_search_params:
    FIELD yf_params, x19
.Lyr_search_go:
    ADR x0, ye_search
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_suggest:
    bl append_context
    LDG x9, ytm_arg1
    FIELD yf_input, x9
    ADR x0, ye_suggest
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_home:
    ADR x0, yb_home
    LDG x1, ytm_params_arg
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_moods:
    ADR x0, yb_moods
    mov x1, 0
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_mood:
    ADR x0, yb_moodcat
    LDG x1, ytm_arg1
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_charts:
    bl append_context
    ADR x9, yb_charts
    FIELD yf_browse, x9
    ADR x9, yp_charts
    FIELD yf_params, x9
    APPEND y_charts_form
    ADR x0, ye_browse
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_new:
    ADR x0, yb_new
    mov x1, 0
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_browse:
    LDG x0, ytm_arg1
    LDG x1, ytm_params_arg
    cbnz x1, .Lyr_browse_go
    LDG x1, id_ptr
.Lyr_browse_go:
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_browse_arg:              // artist, album-page
    LDG x0, ytm_arg1
    mov x1, 0
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_playlist:
    // VL<id> unless MPSP show or already VL
    LDG x19, ytm_arg1
    mov x0, x19
    add x1, x19, 64
    ADR x2, y_mpsp
    bl starts_with
    cbnz w0, .Lyr_pl_plain
    mov x0, x19
    add x1, x19, 64
    ADR x2, y_vl
    bl starts_with
    cbnz w0, .Lyr_pl_plain
    STRCPY ytm_id_buf, y_vl
    STRCATREG ytm_id_buf, x19
    ADR x0, ytm_id_buf
    b .Lyr_pl_go
.Lyr_pl_plain:
    mov x0, x19
.Lyr_pl_go:
    mov x1, 0
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_radio:
    STRCPY ytm_id_buf, y_rdammv
    LDG x9, ytm_arg1
    STRCATREG ytm_id_buf, x9
    bl append_context
    ADR x9, ytm_id_buf
    FIELD yf_playlist, x9
    APPEND y_radio_params
    ADR x0, ye_next
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_related:
    bl next_tab
    cbnz w0, .Lyr_ret
    LDG x9, ytm_raw
    cbnz x9, .Lyr_raw_ret
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADR x2, yk_mptr
    ADR x3, ytm_tmp_buf
    mov x4, 512
    bl extract_string_field
    cmp x0, 0
    b.gt .Lyr_related_go
    LDSTDERR x0
    ADR x1, y_msg_no_related
    bl it_fprintf
    mov w0, 3
    b .Lyr_ret
.Lyr_related_go:
    STRCPY ytm_id_buf, y_mptr_pre
    STRCAT ytm_id_buf, ytm_tmp_buf
    ADR x0, ytm_id_buf
    mov x1, 0
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_lyrics:
    bl next_tab
    cbnz w0, .Lyr_ret
    LDG x9, ytm_raw
    cbnz x9, .Lyr_raw_ret
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADR x2, yk_mply
    ADR x3, ytm_tmp_buf
    mov x4, 512
    bl extract_string_field
    cmp x0, 0
    b.gt .Lyr_lyrics_go
    LDSTDERR x0
    ADR x1, y_msg_no_lyrics
    bl it_fprintf
    mov w0, 3
    b .Lyr_ret
.Lyr_lyrics_go:
    STRCPY ytm_id_buf, y_mply_pre
    STRCAT ytm_id_buf, ytm_tmp_buf
    ADR x0, ytm_id_buf
    mov x1, 0
    bl browse_call
    cbnz w0, .Lyr_ret
    bl print_lyrics
    b .Lyr_ret

.Lyr_m_credits:
    STRCPY ytm_id_buf, y_mptc
    LDG x9, ytm_arg1
    STRCATREG ytm_id_buf, x9
    ADR x0, ytm_id_buf
    mov x1, 0
    bl browse_call
    cbnz w0, .Lyr_ret
    LDG x9, ytm_raw
    cbnz x9, .Lyr_raw_ret
    bl print_credits
    b .Lyr_ret

.Lyr_m_cont:
    bl append_context
    LDG x9, ytm_arg2
    FIELD yf_cont, x9
    LDG x0, ytm_arg1
    ADR x1, ye_next
    bl strcmp
    cbnz w0, .Lyr_cont_go
    APPEND y_next_flags
.Lyr_cont_go:
    LDG x0, ytm_arg1
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_library:
    LDG x0, ytm_arg1
    ADR x1, yl_playlists
    bl strcmp
    cbz w0, .Lyr_lib_playlists
    LDG x0, ytm_arg1
    ADR x1, yl_albums
    bl strcmp
    cbz w0, .Lyr_lib_albums
    LDG x0, ytm_arg1
    ADR x1, yl_artists
    bl strcmp
    cbz w0, .Lyr_lib_artists
    LDG x0, ytm_arg1
    ADR x1, yl_podcasts
    bl strcmp
    cbz w0, .Lyr_lib_podcasts
    LDG x0, ytm_arg1
    ADR x1, yl_songs
    bl strcmp
    cbz w0, .Lyr_lib_songs
    LDSTDERR x0
    ADR x1, y_msg_library
    bl it_fprintf
    mov w0, 2
    b .Lyr_ret
.Lyr_lib_playlists:
    ADR x19, ytok_lib_playlists
    b .Lyr_lib_cont
.Lyr_lib_albums:
    ADR x19, ytok_lib_albums
.Lyr_lib_cont:
    bl append_context
    FIELD yf_cont, x19
    ADR x0, ye_browse
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret
.Lyr_lib_artists:
    ADR x0, yb_lib_artists
    b .Lyr_lib_browse
.Lyr_lib_podcasts:
    ADR x0, yb_lib_podcasts
    b .Lyr_lib_browse
.Lyr_lib_songs:
    ADR x0, yb_lib_songs
.Lyr_lib_browse:
    mov x1, 0
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_history:
    ADR x0, yb_history
    ADR x1, yp_history
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_uploads:
    ADR x0, yb_uploads
    mov x1, 0
    bl browse_call
    cbnz w0, .Lyr_ret
    bl output_items_or_raw
    b .Lyr_ret

.Lyr_m_account:
    bl append_context
    ADR x0, ye_account
    bl ytm_call
    cbnz w0, .Lyr_ret
    LDG x9, ytm_raw
    cbnz x9, .Lyr_raw_ret
    bl print_account
    b .Lyr_ret

.Lyr_m_like:
    ADR x19, ye_like
    b .Lyr_target_call
.Lyr_m_dislike:
    ADR x19, ye_dislike
    b .Lyr_target_call
.Lyr_m_unlike:
    ADR x19, ye_unlike
.Lyr_target_call:
    bl append_context
    APPEND y_target_pre
    LDG x0, ytm_arg1
    bl append_body_escaped
    APPEND y_target_post
    mov x0, x19
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl print_status
    mov w0, 0
    b .Lyr_ret

.Lyr_m_sub:
    ADR x19, ye_sub
    b .Lyr_chan_call
.Lyr_m_unsub:
    ADR x19, ye_unsub
.Lyr_chan_call:
    bl append_context
    APPEND y_chan_pre
    LDG x0, ytm_arg1
    bl append_body_escaped
    APPEND y_chan_post
    mov x0, x19
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl print_status
    mov w0, 0
    b .Lyr_ret

.Lyr_m_createpl:
    bl append_context
    APPEND yf_title
    LDG x0, ytm_arg1
    bl append_body_escaped
    APPEND y_create_mid
    LDG x9, id_ptr
    STG x9, ytm_arg2
    cbz x9, .Lyr_create_go
    APPEND y_videoids_pre
    LDG x0, ytm_arg2
    bl append_body_escaped
    APPEND y_videoids_post
.Lyr_create_go:
    ADR x0, ye_createpl
    bl ytm_call
    cbnz w0, .Lyr_ret
    LDG x9, ytm_raw
    cbnz x9, .Lyr_raw_ret
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADR x2, yk_playlist
    ADR x3, ytm_id_buf
    mov x4, 512
    bl extract_string_field
    cmp x0, 0
    b.le .Lyr_create_status
    ADR x0, ytm_id_buf
    bl it_puts
    mov w0, 0
    b .Lyr_ret
.Lyr_create_status:
    bl print_status
    mov w0, 0
    b .Lyr_ret

.Lyr_m_deletepl:
    bl append_context
    LDG x9, ytm_arg1
    FIELD yf_playlist, x9
    ADR x0, ye_deletepl
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl print_status
    mov w0, 0
    b .Lyr_ret

.Lyr_m_addto:
    bl append_context
    LDG x9, ytm_arg1
    FIELD yf_playlist, x9
    APPEND y_add_pre
    LDG x0, ytm_arg2
    bl append_body_escaped
    APPEND y_add_post
    ADR x0, ye_editpl
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl print_status
    mov w0, 0
    b .Lyr_ret

.Lyr_m_editpl:
    bl append_context
    LDG x9, ytm_arg1
    FIELD yf_playlist, x9
    APPEND y_edit_pre
    LDG x0, ytm_arg2
    bl append_body_escaped
    APPEND y_edit_post
    ADR x0, ye_editpl
    bl ytm_call
    cbnz w0, .Lyr_ret
    bl print_status
    mov w0, 0
    b .Lyr_ret

.Lyr_raw_ret:
    bl print_raw_resp
    mov w0, 0
.Lyr_ret:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// print_lyrics() -> w0 0/3. resp = lyrics browse page.
print_lyrics:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    LDG x0, resp_buf
    LDG x1, resp_len
    add x1, x0, x1
    ADR x2, yk_lyrics_shelf
    bl find_sub
    cbz x0, .Lpl_none
    mov x19, x0                 // cursor
    LDG x20, resp_buf
    LDG x9, resp_len
    add x20, x20, x9            // end
    // stop at a second description shelf (the source footer)
    add x0, x19, 1
    mov x1, x20
    ADR x2, yk_lyrics_shelf
    bl find_sub
    cbz x0, .Lpl_loop
    mov x20, x0
.Lpl_loop:
    mov x0, x19
    mov x1, x20
    ADR x2, ytm_tmp_buf
    mov x3, 2048
    bl next_text
    cbz x0, .Lpl_done
    mov x19, x0
    ADRX x0, fmt_str_nl
    ADR x1, ytm_tmp_buf
    bl it_printf
    b .Lpl_loop
.Lpl_done:
    mov w0, 0
    b .Lpl_ret
.Lpl_none:
    LDSTDERR x0
    ADR x1, y_msg_no_lyrics
    bl it_fprintf
    mov w0, 3
.Lpl_ret:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret

// print_credits() -> w0 0. resp = MPTC browse page.
print_credits:
    stp x29, x30, [sp, -48]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    stp x21, x22, [sp, 32]
    LDG x19, resp_buf           // cursor
    LDG x9, resp_len
    add x20, x19, x9            // end
.Lpc_loop:
    mov x0, x19
    mov x1, x20
    ADR x2, yk_credits_sec
    bl find_sub
    cbz x0, .Lpc_done
    mov x21, x0                 // section start
    add x19, x21, 1
    // window: next section or +4096
    mov x0, x19
    mov x1, x20
    ADR x2, yk_credits_sec
    bl find_sub
    cbnz x0, .Lpc_win
    mov x0, x20
.Lpc_win:
    mov x9, 4096
    add x9, x21, x9
    cmp x0, x9
    b.ls .Lpc_win2
    mov x0, x9
.Lpc_win2:
    mov x22, x0                 // window end
    mov x0, x21
    mov x1, x22
    ADR x2, ytm_title_buf
    mov x3, 1024
    bl next_text
    cbz x0, .Lpc_loop
    mov x1, x22                 // x0 = after title text
    ADR x2, ytm_sub_buf
    mov x3, 2048
    bl next_text
    cbz x0, .Lpc_loop
    // flatten newlines in names to ", "
    ADR x9, ytm_sub_buf
    mov x10, 0
.Lpc_flat:
    ldrb w11, [x9, x10]
    cbz w11, .Lpc_print
    cmp w11, 10
    b.ne .Lpc_flat_next
    mov w11, ','
    strb w11, [x9, x10]
.Lpc_flat_next:
    add x10, x10, 1
    b .Lpc_flat
.Lpc_print:
    ADR x0, y_fmt_two
    ADR x1, ytm_title_buf
    ADR x2, ytm_sub_buf
    bl it_printf
    b .Lpc_loop
.Lpc_done:
    mov w0, 0
    ldp x21, x22, [sp, 32]
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 48
    ret

// print_account() -> w0 0
print_account:
    stp x29, x30, [sp, -32]!
    mov x29, sp
    stp x19, x20, [sp, 16]
    LDG x19, resp_buf
    LDG x9, resp_len
    add x19, x19, x9            // end (x19)
    LDG x0, resp_buf
    mov x1, x19
    ADR x2, yk_account_name
    bl find_sub
    cbz x0, .Lpa_items
    mov x1, x19                 // x0 = found ptr
    ADR x2, ytm_title_buf
    mov x3, 1024
    bl next_text
    cbz x0, .Lpa_items
    ADR x0, ytm_title_buf
    bl it_puts
    LDG x0, resp_buf
    mov x1, x19
    ADR x2, yk_channel_handle
    bl find_sub
    cbz x0, .Lpa_done
    mov x1, x19
    ADR x2, ytm_tmp_buf
    mov x3, 2048
    bl next_text
    cbz x0, .Lpa_done
    ADR x0, ytm_tmp_buf
    bl it_puts
.Lpa_done:
    mov w0, 0
    b .Lpa_ret
.Lpa_items:
    bl print_items
    mov w0, 0
.Lpa_ret:
    ldp x19, x20, [sp, 16]
    ldp x29, x30, [sp], 32
    ret


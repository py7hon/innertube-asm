; ytm.inc - WEB_REMIX InnerTube API in NASM: calls to music.youtube.com,
; anonymous or signed in via --cookie-file (SAPISIDHASH).
; Parsed output is a generic renderer scan: id <TAB> title <TAB> subtitle.

%define YM_RAW      1
%define YM_FILTER   2
%define YM_PARAMS   3
%define YM_COOKIE   4
%define YM_SELFTEST 5

%define YM_SEARCH   100
%define YM_SUGGEST  101
%define YM_HOME     102
%define YM_MOODS    103
%define YM_MOOD     104
%define YM_CHARTS   105
%define YM_NEW      106
%define YM_BROWSE   107
%define YM_ARTIST   108
%define YM_ALBUMPG  109
%define YM_PLAYLIST 110
%define YM_RADIO    111
%define YM_RELATED  112
%define YM_LYRICS   113
%define YM_CREDITS  114
%define YM_CONT     115
%define YM_LIBRARY  116
%define YM_HISTORY  117
%define YM_UPLOADS  118
%define YM_ACCOUNT  119
%define YM_LIKE     120
%define YM_DISLIKE  121
%define YM_UNLIKE   122
%define YM_SUB      123
%define YM_UNSUB    124
%define YM_CREATEPL 125
%define YM_DELETEPL 126
%define YM_ADDTO    127
%define YM_EDITPL   128

section .data
    ; option table: dq name, mode, nargs, auth_required
    yo_search   db "--search", 0
    yo_suggest  db "--suggest", 0
    yo_home     db "--home", 0
    yo_moods    db "--moods", 0
    yo_mood     db "--mood", 0
    yo_charts   db "--charts", 0
    yo_new      db "--new", 0
    yo_browse   db "--browse", 0
    yo_artist   db "--artist", 0
    yo_albumpg  db "--album-page", 0
    yo_playlist db "--playlist", 0
    yo_radio    db "--radio", 0
    yo_related  db "--related", 0
    yo_lyrics   db "--lyrics", 0
    yo_credits  db "--credits", 0
    yo_cont     db "--continuation", 0
    yo_library  db "--library", 0
    yo_history  db "--history", 0
    yo_uploads  db "--uploads", 0
    yo_account  db "--account", 0
    yo_like     db "--like", 0
    yo_dislike  db "--dislike", 0
    yo_unlike   db "--unlike", 0
    yo_sub      db "--subscribe", 0
    yo_unsub    db "--unsubscribe", 0
    yo_createpl db "--create-playlist", 0
    yo_deletepl db "--delete-playlist", 0
    yo_addto    db "--add-to", 0
    yo_editpl   db "--edit-playlist", 0
    yo_raw      db "--raw", 0
    yo_filter   db "--filter", 0
    yo_params   db "--params", 0
    yo_cookie   db "--cookie-file", 0
    yo_selftest db "--selftest", 0

    ytm_opt_table:
        dq yo_search,   YM_SEARCH,   1, 0
        dq yo_suggest,  YM_SUGGEST,  1, 0
        dq yo_home,     YM_HOME,     0, 0
        dq yo_moods,    YM_MOODS,    0, 0
        dq yo_mood,     YM_MOOD,     1, 0
        dq yo_charts,   YM_CHARTS,   0, 0
        dq yo_new,      YM_NEW,      0, 0
        dq yo_browse,   YM_BROWSE,   1, 0
        dq yo_artist,   YM_ARTIST,   1, 0
        dq yo_albumpg,  YM_ALBUMPG,  1, 0
        dq yo_playlist, YM_PLAYLIST, 1, 0
        dq yo_radio,    YM_RADIO,    1, 0
        dq yo_related,  YM_RELATED,  1, 0
        dq yo_lyrics,   YM_LYRICS,   1, 0
        dq yo_credits,  YM_CREDITS,  1, 0
        dq yo_cont,     YM_CONT,     2, 0
        dq yo_library,  YM_LIBRARY,  1, 1
        dq yo_history,  YM_HISTORY,  0, 1
        dq yo_uploads,  YM_UPLOADS,  0, 1
        dq yo_account,  YM_ACCOUNT,  0, 1
        dq yo_like,     YM_LIKE,     1, 1
        dq yo_dislike,  YM_DISLIKE,  1, 1
        dq yo_unlike,   YM_UNLIKE,   1, 1
        dq yo_sub,      YM_SUB,      1, 1
        dq yo_unsub,    YM_UNSUB,    1, 1
        dq yo_createpl, YM_CREATEPL, 1, 1
        dq yo_deletepl, YM_DELETEPL, 1, 1
        dq yo_addto,    YM_ADDTO,    2, 1
        dq yo_editpl,   YM_EDITPL,   2, 1
        dq yo_raw,      YM_RAW,      0, 0
        dq yo_filter,   YM_FILTER,   1, 0
        dq yo_params,   YM_PARAMS,   1, 0
        dq yo_cookie,   YM_COOKIE,   1, 0
        dq yo_selftest, YM_SELFTEST, 0, 0
        dq 0

    ; search filter params
    yf_songs     db "songs", 0
    yf_videos    db "videos", 0
    yf_albums    db "albums", 0
    yf_artists   db "artists", 0
    yf_playlists db "playlists", 0
    yf_community db "community", 0
    yf_podcasts  db "podcasts", 0
    yf_episodes  db "episodes", 0
    yp_songs     db "EgWKAQIIAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D", 0
    yp_videos    db "EgWKAQIQAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D", 0
    yp_albums    db "EgWKAQIYAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D", 0
    yp_artists   db "EgWKAQIgAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D", 0
    yp_playlists db "EgeKAQQoADgBahIQAxAEEAkQDhAKEAUQERAQEBU%3D", 0
    yp_community db "EgeKAQQoAEABahIQAxAEEAkQDhAKEAUQERAQEBU%3D", 0
    yp_podcasts  db "EgWKAQJQAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D", 0
    yp_episodes  db "EgWKAQJIAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D", 0
    ytm_filter_table:
        dq yf_songs, yp_songs
        dq yf_videos, yp_videos
        dq yf_albums, yp_albums
        dq yf_artists, yp_artists
        dq yf_playlists, yp_playlists
        dq yf_community, yp_community
        dq yf_podcasts, yp_podcasts
        dq yf_episodes, yp_episodes
        dq 0

    ; endpoints
    ye_search   db "search", 0
    ye_suggest  db "music/get_search_suggestions", 0
    ye_browse   db "browse", 0
    ye_next     db "next", 0
    ye_account  db "account/account_menu", 0
    ye_like     db "like/like", 0
    ye_dislike  db "like/dislike", 0
    ye_unlike   db "like/removelike", 0
    ye_sub      db "subscription/subscribe", 0
    ye_unsub    db "subscription/unsubscribe", 0
    ye_createpl db "playlist/create", 0
    ye_deletepl db "playlist/delete", 0
    ye_editpl   db "browse/edit_playlist", 0

    ; browse ids / fixed params
    yb_home     db "FEmusic_home", 0
    yb_moods    db "FEmusic_moods_and_genres", 0
    yb_moodcat  db "FEmusic_moods_and_genres_category", 0
    yb_charts   db "FEmusic_charts", 0
    yp_charts   db "sgYPRkVtdXNpY19leHBsb3Jl", 0
    yb_new      db "FEmusic_new_releases_albums", 0
    yb_history  db "FEmusic_history", 0
    yp_history  db "oggECgIIAQ%3D%3D", 0
    yb_uploads  db "FEmusic_library_privately_owned_tracks", 0
    yb_lib_songs db "FEmusic_liked_videos", 0
    yb_lib_artists db "FEmusic_library_corpus_artists", 0
    yb_lib_podcasts db "FEmusic_library_non_music_audio_list", 0
    ytok_lib_playlists db "4qmFsgIrEhdGRW11c2ljX2xpa2VkX3BsYXlsaXN0cxoQZ2dNR0tnUUlBQkFCb0FZQg%3D%3D", 0
    ytok_lib_albums    db "4qmFsgIoEhRGRW11c2ljX2xpa2VkX2FsYnVtcxoQZ2dNR0tnUUlBQkFCb0FZQg%3D%3D", 0
    yl_playlists db "playlists", 0
    yl_albums    db "albums", 0
    yl_artists   db "artists", 0
    yl_podcasts  db "podcasts", 0
    yl_songs     db "songs", 0

    y_url_pre   db "https://music.youtube.com/youtubei/v1/", 0
    y_url_post  db "?prettyPrint=false", 0
    y_origin    db "https://music.youtube.com", 0
    y_fallback_ver db "1.20261006.10.00", 0
    k_client_ver db '"INNERTUBE_CLIENT_VERSION":', 0

    ; context body pieces (tz fixed)
    yc_p1 db '{"context":{"client":{"clientName":"WEB_REMIX","clientVersion":"', 0
    yc_p2 db '","platform":"DESKTOP","originalUrl":"https://music.youtube.com","visitorData":"', 0
    yc_p3 db '","hl":"en","gl":"US","timeZone":"Asia/Jakarta","utcOffsetMinutes":420},"request":{"useSsl":true},"user":{"lockedSafetyMode":false}}', 0

    ; field prefixes
    yf_query   db ',"query":"', 0
    yf_input   db ',"input":"', 0
    yf_params  db ',"params":"', 0
    yf_browse  db ',"browseId":"', 0
    yf_video   db ',"videoId":"', 0
    yf_playlist db ',"playlistId":"', 0
    yf_cont    db ',"continuation":"', 0
    yf_title   db ',"title":"', 0
    y_quote    db '"', 0
    y_close    db '}', 0
    y_radio_params db ',"params":"wAEB8gECeAE%3D","enablePersistentPlaylistPanel":true,"isAudioOnly":true,"tunerSettingValue":"AUTOMIX_SETTING_NORMAL"', 0
    y_next_flags db ',"enablePersistentPlaylistPanel":true,"isAudioOnly":true', 0
    y_charts_form db ',"formData":{"selectedValues":["US"]}', 0
    y_target_pre db ',"target":{"videoId":"', 0
    y_target_post db '"}', 0
    y_chan_pre db ',"channelIds":["', 0
    y_chan_post db '"]', 0
    y_create_mid db '","description":"","privacyStatus":"PRIVATE"', 0
    y_videoids_pre db ',"videoIds":["', 0
    y_videoids_post db '"]', 0
    y_add_pre db ',"actions":[{"action":"ACTION_ADD_VIDEO","addedVideoId":"', 0
    y_add_post db '","dedupeOption":"DEDUPE_OPTION_DROP_DUPLICATE"}]', 0
    y_edit_pre db ',"actions":[{"action":"ACTION_SET_PLAYLIST_NAME","playlistName":"', 0
    y_edit_post db '"}]', 0
    y_rdammv   db "RDAMVM", 0
    y_mptc     db "MPTC", 0
    y_mply_pre db "MPLY", 0
    y_mptr_pre db "MPTR", 0
    y_vl       db "VL", 0
    y_mpsp     db "MPSP", 0

    ; headers
    yh_origin  db "Origin: https://music.youtube.com", 0
    yh_xorigin db "X-Origin: https://music.youtube.com", 0
    yh_referer db "Referer: https://music.youtube.com", 0
    yh_name67  db "67", 0
    yh_auth    db "Authorization: ", 0
    yh_authuser db "X-Goog-AuthUser: 0", 0
    y_cookie_pre db "Cookie:", 0

    ; SAPISID schemes
    ys_scheme1 db "SAPISIDHASH", 0
    ys_cookie1 db "SAPISID", 0
    ys_scheme2 db "SAPISID1PHASH", 0
    ys_cookie2 db "__Secure-1PAPISID", 0
    ys_scheme3 db "SAPISID3PHASH", 0
    ys_cookie3 db "__Secure-3PAPISID", 0
    ytm_sapisid_table:
        dq ys_scheme1, ys_cookie1
        dq ys_scheme2, ys_cookie2
        dq ys_scheme3, ys_cookie3
        dq 0

    ; renderer scanner keys: dq key, kind (1 item, 2 shelf, 3 chip/nav, 4 suggestion)
    yr_list    db '"musicResponsiveListItemRenderer":', 0
    yr_tworow  db '"musicTwoRowItemRenderer":', 0
    yr_navbtn  db '"musicNavigationButtonRenderer":', 0
    yr_panel   db '"playlistPanelVideoRenderer":', 0
    yr_chip    db '"chipCloudChipRenderer":', 0
    yr_shelf   db '"musicCarouselShelfRenderer":', 0
    yr_mshelf  db '"musicShelfRenderer":', 0
    yr_suggest db '"searchSuggestionRenderer":', 0
    yr_history db '"historySuggestionRenderer":', 0
    ytm_renderer_table:
        dq yr_list, 1
        dq yr_tworow, 1
        dq yr_navbtn, 3
        dq yr_panel, 1
        dq yr_chip, 3
        dq yr_shelf, 2
        dq yr_mshelf, 2
        dq yr_suggest, 4
        dq yr_history, 4
        dq 0

    yk_text     db '"text":"', 0
    yk_video    db '"videoId":', 0
    yk_browse   db '"browseId":', 0
    yk_playlist db '"playlistId":', 0
    yk_params   db '"params":', 0
    yk_menu     db '"menu":{', 0
    yk_mply     db '"browseId":"MPLY', 0
    yk_mptr     db '"browseId":"MPTR', 0
    yk_lyrics_shelf db '"musicDescriptionShelfRenderer":', 0
    yk_credits_sec db '"dismissableDialogContentSectionRenderer":', 0
    yk_account_name db '"accountName":', 0
    yk_channel_handle db '"channelHandle":', 0
    yk_status   db '"status":', 0
    yk_message  db '"message":', 0
    y_cont_keys:
        dq yck1, yck2, yck3, yck4, 0
    yck1 db '"nextContinuationData":{"continuation":', 0
    yck2 db '"nextRadioContinuationData":{"continuation":', 0
    yck3 db '"continuationCommand":{"token":', 0
    yck4 db '"continuations":[{"nextContinuationData":{"continuation":', 0

    y_fmt_item  db "%s", 9, "%s", 9, "%s", 10, 0
    y_fmt_shelf db "# %s", 10, 0
    y_fmt_cont  db "# continuation=%s", 10, 0
    y_fmt_two   db "%s", 9, "%s", 10, 0
    y_fmt_status db "status=%s", 10, 0
    y_fmt_sha   db "sha1(%s)=%s", 10, 0
    y_abc       db "abc", 0
    y_msg_auth  db "this mode needs --cookie-file <file> (cookie header value in a local file; do not paste cookies in chat)", 10, 0
    y_msg_cookie db "cannot read cookie file, or no SAPISID cookie in it", 10, 0
    y_msg_filter db "unknown --filter (songs|videos|albums|artists|playlists|community|podcasts|episodes)", 10, 0
    y_msg_library db "unknown --library (playlists|albums|artists|podcasts|songs)", 10, 0
    y_msg_no_lyrics db "no lyrics for this video", 10, 0
    y_msg_no_related db "no related page for this video", 10, 0
    y_msg_api_err db "API error: %s", 10, 0
    y_space     db " ", 0
    y_tab       db 9, 0

section .bss
    ytm_mode      resq 1
    ytm_auth      resq 1
    ytm_raw       resq 1
    ytm_arg1      resq 1
    ytm_arg2      resq 1
    ytm_arg3      resq 1
    ytm_filter_params resq 1
    ytm_params_arg resq 1
    ytm_cookie_file resq 1
    ytm_version_ptr resq 1
    ytm_version_buf resb 64
    ytm_url_buf   resb 512
    ytm_id_buf    resb 512
    ytm_cookie_buf resb 8192
    ytm_auth_buf  resb 1024
    ytm_sha_in    resb 1024
    ytm_sha_hex   resb 48
    ytm_sid_buf   resb 512
    ytm_ts_buf    resb 32
    ytm_item_id   resb 512
    ytm_title_buf resb 1024
    ytm_sub_buf   resb 2048
    ytm_last_id   resb 512
    ytm_last_title resb 1024
    ytm_tmp_buf   resb 2048
    ytm_cont_buf  resb 4096

section .text

; ytm_match_opt(rdi=name) -> rax mode or 0, rdx nargs, rcx auth
ytm_match_opt:
    PROLOGUE
    mov r12, rdi
    lea r13, [ytm_opt_table]
.loop:
    mov rax, [r13]
    test rax, rax
    jz .none
    mov rdi, r12
    mov rsi, rax
    call strcmp wrt ..plt
    test eax, eax
    jz .found
    add r13, 32
    jmp .loop
.found:
    mov rax, [r13 + 8]
    mov rdx, [r13 + 16]
    mov rcx, [r13 + 24]
    EPILOGUE
.none:
    xor eax, eax
    xor edx, edx
    xor ecx, ecx
    EPILOGUE

; ytm_apply_special(rdi=mode, rsi=arg) -> eax 0 ok / 2 usage
ytm_apply_special:
    PROLOGUE
    mov r12, rdi
    mov r13, rsi
    cmp r12, YM_RAW
    je .raw
    cmp r12, YM_PARAMS
    je .params
    cmp r12, YM_COOKIE
    je .cookie
    cmp r12, YM_FILTER
    je .filter
    xor eax, eax
    EPILOGUE
.raw:
    mov qword [ytm_raw], 1
    xor eax, eax
    EPILOGUE
.params:
    mov [ytm_params_arg], r13
    xor eax, eax
    EPILOGUE
.cookie:
    mov [ytm_cookie_file], r13
    xor eax, eax
    EPILOGUE
.filter:
    lea r14, [ytm_filter_table]
.floop:
    mov rax, [r14]
    test rax, rax
    jz .bad_filter
    mov rdi, r13
    mov rsi, rax
    call strcmp wrt ..plt
    test eax, eax
    jz .ffound
    add r14, 16
    jmp .floop
.ffound:
    mov rax, [r14 + 8]
    mov [ytm_filter_params], rax
    xor eax, eax
    EPILOGUE
.bad_filter:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [y_msg_filter]
    xor eax, eax
    call it_fprintf
    mov eax, 2
    EPILOGUE

; fmt_u64(rdi=value, rsi=out) -> rax length, NUL-terminated
fmt_u64:
    xor rcx, rcx            ; digits reversed on stack via tmp in r8.. use local buf
    mov rax, rdi
    lea r9, [ytm_tmp_buf]
    test rax, rax
    jnz .digits
    mov byte [r9], '0'
    inc rcx
    jmp .reverse
.digits:
    test rax, rax
    jz .reverse
    xor edx, edx
    mov r8, 10
    div r8
    add dl, '0'
    mov [r9 + rcx], dl
    inc rcx
    jmp .digits
.reverse:
    xor rdx, rdx
.rev_loop:
    cmp rdx, rcx
    jae .done
    mov rax, rcx
    dec rax
    sub rax, rdx
    mov al, [r9 + rax]
    mov [rsi + rdx], al
    inc rdx
    jmp .rev_loop
.done:
    mov byte [rsi + rcx], 0
    mov rax, rcx
    ret

; load_cookie -> eax 0 ok / 1 fail. Reads cookie header value from file.
load_cookie:
    PROLOGUE
    mov rdi, [ytm_cookie_file]
    lea rsi, [mode_rb]
    call fopen wrt ..plt
    test rax, rax
    jz .fail
    mov rbx, rax
    lea rdi, [ytm_cookie_buf]
    mov esi, 1
    mov edx, 8191
    mov rcx, rbx
    call fread wrt ..plt
    mov r12, rax
    mov rdi, rbx
    call fclose wrt ..plt
    cmp r12, 0
    jle .fail
    lea rax, [ytm_cookie_buf]
    mov byte [rax + r12], 0
    ; trim trailing whitespace/newlines
.trim:
    test r12, r12
    jz .fail
    lea rax, [ytm_cookie_buf]
    mov al, [rax + r12 - 1]
    cmp al, 32
    ja .trimmed
    dec r12
    lea rax, [ytm_cookie_buf]
    mov byte [rax + r12], 0
    jmp .trim
.trimmed:
    ; strip a leading "Cookie:" if the file holds a full header line
    lea rdi, [ytm_cookie_buf]
    lea rsi, [ytm_cookie_buf]
    add rsi, r12
    lea rdx, [y_cookie_pre]
    call starts_with
    test eax, eax
    jz .ok
    lea r12, [ytm_cookie_buf + 7]
.skip_sp:
    cmp byte [r12], ' '
    jne .shift
    inc r12
    jmp .skip_sp
.shift:
    lea rdi, [ytm_cookie_buf]
    mov rsi, r12
    call strcpy wrt ..plt
.ok:
    xor eax, eax
    EPILOGUE
.fail:
    mov eax, 1
    EPILOGUE

; cookie_value(rdi=name, rsi=out, rdx=cap) -> eax 1 found / 0
; Matches name at start or after ';'/' ', value up to ';' or end.
cookie_value:
    PROLOGUE
    mov r12, rdi            ; name
    mov r13, rsi            ; out
    mov [rbp-48], rdx       ; cap
    mov rdi, r12
    call strlen wrt ..plt
    mov r14, rax            ; name len
    lea r15, [ytm_cookie_buf]
.scan:
    cmp byte [r15], 0
    je .not_found
    ; boundary check
    lea rax, [ytm_cookie_buf]
    cmp r15, rax
    je .try
    mov al, [r15 - 1]
    cmp al, ';'
    je .try
    cmp al, ' '
    je .try
    jmp .next
.try:
    xor rcx, rcx
.cmp:
    cmp rcx, r14
    jae .cmp_done
    mov al, [r15 + rcx]
    cmp al, [r12 + rcx]
    jne .next
    inc rcx
    jmp .cmp
.cmp_done:
    cmp byte [r15 + r14], '='
    jne .next
    lea rbx, [r15 + r14 + 1]
    xor rcx, rcx
.copy:
    mov al, [rbx + rcx]
    test al, al
    jz .copied
    cmp al, ';'
    je .copied
    mov rdx, [rbp-48]
    dec rdx
    cmp rcx, rdx
    jae .copied
    mov [r13 + rcx], al
    inc rcx
    jmp .copy
.copied:
    mov byte [r13 + rcx], 0
    test rcx, rcx
    jz .not_found
    mov eax, 1
    EPILOGUE
.next:
    inc r15
    jmp .scan
.not_found:
    mov byte [r13], 0
    xor eax, eax
    EPILOGUE

; build_auth -> eax 0 ok / 1 no SAPISID. Fills ytm_auth_buf.
build_auth:
    PROLOGUE
    mov byte [ytm_auth_buf], 0
    xor edi, edi
    call time wrt ..plt
    mov rdi, rax
    lea rsi, [ytm_ts_buf]
    call fmt_u64
    lea r12, [ytm_sapisid_table]
    xor r15, r15            ; any part?
.loop:
    mov rax, [r12]
    test rax, rax
    jz .done
    mov rdi, [r12 + 8]
    lea rsi, [ytm_sid_buf]
    mov edx, 512
    call cookie_value
    test eax, eax
    jz .next
    ; sha input: "<ts> <sid> https://music.youtube.com"
    lea rdi, [ytm_sha_in]
    lea rsi, [ytm_ts_buf]
    call strcpy wrt ..plt
    lea rdi, [ytm_sha_in]
    lea rsi, [y_space]
    call strcat wrt ..plt
    lea rdi, [ytm_sha_in]
    lea rsi, [ytm_sid_buf]
    call strcat wrt ..plt
    lea rdi, [ytm_sha_in]
    lea rsi, [y_space]
    call strcat wrt ..plt
    lea rdi, [ytm_sha_in]
    lea rsi, [y_origin]
    call strcat wrt ..plt
    lea rdi, [ytm_sha_in]
    call strlen wrt ..plt
    mov rsi, rax
    lea rdi, [ytm_sha_in]
    lea rdx, [ytm_sha_hex]
    call sha1_hex
    ; append "SCHEME ts_hex " to auth buf
    test r15, r15
    jz .no_lead
    lea rdi, [ytm_auth_buf]
    lea rsi, [y_space]
    call strcat wrt ..plt
.no_lead:
    lea rdi, [ytm_auth_buf]
    mov rsi, [r12]
    call strcat wrt ..plt
    lea rdi, [ytm_auth_buf]
    lea rsi, [y_space]
    call strcat wrt ..plt
    lea rdi, [ytm_auth_buf]
    lea rsi, [ytm_ts_buf]
    call strcat wrt ..plt
    lea rdi, [ytm_auth_buf]
    lea rsi, [y_underscore]
    call strcat wrt ..plt
    lea rdi, [ytm_auth_buf]
    lea rsi, [ytm_sha_hex]
    call strcat wrt ..plt
    mov r15, 1
.next:
    add r12, 16
    jmp .loop
.done:
    test r15, r15
    jz .fail
    xor eax, eax
    EPILOGUE
.fail:
    mov eax, 1
    EPILOGUE

section .data
    y_underscore db "_", 0
section .text

; ensure_web: visitorData + client version, from cache or music.youtube.com.
ensure_web:
    PROLOGUE
    lea rax, [y_fallback_ver]
    mov [ytm_version_ptr], rax
    lea rdi, [version_file]
    lea rsi, [ytm_version_buf]
    mov edx, 64
    call load_cache_file
    test eax, eax
    jnz .ver_missing
    lea rax, [ytm_version_buf]
    mov [ytm_version_ptr], rax
    mov qword [rbp-48], 1   ; have version
    jmp .visitor
.ver_missing:
    mov qword [rbp-48], 0
.visitor:
    mov rax, [visitor_ptr]
    cmp byte [rax], 0
    jne .have_visitor
    call load_visitor_cache
    test eax, eax
    jz .have_visitor
    mov qword [rbp-56], 0
    jmp .maybe_fetch
.have_visitor:
    mov qword [rbp-56], 1
.maybe_fetch:
    cmp qword [rbp-48], 0
    je .fetch
    cmp qword [rbp-56], 0
    je .fetch
    EPILOGUE
.fetch:
    xor edi, edi
    lea rsi, [h_ua]
    lea rdx, [ua_chrome]
    call set_header
    mov edi, 1
    lea rsi, [h_cookie]
    cmp qword [ytm_cookie_file], 0
    je .consent
    lea rdx, [ytm_cookie_buf]
    jmp .set_cookie
.consent:
    lea rdx, [s_consent]
.set_cookie:
    call set_header
    mov edi, 2
    call term_headers
    lea rdi, [url_music]
    xor esi, esi
    xor edx, edx
    lea rcx, [hdr_ptrs]
    call http_request
    test eax, eax
    jnz .done
    cmp qword [http_status], 200
    jne .done
    cmp qword [rbp-56], 0
    jne .version
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [k_visitor_page]
    lea rcx, [visitor_buf]
    mov r8, 1024
    call extract_string_field
    cmp rax, 0
    jle .version
    lea rax, [visitor_buf]
    mov [visitor_ptr], rax
    call save_visitor_cache
.version:
    cmp qword [rbp-48], 0
    jne .done
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [k_client_ver]
    lea rcx, [ytm_version_buf]
    mov r8, 64
    call extract_string_field
    cmp rax, 0
    jle .done
    lea rax, [ytm_version_buf]
    mov [ytm_version_ptr], rax
    lea rdi, [version_file]
    lea rsi, [ytm_version_buf]
    call save_cache_file
.done:
    EPILOGUE

; append_context: reset body, write context object (body left open).
append_context:
    PROLOGUE
    mov qword [too_long], 0
    mov qword [body_len], 0
    mov byte [body_buf], 0
    lea rdi, [yc_p1]
    call append_body
    mov rdi, [ytm_version_ptr]
    call append_body_escaped
    lea rdi, [yc_p2]
    call append_body
    mov rdi, [visitor_ptr]
    call append_body_escaped
    lea rdi, [yc_p3]
    call append_body
    EPILOGUE

; append_field(rdi=prefix like ',"query":"', rsi=value)
append_field:
    PROLOGUE
    mov r12, rsi
    call append_body
    mov rdi, r12
    call append_body_escaped
    lea rdi, [y_quote]
    call append_body
    EPILOGUE

; ytm_call(rdi=endpoint) -> eax 0 ok / 4 http error. Body already built
; (context + fields, still open); closes it and POSTs like call_once.
ytm_call:
    PROLOGUE
    mov r12, rdi
    lea rdi, [y_close]
    call append_body
    ; url
    lea rdi, [ytm_url_buf]
    lea rsi, [y_url_pre]
    call strcpy wrt ..plt
    lea rdi, [ytm_url_buf]
    mov rsi, r12
    call strcat wrt ..plt
    lea rdi, [ytm_url_buf]
    lea rsi, [y_url_post]
    call strcat wrt ..plt
    ; headers
    xor edi, edi
    lea rsi, [h_ua]
    lea rdx, [ua_chrome]
    call set_header
    mov edi, 1
    lea rsi, [yh_origin]
    xor edx, edx
    call set_header
    mov edi, 2
    lea rsi, [yh_xorigin]
    xor edx, edx
    call set_header
    mov edi, 3
    lea rsi, [yh_referer]
    xor edx, edx
    call set_header
    mov edi, 4
    lea rsi, [h_name]
    lea rdx, [yh_name67]
    call set_header
    mov edi, 5
    lea rsi, [h_version]
    mov rdx, [ytm_version_ptr]
    call set_header
    mov edi, 6
    lea rsi, [h_ct]
    xor edx, edx
    call set_header
    mov r13, 7              ; next header index
    mov rax, [visitor_ptr]
    cmp byte [rax], 0
    je .cookie
    mov rdi, r13
    lea rsi, [h_visitor]
    mov rdx, [visitor_ptr]
    call set_header
    inc r13
.cookie:
    mov rdi, r13
    lea rsi, [h_cookie]
    cmp qword [ytm_cookie_file], 0
    je .consent
    lea rdx, [ytm_cookie_buf]
    jmp .set_cookie
.consent:
    lea rdx, [s_consent]
.set_cookie:
    call set_header
    inc r13
    cmp qword [ytm_cookie_file], 0
    je .term
    mov rdi, r13
    lea rsi, [yh_auth]
    lea rdx, [ytm_auth_buf]
    call set_header
    inc r13
    mov rdi, r13
    lea rsi, [yh_authuser]
    xor edx, edx
    call set_header
    inc r13
.term:
    mov rdi, r13
    call term_headers
    cmp qword [too_long], 0
    jne .too_long
    lea rdi, [ytm_url_buf]
    lea rsi, [body_buf]
    mov rdx, [body_len]
    lea rcx, [hdr_ptrs]
    call http_request
    mov edi, eax
    call report_http
    test eax, eax
    jz .ok
    ; surface the API error message when there is one
    cmp qword [resp_buf], 0
    je .fail
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [yk_message]
    lea rcx, [ytm_tmp_buf]
    mov r8, 2048
    call extract_string_field
    cmp rax, 0
    jle .fail
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [y_msg_api_err]
    lea rdx, [ytm_tmp_buf]
    xor eax, eax
    call it_fprintf
.fail:
    mov eax, 4
    EPILOGUE
.ok:
    xor eax, eax
    EPILOGUE
.too_long:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_too_long]
    xor eax, eax
    call it_fprintf
    mov eax, 2
    EPILOGUE

; read_json_string(rdi=ptr at opening quote, rsi=end, rdx=out, rcx=cap)
;   -> rax ptr after closing quote, or 0. Unescapes incl. \uXXXX -> UTF-8
;   (with surrogate pairs).
read_json_string:
    PROLOGUE
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
    mov [rbp-48], rcx       ; cap
    xor r14, r14            ; out len
    inc r12                 ; skip opening quote
.loop:
    cmp r12, r13
    jae .eof
    mov al, [r12]
    cmp al, '"'
    je .done
    cmp al, '\'
    je .escape
    call .emit_al
    inc r12
    jmp .loop
.emit_al:                   ; al -> out if room (clobbers rdx)
    mov rdx, [rbp-48]
    dec rdx
    cmp r14, rdx
    jae .emit_ret
    mov [rbx + r14], al
    inc r14
.emit_ret:
    ret
.escape:
    inc r12
    cmp r12, r13
    jae .eof
    mov al, [r12]
    cmp al, 'u'
    je .unicode
    cmp al, 'n'
    je .esc_n
    cmp al, 'r'
    je .esc_r
    cmp al, 't'
    je .esc_t
    cmp al, 'b'
    je .esc_b
    cmp al, 'f'
    je .esc_f
    jmp .emit_esc
.esc_n:
    mov al, 10
    jmp .emit_esc
.esc_r:
    mov al, 13
    jmp .emit_esc
.esc_t:
    mov al, 9
    jmp .emit_esc
.esc_b:
    mov al, 8
    jmp .emit_esc
.esc_f:
    mov al, 12
.emit_esc:
    call .emit_al
    inc r12
    jmp .loop
.unicode:
    ; r12 at 'u'; parse 4 hex -> r15 codepoint
    xor r15, r15
    mov rcx, 1
.uloop:
    cmp rcx, 5
    jae .udone
    lea rax, [r12 + rcx]
    cmp rax, r13
    jae .udone
    mov al, [r12 + rcx]
    call hexval
    cmp al, 0xFF
    je .udone
    shl r15, 4
    movzx rax, al
    or r15, rax
    inc rcx
    jmp .uloop
.udone:
    add r12, 5              ; past uXXXX
    ; surrogate pair?
    mov rax, r15
    and rax, 0xFC00
    cmp rax, 0xD800
    jne .encode
    lea rax, [r12 + 6]
    cmp rax, r13
    ja .encode
    cmp byte [r12], '\'
    jne .encode
    cmp byte [r12 + 1], 'u'
    jne .encode
    xor rdx, rdx            ; low surrogate
    mov rcx, 2
.sloop:
    cmp rcx, 6
    jae .sdone
    mov al, [r12 + rcx]
    call hexval
    cmp al, 0xFF
    je .encode
    shl rdx, 4
    movzx rax, al
    or rdx, rax
    inc rcx
    jmp .sloop
.sdone:
    mov rax, rdx
    and rax, 0xFC00
    cmp rax, 0xDC00
    jne .encode
    add r12, 6
    mov rax, r15
    and rax, 0x3FF
    shl rax, 10
    and rdx, 0x3FF
    or rax, rdx
    add rax, 0x10000
    mov r15, rax
.encode:
    cmp r15, 0x80
    jb .enc1
    cmp r15, 0x800
    jb .enc2
    cmp r15, 0x10000
    jb .enc3
    mov rax, r15
    shr rax, 18
    or al, 0xF0
    call .emit_al
    mov rax, r15
    shr rax, 12
    and al, 0x3F
    or al, 0x80
    call .emit_al
    jmp .enc_tail2
.enc3:
    mov rax, r15
    shr rax, 12
    or al, 0xE0
    call .emit_al
.enc_tail2:
    mov rax, r15
    shr rax, 6
    and al, 0x3F
    or al, 0x80
    call .emit_al
    jmp .enc_tail1
.enc2:
    mov rax, r15
    shr rax, 6
    or al, 0xC0
    call .emit_al
.enc_tail1:
    mov rax, r15
    and al, 0x3F
    or al, 0x80
    call .emit_al
    jmp .loop
.enc1:
    mov rax, r15
    call .emit_al
    jmp .loop
.done:
    mov byte [rbx + r14], 0
    lea rax, [r12 + 1]
    EPILOGUE
.eof:
    mov byte [rbx + r14], 0
    xor eax, eax
    EPILOGUE

; next_text(rdi=start, rsi=end, rdx=out, rcx=cap) -> rax ptr after the
;   "text":"..." value, or 0 if none.
next_text:
    PROLOGUE
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    lea rdx, [yk_text]
    call find_sub
    test rax, rax
    jz .none
    mov r15, rax
    add r15, 7              ; past "text":
.skip:
    cmp r15, r12
    jae .none
    cmp byte [r15], ' '
    je .skip1
    cmp byte [r15], '"'
    je .read
    jmp .none
.skip1:
    inc r15
    jmp .skip
.read:
    mov rdi, r15
    mov rsi, r12
    mov rdx, r13
    mov rcx, r14
    call read_json_string
    EPILOGUE
.none:
    xor eax, eax
    EPILOGUE

; find_next_renderer(rdi=cursor, rsi=end) -> rax ptr or 0, rdx kind
find_next_renderer:
    PROLOGUE
    mov r12, rdi
    mov r13, rsi
    xor r14, r14            ; best ptr
    xor r15, r15            ; best kind
    lea rbx, [ytm_renderer_table]
.loop:
    mov rax, [rbx]
    test rax, rax
    jz .done
    mov rdi, r12
    mov rsi, r13
    mov rdx, rax
    call find_sub
    test rax, rax
    jz .next
    test r14, r14
    jz .take
    cmp rax, r14
    jae .next
.take:
    mov r14, rax
    mov r15, [rbx + 8]
.next:
    add rbx, 16
    jmp .loop
.done:
    mov rax, r14
    mov rdx, r15
    EPILOGUE

; print_items: generic renderer scan of resp_buf.
print_items:
    PROLOGUE
    mov r12, [resp_buf]     ; cursor
    mov r13, r12
    add r13, [resp_len]     ; end
    mov byte [ytm_last_id], 0
    mov byte [ytm_last_title], 0
    xor r15, r15            ; printed count
.loop:
    cmp r15, 300
    jae .done
    mov rdi, r12
    mov rsi, r13
    call find_next_renderer
    test rax, rax
    jz .done
    mov rbx, rax            ; item start
    mov [rbp-48], rdx       ; kind
    ; window end = next renderer or item+16384 or end
    lea rdi, [rbx + 1]
    mov rsi, r13
    call find_next_renderer
    test rax, rax
    jnz .have_next
    mov rax, r13
.have_next:
    lea rcx, [rbx + 16384]
    cmp rax, rcx
    jbe .win_ok
    mov rax, rcx
.win_ok:
    cmp rax, r13
    jbe .win_ok2
    mov rax, r13
.win_ok2:
    mov [rbp-56], rax       ; window end
    mov r12, rax            ; cursor = window end (next search from here;
                            ; nested items inside window are part of this one)
    cmp qword [rbp-48], 2
    je .shelf
    ; ---- id: params for chip/nav, else videoId/browseId/playlistId
    mov byte [ytm_item_id], 0
    cmp qword [rbp-48], 3
    jne .id_video
    mov rdi, rbx
    mov rsi, [rbp-56]
    lea rdx, [yk_params]
    lea rcx, [ytm_item_id]
    mov r8, 512
    call extract_string_field
    cmp rax, 0
    jg .have_id
.id_video:
    mov rdi, rbx
    mov rsi, [rbp-56]
    lea rdx, [yk_video]
    lea rcx, [ytm_item_id]
    mov r8, 512
    call extract_string_field
    cmp rax, 0
    jg .have_id
    ; last browseId in window = the item's own navigationEndpoint
    ; (subtitle artist links come earlier)
    mov [rbp-80], rbx
.browse_loop:
    mov rdi, [rbp-80]
    mov rsi, [rbp-56]
    lea rdx, [yk_browse]
    lea rcx, [ytm_tmp_buf]
    mov r8, 2048
    call extract_string_field
    cmp rax, 0
    jle .browse_done
    lea rdi, [ytm_item_id]
    lea rsi, [ytm_tmp_buf]
    call strcpy wrt ..plt
    mov rdi, [rbp-80]
    mov rsi, [rbp-56]
    lea rdx, [yk_browse]
    call find_sub
    test rax, rax
    jz .browse_done
    lea rax, [rax + 1]
    mov [rbp-80], rax
    jmp .browse_loop
.browse_done:
    cmp byte [ytm_item_id], 0
    jne .have_id
    mov rdi, rbx
    mov rsi, [rbp-56]
    lea rdx, [yk_playlist]
    lea rcx, [ytm_item_id]
    mov r8, 512
    call extract_string_field
    cmp rax, 0
    jg .have_id
    cmp qword [rbp-48], 3
    jne .have_id
    mov rdi, rbx
    mov rsi, [rbp-56]
    lea rdx, [yk_params]
    lea rcx, [ytm_item_id]
    mov r8, 512
    call extract_string_field
.have_id:
    ; ---- text window capped at "menu":{
    mov rax, [rbp-56]
    mov [rbp-64], rax       ; text end
    mov rdi, rbx
    mov rsi, [rbp-56]
    lea rdx, [yk_menu]
    call find_sub
    test rax, rax
    jz .texts
    cmp rax, rbx
    jbe .texts
    mov [rbp-64], rax
.texts:
    ; title = first text run
    mov rdi, rbx
    mov rsi, [rbp-64]
    lea rdx, [ytm_title_buf]
    mov rcx, 1024
    call next_text
    test rax, rax
    jz .loop
    cmp byte [ytm_title_buf], 0
    je .loop
    mov [rbp-72], rax       ; text cursor
    mov byte [ytm_sub_buf], 0
    xor r14, r14            ; subtitle runs collected
.sub_loop:
    cmp r14, 8
    jae .print
    mov rdi, [rbp-72]
    mov rsi, [rbp-64]
    lea rdx, [ytm_tmp_buf]
    mov rcx, 2048
    call next_text
    test rax, rax
    jz .print
    mov [rbp-72], rax
    cmp byte [ytm_tmp_buf], 0
    je .sub_loop
    lea rdi, [ytm_tmp_buf]
    lea rsi, [ytm_title_buf]
    call strcmp wrt ..plt
    test eax, eax
    jz .sub_loop
    cmp byte [ytm_sub_buf], 0
    je .sub_add
    lea rdi, [ytm_sub_buf]
    lea rsi, [y_space]
    call strcat wrt ..plt
.sub_add:
    ; append if room (sub cap 2048, tmp up to 2047: check lengths)
    lea rdi, [ytm_sub_buf]
    call strlen wrt ..plt
    mov rcx, rax
    lea rdi, [ytm_tmp_buf]
    call strlen wrt ..plt
    add rax, rcx
    cmp rax, 2000
    ja .print
    lea rdi, [ytm_sub_buf]
    lea rsi, [ytm_tmp_buf]
    call strcat wrt ..plt
    inc r14
    jmp .sub_loop
.print:
    cmp qword [rbp-48], 4
    jne .dedupe
    lea rdi, [ytm_title_buf]
    call strlen wrt ..plt
    cmp rax, 900
    ja .dedupe
    lea rdi, [ytm_title_buf]
    lea rsi, [ytm_sub_buf]
    call strcat wrt ..plt
    mov byte [ytm_sub_buf], 0
.dedupe:
    ; dedupe consecutive id+title
    lea rdi, [ytm_item_id]
    lea rsi, [ytm_last_id]
    call strcmp wrt ..plt
    test eax, eax
    jnz .do_print
    lea rdi, [ytm_title_buf]
    lea rsi, [ytm_last_title]
    call strcmp wrt ..plt
    test eax, eax
    jz .loop
.do_print:
    lea rdi, [ytm_last_id]
    lea rsi, [ytm_item_id]
    call strcpy wrt ..plt
    lea rdi, [ytm_last_title]
    lea rsi, [ytm_title_buf]
    call strcpy wrt ..plt
    lea rdi, [y_fmt_item]
    lea rsi, [ytm_item_id]
    lea rdx, [ytm_title_buf]
    lea rcx, [ytm_sub_buf]
    xor eax, eax
    call it_printf
    inc r15
    jmp .loop
.shelf:
    mov rdi, rbx
    mov rsi, [rbp-56]
    lea rdx, [ytm_title_buf]
    mov rcx, 1024
    call next_text
    test rax, rax
    jz .loop
    cmp byte [ytm_title_buf], 0
    je .loop
    lea rdi, [ytm_title_buf]
    lea rsi, [ytm_last_title]
    call strcmp wrt ..plt
    test eax, eax
    jz .loop
    lea rdi, [ytm_last_title]
    lea rsi, [ytm_title_buf]
    call strcpy wrt ..plt
    mov byte [ytm_last_id], 0
    lea rdi, [y_fmt_shelf]
    lea rsi, [ytm_title_buf]
    xor eax, eax
    call it_printf
    jmp .loop
.done:
    ; continuation token, if any
    lea r12, [y_cont_keys]
.cont_loop:
    mov rax, [r12]
    test rax, rax
    jz .ret
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    mov rdx, rax
    lea rcx, [ytm_cont_buf]
    mov r8, 4096
    call extract_string_field
    cmp rax, 0
    jg .cont_found
    add r12, 8
    jmp .cont_loop
.cont_found:
    lea rdi, [y_fmt_cont]
    lea rsi, [ytm_cont_buf]
    xor eax, eax
    call it_printf
.ret:
    EPILOGUE

; print_raw_resp
print_raw_resp:
    PROLOGUE
    mov rdi, [resp_buf]
    mov esi, 1
    mov rdx, [resp_len]
    mov rcx, [rel stdout wrt ..gotpc]
    mov rcx, [rcx]
    call it_fwrite
    lea rdi, [empty_str]
    call it_puts
    EPILOGUE

; print_status: write modes - status field or OK
print_status:
    PROLOGUE
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [yk_status]
    lea rcx, [ytm_tmp_buf]
    mov r8, 2048
    call extract_string_field
    cmp rax, 0
    jle .ok_only
    lea rdi, [y_fmt_status]
    lea rsi, [ytm_tmp_buf]
    xor eax, eax
    call it_printf
    EPILOGUE
.ok_only:
    lea rdi, [s_ok]
    call it_puts
    EPILOGUE

; browse_call(rdi=browseId, rsi=params or 0) -> eax
browse_call:
    PROLOGUE
    mov r12, rdi
    mov r13, rsi
    call append_context
    lea rdi, [yf_browse]
    mov rsi, r12
    call append_field
    test r13, r13
    jz .go
    cmp byte [r13], 0
    je .go
    lea rdi, [yf_params]
    mov rsi, r13
    call append_field
.go:
    lea rdi, [ye_browse]
    call ytm_call
    EPILOGUE

; output_items_or_raw -> eax 0
output_items_or_raw:
    PROLOGUE
    cmp qword [ytm_raw], 0
    jne .raw
    call print_items
    xor eax, eax
    EPILOGUE
.raw:
    call print_raw_resp
    xor eax, eax
    EPILOGUE

; ytm_run -> eax exit code
ytm_run:
    PROLOGUE
    cmp qword [ytm_mode], YM_SELFTEST
    je .selftest
    cmp qword [ytm_auth], 0
    je .cookie_maybe
    cmp qword [ytm_cookie_file], 0
    jne .cookie_maybe
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [y_msg_auth]
    xor eax, eax
    call it_fprintf
    mov eax, 2
    EPILOGUE
.cookie_maybe:
    cmp qword [ytm_cookie_file], 0
    je .web
    call load_cookie
    test eax, eax
    jnz .cookie_bad
    call build_auth
    test eax, eax
    jnz .cookie_bad
.web:
    mov rax, [ytm_mode]
    cmp rax, YM_PLAYLIST
    je .check_len
    cmp rax, YM_RADIO
    je .check_len
    cmp rax, YM_CREDITS
    je .check_len
    cmp rax, YM_CONT            ; endpoint name goes into ytm_url_buf
    jne .len_ok
.check_len:
    mov rdi, [ytm_arg1]
    call strlen wrt ..plt
    cmp rax, 400
    ja .arg_too_long
.len_ok:
    call ensure_web
    mov rax, [ytm_mode]
    cmp rax, YM_SEARCH
    je .m_search
    cmp rax, YM_SUGGEST
    je .m_suggest
    cmp rax, YM_HOME
    je .m_home
    cmp rax, YM_MOODS
    je .m_moods
    cmp rax, YM_MOOD
    je .m_mood
    cmp rax, YM_CHARTS
    je .m_charts
    cmp rax, YM_NEW
    je .m_new
    cmp rax, YM_BROWSE
    je .m_browse
    cmp rax, YM_ARTIST
    je .m_browse_arg
    cmp rax, YM_ALBUMPG
    je .m_browse_arg
    cmp rax, YM_PLAYLIST
    je .m_playlist
    cmp rax, YM_RADIO
    je .m_radio
    cmp rax, YM_RELATED
    je .m_related
    cmp rax, YM_LYRICS
    je .m_lyrics
    cmp rax, YM_CREDITS
    je .m_credits
    cmp rax, YM_CONT
    je .m_cont
    cmp rax, YM_LIBRARY
    je .m_library
    cmp rax, YM_HISTORY
    je .m_history
    cmp rax, YM_UPLOADS
    je .m_uploads
    cmp rax, YM_ACCOUNT
    je .m_account
    cmp rax, YM_LIKE
    je .m_like
    cmp rax, YM_DISLIKE
    je .m_dislike
    cmp rax, YM_UNLIKE
    je .m_unlike
    cmp rax, YM_SUB
    je .m_sub
    cmp rax, YM_UNSUB
    je .m_unsub
    cmp rax, YM_CREATEPL
    je .m_createpl
    cmp rax, YM_DELETEPL
    je .m_deletepl
    cmp rax, YM_ADDTO
    je .m_addto
    cmp rax, YM_EDITPL
    je .m_editpl
    mov eax, 2
    EPILOGUE

.arg_too_long:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [msg_too_long]
    xor eax, eax
    call it_fprintf
    mov eax, 2
    EPILOGUE

.cookie_bad:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [y_msg_cookie]
    xor eax, eax
    call it_fprintf
    mov eax, 2
    EPILOGUE

.selftest:
    lea rdi, [y_abc]
    mov esi, 3
    lea rdx, [ytm_sha_hex]
    call sha1_hex
    lea rdi, [y_fmt_sha]
    lea rsi, [y_abc]
    lea rdx, [ytm_sha_hex]
    xor eax, eax
    call it_printf
    lea rdi, [empty_str]
    xor esi, esi
    lea rdx, [ytm_sha_hex]
    call sha1_hex
    lea rdi, [y_fmt_sha]
    lea rsi, [empty_str]
    lea rdx, [ytm_sha_hex]
    xor eax, eax
    call it_printf
    xor eax, eax
    EPILOGUE

.m_search:
    call append_context
    lea rdi, [yf_query]
    mov rsi, [ytm_arg1]
    call append_field
    mov rax, [ytm_filter_params]
    test rax, rax
    jnz .search_params
    mov rax, [ytm_params_arg]
    test rax, rax
    jz .search_go
.search_params:
    lea rdi, [yf_params]
    mov rsi, rax
    call append_field
.search_go:
    lea rdi, [ye_search]
    call ytm_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_suggest:
    call append_context
    lea rdi, [yf_input]
    mov rsi, [ytm_arg1]
    call append_field
    lea rdi, [ye_suggest]
    call ytm_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_home:
    lea rdi, [yb_home]
    mov rsi, [ytm_params_arg]
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_moods:
    lea rdi, [yb_moods]
    xor esi, esi
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_mood:
    lea rdi, [yb_moodcat]
    mov rsi, [ytm_arg1]
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_charts:
    call append_context
    lea rdi, [yf_browse]
    lea rsi, [yb_charts]
    call append_field
    lea rdi, [yf_params]
    lea rsi, [yp_charts]
    call append_field
    lea rdi, [y_charts_form]
    call append_body
    lea rdi, [ye_browse]
    call ytm_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_new:
    lea rdi, [yb_new]
    xor esi, esi
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_browse:
    mov rdi, [ytm_arg1]
    mov rsi, [ytm_params_arg]
    test rsi, rsi
    jnz .browse_go
    mov rsi, [id_ptr]
.browse_go:
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_browse_arg:
    mov rdi, [ytm_arg1]
    xor esi, esi
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_playlist:
    ; VL<id> unless MPSP show or already VL
    mov r12, [ytm_arg1]
    mov rdi, r12
    lea rsi, [r12 + 64]
    lea rdx, [y_mpsp]
    call starts_with
    test eax, eax
    jnz .pl_plain
    mov rdi, r12
    lea rsi, [r12 + 64]
    lea rdx, [y_vl]
    call starts_with
    test eax, eax
    jnz .pl_plain
    lea rdi, [ytm_id_buf]
    lea rsi, [y_vl]
    call strcpy wrt ..plt
    lea rdi, [ytm_id_buf]
    mov rsi, r12
    call strcat wrt ..plt
    lea rdi, [ytm_id_buf]
    jmp .pl_go
.pl_plain:
    mov rdi, r12
.pl_go:
    xor esi, esi
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_radio:
    lea rdi, [ytm_id_buf]
    lea rsi, [y_rdammv]
    call strcpy wrt ..plt
    lea rdi, [ytm_id_buf]
    mov rsi, [ytm_arg1]
    call strcat wrt ..plt
    call append_context
    lea rdi, [yf_playlist]
    lea rsi, [ytm_id_buf]
    call append_field
    lea rdi, [y_radio_params]
    call append_body
    lea rdi, [ye_next]
    call ytm_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

; next {videoId} then find a tab browseId with prefix key in r12
.next_tab:
    PROLOGUE
    call append_context
    lea rdi, [yf_video]
    mov rsi, [ytm_arg1]
    call append_field
    lea rdi, [ye_next]
    call ytm_call
    EPILOGUE

.m_related:
    lea r12, [yk_mptr]
    call .next_tab
    test eax, eax
    jnz .ret
    cmp qword [ytm_raw], 0
    jne .raw_ret
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [yk_mptr]
    lea rcx, [ytm_tmp_buf]
    mov r8, 512
    call extract_string_field
    cmp rax, 0
    jg .related_go
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [y_msg_no_related]
    xor eax, eax
    call it_fprintf
    mov eax, 3
    EPILOGUE
.related_go:
    lea rdi, [ytm_id_buf]
    lea rsi, [y_mptr_pre]
    call strcpy wrt ..plt
    lea rdi, [ytm_id_buf]
    lea rsi, [ytm_tmp_buf]
    call strcat wrt ..plt
    lea rdi, [ytm_id_buf]
    xor esi, esi
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_lyrics:
    call .next_tab
    test eax, eax
    jnz .ret
    cmp qword [ytm_raw], 0
    jne .raw_ret
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [yk_mply]
    lea rcx, [ytm_tmp_buf]
    mov r8, 512
    call extract_string_field
    cmp rax, 0
    jg .lyrics_go
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [y_msg_no_lyrics]
    xor eax, eax
    call it_fprintf
    mov eax, 3
    EPILOGUE
.lyrics_go:
    lea rdi, [ytm_id_buf]
    lea rsi, [y_mply_pre]
    call strcpy wrt ..plt
    lea rdi, [ytm_id_buf]
    lea rsi, [ytm_tmp_buf]
    call strcat wrt ..plt
    lea rdi, [ytm_id_buf]
    xor esi, esi
    call browse_call
    test eax, eax
    jnz .ret
    call print_lyrics
    EPILOGUE

.m_credits:
    lea rdi, [ytm_id_buf]
    lea rsi, [y_mptc]
    call strcpy wrt ..plt
    lea rdi, [ytm_id_buf]
    mov rsi, [ytm_arg1]
    call strcat wrt ..plt
    lea rdi, [ytm_id_buf]
    xor esi, esi
    call browse_call
    test eax, eax
    jnz .ret
    cmp qword [ytm_raw], 0
    jne .raw_ret
    call print_credits
    EPILOGUE

.m_cont:
    call append_context
    lea rdi, [yf_cont]
    mov rsi, [ytm_arg2]
    call append_field
    mov rdi, [ytm_arg1]
    lea rsi, [ye_next]
    call strcmp wrt ..plt
    test eax, eax
    jnz .cont_go
    lea rdi, [y_next_flags]
    call append_body
.cont_go:
    mov rdi, [ytm_arg1]
    call ytm_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_library:
    mov rdi, [ytm_arg1]
    lea rsi, [yl_playlists]
    call strcmp wrt ..plt
    test eax, eax
    jz .lib_playlists
    mov rdi, [ytm_arg1]
    lea rsi, [yl_albums]
    call strcmp wrt ..plt
    test eax, eax
    jz .lib_albums
    mov rdi, [ytm_arg1]
    lea rsi, [yl_artists]
    call strcmp wrt ..plt
    test eax, eax
    jz .lib_artists
    mov rdi, [ytm_arg1]
    lea rsi, [yl_podcasts]
    call strcmp wrt ..plt
    test eax, eax
    jz .lib_podcasts
    mov rdi, [ytm_arg1]
    lea rsi, [yl_songs]
    call strcmp wrt ..plt
    test eax, eax
    jz .lib_songs
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [y_msg_library]
    xor eax, eax
    call it_fprintf
    mov eax, 2
    EPILOGUE
.lib_playlists:
    lea rax, [ytok_lib_playlists]
    jmp .lib_cont
.lib_albums:
    lea rax, [ytok_lib_albums]
.lib_cont:
    mov r12, rax
    call append_context
    lea rdi, [yf_cont]
    mov rsi, r12
    call append_field
    lea rdi, [ye_browse]
    call ytm_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE
.lib_artists:
    lea rdi, [yb_lib_artists]
    jmp .lib_browse
.lib_podcasts:
    lea rdi, [yb_lib_podcasts]
    jmp .lib_browse
.lib_songs:
    lea rdi, [yb_lib_songs]
.lib_browse:
    xor esi, esi
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_history:
    lea rdi, [yb_history]
    lea rsi, [yp_history]
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_uploads:
    lea rdi, [yb_uploads]
    xor esi, esi
    call browse_call
    test eax, eax
    jnz .ret
    call output_items_or_raw
    EPILOGUE

.m_account:
    call append_context
    lea rdi, [ye_account]
    call ytm_call
    test eax, eax
    jnz .ret
    cmp qword [ytm_raw], 0
    jne .raw_ret
    call print_account
    EPILOGUE

.m_like:
    lea r12, [ye_like]
    jmp .target_call
.m_dislike:
    lea r12, [ye_dislike]
    jmp .target_call
.m_unlike:
    lea r12, [ye_unlike]
.target_call:
    call append_context
    lea rdi, [y_target_pre]
    call append_body
    mov rdi, [ytm_arg1]
    call append_body_escaped
    lea rdi, [y_target_post]
    call append_body
    mov rdi, r12
    call ytm_call
    test eax, eax
    jnz .ret
    call print_status
    xor eax, eax
    EPILOGUE

.m_sub:
    lea r12, [ye_sub]
    jmp .chan_call
.m_unsub:
    lea r12, [ye_unsub]
.chan_call:
    call append_context
    lea rdi, [y_chan_pre]
    call append_body
    mov rdi, [ytm_arg1]
    call append_body_escaped
    lea rdi, [y_chan_post]
    call append_body
    mov rdi, r12
    call ytm_call
    test eax, eax
    jnz .ret
    call print_status
    xor eax, eax
    EPILOGUE

.m_createpl:
    call append_context
    lea rdi, [yf_title]
    call append_body
    mov rdi, [ytm_arg1]
    call append_body_escaped
    lea rdi, [y_create_mid]
    call append_body
    mov rax, [id_ptr]
    mov [ytm_arg2], rax
    cmp qword [ytm_arg2], 0
    je .create_go
    lea rdi, [y_videoids_pre]
    call append_body
    mov rdi, [ytm_arg2]
    call append_body_escaped
    lea rdi, [y_videoids_post]
    call append_body
.create_go:
    lea rdi, [ye_createpl]
    call ytm_call
    test eax, eax
    jnz .ret
    cmp qword [ytm_raw], 0
    jne .raw_ret
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [yk_playlist]
    lea rcx, [ytm_id_buf]
    mov r8, 512
    call extract_string_field
    cmp rax, 0
    jle .create_status
    lea rdi, [ytm_id_buf]
    call it_puts
    xor eax, eax
    EPILOGUE
.create_status:
    call print_status
    xor eax, eax
    EPILOGUE

.m_deletepl:
    call append_context
    lea rdi, [yf_playlist]
    mov rsi, [ytm_arg1]
    call append_field
    lea rdi, [ye_deletepl]
    call ytm_call
    test eax, eax
    jnz .ret
    call print_status
    xor eax, eax
    EPILOGUE

.m_addto:
    call append_context
    lea rdi, [yf_playlist]
    mov rsi, [ytm_arg1]
    call append_field
    lea rdi, [y_add_pre]
    call append_body
    mov rdi, [ytm_arg2]
    call append_body_escaped
    lea rdi, [y_add_post]
    call append_body
    lea rdi, [ye_editpl]
    call ytm_call
    test eax, eax
    jnz .ret
    call print_status
    xor eax, eax
    EPILOGUE

.m_editpl:
    call append_context
    lea rdi, [yf_playlist]
    mov rsi, [ytm_arg1]
    call append_field
    lea rdi, [y_edit_pre]
    call append_body
    mov rdi, [ytm_arg2]
    call append_body_escaped
    lea rdi, [y_edit_post]
    call append_body
    lea rdi, [ye_editpl]
    call ytm_call
    test eax, eax
    jnz .ret
    call print_status
    xor eax, eax
    EPILOGUE

.raw_ret:
    call print_raw_resp
    xor eax, eax
    EPILOGUE
.ret:
    EPILOGUE

; print_lyrics -> eax 0/3. resp = lyrics browse page.
print_lyrics:
    PROLOGUE
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [yk_lyrics_shelf]
    call find_sub
    test rax, rax
    jz .none
    mov r12, rax
    mov r13, [resp_buf]
    add r13, [resp_len]
    ; stop at a second description shelf (the source footer)
    lea rdi, [r12 + 1]
    mov rsi, r13
    lea rdx, [yk_lyrics_shelf]
    call find_sub
    test rax, rax
    jz .loop
    mov r13, rax
.loop:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [ytm_tmp_buf]
    mov rcx, 2048
    call next_text
    test rax, rax
    jz .done
    mov r12, rax
    lea rdi, [fmt_str_nl]
    lea rsi, [ytm_tmp_buf]
    xor eax, eax
    call it_printf
    jmp .loop
.done:
    xor eax, eax
    EPILOGUE
.none:
    mov rdi, [rel stderr wrt ..gotpc]
    mov rdi, [rdi]
    lea rsi, [y_msg_no_lyrics]
    xor eax, eax
    call it_fprintf
    mov eax, 3
    EPILOGUE

; print_credits -> eax 0. resp = MPTC browse page.
print_credits:
    PROLOGUE
    mov r12, [resp_buf]
    mov r13, r12
    add r13, [resp_len]
.loop:
    mov rdi, r12
    mov rsi, r13
    lea rdx, [yk_credits_sec]
    call find_sub
    test rax, rax
    jz .done
    mov rbx, rax
    lea r12, [rbx + 1]
    ; window: next section or +4096
    mov rdi, r12
    mov rsi, r13
    lea rdx, [yk_credits_sec]
    call find_sub
    test rax, rax
    jnz .win
    mov rax, r13
.win:
    lea rcx, [rbx + 4096]
    cmp rax, rcx
    jbe .win2
    mov rax, rcx
.win2:
    mov [rbp-48], rax
    mov rdi, rbx
    mov rsi, rax
    lea rdx, [ytm_title_buf]
    mov rcx, 1024
    call next_text
    test rax, rax
    jz .loop
    mov rdi, rax
    mov rsi, [rbp-48]
    lea rdx, [ytm_sub_buf]
    mov rcx, 2048
    call next_text
    test rax, rax
    jz .loop
    ; flatten newlines in names to ", "
    lea rdi, [ytm_sub_buf]
    xor rcx, rcx
.flat:
    mov al, [rdi + rcx]
    test al, al
    jz .print
    cmp al, 10
    jne .flat_next
    mov byte [rdi + rcx], ','
.flat_next:
    inc rcx
    jmp .flat
.print:
    lea rdi, [y_fmt_two]
    lea rsi, [ytm_title_buf]
    lea rdx, [ytm_sub_buf]
    xor eax, eax
    call it_printf
    jmp .loop
.done:
    xor eax, eax
    EPILOGUE

; print_account -> eax 0
print_account:
    PROLOGUE
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [yk_account_name]
    call find_sub
    test rax, rax
    jz .items
    mov rdi, rax
    mov rsi, [resp_buf]
    add rsi, [resp_len]
    lea rdx, [ytm_title_buf]
    mov rcx, 1024
    call next_text
    test rax, rax
    jz .items
    lea rdi, [ytm_title_buf]
    call it_puts
    mov rdi, [resp_buf]
    mov rsi, rdi
    add rsi, [resp_len]
    lea rdx, [yk_channel_handle]
    call find_sub
    test rax, rax
    jz .done
    mov rdi, rax
    mov rsi, [resp_buf]
    add rsi, [resp_len]
    lea rdx, [ytm_tmp_buf]
    mov rcx, 2048
    call next_text
    test rax, rax
    jz .done
    lea rdi, [ytm_tmp_buf]
    call it_puts
.done:
    xor eax, eax
    EPILOGUE
.items:
    call print_items
    xor eax, eax
    EPILOGUE

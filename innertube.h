/* innertube.h - C ABI for innertube-asm (GPL-3.0).
 *
 * Link against innertube.dll (Windows, imports only KERNEL32.dll) or
 * libinnertube.so (Linux, needs libcurl), or load at runtime with
 * LoadLibrary/GetProcAddress resp. dlopen/dlsym.
 *
 * Not thread-safe: the client keeps state in globals. One call at a time.
 */
#ifndef INNERTUBE_H
#define INNERTUBE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Run one feature in-process and capture everything it would print
 * (stdout and stderr) into out[0..cap), always NUL-terminated when
 * cap >= 2. Returns bytes written (>= 0) on success, or the negative
 * CLI exit code on failure (-2 usage/auth, -3 refused/no stream,
 * -4 HTTP/transport); the error text is still in out.
 *
 * mode (arg1 / arg2):
 *   "search"          query / filter: songs|videos|albums|artists|
 *                     playlists|community|podcasts|episodes (or NULL)
 *   "suggest"         input / -
 *   "home"            - / chip params (or NULL)
 *   "moods"           - / -
 *   "mood"            params / -
 *   "charts", "new"   - / -
 *   "browse"          browseId / params (or NULL)
 *   "artist"          channelId / params (or NULL)
 *   "album-page"      browseId / params (or NULL)
 *   "playlist"        playlistId / params (or NULL)
 *   "radio"           videoId / -
 *   "related"         videoId / -
 *   "lyrics"          videoId / -
 *   "credits"         videoId / -
 *   "continuation"    endpoint / token
 *   "player"          videoId / -        (best audio, itag/size/url)
 *   "player-aac"      videoId / -
 *   "player-opus"     videoId / -
 *   "player-ios"      videoId / -
 *   "player-url"      videoId / -        (stream URL only)
 *   "video"           videoId / max height as text (NULL = 720)
 *   "hls"             videoId / -        (segment start_ms<TAB>url lines)
 *   "album"           playlistId / -     (raw /next JSON)
 *   -- authenticated (cookie_file required) --
 *   "library"         playlists|albums|artists|podcasts|songs / -
 *   "history", "uploads", "account"      - / -
 *   "like", "dislike", "unlike"          videoId / -
 *   "subscribe", "unsubscribe"           channelId / -
 *   "create-playlist" title / videoId (or NULL); prints new playlist id
 *   "delete-playlist" playlistId / -
 *   "add-to"          playlistId / videoId
 *   "edit-playlist"   playlistId / new title
 *
 * Parsed list output is one item per line: id<TAB>title<TAB>subtitle,
 * with "# <shelf>" headers and a trailing "# continuation=<token>"
 * line when more pages exist.
 *
 * cookie_file: path to a local file containing the Cookie header value
 * of a signed-in music.youtube.com session, or NULL/"" for anonymous.
 * Keep it private; never commit it.
 */
int64_t it_call(const char *mode, const char *arg1, const char *arg2,
                const char *cookie_file, char *out, uint64_t cap);

/* Pick a stream from a player response JSON already in memory.
 * mode: 0 = best (Opus 251 -> AAC 140 -> 139), 1 = AAC only.
 * Returns the selected itag (> 0), -1 if none, -3 if refused.
 * The stream URL is written to url_out[0..cap), NUL-terminated. */
int it_pick_audio(const char *json, uint64_t len, int mode,
                  char *url_out, uint64_t cap);

/* Pick the tallest H.264 MP4 up to max_h. Returns 0 on success,
 * -1 if none, -3 if refused. URL written like it_pick_audio. */
int it_pick_video(const char *json, uint64_t len, uint64_t max_h,
                  char *url_out, uint64_t cap);

#ifdef __cplusplus
}
#endif

#endif /* INNERTUBE_H */

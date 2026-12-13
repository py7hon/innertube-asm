// win32_runtime.s - Windows ARM64 platform layer for innertube-asm.
// Pure KERNEL32 runtime (zero CRT/UCRT): provides the libc names the
// portable core modules call directly, so the core links unchanged.
// GNU as syntax for clang --target=aarch64-pc-windows-msvc (COFF).
// AAPCS64 == Windows ARM64 ABI: args x0-x7, stack args at [sp], no
// shadow space, x18 reserved (never touched), sp 16-byte aligned at bl.
// Imports (see kernel32.def): SetConsoleOutputCP GetStdHandle
// GetProcessHeap GetCommandLineA ExitProcess HeapAlloc HeapReAlloc
// HeapFree WriteFile ReadFile CreateFileA CloseHandle SetFilePointerEx
// GetSystemTimeAsFileTime.
// Externs from core: main (main.s), sink_active/sink_append (ffi.s).

    .text

// ------------------------------------------------------------------
// Data: it_stdout/it_stderr/it_stdin are u64 pointer variables whose VALUES are
// the std handles; core loads [it_stdout] and passes it as the stream.
// ------------------------------------------------------------------
    .data
    .align 3
    .globl it_stdout
    .globl it_stderr
    .globl it_stdin
it_stdout: .quad 0
it_stderr: .quad 0
it_stdin:  .quad 0
winrt_heap: .quad 0

    .section .rdata,"dr"
winrt_nl:       .asciz "\n"
winrt_null_str: .asciz "(null)"
winrt_nil_str:  .asciz "(nil)"
winrt_nan_str:  .asciz "nan"
winrt_inf_str:  .asciz "inf"
winrt_err_fmt:  .asciz "WinHTTP error %llu"

    .bss
    .align 4
winrt_fmt_buf:    .skip 65536        // printf/fprintf staging (x86: 16K)
winrt_argv_ptrs:  .skip 64*8
winrt_cmdline_buf:.skip 4096
winrt_err_buf:    .skip 64

    .text

// ------------------------------------------------------------------
// ensure_init: lazy one-time init (heap + std handles). DllMain and
// mainCRTStartup call it up front; libc entry points call it too so
// exports work even if the entry point was bypassed. Single-threaded
// assumption matches the x86 runtime / it_call sink design.
// ------------------------------------------------------------------
ensure_init:
    adrp x9, winrt_heap
    add  x9, x9, :lo12:winrt_heap
    ldr  x10, [x9]
    cbnz x10, .Linit_done
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    str  x19, [sp, #16]
    bl   GetProcessHeap
    adrp x9, winrt_heap
    add  x9, x9, :lo12:winrt_heap
    str  x0, [x9]
    mov  w0, #-10                    // STD_INPUT_HANDLE
    bl   GetStdHandle
    adrp x9, it_stdin
    add  x9, x9, :lo12:it_stdin
    str  x0, [x9]
    mov  w0, #-11                    // STD_OUTPUT_HANDLE
    bl   GetStdHandle
    adrp x9, it_stdout
    add  x9, x9, :lo12:it_stdout
    str  x0, [x9]
    mov  w0, #-12                    // STD_ERROR_HANDLE
    bl   GetStdHandle
    adrp x9, it_stderr
    add  x9, x9, :lo12:it_stderr
    str  x0, [x9]
    ldr  x19, [sp, #16]
    ldp  x29, x30, [sp], #32
.Linit_done:
    ret

// ------------------------------------------------------------------
// Entry points
// ------------------------------------------------------------------
    .globl mainCRTStartup
mainCRTStartup:
    stp  x29, x30, [sp, #-16]!
    mov  x29, sp
    bl   ensure_init
    mov  w0, #65001                  // CP_UTF8
    bl   SetConsoleOutputCP
    bl   GetCommandLineA
    bl   parse_cmdline               // x0 = argc, argv_ptrs filled
    adrp x1, winrt_argv_ptrs
    add  x1, x1, :lo12:winrt_argv_ptrs
    bl   main
    bl   ExitProcess                 // x0 = exit code, never returns
    brk  #0

    .globl DllMain
    .globl DllMainCRTStartup
DllMain:
DllMainCRTStartup:
    // x0=hinst, x1=reason, x2=reserved -> TRUE
    cmp  w1, #1                      // DLL_PROCESS_ATTACH
    b.ne .Ldll_ok
    stp  x29, x30, [sp, #-16]!
    mov  x29, sp
    bl   ensure_init
    ldp  x29, x30, [sp], #16
.Ldll_ok:
    mov  w0, #1
    ret

// parse_cmdline(x0=cmdline) -> x0=argc; fills winrt_argv_ptrs/buf.
// Mirrors x86: whitespace split, double-quote toggles grouping (quotes
// stripped, no backslash handling), max 63 args, 4096-byte buffer.
parse_cmdline:
    adrp x1, winrt_cmdline_buf       // out cursor base
    add  x1, x1, :lo12:winrt_cmdline_buf
    adrp x2, winrt_argv_ptrs
    add  x2, x2, :lo12:winrt_argv_ptrs
    mov  x3, #0                      // argc
    mov  x4, #0                      // out idx
.Lpc_skip_ws:
    ldrb w5, [x0]
    cbz  w5, .Lpc_done
    cmp  w5, #' '
    b.eq .Lpc_ws1
    cmp  w5, #9
    b.ne .Lpc_arg_start
.Lpc_ws1:
    add  x0, x0, #1
    b    .Lpc_skip_ws
.Lpc_arg_start:
    cmp  x3, #63
    b.hs .Lpc_done
    add  x6, x1, x4
    str  x6, [x2, x3, lsl #3]
    add  x3, x3, #1
    mov  w7, #0                      // in_quote
.Lpc_arg_loop:
    ldrb w5, [x0]
    cbz  w5, .Lpc_arg_end
    cbnz w7, .Lpc_in_q
    cmp  w5, #' '
    b.eq .Lpc_arg_end
    cmp  w5, #9
    b.eq .Lpc_arg_end
    cmp  w5, #'"'
    b.eq .Lpc_toggle_q
    b    .Lpc_put
.Lpc_in_q:
    cmp  w5, #'"'
    b.eq .Lpc_toggle_q
.Lpc_put:
    cmp  x4, #4094
    b.hs .Lpc_next_ch
    strb w5, [x1, x4]
    add  x4, x4, #1
.Lpc_next_ch:
    add  x0, x0, #1
    b    .Lpc_arg_loop
.Lpc_toggle_q:
    eor  w7, w7, #1
    add  x0, x0, #1
    b    .Lpc_arg_loop
.Lpc_arg_end:
    strb wzr, [x1, x4]
    add  x4, x4, #1
    ldrb w5, [x0]
    cbz  w5, .Lpc_done
    add  x0, x0, #1
    b    .Lpc_skip_ws
.Lpc_done:
    str  xzr, [x2, x3, lsl #3]
    mov  x0, x3
    ret

// ------------------------------------------------------------------
// String / memory primitives
// ------------------------------------------------------------------
    .globl strlen
strlen:
    mov  x9, x0
    and  x10, x0, #7
    cbz  x10, .Lstrlen_aligned
.Lstrlen_head:                       // byte-step to 8-byte alignment
    ldrb w11, [x9], #1
    cbz  w11, .Lstrlen_found_head
    tst  x9, #7
    b.ne .Lstrlen_head
.Lstrlen_aligned:
    mov  x12, #0x0101
    movk x12, #0x0101, lsl #16
    movk x12, #0x0101, lsl #32
    movk x12, #0x0101, lsl #48       // 0x0101010101010101
    mov  x13, #0x8080
    movk x13, #0x8080, lsl #16
    movk x13, #0x8080, lsl #32
    movk x13, #0x8080, lsl #48       // 0x8080808080808080
.Lstrlen_loop:                       // aligned loads: never cross page
    ldr  x10, [x9]
    sub  x11, x10, x12
    bic  x11, x11, x10
    and  x11, x11, x13
    cbnz x11, .Lstrlen_scan
    add  x9, x9, #8
    b    .Lstrlen_loop
.Lstrlen_scan:
    ldrb w11, [x9]
    cbz  w11, .Lstrlen_done
    add  x9, x9, #1
    b    .Lstrlen_scan
.Lstrlen_found_head:
    sub  x9, x9, #1
.Lstrlen_done:
    sub  x0, x9, x0
    ret

    .globl strcmp
strcmp:
.Lstrcmp_loop:
    ldrb w9, [x0], #1
    ldrb w10, [x1], #1
    cmp  w9, w10
    b.ne .Lstrcmp_diff
    cbnz w9, .Lstrcmp_loop
    mov  w0, #0
    ret
.Lstrcmp_diff:
    sub  w0, w9, w10
    ret

    .globl strcpy
strcpy:
    mov  x9, x0
.Lstrcpy_loop:
    ldrb w10, [x1], #1
    strb w10, [x9], #1
    cbnz w10, .Lstrcpy_loop
    ret                              // x0 = dst

    .globl strcat
strcat:
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    mov  x19, x0
    mov  x20, x1
    bl   strlen
    add  x0, x19, x0
    mov  x1, x20
    bl   strcpy
    mov  x0, x19
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #32
    ret

    .globl memcpy
memcpy:
    mov  x9, x0                      // dst cursor
    mov  x10, x1                     // src cursor
    mov  x11, x2                     // remaining
    cmp  x11, #16
    b.lo .Lmemcpy_small
.Lmemcpy_loop:
    ldr  q0, [x10], #16
    str  q0, [x9], #16
    sub  x11, x11, #16
    cmp  x11, #16
    b.hs .Lmemcpy_loop
    cbz  x11, .Lmemcpy_done
    // overlapping final 16 bytes (within bounds since n >= 16)
    add  x10, x1, x2
    sub  x10, x10, #16
    add  x9, x0, x2
    sub  x9, x9, #16
    ldr  q0, [x10]
    str  q0, [x9]
.Lmemcpy_done:
    ret                              // x0 = dst
.Lmemcpy_small:
    cbz  x11, .Lmemcpy_done
.Lmemcpy_byte:
    ldrb w12, [x10], #1
    strb w12, [x9], #1
    sub  x11, x11, #1
    cbnz x11, .Lmemcpy_byte
    ret

    .globl memset
memset:
    mov  x9, x0
    mov  x11, x2
    dup  v0.16b, w1
    cmp  x11, #16
    b.lo .Lmemset_small
.Lmemset_loop:
    str  q0, [x9], #16
    sub  x11, x11, #16
    cmp  x11, #16
    b.hs .Lmemset_loop
    cbz  x11, .Lmemset_done
    add  x9, x0, x2
    sub  x9, x9, #16
    str  q0, [x9]
.Lmemset_done:
    ret                              // x0 = dst
.Lmemset_small:
    cbz  x11, .Lmemset_done
.Lmemset_byte:
    strb w1, [x9], #1
    sub  x11, x11, #1
    cbnz x11, .Lmemset_byte
    ret

    .globl memcmp
memcmp:
    mov  x9, #0
.Lmemcmp_loop:
    cmp  x9, x2
    b.hs .Lmemcmp_eq
    ldrb w10, [x0, x9]
    ldrb w11, [x1, x9]
    cmp  w10, w11
    b.ne .Lmemcmp_diff
    add  x9, x9, #1
    b    .Lmemcmp_loop
.Lmemcmp_diff:
    sub  w0, w10, w11
    ret
.Lmemcmp_eq:
    mov  w0, #0
    ret

// ------------------------------------------------------------------
// Heap (ProcessHeap)
// ------------------------------------------------------------------
    .globl malloc
malloc:
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    str  x19, [sp, #16]
    mov  x19, x0
    bl   ensure_init
    cmp  x19, #1
    csel x2, x19, xzr, hs            // size, min 1 below
    cmp  x19, #0
    b.ne .Lmalloc_go
    mov  x2, #1
.Lmalloc_go:
    adrp x0, winrt_heap
    add  x0, x0, :lo12:winrt_heap
    ldr  x0, [x0]
    mov  w1, #0                      // flags
    bl   HeapAlloc
    ldr  x19, [sp, #16]
    ldp  x29, x30, [sp], #32
    ret

    .globl realloc
realloc:
    cbz  x0, .Lrealloc_malloc
    stp  x29, x30, [sp, #-48]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    mov  x19, x0
    mov  x20, x1
    bl   ensure_init
    adrp x0, winrt_heap
    add  x0, x0, :lo12:winrt_heap
    ldr  x0, [x0]
    mov  w1, #0
    mov  x2, x19
    mov  x3, x20
    cmp  x3, #0
    b.ne .Lrealloc_go
    mov  x3, #1
.Lrealloc_go:
    bl   HeapReAlloc
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #48
    ret
.Lrealloc_malloc:
    mov  x0, x1
    b    malloc

    .globl free
free:
    cbz  x0, .Lfree_done
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    str  x19, [sp, #16]
    mov  x19, x0
    bl   ensure_init
    adrp x0, winrt_heap
    add  x0, x0, :lo12:winrt_heap
    ldr  x0, [x0]
    mov  w1, #0
    mov  x2, x19
    bl   HeapFree
    ldr  x19, [sp, #16]
    ldp  x29, x30, [sp], #32
.Lfree_done:
    ret

// ------------------------------------------------------------------
// Output sink: while ffi.s sink is active, it_stdout/it_stderr writes are
// captured via sink_append; file handles always go to WriteFile.
// (Same rule as x86 w_fwrite.) stream values are the std handles.
// ------------------------------------------------------------------
// write_stream(x0=stream, x1=ptr, x2=len) -> x0 bytes written
write_stream:
    stp  x29, x30, [sp, #-64]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    stp  x21, x22, [sp, #32]
    mov  x19, x0                     // stream
    mov  x20, x1                     // ptr
    mov  x21, x2                     // len
    mov  x22, #0                     // written
    adrp x9, sink_active
    add  x9, x9, :lo12:sink_active
    ldr  x9, [x9]
    cbz  x9, .Lws_file
    adrp x9, it_stdout
    add  x9, x9, :lo12:it_stdout
    ldr  x9, [x9]
    cmp  x19, x9
    b.eq .Lws_sink
    adrp x9, it_stderr
    add  x9, x9, :lo12:it_stderr
    ldr  x9, [x9]
    cmp  x19, x9
    b.ne .Lws_file
.Lws_sink:
    mov  x0, x20
    mov  x1, x21
    bl   sink_append
    mov  x0, x21
    b    .Lws_out
.Lws_file:
    cmp  x22, x21
    b.hs .Lws_file_done
    sub  x9, x21, x22                // remaining
    mov  x10, #0x40000000            // chunk cap 1 GiB per WriteFile
    cmp  x9, x10
    csel x9, x9, x10, lo
    mov  x0, x19
    add  x1, x20, x22
    mov  w2, w9
    add  x3, sp, #48                 // &bytesWritten (dword)
    str  wzr, [sp, #48]
    mov  x4, #0                      // lpOverlapped
    bl   WriteFile
    cbz  w0, .Lws_file_done
    ldr  w9, [sp, #48]
    cbz  w9, .Lws_file_done
    add  x22, x22, x9
    b    .Lws_file
.Lws_file_done:
    mov  x0, x22
.Lws_out:
    ldp  x21, x22, [sp, #32]
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #64
    ret

    .globl fwrite
fwrite:
    // x0=ptr x1=size x2=nmemb x3=stream -> items written
    stp  x29, x30, [sp, #-64]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    stp  x21, x22, [sp, #32]
    mov  x19, x1                     // size
    mov  x20, x0                     // ptr
    mul  x21, x1, x2                 // total bytes
    mov  x22, x3                     // stream
    bl   ensure_init
    mov  x0, x22
    mov  x1, x20
    mov  x2, x21
    bl   write_stream
    cbz  x19, .Lfwrite_zero
    udiv x0, x0, x19
    b    .Lfwrite_out
.Lfwrite_zero:
    mov  x0, #0
.Lfwrite_out:
    ldp  x21, x22, [sp, #32]
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #64
    ret

    .globl puts
puts:
    stp  x29, x30, [sp, #-48]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    mov  x19, x0
    bl   ensure_init
    mov  x0, x19
    bl   strlen
    mov  x20, x0
    adrp x0, it_stdout
    add  x0, x0, :lo12:it_stdout
    ldr  x0, [x0]
    mov  x1, x19
    mov  x2, x20
    bl   write_stream
    adrp x0, it_stdout
    add  x0, x0, :lo12:it_stdout
    ldr  x0, [x0]
    adrp x1, winrt_nl
    add  x1, x1, :lo12:winrt_nl
    mov  x2, #1
    bl   write_stream
    mov  w0, #0
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #48
    ret

// ------------------------------------------------------------------
// Files: stream == Win32 HANDLE. fopen modes: r/w/a with optional '+'
// ('b' ignored; everything is binary). Returns 0 on failure.
// ------------------------------------------------------------------
    .globl fopen
fopen:
    stp  x29, x30, [sp, #-64]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    stp  x21, x22, [sp, #32]
    mov  x19, x0                     // path
    mov  x20, x1                     // mode
    bl   ensure_init
    ldrb w9, [x20]
    mov  w21, #0                     // access
    mov  w22, #0                     // disposition
    cmp  w9, #'r'
    b.eq .Lfopen_r
    cmp  w9, #'w'
    b.eq .Lfopen_w
    cmp  w9, #'a'
    b.eq .Lfopen_a
    mov  x0, #0
    b    .Lfopen_out
.Lfopen_r:
    mov  w21, #0x80000000            // GENERIC_READ
    mov  w22, #3                     // OPEN_EXISTING
    b    .Lfopen_plus
.Lfopen_w:
    mov  w21, #0x40000000            // GENERIC_WRITE
    mov  w22, #2                     // CREATE_ALWAYS
    b    .Lfopen_plus
.Lfopen_a:
    mov  w21, #0x40000000
    mov  w22, #4                     // OPEN_ALWAYS
.Lfopen_plus:
    mov  x9, x20
.Lfopen_scan:
    ldrb w10, [x9], #1
    cbz  w10, .Lfopen_create
    cmp  w10, #'+'
    b.ne .Lfopen_scan
    mov  w10, #0xC0000000            // GENERIC_READ|GENERIC_WRITE
    orr  w21, w21, w10
    b    .Lfopen_scan
.Lfopen_create:
    // Outgoing stack args (5th..7th) in a fresh 32-byte area.
    sub  sp, sp, #32
    str  x22, [sp, #0]               // dwCreationDisposition
    mov  x9, #0x80
    str  x9, [sp, #8]                // dwFlagsAndAttributes
    str  xzr, [sp, #16]              // hTemplateFile
    mov  x0, x19
    mov  w1, w21
    mov  w2, #1
    mov  x3, #0
    bl   CreateFileA
    add  sp, sp, #32
    cmn  x0, #1                      // INVALID_HANDLE_VALUE?
    b.ne .Lfopen_check_append
    mov  x0, #0
    b    .Lfopen_out
.Lfopen_check_append:
    ldrb w9, [x20]
    cmp  w9, #'a'
    b.ne .Lfopen_out
    mov  x19, x0                     // handle (path no longer needed)
    mov  x1, #0
    mov  x2, #0
    mov  w3, #2                      // FILE_END
    bl   SetFilePointerEx
    mov  x0, x19
.Lfopen_out:
    ldp  x21, x22, [sp, #32]
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #64
    ret

    .globl fclose
fclose:
    stp  x29, x30, [sp, #-16]!
    mov  x29, sp
    bl   CloseHandle
    cmp  w0, #0
    cset w0, eq                      // 0 ok, 1 on failure (EOF-ish: -1)
    neg  w0, w0                      // -> 0 or -1
    ldp  x29, x30, [sp], #16
    ret

    .globl fread
fread:
    // x0=ptr x1=size x2=nmemb x3=stream -> items read
    stp  x29, x30, [sp, #-80]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    stp  x21, x22, [sp, #32]
    str  x23, [sp, #48]
    mov  x19, x0                     // ptr
    mov  x20, x1                     // size
    mul  x21, x1, x2                 // total
    mov  x22, x3                     // stream
    mov  x23, #0                     // got
.Lfread_loop:
    cmp  x23, x21
    b.hs .Lfread_done
    sub  x9, x21, x23
    mov  x10, #0x40000000
    cmp  x9, x10
    csel x9, x9, x10, lo
    mov  x0, x22
    add  x1, x19, x23
    mov  w2, w9
    add  x3, sp, #64                 // &bytesRead
    str  wzr, [sp, #64]
    mov  x4, #0
    bl   ReadFile
    cbz  w0, .Lfread_done
    ldr  w9, [sp, #64]
    cbz  w9, .Lfread_done
    add  x23, x23, x9
    b    .Lfread_loop
.Lfread_done:
    cbz  x20, .Lfread_zero
    udiv x0, x23, x20
    b    .Lfread_out
.Lfread_zero:
    mov  x0, #0
.Lfread_out:
    ldr  x23, [sp, #48]
    ldp  x21, x22, [sp, #32]
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #80
    ret

    .globl fseek
fseek:
    // x0=stream x1=offset(i64) x2=whence (0/1/2 == FILE_BEGIN/CUR/END)
    stp  x29, x30, [sp, #-16]!
    mov  x29, sp
    mov  w3, w2
    mov  x2, #0                      // lpNewFilePointer = NULL
    bl   SetFilePointerEx
    cmp  w0, #0
    cset w0, eq
    neg  w0, w0                      // 0 ok / -1 fail
    ldp  x29, x30, [sp], #16
    ret

    .globl ftell
ftell:
    stp  x29, x30, [sp, #-32]!
    mov  x29, sp
    mov  x1, #0
    add  x2, sp, #16                 // &pos
    str  xzr, [sp, #16]
    mov  w3, #1                      // FILE_CURRENT
    bl   SetFilePointerEx
    cbz  w0, .Lftell_fail
    ldr  x0, [sp, #16]
    b    .Lftell_out
.Lftell_fail:
    mov  x0, #-1
.Lftell_out:
    ldp  x29, x30, [sp], #32
    ret

    .globl rewind
rewind:
    stp  x29, x30, [sp, #-16]!
    mov  x29, sp
    mov  x1, #0
    mov  x2, #0
    bl   fseek
    ldp  x29, x30, [sp], #16
    ret

    .globl fgets
fgets:
    // x0=buf x1=cap x2=stream -> buf or 0 on EOF with nothing read
    stp  x29, x30, [sp, #-80]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    stp  x21, x22, [sp, #32]
    mov  x19, x0                     // buf
    mov  x20, x1                     // cap
    mov  x21, x2                     // stream
    mov  x22, #0                     // count
    bl   ensure_init
    cmp  x20, #1
    b.ls .Lfgets_null                // cap 0/1: nothing sensible
    sub  x20, x20, #1                // max chars
.Lfgets_loop:
    cmp  x22, x20
    b.hs .Lfgets_done
    mov  x0, x21
    add  x1, sp, #56                 // 1-byte buffer
    mov  w2, #1
    add  x3, sp, #64                 // &bytesRead
    str  wzr, [sp, #64]
    mov  x4, #0
    bl   ReadFile
    cbz  w0, .Lfgets_eof
    ldr  w9, [sp, #64]
    cbz  w9, .Lfgets_eof
    ldrb w9, [sp, #56]
    strb w9, [x19, x22]
    add  x22, x22, #1
    cmp  w9, #10
    b.eq .Lfgets_done
    b    .Lfgets_loop
.Lfgets_eof:
    cbz  x22, .Lfgets_null
.Lfgets_done:
    strb wzr, [x19, x22]
    mov  x0, x19
    b    .Lfgets_out
.Lfgets_null:
    mov  x0, #0
.Lfgets_out:
    ldp  x21, x22, [sp, #32]
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #80
    ret

    .globl time
time:
    stp  x29, x30, [sp, #-48]!
    mov  x29, sp
    str  x19, [sp, #16]
    mov  x19, x0                     // optional out ptr
    add  x0, sp, #32                 // FILETIME
    bl   GetSystemTimeAsFileTime
    ldr  x9, [sp, #32]
    mov  x10, #0x8000
    movk x10, #0xD53E, lsl #16
    movk x10, #0xB1DE, lsl #32
    movk x10, #0x019D, lsl #48       // 116444736000000000 (1601->1970)
    sub  x9, x9, x10
    mov  x10, #0x9680
    movk x10, #0x98, lsl #16         // 10000000 (100ns units per sec)
    udiv x0, x9, x10
    cbz  x19, .Ltime_out
    str  x0, [x19]
.Ltime_out:
    ldr  x19, [sp, #16]
    ldp  x29, x30, [sp], #48
    ret

// ------------------------------------------------------------------
// printf formatter. Core formats used by the project: %s %llu %ld
// (no float formats anywhere in innertube.asm / src/*.inc). Supported:
// %s %d %i %u %x %X %o %c %p %% %f %F %e %E %g %G, flags - 0 + space #,
// width/precision incl. '*', lengths hh h l ll z t j (l == ll == 64-bit,
// matching the x86 runtime and the core, which passes u64 values for
// %ld; MSVC long would be 32-bit). Unknown specs print literally.
// Floats: the double BITS are read from the integer arg slot. A true
// variadic double would arrive in a d register under AAPCS64 and is
// NOT captured; the only reachable float path in this project is
// ffi.s it_printf's fixed x-register args, where bits-in-x is right.
// ------------------------------------------------------------------
    .section .rdata,"dr"
    .align 3
winrt_d_10:   .quad 0x4024000000000000   // 10.0
winrt_d_1:    .quad 0x3FF0000000000000   // 1.0
winrt_d_half: .quad 0x3FE0000000000000   // 0.5
winrt_d_1e19: .quad 0x43E158E460913D00   // 1e19
winrt_d_2p64: .quad 0x43F0000000000000   // 2^64

    .text
// fmt_core(x0=out, x1=cap incl NUL, x2=fmt, x3=args[16]) -> x0 length
// that would have been written excluding NUL. Writes min(len,cap-1)
// chars + NUL when cap>0 (out may be NULL when cap==0).
// State: x19 out, x20 cap, x21 len, x22 fmt, x23 args, x24 argidx,
// x25 flags, x26 width, x27 prec (-1 none), x28 lenmod.
// Slots: [sp+0] spec, [sp+8] sign, [sp+16] body ptr, [sp+24] body
// len, [sp+32] zero-pad count, [sp+40] prefix len, [sp+48] prefix
// chars, [sp+56] allow '0'-flag pad. Tmp body buffer sp+64..sp+576.
fmt_core:
    sub  sp, sp, #768
    add  x9, sp, #672                // save area (stp offset range)
    stp  x27, x28, [x9, #0]
    stp  x25, x26, [x9, #16]
    stp  x23, x24, [x9, #32]
    stp  x21, x22, [x9, #48]
    stp  x19, x20, [x9, #64]
    stp  x29, x30, [x9, #80]
    mov  x29, sp
    mov  x19, x0
    mov  x20, x1
    mov  x21, #0
    mov  x22, x2
    mov  x23, x3
    mov  x24, #0
.Lfmt_loop:
    ldrb w9, [x22], #1
    cbz  w9, .Lfmt_done
    cmp  w9, #'%'
    b.eq .Lfmt_spec
    mov  w0, w9
    bl   emit_ch
    b    .Lfmt_loop
.Lfmt_done:
    cbz  x20, .Lfmt_ret
    sub  x9, x20, #1
    cmp  x21, x9
    csel x9, x21, x9, lo             // NUL at min(len, cap-1)
    strb wzr, [x19, x9]
.Lfmt_ret:
    mov  x0, x21
    add  x9, sp, #672
    ldp  x27, x28, [x9, #0]
    ldp  x25, x26, [x9, #16]
    ldp  x23, x24, [x9, #32]
    ldp  x21, x22, [x9, #48]
    ldp  x19, x20, [x9, #64]
    ldp  x29, x30, [x9, #80]
    add  sp, sp, #768
    ret

.Lfmt_spec:
    mov  x25, #0                     // flags: 1=- 2=0 4=+ 8=space 16=#
    mov  x26, #0                     // width
    mov  x27, #-1                    // prec
    mov  x28, #0                     // lenmod 0=int 1=64 2=hh 3=h
.Lfmt_flags:
    ldrb w9, [x22]
    cmp  w9, #'-'
    b.eq .Lfmt_flag_minus
    cmp  w9, #'0'
    b.eq .Lfmt_flag_zero
    cmp  w9, #'+'
    b.eq .Lfmt_flag_plus
    cmp  w9, #' '
    b.eq .Lfmt_flag_space
    cmp  w9, #'#'
    b.eq .Lfmt_flag_hash
    b    .Lfmt_width
.Lfmt_flag_minus:
    orr  x25, x25, #1
    b    .Lfmt_flag_next
.Lfmt_flag_zero:
    orr  x25, x25, #2
    b    .Lfmt_flag_next
.Lfmt_flag_plus:
    orr  x25, x25, #4
    b    .Lfmt_flag_next
.Lfmt_flag_space:
    orr  x25, x25, #8
    b    .Lfmt_flag_next
.Lfmt_flag_hash:
    orr  x25, x25, #16
.Lfmt_flag_next:
    add  x22, x22, #1
    b    .Lfmt_flags
.Lfmt_width:
    ldrb w9, [x22]
    cmp  w9, #'*'
    b.ne .Lfmt_width_digits
    add  x22, x22, #1
    bl   next_arg
    sxtw x26, w0
    cmp  x26, #0
    b.ge .Lfmt_prec
    orr  x25, x25, #1
    neg  x26, x26
    b    .Lfmt_prec
.Lfmt_width_digits:
    ldrb w9, [x22]
    sub  w10, w9, #'0'
    cmp  w10, #9
    b.hi .Lfmt_prec
    mov  x11, #10
    mul  x26, x26, x11
    add  x26, x26, x10
    add  x22, x22, #1
    b    .Lfmt_width_digits
.Lfmt_prec:
    ldrb w9, [x22]
    cmp  w9, #'.'
    b.ne .Lfmt_lenmod
    add  x22, x22, #1
    mov  x27, #0
    ldrb w9, [x22]
    cmp  w9, #'*'
    b.ne .Lfmt_prec_digits
    add  x22, x22, #1
    bl   next_arg
    sxtw x27, w0
    cmp  x27, #0
    b.ge .Lfmt_lenmod
    mov  x27, #-1                    // negative precision: omitted
    b    .Lfmt_lenmod
.Lfmt_prec_digits:
    ldrb w9, [x22]
    sub  w10, w9, #'0'
    cmp  w10, #9
    b.hi .Lfmt_lenmod
    mov  x11, #10
    mul  x27, x27, x11
    add  x27, x27, x10
    add  x22, x22, #1
    b    .Lfmt_prec_digits
.Lfmt_lenmod:
    ldrb w9, [x22]
    cmp  w9, #'h'
    b.eq .Lfmt_len_h
    cmp  w9, #'l'
    b.eq .Lfmt_len_l
    cmp  w9, #'z'
    b.eq .Lfmt_len_64
    cmp  w9, #'t'
    b.eq .Lfmt_len_64
    cmp  w9, #'j'
    b.eq .Lfmt_len_64
    cmp  w9, #'L'
    b.eq .Lfmt_len_skip
    b    .Lfmt_dispatch
.Lfmt_len_h:
    add  x22, x22, #1
    ldrb w9, [x22]
    cmp  w9, #'h'
    b.ne .Lfmt_len_h1
    add  x22, x22, #1
    mov  x28, #2                     // hh
    b    .Lfmt_dispatch
.Lfmt_len_h1:
    mov  x28, #3                     // h
    b    .Lfmt_dispatch
.Lfmt_len_l:
    add  x22, x22, #1
    ldrb w9, [x22]
    cmp  w9, #'l'
    b.ne .Lfmt_len_64
    add  x22, x22, #1
.Lfmt_len_64:
    mov  x28, #1
    b    .Lfmt_dispatch
.Lfmt_len_skip:
    add  x22, x22, #1
    b    .Lfmt_dispatch
.Lfmt_dispatch:
    ldrb w9, [x22], #1
    str  x9, [sp, #0]                // spec
    str  xzr, [sp, #8]               // sign = none
    str  xzr, [sp, #32]              // zero-pad = 0
    str  xzr, [sp, #40]              // prefix len = 0
    str  xzr, [sp, #56]              // allow zero pad = 0
    cbz  w9, .Lfmt_trailing_pct
    cmp  w9, #'s'
    b.eq .Lfmt_str
    cmp  w9, #'d'
    b.eq .Lfmt_signed
    cmp  w9, #'i'
    b.eq .Lfmt_signed
    cmp  w9, #'u'
    b.eq .Lfmt_unsigned
    cmp  w9, #'x'
    b.eq .Lfmt_hex
    cmp  w9, #'X'
    b.eq .Lfmt_hex
    cmp  w9, #'o'
    b.eq .Lfmt_oct
    cmp  w9, #'c'
    b.eq .Lfmt_char
    cmp  w9, #'%'
    b.eq .Lfmt_pct
    cmp  w9, #'p'
    b.eq .Lfmt_ptr
    cmp  w9, #'f'
    b.eq .Lfmt_float
    cmp  w9, #'F'
    b.eq .Lfmt_float
    cmp  w9, #'e'
    b.eq .Lfmt_float
    cmp  w9, #'E'
    b.eq .Lfmt_float
    cmp  w9, #'g'
    b.eq .Lfmt_float
    cmp  w9, #'G'
    b.eq .Lfmt_float
    // unknown spec: print literally, consume no arg
    mov  w0, #'%'
    bl   emit_ch
    ldr  x9, [sp, #0]
    mov  w0, w9
    bl   emit_ch
    b    .Lfmt_loop
.Lfmt_trailing_pct:
    mov  w0, #'%'
    bl   emit_ch
    b    .Lfmt_done

// ---- %s ----
.Lfmt_str:
    bl   next_arg
    cbnz x0, .Lfmt_str_have
    adrp x0, winrt_null_str
    add  x0, x0, :lo12:winrt_null_str
.Lfmt_str_have:
    str  x0, [sp, #16]               // body ptr
    mov  x9, #0                      // length scan (prec-capped)
.Lfmt_str_scan:
    cmp  x27, #0
    b.lt .Lfmt_str_scan_ch
    cmp  x9, x27
    b.hs .Lfmt_str_len_done
.Lfmt_str_scan_ch:
    ldrb w10, [x0, x9]
    cbz  w10, .Lfmt_str_len_done
    add  x9, x9, #1
    b    .Lfmt_str_scan
.Lfmt_str_len_done:
    str  x9, [sp, #24]
    bl   emit_number                 // sign/prefix/zero slots are 0
    b    .Lfmt_loop

// ---- %c and %% ----
.Lfmt_char:
    bl   next_arg
    strb w0, [sp, #64]
    b    .Lfmt_char_body
.Lfmt_pct:
    mov  w9, #'%'
    strb w9, [sp, #64]
.Lfmt_char_body:
    add  x9, sp, #64
    str  x9, [sp, #16]
    mov  x9, #1
    str  x9, [sp, #24]
    bl   emit_number
    b    .Lfmt_loop

// ---- integers ----
// Shared tail: x9 = magnitude/value, x10 = base, x11 = upper flag.
// Sign/prefix slots already set by caller where applicable.
.Lfmt_signed:
    bl   next_arg
    mov  x9, x0
    cmp  x28, #1
    b.eq .Lfmt_s_trunc_done
    cmp  x28, #2
    b.eq .Lfmt_s_hh
    cmp  x28, #3
    b.eq .Lfmt_s_h
    sxtw x9, w0
    b    .Lfmt_s_trunc_done
.Lfmt_s_hh:
    sxtb x9, w0
    b    .Lfmt_s_trunc_done
.Lfmt_s_h:
    sxth x9, w0
.Lfmt_s_trunc_done:
    cmp  x9, #0
    b.ge .Lfmt_s_pos
    mov  w10, #'-'
    str  x10, [sp, #8]
    neg  x9, x9
    b    .Lfmt_s_go
.Lfmt_s_pos:
    tst  x25, #4
    b.eq .Lfmt_s_space
    mov  w10, #'+'
    str  x10, [sp, #8]
    b    .Lfmt_s_go
.Lfmt_s_space:
    tst  x25, #8
    b.eq .Lfmt_s_go
    mov  w10, #' '
    str  x10, [sp, #8]
.Lfmt_s_go:
    mov  x10, #10
    mov  x11, #0
    b    .Lfmt_int_body

.Lfmt_unsigned:
    bl   next_arg
    bl   trunc_unsigned              // x0 -> x9
    mov  x10, #10
    mov  x11, #0
    b    .Lfmt_int_body

.Lfmt_hex:
    bl   next_arg
    bl   trunc_unsigned
    tst  x25, #16                    // '#' prefix if value != 0
    b.eq .Lfmt_hex_go
    cbz  x9, .Lfmt_hex_go
    mov  w10, #'0'
    strb w10, [sp, #48]
    ldr  x10, [sp, #0]
    cmp  w10, #'X'
    b.eq .Lfmt_hex_upper_pfx
    mov  w10, #'x'
    b    .Lfmt_hex_pfx_done
.Lfmt_hex_upper_pfx:
    mov  w10, #'X'
.Lfmt_hex_pfx_done:
    strb w10, [sp, #49]
    mov  x10, #2
    str  x10, [sp, #40]
.Lfmt_hex_go:
    ldr  x11, [sp, #0]
    cmp  w11, #'X'
    cset x11, eq                     // upper flag
    mov  x10, #16
    b    .Lfmt_int_body

.Lfmt_oct:
    bl   next_arg
    bl   trunc_unsigned
    mov  x10, #8
    mov  x11, #0
    b    .Lfmt_int_body

.Lfmt_ptr:
    bl   next_arg
    mov  x9, x0
    cbnz x9, .Lfmt_ptr_hex
    adrp x9, winrt_nil_str
    add  x9, x9, :lo12:winrt_nil_str
    str  x9, [sp, #16]
    mov  x9, #5
    str  x9, [sp, #24]
    bl   emit_number
    b    .Lfmt_loop
.Lfmt_ptr_hex:
    mov  w10, #'0'
    strb w10, [sp, #48]
    mov  w10, #'x'
    strb w10, [sp, #49]
    mov  x10, #2
    str  x10, [sp, #40]
    mov  x10, #16
    mov  x11, #0
    b    .Lfmt_int_body

// x9=value x10=base x11=upper; sign/prefix slots preset
.Lfmt_int_body:
    mov  x0, x9
    mov  x1, x10
    mov  x2, x11
    add  x3, sp, #576                // tmp end
    str  x9, [sp, #0]                // reuse spec slot for value
    // x17 = %#o flag (helpers below do not clobber x17)
    mov  x17, #0
    cmp  x10, #8
    b.ne .Lfmt_int_digits
    tst  x25, #16
    cset x17, ne
.Lfmt_int_digits:
    bl   u64_digits                  // -> x0 ptr, x1 ndigits
    str  x0, [sp, #16]
    str  x1, [sp, #24]
    ldr  x9, [sp, #0]                // value
    cmp  x27, #0
    b.ne .Lfmt_int_prec
    cbnz x9, .Lfmt_int_prec
    // precision 0 + value 0: no digits (except %#o and %p print "0")
    ldr  x10, [sp, #40]
    cbnz x10, .Lfmt_int_prec
    cbnz x17, .Lfmt_int_prec
    str  xzr, [sp, #24]
.Lfmt_int_prec:
    // zero-pad = max(0, prec - ndigits)
    cmp  x27, #0
    b.lt .Lfmt_int_zp_oct
    ldr  x10, [sp, #24]
    sub  x10, x27, x10
    cmp  x10, #0
    b.le .Lfmt_int_zp_oct
    str  x10, [sp, #32]
.Lfmt_int_zp_oct:
    // %#o: force a leading zero digit
    cbz  x17, .Lfmt_int_zp_done
    ldr  x10, [sp, #32]
    cbnz x10, .Lfmt_int_zp_done      // precision zeros already lead
    ldr  x10, [sp, #16]
    ldrb w10, [x10]
    cmp  w10, #'0'
    b.eq .Lfmt_int_zp_done
    mov  x10, #1
    str  x10, [sp, #32]
.Lfmt_int_zp_done:
    cmp  x27, #0
    cset x10, lt                     // '0' flag pad only w/o precision
    str  x10, [sp, #56]
    bl   emit_number
    b    .Lfmt_loop

// ---- floats ----
.Lfmt_float:
    bl   next_arg
    mov  x9, x0                      // double bits
    ldr  x10, [sp, #0]               // spec
    mov  x2, #0                      // mode f
    cmp  w10, #'e'
    b.eq .Lfmt_float_e
    cmp  w10, #'E'
    b.eq .Lfmt_float_e
    cmp  w10, #'g'
    b.eq .Lfmt_float_g
    cmp  w10, #'G'
    b.ne .Lfmt_float_mode_done
.Lfmt_float_g:
    mov  x2, #2
    b    .Lfmt_float_mode_done
.Lfmt_float_e:
    mov  x2, #1
.Lfmt_float_mode_done:
    // upper if spec in F E G
    mov  x3, #0
    cmp  w10, #'F'
    b.eq .Lfmt_float_upper
    cmp  w10, #'E'
    b.eq .Lfmt_float_upper
    cmp  w10, #'G'
    b.ne .Lfmt_float_upper_done
.Lfmt_float_upper:
    mov  x3, #1
.Lfmt_float_upper_done:
    tst  x25, #16
    cset x4, ne                      // hash
    cmp  x27, #0
    b.ge .Lfmt_float_prec_ok
    mov  x27, #6                     // default precision
.Lfmt_float_prec_ok:
    mov  x0, x9
    mov  x1, x27
    add  x5, sp, #64                 // tmp body
    bl   float_body                  // -> x0 len, x1 neg, x2 special
    str  x0, [sp, #24]
    add  x9, sp, #64
    str  x9, [sp, #16]
    cbz  x1, .Lfmt_float_sign_pos
    mov  w10, #'-'
    str  x10, [sp, #8]
    b    .Lfmt_float_sign_done
.Lfmt_float_sign_pos:
    tst  x25, #4
    b.eq .Lfmt_float_sign_space
    mov  w10, #'+'
    str  x10, [sp, #8]
    b    .Lfmt_float_sign_done
.Lfmt_float_sign_space:
    tst  x25, #8
    b.eq .Lfmt_float_sign_done
    mov  w10, #' '
    str  x10, [sp, #8]
.Lfmt_float_sign_done:
    cmp  x2, #0
    cset x10, eq                     // zero-pad only for finite
    str  x10, [sp, #56]
    bl   emit_number
    b    .Lfmt_loop

// trunc_unsigned: x0 arg -> x9 truncated per x28 lenmod. Leaf.
trunc_unsigned:
    cmp  x28, #1
    b.eq .Ltrunc_64
    cmp  x28, #2
    b.eq .Ltrunc_hh
    cmp  x28, #3
    b.eq .Ltrunc_h
    mov  w9, w0
    ret
.Ltrunc_64:
    mov  x9, x0
    ret
.Ltrunc_hh:
    and  x9, x0, #0xFF
    ret
.Ltrunc_h:
    and  x9, x0, #0xFFFF
    ret

// next_arg -> x0; uses x23 args, x24 idx. Leaf.
next_arg:
    ldr  x0, [x23, x24, lsl #3]
    add  x24, x24, #1
    ret

// emit_ch(w0): append one char respecting cap. Clobbers x9,x10.
emit_ch:
    cbz  x20, .Lemit_ch_count
    sub  x9, x20, #1
    cmp  x21, x9
    b.hs .Lemit_ch_count
    strb w0, [x19, x21]
.Lemit_ch_count:
    add  x21, x21, #1
    ret

// emit_span(x0=ptr, x1=n). Clobbers x9-x12.
emit_span:
    mov  x9, #0
.Lemit_span_loop:
    cmp  x9, x1
    b.hs .Lemit_span_done
    cbz  x20, .Lemit_span_count
    sub  x10, x20, #1
    cmp  x21, x10
    b.hs .Lemit_span_count
    ldrb w11, [x0, x9]
    strb w11, [x19, x21]
.Lemit_span_count:
    add  x21, x21, #1
    add  x9, x9, #1
    b    .Lemit_span_loop
.Lemit_span_done:
    ret

// emit_pad(w0=ch, x1=count signed; <=0 no-op). Clobbers x9-x13.
emit_pad:
    mov  x13, x30
    mov  w12, w0
    mov  x11, x1
.Lemit_pad_loop:
    cmp  x11, #0
    b.le .Lemit_pad_done
    mov  w0, w12
    bl   emit_ch
    sub  x11, x11, #1
    b    .Lemit_pad_loop
.Lemit_pad_done:
    ret  x13

// emit_number: sign/prefix/zero/body slots + x25 flags + x26 width.
// Return address kept in x14 (helpers clobber up to x13).
emit_number:
    mov  x14, x30
    ldr  x15, [sp, #24]              // body len
    ldr  x9, [sp, #32]
    add  x15, x15, x9                // + zero-pad
    ldr  x9, [sp, #40]
    add  x15, x15, x9                // + prefix
    ldr  x9, [sp, #8]
    cbz  x9, .Len_content_done
    add  x15, x15, #1                // + sign
.Len_content_done:
    tst  x25, #1                     // '-' left justify
    b.ne .Len_body
    tst  x25, #2                     // '0' flag
    b.eq .Len_space_pad
    ldr  x9, [sp, #56]
    cbz  x9, .Len_space_pad
    bl   emit_sign_prefix
    mov  w0, #'0'
    sub  x1, x26, x15
    bl   emit_pad
    b    .Len_zeros_body
.Len_space_pad:
    mov  w0, #' '
    sub  x1, x26, x15
    bl   emit_pad
.Len_body:
    bl   emit_sign_prefix
.Len_zeros_body:
    mov  w0, #'0'
    ldr  x1, [sp, #32]
    bl   emit_pad
    ldr  x0, [sp, #16]
    ldr  x1, [sp, #24]
    bl   emit_span
    tst  x25, #1
    b.eq .Len_done
    mov  w0, #' '
    sub  x1, x26, x15
    bl   emit_pad
.Len_done:
    ret  x14

// emit_sign_prefix: sign char + prefix chars from slots. Ret via x15?
// No: x15 holds content length in emit_number. Use stack-free x16.
// (x16/x17 are intra-procedure scratch in AAPCS64; helpers here do
// not touch them.)
emit_sign_prefix:
    mov  x16, x30
    ldr  x9, [sp, #8]
    cbz  x9, .Lesp_prefix
    mov  w0, w9
    bl   emit_ch
.Lesp_prefix:
    ldr  x1, [sp, #40]
    cbz  x1, .Lesp_done
    add  x0, sp, #48
    bl   emit_span
.Lesp_done:
    ret  x16

// u64_digits(x0=value, x1=base, x2=upper, x3=buf_end)
//   -> x0 digits ptr, x1 count. Leaf, clobbers x9-x12.
u64_digits:
    mov  x9, x3                      // cursor (writes backwards)
    mov  x10, x0                     // value
.Ldigits_loop:
    udiv x11, x10, x1
    msub x12, x11, x1, x10           // remainder
    cmp  x12, #10
    b.lo .Ldigits_num
    sub  x12, x12, #10
    cbz  x2, .Ldigits_lower
    add  x12, x12, #'A'
    b    .Ldigits_store
.Ldigits_lower:
    add  x12, x12, #'a'
    b    .Ldigits_store
.Ldigits_num:
    add  x12, x12, #'0'
.Ldigits_store:
    sub  x9, x9, #1
    strb w12, [x9]
    mov  x10, x11
    cbnz x10, .Ldigits_loop
    mov  x0, x9
    sub  x1, x3, x9
    ret

// float_body(x0=double bits, x1=prec, x2=mode 0=f 1=e 2=g,
//            x3=upper, x4=hash, x5=tmp[512])
//   -> x0 body len (no sign), x1 neg, x2 special (0 finite,1 nan,2 inf)
// Precision clamped to 18 (double has ~17 significant digits).
// Fraction rounding is half-up, not round-half-even.
float_body:
    sub  sp, sp, #320
    stp  x29, x30, [sp, #304]
    mov  x29, sp
    stp  x19, x20, [sp, #288]
    stp  x21, x22, [sp, #272]
    stp  x23, x24, [sp, #256]
    stp  x25, x26, [sp, #240]
    stp  x27, x28, [sp, #224]
    mov  x19, x5                     // tmp start
    mov  x20, x5                     // cursor
    mov  x21, x1                     // prec
    mov  x22, x2                     // mode
    mov  x23, x3                     // upper
    mov  x24, x4                     // hash
    lsr  x25, x0, #63                // neg
    cmp  x21, #18
    b.le .Lfb_prec_ok
    mov  x21, #18
.Lfb_prec_ok:
    lsr  x9, x0, #52
    and  x9, x9, #0x7FF
    cmp  x9, #0x7FF
    b.eq .Lfb_special
    fmov d0, x0
    fabs d0, d0
    mov  x26, #0                     // trim (g mode)
    cmp  x22, #2
    b.ne .Lfb_mode_dispatch
    // ---- %g: pick f or e by decimal exponent ----
    cbz  x21, .Lfb_g_prec1
    b    .Lfb_g_exp
.Lfb_g_prec1:
    mov  x21, #1
.Lfb_g_exp:
    mov  x26, #1
    cbz  x24, .Lfb_g_trim_set
    mov  x26, #0                     // '#' keeps trailing zeros
.Lfb_g_trim_set:
    fmov d3, d0
    mov  x27, #0                     // exp10
    fcmp d3, #0.0
    b.eq .Lfb_g_decide
    adrp x9, winrt_d_10
    add  x9, x9, :lo12:winrt_d_10
    ldr  d4, [x9]
    adrp x9, winrt_d_1
    add  x9, x9, :lo12:winrt_d_1
    ldr  d5, [x9]
.Lfb_g_norm_hi:
    fcmp d3, d4
    b.lt .Lfb_g_norm_lo
    fdiv d3, d3, d4
    add  x27, x27, #1
    b    .Lfb_g_norm_hi
.Lfb_g_norm_lo:
    fcmp d3, d5
    b.ge .Lfb_g_decide
    fmul d3, d3, d4
    sub  x27, x27, #1
    b    .Lfb_g_norm_lo
.Lfb_g_decide:
    cmp  x27, #-4
    b.lt .Lfb_g_use_e
    cmp  x27, x21
    b.ge .Lfb_g_use_e
    // f with prec = sig - 1 - exp10
    sub  x21, x21, #1
    sub  x21, x21, x27
    cmp  x21, #18
    b.le .Lfb_g_f_prec_ok
    mov  x21, #18
.Lfb_g_f_prec_ok:
    mov  x22, #0
    b    .Lfb_mode_dispatch
.Lfb_g_use_e:
    sub  x21, x21, #1
    mov  x22, #1
.Lfb_mode_dispatch:
    cmp  x22, #1
    b.eq .Lfb_e_mode
    // ---- %f ----
    adrp x9, winrt_d_2p64
    add  x9, x9, :lo12:winrt_d_2p64
    ldr  d4, [x9]
    fcmp d0, d4
    b.ge .Lfb_f_chunks
    bl   fb_split                    // xi=[sp+160], xf=[sp+168]
    ldr  x0, [sp, #160]
    bl   fb_append_u64
    b    .Lfb_f_frac
.Lfb_f_chunks:
    // |x| >= 2^64: base-1e19 chunks (FP math, low digits approximate)
    adrp x9, winrt_d_1e19
    add  x9, x9, :lo12:winrt_d_1e19
    ldr  d4, [x9]                    // 1e19
    mov  x28, #0                     // chunk count
.Lfb_chunk_loop:
    fcmp d0, d4
    b.lt .Lfb_chunk_last
    fdiv d1, d0, d4
    frintm d1, d1                    // q = floor(x / 1e19)
    fmul d2, d1, d4
    fsub d2, d0, d2                  // r = x - q*1e19
    fcmp d2, #0.0
    b.ge .Lfb_chunk_r_pos
    fmov d2, xzr
.Lfb_chunk_r_pos:
    fcmp d2, d4
    b.lt .Lfb_chunk_r_ok
    mov  x9, #0xFFFF
    movk x9, #0x89E7, lsl #16
    movk x9, #0x2304, lsl #32
    movk x9, #0x8AC7, lsl #48        // 9999999999999999999 = 1e19-1
    b    .Lfb_chunk_store
.Lfb_chunk_r_ok:
    fcvtzu x9, d2
.Lfb_chunk_store:
    str  x9, [sp, x28, lsl #3]
    add  x28, x28, #1
    fmov d0, d1
    cmp  x28, #19
    b.lt .Lfb_chunk_loop
.Lfb_chunk_last:
    fcvtzu x9, d0
    str  x9, [sp, x28, lsl #3]
    add  x28, x28, #1
    // print most significant chunk plain, rest zero-padded to 19
    sub  x28, x28, #1
    ldr  x0, [sp, x28, lsl #3]
    bl   fb_append_u64
.Lfb_chunk_print:
    cbz  x28, .Lfb_f_frac_zeros
    sub  x28, x28, #1
    ldr  x0, [sp, x28, lsl #3]
    mov  x1, #19
    bl   fb_append_u64_pad
    b    .Lfb_chunk_print
.Lfb_f_frac_zeros:
    cbz  x21, .Lfb_f_dot_hash
    mov  w0, #'.'
    bl   fb_append_ch
    mov  x28, x21
.Lfb_f_zero_loop:
    cbz  x28, .Lfb_finish
    mov  w0, #'0'
    bl   fb_append_ch
    sub  x28, x28, #1
    b    .Lfb_f_zero_loop
.Lfb_f_dot_hash:
    cbz  x24, .Lfb_finish
    mov  w0, #'.'
    bl   fb_append_ch
    b    .Lfb_finish
.Lfb_f_frac:
    cbz  x21, .Lfb_f_dot_hash
    mov  w0, #'.'
    bl   fb_append_ch
    ldr  x0, [sp, #168]
    mov  x1, x21
    bl   fb_append_u64_pad
    b    .Lfb_finish
    // ---- %e ----
.Lfb_e_mode:
    mov  x27, #0                     // exp10
    fcmp d0, #0.0
    b.eq .Lfb_e_split
    adrp x9, winrt_d_10
    add  x9, x9, :lo12:winrt_d_10
    ldr  d4, [x9]
    adrp x9, winrt_d_1
    add  x9, x9, :lo12:winrt_d_1
    ldr  d5, [x9]
.Lfb_e_norm_hi:
    fcmp d0, d4
    b.lt .Lfb_e_norm_lo
    fdiv d0, d0, d4
    add  x27, x27, #1
    b    .Lfb_e_norm_hi
.Lfb_e_norm_lo:
    fcmp d0, d5
    b.ge .Lfb_e_split
    fmul d0, d0, d4
    sub  x27, x27, #1
    b    .Lfb_e_norm_lo
.Lfb_e_split:
    bl   fb_split
    ldr  x9, [sp, #160]              // xi (0..9, or 10 after rounding)
    cmp  x9, #10
    b.ne .Lfb_e_write
    mov  x9, #1
    str  x9, [sp, #160]
    str  xzr, [sp, #168]
    add  x27, x27, #1
.Lfb_e_write:
    ldr  x0, [sp, #160]
    bl   fb_append_u64
    cbz  x21, .Lfb_e_dot_hash
    mov  w0, #'.'
    bl   fb_append_ch
    ldr  x0, [sp, #168]
    mov  x1, x21
    bl   fb_append_u64_pad
    b    .Lfb_e_exp
.Lfb_e_dot_hash:
    cbz  x24, .Lfb_e_exp
    mov  w0, #'.'
    bl   fb_append_ch
.Lfb_e_exp:
    mov  w0, #'e'
    cbz  x23, .Lfb_e_exp_ch
    mov  w0, #'E'
.Lfb_e_exp_ch:
    bl   fb_append_ch
    cmp  x27, #0
    b.ge .Lfb_e_exp_pos
    mov  w0, #'-'
    bl   fb_append_ch
    neg  x27, x27
    b    .Lfb_e_exp_digits
.Lfb_e_exp_pos:
    mov  w0, #'+'
    bl   fb_append_ch
.Lfb_e_exp_digits:
    mov  x0, x27
    mov  x1, #2                      // at least two exponent digits
    bl   fb_append_u64_pad
    // ---- finish: optional %g trim ----
.Lfb_finish:
    cbz  x26, .Lfb_return
    // find mantissa end (before e/E) in x28, scan for '.'
    mov  x28, x19
    mov  x9, #0                      // saw dot
.Lfb_trim_scan:
    cmp  x28, x20
    b.hs .Lfb_trim_have_end
    ldrb w10, [x28]
    cmp  w10, #'e'
    b.eq .Lfb_trim_have_end
    cmp  w10, #'E'
    b.eq .Lfb_trim_have_end
    cmp  w10, #'.'
    b.ne .Lfb_trim_scan_next
    mov  x9, #1
.Lfb_trim_scan_next:
    add  x28, x28, #1
    b    .Lfb_trim_scan
.Lfb_trim_have_end:
    cbz  x9, .Lfb_return             // no dot: nothing to trim
.Lfb_trim_zeros:
    cmp  x28, x19
    b.ls .Lfb_return
    sub  x10, x28, #1
    ldrb w11, [x10]
    cmp  w11, #'0'
    b.ne .Lfb_trim_dot
    bl   fb_delete_at                // delete byte at x10, x28--
    b    .Lfb_trim_zeros
.Lfb_trim_dot:
    cmp  w11, #'.'
    b.ne .Lfb_return
    bl   fb_delete_at
.Lfb_return:
    sub  x0, x20, x19
    mov  x1, x25
    mov  x2, #0
    b    .Lfb_epilogue
.Lfb_special:
    // nan if mantissa != 0 else inf
    mov  x9, #0xFFFF
    movk x9, #0xFFFF, lsl #16
    movk x9, #0xFFFF, lsl #32
    movk x9, #0x000F, lsl #48        // mantissa mask (52 bits)
    and  x9, x0, x9
    adrp x10, winrt_inf_str
    add  x10, x10, :lo12:winrt_inf_str
    mov  x2, #2
    cbz  x9, .Lfb_special_copy
    adrp x10, winrt_nan_str
    add  x10, x10, :lo12:winrt_nan_str
    mov  x2, #1
.Lfb_special_copy:
    mov  x9, #0
.Lfb_special_loop:
    cmp  x9, #3
    b.hs .Lfb_special_done
    ldrb w11, [x10, x9]
    cbz  x23, .Lfb_special_store
    sub  w11, w11, #32               // to upper case
.Lfb_special_store:
    strb w11, [x19, x9]
    add  x9, x9, #1
    b    .Lfb_special_loop
.Lfb_special_done:
    mov  x0, #3
    mov  x1, x25
    // x2 already special kind
.Lfb_epilogue:
    ldp  x27, x28, [sp, #224]
    ldp  x25, x26, [sp, #240]
    ldp  x23, x24, [sp, #256]
    ldp  x21, x22, [sp, #272]
    ldp  x19, x20, [sp, #288]
    ldp  x29, x30, [sp, #304]
    add  sp, sp, #320
    ret

// fb_split: d0 value (<2^64), x21 prec -> [sp+160]=int part,
// [sp+168]=rounded fraction * 10^prec (carry applied to int part).
// Called only from float_body (its frame slots). Clobbers x9-x12, d1-d3.
fb_split:
    fcvtzu x9, d0
    ucvtf d1, x9
    fsub d1, d0, d1                  // fraction
    adrp x10, winrt_d_1
    add  x10, x10, :lo12:winrt_d_1
    ldr  d2, [x10]                   // scale = 10^prec
    adrp x10, winrt_d_10
    add  x10, x10, :lo12:winrt_d_10
    ldr  d3, [x10]
    mov  x10, x21
    mov  x11, #1                     // 10^prec as integer
.Lfb_split_scale:
    cbz  x10, .Lfb_split_scaled
    fmul d2, d2, d3
    mov  x12, #10
    mul  x11, x11, x12
    sub  x10, x10, #1
    b    .Lfb_split_scale
.Lfb_split_scaled:
    fmul d1, d1, d2
    adrp x10, winrt_d_half
    add  x10, x10, :lo12:winrt_d_half
    ldr  d3, [x10]
    fadd d1, d1, d3                  // round half up
    fcvtzu x10, d1                   // xf
    cmp  x10, x11
    b.lo .Lfb_split_store
    add  x9, x9, #1                  // carry into integer part
    mov  x10, #0
.Lfb_split_store:
    str  x9, [sp, #160]
    str  x10, [sp, #168]
    ret

// fb_append_ch(w0): *cursor++ = ch. Clobbers nothing else.
fb_append_ch:
    strb w0, [x20], #1
    ret

// fb_append_u64(x0=value): decimal digits at cursor.
// Uses digit tmp at float_body frame sp+176..sp+224. Clobbers x9-x12.
fb_append_u64:
    mov  x1, #1
    // fall through with width 1 = no padding beyond digits
fb_append_u64_pad:
    // x0=value, x1=min width (zero pad)
    mov  x16, x30
    str  x1, [sp, #216]              // save width (frame local)
    mov  x1, #10
    mov  x2, #0
    add  x3, sp, #216                // digit tmp end (below width slot)
    bl   u64_digits                  // -> x0 ptr, x1 ndigits
    ldr  x9, [sp, #216]
    sub  x9, x9, x1                  // zeros needed
.Lfb_pad_zeros:
    cmp  x9, #0
    b.le .Lfb_pad_digits
    mov  w10, #'0'
    strb w10, [x20], #1
    sub  x9, x9, #1
    b    .Lfb_pad_zeros
.Lfb_pad_digits:
    mov  x9, #0
.Lfb_pad_copy:
    cmp  x9, x1
    b.hs .Lfb_pad_done
    ldrb w10, [x0, x9]
    strb w10, [x20], #1
    add  x9, x9, #1
    b    .Lfb_pad_copy
.Lfb_pad_done:
    ret  x16

// fb_delete_at(x10=ptr): remove byte, shift tail left, cursor-- and
// mantissa-end x28--. Clobbers x11,x12.
fb_delete_at:
    mov  x11, x10
.Lfb_del_loop:
    add  x12, x11, #1
    cmp  x12, x20
    b.hs .Lfb_del_done
    ldrb w12, [x12]
    strb w12, [x11], #1
    b    .Lfb_del_loop
.Lfb_del_done:
    sub  x20, x20, #1
    sub  x28, x28, #1
    ret

// ------------------------------------------------------------------
// printf family wrappers. Varargs are collected into a 16-slot array
// (register args + stack args); formats with more than 16 conversions
// read zero slots. Project formats use at most 5.
// ------------------------------------------------------------------
// fmt_to_stream(x0=stream, x1=fmt, x2=args) -> x0 would-be length.
// Formats into the 64K staging buffer; longer output is truncated
// (x86 staged into 16K). Sink capture happens in write_stream.
fmt_to_stream:
    stp  x29, x30, [sp, #-64]!
    mov  x29, sp
    stp  x19, x20, [sp, #16]
    str  x21, [sp, #32]
    mov  x19, x0                     // stream
    mov  x20, x2                     // args
    mov  x2, x1                      // fmt
    adrp x0, winrt_fmt_buf
    add  x0, x0, :lo12:winrt_fmt_buf
    mov  x1, #65536
    mov  x3, x20
    bl   fmt_core
    mov  x21, x0                     // would-be length
    mov  x9, #65535
    cmp  x0, x9
    csel x2, x0, x9, lo
    mov  x0, x19
    adrp x1, winrt_fmt_buf
    add  x1, x1, :lo12:winrt_fmt_buf
    bl   write_stream
    mov  x0, x21
    ldr  x21, [sp, #32]
    ldp  x19, x20, [sp, #16]
    ldp  x29, x30, [sp], #64
    ret

// va_extract(x0=va_list ptr, x1=dst[16]): AAPCS64 va_list is
// {void *__stack; void *__gr_top; void *__vr_top; int __gr_offs;
//  int __vr_offs;}. Integer/pointer args only (see float note above).
va_extract:
    mov  x9, #0
.Lva_zero:
    str  xzr, [x1, x9]
    add  x9, x9, #8
    cmp  x9, #128
    b.lo .Lva_zero
    ldrsw x10, [x0, #24]             // __gr_offs
    cmp  x10, #0
    b.ge .Lva_stack_only
    ldr  x11, [x0, #8]               // __gr_top
    add  x11, x11, x10               // first saved register arg
    neg  x12, x10
    lsr  x12, x12, #3                // register args remaining (<=8)
    mov  x13, #0
.Lva_copy_regs:
    cmp  x13, x12
    b.hs .Lva_copy_stack
    ldr  x14, [x11, x13, lsl #3]
    str  x14, [x1, x13, lsl #3]
    add  x13, x13, #1
    b    .Lva_copy_regs
.Lva_copy_stack:
    ldr  x11, [x0]                   // __stack
    mov  x14, #0
.Lva_copy_stack_loop:
    add  x15, x13, x14
    cmp  x15, #16
    b.hs .Lva_done
    ldr  x9, [x11, x14, lsl #3]
    str  x9, [x1, x15, lsl #3]
    add  x14, x14, #1
    b    .Lva_copy_stack_loop
.Lva_stack_only:
    ldr  x11, [x0]
    mov  x13, #0
    b    .Lva_copy_stack_loop_from0
.Lva_copy_stack_loop_from0:
    cmp  x13, #16
    b.hs .Lva_done
    ldr  x9, [x11, x13, lsl #3]
    str  x9, [x1, x13, lsl #3]
    add  x13, x13, #1
    b    .Lva_copy_stack_loop_from0
.Lva_done:
    ret

    .globl printf
printf:
    sub  sp, sp, #240
    stp  x29, x30, [sp, #224]
    mov  x29, sp
    stp  x19, x20, [sp, #208]
    mov  x19, x0                     // fmt
    stp  x1, x2, [sp, #0]
    stp  x3, x4, [sp, #16]
    stp  x5, x6, [sp, #32]
    str  x7, [sp, #48]
    ldp  x9, x10, [sp, #240]         // stack varargs
    stp  x9, x10, [sp, #56]
    ldp  x9, x10, [sp, #256]
    stp  x9, x10, [sp, #72]
    ldp  x9, x10, [sp, #272]
    stp  x9, x10, [sp, #88]
    ldp  x9, x10, [sp, #288]
    stp  x9, x10, [sp, #104]
    ldr  x9, [sp, #304]
    str  x9, [sp, #120]
    bl   ensure_init
    adrp x0, it_stdout
    add  x0, x0, :lo12:it_stdout
    ldr  x0, [x0]
    mov  x1, x19
    mov  x2, sp
    bl   fmt_to_stream
    ldp  x19, x20, [sp, #208]
    ldp  x29, x30, [sp, #224]
    add  sp, sp, #240
    ret

    .globl fprintf
fprintf:
    sub  sp, sp, #240
    stp  x29, x30, [sp, #224]
    mov  x29, sp
    stp  x19, x20, [sp, #208]
    mov  x19, x0                     // stream
    mov  x20, x1                     // fmt
    stp  x2, x3, [sp, #0]
    stp  x4, x5, [sp, #16]
    stp  x6, x7, [sp, #32]
    ldp  x9, x10, [sp, #240]
    stp  x9, x10, [sp, #48]
    ldp  x9, x10, [sp, #256]
    stp  x9, x10, [sp, #64]
    ldp  x9, x10, [sp, #272]
    stp  x9, x10, [sp, #80]
    ldp  x9, x10, [sp, #288]
    stp  x9, x10, [sp, #96]
    ldr  x9, [sp, #304]
    str  x9, [sp, #112]
    ldr  x9, [sp, #312]
    str  x9, [sp, #120]
    bl   ensure_init
    mov  x0, x19
    mov  x1, x20
    mov  x2, sp
    bl   fmt_to_stream
    ldp  x19, x20, [sp, #208]
    ldp  x29, x30, [sp, #224]
    add  sp, sp, #240
    ret

    .globl snprintf
snprintf:
    sub  sp, sp, #256
    stp  x29, x30, [sp, #240]
    mov  x29, sp
    stp  x19, x20, [sp, #224]
    stp  x21, x22, [sp, #208]
    mov  x19, x0                     // buf
    mov  x20, x1                     // cap
    mov  x21, x2                     // fmt
    stp  x3, x4, [sp, #0]
    stp  x5, x6, [sp, #16]
    str  x7, [sp, #32]
    ldp  x9, x10, [sp, #256]
    stp  x9, x10, [sp, #40]
    ldp  x9, x10, [sp, #272]
    stp  x9, x10, [sp, #56]
    ldp  x9, x10, [sp, #288]
    stp  x9, x10, [sp, #72]
    ldp  x9, x10, [sp, #304]
    stp  x9, x10, [sp, #88]
    ldp  x9, x10, [sp, #320]
    stp  x9, x10, [sp, #104]
    ldr  x9, [sp, #336]
    str  x9, [sp, #120]
    mov  x0, x19
    mov  x1, x20
    mov  x2, x21
    mov  x3, sp
    bl   fmt_core
    ldp  x21, x22, [sp, #208]
    ldp  x19, x20, [sp, #224]
    ldp  x29, x30, [sp, #240]
    add  sp, sp, #256
    ret

    .globl vsnprintf
vsnprintf:
    sub  sp, sp, #256
    stp  x29, x30, [sp, #240]
    mov  x29, sp
    stp  x19, x20, [sp, #224]
    stp  x21, x22, [sp, #208]
    mov  x19, x0
    mov  x20, x1
    mov  x21, x2
    mov  x22, x3                     // va_list
    mov  x0, x22
    mov  x1, sp
    bl   va_extract
    mov  x0, x19
    mov  x1, x20
    mov  x2, x21
    mov  x3, sp
    bl   fmt_core
    ldp  x21, x22, [sp, #208]
    ldp  x19, x20, [sp, #224]
    ldp  x29, x30, [sp, #240]
    add  sp, sp, #256
    ret

    .globl vprintf
vprintf:
    sub  sp, sp, #240
    stp  x29, x30, [sp, #224]
    mov  x29, sp
    stp  x19, x20, [sp, #208]
    mov  x19, x0                     // fmt
    mov  x20, x1                     // va_list
    mov  x0, x20
    mov  x1, sp
    bl   va_extract
    bl   ensure_init
    adrp x0, it_stdout
    add  x0, x0, :lo12:it_stdout
    ldr  x0, [x0]
    mov  x1, x19
    mov  x2, sp
    bl   fmt_to_stream
    ldp  x19, x20, [sp, #208]
    ldp  x29, x30, [sp, #224]
    add  sp, sp, #240
    ret

    .globl vfprintf
vfprintf:
    sub  sp, sp, #240
    stp  x29, x30, [sp, #224]
    mov  x29, sp
    stp  x19, x20, [sp, #208]
    mov  x19, x0                     // stream
    mov  x20, x1                     // fmt
    mov  x0, x2                      // va_list
    mov  x1, sp
    bl   va_extract
    bl   ensure_init
    mov  x0, x19
    mov  x1, x20
    mov  x2, sp
    bl   fmt_to_stream
    ldp  x19, x20, [sp, #208]
    ldp  x29, x30, [sp, #224]
    add  sp, sp, #240
    ret

// curl_easy_strerror(code) -> static "WinHTTP error <code>".
// The shared core's report_http (api.s, Linux spec) calls this and
// prints "curl error: %s"; on Windows http_request returns a WinHTTP/
// GetLastError code, so this is the translation. If the Windows core
// is generated gen-win.py-style (fmt "WinHTTP error %llu", code passed
// directly), this symbol is simply unused.
    .globl curl_easy_strerror
curl_easy_strerror:
    stp  x29, x30, [sp, #-16]!
    mov  x29, sp
    mov  x3, x0                      // code (first vararg)
    adrp x0, winrt_err_buf
    add  x0, x0, :lo12:winrt_err_buf
    mov  x1, #64
    adrp x2, winrt_err_fmt
    add  x2, x2, :lo12:winrt_err_fmt
    bl   snprintf
    adrp x0, winrt_err_buf
    add  x0, x0, :lo12:winrt_err_buf
    ldp  x29, x30, [sp], #16
    ret

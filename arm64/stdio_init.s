// stdio_init.s - ELF (Linux/Android) only: define it_stdout/it_stderr/
// it_stdin and initialize them from libc's stdout/stderr/stdin before
// main (constructor). On Windows, win32_runtime.s defines and fills
// them with std handles instead; do not link this file there.
    .data
    .balign 8
    .globl it_stdout, it_stderr, it_stdin
it_stdout: .quad 0
it_stderr: .quad 0
it_stdin:  .quad 0

    .text
    .globl it_stdio_init
it_stdio_init:
    adrp    x0, :got:stdout
    ldr     x0, [x0, :got_lo12:stdout]
    ldr     x0, [x0]
    adrp    x1, it_stdout
    str     x0, [x1, :lo12:it_stdout]
    adrp    x0, :got:stderr
    ldr     x0, [x0, :got_lo12:stderr]
    ldr     x0, [x0]
    adrp    x1, it_stderr
    str     x0, [x1, :lo12:it_stderr]
    adrp    x0, :got:stdin
    ldr     x0, [x0, :got_lo12:stdin]
    ldr     x0, [x0]
    adrp    x1, it_stdin
    str     x0, [x1, :lo12:it_stdin]
    ret

    .section .init_array,"aw"
    .balign 8
    .quad it_stdio_init

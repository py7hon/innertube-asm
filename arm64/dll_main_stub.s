// DLL-only stub: win32_runtime.s references main from mainCRTStartup,
// which is dead code in the DLL but lld-link still wants the symbol.
    .text
    .globl main
main:
    mov w0, #0
    ret

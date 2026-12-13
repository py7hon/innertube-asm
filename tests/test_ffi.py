#!/usr/bin/env python3
"""Offline it_call checks against libinnertube.so (no request is sent)."""
import ctypes
import os
import sys

lib = ctypes.CDLL(os.path.abspath(sys.argv[1]))
lib.it_call.argtypes = [ctypes.c_char_p] * 4 + [ctypes.c_char_p, ctypes.c_uint64]
lib.it_call.restype = ctypes.c_int64


def check(name, mode, arg1, want):
    out = ctypes.create_string_buffer(4096)
    rc = lib.it_call(mode, arg1, None, None, out, len(out))
    assert rc == -2 and out.value == want, (name, rc, out.value)
    print(f"PASS  {name}")


check("ffi unknown mode message", b"nope", b"x", b"unknown it_call mode\n")
check("ffi bad id message", b"player", b"bad!", b"invalid id (allowed: A-Za-z0-9_-)\n")
check("ffi oversized mode", b"m" * 100000, b"x", b"unknown it_call mode\n")

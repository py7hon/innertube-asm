#!/usr/bin/env python3
"""Offline test suite for innertube-asm and innertube.dll."""
import argparse
import ctypes
import os
import subprocess
import sys


def default_bin():
    if os.name == "nt" and os.path.exists("innertube-asm.exe"):
        return os.path.abspath("innertube-asm.exe")
    return os.path.abspath("innertube-asm")


def check(name, cmd, exp_rc, exp_stdout=None, exp_stderr=None, stdin_data=None):
    res = subprocess.run(cmd, input=stdin_data, text=True, capture_output=True)
    assert res.returncode == exp_rc, f"{name}: rc={res.returncode} != {exp_rc}\nstderr={res.stderr}"
    if exp_stdout is not None:
        for needle in exp_stdout:
            assert needle in res.stdout, f"{name}: missing {needle!r} in stdout:\n{res.stdout}"
    if exp_stderr is not None:
        for needle in exp_stderr:
            assert needle in res.stderr, f"{name}: missing {needle!r} in stderr:\n{res.stderr}"
    print(f"PASS  {name}")


def test_dll(dll_path):
    lib = ctypes.CDLL(dll_path)
    lib.it_pick_audio.argtypes = [ctypes.c_char_p, ctypes.c_uint64, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint64]
    lib.it_pick_audio.restype = ctypes.c_int
    lib.it_pick_video.argtypes = [ctypes.c_char_p, ctypes.c_uint64, ctypes.c_uint64, ctypes.c_char_p, ctypes.c_uint64]
    lib.it_pick_video.restype = ctypes.c_int

    out = ctypes.create_string_buffer(8192)
    fix = open("tests/fixture.json", "rb").read()
    ref = open("tests/refused.json", "rb").read()

    rc = lib.it_pick_audio(fix, len(fix), 0, out, 8192)
    assert rc == 251 and out.value == b"https://example.com/original", (rc, out.value)

    rc = lib.it_pick_audio(fix, len(fix), 1, out, 8192)
    assert rc == 140 and out.value == b"https://example.com/aac", (rc, out.value)

    rc = lib.it_pick_video(fix, len(fix), 720, out, 8192)
    assert rc == 0 and out.value == b"https://example.com/v720p30", (rc, out.value)

    rc = lib.it_pick_audio(ref, len(ref), 0, out, 8192)
    assert rc == -3, rc
    print("PASS  dll exports (it_pick_audio, it_pick_video)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bin", default=default_bin())
    args = ap.parse_args()

    exe = args.bin
    check("audio default (251 original)", [exe, "dQw4w9WgXcQ", "--file", "tests/fixture.json"], 0,
          ["itag=251", "size=222", "opus=1", "loudness_db=-1.5", "url=https://example.com/original"])
    check("audio --aac (140)", [exe, "dQw4w9WgXcQ", "--aac", "--file", "tests/fixture.json"], 0,
          ["itag=140", "size=333", "opus=0", "url=https://example.com/aac"])
    check("video --video 720 (720p30)", [exe, "dQw4w9WgXcQ", "--video", "720", "--file", "tests/fixture.json"], 0,
          ["width=1280", "height=720", "init_end=500", "index_start=501", "index_end=1000", "url=https://example.com/v720p30"])
    check("url-only", [exe, "dQw4w9WgXcQ", "--url-only", "--file", "tests/fixture.json"], 0,
          ["https://example.com/original"])
    check("refused (LOGIN_REQUIRED)", [exe, "dQw4w9WgXcQ", "--file", "tests/refused.json"], 3,
          exp_stderr=["LOGIN_REQUIRED: Sign in to confirm you are not a bot"])
    check("invalid id", [exe, "bad!id"], 2,
          exp_stderr=["invalid id"])
    check("batch mode", [exe, "--batch", "--url-only", "--file", "tests/fixture.json"], 0,
          ["https://example.com/original\nhttps://example.com/original"],
          stdin_data="id1\nid2\n")

    check("selftest sha1", [exe, "--selftest"], 0,
          ["sha1(abc)=a9993e364706816aba3e25717850c26c9cd0d89d",
           "sha1()=da39a3ee5e6b4b0d3255bfef95601890afd80709"])
    check("--video before digit-leading id", [exe, "--video", "9bZkp7q19fQ", "--file", "tests/fixture.json"], 0,
          ["height=720"])
    check("dash-leading id after --", [exe, "--file", "tests/fixture.json", "--url-only", "--", "-abcdefghij"], 0,
          ["https://example.com/original"])
    check("batch reports failure", [exe, "--batch", "--url-only", "--file", "tests/refused.json"], 3,
          stdin_data="id1\nid2\n")
    check("batch bad id keeps line", [exe, "--batch", "--url-only", "--file", "tests/fixture.json"], 2,
          ["\n\nhttps://example.com/original"], stdin_data="bad!\nbad!\nid2\n")
    check("oversized input", [exe, "--no-cache", "--search", "\x01" * 3000], 2,
          exp_stderr=["input too long"])

    dll_path = os.path.join(os.path.dirname(exe), "innertube.dll")
    if os.name == "nt" and os.path.exists(dll_path):
        test_dll(dll_path)

    print("All tests passed.")


if __name__ == "__main__":
    main()

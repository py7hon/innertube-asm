#!/usr/bin/env python3
"""Benchmark for innertube-asm (offline parsing & optional live request)."""
import argparse
import ctypes
import json
import os
import statistics
import subprocess
import sys
import tempfile
import time


def default_bin():
    if os.name == "nt" and os.path.exists("innertube-asm.exe"):
        return os.path.abspath("innertube-asm.exe")
    return os.path.abspath("innertube-asm")


def build_large_fixture(path, n_formats=400):
    formats = []
    for i in range(n_formats - 2):
        formats.append({
            "itag": 251 if i % 3 == 0 else (140 if i % 3 == 1 else 136),
            "url": f"https://example.com/stream/{i}?x=1&y=2",
            "mimeType": 'audio/webm; codecs="opus"' if i % 3 != 2 else 'video/mp4; codecs="avc1.4d401f"',
            "contentLength": str(100000 + i),
            "approxDurationMs": "213061",
            "width": 1280,
            "height": 720 if i % 2 == 0 else 480,
            "fps": 60 if i % 2 == 0 else 30,
            "xtags": "BWFjb250EgZkdWJiZWQ",
            "audioTrack": {"id": f"lang.{i}", "audioIsDefault": False},
        })
    # Place target original track near the end to exercise full scan
    formats.append({
        "itag": 251,
        "url": "https://example.com/original",
        "mimeType": 'audio/webm; codecs="opus"',
        "contentLength": "3433755",
        "approxDurationMs": "213061",
        "loudnessDb": -1.5,
        "xtags": "BWFjb250EghvcmlnaW5hbA",
        "audioTrack": {"id": "en.4", "audioIsDefault": False},
    })
    formats.append({
        "itag": 136,
        "url": "https://example.com/v720p30",
        "mimeType": 'video/mp4; codecs="avc1.4d401f"',
        "width": 1280,
        "height": 720,
        "fps": 30,
        "initRange": {"start": "0", "end": "500"},
        "indexRange": {"start": "501", "end": "1000"},
    })
    payload = {"playabilityStatus": {"status": "OK"}, "streamingData": {"adaptiveFormats": formats}}
    with open(path, "w", encoding="utf-8") as f:
        json.dump(payload, f, separators=(",", ":"))
    return os.path.getsize(path)


def run_bench(exe, args, warmup, runs, expected_rc):
    cmd = [exe] + args
    for _ in range(warmup):
        res = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if res.returncode != expected_rc:
            raise RuntimeError(f"Command {cmd} exited with {res.returncode} (expected {expected_rc})")

    times_ms = []
    for _ in range(runs):
        t0 = time.perf_counter()
        res = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        t1 = time.perf_counter()
        if res.returncode != expected_rc:
            raise RuntimeError(f"Command {cmd} exited with {res.returncode} (expected {expected_rc})")
        times_ms.append((t1 - t0) * 1000.0)

    times_ms.sort()
    p50 = statistics.median(times_ms)
    mean = statistics.mean(times_ms)
    p95 = times_ms[min(len(times_ms) - 1, int(0.95 * len(times_ms)))]
    return {
        "min": times_ms[0],
        "p50": p50,
        "mean": mean,
        "p95": p95,
        "max": times_ms[-1],
        "rps": 1000.0 / mean if mean > 0 else 0.0,
    }


def main():
    ap = argparse.ArgumentParser(description="Benchmark innertube-asm")
    ap.add_argument("--bin", default=default_bin(), help="Path to innertube-asm binary")
    ap.add_argument("--runs", type=int, default=50, help="Measured runs per case (default: 50)")
    ap.add_argument("--warmup", type=int, default=5, help="Warmup runs per case (default: 5)")
    ap.add_argument("--live", metavar="VIDEO_ID", help="Also benchmark live network request")
    args = ap.parse_args()

    if not os.path.exists(args.bin):
        print(f"Binary not found: {args.bin}", file=sys.stderr)
        sys.exit(1)

    with tempfile.TemporaryDirectory() as tmpdir:
        large_path = os.path.join(tmpdir, "large_400.json")
        large_bytes = build_large_fixture(large_path, 400)

        cases = [
            ("fixture audio (251)", ["dQw4w9WgXcQ", "--file", "tests/fixture.json"], 0),
            ("fixture aac (140)", ["dQw4w9WgXcQ", "--aac", "--file", "tests/fixture.json"], 0),
            ("fixture video (720)", ["dQw4w9WgXcQ", "--video", "720", "--file", "tests/fixture.json"], 0),
            ("fixture refused", ["dQw4w9WgXcQ", "--file", "tests/refused.json"], 3),
            (f"large 400obj ({large_bytes // 1024}KB)", ["dQw4w9WgXcQ", "--file", large_path], 0),
            (f"large 400obj video", ["dQw4w9WgXcQ", "--video", "720", "--file", large_path], 0),
        ]

        print(f"Binary : {args.bin}")
        print(f"Config : warmup={args.warmup}, runs={args.runs} (wall-clock incl. process spawn)")
        print()
        header = f"{'Case':<28} {'min':>8} {'p50':>8} {'mean':>8} {'p95':>8} {'max':>8} {'runs/s':>8}"
        print(header)
        print("-" * len(header))

        for name, cmd_args, exp_rc in cases:
            stats = run_bench(args.bin, cmd_args, args.warmup, args.runs, exp_rc)
            print(
                f"{name:<28} "
                f"{stats['min']:>7.2f}m "
                f"{stats['p50']:>7.2f}m "
                f"{stats['mean']:>7.2f}m "
                f"{stats['p95']:>7.2f}m "
                f"{stats['max']:>7.2f}m "
                f"{stats['rps']:>8.1f}"
            )

        if args.live:
            print("\nLive network benchmark (5 runs, 1 warmup):")
            stats = run_bench(args.bin, [args.live, "--url-only"], 1, 5, 0)
            print(
                f"{'live ' + args.live:<28} "
                f"{stats['min']:>7.2f}m "
                f"{stats['p50']:>7.2f}m "
                f"{stats['mean']:>7.2f}m "
                f"{stats['p95']:>7.2f}m "
                f"{stats['max']:>7.2f}m "
                f"{stats['rps']:>8.1f}"
            )

        # Batch throughput: 100 IDs in a single process
        batch_input = "\n".join(f"vid_{i}" for i in range(100)) + "\n"
        t0 = time.perf_counter()
        res = subprocess.run(
            [args.bin, "--batch", "--url-only", "--file", large_path],
            input=batch_input,
            text=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        t1 = time.perf_counter()
        if res.returncode == 0:
            total_ms = (t1 - t0) * 1000.0
            per_item = total_ms / 100.0
            print(f"\nBatch 100x large 400obj     : total={total_ms:.2f}ms, {per_item:.3f}ms/item ({1000.0/per_item:.1f} items/s)")

        dll_path = os.path.join(os.path.dirname(args.bin), "innertube.dll")
        if os.name == "nt" and os.path.exists(dll_path):
            lib = ctypes.CDLL(dll_path)
            lib.it_pick_audio.argtypes = [ctypes.c_char_p, ctypes.c_uint64, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint64]
            lib.it_pick_audio.restype = ctypes.c_int
            lib.it_pick_video.argtypes = [ctypes.c_char_p, ctypes.c_uint64, ctypes.c_uint64, ctypes.c_char_p, ctypes.c_uint64]
            lib.it_pick_video.restype = ctypes.c_int

            out_buf = ctypes.create_string_buffer(8192)
            small_data = open("tests/fixture.json", "rb").read()
            large_data = open(large_path, "rb").read()

            print("\nIn-process DLL benchmark (zero CreateProcess, zero disk I/O):")
            for label, fn, arg, data in [
                ("dll fixture audio (251)", lib.it_pick_audio, 0, small_data),
                ("dll fixture video (720)", lib.it_pick_video, 720, small_data),
                ("dll large 400obj audio", lib.it_pick_audio, 0, large_data),
                ("dll large 400obj video", lib.it_pick_video, 720, large_data),
            ]:
                n_iters = 2000
                for _ in range(50):
                    rc = fn(data, len(data), arg, out_buf, 8192)
                    assert rc >= 0, f"{label} failed with {rc}"
                times_us = []
                for _ in range(n_iters):
                    t0 = time.perf_counter()
                    rc = fn(data, len(data), arg, out_buf, 8192)
                    t1 = time.perf_counter()
                    times_us.append((t1 - t0) * 1_000_000.0)
                times_us.sort()
                p50 = statistics.median(times_us)
                p95 = times_us[int(0.95 * len(times_us))]
                mean = statistics.mean(times_us)
                print(f"  {label:<26} min={times_us[0]:6.1f}  p50={p50:6.1f}  p95={p95:6.1f}  mean={mean:6.1f} us  ({1_000_000.0/p50:,.0f} p50/s)")


if __name__ == "__main__":
    main()

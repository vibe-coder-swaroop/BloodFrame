#!/usr/bin/env python3
"""Check a rendered video for flashing and, with --loop, a jump at the repeat.

Usage: python3 tools/check_video.py [--loop] VIDEO [...]   exit 1 on findings.
Looks at whole-frame brightness on a small grayscale copy. It can miss flashes
in a small area and is not a certified photosensitivity test.
"""
import subprocess, sys

W, H = 160, 90

def read(path):
    probe = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                            "stream=r_frame_rate", "-of", "csv=p=0", path],
                           check=True, capture_output=True, text=True).stdout.strip().rstrip(",")
    num, den = probe.split("/")
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", f"scale={W}:{H}",
                          "-pix_fmt", "gray", "-f", "rawvideo", "-"],
                         check=True, capture_output=True).stdout
    frames = [raw[i:i + W * H] for i in range(0, len(raw), W * H)]
    return frames, int(num) / int(den)

def flashes(levels, fps, step=25, limit=3):
    """Return the start time of the first second with more than `limit` flashes.

    A flash is a pair of opposite brightness swings of at least `step` (of 255)."""
    swings, low, high, direction = [], levels[0], levels[0], 0
    for i, value in enumerate(levels):
        low, high = min(low, value), max(high, value)
        if direction <= 0 and value - low >= step:
            swings.append(i); direction, high = 1, value
        elif direction >= 0 and high - value >= step:
            swings.append(i); direction, low = -1, value
    need = 2 * (limit + 1)
    for a, b in zip(swings, swings[need - 1:]):
        if (b - a) / fps <= 1.0:
            return a / fps
    return None

def difference(a, b):
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a)

def seam(frames):
    """Return (jump, usual) when last-to-first changes far more than normal steps."""
    steps = sorted(difference(a, b) for a, b in zip(frames, frames[1:]))
    usual = steps[int(len(steps) * 0.95)] if steps else 0.0
    jump = difference(frames[-1], frames[0])
    return (jump, usual) if jump > max(8.0, 3 * usual) else None

def main(args):
    loop = "--loop" in args
    paths = [a for a in args if a != "--loop"]
    if not paths:
        sys.exit("usage: check_video.py [--loop] VIDEO [...]")
    found = 0
    for path in paths:
        frames, fps = read(path)
        if not frames:
            sys.exit(f"{path}: no frames")
        at = flashes([sum(f) / len(f) for f in frames], fps)
        if at is not None:
            print(f"{path}: more than 3 flashes within 1s, from {at:.2f}s")
            found += 1
        bad = seam(frames) if loop else None
        if bad:
            print(f"{path}: loop jump {bad[0]:.1f} (usual step {bad[1]:.1f}, scale 0-255)")
            found += 1
    sys.exit(1 if found else 0)

if __name__ == "__main__":
    main(sys.argv[1:])

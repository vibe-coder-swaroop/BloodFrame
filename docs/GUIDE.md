# Guide

## Video settings

`video.json` holds `title`, `intro_frames`, `outro_frames`, `accent_r`, `accent_g` and `accent_b`.

## Timeline

Each `Sequence` has a clip, a start frame and a duration. A clip counts frames from zero.

```blood
out.push(Sequence { clip: .SlidingSquare, from: 0, duration: 60 })
```

## Animation

`tween(frame, from, len, distance)` returns 0 before `from`, `distance` after `from + len`, and eases between.

## Text

```blood
text("HELLO", 40, 40, 4, mut out)
```

The arguments are string, x, y and pixel size.

## New clip

Add a variant to `Clip`, draw it in `clip_rects`, then add a `Sequence` in `timeline`.

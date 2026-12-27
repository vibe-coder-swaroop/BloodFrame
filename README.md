# blood-video-engine

An early prototype of a code-to-video engine written in [Blood](https://github.com/anomalyco/blood).

## Requirements

Blood 0.0.25, Clang 16+ and FFmpeg.

## Use

```sh
blood test
bash render.sh   # writes out.mp4 (640x360, 30 fps)
```

Edit `video.json` to change the title, clip lengths and accent colour.

## Limits

- English text only (A-Z, 0-9, basic punctuation). Other characters may fail to render.
- Keep titles to about 23 characters.
- Each clip needs at least 2 frames.
- No images, audio or preview yet.

## Docs

- [Build plan](BUILD_PLAN.md)
- [Styles plan](STYLES_PLAN.md)
- [Guide](docs/GUIDE.md)
- [Remotion comparison](docs/COMPARISON.md)

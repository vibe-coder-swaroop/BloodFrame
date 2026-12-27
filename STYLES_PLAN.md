# Styles plan

Goal: many distinct visual styles on one engine.

## How Lemo-Opuscar creates styles

Reference: https://github.com/lemomo-ai/lemo-opuscar

- Each style has a written style guide covering look, materials, colour, type, motion, camera, sound, signature moves, pitfalls, engine and variations.
- A coding agent follows the guide and writes code for each film. A style is not a fixed filter.
- A directing guide covers brief, story, look test, sound, rhythm and review.
- Demos use JavaScript and browser rendering, with shared libraries in `core/`.

## License rule

Its docs are CC BY-NC 4.0. Films made with them may be commercial, but putting the docs, whole or adapted, into a product or service needs a commercial license. Its code is MIT (keep the notice). Fonts, music and other assets have their own terms.

**So: write our own style guides and code. Do not copy or adapt their guides, demos or names of demo films.**

## Our design

A style is data plus a few drawing functions. The same scene content can render in any style.

```
Style
  palette      background, ink, accents
  surface      flat, paper grain, grid, glow
  stroke       width, jitter, dashes
  type         font, reveal animation
  motion       easing or spring, frame stepping
  camera       pan, zoom, shake
  transition   fade, wipe, page turn
  post         dither, halftone, scanlines, bloom
  audio        sound set (later)
```

Files: `styles/<name>/style.json`, `GUIDE.md`, `demo.json`, plus Blood code only for moves JSON cannot express.

## Engine pieces, in order

1. RGBA canvas, paths, anti-aliased strokes.
2. Style loader and seeded random numbers (same seed, same picture).
3. Stroke draw-on, jitter, dashes.
4. Noise textures (`pkg/noise`).
5. Post effects: dither, scanlines, halftone, glow.
6. Camera transforms and layered parallax.
7. TrueType text.
8. Brush and particle systems.
9. Images, masks, blend modes.
10. 3D renderer (`pkg/gpu`, `pkg/shader`; untried).

## Style families

| Family | Needs pieces | Difficulty | First style to build |
|---|---|---|---|
| Data and maps | 1, 2, 7 | Low | Animated bar and line charts |
| Line diagrams | 1-3, 6 | Low | Blueprint |
| Games | 1, 2 | Low | Pixel art |
| Screens and interfaces | 1, 5, 7 | Low | Terminal |
| Light and lines | 1-3, 5 | Medium | Neon |
| Graphic and type | 1, 6, 7 | Medium | Kinetic typography |
| Sketch and board | 1-4, 7 | Medium | Whiteboard |
| Print | 4, 5, 9 | Medium | Risograph |
| Film and tape | 4, 5, 9 | Medium | Silent film |
| Edit and documentary | 6, 7, 9 | Medium | Captioned news |
| Cartoons | 1, 3, 6, 9 | High | Flat mid-century |
| Traditional crafts | 4, 8, 9 | High | Paper cut |
| Painting | 4, 8, 9 | High | Watercolour |
| Instruments and evidence | 5, 9, 10 | High | Thermal camera |
| 3D and miniature | 10 | Very high | Low-poly island |

## Steps for each style

1. Write our own guide from public references.
2. Render one still and compare it with the intent.
3. Add motion and a 10 second demo.
4. Save frame hashes as a regression test.
5. Record licenses of every asset.

## Release order

1. Blueprint, pixel art, terminal, bar charts.
2. Neon, whiteboard, kinetic type, captioned news.
3. Print and film looks.
4. Painting, crafts, 3D.

# Comparison with Remotion (27 December 2026)

Based on the Remotion API index at https://www.remotion.dev/docs/api and this repository.

| Area | Remotion | This engine |
|---|---|---|
| Authoring | React components | Blood functions |
| Timeline | Sequence, Loop, Freeze | Sequence only |
| Animation | interpolate, spring, Easing, colour interpolation | one smoothstep tween |
| Graphics | Browser rendering, shapes, paths | rectangles |
| Text | Web and Google fonts | 5x7 English bitmap font |
| Media | Images, video, audio, GIF, Lottie, Rive | none |
| 3D and effects | Three.js, Skia, motion blur, transitions | fade to black |
| Captions | Captions and Whisper packages | none |
| Preview | Studio and Player | none |
| Cloud rendering | Lambda, Cloud Run | none |
| Settings | Input props, Zod schemas | fixed JSON fields |

This engine does not yet exceed Remotion in features.

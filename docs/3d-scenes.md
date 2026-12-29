# Lit 3D scenes and animation clips

`core/scene3d.blood` adds lighting, keyframed animation clips, and parented objects to the
software 3D path. It sits next to the older `core/mesh3d.blood` (three spinning primitives),
which is unchanged.

## What you get

| Feature | Details |
|---|---|
| Lights | `ambient`, `directional`, `point` (inverse-square falloff with `range`), and `spot` (`cone_deg` with a soft edge) |
| Shading | Lambert diffuse plus Blinn-Phong specular per object (`specular`, `shininess`), flat per face |
| Shapes | `cube`, `pyramid`, `octahedron`, `sphere` (6 rings × 12 segments), `plane` (two-sided floor) |
| Animation clips | Keyframed position, Euler rotation, and scale; smoothstep easing (or linear with `smooth: false`); optional looping |
| Clip assets | Named clips in `clip_library(name)`, or JSON clips (`Clip3Def`) converted with `clip_from_def` |
| Scene graph | `parent` links by object name; child position follows the parent's rotation and scale |
| Camera | Orbit `yaw_deg` and `pitch_deg` around the origin at `dist`, with `focal` in pixels |
| Transparency | Per-object `opacity`, alpha-blended after the painter's sort |

## Use it in a film

`scene3d` is exposed as the `lit_scene_3d` film layer. The layer's `shape` field picks the preset:

```json
{
  "layers": [
    { "kind": "lit_scene_3d", "from": 0, "duration": 90, "shape": "studio_orbit" }
  ]
}
```

- `studio_bounce` (default; also used when `shape` is `circle` or empty): floor, warm
  directional key, animated spotlight, blue point fill, a bouncing sphere, and a tumbling
  octahedron.
- `studio_orbit`: floor, warm key, blue point light, a spinning cube hub, and a bouncing moon
  child parented to the hub.

The scene loops on its own clips, so `duration` controls how much of that loop you show.

## Use it in Blood code

```blood
let clip = clip_new("hop", true)
let clip = clip_key(clip, 0.0, sc_v3(0.0, 0.0, 0.0), sc_v3(0.0, 0.0, 0.0), 1.0)
let clip = clip_key(clip, 0.5, sc_v3(0.0, -1.0, 0.0), sc_v3(0.0, 180.0, 0.0), 1.0)
let clip = clip_key(clip, 1.0, sc_v3(0.0, 0.0, 0.0), sc_v3(0.0, 360.0, 0.0), 1.0)

let lights: Vec<Light3> = []
lights.push(Light3 { kind: "point", pos: sc_v3(2.0, -2.0, -1.0), dir: sc_v3(0.0, 0.0, 0.0),
    r: 1.0, g: 0.9, b: 0.8, intensity: 5.0, range: 9.0, cone_deg: 0.0 })
let objects: Vec<Object3> = []
objects.push(Object3 { name: "ball", shape: "sphere", clip: "hop", parent: "",
    base: Pose3 { pos: sc_v3(0.0, 0.0, 0.0), rot: sc_v3(0.0, 0.0, 0.0), scale: 1.0 },
    r: 0.9, g: 0.4, b: 0.2, specular: 0.6, shininess: 40.0, opacity: 1.0 })
let scene = Scene3 { cam: Cam3 { dist: 7.0, focal: 150.0, yaw_deg: 0.0, pitch_deg: 10.0, cx: 160.0, cy: 110.0 },
    lights, objects }
render_scene3(mut canvas, scene, t_seconds)
```

The `clip` argument of an object names a clip in `clip_library`. To use your own clip, add an
arm there, or call `clip_sample` yourself and set the object's `base` pose each frame.

## JSON clip assets

`Clip3Def` derives `std.Json`, the same way the 2D `CustomAnimDef` does:

```json
{
  "name": "hop",
  "looped": true,
  "smooth": true,
  "keys": [
    { "t": 0.0, "scale": 1.0 },
    { "t": 0.5, "y": -1.0, "ry": 180.0 },
    { "t": 1.0, "ry": 360.0 }
  ]
}
```

Decode it with `std.json`, then call `clip_from_def`. Hooking JSON clips into `video.json` (the
way 2D custom animations already work) is a planned next step, not yet wired.

## Conventions

- Units are scene units and Y points down. The `sphere` shape has radius 1 at its origin.
- Euler angles are degrees and apply X, then Y, then Z (the same order as `mesh3d.blood`).
- Hierarchies compose positions exactly, but rotations add. That is accurate for one axis at a
  time and drifts when parent and child both rotate on different axes. Quaternions are the fix
  and are not yet implemented.
- Clip keys must be in increasing time order.
- Rendering is frame-pure: the same scene, clips, and time give the same pixels. Nothing reads
  the clock or a random source.

## Limits (be aware)

- Shading is flat per face, so spheres show facets. Smooth (per-vertex) normals are the next
  quality step.
- No shadows and no environment lighting yet.
- Back-face culling assumes objects are convex. Concave shapes can show ordering artifacts
  because the sort is per triangle.
- The painter's sort is per triangle, not per pixel. Triangles that intersect each other can
  sort wrongly.
- No mesh import (OBJ or glTF) yet, so the shape list is fixed.

## Status

The module compiles against this repository's Blood conventions, but the Blood 0.0.25 toolchain
could not be downloaded in the development sandbox, so it has **not** been compiled or run
there. Before merging, run `blood` on `engine_tests.blood` (the test
`v0.12 lit 3D scene: clips loop, parenting composes, lights shade, and frames are pure`) and
render `lit_scene_3d` with `render.sh` to confirm the output visually.

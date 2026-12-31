# Lit 3D scenes

`core/scene3d.blood` (renderer, clips, lights, scene graph) and `core/scene3d_mesh.blood`
(indexed meshes, built-in shapes, OBJ import) provide lit 3D scenes for BloodFrame. The older
`core/mesh3d.blood` (three spinning primitives) is unchanged.

## What you get

| Feature | Details |
|---|---|
| Lights | `ambient`, `directional`, `point` (inverse-square falloff with `range`), `spot` (`cone_deg` with a soft edge) |
| Shading | Lambert diffuse plus Blinn-Phong specular, computed per vertex and interpolated (Gouraud) |
| Visibility | Z-buffer. Opaque results do not depend on object order |
| Transparency | Objects with `opacity` < 1 are drawn after opaque ones. They are depth-tested and blended, not depth-written |
| Meshes | Indexed meshes with separate position and normal indices. Smooth normals on `sphere`; flat normals on the boxes and `plane` |
| Built-in shapes | `cube`, `pyramid`, `octahedron`, `sphere` (6 rings × 12 segments), `plane` (two-sided floor) |
| OBJ import | `parse_obj(text, name)`: `v`, `vn`, `f` with `v`, `v/vt`, `v//vn`, `v/vt/vn`. Polygons are fan-triangulated. Negative indices work |
| Animation clips | Keyframed position, Euler rotation, and scale. Smoothstep easing (or linear with `smooth: false`). Looping |
| Clip assets | Named clips in `clip_library(name)`, or JSON clips (`Clip3Def`) converted with `clip_from_def` |
| Scene graph | Parent links by object name. Transforms compose with 3×3 matrices, so child rotations are exact |
| Camera | Orbit `yaw_deg` and `pitch_deg` around the origin at `dist`, with `focal` in pixels |

## Use it in a film

`lit_scene_3d` is a film layer. Its `shape` field picks a preset:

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

Presets loop on their own clips, so `duration` controls how much of the loop you show.

## Use it in Blood code

```blood
let clip = clip_new("hop", true)
let clip = clip_key(clip, 0.0, sc_v3(0.0, 0.0, 0.0), sc_v3(0.0, 0.0, 0.0), 1.0)
let clip = clip_key(clip, 0.5, sc_v3(0.0, -1.0, 0.0), sc_v3(0.0, 180.0, 0.0), 1.0)
let clip = clip_key(clip, 1.0, sc_v3(0.0, 0.0, 0.0), sc_v3(0.0, 360.0, 0.0), 1.0)

let lights: Vec<Light3> = []
lights.push(Light3 { kind: "point", pos: sc_v3(2.0, -2.0, -1.0), dir: sc_v3(0.0, 0.0, 0.0),
    r: 1.0, g: 0.9, b: 0.8, intensity: 5.0, range: 9.0, cone_deg: 0.0 })

// Bring in an OBJ model as a mesh the scene can reference as "obj:<name>".
let loaded = parse_obj(obj_text, "rock")
let meshes: Vec<Mesh3> = []
meshes.push(loaded.mesh)

let objects: Vec<Object3> = []
objects.push(Object3 { name: "ball", shape: "sphere", clip: "hop", parent: "",
    base: Pose3 { pos: sc_v3(0.0, 0.0, 0.0), rot: sc_v3(0.0, 0.0, 0.0), scale: 1.0 },
    r: 0.9, g: 0.4, b: 0.2, specular: 0.6, shininess: 40.0, opacity: 1.0 })
objects.push(Object3 { name: "rock", shape: "obj:rock", clip: "", parent: "ball",
    base: Pose3 { pos: sc_v3(1.5, 0.0, 0.0), rot: sc_v3(0.0, 0.0, 0.0), scale: 0.5 },
    r: 0.6, g: 0.6, b: 0.6, specular: 0.1, shininess: 8.0, opacity: 1.0 })

let scene = Scene3 {
    cam: Cam3 { dist: 7.0, focal: 150.0, yaw_deg: 0.0, pitch_deg: 10.0, cx: 160.0, cy: 110.0 },
    lights, objects, meshes,
}
render_scene3(mut canvas, scene, t_seconds)
```

`parse_obj` returns `ObjLoad { mesh, errors }`. `errors` counts malformed lines and faces that
were skipped. Check it before you trust the model.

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

Decode it with `std.json`, then call `clip_from_def`. Hooking JSON clips into `video.json`, the way
2D custom animations already work, is not wired yet.

## Conventions

- Units are scene units. Y points down. The `sphere` shape has radius 1 at its origin.
- Euler angles are degrees and apply X, then Y, then Z. The matrix is Rz · Ry · Rx.
- Clip keys must be in increasing time order.
- Rendering is frame-pure: the same scene, clips, and time give the same pixels. Nothing reads
  the clock or a random source.

## Limits

- Shading is per vertex (Gouraud), so specular highlights on large triangles can look soft.
  Per-pixel shading is not done.
- No textures or UVs. Objects have a flat colour, and meshes have no material slot.
- No shadows, environment lighting, or PBR (metallic-roughness) yet.
- Built-in shapes are rebuilt on every frame. Caching is not done.
- The orbit camera is fixed. Camera keyframes are not done.
- glTF import and export are not done. OBJ is the only mesh format.
- The painter's sort is gone, but the z-buffer has no anti-aliasing.

## Status

The code has **not** been compiled or run. The Blood 0.0.25 toolchain could not be downloaded in
the development sandbox. Before merging, run `blood` on `engine_tests.blood`. Check these tests:

- `v0.12 lit 3D scene: clips loop, parenting composes, lights shade, and frames are pure`
- `v0.13 OBJ import: fan triangulation, negative indices, flat normals, and malformed records`
- `v0.13 z-buffer: opaque results do not depend on object order`

Then render `lit_scene_3d` with `render.sh` to check the picture.

## Modelling tools

- `mesh_lathe(name, profile, segs)` spins a profile (x = radius, y = height) around the Y axis.
- `mesh_extrude(name, outline, depth)` thickens a flat outline that does not cross itself.

Add the mesh to `Scene3.meshes` and give an object the shape `obj:<name>`.
The `studio_model` preset shows both. These are Blood functions, not JSON settings yet.

## Models from JSON

Give a `lit_scene_3d` layer a `models` list (see `examples/models_3d.json`).

- `tool`: `lathe` or `extrude`. `profile`: points with `x` and `y` (y points down).
- `tool`: `sweep` makes a round tube. `path`: points with `x`, `y`, `z`. Optional `radius` (default 0.15); `segments` sets its sides.
- Optional: `x`, `y`, `z`, `scale`, `spin`, `red`, `green`, `blue` (0 to 1), `depth` (extrude), `segments` (lathe).

A model with an unknown tool, too few points or another bad value stops the render with a message.
Limits: 16 models, 128 points each, 96 segments.

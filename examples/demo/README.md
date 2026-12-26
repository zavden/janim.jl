# demo/ — things Janim does that Manim cannot

Fifteen short scenes (9–23 s, 1280×720) for demonstration: each is built
around ONE capability that neither ManimCE nor ManimGL has — the layer
compositor and everything built on it (masks, blend modes, effects, a
camera per layer), plus SciML physics inside an updater and a cloud of
a million particles.

Comments, Janim API identifiers and on-screen text (labels, captions,
titles) are in **English**. Original Spanish-commented files are preserved
as `*.es.jl`; the original guide is [README.es.md](README.es.md).

## How to render them

From the repository root, each file is a complete scene with its own
entry point:

```bash
julia --project=. examples/demo/03_portals.jl
```

or through the CLI with a warm daemon (a frame in ~17 ms, a whole video
without paying Julia's startup cost):

```bash
bin/janim render examples/demo/03_portals.jl -qm
bin/janim frame  examples/demo/03_portals.jl 90 f.png -qm
bin/janim preview examples/demo/09_reflection.jl      # the live window
```

**Three demos do not render: 04, 10 and 12.** Their entry points request
motion blur inside the render loop (`motion_blur = 4` in 04,
`motion_blur = 8` in 10 and 12), which the engine does not support:
`Scene` with `motion_blur > 1` raises an error. They are preserved with
those entry points to show how it would be written; for a single blurred
frame, the engine offers `render_frame_motion`, which averages subframes
on the CPU. Removing `motion_blur` from the entry point makes 04 render
with single exposures.

The compositor's blur pass holds a radius of 63 px (σ = 21 px). A wider
σ — the widest level (σ, 2σ, 4σ) of a `Bloom` at 720p, for example — runs
as a tent and a Gaussian sampled every few pixels and comes out as asked;
until 2026-12 it was cut at 63 px, slightly narrower, with a
`gaussian-kernel-radius-limit` warning.

## Index

| # | file | what only Janim can do | duration |
|---|---|---|---|
| 01 | `01_multicam.jl` | **One camera per layer**: four views of the SAME 3D world, each with its own z-buffer, updaters running only once. `examples/scenes/11_multicam_views.jl` as-is. | 14 s |
| 02 | `02_pendulum_glow.jl` | **SciML physics in an updater + an additive layer with Bloom + an animated mask**: the double pendulum from `examples/scenes/03_field_and_chaos.jl`, without field lines and with the full grid; the trail joins with `set_points_smoothly!`, the bob has a `GlowDot` behind it (round per-fragment halo), and the spotlight following the tip is a `crop` with `feather`. | 23 s |
| 03 | `03_portals.jl` | **Masked multicamera in 2D**: a rosette in the center (the scene camera) and two IDENTICAL ×3 magnifiers at the sides — a circle and a star that SPINS in place — each with a camera chasing its dot (an updater on the `CameraFrame`); the portal's shape is only the mask (`window` + `crop`), so it can rotate while the image stays upright. | 14 s |
| 04 | `04_lorenz_glow.jl` | **10⁶ `GlowDots` particles + `:add` + Bloom** (and motion blur in the entry point: see above). This is `examples/scenes/10_lorenz_glow.jl` with that entry point. | 14 s |
| 05 | `05_rack_focus.jl` | **Per-layer depth of field** (`Dof`): five formulas at five depths; focus travels from nearest to farthest by writing a number, with parallax as a bonus. | 13 s |
| 06 | `06_broadcast.jl` | **Editor effects** (`Glitch`, `CRT` with `roll`, `VHS`, `ColorAdjust`) over a formula that keeps morphing underneath; every dial returns to zero, an exact no-op. | 20 s |
| 07 | `07_text_mask.jl` | **Text masking a lit 3D render**: “JANIM” clips a sea of waves seen through its own camera, ending with an opening-title flight through the “I”. | 13 s |
| 08 | `08_light_vs_pigment.jl` | **Blend modes in linear light**: R+G+B = white with `:add`, C×M×Y = black with `:multiply`, each disc in its own layer, light discs in a precomposition with Bloom. | 12 s |
| 09 | `09_reflection.jl` | **A real reflection**: a flipped copy in a layer with `Wave` (animated phase), `Blur`, `opacity` and a feathered `Mask` that fades it with distance; moon and stars with Bloom, adjustment `Vignette`. | 13 s |
| 10 | `10_motion_blur.jl` | **Motion blur** (`motion_blur = 8, shutter = 0.5`) as it would be written: state advances between sub-exposures, so the wheel, orbits and camera sweep blur along their actual trajectories. Does not render: see above. | 9 s |
| 11 | `11_chase_camera.jl` | **Chase and minimap**: a comet on a trefoil knot with the main camera orbiting, a CHASE camera driven by an updater (what requires a `ZoomedScene` in CE), and an overhead minimap in a square window; the HUD stays put with `fix_in_frame!`. `examples/scenes/12_chase_camera.jl` with ten more seconds of flight. | 22 s |
| 12 | `12_motion_blur.jl` | **Motion blur**, the “Welcome to JANIM” title variation (`motion_blur = 8, shutter = 0.5`). Does not render: see above. | — |
| 13 | `13_four_baubles.jl` | **A ray tracer as a layer effect** of its own: four mirror balls that touch, and a ×500 zoom into the fractal their reflections make. No mesh, no texture. | 13 s |
| 14 | `14_three_dots.jl` | **A million copies of the three-body problem**, integrated on the threads and counted as light into an array that an `ImageMobject` shows, with `Bloom`. Run it with `-t 6`. | 12 s |
| 15 | `15_million_pendulums.jl` | **A double pendulum per pixel** (921,600), integrated in an updater; the formula of the island that never flips is derived on top, and the count is read from the simulation. Run it with `-t 6`. | 13 s |

## What it takes to make them look right (and why)

- **One disc per layer** (08). Within a layer, mobjects cover one another;
  the blend mode acts between the whole layer and what lies below.
  If all three discs shared a layer, `:add` would add nothing.
- **The mask is not drawn; the rim is** (03, 07). The clipping shape is
  filled white and belongs to no content layer; the visible border is
  ANOTHER stroke-only mobject in a layer above.
- **A star's bounding-box center is not its center** (03). `rotate!`
  pivots around `get_center` (the box), which on a five-pointed star is
  0.2 units above the real center: the star orbited instead of spinning.
  Placing and rotating it around `get_real_center_of_mass` (the exact
  centroid, unique to Janim) fixes this. Because `window =` places the
  image in the mobject's BOX, a rotating star would wobble the image by
  ±0.2 units: that layer's window is an invisible fixed square, and the
  star is only the mask.
- **A tail matching the stroke is invisible** (03). A yellow
  `TracingTail` over the gradient rosette disappeared when crossing
  the yellow lobe; a thicker white tail reads clearly in all three views.
- **Two animations on the same mobject overwrite each other** (07).
  Each writes the entire state, so simultaneous `FadeOut` and `animate`
  on the rim left it stationary. One `animate` with two operations
  (`(blowup!, 90.0), dim!`) does both.
- **σ had a ceiling** of 0.23 units at 720p (21 px) when these demos
  were tuned; that is why demo 05's `Dof` uses `max_sigma = 0.23`. A
  larger one is now a truly wider blur, not a truncated one.
- **A truncated Bloom made SQUARE halos** (02). Before the wide kernel,
  the pyramid's 4σ level with `sigma = 0.16` requested 58 px, and the
  kernel cut it at ±63: a truncated Gaussian is almost a box, and a
  separable H+V box around a bright point is a square. It was
  unnoticeable on a long stroke, but obvious on the bob. The demo keeps
  the fix of then: `sigma = 0.055` (all three levels fit) and a
  `GlowDot` behind the bob, a round per-fragment halo.
- **The initial state already drawn** (02). Rod, bobs and spotlight are
  placed at the initial state's positions BEFORE starting the integrator:
  nothing starts at the origin and jumps a frame later.

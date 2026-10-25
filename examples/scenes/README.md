# Janim examples — the potential in four scenes

Each file defines `construct(scene)` and renders to 720p into `output/`:

    julia --project=. examples/scenes/NN_name.jl

| # | scene | what it shows | dur. |
|---|---|---|---|
| 01 | `01_sets.jl` | set theory with MASKS (`crop`: A∩B, A∖B, B∖A, A∪B lit by real cut-outs), morphing Tex titles | ~19 s |
| 02 | `02_quadratic.jl` | deriving the quadratic formula in 5 steps: ONE formula morphing glyph by glyph, a step counter and footnotes | ~22 s |
| 03 | `03_field_and_chaos.jl` | the whole 2D stack: Tsit5 streamlines, a DiffEq double pendulum in an updater, a trail with Bloom on an `:add` layer, a spotlight = an ANIMATED mask following the pendulum, background DOF, an animated transition blur, and the finale: gradient descent (ForwardDiff) down to a star | ~62 s |
| 04 | `04_space.jl` | the whole 3D stack: a sea of waves (an animated surface with analytic normals), a lit sphere and torus, depth-tested rings, a quaternion camera orbiting with choreographed φ and zoom, a morphing `fix_in_frame` HUD | ~60 s |

## The design examples (05–07)

Where 01–04 show what the engine can do, these three show **why it is built
the way it is**. Each one is an honest A/B: the same content, twice, with one
design decision as the only difference.

| # | scene | the decision it shows |
|---|---|---|
| 05 | `05_design_layers.jl` | **Per-layer effects.** Manim draws everything into the final framebuffer in z order, so there is nowhere to apply a blend mode or a blur "to this group only". The left half is drawn flat; the right half is the SAME three shapes through the compositor, with the background blurred and the middle one in `:multiply`. |
| 06 | `06_design_map.jl` | **The coordinate map is derived, not stored.** Two identical planes get the same scale, shift and rotation. The yellow dot asks `c2p(1,1)` every frame and stays on the gridlines' crossing; the red one was computed ONCE beforehand — which is exactly what a cached map does — and drifts. |
| 07 | `07_design_contract.jl` | **The interpolation contract.** A thermometer type defined in USER CODE, given the four contract lines, animated by the ordinary `animate` alongside a plain circle in the same `AnimationGroup`. Not a line of `animation/` knows it exists. It also documents the two mistakes that are easy to make: a `copy` that forgets the position, and a `get_family` that forgets to include itself. |

The two long ones (03, 04) are rendered with `render_parallel` (4 processes).

A scene-writing lesson: a mobject whose points are
CREATED by an updater (trails, optimised curves) must be born with its FINAL
style — `set_points…` rebuilds the style from the mobject's defaults, so
"appearing" by raising only the alpha rows has no effect on it; and the
updater has to be frozen BEFORE a FadeOut or it re-stamps the style every
frame.

The scenes' titles, labels, notes and comments are in English. The original
Spanish versions are preserved alongside them as `*.es.jl`.

## 09 · The smooth trail

`09_pendulum_trail.jl` — one double pendulum with its trail drawn TWICE
from the same samples: polygonal on the left, `make_smooth!` on the
right. It deliberately samples at 20 fps: with fine sampling the polyline
already fools the eye, and this shows what happens when an object moves
quickly between frames.

## 10 · The Lorenz attractor

`10_lorenz_glow.jl` — a million particles (`GlowDots`, 100³) whose
updater mutates points IN PLACE, on an `:add` layer with gentle Bloom.
Color is the initial condition (the original z band, 3b1b colormap):
watching the bands mix IS watching sensitivity to initial conditions.
The glow-versus-Bloom recipe is measured: in volumetric clouds,
per-fragment glow wins on cost and readability.

## 11 · Four cameras, one world

`11_multicam_views.jl` — a 3D editor panel built with the compositor
primitive: four layers sharing the SAME vector of mobjects, each with
its own `CameraFrame` (`camera =`) and on-screen rectangle (`window =`).
Each view is a real render with its own z-buffer — the satellite threading
the torus hides behind the tube in some views while remaining visible
in others — and updaters run ONCE per frame even though the world is in
four layers (the live list is deduplicated by identity).

## 12 · Chase and minimap

`12_chase_camera.jl` — a comet travels along a trefoil knot with three
views at once: the main camera orbiting through `animate`, a CHASE camera
whose updater attaches it to the comet
(`add_updater!(cam, f -> move_to!(f, …))` — what requires a `ZoomedScene`
in CE), and an overhead minimap in a SQUARE window showing the central
crop. The entire HUD uses `fix_in_frame!` and stays put while the main
camera flies; the trail is ONE `TracedPath` shared by all three layers,
recording one point per frame, not three.

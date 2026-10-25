# Gallery — five ported Manim classics and the effects gallery

These are the canonical minimal API examples: each file teaches one
mechanism and nothing else. Each scene declares `KEY_FRAMES` and
`RESOLUTION`, and running it on its own writes one PNG per keyframe,
so you can LOOK at what it does.

| Scene | Manim original | What it teaches |
|---|---|---|
| `01_square_to_circle.jl` | SquareToCircle (getting-started guide) | play!/Transform/FadeOut, fill+stroke style |
| `02_warp_square.jl` | WarpSquare (example_scenes) | apply_points_function! as a Transform target |
| `03_updaters.jl` | UpdatersExample (CE docs) | time-based and tracking updaters; add! + wait! |
| `04_tex_transform.jl` | TexTransformExample | Tex + glyph-by-glyph morphing |
| `05_lagged_start.jl` | LaggedStartExample | LaggedStart/cascades with lag_ratio |
| `06_effects.jl` | — | the eleven layer effects, one per 0.6 s act on the same plate |

Run each file on its own from the repository root:

    julia --project=. examples/gallery/01_square_to_circle.jl

or through the CLI, like any scene:

    bin/janim render examples/gallery/01_square_to_circle.jl -ql

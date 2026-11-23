# Course 4 — The reference

Courses 1 through 3 teach you to use the engine. This one is different:
each lesson exhaustively explores a family of exported Janim names,
in a file you can run and inspect.

For now, the course has the shape zoo and the first two lessons of the
animation zoo:

```bash
julia --project=. examples/tutorial/c4_01_shape_zoo/01_every_flat_shape.jl
julia --project=. examples/tutorial/c4_01_shape_zoo/02_groups_and_the_base.jl
julia --project=. examples/tutorial/c4_01_shape_zoo/03_composed_mobjects.jl
julia --project=. examples/tutorial/c4_01_shape_zoo/04_poles_and_hulls.jl
julia --project=. examples/tutorial/c4_02_animation_zoo/01_composed_animations.jl
julia --project=. examples/tutorial/c4_02_animation_zoo/02_steady_pen.jl
```

Run it like any other tutorial lesson (see this folder's `README.md`).

## The chapters

| chapter | lesson | coverage |
|---|---|---|
| `c4_01_shape_zoo` | `01_every_flat_shape.jl` | the flat 2D constructors, all in one frame, each labeled with its name |
| `c4_01_shape_zoo` | `02_groups_and_the_base.jl` | `VMobject`/`VGroup`/`Group`, the path API (`start_new_path!`, `add_line_to!`, `add_arc_to!`, `add_subpath!`, `set_points_*`, `make_smooth!`/`make_jagged!`), and `VMobject(:Tag; …)`, the raw constructor underlying the zoo (`vmob` is its alias): the extension point |
| `c4_01_shape_zoo` | `03_composed_mobjects.jl` | `TangentialArc`, `ArcPolygonFromArcs`, `SampleSpace`, `Disk3D`, `Variable`, `ExponentialValueTracker`, `AnimatedBoundary` |
| `c4_01_shape_zoo` | `04_poles_and_hulls.jl` | `LabeledPolygram` at its pole of inaccessibility, `ConvexHull3D` of a cloud of points |
| `c4_02_animation_zoo` | `01_composed_animations.jl` | ten animations composed of others: by words, by letters backwards, with a cursor, `SpiralIn`, the flashes, the `…Around` family, `ClockPassesTime` |
| `c4_02_animation_zoo` | `02_steady_pen.jl` | `ShowCreation(m; by_length = true)`: the same speed along the whole path instead of the same time per curve; the moving end is cut square |

## Why an exhaustive reference helps

The other three courses select topics. That leaves gaps nobody sees until
someone looks for them, revealing things worth keeping in view:

- **`Group` transforms and animates** as in Manim CE and ManimGL: it
  traverses members that know how to move and leaves the others alone.
- **An `Arrow` is painted with `fill_color`, not `color`** — it is drawn
  through its fill. ManimGL does the same.
- **The same applies to `Dot`**: `Dot(p; color = …)` comes out white;
  use `fill_color`.

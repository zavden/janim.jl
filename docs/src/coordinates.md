# Coordinate systems

An axis system is a mobject like any other — it can be moved, scaled, faded and
animated — plus a MAP between data coordinates and scene coordinates.

```julia
ax = Axes((-3.0, 3.0, 1.0), (-2.0, 2.0, 1.0); width = 8, height = 5,
          include_numbers = true)
add!(scene, ax)
```

Each range is `(min, max, step)`. By name, as ManimCE writes them,
`Axes(; x_range = (-3, 3, 1), y_range = (-2, 2, 1))` is the same; every
coordinate system takes both forms.

## The map

Everything hangs off one function, so there is one definition and one place for
it to be wrong:

```julia
c2p(ax, 1.5, 0.7)          # data → scene point   (coords_to_point)
p2c(ax, point)             # scene point → data   (point_to_coords)
get_origin(ax)             # where (0, 0) lands
get_unit_size(axis)        # scene units per data unit
```

`get_origin` is NOT the centre of the frame, and not the centre of the axes
either unless the ranges happen to be symmetric: `Axes((0, 10, 1), (0, 5, 1))`
has its origin in the bottom-left corner of the grid.

The maps take arrays too, as ManimGL's do, and every element is the scalar
call:

```julia
c2p(ax, xs, ys)            # a Vector{Point3f}
xs, ys = p2c(ax, points)   # two vectors
n2p(axis, xs)              # number_to_point over an array, its shape kept
```

**Anything you place on a plot goes through `c2p`.** That is what keeps a
label, a dot and a graph agreeing with each other when the axes move.

## Plotting

```julia
graph = plot(ax, x -> x^2; color = BLUE, stroke_width = 3)
add!(scene, graph)

plot(ax, sin; x_range = (-PI, PI), n = 200)
```

`n` is the number of sample points. The result is an ordinary VMobject, so
[`ShowCreation`](@ref) draws it, [`Transform`](@ref) morphs it into another
graph and `get_color` reads its colour. `plot!(graph, ax, f)` samples a new
function INTO it, over the graph's own x range, without allocating — the
form for an updater.

Around a graph:

```julia
i2gp(ax, 1.2, graph)                       # the point of the graph above x = 1.2
get_area(ax, graph, 0.0, 1.5; color = BLUE, opacity = 0.35)
get_riemann_rectangles(ax, graph; x_range = (0, 1.5), dx = 0.25)
get_graph_label(ax, graph, Tex(raw"f(x)"); x = 1.2, direction = UR)
get_v_line(ax, point)                      # dashed, from the x axis up to the point
get_h_line(ax, point)
```

[`i2gp`](@ref) (Manim's short name for [`input_to_graph_point`](@ref)) reads
the curve that was drawn, so its answer is on the graph wherever the axes have
gone. The rectangles of [`get_riemann_rectangles`](@ref) stand on the axis, or
hang from it in red where the graph is below; `rects["negative"]` are those.

## Tracing a graph

The idiom, and the reason [`ValueTracker`](@ref) exists:

```julia
vt = ValueTracker(-3.0)
add!(scene, vt)

dot = Dot(; color = YELLOW)
add_updater!(dot, m -> move_to!(m, c2p(ax, get_value(vt), f(get_value(vt)))))

play!(scene, animate(vt, (set_value!, 3.0)); run_time = 4, rate_func = linear)
```

One animated number; the dot, a label, a vertical line and a readout can all
follow it. See [Updaters and trackers](updaters.md).

## The other systems

```julia
NumberLine((-8.0, 8.0, 1.0); width = 10, include_numbers = true)
NumberPlane((-8.0, 8.0, 1.0), (-4.0, 4.0, 1.0))
ComplexPlane((-3.0, 3.0, 1.0), (-2.0, 2.0, 1.0))
PolarPlane(; r_max = 4.0, n_radii = 8, n_circles = 4)
ThreeDAxes((-3.0, 3.0, 1.0), (-3.0, 3.0, 1.0), (-2.0, 2.0, 1.0))
```

A [`NumberLine`](@ref) on its own is the right tool for a one-dimensional
argument — a parameter sweep, a proof about the reals — and it answers
[`number_to_point`](@ref) and [`point_to_number`](@ref) (`n2p`/`p2n`).

A [`NumberPlane`](@ref) is an `Axes` with a grid behind it, and it answers
every verb above — `plot`, `get_area`, `get_x_unit_size`, `c2p` — for its
own axes, so it goes wherever an `Axes` goes (a `VectorField` or
`StreamLines` too). On a plane `n2p(plane, 2 + 3im)` places a complex number.
A [`ComplexPlane`](@ref) is a plane (`ComplexPlane <: NumberPlane`) that
labels itself with complex numbers.

## Numbers on the axes

`include_numbers = true` writes plain labels as the axes are built. ManimGL's
way is a call afterwards, and it is here too:

```julia
labels = add_coordinate_labels!(ax)        # VGroup(x_numbers, y_numbers)
add_coordinate_labels!(plane)              # down-left of each line, as GL's plane
add_coordinate_labels!(ComplexPlane())     # "-1", "1", "i", "2i"…
add_numbers!(get_x_axis(ax); x_values = [-2, 2], font_size = 30)
```

Each number is a [`DecimalNumber`](@ref) made by
[`get_number_mobject`](@ref): beside its tick, a negative one shifted so its
digits (not its minus) sit under it, and on a complex plane "i" for "1i".

[`PolarPlane`](@ref) adds [`polar_to_point`](@ref).
[`ThreeDAxes`](@ref) takes a third range and works with the 3D camera; see
[3D and the camera](three_d.md).

## Getting at the parts

```julia
get_x_axis(ax)             # a NumberLine, to restyle or label
get_y_axis(ax)
get_tick_range(axis)       # the data values the ticks fall on
```

Both axes are ordinary mobjects, so anything in [Layout](layout.md) applies to
them individually.

`include_tip = true` ends an axis in an arrow head, ManimGL's keyword:
`Axes((-3, 3, 1), (-2, 2, 1); include_tip = true)`, or for one axis alone
`x_axis_config = (include_tip = true,)`. The point of the head is at the end of
the range, and the tick that would lie under it is left out.

## Reference

[`Axes`](@ref) · [`NumberLine`](@ref) · [`NumberPlane`](@ref) ·
[`c2p`](@ref) · [`p2c`](@ref) · [`plot`](@ref) · [`i2gp`](@ref) ·
[`get_area`](@ref) · [`get_riemann_rectangles`](@ref) ·
[`get_graph_label`](@ref) · [`get_origin`](@ref) — in
[the coordinate reference](api_coordinates.md).

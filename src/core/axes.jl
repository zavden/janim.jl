# Coordinate objects: NumberLine, Axes, NumberPlane.
#
# What makes these useful in Manim is not how they look: it is the AFFINE MAP
# they carry. `c2p` (coords → scene point) is consulted by every tick, label,
# graph and area downstream, so if the map is right everything placed through
# it is right, and if it drifts everything drifts together.
#
# THE DESIGN DECISION, and it is the one that matters:
#
#     the map is DERIVED FROM THE LIVE GEOMETRY, never stored as numbers.
#
# `number_to_point` reads the axis line's CURRENT start and end. So
# `shift!(axes, 2RIGHT)`, `scale!(axes, 0.5)` and even `rotate!` move the
# whole coordinate world coherently, for free, with no invalidation logic and
# nothing to keep in sync. A cached map would need every transform to know
# about it — which is exactly the kind of coupling this design avoids.
#
# Hierarchy: FLAT (composition), not Manim's deep inheritance. A NumberLine
# HAS a line; an Axes HAS two NumberLines. The one abstract type below is not
# a hierarchy: it exists so the delegating methods at the bottom of this file
# can be written ONCE (see the note there — writing them five times costs the
# zero-allocation guarantee).

"""
    CoordinateObject <: Mobject

What NumberLine, Axes, NumberPlane, PolarPlane and ThreeDAxes have in common:
each one IS a `group` of vector geometry plus a map read off that geometry.
Everything a scene asks of them (family, updaters, bbox, transforms) is
delegated to the group, once, here.
"""
abstract type CoordinateObject <: Mobject end

# ═══════════════════════════════════════════════════════════════════════
# NumberLine
# ═══════════════════════════════════════════════════════════════════════

"""
    NumberLine(x_range=(-8,8,1); width=nothing, unit_size=1.0,
               include_ticks=true, include_numbers=false, tick_size=0.1,
               color=GREY_B, stroke_width=2.0,
               line_to_number_direction=DOWN, line_to_number_buff=0.25,
               num_decimal_places=0, numbers_to_exclude=Float64[],
               big_tick_numbers=Float64[], longer_tick_multiple=1.5,
               label_size=0.4, include_tip=false, tip_config=(width=0.25, length=0.25))

A number line: the axis, its ticks and (optionally) its numbers.

`x_range` is `(min, max, step)`. `width` fixes the total length (and
therefore the unit size); without it, `unit_size` fixes the scale.

`big_tick_numbers` lists the values whose tick is drawn `longer_tick_multiple`
times the usual size — the landmarks you want the eye to find. Empty by
default, which is manimlib's default too, so an axis you do not ask about
looks exactly as it always did. [`UnitInterval`](@ref) is the preset that uses
it.

`include_tip = true` ends the line in an arrow head, ManimGL's keyword, which
the axes take too: `Axes(…; include_tip = true)`. The point of the head sits on
`x_max`, where the line ended, and the tick (and the number) that would lie
under it is left out, as in ManimGL and ManimCE.
"""
mutable struct NumberLine <: CoordinateObject
    # Concrete field types: `VMobject` written bare is a UnionAll, so a field
    # of that type makes every `m.group` access type-unstable.
    group::VGroup
    axis::Line                    # the bare line: ITS points define the map
    ticks::VGroup
    labels::VGroup
    x_min::Float64
    x_max::Float64
    x_step::Float64
    # what GL's NumberLine keeps for the numbers placed later
    # (`get_number_mobject`, `add_numbers!`): where they go and what they skip
    line_to_number_direction::Point3f
    line_to_number_buff::Float64
    num_decimal_places::Int
    numbers_to_exclude::Vector{Float64}
    # the arrow head at the high end, or `nothing`; its apex, its first point,
    # is where the map ends (the bare line stops at its base)
    tip::Union{Nothing,VMobject{:ArrowTip}}
    parents::Vector{Mobject}      # the node contract (the geometry lives in `group`)
end
# the old-arity constructor links the object as the parent of its group
# (wrappers.jl), so an invalidation climbs group → object → the real parent;
# the number settings default to NumberLine's own
NumberLine(
    g,
    axis,
    ticks,
    labels,
    x_min,
    x_max,
    x_step,
    direction = DOWN,
    buff = MED_SMALL_BUFF,
    places = 0,
    exclude = Float64[],
    tip = nothing,
) = _link_wrapper!(NumberLine(
    g,
    axis,
    ticks,
    labels,
    Float64(x_min),
    Float64(x_max),
    Float64(x_step),
    Point3f(direction),
    Float64(buff),
    Int(places),
    Float64[Float64(x) for x in exclude],
    tip,
    Mobject[],
))

"The tick values of a range, as manimlib's get_tick_range computes them."
function tick_range(x_min::Real, x_max::Real, x_step::Real)
    x_step == 0 && return Float64[]
    n = floor(Int, (x_max - x_min) / x_step + 1e-6)
    return [x_min + k * x_step for k in 0:n]
end

"The ticks a line draws: all of its range, without the one under its tip."
function _drawn_ticks(x_min::Real, x_max::Real, x_step::Real, tipped::Bool)
    ticks = tick_range(x_min, x_max, x_step)
    return tipped ? filter!(x -> !isapprox(x, x_max; atol = 1e-8), ticks) : ticks
end

"""
A range given by position, `Axes((-3, 3, 1))`, or by name as ManimCE writes it,
`Axes(; x_range = (-3, 3, 1))`; not both.
"""
function _range_of(name::Symbol, by_position, by_name, default)
    by_position === nothing || by_name === nothing || throw(ArgumentError(
        "$name is given twice, by position and by name"))
    return something(by_position, by_name, default)
end

function NumberLine(xs = nothing; x_range = nothing, width = nothing,
                    unit_size::Real = 1.0, include_ticks::Bool = true,
                    include_numbers::Bool = false, tick_size::Real = 0.1,
                    color = GREY_B, stroke_width::Real = 2.0,
                    line_to_number_direction = DOWN,
                    line_to_number_buff::Real = 0.25,
                    num_decimal_places::Int = 0,
                    numbers_to_exclude = Float64[],
                    big_tick_numbers = Float64[],
                    longer_tick_multiple::Real = 1.5,
                    label_size::Real = 0.4, include_tip::Bool = false,
                    tip_config = NamedTuple())
    x_min, x_max, x_step = Float64.(Tuple(_range_of(:x_range, xs, x_range, (-8.0, 8.0, 1.0))))
    us = width === nothing ? Float64(unit_size) : Float64(width) / (x_max - x_min)
    half = 0.5 * us * (x_max - x_min)

    axis = Line(Point3f(-half, 0, 0), Point3f(half, 0, 0))
    set_stroke!(axis; color, width = stroke_width)

    ticks = VGroup()
    if include_ticks
        for x in _drawn_ticks(x_min, x_max, x_step, include_tip)
            px = (x - 0.5 * (x_min + x_max)) * us
            # `np.isclose` has an absolute floor (1e-8): a tick born
            # as -0.9 + 3·0.3 = -1.1e-16 IS the zero, and `≈` alone said no
            sz = any(y -> isapprox(x, y; atol = 1e-8), big_tick_numbers) ? tick_size * longer_tick_multiple : tick_size
            t = Line(Point3f(px, -sz, 0), Point3f(px, sz, 0))
            set_stroke!(t; color, width = stroke_width)
            add!(ticks, t)
        end
    end

    labels = VGroup()
    tip = include_tip ? _axis_tip!(axis; color, stroke_width, _axis_kw(tip_config)...) : nothing
    nl = NumberLine(
        VGroup(),
        axis,
        ticks,
        labels,
        x_min,
        x_max,
        x_step,
        line_to_number_direction,
        line_to_number_buff,
        num_decimal_places,
        numbers_to_exclude,
        tip,
    )
    add!(nl.group, axis, ticks, labels)
    tip === nothing || add!(nl.group, tip)

    if include_numbers
        dir = Point3f(line_to_number_direction)
        for x in _drawn_ticks(x_min, x_max, x_step, include_tip)
            any(y -> isapprox(x, y; atol = 1e-8), numbers_to_exclude) && continue
            # TextMobject, not Tex: digits need no math typesetting and the
            # text path is cheaper.
            txt = _decimal_string(x, num_decimal_places, false, nothing)
            lab = TextMobject(txt; size = label_size, color)
            move_to!(lab, number_to_point(nl, x) + Float32(line_to_number_buff) * dir)
            add!(labels, lab)
        end
    end
    return nl
end

"""
ManimGL's tip of a number line (`add_tip`, geometry.py:71): a filled triangle
with its apex on the end of the line, and the line pulled back to its base.
"""
function _axis_tip!(axis::Line; color, stroke_width, width::Real = 0.25, length::Real = 0.25)
    a, b = get_start(axis), get_end(axis)
    back = Float32(length) * get_unit_vector(axis)
    half = Point3f(0, width / 2, 0)                   # the line is born horizontal
    tip = vmob(:ArrowTip)
    set_points_as_corners!(tip, (b, b - back + half, b - back - half, b))
    set_fill!(tip; color, opacity = 1.0)
    set_stroke!(tip; color, width = stroke_width)
    set_points_by_ends!(axis, a, b - back)
    return tip
end

"The two ends of the map: the line's own, or the apex of its tip at the high one."
_axis_ends(nl::NumberLine) =
    (get_start(nl.axis), nl.tip === nothing ? get_end(nl.axis) : nl.tip.points[1])

"""
    UnitInterval(; unit_size=10, big_tick_numbers=[0,1], num_decimal_places=1, …)

The interval [0, 1] as a number line: eleven ticks every 0.1, with the two
ends drawn long so you can find them, and ten scene units from 0 to 1.

```julia
ui = UnitInterval(; include_numbers = true)
p = number_to_point(ui, 0.35)           # where a probability lives
```

It is the axis you want for a probability, a proportion or an animation's own
α, which is why both engines ship it as a preset. Everything
[`NumberLine`](@ref) takes still works — `width`, `include_numbers`, `color` —
and overriding `unit_size` or `x_range` is how you stop it being a unit
interval.

The long ticks are `1.5×` the others, ManimGL's `longer_tick_multiple`. Manim
CE draws them at `2×` instead (measured: 0.4 against GL's 0.3 in total
height); Janim ports GL.
"""
function UnitInterval(; x_range = (0.0, 1.0, 0.1), unit_size::Real = 10.0,
                      big_tick_numbers = [0.0, 1.0],
                      num_decimal_places::Int = 1, kw...)
    return NumberLine(x_range; unit_size, big_tick_numbers,
                      num_decimal_places, kw...)
end

"""
    number_to_point(nl, x) → Point3f

The map, read from the axis's CURRENT endpoints — which is what makes it
survive shift!/scale!/rotate! without any bookkeeping.
"""
function number_to_point(nl::NumberLine, x::Real)
    a, b = _axis_ends(nl)
    α = (Float64(x) - nl.x_min) / (nl.x_max - nl.x_min)
    return Point3f(a + Float32(α) * (b - a))
end

"""
    point_to_number(nl, p) → Float64

The inverse: project `p` onto the axis and read off the coordinate. Points
off the line project onto it, which is what makes `p2c` total.
"""
function point_to_number(nl::NumberLine, p)
    a, b = _axis_ends(nl)
    d = SVector{3,Float64}(b - a)
    len2 = sum(d .* d)
    len2 == 0 && return nl.x_min
    α = sum((SVector{3,Float64}(Point3f(p)) - SVector{3,Float64}(a)) .* d) / len2
    return nl.x_min + α * (nl.x_max - nl.x_min)
end

"""
    n2p(nl, x) → Point3f

ManimGL's short name for [`number_to_point`](@ref): on a
[`NumberLine`](@ref) a number, on a [`NumberPlane`](@ref) or
[`ComplexPlane`](@ref) a complex number (`n2p(plane, 2 + 3im)`).
"""
const n2p = number_to_point

"""
    p2n(nl, point) → Float64 (a ComplexF64 on a plane)

ManimGL's short name for [`point_to_number`](@ref), the inverse of
[`n2p`](@ref).
"""
const p2n = point_to_number

"""
    get_unit_size(nl) → Float64

How many SCENE units one unit of the number line is worth — the scale factor
between data space and the screen.

It is what you multiply by to convert a distance in data into a distance you
can hand to [`shift!`](@ref), and it is not 1 unless the axis was built that
way: an `Axes` given a `width` computes the size that makes the range fit.
"""
get_unit_size(nl::NumberLine) =
    Float64(norm(SVector{3,Float64}(get_vector(nl)))) / (nl.x_max - nl.x_min)

"""
    get_tick_range(nl) → Vector

The data values where this line's ticks fall — the ones its labels sit on.
Iterate it to put something of your own at every tick. A line with a tip has
none at `x_max`, under the point of the tip.
"""
get_tick_range(nl::NumberLine) = _drawn_ticks(nl.x_min, nl.x_max, nl.x_step, nl.tip !== nothing)

"""
    get_vector(nl::NumberLine) → Point3f

The axis as a vector, from its low end to its high end. A number line IS a
`Line` in ManimGL, so this is `Line.get_vector` (`geometry.py:193`): over
`(-4, 4)` at unit size 1 it is `(8, 0, 0)` — the WHOLE line, not one unit.
`number_to_point(nl, 1) - number_to_point(nl, 0)` is the unit; they are
different questions, and the y axis of an [`Axes`](@ref) answers this one
rotated, because it is.
"""
function get_vector(nl::NumberLine)
    a, b = _axis_ends(nl)
    return b - a
end

"""
    get_number_mobject(nl, x; direction, buff, unit=1, unit_tex="",
                       num_decimal_places, font_size=36, kw...) → DecimalNumber

ManimGL's number beside the tick of `x` (`number_line.py:161`): a
[`DecimalNumber`](@ref) of `x / unit` placed `next_to!` the point of `x` in
`direction`, `buff` away (the line's `line_to_number_direction` and
`line_to_number_buff` unless given). `kw` goes to the `DecimalNumber`
(`color`, `include_sign`…).

Two of GL's lines make it read right:

- a negative number under (or over) a tick is shifted so its DIGITS, not its
  minus sign, sit on the tick;
- with a `unit_tex` (a unit written after the digits, "i" on a
  [`ComplexPlane`](@ref)) a 1 is dropped: "i" and "-i", not "1i" and "-1i".
  They keep the corner "1i" and "-1i" were placed by, as in GL 1.7 (its
  `move_to(center)` after the removal reads a view of the box that the
  removal already refreshed, so it moves nothing).
"""
function get_number_mobject(
    nl::NumberLine,
    x::Real;
    direction = nothing,
    buff = nothing,
    unit::Real = 1.0,
    unit_tex::AbstractString = "",
    num_decimal_places::Int = nl.num_decimal_places,
    font_size = 36,
    kw...,
)
    dir = direction === nothing ? nl.line_to_number_direction : Point3f(direction)
    number = DecimalNumber(
        x / unit;
        num_decimal_places,
        font_size,
        unit = isempty(unit_tex) ? nothing : String(unit_tex),
        kw...,
    )
    next_to!(
        number,
        number_to_point(nl, x),
        dir;
        buff = buff === nothing ? nl.line_to_number_buff : Float64(buff),
    )
    glyphs = number.group.submobjects
    if x < 0 && dir[1] == 0
        # the digits, not the minus sign, sit under the tick
        shift!(number, Float32(get_width(glyphs[1]) / 2) * LEFT)
    end
    if abs(x) == unit && !isempty(unit_tex)
        # "1i" reads "i", "-1i" reads "-i"; no recentring (see above)
        if x > 0
            remove!(number, glyphs[1])
        else
            minus, one, rest = glyphs[1], glyphs[2], glyphs[3]
            remove!(number, one)
            next_to!(minus, rest, LEFT; buff = get_width(minus) / 4)
        end
    end
    return number
end

"""
    add_numbers!(nl; x_values=get_tick_range(nl), excluding=numbers_to_exclude,
                 font_size=24, kw...) → VGroup

ManimGL's `NumberLine.add_numbers`: a [`get_number_mobject`](@ref) for every
value (the line's ticks unless given), the excluded ones skipped, gathered in
a `VGroup` that joins the line's labels and is returned. `kw` goes to
`get_number_mobject` (`direction`, `buff`, `num_decimal_places`, `color`…).
"""
function add_numbers!(
    nl::NumberLine;
    x_values = nothing,
    excluding = nothing,
    font_size = 24,
    kw...,
)
    values = x_values === nothing ? get_tick_range(nl) : x_values
    skip = excluding === nothing ? nl.numbers_to_exclude : excluding
    numbers = VGroup()
    for x in values
        any(y -> isapprox(x, y; atol = 1e-8), skip) && continue
        add!(numbers, get_number_mobject(nl, x; font_size, kw...))
    end
    add!(nl.labels, numbers)
    return numbers
end

# ═══════════════════════════════════════════════════════════════════════
# Axes
# ═══════════════════════════════════════════════════════════════════════

"""
    Axes(x_range=(-8,8,1), y_range=(-4,4,1); width=nothing, height=nothing,
         unit_size=1.0, include_numbers=false, axis_config=(;), kw...)

Two NumberLines and the map they define together. `width`/`height` set each
axis's scale INDEPENDENTLY — a plot of `0:10` against `0:1` needs very
different unit sizes, and assuming one is a classic source of squashed graphs.

The ranges go first or by name, as in ManimCE: `Axes((0, 10, 1), (0, 1, 0.5))`
is `Axes(; x_range = (0, 10, 1), y_range = (0, 1, 0.5))`, and so with every
coordinate system. What [`NumberLine`](@ref) takes (`include_tip = true`,
`color`, `tick_size`…) reaches both axes; `axis_config`, `x_axis_config` and
`y_axis_config` are ManimGL's blocks of it.
"""
mutable struct Axes <: CoordinateObject
    group::VGroup
    x_axis::NumberLine
    y_axis::NumberLine
    parents::Vector{Mobject}      # the node contract
end
Axes(g, x, y) = _link_wrapper!(Axes(g, x, y, Mobject[]))

"""
    NumberPlane(x_range=(-8,8,1), y_range=(-4,4,1); width, height,
                background_line_color=BLUE, background_stroke_width=2.0,
                faded_line_ratio=4, faded_stroke_width=1.0,
                faded_opacity=0.25, z_index, kw...)

Axes plus their grid: the background lines (one per tick, minus the two that
would sit on the axes themselves) and `faded_line_ratio` fainter ones between
each pair — ManimGL's count (`coordinate_systems.py:689-711`):
the grid is sampled at `1 + faded_line_ratio` lines per unit with numpy's
`arange` (`_np_arange`), and the samples on a tick (every
`1 + faded_line_ratio`-th one) and on the zero line (|x| < 1e-8) are skipped,
so the faded lines are the INTERIOR ones. `faded_line_ratio = 0` draws none.

The faded lines are drawn at stroke width 1: a hairline grid behind a small blur σ
disappears entirely, so if you plan to blur the background, thicken these
rather than wondering where the grid went.
"""
mutable struct NumberPlane{K} <: CoordinateObject
    group::VGroup
    axes::Axes
    background_lines::VGroup
    faded_lines::VGroup
    parents::Vector{Mobject}      # the node contract
end
# `K` is the kind: `:real`, or `:complex` for a ComplexPlane (GL's subclass).
# Every method written for `::NumberPlane` serves both; `::ComplexPlane`
# methods are the subclass's own.
NumberPlane{K}(g, ax, bg, fd) where {K} =
    _link_wrapper!(NumberPlane{K}(g, ax, bg, fd, Mobject[]))
NumberPlane(g, ax, bg, fd) = NumberPlane{:real}(g, ax, bg, fd)

"""
    ComplexPlane(x_range, y_range; kw...)

ManimGL's `ComplexPlane(NumberPlane)`: a [`NumberPlane`](@ref) — it is one,
`ComplexPlane <: NumberPlane`, and does everything a plane does — labelled
with complex numbers. Every plane places them (`n2p(plane, 2 + 3im)`,
`p2n(plane, point)`); this one adds GL's [`get_unit_size`](@ref),
[`get_default_coordinate_values`](@ref) and an
[`add_coordinate_labels!`](@ref) that writes `-1`, `0`, `1`, `i`, `2i`…
"""
const ComplexPlane = NumberPlane{:complex}

# ManimGL's NumberPlane IS an Axes (`class NumberPlane(Axes)`); Janim's HAS
# one, in `plane.axes`, and answers every verb of the Axes API by handing it
# that Axes. Each verb is ONE method over this Union, not one per type: a
# second keyword method on `plot!` would put every call on the dynamic keyword
# path, and `plot!` is the hot-loop graph (see the note at the bottom).
const _AxesLike = Union{Axes,NumberPlane}
"The Axes a coordinate system answers with: itself, or a plane's own."
_axes_of(ax::Axes) = ax
_axes_of(pl::NumberPlane) = pl.axes

"A block of NumberLine keywords, written as a NamedTuple, a Dict or pairs."
_axis_kw(x::NamedTuple) = x
_axis_kw(x) = NamedTuple(Symbol(k) => v for (k, v) in pairs(x))

function Axes(xs = nothing, ys = nothing; x_range = nothing, y_range = nothing,
              width = nothing, height = nothing, unit_size::Real = 1.0,
              include_numbers::Bool = false,
              axis_config = NamedTuple(), x_axis_config = NamedTuple(),
              y_axis_config = NamedTuple(), kw...)
    x_range = _range_of(:x_range, xs, x_range, (-8.0, 8.0, 1.0))
    y_range = _range_of(:y_range, ys, y_range, (-4.0, 4.0, 1.0))
    # ManimGL's merge order (`coordinate_systems.py:462-480`): the shared
    # defaults, then the per-axis default, then `axis_config`, then the
    # per-axis block — most specific last. Janim's own direct keyword form
    # (`Axes(…; stroke_width = 5)`) sits with the shared defaults, so a config
    # block always wins over it, and there is exactly ONE splat per axis: a
    # keyword repeated in a splat is a Julia error, not a silent override.
    # `z_index` is the Axes' own (ManimGL's Mobject keyword), not a NumberLine
    # keyword, so it is taken out of `kw` before the axes are built.
    z_index = get(kw, :z_index, nothing)
    kw = (; (k => v for (k, v) in pairs(kw) if k !== :z_index)...)
    common = merge((; width, unit_size, include_numbers), NamedTuple(kw), _axis_kw(axis_config))
    xcfg = merge(common, _axis_kw(x_axis_config))
    ycfg = merge((line_to_number_direction = LEFT,), common, (width = height,),
                 _axis_kw(y_axis_config))
    xa = NumberLine(x_range; xcfg...)
    # The y axis is built WITHOUT its numbers and gets them once it stands:
    # each beside the rotated line, in `line_to_number_direction` (LEFT), the
    # way GL's `add_coordinate_labels` places them (`next_to` in
    # `NumberLine.get_number_mobject`, the 0 excluded — the x axis already
    # labels the origin), whichever way `include_numbers` arrived: the direct
    # keyword, `axis_config` or `y_axis_config` (CE's semantics). Numbers born
    # on the horizontal line would rotate with it and end up ON the axis.
    y_numbers = get(ycfg, :include_numbers, false)
    ya = NumberLine(y_range; merge(ycfg, (include_numbers = false,))...)
    rotate!(ya.group, PI / 2)                       # stand it up
    y_numbers && _add_axis_numbers!(ya, ycfg)
    # manimlib's placement, and it is NOT "centre each axis on its own range":
    # each axis is shifted so that COORDINATE ZERO sits at the group's origin,
    # and only then is the whole thing centred by bounding box (ticks
    # included). With symmetric ranges the two recipes agree — which is why a
    # (-4,4)×(-3,3) axes would never have caught the difference — but with
    # 0..10 × 0..1 they are 5 units apart. The reference did catch it.
    shift!(xa.group, -number_to_point(xa, 0))
    shift!(ya.group, -number_to_point(ya, 0))
    ax = Axes(VGroup(), xa, ya)
    add!(ax.group, xa.group, ya.group)
    center!(ax.group)
    # the z is the AXES' own, not the family's: GL sorts roots only, so a graph
    # added later draws over the axes it belongs to
    # (with the recursive set, an `add!(ax, graph)` landed underneath)
    z_index === nothing || set_z_index!(ax.group, z_index; recurse = false)
    return ax
end

# The label keywords a NumberLine takes, with NumberLine's own defaults, for
# the numbers placed AFTER the line stood up; they match NumberLine's signature.
const _AXIS_NUMBER_DEFAULTS = (line_to_number_direction = DOWN, line_to_number_buff = 0.25,
                               num_decimal_places = 0, numbers_to_exclude = Float64[],
                               label_size = 0.4, color = GREY_B)

"""
GL's `NumberLine.add_numbers` (number_line.py: `get_number_mobject`,
`next_to(number_to_point(x), direction, buff)`) over a line that already
stands where it will: one label per tick, beside its point in
`line_to_number_direction`, the excluded values and the zero skipped — the
zero stays with `skip_zero = false` (the x axis of a `ThreeDAxes` labels the
origin, as the x axis of an `Axes` does).
"""
function _add_axis_numbers!(nl::NumberLine, cfg; skip_zero::Bool = true)
    c = merge(_AXIS_NUMBER_DEFAULTS, cfg)
    dir = Point3f(c.line_to_number_direction)
    for x in get_tick_range(nl)
        skip_zero && abs(x) < 1e-8 && continue
        any(y -> isapprox(x, y; atol = 1e-8), c.numbers_to_exclude) && continue
        txt = _decimal_string(x, c.num_decimal_places, false, nothing)
        lab = TextMobject(txt; size = c.label_size, color = c.color)
        next_to!(lab, number_to_point(nl, x), dir; buff = c.line_to_number_buff)
        add!(nl.labels, lab)
    end
    return nl
end

"""
    get_x_axis(ax) → NumberLine

The horizontal axis as its own mobject — to restyle it, label it, or ask it for
[`get_unit_size`](@ref). A [`NumberPlane`](@ref) and a [`ThreeDAxes`](@ref)
answer it too.
"""
get_x_axis(ax::Axes) = ax.x_axis
get_x_axis(pl::NumberPlane) = pl.axes.x_axis

"""
    get_y_axis(ax) → NumberLine

The vertical axis as its own mobject. See [`get_x_axis`](@ref).
"""
get_y_axis(ax::Axes) = ax.y_axis
get_y_axis(pl::NumberPlane) = pl.axes.y_axis

"""
    get_x_unit_size(ax) → Float64

How many scene units one unit of the x axis is worth: the
[`get_unit_size`](@ref) of that axis (ManimCE's name). An `Axes` given a
`width` and a `height` has two different ones; see [`get_y_unit_size`](@ref).
"""
get_x_unit_size(cs::_AxesLike) = get_unit_size(_axes_of(cs).x_axis)

"""
    get_y_unit_size(ax) → Float64

How many scene units one unit of the y axis is worth. See
[`get_x_unit_size`](@ref).
"""
get_y_unit_size(cs::_AxesLike) = get_unit_size(_axes_of(cs).y_axis)

"""
    get_origin(ax) → Point3f

Where the coordinate `(0, 0)` of these axes lands on screen.

NOT the centre of the frame, and not the centre of the axes either, unless the
ranges happen to be symmetric: `Axes((0, 10, 1), (0, 5, 1))` has its origin at
the bottom-left corner of the grid. Equivalent to `c2p(ax, 0, 0)`.
"""
get_origin(ax::Axes) = number_to_point(ax.x_axis, 0)

"""
    coords_to_point(ax, x, y) → Point3f     (alias: `c2p`)

origin + (x_axis(x) − origin) + (y_axis(y) − origin), exactly as manimlib
composes it. Everything placed on axes — ticks, labels, graphs, areas, braces
on graphs — goes through here, so the map has one definition and one bug surface.
"""
function coords_to_point(ax::Axes, x::Real, y::Real)
    o = get_origin(ax)
    return Point3f(o + (number_to_point(ax.x_axis, x) - o) +
                   (number_to_point(ax.y_axis, y) - o))
end
"""
    c2p(ax, x, y) → Point3f

Manim's short name for [`coords_to_point`](@ref) — the same function, and the
one you actually type, because everything placed on a plot goes through it.
"""
const c2p = coords_to_point

"""
    point_to_coords(ax, p) → (x, y)         (alias: `p2c`)

The inverse. `p2c ∘ c2p` is the identity to machine precision even after the
axes have been shifted, scaled or rotated — the verifier checks exactly that
over a seeded random grid.
"""
point_to_coords(ax::Axes, p) =
    # each axis projects the point onto ITSELF, so this is still right after a
    # rotation — reading off p[1] and p[2] would not be.
    (point_to_number(ax.x_axis, p), point_to_number(ax.y_axis, p))
"""
    p2c(ax, point) → (x, y)

Manim's short name for [`point_to_coords`](@ref) — scene point back to data
coordinates, the inverse of [`c2p`](@ref).
"""
const p2c = point_to_coords

# ── the maps on arrays (ManimGL's) ──────────────────────────────────────
#
# GL's c2p/p2c/n2p/p2n take arrays as well as numbers, and a Manim user
# writes `c2p(ax, xs, ys)` with vectors. Broadcasting (`c2p.(Ref(ax), xs,
# ys)`) is the Julia spelling and keeps working; these methods are the Manim
# spelling over it, so every element is the scalar call, bit for bit. The
# scalar methods are untouched (they are more specific).

"Numbers, or arrays of them: what an array form of a map takes."
const _Numbers = Union{Real,AbstractArray{<:Real}}

"""
Arrays of points, in any shape a map gives back (a vector of `Point3f`, a
matrix of them, a vector of tuples or vectors). A bare `Point3f` is ONE
point, not an array (its elements are numbers). Each element must have three
components (`_point3` says so when it has not).
"""
const _PointArray = AbstractArray{<:Union{StaticVector,Tuple{Vararg{Real}},AbstractVector{<:Real}}}

"Element-wise over an array of points (its shape kept), or over the rows of an n×3 matrix."
_map_points(f, ps::_PointArray) = map(p -> f(_point3(p)), ps)
_map_points(f, ps::AbstractMatrix{<:Real}) = map(f, _point_rows(ps))

number_to_point(nl::NumberLine, xs::AbstractArray{<:Real}) = map(x -> number_to_point(nl, x), xs)
point_to_number(nl::NumberLine, ps::Union{_PointArray,AbstractMatrix{<:Real}}) =
    _map_points(p -> point_to_number(nl, p), ps)
coords_to_point(ax::Axes, xs::_Numbers, ys::_Numbers) = coords_to_point.(Ref(ax), xs, ys)
point_to_coords(ax::Axes, ps::Union{_PointArray,AbstractMatrix{<:Real}}) = (
    _map_points(p -> point_to_number(ax.x_axis, p), ps),
    _map_points(p -> point_to_number(ax.y_axis, p), ps),
)

# ═══════════════════════════════════════════════════════════════════════
# Graphs over an Axes
# ═══════════════════════════════════════════════════════════════════════

"""
    plot(ax, f; x_range=nothing, n=100, color=GREY_A, stroke_width=4.0,
         discontinuities=Float64[])

Sample `f` and draw it through the axes' map.

The curve is born `GREY_A` (`#DDDDDD`) at width `4.0`, which is what
ManimGL's `get_graph`/`FunctionGraph` produce — they set no colour, so the
curve keeps the `VMobject` default. Pass `color = BLUE, stroke_width = 3.0`
for a blue curve; on axes that already carry colour, naming the curve's
colour is the readable thing to do anyway.

`discontinuities` CUTS the path into subpaths instead of drawing the vertical
jump a naive sampler produces. Subpath indices are first-class in the
engine, so this is three lines here; in Manim it is a documented hack.
"""
function plot(cs::_AxesLike, f; x_range = nothing, n::Int = 100, color = GREY_A,
              stroke_width::Real = 4.0, discontinuities = Float64[])
    ax = _axes_of(cs)
    xa = ax.x_axis
    x0, x1 = x_range === nothing ? (xa.x_min, xa.x_max) :
             (Float64(x_range[1]), Float64(x_range[2]))
    step = x_range !== nothing && length(x_range) >= 3 ?
           Float64(x_range[3]) : (x1 - x0) / n
    xs = collect(x0:step:x1)
    isempty(xs) && throw(ArgumentError("plot: the x range is empty"))
    last(xs) < x1 - 1e-9 && push!(xs, x1)

    cuts = sort(Float64.(collect(discontinuities)))
    graph = VMobject()
    set_stroke!(graph; color, width = stroke_width)
    set_fill!(graph; opacity = 0)

    segment = Point3f[]
    flush_segment! = () -> begin
        length(segment) >= 2 || (empty!(segment); return)
        if has_points(graph)
            start_new_path!(graph, segment[1])
            append_points!(graph, get_points(_as_corners(segment))[2:end])
        else
            set_points_as_corners!(graph, segment)
        end
        empty!(segment)
    end
    for (i, x) in enumerate(xs)
        # a cut BETWEEN this sample and the previous one closes the segment
        if i > 1 && any(c -> xs[i-1] < c <= x, cuts)
            flush_segment!()
        end
        push!(segment, coords_to_point(ax, x, f(x)))
    end
    flush_segment!()
    return graph
end

_as_corners(ps) = (v = VMobject(); set_points_as_corners!(v, ps); v)

"""
    plot!(graph, ax, f; x_range=nothing, n=100)

Re-sample `f` INTO an existing graph, reusing its point buffer.

`always_redraw(() -> plot(ax, f))` is the readable way to write a live graph,
but it builds a whole mobject per frame: ~14 KB for 60 samples. The bar here
is stricter — "no more allocations than a Transform" — and this is how it is
met: the anchors are overwritten in place, so a graph animating
inside an updater at 60 fps costs the same as any other per-frame maths.

Use `plot` when you write the scene once; use `plot!` in the hot loop.

Without `x_range` the new samples run over the graph's OWN domain: the x of
its first and last points, read through the axes' map. A graph plotted on
`[1, 4]` of an axis from -5 to 5 stays on `[1, 4]`; it does not jump to the
axis's ends. Nothing is stored for it: the domain is read off the geometry,
as the map is, and as ManimGL's `bind_graph_to_func` keeps the x of every
point. An explicit `x_range` still wins.
"""
function plot!(graph::VMobject, cs::_AxesLike, f; x_range = nothing, n::Int = 100)
    ax = _axes_of(cs)
    pts = get_points(graph)
    np = length(pts)
    np >= 3 || throw(ArgumentError(
        "plot!: the graph has no points yet — build it once with `plot` first"))
    xa = ax.x_axis
    x0, x1 = x_range === nothing ?
             (point_to_number(xa, pts[1]), point_to_number(xa, pts[end])) :
             (Float64(x_range[1]), Float64(x_range[2]))
    # a corner path is 2k+1 points: anchors on the odd indices, handles at the
    # midpoints. Rewriting both in one pass keeps this allocation-free.
    nanchor = (np + 1) ÷ 2
    @inbounds for i in 1:nanchor
        x = x0 + (x1 - x0) * (i - 1) / (nanchor - 1)
        pts[2i-1] = coords_to_point(ax, x, f(x))
    end
    @inbounds for i in 1:(nanchor - 1)
        pts[2i] = Point3f(0.5f0 * (pts[2i-1] + pts[2i+1]))
    end
    refresh_bounding_box!(graph)
    return graph
end

"""
    get_parametric_curve(ax, f; t_range=(0, 1, 0.1), use_smoothing=true, kw...)

A [`ParametricCurve`](@ref) drawn through the axes' map
(`coordinate_systems.py:215`): `f(t)` returns DATA coordinates and the curve
comes out where [`c2p`](@ref) puts them.

```julia
circle = get_parametric_curve(ax, t -> (cos(t), sin(t)); t_range = (0, TAU, 0.1))
```

The difference from [`plot`](@ref) is what the function is of: `plot` takes
`y = f(x)` and samples x, this one takes any `t → (x, y)`, so it draws loops
and curves that double back. Only the first two components are read, as in GL.
"""
get_parametric_curve(cs::_AxesLike, f; kw...) =
    ParametricCurve(t -> (p = f(t); coords_to_point(cs, p[1], p[2])); kw...)

"""
    get_area(ax, graph_f, x0, x1; color=BLUE, opacity=0.35, n=100)

The exact area under a curve as a FILLED POLYGON: the samples of the curve,
closed along the x axis.

Manim approximates this with a stack of rectangles because its fill cannot be
trusted on a self-touching outline. Ours is filled by real winding, so
the exact polygon just works — this is one of the places where the renderer
being ours pays off directly.
"""
function get_area(cs::_AxesLike, f, x0::Real, x1::Real; color = BLUE,
                  opacity::Real = 0.35, n::Int = 100)
    ax = _axes_of(cs)
    xs = range(Float64(x0), Float64(x1); length = max(n, 2))
    pts = [coords_to_point(ax, x, f(x)) for x in xs]
    push!(pts, coords_to_point(ax, x1, 0.0))
    push!(pts, coords_to_point(ax, x0, 0.0))
    # `push!`, not `[pts; pts[1]]`: a Point3f IS a StaticVector, so vcat
    # SPLATS it into three scalars and the closing anchor becomes three bogus
    # ones at (x,x,x), (y,y,y), (z,z,z). Invisible while the axes sit at the
    # origin and f(x0)=0, and a spike across the
    # frame as soon as they do not.
    push!(pts, pts[1])
    area = VMobject()
    set_points_as_corners!(area, pts)
    set_fill!(area; color, opacity)
    set_stroke!(area; width = 0, opacity = 0)
    return area
end

"""
    input_to_graph_point(ax, x, graph) → Point3f     (alias: `i2gp`)

The point of `graph` above `x`, where a dot, a label or a tangent sits:

```julia
graph = plot(ax, sin)
dot = Dot(i2gp(ax, 1.2, graph))
```

`graph` is what [`plot`](@ref) drew, read off its own points, so it is the
point of the curve on screen, wherever the axes and the graph have been moved
since; or the function itself, `i2gp(ax, 1.2, sin)`, which is `c2p(ax, x,
f(x))`. An `x` the graph does not reach is an error, as in ManimCE.
"""
input_to_graph_point(cs::_AxesLike, x::Real, f) = coords_to_point(cs, x, f(x))
function input_to_graph_point(cs::_AxesLike, x::Real, graph::VMobject)
    xa = _axes_of(cs).x_axis
    at(p) = point_to_number(xa, p)
    count = get_num_curves(graph)
    count > 0 || throw(ArgumentError("input_to_graph_point: the graph has no points"))
    ends = Point3f[graph.points[1], graph.points[end]]
    for k in 1:count
        a, h, b = get_nth_curve_points(graph, k)
        if a == h                                       # the jump between two pieces of the graph
            push!(ends, b, a)
            continue
        end
        xa0, xa1 = at(a), at(b)
        min(xa0, xa1) <= x <= max(xa0, xa1) || continue
        # x(t) = x on this quadratic, by the formula that does not cancel
        p, q, r = xa0 - 2at(h) + xa1, 2(at(h) - xa0), xa0 - x
        s = -(q + copysign(sqrt(max(q * q - 4p * r, 0.0)), q)) / 2
        t = p != 0 && 0 <= s / p <= 1 ? s / p : s != 0 ? r / s : 0.0
        t = Float32(clamp(t, 0, 1))
        return Point3f((1 - t)^2 * a + 2t * (1 - t) * h + t^2 * b)
    end
    # the ends of each piece, which the drawing rounded to Float32
    for p in ends
        abs(at(p) - x) <= 1e-5 * (xa.x_max - xa.x_min) && return p
    end
    throw(ArgumentError(
        "input_to_graph_point: the graph has no point at x = $x; it runs from " *
        "$(round(at(graph.points[1]); digits = 4)) to $(round(at(graph.points[end]); digits = 4))"))
end

"""
    i2gp(ax, x, graph) → Point3f

Manim's short name for [`input_to_graph_point`](@ref).
"""
const i2gp = input_to_graph_point

"""
    get_riemann_rectangles(ax, graph; x_range, dx, input_sample_type = :left,
                           stroke_width = 1, stroke_color = BLACK, fill_opacity = 1,
                           colors = (BLUE, GREEN), negative_color = RED,
                           stroke_background = true, show_signed_area = true) → VGroup

The rectangles of a Riemann sum under `graph`, one per step `dx` of `x_range`
(ManimGL's, with its names):

```julia
graph = plot(ax, x -> x^2 / 4)
coarse = get_riemann_rectangles(ax, graph; x_range = (0, 4), dx = 1)
fine = get_riemann_rectangles(ax, graph; x_range = (0, 4), dx = 0.25)
play!(scene, Transform(coarse, fine))
```

Each one is as tall as the graph at the `:left`, the `:right` or the `:center`
of its step. It stands on the x axis when the graph is above it and hangs from
it when the graph is below, in `negative_color` unless `show_signed_area =
false`; the others run through `colors`. `rects["negative"]` and
`rects["positive"]` are those of each sign.

`graph` is what [`plot`](@ref) drew, or the function itself. Without `x_range`
they run over the graph's own ends (over the whole axis for a function), and
without `dx` they take the step of the x axis. [`get_area`](@ref) is the exact
region.
"""
function get_riemann_rectangles(cs::_AxesLike, graph; x_range = nothing, dx = nothing,
                                input_sample_type = :left, stroke_width::Real = 1.0,
                                stroke_color = BLACK, fill_opacity::Real = 1.0,
                                colors = (BLUE, GREEN), negative_color = RED,
                                stroke_background::Bool = true, show_signed_area::Bool = true)
    ax = _axes_of(cs)
    share = get((left = 0.0, right = 1.0, center = 0.5), Symbol(input_sample_type), nothing)
    share === nothing && throw(ArgumentError(
        "input_sample_type is :left, :right or :center, not $(repr(input_sample_type))"))
    xa = ax.x_axis
    ends = x_range !== nothing ? x_range :
           graph isa VMobject ? _graph_ends(xa, graph) : (xa.x_min, xa.x_max)
    x0, x1 = Float64(ends[1]), Float64(ends[2])
    step = Float64(something(dx, length(ends) >= 3 ? ends[3] : xa.x_step))
    step > 0 && isfinite(step) || throw(ArgumentError("get_riemann_rectangles: dx must be positive, got $step"))
    count = max(0, ceil(Int, (x1 - x0) / step - 1e-6))
    ramp = color_gradient(colors, count)
    rects = VGroup()
    for k in 1:count
        left, right = x0 + (k - 1) * step, x0 + k * step
        y = point_to_coords(ax, input_to_graph_point(ax, (1 - share) * left + share * right, graph))[2]
        rect = vmob(:Rectangle)
        low, high = min(y, 0.0), max(y, 0.0)            # standing on the axis, or hanging from it
        corner(x, h) = coords_to_point(ax, x, h)
        set_points_as_corners!(rect, (corner(right, high), corner(left, high),
                                      corner(left, low), corner(right, low), corner(right, high)))
        set_key!(rect, y > 0 ? "positive" : "negative")
        set_fill!(rect; color = show_signed_area && y <= 0 ? negative_color : ramp[k], opacity = fill_opacity)
        add!(rects, rect)
    end
    return set_stroke!(rects; color = stroke_color, width = stroke_width, behind = stroke_background)
end

"Where a drawn graph begins and ends on the x axis, without the noise Float32 leaves in it."
function _graph_ends(xa::NumberLine, graph::VMobject)
    has_points(graph) || throw(ArgumentError("get_riemann_rectangles: the graph has no points"))
    grain = 1e-6 * (xa.x_max - xa.x_min)
    return map(p -> round(point_to_number(xa, p) / grain) * grain, (graph.points[1], graph.points[end]))
end

"""
    get_graph_label(ax, graph, text; x=nothing, direction=UR, buff=0.2, via=:text, …)

A label pinned to a point of the graph, placed through the map so it follows
the axes. `via` is the label's route: `:text` (FreeType), or `:math`,
`:latex`, `:typst`, `:auto` for a [`Tex`](@ref) by that route.
"""
function get_graph_label(cs::_AxesLike, graph::VMobject, text::AbstractString;
                         x = nothing, direction = UR, buff::Real = 0.2,
                         size::Real = 0.5, color = WHITE, via::Symbol = :text)
    ax = _axes_of(cs)
    lab = _label_via(text, via; size, color)
    anchor = x === nothing ? get_points(graph)[end] :
             coords_to_point(ax, x, point_to_coords(ax, get_points(graph)[end])[2])
    if x !== nothing
        # place at the graph's own height at that x, found by sampling the path
        best = argmin([abs(point_to_coords(ax, p)[1] - Float64(x))
                       for p in get_points(graph)])
        anchor = get_points(graph)[best]
    end
    move_to!(lab, anchor + Float32(buff) * Point3f(direction))
    return lab
end

"""
    get_v_line(ax, point; line_func = DashedLine, color = GREY_A, stroke_width = 2.0)
    get_v_line(ax, x, y; color = GREY_B, stroke_width = 2.0)

The vertical line from the x axis to a point: to a point of the SCENE, as both
Manims take it (`get_v_line(ax, i2gp(ax, 2, graph))`, ManimCE's
`get_vertical_line`), dashed unless `line_func = Line`; or to the coordinates
`(x, y)`, a plain line.
"""
get_v_line(cs::_AxesLike, point; kw...) =
    _line_from_axis(cs, point, (point_to_coords(cs, point)[1], 0.0); kw...)
function get_v_line(cs::_AxesLike, x::Real, y::Real; color = GREY_B, stroke_width::Real = 2.0)
    ax = _axes_of(cs)
    l = Line(coords_to_point(ax, x, 0), coords_to_point(ax, x, y))
    set_stroke!(l; color, width = stroke_width)
    return l
end

"""
    get_h_line(ax, point; line_func = DashedLine, color = GREY_A, stroke_width = 2.0)
    get_h_line(ax, x, y; color = GREY_B, stroke_width = 2.0)

The horizontal line from the y axis to a point, given as in
[`get_v_line`](@ref).
"""
get_h_line(cs::_AxesLike, point; kw...) =
    _line_from_axis(cs, point, (0.0, point_to_coords(cs, point)[2]); kw...)
function get_h_line(cs::_AxesLike, x::Real, y::Real; color = GREY_B, stroke_width::Real = 2.0)
    ax = _axes_of(cs)
    l = Line(coords_to_point(ax, 0, y), coords_to_point(ax, x, y))
    set_stroke!(l; color, width = stroke_width)
    return l
end

"GL's `get_line_from_axis_to_point`: from the coordinates `foot` on the axis to `point`."
function _line_from_axis(cs::_AxesLike, point, foot; line_func = DashedLine, color = GREY_A,
                         stroke_width::Real = 2.0)
    line = line_func(coords_to_point(cs, foot...), Point3f(point))
    return set_stroke!(line; color, width = stroke_width)
end

# ═══════════════════════════════════════════════════════════════════════
# NumberPlane
# ═══════════════════════════════════════════════════════════════════════

"""
    _np_arange(start, stop, step) → Vector{Float64}

numpy's `arange`, to the bit. ManimGL samples the faded grid with
`np.arange(x_min, x_max + step, step)` (`coordinate_systems.py:700`), and
numpy does NOT compute `start + i·step`: its length is `ceil((stop − start) /
step)` and its fill takes the delta from the first two buffer entries,
`(start + step) − start`, which is the step with one rounding on it. With a
step of 1/3 that drift puts the 4th value at -2.9999999999999996 and the 25th
at 4.0000000000000036 — past the end, so a sample the closed form would never
produce. This reproduces GL's samples (14 rows on the default plane). Never
`range`/`:`:
Julia's TwicePrecision corrects exactly the drift GL has.
"""
function _np_arange(start::Float64, stop::Float64, step::Float64)
    len = ceil(Int, (stop - start) / step)
    len <= 0 && return Float64[]
    delta = (start + step) - start
    return [start + i * delta for i in 0:len-1]
end


NumberPlane(xs = nothing, ys = nothing; kw...) = NumberPlane{:real}(xs, ys; kw...)

function NumberPlane{K}(xs = nothing, ys = nothing; x_range = nothing, y_range = nothing,
                     width = nothing, height = nothing,
                     background_line_color = BLUE,
                     background_stroke_width::Real = 2.0,
                     faded_line_ratio::Int = 4,
                     faded_stroke_width::Real = 1.0,
                     faded_opacity::Real = 0.25, z_index = nothing, kw...) where {K}
    ax = Axes(xs, ys; x_range, y_range, width, height, kw...)
    bg, faded = VGroup(), VGroup()
    ymin, ymax = ax.y_axis.x_min, ax.y_axis.x_max
    xmin, xmax = ax.x_axis.x_min, ax.x_axis.x_max
    # the grid has a line at every step of the range, under a tip as well
    xr = tick_range(xmin, xmax, ax.x_axis.x_step)
    yr = tick_range(ymin, ymax, ax.y_axis.x_step)

    mkline!(group, p, q, w, op) = begin
        l = Line(p, q)
        set_stroke!(l; color = background_line_color, width = w, opacity = op)
        add!(group, l)
    end

    # the lines ON the axes are the axes: excluding them is what makes the
    # count 14 and not 16 on the default range (manimlib does the same).
    # GL's test is `abs(x) < 1e-8` (`coordinate_systems.py:696`),
    # not `≈ 0` — a tick born as -0.3 + 3·0.1 = 5.6e-17 IS the zero line.
    for x in xr
        abs(x) < 1e-8 && continue
        mkline!(bg, coords_to_point(ax, x, ymin), coords_to_point(ax, x, ymax),
                background_stroke_width, 1.0)
    end
    for y in yr
        abs(y) < 1e-8 && continue
        mkline!(bg, coords_to_point(ax, xmin, y), coords_to_point(ax, xmax, y),
                background_stroke_width, 1.0)
    end
    # GL's faded grid, operation by operation (`coordinate_systems.py:689-711`):
    # `1 + ratio` samples per unit from
    # numpy's arange over `[min, max + step]`, skipping the ones on a tick
    # (index % density == 0) and on the zero line. The order `(1 / density) *
    # step` is kept: it is where the bits come from.
    if faded_line_ratio > 0
        density = 1 + faded_line_ratio
        dx = (1.0 / density) * ax.x_axis.x_step
        dy = (1.0 / density) * ax.y_axis.x_step
        for (i, x) in enumerate(_np_arange(xmin, xmax + dx, dx))
            (abs(x) < 1e-8 || (i - 1) % density == 0) && continue
            mkline!(faded, coords_to_point(ax, x, ymin), coords_to_point(ax, x, ymax),
                    faded_stroke_width, faded_opacity)
        end
        for (i, y) in enumerate(_np_arange(ymin, ymax + dy, dy))
            (abs(y) < 1e-8 || (i - 1) % density == 0) && continue
            mkline!(faded, coords_to_point(ax, xmin, y), coords_to_point(ax, xmax, y),
                    faded_stroke_width, faded_opacity)
        end
    end
    pl = NumberPlane{K}(VGroup(), ax, bg, faded)
    add!(pl.group, faded, bg, ax.group)      # grid behind, axes on top
    z_index === nothing || set_z_index!(pl.group, z_index; recurse = false)   # the root only
    return pl
end

coords_to_point(pl::NumberPlane, x::Real, y::Real) = coords_to_point(pl.axes, x, y)
coords_to_point(pl::NumberPlane, xs::_Numbers, ys::_Numbers) = coords_to_point(pl.axes, xs, ys)
point_to_coords(pl::NumberPlane, p) = point_to_coords(pl.axes, p)
get_origin(pl::NumberPlane) = get_origin(pl.axes)

# ═══════════════════════════════════════════════════════════════════════
# Extensions: ComplexPlane, PolarPlane, ThreeDAxes
# ═══════════════════════════════════════════════════════════════════════

number_to_point(pl::NumberPlane, z::Number) = coords_to_point(pl, real(z), imag(z))
function point_to_number(pl::NumberPlane, p)
    x, y = point_to_coords(pl, p)
    return complex(x, y)
end
# the array forms, as on a NumberLine: complex numbers in, points out, and back
number_to_point(pl::NumberPlane, zs::AbstractArray{<:Number}) = map(z -> number_to_point(pl, z), zs)
point_to_number(pl::NumberPlane, ps::Union{_PointArray,AbstractMatrix{<:Real}}) =
    _map_points(p -> point_to_number(pl, p), ps)

# ── coordinate labels (ManimGL's add_coordinate_labels) ─────────────────

"""
    add_coordinate_labels!(ax; x_values, y_values, excluding=[0], kw...) → VGroup

ManimGL's numbers along both axes (`coordinate_systems.py:520`):
[`add_numbers!`](@ref) on the x axis and on the y axis, each beside its tick,
and a `VGroup(x_numbers, y_numbers)` returned (the numbers join the axes,
so they move, fade and copy with them). On an `Axes` the x numbers go under
their ticks and the y numbers to the left of theirs, 0.25 away, and a
negative number keeps its digits, not its minus, under the tick; on a
[`NumberPlane`](@ref) they go down-left of where the lines meet the axes,
`SMALL_BUFF` away, as GL's plane configures its axes (`direction` and `buff`
move them). `kw` goes to [`get_number_mobject`](@ref) (`font_size = 24`,
`num_decimal_places`, `color`…).

This is GL's call; `include_numbers = true` on the constructor is Janim's
lighter one (plain text labels, born with the axes).
"""
function add_coordinate_labels!(
    cs::_AxesLike;
    x_values = nothing,
    y_values = nothing,
    excluding = (0.0,),
    kw...,
)
    ax = _axes_of(cs)
    # GL's plane gives its axes line_to_number_direction = DL, buff = SMALL_BUFF
    opts = cs isa NumberPlane ? merge((direction = DL, buff = SMALL_BUFF), values(kw)) : values(kw)
    labels = VGroup()
    for (axis, xs) in ((ax.x_axis, x_values), (ax.y_axis, y_values))
        add!(labels, add_numbers!(axis; x_values = xs, excluding, opts...))
    end
    return labels
end

"""
    get_unit_size(plane::ComplexPlane) → Float64

The scene length of one unit of the real axis (GL's `ComplexPlane.get_unit_size`).
"""
get_unit_size(pl::ComplexPlane) = get_unit_size(pl.axes.x_axis)

"""
    get_default_coordinate_values(plane::ComplexPlane; skip_first=true) → Vector{ComplexF64}

The numbers GL's complex plane labels by default: the ticks of the real axis,
then the nonzero ticks of the imaginary axis as imaginary numbers, the first
tick of each axis left out (`skip_first = false` keeps it; GL 1.7 ignores the
flag, here it counts).
"""
function get_default_coordinate_values(pl::ComplexPlane; skip_first::Bool = true)
    first_index = skip_first ? 2 : 1
    reals = get_tick_range(pl.axes.x_axis)[first_index:end]
    imags = get_tick_range(pl.axes.y_axis)[first_index:end]
    return ComplexF64[complex.(reals); [complex(0.0, y) for y in imags if abs(y) >= 1e-8]]
end

"""
    add_coordinate_labels!(plane::ComplexPlane; numbers, skip_first=true, font_size=36, kw...) → VGroup

GL's complex labels (`coordinate_systems.py:762`): each number beside the
axis it is closer to, the imaginary ones with an "i" — "-1", "0", "1", "2",
"-i", "i", "2i" on `ComplexPlane((-2, 2, 1), (-2, 2, 1))` — down-left of its
point, `SMALL_BUFF` away; every label has its upper-right corner there, "i"
and "-i" included. The labels are added to the plane, and returned (GL
returns the plane and keeps them as `coordinate_labels`; Julia has no
attribute to keep them in).
"""
function add_coordinate_labels!(
    pl::ComplexPlane;
    numbers = nothing,
    skip_first::Bool = true,
    font_size = 36,
    kw...,
)
    zs = numbers === nothing ? get_default_coordinate_values(pl; skip_first) : numbers
    opts = merge((direction = DL, buff = SMALL_BUFF), values(kw))
    labels = VGroup()
    for number in zs
        z = complex(number)
        label = if abs(imag(z)) > abs(real(z))
            get_number_mobject(pl.axes.y_axis, imag(z); font_size, unit_tex = "i", opts...)
        else
            get_number_mobject(pl.axes.x_axis, real(z); font_size, opts...)
        end
        add!(labels, label)
    end
    add!(pl, labels)
    return labels
end

"""
    PolarPlane(; r_max=4.0, n_radii=8, n_circles=4, kw...)

Radial grid: `n_radii` spokes and `n_circles` concentric circles, plus
`polar_to_point(θ, r)`.
"""
mutable struct PolarPlane <: CoordinateObject
    group::VGroup
    axis::Line          # the θ=0 radius: the LIVE map, like NumberLine's axis
    r_max::Float64
    parents::Vector{Mobject}      # the node contract
end
PolarPlane(g, axis, r_max) = _link_wrapper!(PolarPlane(g, axis, Float64(r_max), Mobject[]))

function PolarPlane(; r_max::Real = 4.0, n_radii::Int = 8, n_circles::Int = 4,
                    radius::Real = 3.0, color = BLUE, stroke_width::Real = 1.5,
                    opacity::Real = 0.6)
    g = VGroup()
    # The θ=0 radius always exists — it is the geometry the map is read off
    # With n_radii=0 it stays invisible.
    axis = Line(ORIGIN, Point3f(radius, 0, 0))
    set_stroke!(axis; color, width = stroke_width,
                opacity = n_radii > 0 ? opacity : 0.0)
    add!(g, axis)
    for k in 1:(n_radii - 1)
        θ = k * TAU / n_radii
        l = Line(ORIGIN, Point3f(radius * cos(θ), radius * sin(θ), 0))
        set_stroke!(l; color, width = stroke_width, opacity)
        add!(g, l)
    end
    for k in 1:n_circles
        c = Circle(radius = radius * k / n_circles)
        set_stroke!(c; color, width = stroke_width, opacity)
        set_fill!(c; opacity = 0)
        add!(g, c)
    end
    return PolarPlane(g, axis, Float64(r_max))
end

"""
    polar_to_point(plane, θ, r) → the scene point at that angle and radius.

Read off the LIVE θ=0 radius, like `c2p` reads its axes. Shift, scale and
in-plane rotation of the plane are all honoured.
"""
function polar_to_point(pp::PolarPlane, θ::Real, r::Real)
    o = get_start(pp.axis)
    ux = (get_end(pp.axis) - o) / pp.r_max
    uy = rotate_vector(ux, TAU / 4)
    return Point3f(o + r * (cos(θ) * ux + sin(θ) * uy))
end

"""
    ThreeDAxes(x_range, y_range, z_range; width, height, depth, kw...)

Three NumberLines and a 3-D map. `c2p(ax, x, y, z)` composes the same way as
in 2-D, so everything that placed things through `c2p` keeps working.
"""
mutable struct ThreeDAxes <: CoordinateObject
    group::VGroup
    x_axis::NumberLine
    y_axis::NumberLine
    z_axis::NumberLine
    parents::Vector{Mobject}      # the node contract
end
ThreeDAxes(g, x, y, z) = _link_wrapper!(ThreeDAxes(g, x, y, z, Mobject[]))

function ThreeDAxes(xs = nothing, ys = nothing, zs = nothing;
                    x_range = nothing, y_range = nothing, z_range = nothing,
                    width = nothing, height = nothing, depth = nothing, kw...)
    x_range = _range_of(:x_range, xs, x_range, (-4.0, 4.0, 1.0))
    y_range = _range_of(:y_range, ys, y_range, (-4.0, 4.0, 1.0))
    z_range = _range_of(:z_range, zs, z_range, (-3.0, 3.0, 1.0))
    # the numbers are placed once each axis STANDS, as `Axes` places its y
    # numbers (GL's `add_coordinate_labels`: `next_to` the tick, unrotated, the
    # 0 left to the x axis). Born inside the NumberLine they would rotate with
    # it: the y labels on their side, the z labels edge-on to the camera, and
    # the 0 drawn three times.
    numbers = get(kw, :include_numbers, false)
    cfg = merge(NamedTuple(kw), (include_numbers = false,))
    xa = NumberLine(x_range; width, cfg...)
    ya = NumberLine(y_range; width = height, cfg...)
    za = NumberLine(z_range; width = depth, cfg...)
    rotate!(ya.group, PI / 2)                       # into +y
    rotate!(za.group, -PI / 2; axis = UP)           # into +z
    if numbers
        _add_axis_numbers!(xa, cfg; skip_zero = false)
        # LEFT of the standing line, upright in the xy plane (the z labels
        # face the camera too); an explicit direction in `kw` wins, as in Axes
        _add_axis_numbers!(ya, merge((line_to_number_direction = LEFT,), cfg))
        _add_axis_numbers!(za, merge((line_to_number_direction = LEFT,), cfg))
    end
    for a in (xa, ya, za)                           # coordinate zero at the origin
        shift!(a.group, -number_to_point(a, 0))
    end
    ax = ThreeDAxes(VGroup(), xa, ya, za)
    add!(ax.group, xa.group, ya.group, za.group)
    center!(ax.group)
    return ax
end

get_origin(ax::ThreeDAxes) = number_to_point(ax.x_axis, 0)
get_x_axis(ax::ThreeDAxes) = ax.x_axis
get_y_axis(ax::ThreeDAxes) = ax.y_axis
function coords_to_point(ax::ThreeDAxes, x::Real, y::Real, z::Real)
    o = get_origin(ax)
    return Point3f(o + (number_to_point(ax.x_axis, x) - o) +
                   (number_to_point(ax.y_axis, y) - o) +
                   (number_to_point(ax.z_axis, z) - o))
end
coords_to_point(ax::ThreeDAxes, xs::_Numbers, ys::_Numbers, zs::_Numbers) =
    coords_to_point.(Ref(ax), xs, ys, zs)
# GL's p2c on three axes: each projects the point onto itself (as on an Axes)
point_to_coords(ax::ThreeDAxes, p) = (
    point_to_number(ax.x_axis, p),
    point_to_number(ax.y_axis, p),
    point_to_number(ax.z_axis, p),
)
point_to_coords(ax::ThreeDAxes, ps::Union{_PointArray,AbstractMatrix{<:Real}}) = (
    _map_points(p -> point_to_number(ax.x_axis, p), ps),
    _map_points(p -> point_to_number(ax.y_axis, p), ps),
    _map_points(p -> point_to_number(ax.z_axis, p), ps),
)

# ═══════════════════════════════════════════════════════════════════════
# Living in a scene: every coordinate object IS its group
# ═══════════════════════════════════════════════════════════════════════
# Delegating these is what gives shift!/scale!/rotate!/next_to! for free —
# they all go through apply_points_function! and the bbox.

# ONE set of methods over the abstract type, not five sets over the concrete
# ones. That is not tidiness — it is correctness of a measured kind.
#
# `rotate!(m::VMobject, angle; axis, about_point, kw...)` is a KEYWORD
# function. With a single method Julia constant-folds the empty keyword tuple
# and `rotate!(circle, θ)` allocates nothing; adding five more keyword methods
# to the same generic function pushes every call — including the VMobject one
# that has nothing to do with coordinates — onto the dynamic keyword path.
# The hot loop's zero allocations become 272 bytes per call, and spelling the
# keywords out does NOT fix it: only having fewer methods does.

# The delegation itself (family, updaters, box, transforms, style, flags,
# draw order) lives in core/wrappers.jl, where it is written ONCE for every
# type that wraps a group — this one, DecimalNumber and the fields —
# over a Union, which is still ONE method per verb (the rule above).
Base.copy(m::CoordinateObject) = _copy_coord(m)

# The interpolation contract — the other four lines. Without them
# `animate(axes, (shift!, RIGHT))` throws, which is a perfectly ordinary thing
# to want. Everything delegates to the group: interpolating an Axes IS
# interpolating its geometry, and the map follows because the map is read off
# that geometry.
is_interpolable(::CoordinateObject) = true
interpolate!(dst::CoordinateObject, a::CoordinateObject, b::CoordinateObject,
             alpha::Real) = (interpolate!(dst.group, a.group, b.group, alpha); dst)
become!(dst::CoordinateObject, src::CoordinateObject) =
    (become!(dst.group, src.group); dst)
align_data!(a::CoordinateObject, b::CoordinateObject) = (align_data!(a.group, b.group); a)
_align_pair!(a::CoordinateObject, b::CoordinateObject, padding::Symbol) =
    (align_data!(a.group, b.group; padding); a)

# copy has to rebuild the wrapper around the COPIED group, so that the copy's
# map reads the copy's geometry and not the original's.
#
# The OUTER group is copied too, and the wrappers are rebuilt around the
# copy's children: its updaters (re-aimed at the copy, wrappers.jl), its
# suspension, its z and anything added to it later (`add!(ax, graph)`) travel
# with the copy, as in GL.
"A NumberLine wrapper around an already-copied group: its axis, ticks and labels are that group's first three children, and its tip, if it has one, where the original's was."
function _numberline_over(g::VGroup, m::NumberLine)
    at = m.tip === nothing ? nothing : findfirst(x -> x === m.tip, m.group.submobjects)
    nl = NumberLine(
        g,
        g.submobjects[1],
        g.submobjects[2],
        g.submobjects[3],
        m.x_min,
        m.x_max,
        m.x_step,
        m.line_to_number_direction,
        m.line_to_number_buff,
        m.num_decimal_places,
        m.numbers_to_exclude,
        at === nothing ? m.tip : g.submobjects[at],
    )
    _rebind_wrapper_calls!(g, m, nl)
    return nl
end
_copy_coord(m::NumberLine) = _numberline_over(copy(m.group), m)
"An Axes wrapper around an already-copied group: the x and y axes are its first two children."
function _axes_over(g::VGroup, m::Axes)
    x = _numberline_over(g.submobjects[1]::VGroup, m.x_axis)
    y = _numberline_over(g.submobjects[2]::VGroup, m.y_axis)
    ax = Axes(g, x, y)
    _rebind_wrapper_calls!(g, m, ax)
    return ax
end
_copy_coord(m::Axes) = _axes_over(copy(m.group), m)
function _copy_coord(m::NumberPlane{K}) where {K}
    g = copy(m.group)                       # children: faded, background, axes
    fd, bg = g.submobjects[1]::VGroup, g.submobjects[2]::VGroup
    ax = _axes_over(g.submobjects[3]::VGroup, m.axes)
    pl = NumberPlane{K}(g, ax, bg, fd)
    _rebind_wrapper_calls!(g, m, pl)
    return pl
end
function _copy_coord(m::PolarPlane)
    g = copy(m.group)
    pp = PolarPlane(g, g.submobjects[1], m.r_max)   # child 1 IS the θ=0 axis
    _rebind_wrapper_calls!(g, m, pp)
    return pp
end
function _copy_coord(m::ThreeDAxes)
    g = copy(m.group)
    x = _numberline_over(g.submobjects[1]::VGroup, m.x_axis)
    y = _numberline_over(g.submobjects[2]::VGroup, m.y_axis)
    z = _numberline_over(g.submobjects[3]::VGroup, m.z_axis)
    ax = ThreeDAxes(g, x, y, z)
    _rebind_wrapper_calls!(g, m, ax)
    return ax
end

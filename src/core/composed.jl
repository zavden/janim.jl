# core/composed.jl — mobjects composed of mobjects (course 4.1.3).
#
# Six of Manim's objects are made of pieces the engine already has: a tracker
# that stores a logarithm, an arc placed by two lines, one path through
# several arcs, a disc as a mesh, an outline that redraws itself on an
# updater, and "label = value" over a tracker. ManimGL's `SampleSpace` is the
# seventh and lives in core/probability.jl.
#
# `Variable` (and `SampleSpace`) are WRAPPERS, like `DecimalNumber` and the
# coordinate objects (core/wrappers.jl): a node holding the group it draws
# plus the handles Manim reaches by attribute — `variable.tracker`,
# `variable.label`, `variable.value` — which a `VMobject` has no field for.
# Their structs are defined here, before wrappers.jl names them in `_Wrapper`.

using LinearAlgebra: norm
using StaticArrays: SVector

# ═══════════════════════════════════════════════════════════════════════
# ExponentialValueTracker — a tracker that moves geometrically
# ═══════════════════════════════════════════════════════════════════════

"""
    ExponentialValueTracker(value = 1.0)

A [`ValueTracker`](@ref) that stores `log(value)`, so animating it moves the
value GEOMETRICALLY — ManimGL's:

```julia
growth = ExponentialValueTracker(1.0)
play!(scene, animate(growth, (set_value!, 1000.0)); run_time = 3)
```

Halfway from 1 to 100 it reads 10, and from 1 to 1000 about 31.6: equal
times multiply the value by equal factors, which is what a zoom over orders
of magnitude wants. The value must stay positive.

ManimGL 1.7.2 stores its constructor's argument AS the logarithm
(`ExponentialValueTracker(5)` reads e⁵ there, measured); here the
constructor takes the value, as [`set_value!`](@ref) does in both. It is a
type of its own beside `ValueTracker` for the reason
[`ComplexValueTracker`](@ref) is: what the field holds is not a runtime
option in Julia.
"""
mutable struct ExponentialValueTracker <: Mobject
    value::Float64                  # log(value): what interpolates
    updaters::Vector{Updater}
    parents::Vector{Mobject}
end

function _exponential_value(x::Real)
    x > 0 || throw(ArgumentError(
        "an ExponentialValueTracker holds positive values, got $x"))
    return Float64(x)
end

ExponentialValueTracker(value::Real = 1.0) =
    ExponentialValueTracker(log(_exponential_value(value)), Updater[], Mobject[])

get_value(v::ExponentialValueTracker) = exp(v.value)
set_value!(v::ExponentialValueTracker, x::Real) = (v.value = log(_exponential_value(x)); v)
increment_value!(v::ExponentialValueTracker, dx::Real) = set_value!(v, get_value(v) + dx)

is_interpolable(::ExponentialValueTracker) = true
Base.copy(v::ExponentialValueTracker) =
    ExponentialValueTracker(v.value, copy(v.updaters), Mobject[])
interpolate!(dst::ExponentialValueTracker, a::ExponentialValueTracker,
             b::ExponentialValueTracker, alpha::Real) =
    (dst.value = a.value + alpha * (b.value - a.value); dst)
become!(dst::ExponentialValueTracker, src::ExponentialValueTracker) =
    (dst.value = src.value; dst)

has_updaters(v::ExponentialValueTracker) = !isempty(v.updaters)
get_updaters(v::ExponentialValueTracker) = v.updaters
add_updater!(v::ExponentialValueTracker, f; call::Bool = true, parallel::Bool = false) =
    (push!(v.updaters, Updater(f; parallel)); call && update!(v, 0.0); v)
function update!(v::ExponentialValueTracker, dt::Real = 0.0; recurse::Bool = true)
    for u in v.updaters
        u(v, dt)
    end
    return v
end
get_num_points(::ExponentialValueTracker) = 0
has_points(::ExponentialValueTracker) = false

# ═══════════════════════════════════════════════════════════════════════
# TangentialArc, ArcPolygonFromArcs — arcs placed by other mobjects
# ═══════════════════════════════════════════════════════════════════════

"""
    TangentialArc(line1, line2, radius; corner = (1, 1), kw...)

The arc of `radius` tangent to two crossing lines — Manim CE's:

```julia
line1 = Line(3LEFT, 3RIGHT)
line2 = rotate!(Line(3UP, 3DOWN), 20DEGREES; about_point = ORIGIN)
TangentialArc(line1, line2, 1.5; corner = (1, -1))
```

`corner = (s1, s2)` picks one of the four corners the lines make: each sign
says which way to go along the corresponding line, from the intersection
(+1 along the line's own direction, start to end). The arc touches both
lines, at the same distance from the corner, and lands on CE's endpoints to
1e-6 in all four corners.

Like [`IntegerMobject`](@ref) it is a constructor, not a type: what it
returns is an [`ArcBetweenPoints`](@ref) (CE's class derives from it), so
[`get_arc_center`](@ref) reads its centre back and the radius is the
distance from there to an end. The other keywords are the arc's style.
"""
function TangentialArc(line1::VMobject, line2::VMobject, radius::Real;
                       corner = (1, 1), kw...)
    r = Float64(radius)
    r > 0 || throw(ArgumentError("a tangential arc needs a positive radius, got $radius"))
    length(corner) == 2 || throw(ArgumentError(
        "corner is a pair of signs, (±1, ±1), got $corner"))
    v3(p) = SVector{3,Float64}(p[1], p[2], p[3])
    intersection = v3(line_intersection(get_start(line1), get_end(line1),
                                        get_start(line2), get_end(line2)))
    first = corner[1] * v3(get_unit_vector(line1))
    second = corner[2] * v3(get_unit_vector(line2))
    distance = r / tan(angle_between_vectors(first, second) / 2)
    first_point = intersection + distance * first
    second_point = intersection + distance * second
    # counter-clockwise from start to end, so the arc bulges into the corner
    cross_z = first[1] * second[2] - first[2] * second[1]
    start, stop = cross_z < 0 ? (first_point, second_point) : (second_point, first_point)
    half_chord = norm(stop - start) / 2
    return ArcBetweenPoints(Point3f(start), Point3f(stop);
                            angle = 2 * asin(min(1.0, half_chord / r)), kw...)
end

# The tags of the shapes Manim derives from `Arc` (the classes CE's
# ArcPolygonFromArcs accepts).
const _ARC_POLYGON_TAGS = (:Arc, :ArcBetweenPoints, :Circle, :Dot, :SmallDot, :Ellipse,
                   :Angle, :AnnotationDot)

"""
    ArcPolygonFromArcs(arcs...; kw...)

One closed path through arcs given in order — Manim CE's:

```julia
a, b, c = Point3f(-1, 0, 0), Point3f(1, 0, 0), Point3f(0, sqrt(3), 0)
reuleaux = ArcPolygonFromArcs(
    ArcBetweenPoints(a, b; angle = PI / 3),
    ArcBetweenPoints(b, c; angle = PI / 3),
    ArcBetweenPoints(c, a; angle = PI / 3);
    fill_color = PURPLE,
    fill_opacity = 0.8,
)
```

Where an arc does not end on the next one's start, the gap is closed with a
straight segment cut into as many curves as CE gives it (the arc's curve
count times the gap-to-arc length ratio, plus one); arcs that meet are joined
seamlessly, so the whole is ONE subpath that fills as one shape. The arcs
stay as children and are drawn too — give them `stroke_width = 0` to see the
outline alone. Every argument must be an arc ([`Arc`](@ref),
[`ArcBetweenPoints`](@ref), [`Circle`](@ref)…); the keywords are the
outline's style.
"""
const ArcPolygonFromArcs = VMobject{:ArcPolygonFromArcs}

function (::Type{ArcPolygonFromArcs})(arcs::Mobject...; kw...)
    (!isempty(arcs) && all(a -> a isa VMobject && tag(a) in _ARC_POLYGON_TAGS, arcs)) ||
        throw(ArgumentError("All ArcPolygon submobjects must be of type Arc/ArcBetweenPoints"))
    m = vmob(:ArcPolygonFromArcs; kw...)
    add!(m, arcs...)
    set_points!(m, get_points(arcs[1]))
    n = length(arcs)
    for (i, arc) in enumerate(arcs)
        following = arcs[mod1(i + 1, n)]
        gap_start = SVector{3,Float64}(get_end(arc)...)
        gap_end = SVector{3,Float64}(get_start(following)...)
        gap = norm(gap_end - gap_start)
        arc_length = Float64(get_arc_length(arc))
        if gap > 1e-6 && arc_length > 0
            pieces = trunc(Int, get_num_curves(arc) * gap / arc_length) + 1
            for step in 1:pieces
                add_line_to!(m, Point3f(gap_start + (gap_end - gap_start) * (step / pieces)))
            end
        end
        i < n && append_points!(m, @view get_points(following)[2:end])
    end
    return m
end

# ═══════════════════════════════════════════════════════════════════════
# Disk3D — a flat disc as a mesh
# ═══════════════════════════════════════════════════════════════════════

"""
    Disk3D(; radius = 1, u_range = (0, 1), v_range = (0, TAU), resolution = (2, 100), …)

A flat disc as a shaded [`Surface`](@ref), for 3D scenes — ManimGL's:

```julia
disk = Disk3D(; radius = 1.2, color = TEAL)
rotate!(disk, 60DEGREES; axis = RIGHT)
```

The mesh is `(u cos v, u sin v, 0)` over `u_range × v_range`, then scaled by
`radius` about its own box centre, as GL does — which the 100 samples of `v`
leave 2.5e-4 off the origin (no sample lands on v = π). A `u_range` that
starts above 0 makes a ring. The other keywords are `Surface`'s (`color`,
`opacity`, `shading`…).
"""
function Disk3D(; radius::Real = 1.0, u_range = (0.0, 1.0), v_range = (0.0, TAU),
                resolution::NTuple{2,Int} = (2, 100), kw...)
    s = Surface((u, v) -> (u * cos(v), u * sin(v), 0.0 * u);
                u_range = (Float64(u_range[1]), Float64(u_range[2])),
                v_range = (Float64(v_range[1]), Float64(v_range[2])),
                resolution, kw...)
    return scale!(s, Float64(radius))
end

# ═══════════════════════════════════════════════════════════════════════
# AnimatedBoundary — an outline that keeps drawing itself
# ═══════════════════════════════════════════════════════════════════════

"Every member with points of `first` becomes the [a, b] stretch of its partner in `second`."
function _boundary_become_partial!(first::VMobject, second::VMobject, a::Real, b::Real)
    targets = [x for x in get_family(first) if x isa VMobject && has_points(x)]
    sources = [x for x in get_family(second) if x isa VMobject && has_points(x)]
    for (target, source) in zip(targets, sources)
        pointwise_become_partial!(target, source, a, b)
    end
    return first
end

"""
    AnimatedBoundary(m; colors = [BLUE_D, BLUE_B, BLUE_E, GREY_BROWN], max_stroke_width = 3,
                     cycle_rate = 0.5, back_and_forth = true, draw_rate_func = smooth,
                     fade_rate_func = smooth)

An outline of `m` that keeps drawing itself in cycling colours — ManimGL's:

```julia
boundary = AnimatedBoundary(square; cycle_rate = 1.0)
add!(scene, square, boundary)
wait!(scene, 4)                 # it runs on its own updater
```

Two stroke-only copies of `m`'s outline (`boundary[1]` and `boundary[2]`):
the first grows in the current colour — and with `back_and_forth`, shrinks
back from its start every other cycle — while the second fades out in the
previous one. `cycle_rate` is cycles per second, counted by the boundary's
own updater from the `dt`s it is given, so it moves through every `wait!`
and `play!` while it is on stage. `m` itself is never touched: add it
yourself if it should show.
"""
function AnimatedBoundary(vmobject::VMobject;
                          colors = [BLUE_D, BLUE_B, BLUE_E, GREY_BROWN],
                          max_stroke_width::Real = 3.0, cycle_rate::Real = 0.5,
                          back_and_forth::Bool = true,
                          draw_rate_func::Function = smooth,
                          fade_rate_func::Function = smooth, kw...)
    palette = collect(colors)
    isempty(palette) && throw(ArgumentError("AnimatedBoundary needs at least one colour"))
    width = Float64(max_stroke_width)
    rate = Float64(cycle_rate)
    copies = [set_fill!(set_stroke!(copy(vmobject); width = 0); opacity = 0) for _ in 1:2]
    boundary = vmob(:AnimatedBoundary; kw...)
    add!(boundary, copies...)
    total_time = Ref(0.0)
    growing, fading = copies
    add_updater!(boundary, function (mob, dt)
        time = total_time[] * rate
        n = length(palette)
        index = floor(Int, mod(time, n))            # 0-based, as GL counts
        alpha = mod(time, 1)
        draw_alpha = draw_rate_func(alpha)
        fade_alpha = fade_rate_func(alpha)
        bounds = back_and_forth && isodd(floor(Int, time)) ? (1 - draw_alpha, 1) :
                 (0, draw_alpha)
        _boundary_become_partial!(growing, vmobject, bounds...)
        set_stroke!(growing; color = palette[index + 1], width)
        if time >= 1
            _boundary_become_partial!(fading, vmobject, 0, 1)
            set_stroke!(fading; color = palette[mod(index - 1, n) + 1],
                        width = (1 - fade_alpha) * width)
        end
        total_time[] += dt
        return mob
    end)
    return boundary
end

# ═══════════════════════════════════════════════════════════════════════
# Variable — "label = value" over a tracker
# ═══════════════════════════════════════════════════════════════════════

"""
    Variable(value, label; var_type = DecimalNumber, num_decimal_places = 2, kw...)

"label = value", the value following a [`ValueTracker`](@ref) — Manim CE's:

```julia
x = Variable(1.0, "x"; num_decimal_places = 2)
add!(scene, x)
play!(scene, animate(x.tracker, (set_value!, 10.0)); run_time = 3)
```

A string label is a [`Tex`](@ref) (CE's `MathTex`; here the default route,
no LaTeX), any mobject is used as it is, and the "=" becomes a child of the
label, as in CE. `var_type` is [`DecimalNumber`](@ref) (with
`num_decimal_places`) or [`IntegerMobject`](@ref); the value carries an
updater that reads the tracker every frame.

Three handles, as CE's attributes: `x.tracker` is the `ValueTracker` to
animate, `x.label` and `x.value` the two parts. It is a wrapper like
`DecimalNumber`: it lays out, moves and animates as the group of its two
parts.
"""
mutable struct Variable <: Mobject
    group::VMobject                 # VGroup(label, value): what draws
    label::Mobject
    value::DecimalNumber
    tracker::ValueTracker
    parents::Vector{Mobject}        # the node contract
end

"The group a `Variable` draws (`_Wrapper`'s contract, core/wrappers.jl)."
_inner(v::Variable) = v.group

function Variable(var::Real, label; var_type = DecimalNumber,
                  num_decimal_places::Integer = 2, kw...)
    (var_type === DecimalNumber || var_type === IntegerMobject) || throw(ArgumentError(
        "Variable's var_type is DecimalNumber or IntegerMobject, got $var_type"))
    label_mob = label isa AbstractString ? Tex(label) : label
    label_mob isa Mobject || throw(ArgumentError(
        "Variable's label is a string or a mobject, got a $(typeof(label))"))
    equals = Tex("=")
    next_to!(equals, label_mob, RIGHT)
    add!(label_mob, equals)
    tracker = ValueTracker(var)
    value = var_type === IntegerMobject ? IntegerMobject(get_value(tracker)) :
            DecimalNumber(get_value(tracker); num_decimal_places = Int(num_decimal_places))
    add_updater!(value, d -> set_value!(d, get_value(tracker)))
    next_to!(value, label_mob, RIGHT)
    group = VGroup(label_mob, value; kw...)
    return _link_wrapper!(Variable(group, label_mob, value, tracker, Mobject[]))
end

# A copy draws its own glyphs and follows the SAME tracker: the value's
# updater reads the tracker it was built with, so a second tracker would be
# a handle that moves nothing.
function Base.copy(v::Variable)
    g = copy(v.group)
    c = Variable(g, g.submobjects[1], g.submobjects[2]::DecimalNumber, v.tracker, Mobject[])
    _rebind_wrapper_calls!(g, v, c)
    return _link_wrapper!(c)
end

is_interpolable(::Variable) = true
interpolate!(dst::Variable, a::Variable, b::Variable, alpha::Real) =
    (interpolate!(dst.group, a.group, b.group, alpha); dst)
become!(dst::Variable, src::Variable) = (become!(dst.group, src.group); dst)
align_data!(a::Variable, b::Variable) = (align_data!(a.group, b.group); a)
_align_pair!(a::Variable, b::Variable, padding::Symbol) =
    (align_data!(a.group, b.group; padding); a)

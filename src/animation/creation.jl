# animation/creation.jl — DrawBorderThenFill and Write, the rest of the
# appearance animations and the generic escape valve.
#
# Port of manimlib/animation/{creation,growing,update}.py. Nothing here is a
# new MECHANISM: it is the standard life cycle plus two pieces that already
# exist — `pointwise_become_partial!` (which cuts by subpath) and the
# exact-at-the-ends `interpolate!`. That second one is what makes «it ends
# EXACT» a property of the design instead of a tolerance: at α=1 the style
# rows are COPIED from the snapshot, not lerped towards it.

# ═══════════════════════════════════════════════════════════════════════
# DrawBorderThenFill — the two-half animation (creation.py:69)
# ═══════════════════════════════════════════════════════════════════════
#
# First half: draw the BORDER, an outline of the mobject with no fill and a
# borrowed stroke. Second half: cross-fade that outline into the real thing —
# the fill rises and the borrowed stroke settles back to what it really was.
#
# Both halves come out of ONE number: integer_interpolate(0, 2, α) splits the
# rate function in two and hands back which half we are in plus how far into
# it. That is why the default rate_func is `double_smooth` — a full ease in
# each half, so the two gestures read as two.

mutable struct DrawBorderThenFill <: Animation
    base::AnimBase
    stroke_width::Float64
    stroke_color::Any                   # nothing = each member's own colour
    outline::Union{Nothing,Mobject}     # built in begin!, like every snapshot
    triples::Vector{NTuple{3,Mobject}}  # (live, snapshot, outline) per member
    reverse_lag::Bool                   # Unwrite: the LAST child leaves first
end

"""
    DrawBorderThenFill(m; stroke_width=2, stroke_color=nothing, run_time=2, …)

Draw `m`'s outline and then fill it in — the animation that makes a shape look
DRAWN rather than dropped in.

`stroke_color=nothing` gives each family member its OWN colour (`get_color`:
its fill when it has one, its stroke otherwise), so a two-coloured formula
draws each glyph in its own colour. Manim passes a single colour for the whole
mobject; ours is the same thing when the mobject is one colour, and better
when it is not.
"""
function DrawBorderThenFill(m::VMobject; stroke_width::Real = 2.0,
                            stroke_color = nothing, run_time::Real = 2.0,
                            rate_func::Function = double_smooth,
                            reverse_lag::Bool = false, kw...)
    DrawBorderThenFill(AnimBase(; mobject = m, run_time, rate_func, kw...),
                       Float64(stroke_width), stroke_color, nothing,
                       NTuple{3,Mobject}[], reverse_lag)
end

"""
The outline: same points, no fill, and a stroke BORROWED for the occasion.

Two details that are easy to get wrong. The colours are read from the ORIGINAL
(reading them after switching the fill off would return the stroke's colour —
`get_color` answers "fill if you have one"). And the borrowed stroke forces
opacity 1: manim can leave the opacity alone because its mobjects hide their
stroke with width 0, but ours are entitled to hide it with alpha 0 — a `Tex`
glyph is born `stroke_opacity=0`, and without this the border half would draw
nothing at all.
"""
function _borrowed_outline(@nospecialize(m::VMobject), width::Real, color)
    colours = [(sub isa VMobject && has_points(sub)) ? get_color(sub) : nothing
               for sub in get_family(m)]
    o = copy(m)
    set_fill!(o; opacity = 0)
    for (sub, c) in zip(get_family(o), colours)
        (c === nothing || !(sub isa VMobject)) && continue
        set_stroke!(sub; color = color === nothing ? c : color,
                    width = width, opacity = 1, recurse = false)
    end
    return o
end

"Adopt `src`'s style ROW BY ROW (no flattening: per-point style survives)."
function _adopt_style!(@nospecialize(dst::VMobject), @nospecialize(src::VMobject))
    dst.stroke_rgba .= src.stroke_rgba
    dst.fill_rgba .= src.fill_rgba
    dst.stroke_width .= src.stroke_width
    return dst
end

function begin!(d::DrawBorderThenFill)
    m = d.base.mobject
    m isa VMobject || throw(ArgumentError(
        "DrawBorderThenFill needs vector geometry (a VMobject): a $(typeof(m)) " *
        "has no border to draw. For anything else, FadeIn is the general tool."))
    d.outline = _borrowed_outline(m, d.stroke_width, d.stroke_color)
    d.base.starting_mobject = copy(m)
    # the family pattern, NOT the parent: pointwise_become_partial! works on
    # ONE mobject's points, so on a Tex — a parent with no points — calling it
    # on the parent would draw nothing.
    d.triples = _families(m, d.base.starting_mobject, d.outline)
    interpolate!(d, 0.0)
    return d
end

function interpolate!(d::DrawBorderThenFill, alpha::Real)
    n = length(d.triples)
    for (i, (sub, start, out)) in enumerate(d.triples)
        (sub isa VMobject && start isa VMobject && out isa VMobject) || continue
        idx = d.reverse_lag ? n + 1 - i : i
        a = _sub_alpha(d.base, alpha, idx, n)
        half, sub_a = integer_interpolate(0, 2, a)
        if half == 0
            pointwise_become_partial!(sub, out, 0, sub_a)
            _adopt_style!(sub, out)    # idempotent: survives a rate_func that
                                       # walks backwards (there_and_back)
        else
            # outline → the real thing. The points of both ends are identical
            # (the outline IS a copy), so this is a pure style interpolation —
            # and at sub_a=1 exactly it COPIES the snapshot's rows: the
            # borrowed stroke returns to its true value, zero included.
            interpolate!(sub, out, start, sub_a)
        end
    end
    return d
end

"""
Exact α=1, and — for a remover (Unwrite) — the mobject handed back intact.

A reversed DrawBorderThenFill ends with its points collapsed and its style
borrowed; manim leaves that husk behind. Since the mobject is leaving the
scene anyway, we restore the snapshot: re-adding it later shows the real
thing. The last drawn frame is unaffected — `finish!` runs after it.
"""
function finish!(d::DrawBorderThenFill)
    interpolate!(d, _closing_alpha(d.base))
    if is_remover(d) && d.base.starting_mobject !== nothing
        become!(d.base.mobject, d.base.starting_mobject)
    end
    return d
end

"Family members that actually carry ink — what Write's numbers are keyed on."
_n_inked(m::Mobject) = count(get_family(m)) do sub
    sub isa VMobject && has_points(sub)
end

"""
    Write(m; run_time=auto, lag_ratio=auto, rate_func=linear, kw...)

`DrawBorderThenFill` with a LAG per family member: the pieces are written one
after another, the way a hand writes. Manim's automatic numbers, measured off
the real thing:

    run_time  = 1 if fewer than 15 inked members, else 2
    lag_ratio = min(4/(n+1), 0.2)

`rate_func=linear`, because the easing that
matters is already inside each member's two halves.
"""
function Write(m::VMobject; run_time::Real = -1, lag_ratio::Real = -1,
               rate_func::Function = linear, kw...)
    n = _n_inked(m)
    DrawBorderThenFill(m;
        run_time = run_time < 0 ? (n < 15 ? 1.0 : 2.0) : Float64(run_time),
        lag_ratio = lag_ratio < 0 ? min(4.0 / (n + 1.0), 0.2) : Float64(lag_ratio),
        rate_func = rate_func, kw...)
end

"""
    Unwrite(m; reverse=true, kw...)

`Write` run backwards: the ink is erased and the mobject leaves the scene.
`reverse=true` (the default) erases the LAST piece first, which is what makes
it read as un-writing rather than as a second, backwards writing.

CE gets that order by inverting the mobject's children in `begin` and putting
them back in `finish`; we remap the lag index instead — same picture, no
structural mutation of the user's mobject (swapping children would orphan
every external reference and every key group).
"""
function Unwrite(m::VMobject; rate_func::Function = linear, reverse::Bool = true,
                 remover::Bool = true, kw...)
    d = Write(m; rate_func = t -> rate_func(1 - t), remover = remover, kw...)
    d.reverse_lag = reverse
    return d
end

"""
    Uncreate(m; kw...)

`ShowCreation` backwards: the stroke retreats along its own path and the
mobject leaves the scene. Like `Unwrite`, it hands the mobject back intact.
"""
Uncreate(m::Mobject; rate_func::Function = smooth, remover::Bool = true, kw...) =
    ShowCreation(m; rate_func = t -> rate_func(1 - t), remover = remover, kw...)

# ═══════════════════════════════════════════════════════════════════════
# The growing family (growing.py) — Transforms with a manufactured START
# ═══════════════════════════════════════════════════════════════════════
#
# Every one of them is the same idea: the animation's target is the mobject as
# it stands, and its START is a copy scaled to nothing at some point. The
# start is built INSIDE begin!, so chaining inside a Succession
# snapshots the state at the right instant.

"""
    GrowFromPoint(m, point; point_color=nothing, path_arc=0, kw...)

`m` grows out of `point`. With `point_color`, the start is also tinted that
colour, so the growth carries a colour change as well.
"""
function GrowFromPoint(m::Mobject, point; point_color = nothing,
                       path_arc::Real = 0.0, path_arc_axis = OUT, kw...)
    make_start = function ()
        s = copy(m)
        scale!(s, 0)
        move_to!(s, Point3f(point))
        point_color === nothing || set_color!(s; color = point_color)
        return s
    end
    t = Transform(AnimBase(; mobject = m, kw...), nothing, nothing,
                  () -> copy(m), make_start, NTuple{3,Mobject}[], Bool[])
    t.path_arc = Float64(path_arc)
    t.path_arc_axis = Point3f(path_arc_axis)
    return t
end

"`m` grows out of its own centre."
GrowFromCenter(m::Mobject; kw...) = GrowFromPoint(m, get_center(m); kw...)

"`m` grows out of one edge of its bounding box: `GrowFromEdge(bar, DOWN)`."
GrowFromEdge(m::Mobject, edge; kw...) =
    GrowFromPoint(m, get_bounding_box_point(m, Point3f(edge)); kw...)

# ── an arrow drawn along its own spine ──────────────────────────────────────
#
# `Arrow` is one closed contour and keeps none of its arguments, and the ones
# it was built with go stale when it is scaled, turned or mirrored. So the
# spine — the circle or the line in the middle of the shaft — is read back
# from the points, once, when the animation begins, and each frame builds the
# contour of the first stretch of it. The arithmetic is Janim.py's
# (`arrow_spine`, `arrow_points_along`), in the same order.

const _Vec2 = SVector{2,Float64}
_dot2(a::_Vec2, b::_Vec2) = a[1] * b[1] + a[2] * b[2]
_cross2(a::_Vec2, b::_Vec2) = a[1] * b[2] - a[2] * b[1]
_norm2(a::_Vec2) = sqrt(_dot2(a, a))

"The centre of the circle through three points of the plane; `nothing` when they are in line."
function _circle_centre(a::_Vec2, b::_Vec2, c::_Vec2)
    d = 2 * (a[1] * (b[2] - c[2]) + b[1] * (c[2] - a[2]) + c[1] * (a[2] - b[2]))
    abs(d) < 1e-12 && return nothing
    x = (_dot2(a, a) * (b[2] - c[2]) + _dot2(b, b) * (c[2] - a[2]) + _dot2(c, c) * (a[2] - b[2])) / d
    y = (_dot2(a, a) * (c[1] - b[1]) + _dot2(b, b) * (a[1] - c[1]) + _dot2(c, c) * (b[1] - a[1])) / d
    return _Vec2(x, y)
end

"The shaft and the tip of a flat [`Arrow`](@ref), as `_arrow_spine` reads them off its contour."
struct _ArrowSpine
    m::Int                          # points of each side of the shaft
    z::Float64                      # the plane it lies in
    centre::Union{Nothing,_Vec2}    # of the shaft's circle; `nothing` for a straight one
    radius::Float64
    angle::Float64                  # where the start sits on that circle
    turn::Float64                   # +1 counterclockwise, −1 clockwise
    start::_Vec2
    along::_Vec2                    # a straight shaft's direction…
    out::_Vec2                      # …and the side its first run of points is on
    half::Float64                   # half the width, signed towards that side
    width::Float64
    shaft::Float64                  # its length, without the tip
    tip::NTuple{3,_Vec2}            # corner, apex, corner, in the neck's axes (along, out)
    tip_length::Float64
end

"""
    _arrow_spine(m) → _ArrowSpine or nothing

The spine of a filled arrow, read from its points as they are now.

The contour `Arrow` builds is one side of the shaft from the start to the tip
(m points), a corner of the tip, the apex, the other corner, and the other side
back (m points), closed: 2m + 9 points, m = 17 curved and 3 straight. `nothing`
for any other path, for an arrow tilted out of the screen's plane, and for one
stretched in a single direction, whose shaft is no longer an arc of a circle:
those can only be scaled.
"""
function _arrow_spine(m::VMobject)
    n = get_num_points(m)
    side = (n - 9) ÷ 2
    (n < 15 || 2side + 9 != n || iseven(side)) && return nothing
    low = reduce((a, b) -> min.(a, b), m.points)
    high = reduce((a, b) -> max.(a, b), m.points)
    size = norm(SVector{3,Float64}(high) - SVector{3,Float64}(low))
    size < 1e-9 && return nothing
    Float64(high[3]) - Float64(low[3]) > 1e-6 * max(size, 1.0) && return nothing

    p = [_Vec2(q[1], q[2]) for q in m.points]
    first_side = view(p, 1:side)                       # start → neck
    second_side = view(p, side+8:2side+7)              # neck → start
    start = 0.5 * (first_side[1] + second_side[side])
    neck = 0.5 * (first_side[side] + second_side[1])
    width = _norm2(first_side[1] - second_side[side])
    middle = (side + 1) ÷ 2
    c1 = _circle_centre(first_side[1], first_side[middle], first_side[side])
    c2 = _circle_centre(second_side[1], second_side[middle], second_side[side])
    if c1 !== nothing && c2 !== nothing && _norm2(first_side[1] - c1) < 1e3 * size
        centre = 0.5 * (c1 + c2)
        mean_radius(pts) = sum(i -> _norm2(pts[i] - centre), 1:2:side) / middle
        r1, r2 = mean_radius(first_side), mean_radius(second_side)
        sweep = 0.0                                    # anchor by anchor: it may pass half a turn
        for i in 3:2:side
            a, b = first_side[i-2] - centre, first_side[i] - centre
            sweep += atan(_cross2(a, b), _dot2(a, b))
        end
        radius = 0.5 * (r1 + r2)
        (radius < 1e-9 || abs(sweep) < 1e-9) && return nothing
        turn = sweep > 0 ? 1.0 : -1.0
        out = (neck - centre) / max(_norm2(neck - centre), 1e-12)
        along = turn * _Vec2(-out[2], out[1])
        half, shaft = 0.5 * (r1 - r2), radius * abs(sweep)
        angle = atan(start[2] - centre[2], start[1] - centre[1])
    else
        shaft = _norm2(neck - start)
        (shaft < 1e-9 || width < 1e-12) && return nothing
        centre, radius, angle, turn = nothing, 0.0, 0.0, 0.0
        along = (neck - start) / shaft
        out = (first_side[1] - second_side[side]) / width
        half = 0.5 * width
    end
    in_neck_axes(q) = _Vec2(_dot2(q - neck, along), _dot2(q - neck, out))
    tip = (in_neck_axes(p[side+2]), in_neck_axes(p[side+4]), in_neck_axes(p[side+6]))
    tip_length = tip[2][1]
    tip_length < 1e-9 && return nothing
    z = sum(q -> Float64(q[3]), m.points) / n
    spine = _ArrowSpine(side, z, centre, radius, angle, turn, start, along, out,
                        half, width, shaft, tip, tip_length)
    # not the arc (or the line) it was built as: it can only be scaled
    gap = maximum(maximum(abs, SVector{3,Float64}(a) - SVector{3,Float64}(b))
                  for (a, b) in zip(_arrow_points_along(spine, 1.0), m.points))
    return gap > 1e-4 * max(size, 1.0) ? nothing : spine
end

"""
    _arrow_points_along(spine, α) → Vector{Point3f}

The contour of the arrow drawn up to the fraction `α` of its spine (shaft and
tip): the shaft is the first stretch of the finished one, on the same circle,
and the tip sits on its end. A short stage is thinner and its tip smaller in
the proportions [`Arrow`](@ref) gives a short arrow — the two factory caps —
and the caps give way where the finished arrow passes them, so `α = 1` is the
arrow's own contour.
"""
function _arrow_points_along(s::_ArrowSpine, α::Real)
    width_cap, tip_cap = 0.1, 0.5         # Arrow's max_width_ and max_tip_length_to_length_ratio
    m, whole = s.m, s.shaft + s.tip_length
    len = α * whole
    w = min(1.0, max(width_cap, s.width / whole) * len / s.width)
    k = min(w, max(tip_cap, s.tip_length / whole) * len / s.tip_length)
    shaft = len - k * s.tip_length
    pts = Vector{_Vec2}(undef, 2m + 9)
    if s.centre === nothing
        along, out = s.along, s.out
        for i in 0:m-1
            q = s.start + (shaft * (i / (m - 1))) * along
            pts[i+1] = q + (w * s.half) * out
            pts[2m+7-i] = q - (w * s.half) * out
        end
        neck = s.start + shaft * along
    else
        sweep = s.turn * shaft / s.radius
        ray = _Vec2(0, 0)
        for i in 0:m-1
            a = s.angle + sweep * (i / (m - 1))
            ray = _Vec2(cos(a), sin(a))
            # the handles of an arc in quadratic pieces sit off the circle
            bulge = isodd(i) ? 1 / cos(sweep / (m - 1)) : 1.0
            pts[i+1] = s.centre + ((s.radius + w * s.half) * bulge) * ray
            pts[2m+7-i] = s.centre + ((s.radius - w * s.half) * bulge) * ray
        end
        out, along = ray, s.turn * _Vec2(-ray[2], ray[1])
        neck = s.centre + s.radius * out
    end
    c1, apex, c2 = map(q -> neck + k * (q[1] * along + q[2] * out), s.tip)
    pts[m+1], pts[m+2] = 0.5 * (pts[m] + c1), c1
    pts[m+3], pts[m+4] = 0.5 * (c1 + apex), apex
    pts[m+5], pts[m+6] = 0.5 * (apex + c2), c2
    pts[m+7] = 0.5 * (c2 + pts[m+8])
    pts[2m+8], pts[2m+9] = 0.5 * (pts[2m+7] + pts[1]), pts[1]
    return [Point3f(q[1], q[2], s.z) for q in pts]
end

"""
The two arrows of a [`DoubleArrow`](@ref) that is still one: a group with no
points of its own and two arrows out of the same point. `nothing` otherwise —
after `become!` or a `Transform` into one arrow the root holds the points.
"""
function _double_halves(m::Mobject)
    m isa VMobject && !has_points(m) && length(m.submobjects) == 2 || return nothing
    a, b = m.submobjects
    a isa Arrow && b isa Arrow && has_points(a) && has_points(b) || return nothing
    return maximum(abs, get_start(a) - get_start(b)) <= 1f-4 ? (a, b) : nothing
end

# `GrowArrow(m; along = true)`: the Transform of GrowFromPoint, whose colours
# and members it is, with the points of every arrow redrawn on its spine after
# each step. The two share ONE base, so the clock is read once.
mutable struct _GrowArrowAlong <: Animation
    base::AnimBase
    grow::Transform
    spines::Vector{Union{Nothing,_ArrowSpine}}      # one per pair of `grow`
end

function begin!(g::_GrowArrowAlong)
    # read before the start state (the arrow shrunk onto its start) replaces the points
    spines = IdDict{Mobject,Union{Nothing,_ArrowSpine}}()
    for arrow in something(_double_halves(g.base.mobject), (g.base.mobject,))
        spines[arrow] = _arrow_spine(arrow)
    end
    begin!(g.grow)
    g.spines = [get(spines, pair[1], nothing) for pair in g.grow.pairs]
    interpolate!(g, 0.0)
    return g
end

function interpolate!(g::_GrowArrowAlong, alpha::Real)
    interpolate!(g.grow, alpha)
    n = length(g.spines)
    for (i, spine) in enumerate(g.spines)
        spine === nothing && continue
        a = _sub_alpha(g.base, alpha, i, n)
        # at 1 the Transform has copied the arrow's own points
        a == 1 || set_points!(g.grow.pairs[i][1], _arrow_points_along(spine, max(a, 1e-3)))
    end
    return g
end

"""
    GrowArrow(arrow; along = false, kw...)

An arrow that grows from its tail, tip and all: [`GrowFromPoint`](@ref) at
`get_start`, as ManimGL's. A [`DoubleArrow`](@ref) (and a
[`CurvedDoubleArrow`](@ref)) grows from the middle of its spine towards both
tips.

A curved arrow scaled from a point swells as a whole. `along = true` draws it
along its own spine instead: every frame the shaft is the first stretch of the
finished shaft and the tip rides its end, at full size once the arrow is two
tips long.

```julia
play!(scene, GrowArrow(CurvedArrow(2 * LEFT, 2 * RIGHT); along = true))
```

The spine is read from the arrow's points when the animation begins, so an
arrow that was moved, turned, scaled or mirrored after it was built is drawn
right, and the play ends on the arrow itself, to the bit. An arrow whose shaft
is no longer an arc or a line (stretched in one direction, tilted out of the
screen) is scaled, as without `along`. `path_arc` bends the paths of a
scaling, so it does not go with `along`.

[`DrawCurvedArrow`](@ref) is the same gesture for an arrow that does not exist
yet: it takes the arrow's arguments and builds it.
"""
function GrowArrow(m::Mobject; along::Bool = false, kw...)
    halves = _double_halves(m)
    point = halves !== nothing ? get_start(halves[1]) :
            m isa VMobject && has_points(m) ? get_start(m) : throw(ArgumentError(
        "GrowArrow grows one arrow from its start, and this " *
        "$(m isa VMobject ? tag(m) : nameof(typeof(m))) has no points of its own. For a " *
        "group: LaggedStart((GrowArrow(a) for a in group)...) or GrowFromPoint(group, point)"))
    along || return GrowFromPoint(m, point; kw...)
    iszero(get(kw, :path_arc, 0)) || throw(ArgumentError(
        "GrowArrow(along = true) draws the arrow on its own spine: path_arc does not apply"))
    grow = GrowFromPoint(m, point; kw...)
    return _GrowArrowAlong(grow.base, grow, Union{Nothing,_ArrowSpine}[])
end

"""
    DrawCurvedArrow(start, stop; path_arc=TAU/4, tip_start_scale=0.5,
                    tip_reveal_portion=0.3, run_time, rate_func, lag_ratio,
                    remover, time_span, arrow keywords...)

A curved arrow that is DRAWN instead of scaled: the shaft traces its own final
path, and the head rides the leading end at full size, tangent to the curve.

```julia
play!(scene, DrawCurvedArrow(3 * LEFT, 3 * RIGHT; path_arc = TAU / 4,
                             fill_color = YELLOW, run_time = 1.5))
```

**It is the counterpart of [`GrowArrow`](@ref), not a variant of it.**
`GrowArrow` is manim's and manim's is `GrowFromPoint`: the arrow is a shrunk
copy of itself that inflates, head and all. On a straight arrow that reads
fine; on a curved one it reads as a bent shape swelling rather than as an
arrow going somewhere. Both are here and they are different animations. For an
arrow you already have, `GrowArrow(arrow; along = true)` draws it.

Neither reference engine has this. They have `CurvedArrow` as a mobject and no
animation for it.

**The head does not pop into existence.** It enters at `tip_start_scale` of
its final size and reaches full size once the shaft has covered
`tip_reveal_portion` of the path. Pass `tip_reveal_portion = 0` for a head
that is full size from the first frame.

**It takes the arrow's ARGUMENTS, not an arrow**, and that is forced rather
than chosen. In Manim CE the tip is a separate submobject, so the original of
this animation could `pointwise_become_partial` the shaft and move the tip by
hand. Janim's [`Arrow`](@ref) is ONE closed contour — shaft, head and belly in
a single path, which is what makes a `Transform` between two arrows pair head
with head — so there is no tip to move, and the honest way to draw a partial
arrow is to build it. Building it needs the arc's true endpoints and angle,
and a built `Arrow` does not remember them: Janim keeps no per-mobject state,
and `get_start` of a curved arrow is a corner of its outline, not the arc's
tail. So the animation constructs the arrow and hands it to the scene through
[`play!`](@ref), which registers an animation's mobject exactly as `self.play`
does.

Every keyword the animation does not use goes to `Arrow` — `thickness`,
`buff`, `fill_color` — so the drawn arrow and the final one are the same
object by construction and cannot drift.

**Colour it with `fill_color`, not `color`.** An arrow is drawn by its FILL
(its `stroke_width` is 0), and the constructor fixes `fill_color` itself, so
`color = YELLOW` sets a stroke nobody draws and leaves the arrow grey. ManimGL
does the same — measured, `Arrow(color=YELLOW)` there has fill `#BBBBBB` and
stroke `#FFFF00` — so this is manim's trap ported faithfully, not one of ours.

Adapted from a `DrawCurvedArrow` helper written for Manim CE scenes. One
thing did not come across: there the head also fades in, because it is its own
mobject with its own opacity. Here it is a stretch of rows in the arrow's
single contour, and singling those rows out means reproducing the
constructor's point layout — brittle, for a touch the size ramp already
covers.
"""
function DrawCurvedArrow(start, stop; path_arc::Real = TAU / 4,
                         tip_start_scale::Real = 0.5,
                         tip_reveal_portion::Real = 0.3,
                         run_time::Real = 1.0, rate_func::Function = smooth,
                         lag_ratio::Real = 0.0, remover::Bool = false,
                         time_span = nothing,
                         buff::Real = MED_SMALL_BUFF, thickness::Real = 3.0,
                         tip_width_ratio::Real = 5, tip_angle::Real = PI / 3,
                         max_tip_length_to_length_ratio::Real = 0.5,
                         max_width_to_length_ratio::Real = 0.1, kw...)
    theta = Float64(path_arc)
    shape = (; buff, thickness, tip_width_ratio, tip_angle,
             max_tip_length_to_length_ratio, max_width_to_length_ratio)
    arrow = Arrow(start, stop; path_arc = theta, shape..., kw...)

    # The centre line, WITHOUT the buff the arrow trims: the drawing walks the
    # whole arc and the buff is the arrow's own business at each step.
    spine = Line(start, stop; path_arc = theta)

    # NOTE: the head does NOT need propping up to keep its size. Janim sizes
    # it from `thickness`, not from the arrow's length, and the two proportion
    # caps only bind below about 0.39 units — so a half-drawn arrow already
    # carries a full-sized head.

    # A zero-length shaft has no tangent to aim the head along, so the first
    # frame keeps this much of the path (the helper's `min_portion`).
    min_portion = 1e-3

    draw = function (m, alpha)
        a = clamp(Float64(alpha), 0.0, 1.0)
        if a >= 1
            # The end state is the arrow the caller ASKED for, built from its
            # own arguments — not from `point_from_proportion(spine, 1)`, which
            # is the arc's last point and lands a few Float32 bits off `stop`.
            become!(m, Arrow(start, stop; path_arc = theta, shape..., kw...))
            return m
        end
        portion = max(a, min_portion)
        reveal = tip_reveal_portion > 0 ? min(portion / tip_reveal_portion, 1.0) : 1.0
        scale = tip_start_scale + (1 - tip_start_scale) * reveal

        tip = point_from_proportion(spine, portion)
        len = Float64(norm(Point3f(tip) - Point3f(get_start(spine)))) - buff
        if len <= 1e-3
            # Shorter than its own buff: there is no arrow to draw yet, and
            # that is what `buff` MEANS. Collapsed on the tail is what nothing
            # looks like — and it is what GrowArrow shows at α = 0 too.
            become!(m, Arrow(start, stop; path_arc = theta, shape..., kw...))
            scale!(m, 0)
            move_to!(m, Point3f(get_start(spine)))
            return m
        end
        # The reveal rides on `tip_width_ratio`, which is the knob that sizes
        # the HEAD alone: `tip_width = tip_width_ratio × width`, and the head's
        # length follows from its width and `tip_angle`. Everything else is the
        # caller's, so a short shaft behaves exactly as a short Arrow does and
        # no ratio can run away.
        become!(m, Arrow(start, tip; path_arc = portion * theta, buff, thickness,
                         tip_width_ratio = tip_width_ratio * scale, tip_angle,
                         max_tip_length_to_length_ratio, max_width_to_length_ratio,
                         kw...))
        return m
    end
    return UpdateFromAlphaFunc(arrow, draw; run_time, rate_func, lag_ratio, remover, time_span)
end

"""
    SpinInFromNothing(m; angle=PI, kw...)

Grow from the centre WHILE spinning: `GrowFromCenter` with a curved path.
There is no other way round it — a start scaled to zero is a single point, and
rotating a point does nothing; the spin has to live in the trajectory, which
is exactly what `path_arc` is (CE builds this class the same way).
"""
SpinInFromNothing(m::Mobject; angle::Real = PI, kw...) =
    GrowFromCenter(m; path_arc = angle, kw...)

"""
    ShrinkToCenter(m; kw...)

The mirror of `GrowFromCenter`: `m` collapses onto its own centre. Manim does
NOT remove it afterwards (it stays as a zero-sized mobject) — pass
`remover=true` if you want it gone.
"""
function ShrinkToCenter(m::Mobject; kw...)
    make_target = function ()
        t = copy(m)
        scale!(t, 0)
        return t
    end
    return Transform(AnimBase(; mobject = m, kw...), nothing, nothing,
                     make_target, nothing, NTuple{3,Mobject}[], Bool[])
end

# ═══════════════════════════════════════════════════════════════════════
# The escape valve (update.py)
# ═══════════════════════════════════════════════════════════════════════

"""
    UpdateFromAlphaFunc(m, f; kw...)

The generic animation: `f(m, α)` is called each frame with the rate function
already applied. Whatever you can write as "the state of `m` at α", this
animates — no new type, no contract to implement.

Unlike every other animation here it takes NO snapshot, which is deliberate:
that is what lets it drive a mobject that cannot interpolate itself (a
`Surface`, a camera frame, something of your own). `f` is the whole authority.
"""
mutable struct UpdateFromAlphaFunc <: Animation
    base::AnimBase
    func::Any
end

UpdateFromAlphaFunc(m::Mobject, f; kw...) =
    UpdateFromAlphaFunc(AnimBase(; mobject = m, kw...), f)

begin!(u::UpdateFromAlphaFunc) = (interpolate!(u, 0.0); u)

function interpolate!(u::UpdateFromAlphaFunc, alpha::Real)
    u.func(u.base.mobject, _sub_alpha(u.base, alpha, 1, 1))
    return u
end

"""
    UpdateFromFunc(m, f; kw...)

`f(m)` each frame, with no α at all — for a mobject whose state depends on
ANOTHER mobject being animated at the same time (a label that follows a dot).
The sibling of an updater, but bounded by the animation's run time.
"""
mutable struct UpdateFromFunc <: Animation
    base::AnimBase
    func::Any
end

UpdateFromFunc(m::Mobject, f; kw...) = UpdateFromFunc(AnimBase(; mobject = m, kw...), f)

begin!(u::UpdateFromFunc) = (interpolate!(u, 0.0); u)
interpolate!(u::UpdateFromFunc, ::Real) = (u.func(u.base.mobject); u)

# ── the wrappers (an Axes, a DecimalNumber…) write like a VMobject ──
# Their lines and glyphs ARE VMobjects, one level down: the creation
# animations typed on VMobject take the group they wrap.
Write(w::_Wrapper; kw...) = Write(_inner(w); kw...)
Unwrite(w::_Wrapper; kw...) = Unwrite(_inner(w); kw...)
DrawBorderThenFill(w::_Wrapper; kw...) = DrawBorderThenFill(_inner(w); kw...)

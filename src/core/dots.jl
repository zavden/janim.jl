# core/dots.jl — DotCloud: a point-cloud render primitive.
#
# A point cloud drawn as camera-facing discs by the `true_dot` shader
# (backend/wgpu/shaders/true_dot.wgsl, ported from ManimGL): per-point
# position, radius and rgba; glow as a per-fragment falloff — no extra
# passes, unlike the Bloom layer effect; an optional fake-sphere shading mode
# (`make_3d!`).
#
# Design decisions:
#   · `points::Vector{Point3f}` — `reinterpret` gives the GPU a 3×n Float32
#     view with zero copies, and updaters mutate IN PLACE (`get_points(dc)`
#     hands out the live vector on purpose: the upload is per-frame anyway).
#   · Naive upload each frame (~32 MB/frame at 1M points, measured 1–3 ms).
#     If a scene outgrows that, a persistent GPU buffer is the next step —
#     not before it hurts.
#   · The bounding box is LAZY: computed on demand from the points (plus the
#     max radius, like ManimGL). On a million points that is an O(n) sweep —
#     fine for layout calls, deliberately not maintained incrementally.
#   · `Transform` only between clouds of the SAME size: pointwise lerp.
#     Aligning clouds of different sizes is a design question (spawn where?
#     kill which?) that is refused rather than answered silently.

const DEFAULT_TRUE_DOT_RADIUS = 0.05      # dot_cloud.py's DEFAULT_DOT_RADIUS
const DEFAULT_GLOW_DOT_RADIUS = 0.2

"""
    DotCloud(points; color=GREY_C, opacity=1.0, radius=0.05,
             glow_factor=0.0, anti_alias_width=2.0)

A cloud of `length(points)` discs, one draw call however many there are.
`radius` is in scene units. `glow_factor > 0` turns each disc into a soft
falloff (`GlowDots` is the preset). Updaters mutate `get_points(dc)` in
place — that IS the intended idiom for particle systems.

Points are `(x, y, z)`, read as every point entry reads them (a vector of
`Point3f` or of 3-tuples, one bare point, a flat list of coordinates, a
matrix by rows); 2-D points are refused. An empty cloud keeps the colour,
opacity and radius it was given for the points it gets later.

A dot is a filled disc, so its fill IS its colour: [`set_fill!`](@ref) and
the gradients paint the dots, [`get_color`](@ref) reads the first one, and
[`match_style!`](@ref) works both ways. A cloud has no outline: a
`set_stroke!` that asks for a visible one is an error, one that asks for
none (what the fades send) is accepted. [`ShowCreation`](@ref) and
`Uncreate` reveal it point by point, in array order.
"""
mutable struct DotCloud <: Mobject
    points::Vector{Point3f}
    radii::Vector{Float32}          # per point, like GL's data["radius"]
    rgba::Vector{Vec4f}             # per point, like GL's data["rgba"]
    # the style of points the cloud does not have yet (an empty cloud filled
    # later): set by the constructor, set_color!, set_radius!, match_style!
    default_fill_rgba::Vec4f
    default_radius::Float32
    glow_factor::Float64
    anti_alias_width::Float64
    shading::NTuple{3,Float32}
    depth_test::Bool
    fixed_in_frame::Bool
    submobjects::Vector{Mobject}
    parents::Vector{Mobject}
    updaters::Vector{Updater}
    updating_suspended::Bool
    z_index::Float64                # draw order — an attribute of every mobject (GL)
end

function DotCloud(
    points;
    color = GREY_C,
    opacity::Real = 1.0,
    radius::Real = DEFAULT_TRUE_DOT_RADIUS,
    glow_factor::Real = 0.0,
    anti_alias_width::Real = 2.0,
)
    pts = Point3f[_point3(p) for p in _point_rows(points)]
    n = length(pts)
    style = _rgba(color, opacity)
    DotCloud(
        pts,
        fill(Float32(radius), n),
        fill(style, n),
        style,
        Float32(radius),
        Float64(glow_factor),
        Float64(anti_alias_width),
        (0f0, 0f0, 0f0),
        false,
        false,
        Mobject[],
        Mobject[],
        Updater[],
        false,
        0.0,
    )
end
DotCloud(; kw...) = DotCloud(Point3f[]; kw...)

"TrueDot(center) — one honest disc (ManimGL's name for the shader too)."
TrueDot(center = ORIGIN; kw...) = DotCloud([Point3f(center)]; kw...)

"GlowDots(points) — the glow preset: bigger radius, `pow(1-r, 2)` falloff."
GlowDots(points::AbstractVector = Point3f[]; color = YELLOW,
         radius::Real = DEFAULT_GLOW_DOT_RADIUS, glow_factor::Real = 2.0,
         kw...) = DotCloud(points; color, radius, glow_factor, kw...)

"GlowDot(center) — one glowing point."
GlowDot(center = ORIGIN; kw...) = GlowDots([Point3f(center)]; kw...)

tag(::DotCloud) = :DotCloud
Base.show(io::IO, m::DotCloud) =
    print(io, "DotCloud(", length(m.points), " points, r≈",
          round(get_radius(m); digits = 3),
          m.glow_factor > 0 ? ", glow=$(m.glow_factor)" : "", ")")

# ── points (the PMobject face) ──────────────────────────────────────────

has_points(m::DotCloud) = !isempty(m.points)
get_num_points(m::DotCloud) = length(m.points)
"The LIVE vector — mutate it from an updater; the next frame uploads it."
get_points(m::DotCloud) = m.points

"""
    set_points!(dc, points)

Replaces the cloud. If the count changes, radii and colours keep their
first `n` entries and REPEAT the last one to fill (an empty cloud: the
colour and radius it was given) — the simple rule, stated, instead of GL's
silent interpolation. Points are read as every point entry reads them, and
a refused call changes nothing.
"""
function set_points!(m::DotCloud, points)
    pts = Point3f[_point3(p) for p in _point_rows(points)]
    n = length(pts)
    _refit!(v, fallback) = begin
        isempty(v) ? fill(fallback, n) :
        n <= length(v) ? v[1:n] : vcat(v, fill(v[end], n - length(v)))
    end
    m.radii = _refit!(m.radii, m.default_radius)
    m.rgba = _refit!(m.rgba, m.default_fill_rgba)
    m.points = pts
    return m
end

# ── style ───────────────────────────────────────────────────────────────

"""
    set_radius!(cloud, r)

Give every dot in the cloud the same radius, in scene units. For one radius per
dot, [`set_radii!`](@ref).
"""
set_radius!(m::DotCloud, r::Real) = (fill!(m.radii, Float32(r)); m.default_radius = Float32(r); m)

"""
    set_radii!(cloud, rs)

Give the dots individual radii — one per point, and the lengths must match or
it throws.

This is how a particle system shows a scalar: mass, speed, charge. The radii
live in their own array, so writing them from an updater does not touch the
positions.
"""
function set_radii!(m::DotCloud, rs::AbstractVector)
    length(rs) == length(m.points) || throw(ArgumentError(
        "set_radii!: $(length(rs)) radii for $(length(m.points)) points"))
    m.radii .= Float32.(rs)
    return m
end
"""
    get_radii(cloud) → Vector{Float32}

The per-dot radii, live — writing into this vector changes the cloud, with no
copy in between. That is deliberate: a million-particle updater cannot afford
one.
"""
get_radii(m::DotCloud) = m.radii

"""
    get_radius(cloud) → Float64

The LARGEST radius in the cloud (`0.0` when it is empty) — the single number
that answers "how big are these dots", which is what a uniform cloud has
anyway.
"""
get_radius(m::DotCloud) = isempty(m.radii) ? 0.0 : Float64(maximum(m.radii))

"""
    scale_radii!(cloud, f)

Multiply every radius by `f`, leaving the positions alone.

Note that [`scale!`](@ref) on a cloud moves the POINTS — it spreads the
particles apart without making them bigger. These are two different operations
and the pair of names is the only warning you get.
"""
scale_radii!(m::DotCloud, f::Real) = (m.radii .*= Float32(f); m)

"""
    set_glow_factor!(cloud, g)

How sharply a glowing dot falls off towards its edge. `0` is a flat disc; the
bigger the number, the more the brightness concentrates in the centre and the
softer the halo — which is what makes [`GlowDots`](@ref) read as light rather
than as paint.
"""
set_glow_factor!(m::DotCloud, g::Real) = (m.glow_factor = Float64(g); m)

"""
    get_glow_factor(cloud) → Float64

The cloud's current glow falloff. See [`set_glow_factor!`](@ref).
"""
get_glow_factor(m::DotCloud) = m.glow_factor

function set_color!(m::DotCloud; color = nothing, opacity = nothing)
    for i in eachindex(m.rgba)
        row = m.rgba[i]
        rgb = color === nothing ? row : _rgba(color, 1)
        a = opacity === nothing ? row[4] : Float32(opacity)
        m.rgba[i] = Vec4f(rgb[1], rgb[2], rgb[3], a)
    end
    # and the style of points to come
    d = m.default_fill_rgba
    rgb = color === nothing ? d : _rgba(color, 1)
    m.default_fill_rgba = Vec4f(rgb[1], rgb[2], rgb[3], opacity === nothing ? d[4] : Float32(opacity))
    return m
end
set_opacity!(m::DotCloud, op::Real) = set_color!(m; opacity = op)
get_opacity(m::DotCloud) = isempty(m.rgba) ? Float64(m.default_fill_rgba[4]) : Float64(m.rgba[1][4])

"""
    set_fill!(cloud; color, opacity)

A dot is a filled disc: its fill IS its colour, so on a cloud this is
[`set_color!`](@ref). What you do not name is kept (an opacity alone keeps
each dot's colour).
"""
set_fill!(m::DotCloud; color = nothing, opacity = nothing, recurse::Bool = true) =
    set_color!(m; color, opacity)

"""
    set_stroke!(cloud; color, width, opacity)

A cloud has no outline. A call that draws none — an opacity alone, a width of
0 — is accepted and changes nothing, because the fades send
`set_stroke!(m; opacity = 0)` to whatever they fade (`FadeInFromPoint`,
`FadeOutToPoint`, `FadeTransform` fade a cloud instead of failing). A call
that asks for a visible outline — a width above 0, or a colour without
`width = 0` — is an error that says how to colour and size the dots. A
`Group` hands a visible stroke to its other members and skips its clouds.
`behind` is accepted and changes nothing (there is no outline to put behind
the dots), so `set_stroke!(group; opacity = 0, behind = true)` reaches a
group that holds a cloud, as it does in Janim.py.
"""
function set_stroke!(
    m::DotCloud;
    color = nothing,
    width = nothing,
    opacity = nothing,
    behind = nothing,
    recurse::Bool = true,
)
    _asks_visible_stroke(color, width) && throw(ArgumentError(
        "a DotCloud has no stroke: its dots are filled discs; colour them " *
        "with set_color! or set_fill! and size them with set_radius!"))
    return m
end
"Does a set_stroke! call ask for an outline someone would see? (a width > 0, or a colour without a width)"
_asks_visible_stroke(color, width) =
    (width !== nothing && any(>(0), width)) || (color !== nothing && width === nothing)

"""
    get_color(cloud) → Vec4f

The first dot's colour, opacity included, as ManimGL's (an empty cloud: the
colour it was given). The colours of the others are `cloud.rgba`.
"""
get_color(m::DotCloud) = isempty(m.rgba) ? m.default_fill_rgba : m.rgba[1]
# a dot is a filled disc without an outline: its fill is its colour, and the
# outline reads as none, in that colour (Janim.py's readers)
get_fill_color(m::DotCloud) = get_color(m)
get_fill_opacity(m::DotCloud) = Float64(get_color(m)[4])
get_stroke_color(m::DotCloud) = (c = get_color(m); Vec4f(c[1], c[2], c[3], 0))
get_stroke_opacity(::DotCloud) = 0.0
get_stroke_width(::DotCloud) = 0.0

"""
    set_color_by_gradient!(cloud, colors...; direction = nothing)

One colour per dot. Without `direction`, along the array order, mixed as
[`color_gradient`](@ref) mixes (ManimGL's PMobject, the squares). With
`direction` (e.g. `RIGHT`) each dot takes the colour where it lies across the
cloud along that direction, mixed LINEARLY by channel (`by = :channels`, the
ramp of ManimGL master and ManimCE): BLACK to WHITE is grey 0.5 half way.
Every dot keeps its own opacity. `set_fill_by_gradient!` is the same.
"""
function set_color_by_gradient!(m::DotCloud, colors...; direction = nothing)
    isempty(m.rgba) && return m
    n = length(m.rgba)
    rows = if direction === nothing
        color_gradient(_expand_colors(colors), n)
    else
        d = SVector{3,Float64}(Point3f(direction))
        (all(isfinite, d) && any(!iszero, d)) || throw(ArgumentError(
            "a gradient direction needs three finite components, not all zero"))
        d = d / sqrt(d[1] * d[1] + d[2] * d[2] + d[3] * d[3])
        along = [(Float64(p[1]) * d[1] + Float64(p[2]) * d[2]) + Float64(p[3]) * d[3] for p in m.points]
        low, high = extrema(along)
        cols = _expand_colors(colors)
        [interpolate_gradient(cols, high > low ? (t - low) / (high - low) : 0.0; by = :channels)
         for t in along]
    end
    for i in 1:n
        m.rgba[i] = Vec4f(rows[i][1], rows[i][2], rows[i][3], m.rgba[i][4])
    end
    return m
end
set_fill_by_gradient!(m::DotCloud, colors...; direction = nothing) =
    set_color_by_gradient!(m, colors...; direction)
set_stroke_by_gradient!(m::DotCloud, colors...; kw...) = throw(ArgumentError(
    "a DotCloud has no stroke: colour its dots with set_color_by_gradient!"))

"""
    match_style!(cloud, other) · match_style!(shape, cloud)

Onto a cloud: the colour and opacity `other` shows ([`get_color`](@ref): its
fill's, or its outline's if it has no visible fill), and no outline, which a
cloud has not; the radii stay. ManimGL's `Mobject.match_style`, which a GL
cloud uses, is `set_color(other.get_color())` and
`set_opacity(other.get_opacity())`: measured on GL 1.7 onto a white cloud,
`Square()` filled RED at 0.5 gives RED at 0.5, a GREEN outline at 0.25 gives
GREEN at 0.25. From a cloud onto a shape: the fill takes the first dot's
colour and opacity, and the outline goes (width 0), since the cloud has none.
"""
function match_style!(m::DotCloud, other::Union{VMobject,DotCloud})
    c = get_color(other)
    return set_color!(m; color = c, opacity = c[4])
end
# a shape takes the first dot's colour, as from any mobject (`get_color`)
match_color!(m::VMobject, other::DotCloud) = set_color!(m; color = get_color(other))
function match_style!(m::VMobject, other::DotCloud)
    c = get_color(other)
    set_fill!(m; color = c, opacity = c[4])
    set_stroke!(m; color = c, opacity = 0, width = 0)
    return m
end

"Per-point colours (e.g. a colormap over speeds). Lengths must match."
function set_colors!(m::DotCloud, colors::AbstractVector; opacity = nothing)
    length(colors) == length(m.points) || throw(ArgumentError(
        "set_colors!: $(length(colors)) colours for $(length(m.points)) points"))
    for i in eachindex(m.rgba)
        a = opacity === nothing ? m.rgba[i][4] : Float32(opacity)
        c = _rgba(colors[i], 1)
        m.rgba[i] = Vec4f(c[1], c[2], c[3], a)
    end
    return m
end

"make_3d!(dc) — ManimGL's fake spheres: shading + the z-buffer."
function make_3d!(m::DotCloud; reflectiveness = 0.5, gloss = 0.1, shadow = 0.2)
    m.shading = (Float32(reflectiveness), Float32(gloss), Float32(shadow))
    m.depth_test = true
    return m
end

set_shading!(m::DotCloud; reflectiveness = nothing, gloss = nothing, shadow = nothing) =
    (m.shading = (Float32(something(reflectiveness, m.shading[1])),
                  Float32(something(gloss, m.shading[2])),
                  Float32(something(shadow, m.shading[3]))); m)
apply_depth_test!(m::DotCloud; value::Bool = true) = (m.depth_test = value; m)
fix_in_frame!(m::DotCloud; value::Bool = true) = (m.fixed_in_frame = value; m)

# ── bounding box (lazy, radius-expanded like GL) and the layout verbs ────

function get_bounding_box(m::DotCloud)
    isempty(m.points) && return Point3f[ORIGIN, ORIGIN, ORIGIN]
    lo = reduce((a, b) -> min.(a, b), m.points)
    hi = reduce((a, b) -> max.(a, b), m.points)
    r = Float32(get_radius(m))
    lo, hi = lo .- r, hi .+ r
    return Point3f[lo, (lo + hi) / 2, hi]
end
get_bounding_box_point(m::DotCloud, direction) =
    _bbox_point(get_bounding_box(m), direction)
get_center(m::DotCloud) = get_bounding_box(m)[2]

"""
    get_center_of_mass(dc::DotCloud) → Point3f

The mean of the cloud's own points — the one type where the name means exactly
what it says, since a [`DotCloud`](@ref)'s points ARE its dots and none of them
is a Bézier handle pulling the average somewhere nobody drew. See
[`get_center_of_mass`](@ref) for the VMobject case, where that caveat is the
whole story.
"""
function get_center_of_mass(m::DotCloud)
    n = 0
    sx = sy = sz = 0.0
    for mob in get_family(m)
        pts = mob isa DotCloud || mob isa VMobject ? mob.points : Point3f[]
        @inbounds for p in pts
            sx += p[1]; sy += p[2]; sz += p[3]
            n += 1
        end
    end
    n == 0 && return Point3f(ORIGIN)
    return Point3f(sx / n, sy / n, sz / n)
end

get_left(m::DotCloud)   = get_bounding_box_point(m, LEFT)
get_right(m::DotCloud)  = get_bounding_box_point(m, RIGHT)
get_top(m::DotCloud)    = get_bounding_box_point(m, UP)
get_bottom(m::DotCloud) = get_bounding_box_point(m, DOWN)
length_over_dim(m::DotCloud, dim::Int) = _dim_length(get_bounding_box(m), dim)
get_width(m::DotCloud)  = length_over_dim(m, 1)
get_height(m::DotCloud) = length_over_dim(m, 2)
get_depth(m::DotCloud)  = length_over_dim(m, 3)

# ── transforms (the image.jl pattern) ────────────────────────────

shift!(m::DotCloud, delta) = (d = Point3f(delta); m.points .+= Ref(d); m)

"scale! also scales the radii (GL parity); `scale_radii=false` opts out."
function scale!(m::DotCloud, factor::Real; about_point = nothing,
                scale_radii::Bool = true)
    c = SVector{3,Float64}(something(about_point, get_center(m)))
    f = Float64(factor)
    for i in eachindex(m.points)
        m.points[i] = Point3f(c + f * (SVector{3,Float64}(m.points[i]) - c))
    end
    scale_radii && (m.radii .*= Float32(abs(f)))
    return m
end

function rotate!(m::DotCloud, angle::Real; axis = OUT, about_point = nothing)
    c = SVector{3,Float64}(something(about_point, get_center(m)))
    R = rotation_matrix(Float64(angle), axis)
    for i in eachindex(m.points)
        m.points[i] = Point3f(c + R * (SVector{3,Float64}(m.points[i]) - c))
    end
    return m
end

function move_to!(m::DotCloud, target; aligned_edge = ORIGIN, coor_mask = (1, 1, 1))
    dest = target isa Mobject ? get_bounding_box_point(target, aligned_edge) :
              Point3f(target)
    anchor = get_bounding_box_point(m, aligned_edge)
    shift!(m, (dest - anchor) .* Point3f(coor_mask))
end

# ── updaters and the interpolation contract ─────────────────────────────

function update!(m::DotCloud, dt::Real)
    m.updating_suspended && return m
    for u in m.updaters
        u.takes_dt ? u.func(m, dt) : u.func(m)
    end
    return m
end
add_updater!(m::DotCloud, f; call::Bool = true, parallel::Bool = false) =
    (push!(m.updaters, Updater(f; parallel)); call && update!(m, 0.0); m)
has_updaters(m::DotCloud) = !isempty(m.updaters)
get_updaters(m::DotCloud) = m.updaters
# suspend_updating!/resume_updating!: the generic Mobject methods

is_interpolable(::DotCloud) = true

"Same size or a plain error — the decision stated in the header."
function align_data!(a::DotCloud, b::DotCloud)
    length(a.points) == length(b.points) || throw(ArgumentError(
        "Transform between DotClouds needs equal sizes " *
        "($(length(a.points)) vs $(length(b.points))): pointwise lerp is " *
        "all that is supported"))
    return a
end

function interpolate!(d::DotCloud, a::DotCloud, b::DotCloud, α::Real)
    t = Float32(α)
    for i in eachindex(d.points)
        d.points[i] = interpolate(a.points[i], b.points[i], α)
        d.radii[i] = (1 - t) * a.radii[i] + t * b.radii[i]
        d.rgba[i] = (1 - t) * a.rgba[i] + t * b.rgba[i]
    end
    d.glow_factor = a.glow_factor + Float64(α) * (b.glow_factor - a.glow_factor)
    return d
end

# the style of points to come travels too: a cloud emptied after a
# become!/restore! refills with the style it became
become!(d::DotCloud, s::DotCloud) =
    (d.points = copy(s.points); d.radii = copy(s.radii); d.rgba = copy(s.rgba);
     d.default_fill_rgba = s.default_fill_rgba; d.default_radius = s.default_radius;
     d.glow_factor = s.glow_factor; d.shading = s.shading;
     d.depth_test = s.depth_test; d)

Base.copy(m::DotCloud) = DotCloud(
    copy(m.points),
    copy(m.radii),
    copy(m.rgba),
    m.default_fill_rgba,
    m.default_radius,
    m.glow_factor,
    m.anti_alias_width,
    m.shading,
    m.depth_test,
    m.fixed_in_frame,
    Mobject[],
    Mobject[],
    copy(m.updaters),
    m.updating_suspended,
    m.z_index,
)

"""
    pointwise_become_partial!(cloud, source, a, b)

Show only the dots of `source` from index `floor(a·n)` up to `floor(b·n)`,
as ManimGL's PMobject reveals a cloud (`ShowCreation`, `Uncreate`; measured on
GL: `(0, 0.5)` of ten points shows five). Unlike GL the COUNT does not
change: the other dots stay, at opacity 0, so an updater that writes the
arrays in place keeps working during the reveal and a later Transform still
pairs dot k with dot k. (In a depth-tested cloud a hidden dot still writes
depth, as the transparent rim of a glowing one does.)
"""
function pointwise_become_partial!(m::DotCloud, src::DotCloud, a::Real, b::Real)
    n = length(src.points)
    lower = floor(Int, clamp(Float64(a), 0.0, 1.0) * n)
    upper = floor(Int, clamp(Float64(b), 0.0, 1.0) * n)
    for (name, from) in ((:points, src.points), (:radii, src.radii), (:rgba, src.rgba))
        current = getfield(m, name)
        length(current) == length(from) ? copyto!(current, from) : setfield!(m, name, copy(from))
    end
    for i in eachindex(m.rgba)
        (lower < i <= upper) && continue
        r = m.rgba[i]
        m.rgba[i] = Vec4f(r[1], r[2], r[3], 0f0)
    end
    return m
end

# ═══════════════════════════════════════════════════════════════════════
# PGroup
# ═══════════════════════════════════════════════════════════════════════

"""
    PGroup(clouds...)

A [`Group`](@ref) of point clouds, and nothing else:

```julia
sky = PGroup(GlowDots(stars), TrueDot.(planets)...)
shift!(sky, 2 * UP)               # the whole sky moves
```

`Group` would take these members anyway, so what `PGroup` adds is the DOOR: a
`Square` handed to it is an error naming the offending member, instead of a
group that renders one thing through the vector pipeline and the rest through
the points one and looks almost right. ManimGL's does exactly this and raises
too (measured: `PGroup(Square())` throws).

Use it when a scene mixes both kinds and you want the mistake to surface where
it is made rather than three transforms later.
"""
function PGroup(clouds::Mobject...)
    for (i, c) in enumerate(clouds)
        c isa DotCloud || throw(ArgumentError(
            "PGroup takes point clouds (DotCloud, TrueDot, GlowDots) and " *
            "member $i is a $(typeof(c)) — use Group for a mixed bag, or " *
            "VGroup when everything is vector geometry"))
    end
    return Group(clouds...)
end

# ── what a VGroup asks of a member that is not a VMobject ────────────
_leaf_bounding_box(m::DotCloud) = has_points(m) ? get_bounding_box(m) : nothing
_apply_leaf_points!(f, m::DotCloud, ap) = (_apply!(f, m.points, ap); nothing)

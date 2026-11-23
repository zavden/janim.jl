# core/polylabel.jl — the pole of inaccessibility of a polygon with holes,
# and LabeledPolygram, the polygram labelled there.
#
# Ported from ManimCE's `manim/utils/polylabel.py` (MIT; see
# THIRD_PARTY_NOTICES.md), an implementation of Vladimir Agafonkin's polylabel
# algorithm: cover the polygon with square cells, keep the cell whose centre
# is farthest inside, and split every cell that could still hide a farther
# point, until none can by more than `precision`.
#
# The queue is Python's `heapq`, ported operation for operation: it pops the
# cell with the SMALLEST distance first, and which of two equal cells comes
# out first is decided by the heap's own shape — so the order of work is CE's
# and the cells come out the same. The area and the centroid seed are summed
# left to right, where NumPy uses `np.dot` and pairwise sums, so a pole that IS
# the centroid (a regular polygon, an ellipse) can differ from Janim.py's in
# the last Float64 bits (3.5e-14 at most over 400 shapes, 2026-11-22); after
# the Float32 of the points, the same. Three changes,
# as in Janim.py: the point-in-polygon test answers the same comparisons over
# every edge, a polygon of zero area starts from its box centre instead of
# failing, and an edge of zero length does not turn the distances into NaN.

"The rings of a polygon (the first is the outline, the rest are holes), as edges."
struct _PolylabelPolygon
    points::Vector{NTuple{2,Float64}}       # every ring's points, rings closed
    start::Vector{NTuple{2,Float64}}        # edge k runs start[k] → stop[k]
    stop::Vector{NTuple{2,Float64}}
    diff::Vector{NTuple{2,Float64}}
    norm::Vector{NTuple{2,Float64}}         # diff / |diff|², 0 on an empty edge
    area::Float64
    centroid::NTuple{2,Float64}
end

function _PolylabelPolygon(rings)
    points = NTuple{2,Float64}[]
    start = NTuple{2,Float64}[]
    stop = NTuple{2,Float64}[]
    for ring in rings
        r = [(Float64(p[1]), Float64(p[2])) for p in ring]
        append!(points, r)
        for k in 1:length(r)-1
            push!(start, r[k])
            push!(stop, r[k+1])
        end
    end
    diff = [(b[1] - a[1], b[2] - a[2]) for (a, b) in zip(start, stop)]
    unit = map(diff) do (dx, dy)
        l = dx * dx + dy * dy
        l > 0 ? (dx / l, dy / l) : (0.0, 0.0)
    end
    area = 0.5 * (_polylabel_sum(a[1] * b[2] for (a, b) in zip(start, stop)) -
                  _polylabel_sum(b[1] * a[2] for (a, b) in zip(start, stop)))
    if area != 0
        factor = [a[1] * b[2] - b[1] * a[2] for (a, b) in zip(start, stop)]
        cx = _polylabel_sum((a[1] + b[1]) * f for (a, b, f) in zip(start, stop, factor)) / (6.0 * area)
        cy = _polylabel_sum((a[2] + b[2]) * f for (a, b, f) in zip(start, stop, factor)) / (6.0 * area)
        centroid = (cx, cy)
    else
        lo, hi = _polylabel_box(points)
        centroid = ((lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2)
    end
    return _PolylabelPolygon(points, start, stop, diff, unit, area, centroid)
end

"A left-to-right sum: the area and centroid only seed the search."
_polylabel_sum(xs) = foldl(+, xs; init = 0.0)

function _polylabel_box(points)
    lo = (minimum(p[1] for p in points), minimum(p[2] for p in points))
    hi = (maximum(p[1] for p in points), maximum(p[2] for p in points))
    return lo, hi
end

"""
The distance from `point` to the nearest edge: positive inside, negative
outside (CE's `compute_distance`).
"""
function _polylabel_distance(poly::_PolylabelPolygon, point)
    x, y = Float64(point[1]), Float64(point[2])
    d = Inf
    for k in eachindex(poly.start)
        (sx, sy), (dx, dy), (nx, ny) = poly.start[k], poly.diff[k], poly.norm[k]
        t = clamp(nx * (x - sx) + ny * (y - sy), 0.0, 1.0)
        ex = sx + dx * t - x
        ey = sy + dy * t - y
        d = min(d, sqrt(ex * ex + ey * ey))
    end
    return _polylabel_inside(poly, x, y) ? d : -d
end

"Ray casting; a point on an edge counts as inside."
function _polylabel_inside(poly::_PolylabelPolygon, x::Float64, y::Float64)
    crossings = 0
    for k in eachindex(poly.start)
        (x0, y0), (x1, y1) = poly.start[k], poly.stop[k]
        within = min(x0, x1) <= x <= max(x0, x1) && min(y0, y1) <= y <= max(y0, y1)
        # NumPy's isclose(cross, 0): |cross| ≤ 1e-8
        within && abs((x1 - x0) * (y - y0) - (y1 - y0) * (x - x0)) <= 1e-8 && return true
    end
    for k in eachindex(poly.start)
        (x0, y0), (x1, y1) = poly.start[k], poly.stop[k]
        ((y0 > y) != (y1 > y)) || continue
        x < (x1 - x0) / (y1 - y0) * (y - y0) + x0 && (crossings += 1)
    end
    return isodd(crossings)
end

"""
A square of half-size `h` centred on `c`; `d` is its centre's distance to the
outline, `p` the most any point inside it can reach (CE's `Cell`).
"""
struct _PolylabelCell
    c::NTuple{2,Float64}
    h::Float64
    d::Float64
    p::Float64
end

function _PolylabelCell(c, h::Real, poly::_PolylabelPolygon)
    center = (Float64(c[1]), Float64(c[2]))
    d = _polylabel_distance(poly, center)
    return _PolylabelCell(center, Float64(h), d, d + Float64(h) * sqrt(2.0))
end

# Python's heapq, operation for operation (the order of equal cells is the heap's)
function _polylabel_push!(heap::Vector{_PolylabelCell}, item::_PolylabelCell)
    push!(heap, item)
    _polylabel_siftdown!(heap, 1, length(heap))
    return heap
end

function _polylabel_pop!(heap::Vector{_PolylabelCell})
    last = pop!(heap)
    isempty(heap) && return last
    top = heap[1]
    heap[1] = last
    _polylabel_siftup!(heap, 1)
    return top
end

function _polylabel_siftdown!(heap, startpos::Int, pos::Int)
    item = heap[pos]
    while pos > startpos
        parentpos = ((pos - 2) >> 1) + 1
        parent = heap[parentpos]
        item.d < parent.d || break
        heap[pos] = parent
        pos = parentpos
    end
    heap[pos] = item
    return heap
end

function _polylabel_siftup!(heap, pos::Int)
    endpos = length(heap)
    startpos = pos
    item = heap[pos]
    childpos = 2pos
    while childpos <= endpos
        rightpos = childpos + 1
        if rightpos <= endpos && !(heap[childpos].d < heap[rightpos].d)
            childpos = rightpos
        end
        heap[pos] = heap[childpos]
        pos = childpos
        childpos = 2pos
    end
    heap[pos] = item
    return _polylabel_siftdown!(heap, startpos, pos)
end

"""
    _polylabel(rings; precision = 0.01) → _PolylabelCell

The cell whose centre is the pole of inaccessibility of `rings`, to
`precision`: CE's `polylabel`. `rings` are closed sequences of points (x, y
or x, y, z; z is ignored), the first the outline and the rest holes.
"""
function _polylabel(rings; precision::Real = 0.01)
    poly = _PolylabelPolygon(rings)
    lo, hi = _polylabel_box(poly.points)
    dims = (hi[1] - lo[1], hi[2] - lo[2])
    s = min(dims...)
    h = s / 2.0
    queue = _PolylabelCell[]
    if s > 0
        xs = _np_arange(lo[1], hi[1], s)         # NumPy's, to the bit (core/axes.jl)
        ys = _np_arange(lo[2], hi[2], s)
        for y in ys, x in xs                    # meshgrid, raveled row by row
            _polylabel_push!(queue, _PolylabelCell((x + h, y + h), h, poly))
        end
    end
    best = _PolylabelCell(poly.centroid, 0.0, poly)
    bbox = _PolylabelCell((lo[1] + dims[1] / 2, lo[2] + dims[2] / 2), 0.0, poly)
    bbox.d > best.d && (best = bbox)
    while !isempty(queue)
        cell = _polylabel_pop!(queue)
        cell.d > best.d && (best = cell)
        if cell.p - best.d > precision
            half = cell.h / 2.0
            for (sx, sy) in ((-1, -1), (1, -1), (-1, 1), (1, 1))
                _polylabel_push!(queue, _PolylabelCell((cell.c[1] + sx * half, cell.c[2] + sy * half),
                                                  half, poly))
            end
        end
    end
    return best
end

# ═══════════════════════════════════════════════════════════════════════
# LabeledPolygram
# ═══════════════════════════════════════════════════════════════════════

const _POLYGRAM_BOX_CONFIG = (color = :background, fill_color = :background,
                     fill_opacity = :background_opacity, buff = :buff)
const _POLYGRAM_FRAME_CONFIG = (color = :box_color, stroke_color = :box_color,
                       stroke_width = :stroke_width, buff = :buff)

"The options of a config (a NamedTuple, a Dict or pairs) under symbol keys, in order."
_polygram_config_pairs(config) = config === nothing ? Pair{Symbol,Any}[] :
    Pair{Symbol,Any}[Symbol(k) => v for (k, v) in pairs(config)]

"""
    LabeledPolygram(rings...; label, precision = 0.01, label_config, box_config,
                    frame_config, kw...)

A [`Polygram`](@ref) with a [`Label`](@ref) at its POLE OF INACCESSIBILITY —
Manim CE's:

```julia
land = LabeledPolygram(outline, lake, pond; label = "Pole",
                       fill_color = GREEN_D, fill_opacity = 0.8)
reach = move_to!(Circle(; radius = get_radius(land)), get_pole(land))
```

The pole is the point inside the polygram farthest from every edge, holes
included, found by polylabel to `precision` on the vertices as given — CE's
search, ported with CE's order of work, so it lands on CE's point (to the
Float32 of the points; a few Float64 bits apart where the pole is the
centroid). [`get_pole`](@ref) reads it back (it is where the label sits, so
it follows every transform) and [`get_radius`](@ref) its distance to the
nearest edge, measured on the outline as it now stands.

The first ring is the outline and the rest are holes; a ring may repeat its
first vertex at the end or not. The label is Janim's `Label` (`polygram[1]`,
the only child): a string becomes a [`TextMobject`](@ref) — CE's becomes a
`MathTex` — and a mobject is used as it is. `label_config` goes to `Label`
(`buff`, `size`, `color`, `box_color`, `background`, `background_opacity`,
`stroke_width`); CE's `box_config` (`color`/`fill_color`, `fill_opacity`,
`buff`) and `frame_config` (`color`/`stroke_color`, `stroke_width`, `buff`)
are translated to it, and anything else in them is an error. The other
keywords are the outline's style.
"""
const LabeledPolygram = VMobject{:LabeledPolygram}

function (::Type{LabeledPolygram})(groups::AbstractVector...; label, precision::Real = 0.01,
                                   label_config = nothing, box_config = nothing,
                                   frame_config = nothing, kw...)
    isempty(groups) && throw(ArgumentError("a LabeledPolygram needs at least one ring"))
    rings = map(groups) do g
        r = [(Float64(p[1]), Float64(p[2]), length(p) > 2 ? Float64(p[3]) : 0.0) for p in g]
        length(r) > 3 && r[1] == r[end] ? r[1:end-1] : r
    end
    options = Dict{Symbol,Any}(_polygram_config_pairs(label_config))
    for (config, table, what) in ((box_config, _POLYGRAM_BOX_CONFIG, "box_config"),
                                  (frame_config, _POLYGRAM_FRAME_CONFIG, "frame_config"))
        for (key, value) in _polygram_config_pairs(config)
            haskey(table, key) || throw(ArgumentError(
                "LabeledPolygram's $what does not take `$key` — it takes " *
                join(("`$k`" for k in keys(table)), ", ")))
            value === nothing || (options[table[key]] = value)
        end
    end
    m = vmob(:LabeledPolygram; kw...)
    for (i, r) in enumerate(rings)
        length(r) >= 3 || throw(ArgumentError(
            "ring $i has $(length(r)) vertices and a closed outline needs 3"))
        vs = Point3f[Point3f(p...) for p in r]
        push!(vs, vs[1])                        # closed, like Polygram
        i == 1 ? set_points_as_corners!(m, vs) : add_subpath!(m, _corner_points(vs))
    end
    tag_label = Label(label; options...)
    cell = _polylabel([vcat(r, r[1:1]) for r in rings]; precision)
    move_to!(tag_label, Point3f(cell.c[1], cell.c[2], 0))
    add!(m, tag_label)
    return m
end

"""
    get_pole(polygram) → Point3f

Where a [`LabeledPolygram`](@ref)'s label sits: its pole of inaccessibility,
carried along by every transform since.
"""
get_pole(m::VMobject{:LabeledPolygram}) = get_center(m.submobjects[1])

"""
    get_radius(polygram) → Float64

The distance from a [`LabeledPolygram`](@ref)'s pole to the nearest edge of
its outline, holes included — the radius of the largest circle centred on
the pole that fits inside (CE's `polygram.radius`). Measured on the outline
as it stands, so it follows a scale.
"""
function get_radius(m::VMobject{:LabeledPolygram})
    rings = [view(path, 1:2:length(path)) for path in get_subpaths(m)]
    return abs(_polylabel_distance(_PolylabelPolygon(rings), get_pole(m)))
end

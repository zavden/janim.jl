# backend/expanded.jl — what a render VM is built from: the CPU preparation of
# a VMobject (the rows a run uploads), and the vocabulary of runs and records —
# the bit-for-bit mirrors, the row predicates, the batch key, the counters.
#
# `expanded_data` is a pure function of a mobject's rows and its gradient,
# `_bits_equal` is a memcmp, a batch key is five fields. Nothing here names a
# graphics API, which is why the file sits in `backend/` and not under
# `backend/wgpu/`: it is the half of the renderer that another backend would
# take as it is. The other half — the passes — lives in `backend/wgpu/`.

using GeometryBasics: Point3f, Vec2f, Vec4f
using StaticArrays: SVector, SMatrix
using LinearAlgebra: norm, normalize

# ═══════════════════════════════════════════════════════════════════════
# CPU preparation — what ManimGL's VMobject computes before uploading
# ═══════════════════════════════════════════════════════════════════════

function vector_area(m::VMobject)
    area = zeros(3)
    for sp in get_subpaths(m)
        anchors = @view sp[1:2:end]
        n = length(anchors)
        for i in 1:n
            p0 = anchors[i]; p1 = anchors[mod1(i + 1, n)]
            area[1] += 0.5 * (p0[2] + p1[2]) * (p1[3] - p0[3])
            area[2] += 0.5 * (p0[3] + p1[3]) * (p1[1] - p0[1])
            area[3] += 0.5 * (p0[1] + p1[1]) * (p1[2] - p0[2])
        end
    end
    return area
end

"""
The mobject's unit normal (get_unit_normal): the area vector, normalised.
When the anchors enclose no area (one curve, collinear anchors) it is the
cross product of the first two segments that have length, and OUT when
there are fewer than two — so the collapsed head of a dash or of a
`ShowPassingFlash` window reads what the piece cut off by itself reads.
"""
function unit_normal_of(m::VMobject)
    get_num_points(m) < 3 && return Point3f(0, 0, 1)
    av = vector_area(m)
    a = norm(av)
    a > 0 && return Point3f(av / a)
    p = m.points
    first, second = p[2] - p[1], p[3] - p[2]
    if !(any(!iszero, first) && any(!iszero, second))
        # A side of no length has no direction (`normalize` makes it NaN, and
        # a NaN normal turns every joint angle NaN: the stroke shader then
        # draws blades at both tips). `pointwise_become_partial!` collapses
        # every curve before `a` onto the start, so a dash or a
        # `ShowPassingFlash` window begins with such sides: read the first
        # two segments that HAVE length instead, the pair the same piece cut
        # off by itself reads here (bit for bit). Fewer than two: no plane to
        # speak of.
        k1 = findfirst(i -> any(!iszero, p[i+1] - p[i]), 1:length(p)-1)
        k1 === nothing && return Point3f(0, 0, 1)
        k2 = findnext(i -> any(!iszero, p[i+1] - p[i]), 1:length(p)-1, k1 + 1)
        k2 === nothing && return Point3f(0, 0, 1)
        first, second = p[k1+1] - p[k1], p[k2+1] - p[k2]
    end
    v1 = normalize(SVector{3,Float64}(first))
    v2 = normalize(SVector{3,Float64}(second))
    cp = SVector{3,Float64}(v1[2]v2[3] - v1[3]v2[2], v1[3]v2[1] - v1[1]v2[3], v1[1]v2[2] - v1[2]v2[1])
    ncp = norm(cp)
    ncp >= 1e-6 || return Point3f(0, 0, 1)        # NaN included
    return Point3f(cp / ncp)
end

"""
Per-point joint angles (get_joint_angles, v_mobject.py:1174): how much the
path's direction turns at each vertex, closing loops. The stroke's geometry
shader uses them to extend the corners (miter/bevel).
"""
function joint_angles_of(m::VMobject, normal::Point3f)
    n = get_num_points(m)
    ang = zeros(Float32, n)
    n < 3 && return ang

    # rotate the points so the normal lands on +z (like numpy: p @ R)
    pts = if normal ≈ Point3f(0, 0, 1)
        [SVector{3,Float64}(p) for p in m.points]
    else
        axis = SVector{3,Float64}(-normal[2], normal[1], 0)  # OUT × normal
        R = if norm(axis) < 1e-8
            SMatrix{3,3,Float64}(1, 0, 0, 0, -1, 0, 0, 0, -1)  # normal = −OUT
        else
            # The UNCHECKED door — a degenerate normal is NaN here and the
            # rendered bytes depend on it flowing through unchanged.
            Janim._rotation_matrix_unchecked(
                acos(clamp(Float64(normal[3]), -1, 1)), axis)
        end
        [R' * SVector{3,Float64}(p) for p in m.points]
    end

    cero = zero(SVector{3,Float64})
    v_in = fill(cero, n)
    v_out = fill(cero, n)
    for k in 1:(n-1)÷2
        a0h = pts[2k] - pts[2k-1]
        ha1 = pts[2k+1] - pts[2k]
        v_in[2k] = a0h; v_in[2k+1] = ha1
        v_out[2k-1] = a0h; v_out[2k] = ha1
    end

    ends = get_subpath_end_indices(m)
    starts = [1; ends[1:end-1] .+ 2]
    for (s, e) in zip(starts, ends)
        s == e && continue
        if m.points[s] == m.points[e]        # closed subpath: join the ends
            v_in[s] = v_out[e-1]
            v_out[e] = v_in[s+1]
        else                                 # open: no turn at the endpoints
            v_in[s] = v_out[s]
            v_out[e] = v_in[e]
        end
    end

    # A side of zero length has no direction, and atan(0, 0) = 0 used to turn
    # it into a turn that is not there. `pointwise_become_partial!` keeps the
    # point count and collapses every curve past the visible end onto that end
    # (and, with a > 0, every curve before the start onto the start): the
    # visible end met a (0, 0) vector, its angle became minus the incoming
    # direction, and the stroke grew a corner there, the spike at the tip of a
    # thick stroke while `ShowCreation` draws it. Only anchors are read (a
    # curve's two ends); a path with no zero side at an anchor, the common case,
    # keeps the vectors it always had. Compared in the plane of the angle, with
    # a tolerance far below any visible length (1e-9 units).
    if any(i -> _no_length(v_out[i]) || _no_length(v_in[i]), 1:2:n)
        _vectors_past_zero_segments!(v_in, v_out, pts, m.points, ends)
        for i in 1:n
            o = v_out[i]
            ι = v_in[i]
            _no_length(o) && (v_out[i] = ι)
            _no_length(ι) && (v_in[i] = o)
        end
    end

    for i in 1:n
        d = atan(v_out[i][2], v_out[i][1]) - atan(v_in[i][2], v_in[i][1])
        d < -π && (d += 2π)
        d > π && (d -= 2π)
        ang[i] = Float32(d)
    end
    return ang
end

_no_length(v) = v[1] * v[1] + v[2] * v[2] < 1e-18

"""
    _vectors_past_zero_segments!(v_in, v_out, pts, original, ends)

`joint_angles_of`'s incoming and outgoing vectors when some segment has no
length: a side whose segment has none takes the nearest segment WITH length
along its subpath, going round a closed one. A run of collapsed curves inside a
path (an annular sector's inner arc of radius 0 sits at its centre as six
curves of one point) then leaves the true corner on both of its sides. Where
there is none, the collapsed tail or head of a partial path, which ends an open
subpath, or a subpath of no length at all, the side stays zero and the caller
gives it the other side's direction. With no zero segment this is the plain
construction, bit for bit. Janim.py's `_vectors_past_zero_segments` is the
same algorithm.
"""
function _vectors_past_zero_segments!(v_in, v_out, pts, original, ends)
    n = length(pts)
    nseg = 2 * ((n - 1) ÷ 2)
    cero = zero(eltype(v_in))
    fill!(v_in, cero)
    fill!(v_out, cero)
    for j in 1:nseg                       # segment j runs from point j to point j + 1
        d = pts[j+1] - pts[j]
        v_out[j] = d
        v_in[j+1] = d
    end
    starts = [1; ends[1:end-1] .+ 2]
    for (s, e) in zip(starts, ends)
        s == e && continue
        len = e - s
        segment(i) = pts[s+i+1] - pts[s+i]          # the subpath's i-th segment, from 0
        # the first segment with length at or after i, and the last at or before i
        ahead = Vector{Int}(undef, len)
        behind = Vector{Int}(undef, len)
        next = len
        for i in len-1:-1:0
            _no_length(segment(i)) || (next = i)
            ahead[i+1] = next
        end
        previous = -1
        for i in 0:len-1
            _no_length(segment(i)) || (previous = i)
            behind[i+1] = previous
        end
        closed = original[s] == original[e]
        if closed
            first_ahead = ahead[1]
            last_behind = behind[len]
            for i in 1:len
                ahead[i] == len && (ahead[i] = first_ahead)
                behind[i] < 0 && (behind[i] = last_behind)
            end
        end
        for i in 0:len-1
            v_out[s+i] = ahead[i+1] < len ? segment(ahead[i+1]) : cero
            v_in[s+i+1] = behind[i+1] >= 0 ? segment(behind[i+1]) : cero
        end
        if closed
            v_in[s] = v_in[e]
            v_out[e] = v_out[s]
        else
            v_in[s] = v_out[s]
            v_out[e] = v_in[e]
        end
    end
    return v_in, v_out
end

"""
    _unstick_end_handles!(point, points)

A curve whose handle sits on its END anchor (p1 == p2 != p0) is the straight
segment p0 → p2, but its tangent at t = 1, `2(p2 − p1)`, is zero, or a few ulps
of Float32 rounding pointing anywhere: `stroke.wgsl` normalises it, and the
curve's last polyline segment (all of a straight curve) is dropped as NaN or
drawn as a twisted wedge. In the stroke's copy of the triples (`point`,
expanded from `points`) such a curve takes the chord's midpoint as its handle,
the way `add_line_to!` builds the same segment. The fill's triangle of such a
curve has no area either way, and every other curve keeps its bits.

A handle on the START anchor is not this: it separates two subpaths, and stays.
So does a curve whose chord is under 256 ulps of its coordinates or under 1e-7
units: that is what rounding leaves of a side of zero length (the vertical
sides of a capsule), and it has no direction to speak of. Janim.py's
`unstick_end_handles` is the same rule.
"""
function _unstick_end_handles!(point::Vector{Point3f}, points::Vector{Point3f})
    for k in 1:(length(points)-1)÷2
        p0, p1, p2 = points[2k-1], points[2k], points[2k+1]
        (p1 == p2 && p1 != p0) || continue
        scale = max(maximum(abs, p0), maximum(abs, p2))
        maximum(abs, p2 - p0) >= max(256 * eps(scale), 1f-7) || continue
        point[3k-1] = (p0 + p2) / 2f0
    end
    return point
end

"""
Per-vertex data expanded into triples (0,1,2, 2,3,4, …) — get_outer_vert_indices.
A stroked member's curves whose handle sits on their end anchor get the chord's
midpoint as their handle (`_unstick_end_handles!`).
With `grad` (an ACTIVE FillGradient) it also expands the per-point gradient uv
plus the uv of each subpath's fan base — the base is points[s], so its uv is
uv[s]: pure data plumbing, nothing is evaluated at render time.
"""
function expanded_data(m::VMobject; grad::Union{Nothing,FillGradient} = nothing)
    nc = get_num_curves(m)
    normal = unit_normal_of(m)
    joints = joint_angles_of(m, normal)
    # PER-SUBPATH fan base point (a deliberate divergence from manimgl, which
    # uses the global points[0] — v_mobject.py:1341). Winding is invariant to
    # the base, but with a global base one subpath's fans sweep across the
    # others and the ±α cancellation in float16 accumulates visible error
    # (formulas rendered with interiors at 55% and streaks). A local base
    # means local fans, which means zero cross overlap.
    bases = Vector{Point3f}(undef, get_num_points(m))
    uv_bases = grad === nothing ? nothing :
               Vector{Vec2f}(undef, get_num_points(m))
    if has_points(m)
        ends = get_subpath_end_indices(m)
        s = 1
        for e in ends
            bases[s:min(e + 1, length(bases))] .= Ref(m.points[s])
            uv_bases === nothing ||
                (uv_bases[s:min(e + 1, length(uv_bases))] .= Ref(grad.uv[s]))
            s = e + 2
        end
    end
    ovi = [2k - 2 + j for k in 1:nc for j in 0:2]   # 0-based
    ex = (i -> i + 1).(ovi)                          # 1-based
    point = m.points[ex]
    _has_stroke(m.stroke_width, m.stroke_rgba) && _unstick_end_handles!(point, m.points)
    (
        point = point,
        stroke_rgba = m.stroke_rgba[ex],
        stroke_width = m.stroke_width[ex],
        joint_angle = joints[ex],
        fill_rgba = m.fill_rgba[ex],
        base_normal = [iszero((i - 1) % 2) ? bases[i] : normal for i in ex],
        grad_uv = grad === nothing ? nothing : grad.uv[ex],
        grad_uv_base = uv_bases === nothing ? nothing : uv_bases[ex],
        n = length(ex),
    )
end

# ═══════════════════════════════════════════════════════════════════════
# The renderer remembers
# ═══════════════════════════════════════════════════════════════════════
#
# A draw that created, filled and destroyed its buffers, rebuilt
# `expanded_data` for every mobject every frame and located every uniform by
# NAME would spend most of its time in that churn (95 % of the fill's `_draw!`
# and 96 % of the stroke's, measured with 3000 loose members). So the renderer
# keeps records instead; what stays per draw is the passes themselves —
# binds, clears, the quad.
#
# The cache lives in the RenderVM (the preview, the daemon and the compositor
# own several, and GPU objects belong to a device) and is keyed by IDENTITY:
# a Dict on mutable structs hashes objectid and compares with ===. It
# invalidates by COMPARISON, never by hooks: every VMobject's SOURCE rows —
# points, stroke_rgba, fill_rgba, stroke_width — are mirrored and memcmp'd
# once per pass, and since `expanded_data` is a pure function of those rows
# and the gradient, unchanged rows mean nothing to expand and nothing to
# upload. A run keeps its expanded SoA arrays in persistent buffers: a member
# whose rows differ is re-expanded and its range uploaded; a run whose
# members, gradient or curve counts changed is rebuilt whole. Meshes and
# clouds keep one buffer per array and re-upload the array whose mirror
# differs. Records and mirrors not drawn for a while are swept, because the
# keys pin the mobjects.
#
# Cached or not, the draw commands are the same vertices in the same order
# through the same programs, so the pixels are the same bytes by construction.

const _DISABLE_DRAW_CACHE = Ref(false)   # test-only: build, draw and release every record on the spot
const _SWEEP_EVERY = 64                  # passes between sweeps
const _KEEP_PASSES = 8                   # a record unseen for this many passes is released

function _bits_equal(a::Vector{T}, b::Vector{T}) where {T}
    length(a) == length(b) || return false
    isempty(a) && return true
    return ccall(:memcmp, Cint, (Ptr{Cvoid}, Ptr{Cvoid}, Csize_t), a, b,
                 sizeof(T) * length(a)) == 0
end

_bits_equal(a::Vector, b::Vector) = false     # different element types: never equal

_mirror!(dst::Vector{T}, src::Vector{T}) where {T} =
    (resize!(dst, length(src)); copyto!(dst, src); dst)

# `sizeof` on a ReinterpretArray is the WRAPPER: every byte count in the cache
# goes through this.
_nbytes(arr::AbstractVector) = sizeof(eltype(arr)) * length(arr)

_has_fill(rows::Vector{Vec4f}) = any(c -> c[4] > 0, rows)

_has_stroke(widths::Vector{Float32}, rows::Vector{Vec4f}) =
    any(>(0), widths) && any(c -> c[4] > 0, rows)

# Per-root batching (see _draw_list!). The switch makes every member its own
# run — the unbatched loop, byte for byte — for A/B comparisons and as a
# control; it costs one branch.
const _DISABLE_DRAW_BATCH = Ref(false)
const _DRAW_RUNS = Ref(0)      # runs submitted (a run of one counts)
const _DRAW_CALLS = Ref(0)     # draws issued by the passes (the composite quad is not one)

_batch_key(m::VMobject) = (m.joint_type, m.fixed_in_frame, m.shading, m.depth_test, m.stroke_behind)

function _concat_expanded(datas)
    length(datas) == 1 && return datas[1]
    cat(f) = reduce(vcat, [getfield(d, f) for d in datas])
    return (
        point = cat(:point),
        stroke_rgba = cat(:stroke_rgba),
        stroke_width = cat(:stroke_width),
        joint_angle = cat(:joint_angle),
        fill_rgba = cat(:fill_rgba),
        base_normal = cat(:base_normal),
        grad_uv = nothing,             # a gradient fill is always a run of one
        grad_uv_base = nothing,
        n = sum(d.n for d in datas),
    )
end

function _same_members(a::Vector{VMobject}, b::Vector{VMobject})
    length(a) == length(b) || return false
    for i in eachindex(a)
        a[i] === b[i] || return false
    end
    return true
end

const _IMAGE_UV = Float32[0, 0, 0, 1, 1, 0, 1, 1]     # UL, DL, UR, DR

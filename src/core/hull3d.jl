# core/hull3d.jl — the convex hull of points in space, and ConvexHull3D.
#
# An incremental hull of Janim's own, the same as Janim.py's (CE ships a
# QuickHull rather than scipy's): a tetrahedron from four extreme points,
# then every other point, in the order given, replaces the faces it can see
# with a fan to their horizon. It gives CE's triangles on CE's examples, each
# counterclockwise seen from outside, in an order that depends only on the
# points — CE's comes out of a set.

using StaticArrays: SVector

_hull_point(p) = SVector{3,Float64}(p[1], p[2], p[3])
# Written out in NumPy's order, so the choices below are Janim.py's
_hull_norm(v) = sqrt((v[1] * v[1] + v[2] * v[2]) + v[3] * v[3])
_hull_dot(a, b) = (a[1] * b[1] + a[2] * b[2]) + a[3] * b[3]
_hull_cross(a, b) = SVector{3,Float64}(a[2] * b[3] - a[3] * b[2],
                                   a[3] * b[1] - a[1] * b[3],
                                   a[1] * b[2] - a[2] * b[1])

"The first point of each face and its unit normal."
function _hull_planes(pts::Vector{SVector{3,Float64}}, faces::Vector{NTuple{3,Int}})
    origins = SVector{3,Float64}[pts[f[1]] for f in faces]
    normals = map(faces) do f
        n = _hull_cross(pts[f[2]] - pts[f[1]], pts[f[3]] - pts[f[1]])
        n / _hull_norm(n)
    end
    return origins, normals
end

"""
    _convex_hull_triangles(points; tolerance = 1e-5) → Vector{NTuple{3,Int}}

The triangles of the convex hull of `points`, as 1-based index triples, each
counterclockwise seen from outside. Points within `tolerance` of the hull are
left out, so a flat face of four points is two triangles. Fewer than four
points, or points that coincide, lie on a line or on a plane, are an error
that says which.
"""
function _convex_hull_triangles(points; tolerance::Real = 1e-5)
    all(p -> length(p) == 3, points) || throw(ArgumentError(
        "ConvexHull3D needs points with three coordinates"))
    pts = SVector{3,Float64}[_hull_point(p) for p in points]
    length(pts) >= 4 || throw(ArgumentError("a 3D hull needs at least four points"))
    tol = Float64(tolerance)

    first = 1
    second = argmax([_hull_norm(p - pts[first]) for p in pts])
    _hull_norm(pts[second] - pts[first]) <= tol && throw(ArgumentError("the points coincide"))
    direction = pts[second] - pts[first]
    third = argmax([_hull_norm(_hull_cross(p - pts[first], direction)) for p in pts])
    _hull_norm(_hull_cross(pts[third] - pts[first], direction)) / _hull_norm(direction) <= tol &&
        throw(ArgumentError("the points are collinear; use Line for a segment"))
    normal = _hull_cross(pts[second] - pts[first], pts[third] - pts[first])
    heights = [_hull_dot(p - pts[first], normal) / _hull_norm(normal) for p in pts]
    fourth = argmax(abs.(heights))
    abs(heights[fourth]) <= tol && throw(ArgumentError(
        "the points are coplanar; use ConvexHull for a flat hull"))

    inside = (((pts[first] + pts[second]) + pts[third]) + pts[fourth]) / 4
    faces = NTuple{3,Int}[(first, second, third), (first, second, fourth),
                          (first, third, fourth), (second, third, fourth)]
    origins, normals = _hull_planes(pts, faces)
    faces = [_hull_dot(inside - o, n) > 0 ? (f[1], f[3], f[2]) : f
             for (f, o, n) in zip(faces, origins, normals)]
    origins, normals = _hull_planes(pts, faces)

    seeded = (first, second, third, fourth)
    for index in eachindex(pts)
        index in seeded && continue
        seen = [_hull_dot(pts[index] - o, n) > tol for (o, n) in zip(origins, normals)]
        any(seen) || continue
        visible = faces[seen]
        # membership only: the horizon's ORDER comes from the faces, not the set
        edges = Set((f[k], f[mod1(k + 1, 3)]) for f in visible for k in 1:3)
        horizon = [(f[k], f[mod1(k + 1, 3)]) for f in visible for k in 1:3
                   if !((f[mod1(k + 1, 3)], f[k]) in edges)]
        faces = faces[.!seen]
        append!(faces, (a, b, index) for (a, b) in horizon)
        origins, normals = _hull_planes(pts, faces)
    end
    return faces
end

"""
    ConvexHull3D(points...; tolerance = 1e-5, kw...)

The convex hull of points in space, as a [`Polyhedron`](@ref) of triangles —
Manim CE's:

```julia
hull = ConvexHull3D(cloud...; fill_color = BLUE_D, fill_opacity = 0.55)
```

The same triangles as CE's QuickHull (checked on CE's examples), each
counterclockwise seen from outside, in an order that depends only on the
points (CE's comes out of a set). Points inside, or within `tolerance` of
the hull, are left out, so a flat face of four points is two triangles; the
polyhedron's vertices are the points the hull uses, in the order given.

Like [`TangentialArc`](@ref) it is a constructor: what it returns IS a
`Polyhedron` (CE's class derives from it), one triangle per child, and the
other keywords are `Polyhedron`'s style. CE's `faces_config` and
`graph_config` have no counterpart: there is no graph of vertices here.
"""
function ConvexHull3D(points...; tolerance::Real = 1e-5, kw...)
    triangles = _convex_hull_triangles(points; tolerance)
    used = sort!(unique!([i for face in triangles for i in face]))
    renumber = Dict(old => new for (new, old) in enumerate(used))   # looked up, never iterated
    return Polyhedron([points[i] for i in used],
                      [[renumber[i] for i in face] for face in triangles]; kw...)
end

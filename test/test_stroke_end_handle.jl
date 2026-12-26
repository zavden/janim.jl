# A curve whose handle sits on its end anchor draws its last stretch.
#
#   julia --project=. test/test_stroke_end_handle.jl
#
# A quadratic whose handle equals its END anchor (p1 == p2 != p0) is the
# straight segment p0 → p2, but its tangent at t = 1, 2(p2 − p1), is zero.
# `stroke.wgsl` normalises the tangent of every point of its polyline, line for
# line as ManimGL's geometry stage does, so the last point of such a curve was
# NaN, or, where Float32 rounding left a few ulps of that sum standing, a
# direction of its own: a straight curve, one polyline segment, vanished or
# ended in a twisted wedge. The stroke's copy of such a curve now takes the
# chord's midpoint as its handle, as `add_line_to!` builds the same segment.
# Every other curve reaches the shader with the bits it had, and no shader
# changed, so a frame without such a curve is the same frame.
#
# A handle on the START anchor (p0 == p1) is not this: it separates two
# subpaths, and stays.
#
# Janim.py's tests/test_stroke_end_handle.py holds the same cases. The testsets
# marked (GPU) render.

using Janim
using Test

const TL, A, B, TR = Point3f(-3, 2, 0), Point3f(-3, -1, 0), Point3f(3, -1, 0), Point3f(3, 2, 0)
mid(a, b) = (a + b) / 2f0

path(points...; width = 24) =
    set_fill!(set_stroke!(set_points!(VMobject(), collect(Point3f, points)); color = WHITE, width); opacity = 0)

"A ⊔: down the left leg, along the bottom (its handle given), up the right leg."
u_shape(handle; joint = :auto, width = 24) =
    set_joint_type!(path(TL, mid(TL, A), A, handle, B, mid(B, TR), TR; width), joint)

"Twelve straight curves [a, b, b] with ends on a 0.1 grid, or their twins [a, mid, b]."
function grid_lines(twin::Bool)
    return map(0:11) do k
        centre = Point3f(-5 + 3.3 * (k % 4), 2.6 - 2.6 * (k ÷ 4), 0)
        a = centre + Point3f(-(5 + 5k % 8) / 10, (7k % 17 - 8) / 10, 0)
        b = centre + Point3f((4 + 3k % 8) / 10, (11k % 17 - 8) / 10, 0)
        path(a, twin ? mid(a, b) : b, b; width = 14)
    end
end

"The triples the shader reads, and the plain gather of the points."
triples(m) = collect(Iterators.partition(Janim.expanded_data(m).point, 3))
gathered(m) = [m.points[2k+j] for k in 0:get_num_curves(m)-1 for j in 1:3]
as_bits(points) = reinterpret(UInt32, collect(Iterators.flatten(points)))
untouched(m) = as_bits(Janim.expanded_data(m).point) == as_bits(gathered(m))

@testset "a handle on the end anchor" begin

@testset "the stroke's copy takes the chord's midpoint" begin
    p, far = Point3f(1.4133054, 1.8112913, 0), Point3f(1000.3, 1000.7, 0)
    least = Point3f(nextfloat(p[1], 256), p[2], 0)          # 256 ulps: the least chord
    for (m, row) in ((path(A, B, B), 1), (u_shape(B), 2), (path(p, least, least), 1),
                     (path(far, far + 0.1f0 * RIGHT, far + 0.1f0 * RIGHT), 1))        # 1638 ulps at x = 1000
        start, stop = m.points[2row-1], m.points[2row+1]
        @test triples(m)[row] == [start, mid(start, stop), stop]
        # and the mobject keeps its own points
        @test m.points[2row] == stop
    end
end

@testset "the shader reads a tangent along the chord at both ends" begin
    for m in grid_lines(false)
        p0, p1, p2 = triples(m)[1]
        c1, c2 = 2f0 * (p1 - p0), (p0 - 2f0 * p1) + p2       # tangent_on_quadratic, in Float32
        chord = Float64.(p2 - p0)
        for tangent in (c1, c1 + 2f0 * c2)
            t = Float64.(tangent)
            @test sum(t .* chord) / sqrt(sum(abs2, t) * sum(abs2, chord)) > 1 - 1e-6
        end
    end
end

"Strokes as the library builds them: none has a handle on its end anchor."
function normal_shapes()
    partial = set_stroke!(Square(side_length = 2); color = YELLOW, width = 12)
    pointwise_become_partial!(partial, copy(partial), 0.1, 0.62)
    widths = u_shape(mid(A, B))
    widths.stroke_width .= range(4f0, 40f0; length = length(widths.stroke_width))
    stroked(m, w) = set_stroke!(m; color = WHITE, width = w)
    return Mobject[
        stroked(Circle(), 8), set_joint_type!(stroked(Square(), 16), :miter), set_joint_type!(stroked(Star(), 10), :bevel),
        set_joint_type!(stroked(RegularPolygon(7), 6), :no_joint), stroked(Arc(; angle = 4, radius = 1.4), 12),
        CurvedArrow(2 * LEFT, 2 * RIGHT), stroked(Annulus(; inner_radius = 0.5, outer_radius = 1), 4),
        stroked(TextMobject("Stroke"), 3), DashedVMobject(Circle(radius = 1.2); num_dashes = 24), partial, widths,
        path(A, mid(A, B), B, B, B, mid(B, TR), TR),            # a curve of no length inside
        path(A, Point3f(3.1875, -1, 0), B),                      # its handle past the end anchor
        stroked(Brace(Square(side_length = 2), DOWN), 2),        # a handle 5.5e-5 beside its anchor
        NumberPlane((-3, 3, 1), (-2, 2, 1)),
    ]
end

@testset "every other curve reaches the shader with its bits" begin
    members = [m for shape in normal_shapes() for m in get_family(shape) if m isa VMobject && get_num_curves(m) > 0]
    @test length(members) > 30
    @test all(untouched, members)
end

@testset "a handle beside its end anchor stays there" begin
    for d in (9f-4, 1f-4, 1f-6)
        @test untouched(path(A, B + d * Point3f(0.6, 0.8, 0), B))
        @test untouched(u_shape(B + d * UP))
    end
    @test untouched(path(A, Point3f(nextfloat(B[1]), B[2], 0), B))          # one ulp
end

@testset "subpath separators, curves of no length and unseen strokes keep their points" begin
    @test untouched(path(A, A, B))
    @test untouched(path(B, B, B))
    @test untouched(path(TL, mid(TL, A), A, A, B, mid(B, TR), TR))
    @test untouched(set_fill!(u_shape(B; width = 0); color = WHITE, opacity = 0.5))
    @test untouched(set_stroke!(u_shape(B); opacity = 0))
end

@testset "a chord without a Float32 direction keeps its points" begin
    # what rounding leaves of a side of no length, a few ulps: the shader drops
    # such a curve, and given a handle it would draw slivers at the corner
    p, far = Point3f(1.4133054, 1.8112913, 0), Point3f(1000.3, 1000.7, 0)
    near_zero = Point3f(1.3360102, 1.1086554f-9, 0)
    for (start, stop) in (
        (p, Point3f(nextfloat(p[1]), p[2], 0)),
        (p, Point3f(nextfloat(p[1], 3), nextfloat(p[2], 2), 0)),
        (p, Point3f(nextfloat(p[1], 255), p[2], 0)),                        # one short of the least
        (far, Point3f(nextfloat(far[1], 200), nextfloat(far[2], 100), 0)),
        (near_zero, Point3f(near_zero[1], 1.2f-9, 0)),
        (ORIGIN, Point3f(5f-8, 0, 0)),                                       # under the floor of 1e-7
    )
        @test untouched(path(start, stop, stop))
    end
    capsule = move_to!(RoundedRectangle(width = 2.2, height = 0.48, corner_radius = 0.24), Point3f(2.05, 1.81, 0))
    @test untouched(set_stroke!(capsule; color = WHITE, width = 1.6))
end

frame(ms...) = render_mobjects(collect(Mobject, ms), Camera(width = 640, height = 360))
lit(image) = count(>(24), maximum(image; dims = 1))

@testset "a straight curve with its handle on its end draws the line (GPU)" begin
    twin = frame(path(A, mid(A, B), B))
    @test lit(twin) > 1000
    @test frame(path(A, B, B)) == twin                       # nothing at all before
end

@testset "the side keeps the joints of its path (GPU)" begin
    for joint in (:auto, :miter, :bevel, :no_joint)
        @test frame(u_shape(B; joint)) == frame(u_shape(mid(A, B); joint))
    end
    tapered, twin = u_shape(B), u_shape(mid(A, B))
    for m in (tapered, twin)
        m.stroke_width .= range(8f0, 48f0; length = length(m.stroke_width))
    end
    @test frame(tapered) == frame(twin)
end

@testset "lines on a grid draw whether the shader saw zero or noise (GPU)" begin
    @test frame(VGroup(grid_lines(false)...)) == frame(VGroup(grid_lines(true)...))
end

@testset "a side drawn by ShowCreation stays when it completes (GPU)" begin
    function created(handle, α)
        a = ShowCreation(u_shape(handle); rate_func = linear)
        Janim.begin!(a)
        Janim.interpolate!(a, α)
        return frame(Janim.mobject_of(a))
    end
    # its partial has its handle inside; complete, it is the stuck curve again
    @test lit(created(B, 1.0)) > lit(created(B, 0.6)) > lit(created(B, 0.4))
    @test created(B, 1.0) == created(mid(A, B), 1.0)
end

@testset "far from the origin a short side draws too (GPU)" begin
    # the threshold counts ulps of the curve's own coordinates: a ⊔ 0.1 units
    # wide at x = 1000, with the camera on it
    function far_away(on_end::Bool)
        corner, k = Point3f(1000.3, 1000.7, 0), 0.05f0
        a, b, c, d = corner + k * UL, corner + k * DL, corner + k * DR, corner + k * UR
        cup = path(a, mid(a, b), b, on_end ? c : mid(b, c), c, mid(c, d), d; width = 6)
        return render_frame(0.0; resolution = (640, 360)) do scene
            add!(scene, cup)
            set_frame_height!(scene.frame, 8k)
            move_to!(scene.frame, cup)
            wait!(scene, 0.1)
        end
    end
    reference = far_away(false)
    @test lit(reference) > 1000
    @test far_away(true) == reference
end

end

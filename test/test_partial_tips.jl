# The end of a partial stroke is straight, and ShowCreation can move at a steady speed.
#
# `pointwise_become_partial!` keeps the point count, as ManimGL's does: the
# curves past the visible end collapse onto that end (and, with a > 0, the
# curves before the start onto the start). The joint angle at the visible end
# then met a vector of length zero, atan(0, 0) = 0 made it minus the incoming
# direction (-90° for a stroke going up), and the stroke shader grew a corner
# there: a spike at the tip of every thick stroke while ShowCreation, Write or a
# dashed line drew it (found in Janim.py on 2026-11-22; the same code here). A
# side of zero length now looks past it to the nearest segment with length
# along its subpath (round a closed one); when there is none, as past the
# visible end of a partial path, it takes the other side's direction. A
# collapsed run inside a path (a Sector's inner arc of radius 0, six curves at
# its centre) so keeps the true corner on both sides.
#
# `ShowCreation(m; by_length = true)` spends the time on each path by arc
# length, not curve by curve. Janim.py's tests/test_partial_tips.py holds the
# same cases.
#
# Every testset but the last runs without the GPU.

using Janim
using Test
using LinearAlgebra: norm

const _OUT = Point3f(0, 0, 1)
# a "⊓" as three straight curves: up 3.2, right 2, down 3.2
const _CAP = [Point3f(-1, -2, 0), Point3f(-1, 1.2, 0), Point3f(1, 1.2, 0), Point3f(1, -2, 0)]

function _cap_path(; width = 40.0)
    path = VMobject()
    set_points_as_corners!(path, _CAP)
    set_fill!(path; opacity = 0)
    set_stroke!(path; color = WHITE, width)
    return path
end

function _partial(source, a, b)
    result = copy(source)
    pointwise_become_partial!(result, source, a, b)
    return result
end

_degrees(m) = rad2deg.(Float64.(Janim.joint_angles_of(m, _OUT)))

"The joint angle of two vectors as `joint_angles_of` computes it."
function _wrapped_turn(v_in, v_out)
    d = atan(v_out[2], v_out[1]) - atan(v_in[2], v_in[1])
    d < -π && (d += 2π)
    d > π && (d -= 2π)
    return Float32(d)
end

"The length of the curves the stroke draws (straight curves only)."
function _drawn_length(m)
    total = 0.0
    for k in 0:(length(m.points)-1)÷2-1
        a0, handle, a1 = m.points[2k+1], m.points[2k+2], m.points[2k+3]
        a0 == handle && continue
        total += norm(Float64.(a1 - a0))
    end
    return total
end

function _created(animation, alpha)
    Janim.begin!(animation)
    Janim.interpolate!(animation, alpha)
    return animation.base.mobject
end

function _l_shape()
    path = VMobject()
    set_points_as_corners!(path, [Point3f(0, 0, 0), Point3f(4, 0, 0), Point3f(4, 1, 0)])
    return path
end

function _two_segments()
    path = VMobject()
    start_new_path!(path, Point3f(0, 0, 0))
    add_line_to!(path, Point3f(1, 0, 0))
    start_new_path!(path, Point3f(0, 10, 0))
    add_line_to!(path, Point3f(1, 10, 0))
    return path
end

"The visible part of `_partial(source, 0, b)` with nothing collapsed after it."
function _trimmed(source, b)
    count = get_num_curves(source)
    upper, residue = Janim.integer_interpolate(0, count, b)
    p = source.points
    right = Janim.partial_bezier(p[2upper+1], p[2upper+2], p[2upper+3], 0, residue)
    result = copy(source)
    set_points!(result, vcat(p[1:2upper], collect(right)))
    return result
end

@testset "Partial tips and by_length" begin
    @testset "the visible end makes no turn" begin
        # before the fix: -90 at point 3, the last point of the visible part
        @test all(==(0), _degrees(_partial(_cap_path(), 0, 0.2)))
    end

    @testset "the visible start makes no turn" begin
        # points 1..5 collapse onto the start, 40% of the way down the last leg:
        # before the fix, -90 at point 5
        @test all(==(0), _degrees(_partial(_cap_path(), 0.8, 1.0)))
    end

    @testset "a real corner inside a partial keeps its turn" begin
        angles = _degrees(_partial(_cap_path(), 0.5, 0.9))
        @test isapprox(angles[5], -90; atol = 1e-4)
        @test all(==(0), angles[[1, 2, 3, 4, 6, 7]])
    end

    @testset "a full path keeps its angles" begin
        @test isapprox(_degrees(_cap_path()), [0, 0, -90, 0, -90, 0, 0]; atol = 1e-4)
        square = VMobject()
        set_points_as_corners!(
            square,
            [Point3f(1, 1, 0), Point3f(-1, 1, 0), Point3f(-1, -1, 0), Point3f(1, -1, 0), Point3f(1, 1, 0)],
        )
        # a closed loop joins its ends: +90 at every corner, start and end included
        @test isapprox(_degrees(square)[1:2:end], fill(90.0, 5); atol = 1e-4)
    end

    @testset "a collapsed run inside a closed path keeps the corner" begin
        sector = Sector(; angle = TAU / 3)
        @test all(==(sector.points[1]), sector.points[1:13])
        angles = _degrees(sector)
        # the line out of the centre (from point 13) and the line back (to point 29)
        # meet at the true turn, +60; the old angles gave 0 at 13 and 60 at 29
        @test isapprox(angles[13], 60; atol = 1e-4)
        @test isapprox(angles[29], 60; atol = 1e-4)
    end

    @testset "a degenerate handle reads the curve's own direction" begin
        path = VMobject()
        set_points!(path, Point3f[(0, 0, 0), (1, 0, 0), (2, 0, 0), (2, 1, 0), (2, 1, 0)])
        angles = _degrees(path)
        @test isapprox(angles[3], 90; atol = 1e-4)
        @test angles[5] == 0
    end

    @testset "without zero segments the slow route is the fast one" begin
        for shape in (Circle(), Square(), Star(), Annulus(), _cap_path())
            n = length(shape.points)
            fast = Janim.joint_angles_of(shape, _OUT)
            pts = [Janim.SVector{3,Float64}(p) for p in shape.points]
            v_in = fill(zero(Janim.SVector{3,Float64}), n)
            v_out = copy(v_in)
            Janim._vectors_past_zero_segments!(v_in, v_out, pts, shape.points, get_subpath_end_indices(shape))
            slow = map(i -> _wrapped_turn(v_in[i], v_out[i]), 1:n)
            @test slow[1:2:end] == fast[1:2:end]
        end
    end

    @testset "by_length moves at a steady speed" begin
        for alpha in (0.1, 0.3, 0.5, 0.7, 0.9)
            m = _created(ShowCreation(_l_shape(); by_length = true, rate_func = linear), alpha)
            @test isapprox(_drawn_length(m), 5alpha; atol = 1e-5)
        end
        # by curve, as ManimGL: half the time draws the whole long leg
        @test isapprox(_drawn_length(_created(ShowCreation(_l_shape(); rate_func = linear), 0.5)), 4; atol = 1e-5)
    end

    @testset "by_length = false is unchanged" begin
        for alpha in (0.0, 0.25, 0.6, 1.0)
            m = _created(ShowCreation(_l_shape(); rate_func = linear), alpha)
            @test m.points == _partial(_l_shape(), 0, alpha).points
        end
    end

    @testset "by_length on a curved path" begin
        # a circle's curves are all the same length, so this measures the
        # sampling's accuracy (2e-3 rad), not the remap
        for alpha in (0.125, 0.4, 0.75)
            m = _created(ShowCreation(Circle(radius = 2.0); by_length = true, rate_func = linear), alpha)
            p = m.points[end]
            @test isapprox(mod(atan(Float64(p[2]), Float64(p[1])), 2pi), 2pi * alpha; atol = 2e-3)
        end
    end

    @testset "the jump between subpaths takes no time" begin
        for (alpha, len) in ((0.25, 0.5), (0.5, 1.0), (0.75, 1.5))
            m = _created(ShowCreation(_two_segments(); by_length = true, rate_func = linear), alpha)
            @test isapprox(_drawn_length(m), len; atol = 1e-5)
        end
    end

    @testset "Uncreate takes by_length" begin
        animation = Uncreate(_l_shape(); by_length = true, rate_func = linear)
        @test animation.by_length
        @test isapprox(_drawn_length(_created(animation, 0.5)), 2.5; atol = 1e-5)
    end

    @testset "the tip looks like the cut path (GPU)" begin
        cam = Camera(width = 640, height = 360)
        reference = render_mobjects([_trimmed(_cap_path(), 0.2)], cam)
        # the collapsed curves sit on the visible end, so the two share every coordinate
        image = render_mobjects([_partial(_cap_path(), 0, 0.2)], cam)
        @test any(!iszero, reinterpret(UInt8, reference))
        @test image == reference
    end

    @testset "a collapsed run draws nothing and changes no corner (GPU)" begin
        cam = Camera(width = 640, height = 360)
        sector = Sector(; angle = TAU / 3, radius = 2.5)
        set_fill!(sector; opacity = 0)
        set_stroke!(sector; color = WHITE, width = 30)
        outline = copy(sector)
        set_points!(outline, sector.points[13:end])
        reference = render_mobjects([outline], cam)
        @test any(!iszero, reinterpret(UInt8, reference))
        @test render_mobjects([sector], cam) == reference
    end
end

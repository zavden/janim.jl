# What the CPU does for each member of a run that changes, and what it sends:
# the triples of its curves (`_expand!`), written by several threads when the
# members are many, and one upload per array for each stretch of consecutive
# ones. It used to compute the joint angles of strokes nobody sees (every glyph
# has one), build a dozen lists per member and make six uploads for each: a
# frame of 1 000 moving squares was 6 002 calls and 6 MB of garbage.
#
# That the pictures are the same is test_draw_cache.jl's to say (and
# test_segments.jl's, across numbers of threads); here, that the numbers are
# the ones the plain formulas give, bit by bit, and that the work is gone. The
# tests marked (GPU) render. Run them alone with
# `julia --project test/test_expansion.jl`, and with `-t 4` too.

using Janim
using Test
using LinearAlgebra: norm
using StaticArrays: SVector

const _EX_OUT = Point3f(0, 0, 1)
_ex_bits(v) = collect(reinterpret(UInt8, collect(v)))
_ex_equal(a, b) = length(a) == length(b) && (isempty(a) || _ex_bits(a) == _ex_bits(b))

# ── the plain formulas: a list for everything, one pass each ──────────────

"The triples 1,2,3, 3,4,5, … of a path with `n` curves, as indices."
_ex_triples(n) = [2k - 2 + j for k in 1:n for j in 1:3]

"The first point of the subpath each point is in; a pinned handle is in the one it ends."
function _ex_starts(m)
    starts, s = zeros(Int, length(m.points)), 1
    for e in get_subpath_end_indices(m)
        starts[s:min(e + 1, end)] .= s
        s = e + 2
    end
    return starts
end

"The turn at each point of a path with no side of zero length, from two lists of vectors."
function _ex_turns(points, ends)
    n = length(points)
    q = [SVector{3,Float64}(p) for p in points]
    arriving = [i == 1 ? zero(q[1]) : q[i] - q[i-1] for i in 1:n]
    leaving = [i == n ? zero(q[1]) : q[i+1] - q[i] for i in 1:n]
    s = 1
    for e in ends
        if points[s] == points[e]
            arriving[s], leaving[e] = leaving[e-1], arriving[s+1]
        else
            arriving[s], leaving[e] = leaving[s], arriving[e]
        end
        s = e + 2
    end
    return map(arriving, leaving) do a, l
        d = atan(l[2], l[1]) - atan(a[2], a[1])
        d < -π && (d += 2π)
        d > π && (d -= 2π)
        Float32(d)
    end
end

"Flat stroked paths with every kind of subpath: open, closed, two of them, a hole."
function _ex_paths()
    split = VMobject(; stroke_width = 3)
    start_new_path!(split, LEFT); add_line_to!(split, UP); add_line_to!(split, RIGHT)
    start_new_path!(split, 2RIGHT); add_line_to!(split, 2RIGHT + UP); add_line_to!(split, 3RIGHT); add_line_to!(split, 2RIGHT)
    shapes = VMobject[Square(), Circle(), Star(), Annulus(), split, Cutout(Square(), Circle(radius = 0.4)),
                      ParametricCurve(t -> (t, sin(3t), 0); t_range = (0, 6, 0.05))]
    foreach(m -> set_stroke!(m; width = 3, opacity = 1), shapes)          # an Annulus is born without one
    return shapes
end

"A group of `n` small squares, each with a fill and a stroke; from 1 440 on they cover the first."
_ex_squares(n) = VGroup((move_to!(set_stroke!(set_fill!(Square(side_length = 0.1); color = BLUE, opacity = 1); width = 2),
                                  Point3f(-6 + 0.2 * (k % 60), -3 + 0.3 * (k ÷ 60 % 24), 0)) for k in 0:n-1)...)

"The uploads one more frame makes after `act()`."
function _ex_uploads(act, rv, roots, cam)
    act()
    before = Janim._GPU_UPLOAD_CALLS[]
    Janim.draw_scene!(rv, roots, cam)
    return Janim._GPU_UPLOAD_CALLS[] - before
end

@testset "What a run's members cost" begin
    @testset "the triples are the plain ones" begin
        for m in _ex_paths(), turned in (false, true)
            turned && rotate!(m, 1.1; axis = Point3f(1, 2, 3))
            d = Janim.expanded_data(m)
            ex, starts = _ex_triples(get_num_curves(m)), _ex_starts(m)
            normal = Janim.unit_normal_of(m)
            @test d.n == length(ex) == length(d.point)
            @test _ex_equal(d.point, m.points[ex])
            @test _ex_equal(d.fill_rgba, m.fill_rgba[ex])
            @test _ex_equal(d.stroke_rgba, m.stroke_rgba[ex])
            @test _ex_equal(d.stroke_width, m.stroke_width[ex])
            @test _ex_equal(d.joint_angle, Janim.joint_angles_of(m, normal)[ex])
            @test _ex_equal(d.base_normal, [isodd(i) ? m.points[starts[i]] : normal for i in ex])
            @test d.grad_uv === d.grad_uv_base === nothing
        end
    end

    @testset "the turns are the plain ones" begin
        for m in _ex_paths()
            expected = _ex_turns(m.points, get_subpath_end_indices(m))
            @test _ex_equal(Janim.joint_angles_of(m, _EX_OUT), expected)
            @test any(!iszero, expected)
        end
    end

    @testset "a gradient's uv goes with its points" begin
        m = Annulus()
        uv = [Janim.Vec2f(k, -k) for k in eachindex(m.points)]
        grad = Janim.FillGradient(:linear, uv, (0f0, 0f0), Int32(0), zeros(Float32, 4 * Janim.RAMP_RESOLUTION), copy(m.fill_rgba))
        d = Janim.expanded_data(m; grad)
        ex, starts = _ex_triples(get_num_curves(m)), _ex_starts(m)
        @test length(unique(starts)) == 2
        @test d.grad_uv == uv[ex]
        @test d.grad_uv_base == uv[starts[ex]]
    end

    @testset "a stroke nobody sees has no joints" begin
        letter = TextMobject("k").submobjects[1]
        corners = Janim.joint_angles_of(letter, Janim.unit_normal_of(letter))[_ex_triples(get_num_curves(letter))]
        @test any(!iszero, corners)
        @test all(iszero, Janim.expanded_data(letter).joint_angle)
        # one width and one alpha that are not zero are enough to need them
        for (width, alpha, needed) in ((0, 1, false), (2, 0, false), (2, 1, true))
            set_stroke!(letter; width, opacity = alpha)
            @test Janim.expanded_data(letter).joint_angle == (needed ? corners : zero(corners))
        end
        set_stroke!(letter; width = 0, opacity = 0)
        letter.stroke_width[3] = 1f0
        @test all(iszero, Janim.expanded_data(letter).joint_angle)
        letter.stroke_rgba[end] = Janim.Vec4f(1, 1, 1, 0.5)
        @test Janim.expanded_data(letter).joint_angle == corners
    end

    @testset "an invalid path is refused, not read past its end" begin
        m = Square()
        pop!(m.points)                                        # an even number of points: no path
        Janim._expire_subpath_cuts!(m)
        @test_throws BoundsError Janim.expanded_data(m)
        m = Square()
        pop!(m.stroke_width)                                  # a row short
        @test_throws BoundsError Janim.expanded_data(m)
    end

    @testset "a member staged leaves no garbage" begin
        rows = Janim._reserve!(Janim.ExpandedRows(), 3 * 400, true)
        for m in (Square(), Circle(), rotate!(Star(), 1.0; axis = UR), TextMobject("k").submobjects[1])
            Janim._expand!(rows, 0, m, nothing)
            @test (@allocated Janim._expand!(rows, 0, m, nothing)) <= 64
        end
    end

    @testset "a stretch goes up at once (GPU)" begin
        cam = Camera(width = 320, height = 180)
        rv = Janim.setup_render_vm(320, 180)
        squares = _ex_squares(300)
        roots = Mobject[squares]
        try
            Janim.draw_scene!(rv, roots, cam)
            blocks = _ex_uploads(() -> nothing, rv, roots, cam)          # the frame's own: its uniforms
            @test blocks <= 2
            @test _ex_uploads(() -> shift!(squares, 0.1 * UP), rv, roots, cam) == 6 + blocks
            @test _ex_uploads(() -> shift!(squares[17], 0.1 * UP), rv, roots, cam) == 6 + blocks
            moving(ks) = () -> foreach(k -> shift!(squares[k], 0.1 * UP), ks)
            @test _ex_uploads(moving([1:10; 60:60; 290:300]), rv, roots, cam) == 3 * 6 + blocks
            # those between two that moved go with them while they are few: 32 squares are 384 vertices
            @test _ex_uploads(moving(1:2:299), rv, roots, cam) == 6 + blocks
            @test _ex_uploads(moving([5, 38]), rv, roots, cam) == 6 + blocks
            @test _ex_uploads(moving([5, 39]), rv, roots, cam) == 2 * 6 + blocks
            @test render_mobjects(roots, cam; rv) == render_mobjects(roots, cam)       # against a VM that saw none of it
            # shapes that are nobody's children are a run each, and go up together all the same
            loose = _ex_squares(300)
            alone = Mobject[loose...]
            Janim.draw_scene!(rv, alone, cam)
            own = _ex_uploads(() -> nothing, rv, alone, cam)
            @test own <= 2
            @test _ex_uploads(() -> shift!(loose, 0.1 * UP), rv, alone, cam) == 6 + own
            @test _ex_uploads(() -> foreach(k -> shift!(loose[k], 0.1 * UP), [1:10; 60:60; 290:300]), rv, alone, cam) == 3 * 6 + own
            @test render_mobjects(alone, cam; rv) == render_mobjects(Mobject[loose], cam)
            # more than what waits for the walk to end: 72 000 vertices
            many = _ex_squares(6000)
            @test render_mobjects(Mobject[many...], cam; rv) == render_mobjects(Mobject[many], cam)
            shift!(many, 0.1 * UP)
            @test render_mobjects(Mobject[many...], cam; rv) == render_mobjects(Mobject[many], cam)
            @test length(rv.varena.staged.point) <= Janim._STAGED_VERTICES
            # a run where nothing changed is looked at and left
            run = VMobject[squares.submobjects...]
            Janim._run_record!(rv, run, nothing)
            @test (@allocated Janim._run_record!(rv, run, nothing)) == 0
        finally
            Janim.close_render_vm!(rv)
        end
    end
end

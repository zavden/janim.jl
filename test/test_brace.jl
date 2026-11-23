# Brace, against ManimCE 0.22.
#
#   julia --project=. test/test_brace.jl
#
# Janim's Brace is CE's brace: the same SVG path (two curls, a tip, straight
# runs whose length follows `sharpness`), placed and stretched the way CE does
# it. The numbers below were printed by ManimCE 0.22.0 itself on 2026-11-22
# (`Brace(Square())`, `Brace(Square(), sharpness=1)`, a 0.3-wide `Line`,
# `Rectangle(width=10, height=1)` braced UP, `Square()` braced RIGHT and UL);
# they are the numbers of Janim.py's tests/test_brace.py.
#
# Janim draws quadratics, so every cubic of the path becomes two quadratics:
# CE's anchors all survive as anchors (plus one new anchor per cubic), and the
# brace is aligned on the extent of the path's own control points, which is
# CE's bounding box. CE's anchors were printed to 6 decimals and Janim's points
# are Float32 (spacing 1.2e-7 near 1.5): 1e-6 covers both. No GPU.

using Janim
using Test

const BRACE_ATOL = 1e-6

# CE 0.22.0: Brace(Square()).points[0::4] + the last anchor (25 cubics → 26 anchors)
const CE_SQUARE_DOWN = [
    (-0.993920, -1.200000), (-1.000000, -1.213110), (-1.000000, -1.220872), (-0.884650, -1.366372),
    (-0.111030, -1.366372), (-0.048730, -1.392732), (-0.005490, -1.470422), (0.000000, -1.472985),
    (0.005490, -1.470422), (0.048730, -1.392732), (0.111030, -1.366372), (0.884650, -1.366372),
    (1.000000, -1.220872), (1.000000, -1.213110), (0.993920, -1.200000), (0.988465, -1.202563),
    (0.945225, -1.280253), (0.882925, -1.306613), (0.109305, -1.306613), (0.000055, -1.432213),
    (-0.109195, -1.306613), (-0.882815, -1.306613), (-0.945115, -1.280253), (-0.988355, -1.202563),
    (-0.993810, -1.200000), (-0.993920, -1.200000),
]
# CE 0.22.0: get_tip() of each case
const CE_TIPS = Dict(
    "square_down" => (0.0, -1.472985),
    "square_right" => (1.472985, 0.0),
    "line_down" => (0.0, -0.472985),
    "rect_up" => (0.0, 0.972985),
    "square_ul" => (-1.334451, 1.334451),
)
const CE_DEPTH = 0.272985      # CE: Brace(...).height for a DOWN brace, whatever the width

brace_cases() = Dict(
    "square_down" => Brace(Square(), DOWN),
    "square_right" => Brace(Square(), RIGHT),
    "line_down" => Brace(Line(0.15 * LEFT, 0.15 * RIGHT; buff = 0.0), DOWN),
    "rect_up" => Brace(Rectangle(; width = 10, height = 1), UP),
    "square_ul" => Brace(Square(), UL),
)

brace_anchors(br) = br.points[1:2:end]

"For each target, the distance to the nearest of `points` (in the xy plane)."
nearest(points, targets) = [
    minimum(hypot(Float64(p[1]) - t[1], Float64(p[2]) - t[2]) for p in points)
    for t in targets
]

xy(p) = (Float64(p[1]), Float64(p[2]))

@testset "Brace is ManimCE's brace" begin
    @testset "every CE anchor is an anchor" begin
        @test maximum(nearest(brace_anchors(Brace(Square())), CE_SQUARE_DOWN)) < BRACE_ATOL
    end

    @testset "tips are CE's tips: $name" for (name, br) in sort!(collect(brace_cases()); by = first)
        @test all(isapprox.(xy(get_tip(br)), CE_TIPS[name]; atol = BRACE_ATOL))
    end

    @testset "directions point away from the mobject" begin
        cases = brace_cases()
        for (name, direction) in (("square_down", DOWN), ("square_right", RIGHT), ("rect_up", UP))
            @test isapprox(get_direction(cases[name]), direction; atol = 1e-5)
        end
    end

    @testset "the span is the mobject's and the depth is CE's" begin
        br = Brace(Rectangle(; width = 10, height = 1), UP; buff = 0.3)
        xs = [Float64(p[1]) for p in brace_anchors(br)]
        ys = [Float64(p[2]) for p in brace_anchors(br)]
        @test isapprox(minimum(xs), -5.0; atol = BRACE_ATOL)
        @test isapprox(maximum(xs), 5.0; atol = BRACE_ATOL)
        @test isapprox(minimum(ys), 0.5 + 0.3; atol = BRACE_ATOL)      # the open side sits buff away
        @test isapprox(get_tip(br)[2], 0.5 + 0.3 + CE_DEPTH; atol = BRACE_ATOL)
    end

    @testset "sharpness moves the curls, not the span" begin
        sharp = Brace(Square(); sharpness = 2)
        round_ = Brace(Square(); sharpness = 1)
        # CE 0.22.0, Brace(Square(), sharpness=1).points[12]: the end of the first curl
        @test maximum(nearest(brace_anchors(round_), [(-0.7693, -1.366372)])) < BRACE_ATOL
        @test maximum(nearest(brace_anchors(sharp), [(-0.884650, -1.366372)])) < BRACE_ATOL
        for br in (sharp, round_)
            @test all(isapprox.(xy(get_tip(br)), CE_TIPS["square_down"]; atol = BRACE_ATOL))
        end
    end

    @testset "a narrow span squeezes the whole path" begin
        br = Brace(Line(0.15 * LEFT, 0.15 * RIGHT; buff = 0.0), DOWN)
        xs = [Float64(p[1]) for p in brace_anchors(br)]
        @test isapprox(minimum(xs), -0.15; atol = BRACE_ATOL)
        @test isapprox(maximum(xs), 0.15; atol = BRACE_ATOL)
        # CE 0.22.0: the end of the first curl, squeezed with the rest
        @test maximum(nearest(brace_anchors(br), [(-0.0735688, -0.366372)])) < BRACE_ATOL
    end

    @testset "filled, with no outline" begin
        br = Brace(Square(); color = "#F4D57F")
        @test all(c -> c ≈ Janim._rgba("#F4D57F", 1.0), br.fill_rgba)
        @test all(iszero, br.stroke_width)
        outlined = Brace(Square(); stroke_width = 2.0)
        @test all(==(2.0f0), outlined.stroke_width)
    end

    @testset "a BraceLabel's label sits past the tip" begin
        group = BraceLabel(Square(), "side", RIGHT)
        br, label = group.submobjects
        @test get_left(label)[1] > get_tip(br)[1]
    end

    @testset "BraceBetweenPoints puts a left-to-right segment's brace below it" begin
        br = BraceBetweenPoints(2 * LEFT, 2 * RIGHT)
        @test all(isapprox.(xy(get_tip(br)), (0.0, -(0.2 + CE_DEPTH)); atol = BRACE_ATOL))
        lb = LineBrace(Line(2 * LEFT, 2 * RIGHT; buff = 0.0); buff = 0.1)
        @test isapprox(get_tip(lb)[2], -(0.1 + CE_DEPTH); atol = BRACE_ATOL)
    end

    @testset "the mobject is not moved" begin
        sq = rotate!(Square(), 0.3)
        before = copy(sq.points)
        Brace(sq, UL)
        @test sq.points == before
    end

    @testset "the point count and the tip index are constants of the path" begin
        # the template upright and unstretched, at runs from none to long: the
        # tip is the point nearest the bottom centre of the control box (CE's
        # `_tip_point_index`), and neither moves with the run
        for run in (0.0, 0.1, 1.0, 9.5)
            probe = VMobject(:Probe)
            box = [Inf, -Inf, Inf, -Inf]
            upright = function (x, y)
                box .= (min(box[1], x), max(box[2], x), min(box[3], -y), max(box[4], -y))
                return Point3f(x, -y, 0)
            end
            path = replace(Janim._BRACE_PATH, "{0}" => string(run), "{1}" => string(-run))
            Janim._path_data!(probe, path, upright)
            pts = probe.points
            cx = (box[1] + box[2]) / 2
            tip = argmin(i -> hypot(Float64(pts[i][1]) - cx, Float64(pts[i][2]) - box[3]), eachindex(pts))
            @test length(pts) == Janim._BRACE_NPOINTS
            @test tip == Janim._BRACE_TIP
        end
    end

    @testset "refusals" begin
        @test_throws ArgumentError Brace(Square(); thickness = 0.1)        # the old knobs are gone, loudly
        @test_throws ArgumentError Brace(Square(); tip_length = 0.2)
        @test_throws ArgumentError BraceLabel(Square(), "x"; thickness = 0.1)
        @test_throws ArgumentError Brace(Line(UP, DOWN; buff = 0.0), DOWN)  # nothing to span across
        @test_throws ArgumentError Brace(Square(); sharpness = 0)
        @test_throws ArgumentError Brace(Square(), ORIGIN)
        @test_throws ArgumentError BraceBetweenPoints(UP, UP)
        replaced = Brace(Square())
        become!(replaced, Circle())
        @test_throws ArgumentError get_tip(replaced)                       # no tip once the points are another shape's
    end
end

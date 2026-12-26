# `DashedVMobject(m; by_length = true)` cuts dashes of one arc length; without
# it, nothing moves.
#
#   julia --project=. test/test_dashed_by_length.jl
#
# `DashedVMobject` cuts the path by curve parameter, as ManimGL does: every
# curve gets the same share of the pattern whatever its length. A rounded
# rectangle is long sides and short corner pieces, so its corners got dots and
# its sides bars (dashes 0.031 to 0.760 long in the 4.2 × 1.6 one below).
# `by_length = true` cuts equal arc lengths with ManimCE's `equal_lengths`
# pattern: a closed path gets as many gaps as dashes and its seam falls on a
# gap, an open one starts and ends on a dash. The dashes are shared among the
# subpaths by length, so none straddles the jump between two of them.
#
# Janim.py's tests/test_dashed_by_length.py holds the same cases, and
# data/dashed_by_length.tsv the cuts it makes in four figures, digit by digit
# (data/dashed_by_length.py writes it). Only the testset marked (GPU) renders.

using Janim
using Test

path_length(m) = Janim.arc_length_table(m.points)[end]
card() = RoundedRectangle(width = 4.2, height = 1.6, corner_radius = 0.2)
two_circles() = append_vectorized_mobject!(shift!(Circle(radius = 1.5), 2 * LEFT), shift!(Circle(radius = 0.6), 2 * RIGHT))
graph() = FunctionGraph(x -> x^3 / 4; x_range = (-2, 2, 0.1))
pentagon() = scale!(RegularPolygon(5), 1.5)
const SHAPES = (card, pentagon, graph, Circle, () -> Line(2 * LEFT, 2 * RIGHT), Annulus, two_circles, Square)

dashes(m; kw...) = DashedVMobject(m; kw...).submobjects

"The cut as it was, for the control."
function old_dashes(m, n, ratio)
    period = 1.0 / n
    partial = Float64(ratio) * period
    ladder = 1.0 - period + partial
    return map(0:n-1) do k
        a = (k * period) / ladder
        pointwise_become_partial!(match_points!(VMobject(), m), m, a, min(a + partial, 1.0))
    end
end

"The points of a dash without its collapsed curves (before its start and after its end)."
function moving(dash)
    p = dash.points
    steps = findall(i -> p[i+1] != p[i], 1:length(p)-1)
    return p[sort!(union(steps, steps .+ 1))]
end
mean_of(f, points) = sum(f, points) / length(points)

@testset "dashes by length" begin

@testset "without by_length every dash keeps its bits" begin
    for make in SHAPES, (n, ratio) in ((15, 0.5), (30, 0.55), (1, 0.5), (7, 1.0))
        shape = make()
        new = dashes(shape; num_dashes = n, positive_space_ratio = ratio)
        @test [d.points for d in new] == [d.points for d in old_dashes(shape, n, ratio)]
        @test [d.points for d in dashes(shape; num_dashes = n, positive_space_ratio = ratio, by_length = false)] == [d.points for d in new]
    end
end

@testset "a rounded card gets dashes of one length" begin
    lengths = path_length.(dashes(card(); num_dashes = 30, by_length = true))
    @test length(lengths) == 30
    @test maximum(lengths) / minimum(lengths) < 1.001
    @test abs(sum(lengths) / 30 - 0.5 * path_length(card()) / 30) < 1e-3
end

@testset "every shape has equal dashes on each subpath" begin
    for make in SHAPES, (n, ratio) in ((30, 0.5), (12, 0.55), (5, 1.0))
        shape = make()
        lengths = path_length.(dashes(shape; num_dashes = n, positive_space_ratio = ratio, by_length = true))
        @test length(lengths) == n
        # one length per subpath: each gets a whole number of dashes (an Annulus of
        # radii 2 and 1 with 5 dashes gets 3 + 2, periods 4.19 and 3.14)
        subpaths = length(get_subpaths(shape))
        if subpaths == 1
            @test maximum(lengths) / minimum(lengths) < 1.002
        else
            @test length(unique(round.(lengths ./ maximum(lengths); digits = 3))) <= subpaths
        end
    end
end

@testset "a closed path ends on a gap and an open one on dashes" begin
    away(p, q) = sqrt(sum(abs2, p - q))
    for make in (card, Circle, Square, pentagon)
        shape = make()
        cut = dashes(shape; num_dashes = 20, by_length = true)
        @test away(get_start(cut[1]), get_start(shape)) < 1e-5
        # the last dash stops one gap (0.5 / 20 of the length) before the seam
        @test away(get_end(cut[end]), get_start(shape)) > 0.5 * path_length(shape) * 0.5 / 20
    end
    for make in (graph, () -> Line(2 * LEFT, 2 * RIGHT))
        shape = make()
        cut = dashes(shape; num_dashes = 20, by_length = true)
        @test away(get_start(cut[1]), get_start(shape)) < 1e-5
        @test away(get_end(cut[end]), get_end(shape)) < 1e-5
    end
end

@testset "the subpaths share the dashes by length, and none straddles two" begin
    for make in (Annulus, two_circles), dash in dashes(make(); num_dashes = 30, by_length = true)
        @test count(sp -> any(p -> maximum(abs, p - sp[1]) > 1e-6, sp), get_subpaths(dash)) == 1
    end
    # n · length / total each, rounded down, and those left over to the largest
    # remainders: radii 1.5 and 0.6 share 30 as 21 + 9 (21.43, 8.57), not 22 + 8;
    # an Annulus of radii 2 and 1 shares 5 as 3 + 2 (3.33, 1.67), not 4 + 1
    left = count(d -> mean_of(p -> p[1], moving(d)) < 0, dashes(two_circles(); num_dashes = 30, by_length = true))
    @test left == 21
    outer = count(d -> mean_of(p -> hypot(p[1], p[2]), moving(d)) > 1.5, dashes(Annulus(); num_dashes = 5, by_length = true))
    @test outer == 3
end

@testset "one dash, a full ratio, and a path without length" begin
    # one dash on an open path is its first half, as by curve parameter (CE's too)
    only_one = dashes(Line(2 * LEFT, 2 * RIGHT); num_dashes = 1, by_length = true)[1]
    @test get_start(only_one) ≈ 2 * LEFT && maximum(abs, get_end(only_one)) < 1e-6
    whole = dashes(card(); num_dashes = 12, positive_space_ratio = 1, by_length = true)
    @test abs(sum(path_length, whole) - path_length(card())) < 1e-4
    @test all(k -> maximum(abs, get_end(whole[k]) - get_start(whole[k+1])) < 1e-5, 1:11)
    point = set_points!(VMobject(), fill(Point3f(0, 0, 0), 3))
    @test [d.points for d in dashes(point; num_dashes = 4, by_length = true)] == [d.points for d in old_dashes(point, 4, 0.5)]
end

@testset "the tips stay clean" begin
    # a dash begins with collapsed curves (test_render_round.jl, 1): its normal and joints are finite
    for make in SHAPES, dash in dashes(make(); num_dashes = 30, by_length = true)
        normal = Janim.unit_normal_of(dash)
        @test all(isfinite, normal) && all(isfinite, Janim.joint_angles_of(dash, normal))
    end
end

@testset "the style is the shape's, or the keywords'" begin
    shape = set_stroke!(card(); color = RED, width = 7)
    @test all(d -> d.stroke_width[1] == 7 && d.stroke_rgba[1] == shape.stroke_rgba[1], dashes(shape; by_length = true))
    @test all(d -> d.stroke_width[1] == 2, dashes(shape; by_length = true, stroke_width = 2))
end

@testset "the same cuts as Janim.py, digit by digit" begin
    figures = Dict(
        "circle" => (Circle(radius = 1.3), 15),
        "rounded" => (RoundedRectangle(width = 4, height = 1.5, corner_radius = 0.4), 24),
        "line" => (Line(3 * LEFT, 3 * RIGHT), 7),
        "two" => (add_subpath!(set_points_as_corners!(VMobject(), [Point3f(0, 0, 0), Point3f(3, 0, 0), Point3f(3, 1, 0)]),
                               Circle(radius = 0.5).points), 13),
    )
    there = Dict(name => NTuple{2,Float64}[] for name in keys(figures))
    for line in readlines(joinpath(@__DIR__, "data", "dashed_by_length.tsv"))[2:end]
        name, start, stop = split(line, '\t')
        push!(there[name], (parse(Float64, start), parse(Float64, stop)))
    end
    for (name, (shape, n)) in figures
        @test Janim._dash_spans_by_length(shape, n, 0.5) == there[name]
    end
end

@testset "a dash by length renders as the piece cut off (GPU)" begin
    big = RoundedRectangle(width = 5, height = 3, corner_radius = 0.8)
    dash = dashes(big; num_dashes = 24, by_length = true)[4]
    set_fill!(set_stroke!(dash; color = WHITE, width = 40); opacity = 0)
    alone, p = copy(dash), dash.points
    steps = findall(i -> p[i+1] != p[i], 1:length(p)-1)
    set_points!(alone, p[2*((steps[1]-1)÷2)+1:2*((steps[end]-1)÷2)+3])
    frame(m) = render_mobjects(Mobject[m], Camera(width = 640, height = 360))
    reference = frame(alone)
    @test any(!iszero, reference)
    @test frame(dash) == reference
end

end

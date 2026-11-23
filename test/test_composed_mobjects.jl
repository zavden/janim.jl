# The composed mobjects of course 4.1.3: geometry measured on Manim, and behaviour.
#
# A port of Janim.py's tests/test_composed_mobjects.py, with its pinned
# numbers. Janim.py skips `Variable` and the labels of `SampleSpace` without
# LaTeX; here a string label is a `Tex` on the default route, which needs
# none, so nothing is skipped. Run it alone with
# `julia --project test/test_composed_mobjects.jl`.

using Janim
using Test

_norm(p) = sqrt(sum(abs2, Float64.(p)))
_digits(d::DecimalNumber) = join(only(get_keys(g)) for g in d.group.submobjects)
_same_colour(row, color) = isapprox(row, color_to_rgba(color); atol = 1e-6)

@testset "Composed mobjects" begin
    @testset "ExponentialValueTracker moves geometrically" begin
        tracker = ExponentialValueTracker(5)
        # ManimGL 1.7.2 reads e^5 here; Janim takes the argument as the value
        @test abs(get_value(tracker) - 5) < 1e-12
        first, second = ExponentialValueTracker(1), ExponentialValueTracker(100)
        middle = copy(first)
        interpolate!(middle, first, second, 0.5)
        @test abs(get_value(middle) - 10) < 1e-9
        increment_value!(tracker, 1)
        @test abs(get_value(tracker) - 6) < 1e-12
        @test abs(get_value(ExponentialValueTracker()) - 1) < 1e-15
        copied = become!(ExponentialValueTracker(3), ExponentialValueTracker(7))
        @test abs(get_value(copied) - 7) < 1e-12
        for bad in (0, -1)
            @test_throws ArgumentError ExponentialValueTracker(bad)
        end
        # animate interpolates the logarithm: halfway from 1 to 1000 is √1000
        growth = ExponentialValueTracker(1.0)
        animation = animate(growth, (set_value!, 1000.0); rate_func = linear)
        begin!(animation)
        interpolate!(animation, 0.5)
        @test abs(get_value(growth) - sqrt(1000)) < 1e-9
        finish!(animation)
        @test abs(get_value(growth) - 1000) < 1e-9
    end

    @testset "Disk3D is a flat disc of the radius" begin
        disk = Disk3D(; radius = 2.0)
        @test disk.resolution == (2, 100)
        # GL scales about the box's centre, which the 100 samples of v leave
        # 2.5e-4 off the origin (no sample at v = π); Janim does the same
        radii = [sqrt(Float64(p[1])^2 + Float64(p[2])^2) for p in disk.points]
        @test abs(maximum(radii) - 2.0) < 1e-3
        @test minimum(radii) < 1e-3
        @test maximum(abs(p[3]) for p in disk.points) == 0
        @test abs(get_width(disk) - 4.0) < 2e-3
        ring = Disk3D(; radius = 1.0, u_range = (0.5, 1.0))
        @test minimum(sqrt(Float64(p[1])^2 + Float64(p[2])^2) for p in ring.points) > 0.49
    end

    @testset "TangentialArc matches CE, measured" begin
        # CE 0.22 measured on itself (2026-10-26): the same endpoints to 1e-6
        line1 = Line(3 * LEFT, 3 * RIGHT)
        line2 = rotate!(Line(3 * UP, 3 * DOWN), 20 * DEGREES; about_point = ORIGIN)
        expected = Dict(
            (1, 1) => ((2.142222, 0.0), (0.732683, -2.01303), (0.913494, -0.639635)),
            (1, -1) => ((-0.359228, 0.98697), (1.050311, 0.0), (0.189947, 0.271272)),
            (-1, 1) => ((0.359228, -0.98697), (-1.050311, 0.0), (-0.189947, -0.271272)),
            (-1, -1) => ((-2.142222, 0.0), (-0.732683, 2.01303), (-0.913494, 0.639635)),
        )
        for corner in ((1, 1), (1, -1), (-1, 1), (-1, -1))
            start, stop, middle = expected[corner]
            arc = TangentialArc(line1, line2, 1.5; corner)
            @test arc isa ArcBetweenPoints
            @test abs(_norm(get_start(arc) - get_arc_center(arc)) - 1.5) < 1e-4
            @test isapprox(collect(get_start(arc)[1:2]), collect(start); atol = 2e-6)
            @test isapprox(collect(get_end(arc)[1:2]), collect(stop); atol = 2e-6)
            # CE's cubic and Janim's quadratics differ in the middle by 2e-4
            @test isapprox(collect(point_from_proportion(arc, 0.5)[1:2]), collect(middle);
                           atol = 1e-3)
        end
    end

    @testset "TangentialArc, CE's unit test" begin
        line1 = Line(LEFT, RIGHT)
        line2 = rotate!(Line(DOWN, UP), 45 * DEGREES; about_point = ORIGIN)
        arc = TangentialArc(line1, line2, 1.0)
        @test abs(_norm(get_start(arc) - get_arc_center(arc)) - 1.0) < 1e-4
        # tangent: both ends sit on the lines, at the same distance from the corner
        start, stop = Float64.(get_start(arc)), Float64.(get_end(arc))
        @test abs(start[2] + start[1]) < 1e-6 || abs(start[2]) < 1e-6
        @test abs(_norm(start) - _norm(stop)) < 1e-6
    end

    @testset "ArcPolygonFromArcs is one closed path" begin
        a, b, c = Point3f(-1, 0, 0), Point3f(1, 0, 0), Point3f(0, sqrt(3), 0)
        arcs = [ArcBetweenPoints(p, q; angle = PI / 3) for (p, q) in ((a, b), (b, c), (c, a))]
        polygon = ArcPolygonFromArcs(arcs...; fill_opacity = 1.0)
        @test all(x === y for (x, y) in zip(polygon.submobjects, arcs))
        @test length(polygon.submobjects) == 3
        @test get_num_curves(polygon) == sum(get_num_curves, arcs)
        @test isapprox(polygon.points[1], polygon.points[end]; atol = 1e-6)
        @test length(get_subpaths(polygon)) == 1
    end

    @testset "ArcPolygonFromArcs closes gaps with CE's pieces" begin
        first = Arc(; angle = PI / 2)
        second = shift!(Arc(; angle = PI / 2), 3 * RIGHT)
        polygon = ArcPolygonFromArcs(first, second)
        gaps = [trunc(Int, get_num_curves(arc) * _norm(get_start(next) - get_end(arc)) /
                           get_arc_length(arc)) + 1
                for (arc, next) in ((first, second), (second, first))]
        @test get_num_curves(polygon) == get_num_curves(first) + get_num_curves(second) + sum(gaps)
        @test length(get_subpaths(polygon)) == 1
        @test_throws ArgumentError ArcPolygonFromArcs(first, Line(LEFT, RIGHT))
        @test_throws ArgumentError ArcPolygonFromArcs()
    end

    @testset "Variable follows its tracker" begin
        variable = Variable(0.5, "x"; num_decimal_places = 3)
        @test variable.tracker isa ValueTracker
        @test variable.value isa DecimalNumber
        @test _digits(variable.value) == "0.500"
        @test variable.group.submobjects == Mobject[variable.label, variable.value]
        @test get_left(variable.value)[1] > get_right(variable.label)[1]
        set_value!(variable.tracker, 2.25)
        update!(variable, 0)
        @test _digits(variable.value) == "2.250"
        counter = Variable(3, TextMobject("n"); var_type = IntegerMobject)
        @test get_value(counter.value) isa Int
        @test _digits(counter.value) == "3"
        set_value!(counter.tracker, 10.4)
        update!(counter, 0)
        @test _digits(counter.value) == "10"
        @test_throws ArgumentError Variable(1, "y"; var_type = Float64)
        # a copy draws its own glyphs and follows the same tracker
        twin = copy(variable)
        @test twin.tracker === variable.tracker
        @test twin.value !== variable.value
        @test twin.group.submobjects == Mobject[twin.label, twin.value]
        set_value!(variable.tracker, 7.5)
        update!(twin, 0)
        @test _digits(twin.value) == "7.500"
        # it lays out as its group
        shift!(variable, RIGHT)
        @test get_center(variable) == get_center(variable.group)
    end

    @testset "AnimatedBoundary cycles through its colours" begin
        circle = Circle()
        boundary = AnimatedBoundary(circle; cycle_rate = 1.0)
        growing, fading = boundary[1], boundary[2]
        @test length(boundary) == 2
        @test growing.fill_rgba[1][4] == 0
        dt = 1 / 10
        for _ in 1:5                               # t = 0.5: half drawn, first colour
            update!(boundary, dt)
        end
        @test _same_colour(growing.stroke_rgba[1], BLUE_D)
        @test growing.stroke_width[1] == 3
        for _ in 1:10                              # t = 1.5: the second cycle runs backwards
            update!(boundary, dt)
        end
        @test _same_colour(growing.stroke_rgba[1], BLUE_B)
        @test _same_colour(fading.stroke_rgba[1], BLUE_D)
        @test 0 < fading.stroke_width[1] < 3
        reference = copy(circle)
        pointwise_become_partial!(reference, circle, 1 - smooth(0.5), 1)
        # the update at t = 1.5 used total_time 1.4: compare the point count only
        @test length(growing.points) == length(reference.points)
        @test circle.stroke_width[1] == Janim.DEFAULT_STROKE_WIDTH   # never touched
        @test_throws ArgumentError AnimatedBoundary(circle; colors = [])
    end

    @testset "SampleSpace divisions" begin
        space = SampleSpace(; width = 3, height = 3)
        divide_horizontally!(space, [0.3])
        heights = [get_height(part) for part in space.horizontal_parts]
        @test isapprox(heights, [0.9, 2.1]; atol = 1e-5)
        @test isapprox(get_top(space.horizontal_parts[1]), get_top(space); atol = 1e-5)
        @test space[2] === space.horizontal_parts[2]
        @test space[1] isa SampleSpace
        other = SampleSpace(; width = 4, height = 2)
        divide_vertically!(other, [0.25, 0.25])
        widths = [get_width(part) for part in other.vertical_parts]
        @test isapprox(widths, [1.0, 1.0, 2.0]; atol = 1e-5)
        @test isapprox(get_left(other.vertical_parts[1]), get_left(other); atol = 1e-5)
        @test complete_p_list([0.5, 0.5]) == [0.5, 0.5]
        @test complete_p_list(0.25) == [0.25, 0.75]
        @test_throws ArgumentError get_side_braces_and_labels(SampleSpace(), ["a"])
        # a part is a sample space too, and divides again
        divide_vertically!(space[1], [0.5])
        @test length(space[1].vertical_parts) == 2
    end

    @testset "SampleSpace labels" begin
        space = SampleSpace()
        divide_horizontally!(space, [0.3])
        braces, labels = get_side_braces_and_labels(space, ["P(A)", "P(B)"])
        @test length(braces) == 2 && length(labels) == 2
        @test all(get_right(brace)[1] < get_left(space)[1] for brace in braces)
        add_braces_and_labels!(space)
        @test any(c -> c === braces, space.group.submobjects)
        add_title!(space, "a long title for a small space")
        @test get_width(space.title) <= get_width(space) + 1e-5
        # the copy names its own children
        twin = copy(space)
        @test twin.horizontal_parts !== space.horizontal_parts
        @test any(c -> c === twin.horizontal_parts, twin.group.submobjects)
        @test any(c -> c === twin.title, twin.group.submobjects)
    end
end

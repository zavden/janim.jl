# Coordinate systems, paths, point clouds and numbers: the round that follows
# Janim.py's fix-manimgl branch for them.
#
# Each testset names the Janim.py commit it follows and what Janim.jl did
# before; the numbers measured on ManimGL 1.7 come from those commits.
# Janim.py's tests/test_coordinate_systems.py, test_dot_cloud.py,
# test_path_point_count.py and test_numbers.py hold the same cases.
#
# Nothing here opens the GPU.

using Janim
using Test

# ── plot! over the graph's own domain (Janim.py 482dad0) ────────────────

@testset "plot! re-samples a graph over its own x range" begin
    ax = Axes((-5.0, 5.0, 1.0), (-1.0, 20.0, 1.0); width = 10.0, height = 6.0)
    span(g) = (p2c(ax, get_points(g)[1])[1], p2c(ax, get_points(g)[end])[1])
    # Janim.jl laid the new samples from -5 to 5, the axis's ends
    graph = plot(ax, x -> x * x; x_range = (1.0, 4.0))
    plot!(graph, ax, x -> 0.5 * x * x)
    @test all(isapprox.(span(graph), (1.0, 4.0); atol = 1e-6))
    @test isapprox(p2c(ax, get_points(graph)[end])[2], 8.0; atol = 1e-5)
    # the explicit range gives the same points
    other = plot(ax, x -> x * x; x_range = (1.0, 4.0))
    plot!(other, ax, x -> 0.5 * x * x; x_range = (1.0, 4.0))
    @test get_points(graph) == get_points(other)
    # an explicit range still wins
    plot!(graph, ax, x -> x; x_range = (-2.0, 3.0))
    @test all(isapprox.(span(graph), (-2.0, 3.0); atol = 1e-6))
    # a path made by hand keeps its own x span too (GL keeps every point's x)
    bare = VMobject()
    set_points_as_corners!(bare, [c2p(ax, x, 0.0) for x in (0.0, 1.0, 2.0)])
    plot!(bare, ax, x -> 1.0)
    @test all(isapprox.(span(bare), (0.0, 2.0); atol = 1e-6))
    # on moved axes the domain is still the graph's
    moved = Axes((-4.0, 4.0, 1.0), (-2.0, 2.0, 1.0); width = 7.0, height = 3.0)
    shift!(moved, Point3f(0.7, -0.4, 0))
    rotate!(moved, 0.3)
    g = plot(moved, sin; x_range = (-2.0, 1.5))
    plot!(g, moved, cos)
    @test isapprox(p2c(moved, get_points(g)[1])[1], -2.0; atol = 1e-5)
    @test isapprox(p2c(moved, get_points(g)[end])[1], 1.5; atol = 1e-5)
    @test isapprox(p2c(moved, get_points(g)[end])[2], cos(1.5); atol = 1e-5)
end

# ── a path's point count, and points as rows of (x, y, z) ───────────────
#    (Janim.py 1573017 and 27cfa43)

function _refused(f, needle)
    try
        f()
    catch error
        error isa ArgumentError || return "$(typeof(error)): $(sprint(showerror, error))"
        return occursin(needle, sprint(showerror, error)) ? true : sprint(showerror, error)
    end
    return "accepted"
end

@testset "a path refuses an even point count where it is set" begin
    four = [Point3f(0, 0, 0), Point3f(1, 0, 0), Point3f(2, 0, 0), Point3f(2, 1, 0)]
    @test _refused(() -> set_points!(VMobject(), four), "2k + 1") === true
    @test _refused(() -> set_points!(VMobject(), four[1:2]), "2k + 1") === true
    @test _refused(() -> append_points!(Line(), [Point3f(3, 0, 0)]), "2k + 1") === true
    # two pieces stacked with their junction twice: 3 + 3 points
    stacked = [get_points(Line()); get_points(Line(RIGHT, 3RIGHT))]
    @test _refused(() -> set_points!(VMobject(), stacked), "get_points(piece)[2:end]") === true
    # a refused call changes nothing
    line = Line()
    before = copy(get_points(line))
    @test _refused(() -> append_points!(line, [Point3f(3, 0, 0)]), "2k + 1") === true
    @test get_points(line) == before && length(line.stroke_rgba) == 3
    # odd and empty counts pass; the junction kept once passes
    for count in (0, 1, 3, 5, 9)
        @test get_num_points(set_points!(VMobject(), zeros(Point3f, count))) == count
    end
    @test get_num_points(append_points!(Line(), [Point3f(2, 1, 0), Point3f(3, 0, 0)])) == 5
    joined = [get_points(Line()); get_points(Line(RIGHT, 3RIGHT))[2:end]]
    @test get_num_points(set_points!(VMobject(), joined)) == 5
    # a point cloud is not a path: any count
    @test get_num_points(DotCloud(zeros(Point3f, 4))) == 4
    # ShowCreation(by_length = true) counts the curves the renderer counts
    sq = get_points(Square())
    @test Janim.arc_length_table([sq; [sq[end] + Point3f(0.5, 0.5, 0)]]) ==
          Janim.arc_length_table(sq)
    @test length(Janim.arc_length_table(Point3f[])) == 1
    @test length(Janim.arc_length_table([Point3f(0, 0, 0)])) == 1
end

@testset "point entries read rows of (x, y, z) and refuse 2-D points" begin
    corners = [Point3f(0, 0, 0), Point3f(1, 0, 0), Point3f(1, 1, 0)]
    mesh = Sphere(; resolution = (3, 2))
    xy = [0.0 0.0; 1.0 0.0; 1.0 1.0]
    for (name, call) in (
            "set_points_as_corners! (matrix)" => () -> set_points_as_corners!(VMobject(), xy),
            "set_points_as_corners! (2-tuples)" => () -> set_points_as_corners!(VMobject(), [(0, 0), (1, 0), (1, 1)]),
            "set_points! (flat of 4)" => () -> set_points!(VMobject(), [0.0, 0.0, 1.0, 0.0]),
            "append_points! (2-tuples)" => () -> append_points!(Line(), [(2, 0), (3, 0)]),
            "add_subpath! (matrix)" => () -> add_subpath!(Line(), zeros(6, 2)),
            "set_anchors_and_handles!" => () -> set_anchors_and_handles!(VMobject(), xy, zeros(2, 2)),
            "Surface set_points!" => () -> set_points!(mesh, zeros(length(get_points(mesh)), 2)),
        )
        @test (name, _refused(call, "(x, y, z)")) == (name, true)
    end
    # a flat list, a matrix of rows, one bare point and rows of whole points still read
    flat = set_points_as_corners!(VMobject(), [0, 0, 0, 1, 0, 0, 1, 1, 0])
    @test get_points(flat)[1:2:end] == corners
    rows = set_points_as_corners!(VMobject(), [0.0 0 0; 1 0 0; 1 1 0])
    @test get_points(rows)[1:2:end] == corners
    @test get_points(set_points!(VMobject(), Point3f(1, 2, 0))) == [Point3f(1, 2, 0)]
    @test get_points(set_points!(VMobject(), (1.0, 2.0, 0.0))) == [Point3f(1, 2, 0)]
    pairs = Float32[0 0 0 1 0 0; 1 1 0 0 1 0]
    @test get_num_points(set_points_as_corners!(VMobject(), pairs)) == 7
    @test get_num_points(append_points!(Line(), [(2, 0, 0), (3, 0, 0)])) == 5
    # the points of a mesh keep their count rule
    pts = copy(get_points(mesh))
    @test get_points(set_points!(mesh, [(p[1], p[2], p[3]) for p in pts])) == pts
end

# ── a NumberPlane answers as an Axes; fields take one (Janim.py ef850be, 46bdcfa)

_rotation(c) = (-c[2], c[1])
_family_points(m) = [copy(get_points(s)) for s in get_family(m) if s isa VMobject]
_family_strokes(m) = [copy(s.stroke_rgba) for s in get_family(m) if s isa VMobject]

@testset "StreamLines and VectorField take a NumberPlane" begin
    # Janim.jl raised FieldError: type NumberPlane has no field `x_axis`
    plane = NumberPlane((-3.0, 3.0, 1.0), (-2.0, 2.0, 1.0); width = 7.0, height = 4.5)
    shift!(plane, Point3f(0.3, -0.2, 0))
    lines = StreamLines(_rotation, plane; solution_time = 0.6, dt = 0.1)
    through_axes = StreamLines(_rotation, plane.axes; solution_time = 0.6, dt = 0.1)
    @test length(lines.group.submobjects) == length(through_axes.group.submobjects) > 0
    @test _family_points(lines) == _family_points(through_axes)
    @test _family_strokes(lines) == _family_strokes(through_axes)
    for max_vect_len in (nothing, 0.8)
        field = VectorField(_rotation, plane; max_vect_len)
        other = VectorField(_rotation, plane.axes; max_vect_len)
        @test _family_points(field) == _family_points(other)
        @test [copy(s.stroke_width) for s in get_family(field) if s isa VMobject] ==
              [copy(s.stroke_width) for s in get_family(other) if s isa VMobject]
    end
    # a ThreeDAxes answers get_x_axis too, which the fields read
    @test get_x_axis(ThreeDAxes()) isa NumberLine
end

@testset "a NumberPlane answers the Axes API" begin
    plane = NumberPlane((-4.0, 4.0, 1.0), (-3.0, 3.0, 1.0); width = 10.0, height = 6.0)
    shift!(plane, Point3f(0.4, -0.3, 0))
    @test get_x_unit_size(plane) == 1.25 && get_y_unit_size(plane) == 1.0
    @test get_x_unit_size(plane.axes) == 1.25
    @test get_x_axis(plane) === plane.axes.x_axis && get_y_axis(plane) === plane.axes.y_axis
    parabola(x) = 0.25 * x * x - 1.0
    graph = plot(plane, parabola; x_range = (-3.0, 3.0), color = BLUE)
    @test get_points(graph) == get_points(plot(plane.axes, parabola; x_range = (-3.0, 3.0)))
    @test get_points(get_area(plane, parabola, -1.0, 2.0)) ==
          get_points(get_area(plane.axes, parabola, -1.0, 2.0))
    @test get_points(get_v_line(plane, 1.0, 2.0)) == get_points(get_v_line(plane.axes, 1.0, 2.0))
    @test get_points(get_h_line(plane, 1.0, 2.0)) == get_points(get_h_line(plane.axes, 1.0, 2.0))
    curve(t) = (cos(t), sin(t))
    @test get_points(get_parametric_curve(plane, curve; t_range = (0, 1, 0.25))) ==
          get_points(get_parametric_curve(plane.axes, curve; t_range = (0, 1, 0.25)))
    @test get_center(get_graph_label(plane, graph, "f")) ==
          get_center(get_graph_label(plane.axes, graph, "f"))
    plot!(graph, plane, x -> -parabola(x))
    @test all(isapprox.(p2c(plane, get_points(graph)[end]), (3.0, -1.25); atol = 1e-5))
    # a copy answers with its own axes
    twin = copy(plane)
    shift!(twin, Point3f(1.0, 0.5, 0))
    @test get_x_axis(twin) === twin.axes.x_axis && get_x_axis(twin) !== get_x_axis(plane)
    @test number_to_point(get_x_axis(twin), 0.0) ≈
          number_to_point(get_x_axis(plane), 0.0) + Point3f(1.0, 0.5, 0)
end

function _moved_axes()
    ax = Axes((-3.0, 5.0, 1.0), (-2.0, 4.0, 0.5); width = 7.3, height = 5.1)
    rotate!(ax, 0.3)
    scale!(ax, 1.7)
    shift!(ax, Point3f(0.37, -1.21, 0))
    return ax
end

@testset "the coordinate maps take arrays, each element the scalar call" begin
    # Janim.jl: c2p(ax, xs, ys) was a MethodError (broadcasting worked)
    xs = collect(range(-4.0, 6.0; length = 41))
    ys = collect(range(5.0, -3.0; length = 41)) .^ 3 ./ 25.0
    ax = _moved_axes()
    points = c2p(ax, xs, ys)
    @test points isa Vector{Point3f} && length(points) == 41
    @test points == [c2p(ax, x, y) for (x, y) in zip(xs, ys)]
    back_x, back_y = p2c(ax, points)
    @test back_x == [p2c(ax, p)[1] for p in points]
    @test back_y == [p2c(ax, p)[2] for p in points]
    @test length(c2p(ax, xs, 0.0)) == 41 && length(c2p(ax, 1.0, ys[1:4])) == 4
    # an n×3 matrix is read by rows; a vector of 3-tuples too
    matrix = [p[k] for p in points[1:5], k in 1:3]
    @test p2c(ax, matrix)[1] == back_x[1:5]
    @test p2c(ax, [Tuple(p) for p in points[1:5]])[2] == back_y[1:5]
    # a number line: an array of any shape gives points of that shape, and back
    line = NumberLine((-2.0, 7.0, 1.0); width = 8.3)
    rotate!(line, -0.7)
    grid = n2p(line, reshape(xs[1:40], 5, 8))
    @test size(grid) == (5, 8) && vec(grid) == [n2p(line, x) for x in xs[1:40]]
    @test size(p2n(line, grid)) == (5, 8)
    @test vec(p2n(line, grid)) == [p2n(line, p) for p in vec(grid)]
    # three axes, which had no p2c at all
    three = ThreeDAxes()
    rotate!(three, 0.4; axis = Point3f(1, 1, 0))
    zs = cos.(xs)
    cube = c2p(three, xs, ys, zs)
    @test cube == [c2p(three, x, y, z) for (x, y, z) in zip(xs, ys, zs)]
    @test all(isapprox.(p2c(three, c2p(three, 1.0, -2.0, 0.5)), (1.0, -2.0, 0.5); atol = 1e-5))
    @test all(k -> p2c(three, cube)[k] == [p2c(three, p)[k] for p in cube], 1:3)
    # a plane: complex numbers in, points out, and back
    plane = NumberPlane((-4.0, 4.0, 1.0), (-3.0, 3.0, 1.0))
    shift!(plane, Point3f(0.1, 0.2, 0))
    numbers = xs .+ im .* ys
    on_plane = n2p(plane, numbers)
    @test on_plane == [n2p(plane, z) for z in numbers]
    @test n2p(plane, 2) == n2p(plane, 2 + 0im)
    back = p2n(plane, on_plane)
    @test eltype(back) == ComplexF64 && back == [p2n(plane, p) for p in on_plane]
    # the scalar forms keep their bits
    @test p2c(ax, Point3f(1, 2, 0)) isa Tuple{Float64,Float64}
end

@testset "array points need three components" begin
    ax = _moved_axes()
    @test _refused(() -> p2c(ax, zeros(4, 2)), "(x, y, z)") === true
    @test _refused(() -> p2c(ax, [[0.0, 1.0]]), "(x, y, z)") === true
    @test _refused(() -> p2n(ax.x_axis, [(0.0, 1.0)]), "(x, y, z)") === true
end

# ── coordinate labels and the ComplexPlane (Janim.py 46bdcfa, b39ab56) ──

_glyphs(d) = d.group.submobjects

@testset "coordinate labels sit where ManimGL puts them" begin
    # GL 1.7.2, NumberPlane((-3, 3, 1), (-2, 2, 1)).add_coordinate_labels():
    # -3..3 on x and -2..2 on y without 0, each down-left of its point,
    # SMALL_BUFF away (GL's "-1" on x: top at -0.100, right edge at -1.100)
    plane = NumberPlane((-3.0, 3.0, 1.0), (-2.0, 2.0, 1.0))
    labels = add_coordinate_labels!(plane)
    @test labels isa VGroup && length(labels.submobjects) == 2
    xs, ys = labels.submobjects
    @test [get_value(l) for l in xs.submobjects] == [-3.0, -2.0, -1.0, 1.0, 2.0, 3.0]
    @test [get_value(l) for l in ys.submobjects] == [-2.0, -1.0, 1.0, 2.0]
    family = get_family(plane)
    for (group, axis) in ((xs, get_x_axis(plane)), (ys, get_y_axis(plane)))
        for label in group.submobjects
            corner = get_corner(label, UR)
            @test all(isapprox.(corner[1:2], n2p(axis, get_value(label))[1:2] .- 0.1; atol = 1e-5))
            @test all(g -> any(m -> m === g, family), _glyphs(label))
        end
    end
    # an Axes keeps its own config: under the x ticks and left of the y
    # ticks, 0.25 away, the digits (not the minus sign) under the tick
    ax = Axes((-3.0, 3.0, 1.0), (-2.0, 2.0, 1.0))
    x_labels, y_labels = add_coordinate_labels!(ax).submobjects
    minus_one = x_labels.submobjects[3]
    @test get_value(minus_one) == -1.0 && length(_glyphs(minus_one)) == 2
    @test isapprox(get_top(minus_one)[2], -0.25; atol = 1e-5)
    @test abs(get_center(_glyphs(minus_one)[2])[1] + 1.0) < abs(get_center(minus_one)[1] + 1.0)
    @test isapprox(get_right(y_labels.submobjects[1])[1], -0.25; atol = 1e-5)
    # the numbers join the axes, so a copy carries them
    @test length(get_family(copy(ax))) == length(get_family(ax))
    # add_numbers! on one line, with GL's defaults (its ticks, its exclusions)
    line = NumberLine((-2.0, 2.0, 1.0); numbers_to_exclude = [0.0])
    @test [get_value(n) for n in add_numbers!(line).submobjects] == [-2.0, -1.0, 1.0, 2.0]
end

@testset "a ComplexPlane is GL's subtype, labelled with complex numbers" begin
    # Janim.jl: ComplexPlane was NumberPlane itself (an alias)
    @test ComplexPlane !== NumberPlane && ComplexPlane <: NumberPlane
    plane = ComplexPlane((-2.0, 2.0, 1.0), (-2.0, 2.0, 1.0))
    @test plane isa NumberPlane && plane isa ComplexPlane && !(NumberPlane() isa ComplexPlane)
    @test get_unit_size(plane) == 1.0
    @test copy(plane) isa ComplexPlane
    # GL 1.7.2: the default numbers are [-1, 0, 1, 2, -1j, 1j, 2j]
    @test get_default_coordinate_values(plane) == [-1, 0, 1, 2, -1im, 1im, 2im]
    @test get_default_coordinate_values(plane; skip_first = false)[1] == -2
    labels = add_coordinate_labels!(plane)
    @test any(m -> m === labels, plane.group.submobjects) && length(labels.submobjects) == 7
    # "-1" "0" "1" "2" "-i" "i" "2i": a 1 before the unit is dropped
    @test [length(_glyphs(l)) for l in labels.submobjects] == [2, 1, 1, 1, 2, 1, 2]
    # every label, "i" and "-i" included, has its upper-right corner 0.1
    # left of and below its point (GL 1.7: "i" right edge -0.100 top +0.900,
    # "-i" right edge -0.100 top -1.100)
    for (label, z) in zip(labels.submobjects, get_default_coordinate_values(plane))
        @test all(isapprox.(get_corner(label, UR)[1:2], n2p(plane, z)[1:2] .- 0.1; atol = 1e-5))
    end
    # it is still a plane: the Axes API and the fields
    @test plot(plane, x -> x) isa VMobject
end

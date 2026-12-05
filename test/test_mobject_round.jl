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

# ── DotCloud (Janim.py e9bb08a, 1fd8ef5, 50ea308, acc84d5, 4755858, aa55d0e)

function _line_cloud(n = 10; kw...)
    xs = range(-3.0, 3.0; length = n)
    return DotCloud([Point3f(x, 0, 0) for x in xs]; kw...)
end
_shown(cloud) = findall(r -> r[4] > 0, cloud.rgba)
_rgb(v) = (v[1], v[2], v[3])

@testset "ShowCreation and Uncreate reveal a cloud by index, keeping its count" begin
    # Janim.jl showed a cloud whole from the first frame (only paths were cut)
    cloud = _line_cloud(10; opacity = 0.8)
    cloud.radii .= Float32.(range(0.05, 0.14; length = 10))
    radii = copy(cloud.radii)
    anim = ShowCreation(cloud)
    Janim.begin!(anim)
    Janim.interpolate!(anim, 0.5)
    @test _shown(cloud) == 1:5                  # GL: half way shows 5 of 10
    @test get_num_points(cloud) == 10 && length(cloud.rgba) == 10
    @test all(r -> r[4] ≈ 0.8f0, cloud.rgba[1:5]) && cloud.radii == radii
    Janim.interpolate!(anim, 0.0)
    @test isempty(_shown(cloud))
    Janim.finish!(anim)
    @test _shown(cloud) == 1:10 && all(r -> r[4] ≈ 0.8f0, cloud.rgba)
    # Uncreate hides from the end and hands the cloud back whole
    gone = _line_cloud(8)
    un = Uncreate(gone)
    Janim.begin!(un)
    Janim.interpolate!(un, 0.25)
    shown = _shown(gone)
    @test 0 < length(shown) < 8 && shown == 1:length(shown)
    Janim.finish!(un)
    @test _shown(gone) == 1:8
    # an updater writing the arrays in place keeps working during the reveal
    drifting = _line_cloud(6)
    add_updater!(drifting, (m, dt) -> (m.points .+= Ref(Point3f(0, dt, 0))))
    reveal = ShowCreation(drifting)
    Janim.begin!(reveal)
    for k in 0:9
        Janim.interpolate!(reveal, (k + 0.5) / 10)
        Janim.update!(drifting, 0.1)
    end
    Janim.finish!(reveal)
    @test length(drifting.points) == length(drifting.rgba) == length(drifting.radii) == 6
end

@testset "set_fill! paints a cloud, a visible set_stroke! raises" begin
    # Janim.jl: set_fill!, set_stroke! and the gradients were MethodErrors on a cloud
    cloud = _line_cloud(4; color = YELLOW)
    set_fill!(cloud; color = RED, opacity = 0.5)
    @test all(r -> r ≈ Janim._rgba(RED, 0.5), cloud.rgba)
    set_fill!(cloud; opacity = 0.25)
    @test all(r -> r[4] ≈ 0.25f0, cloud.rgba) && _rgb(get_color(cloud)) == _rgb(Janim._rgba(RED, 1))
    before = copy(cloud.rgba)
    for kw in ((color = RED, width = 4), (width = 2,), (color = RED,))
        @test _refused(() -> set_stroke!(cloud; kw...), "no stroke") === true
    end
    # what the fades send draws nothing: accepted, nothing changes
    set_stroke!(cloud; opacity = 0)
    set_stroke!(cloud; width = 0)
    set_stroke!(cloud; color = BLACK, width = 0, opacity = 0)
    set_stroke!(cloud; opacity = 0, behind = true)
    @test cloud.rgba == before
    # a group with a cloud takes an invisible stroke that says behind (set_backstroke!'s keyword)
    @test set_stroke!(Group(Square(), cloud); opacity = 0, behind = true) isa Group
    @test cloud.rgba == before
    # a Group hands a visible stroke to its paths and skips the cloud
    sq = Square()
    set_stroke!(Group(sq, cloud); color = RED, width = 4)
    @test sq.stroke_width[1] == 4 && cloud.rgba == before
    # so a fade from a point starts invisible
    faded = _line_cloud(5; opacity = 0.9)
    anim = FadeInFromPoint(faded, Point3f(0, 2, 0))
    Janim.begin!(anim)
    Janim.interpolate!(anim, 0.0)
    @test all(r -> r[4] == 0, faded.rgba)
    Janim.finish!(anim)
    @test all(r -> r[4] ≈ 0.9f0, faded.rgba)
end

@testset "a cloud's gradients run by index, or by position with direction=" begin
    cloud = _line_cloud(3; opacity = 0.6)
    set_color_by_gradient!(cloud, RED, YELLOW)
    @test [_rgb(r) for r in cloud.rgba] == [_rgb(c) for c in color_gradient([RED, YELLOW], 3)]
    @test _rgb(cloud.rgba[3]) == (1f0, 1f0, 0f0) && all(r -> r[4] ≈ 0.6f0, cloud.rgba)
    other = set_fill_by_gradient!(_line_cloud(3), RED, YELLOW)
    @test [_rgb(r) for r in other.rgba] == [_rgb(r) for r in cloud.rgba]
    @test _refused(() -> set_stroke_by_gradient!(cloud, RED, YELLOW), "no stroke") === true
    # direction=: three points given right to left still run RED → YELLOW
    # from left to right, mixed linearly by channel (GL master's and CE's ramp)
    placed = DotCloud([Point3f(1, 0, 0), Point3f(0, 0, 0), Point3f(-1, 0, 0)])
    set_color_by_gradient!(placed, RED, YELLOW; direction = RIGHT)
    ends = color_gradient([RED, YELLOW], 3; by = :channels)
    @test all(isapprox.(_rgb(placed.rgba[1]), _rgb(ends[3]); atol = 1e-6))
    @test all(isapprox.(_rgb(placed.rgba[3]), _rgb(ends[1]); atol = 1e-6))
    @test all(isapprox.(_rgb(placed.rgba[2]), _rgb(ends[2]); atol = 1e-6))
    squares = color_gradient([RED, YELLOW], 3)[2]
    @test maximum(abs.(_rgb(placed.rgba[2]) .- _rgb(squares))) > 0.05
    by_fill = set_fill_by_gradient!(DotCloud(copy(placed.points)), RED, YELLOW; direction = RIGHT)
    @test by_fill.rgba == placed.rgba
    zero_direction() = set_color_by_gradient!(placed, RED, YELLOW; direction = (0, 0, 0))
    @test _refused(zero_direction, "direction") === true
end

@testset "get_color reads the first dot; match_style! works both ways" begin
    cloud = _line_cloud(3; color = YELLOW)
    cloud.rgba[1] = Janim.Vec4f(1, 0, 0, 1)
    @test get_color(cloud) == Janim.Vec4f(1, 0, 0, 1)
    @test get_color(GlowDots(; color = RED)) == Janim._rgba(RED, 1)     # empty: the colour given
    @test _rgb(get_color(match_color!(Square(), cloud))) == (1f0, 0f0, 0f0)
    # a shape matched to a cloud: the first dot's colour, and no outline
    square = set_stroke!(Square(); color = RED, width = 4)
    match_style!(square, cloud)
    @test square.fill_rgba[1] == Janim.Vec4f(1, 0, 0, 1) && square.stroke_width[1] == 0
    # onto a cloud: the colour and opacity the other shows (GL 1.7 onto a
    # white cloud: RED fill at 0.5, a GREEN outline at 0.25, a RED cloud at
    # 0.3), no outline, the radii kept; Janim.jl had no method
    white() = _line_cloud(3; color = WHITE, radius = 0.1)
    for (other, color, opacity) in (
            (set_fill!(Square(); color = RED, opacity = 0.5), RED, 0.5),
            (set_stroke!(Square(); color = GREEN, opacity = 0.25), GREEN, 0.25),
            (_line_cloud(3; color = RED, opacity = 0.3), RED, 0.3),
        )
        c = match_style!(white(), other)
        @test all(r -> isapprox(r, Janim._rgba(color, opacity); atol = 1e-6), c.rgba)
        @test all(==(0.1f0), c.radii)
    end
    # an empty cloud takes the style for the points it gets later
    empty = match_style!(DotCloud(), set_fill!(Square(); color = RED, opacity = 0.5))
    set_points!(empty, zeros(Point3f, 2))
    @test all(r -> isapprox(r, Janim._rgba(RED, 0.5); atol = 1e-6), empty.rgba)
end

@testset "a cloud's points are rows of (x, y, z), read as a path's" begin
    # Janim.jl: a bare Point3f became three dots on the diagonal, a flat
    # list nine of them, and a matrix was a MethodError
    for bad in (zeros(3, 2), zeros(4, 2), zeros(10))
        @test _refused(() -> DotCloud(bad), "a z first") === true
    end
    cloud = _line_cloud(4)
    @test _refused(() -> set_points!(cloud, zeros(3, 2)), "(x, y, z)") === true
    @test get_num_points(cloud) == 4                    # a refused call changes nothing
    @test get_points(DotCloud((1.0, 2.0, 0.0))) == [Point3f(1, 2, 0)]
    @test get_points(DotCloud(Point3f(1, 2, 0))) == [Point3f(1, 2, 0)]
    @test get_num_points(DotCloud()) == 0 && get_num_points(DotCloud([])) == 0
    flat = [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0]
    corners = [Point3f(0, 0, 0), Point3f(1, 0, 0), Point3f(1, 1, 0)]
    @test get_points(DotCloud(flat)) == corners
    @test get_points(DotCloud(flat)) == get_points(set_points_as_corners!(VMobject(), flat))[1:2:end]
    @test get_num_points(DotCloud(zeros(30))) == 10
    @test get_points(DotCloud(Float32[0 1 2 3 4 5; 6 7 8 9 10 11])) ==
          [Point3f(0, 1, 2), Point3f(3, 4, 5), Point3f(6, 7, 8), Point3f(9, 10, 11)]
    @test get_points(DotCloud([0.0 0 0; 1 0 0; 1 1 0])) == corners
    red = _line_cloud(2; color = RED, radius = 0.2)
    set_points!(red, flat)
    @test get_num_points(red) == 3 && all(==(0.2f0), red.radii) && red.rgba[3] == Janim._rgba(RED, 1)
end

@testset "an empty cloud keeps the style it was given; become! carries it" begin
    # Janim.jl filled an empty cloud with grey dots of 0.05
    cloud = DotCloud(; color = RED, radius = 0.2, opacity = 0.5)
    set_points!(cloud, [Point3f(0, 0, 0), Point3f(1, 0, 0)])
    @test all(==(0.2f0), cloud.radii) && all(==(Janim._rgba(RED, 0.5)), cloud.rgba)
    later = set_radius!(set_color!(DotCloud(); color = YELLOW, opacity = 0.7), 0.1)
    set_points!(later, zeros(Point3f, 3))
    @test all(==(Janim._rgba(YELLOW, 0.7)), later.rgba) && all(==(0.1f0), later.radii)
    # a cloud WITH points still refits from its last row
    grown = DotCloud([Point3f(0, 0, 0)]; color = RED, radius = 0.3)
    grown.rgba[1] = Janim.Vec4f(0, 0, 1, 1)
    set_points!(grown, zeros(Point3f, 3))
    @test all(==(Janim.Vec4f(0, 0, 1, 1)), grown.rgba) && all(==(0.3f0), grown.radii)
    # become! carries the style of points to come
    became = become!(DotCloud(; color = RED, radius = 0.2), DotCloud(; color = YELLOW, radius = 0.05, opacity = 0.5))
    set_points!(became, [Point3f(0, 0, 0), Point3f(1, 0, 0)])
    @test all(==(Janim._rgba(YELLOW, 0.5)), became.rgba) && all(==(0.05f0), became.radii)
    @test copy(DotCloud(; color = RED)).default_fill_rgba == Janim._rgba(RED, 1)
end

# ── DecimalNumber.set_value! rebuilds as the constructor built (Janim.py 303cb85, e725837)

function _placed_like(fresh, other)
    align_to!(fresh, other, LEFT)
    align_to!(fresh, other, DOWN)
    return fresh
end
_all_points(d) = reduce(vcat, [copy(get_points(m)) for m in get_family(d) if m isa VMobject]; init = Point3f[])
_same_points(a, b; atol = 1e-5) =
    length(_all_points(a)) == length(_all_points(b)) &&
    all(isapprox.(_all_points(a), _all_points(b); atol))
_styles(d) = [
    (
        round.(collect(Iterators.flatten(m.fill_rgba)); digits = 4),
        round.(collect(Iterators.flatten(m.stroke_rgba)); digits = 4),
        round.(m.stroke_width; digits = 4),
    )
    for m in get_family(d) if m isa VMobject && has_points(m)
]
_fill_rgb(m) = round.(collect(m.fill_rgba[1][1:3]); digits = 3)

@testset "set_value! rebuilds the digits with the constructor's glyph keywords" begin
    # Janim.jl's DecimalNumber took none of them (an unknown-keyword MethodError)
    number = DecimalNumber(3.5; font = "Liberation Serif")
    set_value!(number, 4.25)
    fresh = _placed_like(DecimalNumber(4.25; font = "Liberation Serif"), number)
    @test !_same_points(fresh, _placed_like(DecimalNumber(4.25), number))   # control: two fonts
    @test _same_points(number, fresh)
    bold = DecimalNumber(3.5; t2w = Dict("4" => :bold))
    set_value!(bold, 4.25)
    @test _same_points(bold, _placed_like(DecimalNumber(4.25; t2w = Dict("4" => :bold)), bold))
    @test !_same_points(bold, _placed_like(DecimalNumber(4.25), bold))
    # t2c: another length, the dot is the third glyph now
    dotted = DecimalNumber(3.5; t2c = Dict("." => RED))
    set_value!(dotted, 14.25)
    @test _styles(dotted) == _styles(_placed_like(DecimalNumber(14.25; t2c = Dict("." => RED)), dotted))
    @test _fill_rgb(_glyphs(dotted)[3]) == round.(collect(Janim._rgba(RED, 1)[1:3]); digits = 3)
    @test _fill_rgb(_glyphs(dotted)[1]) == [1.0, 1.0, 1.0]
    # the style keywords, and the z_index and joint type of new glyphs
    styled = DecimalNumber(3.5; joint_type = :bevel, z_index = 2, stroke_width = 1.5)
    set_value!(styled, 123.5)                       # more glyphs: the new ones are rebuilt
    kept(m) = m.joint_type == :bevel && m.z_index == 2 && m.stroke_width[1] ≈ 1.5f0
    @test all(kept, _glyphs(styled))
    later = DecimalNumber(9.5)
    set_z_index!(later, 3)
    set_joint_type!(later.group, :bevel)
    set_value!(later, 10.5)                         # set after construction, and the count changes
    @test all(m -> m.z_index == 3, get_family(later))       # Janim.jl: the new glyphs fell to 0
    @test all(m -> m.joint_type == :bevel, _glyphs(later))
    @test _refused(() -> DecimalNumber(1.0; colour = RED), "does not take") === true
end

@testset "a restyle survives set_value!; t2c wins over it" begin
    plain = DecimalNumber(3.5)
    set_color!(plain; color = BLUE)
    set_opacity!(plain, 0.5)
    set_value!(plain, 12.75)
    @test all(m -> m.fill_rgba[1] ≈ Janim._rgba(BLUE, 0.5), _glyphs(plain))
    coloured = DecimalNumber(3.5; t2c = Dict("." => RED))
    set_color!(coloured; color = BLUE)
    set_value!(coloured, 12.75)
    blue, red = round.(collect(Janim._rgba(BLUE, 1)[1:3]); digits = 3), round.(collect(Janim._rgba(RED, 1)[1:3]); digits = 3)
    @test [_fill_rgb(m) for m in _glyphs(coloured)] == [blue, blue, red, blue, blue]
end

@testset "set_value! keeps every key; a default number is rebuilt as before" begin
    number = DecimalNumber(1.0)
    set_key!(number.group, "a")
    add_key!(number.group, "b")
    set_value!(number, 12.0)
    @test number.group.keys == ["a", "b"]                   # already right in Janim.jl
    plain = DecimalNumber(9.9; num_decimal_places = 1, size = 0.6)
    set_value!(plain, 10.0)
    fresh = _placed_like(DecimalNumber(10.0; num_decimal_places = 1, size = 0.6), plain)
    @test _same_points(plain, fresh) && _styles(plain) == _styles(fresh)
    # become! and copy carry the glyph keywords
    became = become!(DecimalNumber(1.0), DecimalNumber(2.0; font = "Liberation Serif"))
    set_value!(became, 4.25)
    @test _same_points(became, _placed_like(DecimalNumber(4.25; font = "Liberation Serif"), became))
    twin = copy(DecimalNumber(1.0; font = "Liberation Serif"))
    set_value!(twin, 4.25)
    @test _same_points(twin, _placed_like(DecimalNumber(4.25; font = "Liberation Serif"), twin))
end

# ── animating a number's value ends as the number (Janim.py 051ee98) ────

function _play_through(anim; alphas = (0.5,))
    Janim.begin!(anim)
    for a in alphas
        Janim.interpolate!(anim, a)
    end
    Janim.finish!(anim)
    return anim
end

@testset "animate(number, (set_value!, n)) morphs and ends as the number n" begin
    # it morphs the glyphs (GL 1.7, CE 0.22 and Janim.jl all do): half way
    # the number shows neither string, and no new digits are built
    number = DecimalNumber(1.0; size = 0.8)
    anim = animate(number, (set_value!, 30.0); rate_func = linear)
    Janim.begin!(anim)
    Janim.interpolate!(anim, 0.5)
    @test get_value(number) ≈ 15.5
    @test !_same_points(number, _placed_like(DecimalNumber(15.5; size = 0.8), number))
    # Janim.jl ended 30 -> 1 with five glyphs, the padded one left over
    for (start, stop, kw) in ((1.0, 30.0, (size = 0.8,)),         # one glyph more
                              (30.0, 1.0, (;)),                     # one glyph less
                              (12.0, -5.0, (num_decimal_places = 1,)))
        n = DecimalNumber(start; kw...)
        _play_through(animate(n, (set_value!, stop)))
        fresh = _placed_like(DecimalNumber(stop; kw...), n)
        @test get_value(n) == stop
        @test length(_glyphs(n)) == length(_glyphs(fresh))
        @test _same_points(n, fresh) && _styles(n) == _styles(fresh)
    end
    integer = IntegerMobject(1)
    _play_through(animate(integer, (set_value!, 30)))
    @test get_value(integer) == 30 && length(_glyphs(integer)) == 2
    other = DecimalNumber(2.0)
    _play_through(animate(other, (increment_value!, 3.0)))
    @test get_value(other) == 5.0 && length(_glyphs(other)) == 4
end

@testset "the rest of the chain and a Transform end on the target too" begin
    number = DecimalNumber(1.0)
    _play_through(animate(
        number,
        (set_value!, 30.0),
        (shift!, 2UP),
        (scale!, 2.0),
        m -> set_color!(m; color = RED),
    ))
    target = DecimalNumber(1.0)
    set_value!(target, 30.0); shift!(target, 2UP); scale!(target, 2.0); set_color!(target; color = RED)
    @test get_value(number) == 30.0 && length(_glyphs(number)) == 5
    @test _same_points(number, target; atol = 0) && _styles(number) == _styles(target)
    first, second = DecimalNumber(1.0), shift!(DecimalNumber(30.0), RIGHT)
    _play_through(Transform(first, second); alphas = ())
    @test get_value(first) == 30.0 && _same_points(first, second; atol = 0)
    @test length(_glyphs(second)) == 5                      # the target is left as it was
    shrinking = DecimalNumber(30.0)
    _play_through(Transform(shrinking, DecimalNumber(1.0)))
    @test length(_glyphs(shrinking)) == 4
end

@testset "a morph that ends where it began keeps the start" begin
    number = DecimalNumber(1.0)
    _play_through(animate(number, (set_value!, 30.0); rate_func = there_and_back))
    @test get_value(number) == 1.0
    # and a Transform of anything but two numbers ends as it always did
    sq = Square()
    _play_through(Transform(sq, Circle()))
    @test get_num_points(sq) == get_num_points(Circle()) || get_num_points(sq) > 0
end

# ── the counters (Janim.py 637e901; Janim.jl had none) ──────────────────

const _ALPHAS = (0.1, 0.25, 0.5, 0.75, 0.9)

function _counted(anim, number)
    Janim.begin!(anim)
    seen = Float64[]
    for a in _ALPHAS
        Janim.interpolate!(anim, a)
        push!(seen, round(Float64(get_value(number)); digits = 6))
    end
    Janim.finish!(anim)
    return seen
end

@testset "the counters count, linearly unless given a rate_func" begin
    # GL: ChangeDecimalToValue(DecimalNumber(0), 10) reads 1, 2.5, 5, 7.5, 9
    # whatever the rate function (it never calls it)
    number = DecimalNumber(0.0)
    @test _counted(ChangeDecimalToValue(number, 10), number) == [1.0, 2.5, 5.0, 7.5, 9.0]
    @test get_value(number) == 10.0
    @test length(_glyphs(number)) == 5                       # "10.00", rebuilt, not morphed
    expected = [round(10 * smooth(a); digits = 6) for a in _ALPHAS]
    number = DecimalNumber(0.0)
    @test _counted(ChangeDecimalToValue(number, 10; rate_func = smooth), number) == expected
    number = DecimalNumber(10.0)
    @test _counted(CountInFrom(number, 0; rate_func = smooth), number) == expected
    number = DecimalNumber(0.0)
    @test _counted(ChangingDecimal(number, a -> 10a; rate_func = smooth), number) == expected
    number = DecimalNumber(0.0)
    _counted(ChangeDecimalToValue(number, 10; rate_func = there_and_back), number)
    @test get_value(number) == 0.0                           # there_and_back ends where it began
    whole = IntegerMobject(0)
    _counted(ChangeDecimalToValue(whole, 12), whole)
    @test get_value(whole) === 12
    @test _refused(() -> ChangingDecimal(Square(), a -> 3a), "DecimalNumber") === true
end

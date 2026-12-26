# Names a scene needs that Janim.py, ManimGL or ManimCE have and Janim.jl did
# not: telling a mobject that its points were written by hand, reordering
# children, reading the style back, counting frames, repeatable random numbers,
# Riemann sums and the point of a graph above an x, tips on axes, ranges by
# name, `interp`, the area and the inside of an outline, and meshes from their
# own vertices.
#
#   julia --project=. test/test_scene_names.jl
#
# data/names.tsv holds the values of numpy.interp and of Janim.py's hash01 and
# get_riemann_rectangles (data/names.py writes it). The figures of the Riemann
# rectangles measured on ManimGL are Janim.py's tests/test_coordinate_systems.py.
# Only the testset marked (GPU) opens a device.

using Janim
using LinearAlgebra: norm, normalize
using Test

near(a, b; atol = 1e-6) = all(abs.(Float64.(collect(a)) .- Float64.(collect(b))) .<= atol)
rows_of(what) = [String.(split(line, '\t'))[2:end] for line in readlines(joinpath(@__DIR__, "data", "names.tsv")) if startswith(line, what * "\t")]

@testset "names of a scene" begin

@testset "note_changed_data!: points written by hand" begin
    line = Polyline(ORIGIN, RIGHT, 2 * RIGHT)
    group = VGroup(line, Dot(5 * UP))
    outer = Group(group)
    @test get_width(line) == 2 && near(get_right(outer), (2, 2.5, 0); atol = 0.1)
    for i in eachindex(line.points)
        line.points[i] *= 3f0
    end
    @test get_width(line) == 2                       # what it remembered
    @test note_changed_data!(line) === line
    @test get_width(line) == 6 && get_width(group) ≈ 6.08          # the dot reaches 0.08 to the left
    # the subpath cuts too: a path of two pieces turned by hand into one
    two = VMobject()
    set_points_as_corners!(two, [ORIGIN, RIGHT, 2 * RIGHT])
    @test length(get_subpaths(two)) == 1
    two.points[4] = two.points[3]                    # the handle on its first anchor: a jump
    note_changed_data!(two)
    @test length(get_subpaths(two)) == 2
    # a mesh has no box of its own: the group above hears of it
    ball = Sphere(; resolution = (9, 5))
    holder = VGroup(Square(side_length = 0.1), ball)
    @test get_width(holder) ≈ 2
    ball.points .*= 2f0
    note_changed_data!(ball)
    @test get_width(holder) ≈ 4
    number = DecimalNumber(3.5)
    @test note_changed_data!(number) === number
end

@testset "the list of children" begin
    a, b, c, d = Square(), Circle(), Triangle(), Dot()
    group = VGroup(a, b, c)
    parent = VGroup(group)
    @test length(get_family(parent)) == 5
    @test set_submobjects!(group, [c, a, d, a]) === group
    @test group.submobjects == [c, a, d]                       # in that order, once each
    @test get_family(parent) == [parent, group, c, a, d]       # and the families above know
    @test isempty(b.parents) && d.parents == [group]
    @test replace_submobject!(group, 2, b).submobjects == [c, b, d] && isempty(a.parents)
    @test insert_submobject!(group, 1, a).submobjects == [a, c, b, d]
    @test insert_submobject!(group, 5, Star())[5] isa Star
    @test_throws BoundsError replace_submobject!(group, 6, Dot())
    @test_throws BoundsError insert_submobject!(group, 7, Dot())
    # a cycle is refused with nothing moved
    before = copy(group.submobjects)
    @test_throws ArgumentError set_submobjects!(group, [a, parent])
    @test group.submobjects == before && a.parents == [group]
    # a Group holds anything
    mixed = Group(a, ValueTracker(1.0))
    @test set_submobjects!(mixed, reverse(mixed.submobjects)).submobjects[2] === a
    @test get_family(mixed)[end] === a
end

@testset "reading the style back" begin
    s = set_stroke!(set_fill!(Square(); color = RED, opacity = 0.25); color = "#00FF00", width = 7, opacity = 0.5)
    @test color_to_hex(get_fill_color(s)) == RED && get_fill_opacity(s) == 0.25
    @test color_to_hex(get_stroke_color(s)) == "#00FF00" && get_stroke_opacity(s) == 0.5 && get_stroke_width(s) == 7
    # a colour read back is a colour to paint with
    @test color_to_hex(get_fill_color(set_fill!(Circle(); color = get_fill_color(s), opacity = 1))) == RED
    # the first point's, along a gradient; the factory style, without points
    @test color_to_hex(get_stroke_color(set_stroke!(Line(); color = [BLUE, RED]))) == BLUE
    @test get_stroke_width(VMobject(; stroke_width = 9)) == 9 && get_fill_opacity(VMobject()) == 0
    # a text, a formula, a group: what they draw
    @test color_to_hex(get_fill_color(TextMobject("a"; color = RED))) == RED && get_fill_opacity(TextMobject("a")) == 1
    @test color_to_hex(get_fill_color(Tex("x"; color = BLUE))) == BLUE && get_stroke_width(Tex("x")) == 0
    @test get_stroke_width(VGroup(VGroup(), s)) == 7
    @test color_to_hex(get_fill_color(DecimalNumber(2; color = RED))) == RED
    @test get_stroke_width(NumberLine((0, 1, 1); stroke_width = 3)) == 3
    # a cloud's fill is its dots', and it has no outline
    cloud = DotCloud([ORIGIN, RIGHT]; color = RED, opacity = 0.5)
    @test color_to_hex(get_fill_color(cloud)) == RED && get_fill_opacity(cloud) == 0.5
    @test get_stroke_width(cloud) == 0 && get_stroke_opacity(cloud) == 0
end

@testset "hash01 and interp, digit by digit" begin
    for (keys, value) in rows_of("hash01")
        @test hash01(parse.(Int, split(keys))...) === parse(Float64, value)
    end
    @test hash01(1) == hash01(1, 0) == hash01(1, 0, 0) && 0 <= hash01(5) < 1
    xs, ys = (-1.0, 0.0, 0.3, 2.0, 2.5, 7.0), (4.0, -1.0, 0.25, 0.25, 9.0, 1 / 3)
    questions = [(parse(Float64, x), parse(Float64, value)) for (x, value) in rows_of("interp")]
    @test length(questions) == 15
    @test all(((x, value),) -> interp(x, xs, ys) === value, questions)
    @test interp(first.(questions), collect(xs), collect(ys)) == last.(questions)
    @test interp(1, [0, 2], [Point3f(0, 0, 0), Point3f(4, 2, 0)]) ≈ [2, 1, 0]
    @test interp(3, [1], [5]) === 5.0 && isnan(interp(NaN, [0, 1], [2, 3]))
    @test_throws ArgumentError interp(0.5, [0, 1], [1])
    @test_throws ArgumentError interp(0.5, Float64[], Float64[])
end

@testset "ranges by name, as ManimCE writes them" begin
    same(a, b) = [x.points for x in get_family(a) if x isa VMobject] == [x.points for x in get_family(b) if x isa VMobject]
    xr, yr, zr = (-3, 5, 1), (0, 2, 0.5), (-1, 1, 1)
    @test same(Axes(xr, yr; width = 6), Axes(; x_range = xr, y_range = yr, width = 6))
    @test same(Axes(xr, (-4, 4, 1)), Axes(; x_range = xr))
    @test same(Axes(xr, yr), Axes(xr; y_range = yr))
    @test same(NumberPlane(xr, yr), NumberPlane(; x_range = xr, y_range = yr))
    @test ComplexPlane(; x_range = xr, y_range = yr) isa ComplexPlane
    @test same(ThreeDAxes(xr, yr, zr), ThreeDAxes(; x_range = xr, y_range = yr, z_range = zr))
    @test same(NumberLine(xr), NumberLine(; x_range = xr))
    @test get_tick_range(UnitInterval(; x_range = (0, 1, 0.5))) == [0, 0.5, 1]
    @test_throws ArgumentError Axes(xr; x_range = xr)
end

@testset "a tip on an axis" begin
    plain, tipped = NumberLine((-2, 7, 1); width = 8.3), NumberLine((-2, 7, 1); width = 8.3, include_tip = true)
    # the point of the head is where the line ended, the line stops at its base
    @test near(tipped.tip.points[1], get_end(plain.axis)) && near(get_end(tipped.axis), get_end(plain.axis) - 0.25 * RIGHT)
    @test near((get_width(tipped.tip), get_height(tipped.tip)), (0.25, 0.25))
    # the map is the same one, also once the line has been moved about
    for move! in (identity, m -> rotate!(m, -0.7; about_point = ORIGIN), m -> shift!(m, Point3f(0.2, 0.9, 0)),
                  m -> scale!(m, 1.7; about_point = ORIGIN))
        move!(plain), move!(tipped)
        @test all(x -> near(n2p(plain, x), n2p(tipped, x); atol = 1e-5), -2:0.5:7)
        @test all(x -> abs(p2n(tipped, n2p(tipped, x)) - x) < 1e-5, -2:0.5:7)
        @test get_unit_size(plain) ≈ get_unit_size(tipped) && near(get_vector(plain), get_vector(tipped); atol = 1e-5)
    end
    # no tick and no number under the head
    @test get_tick_range(plain) == -2:7 && get_tick_range(tipped) == -2:6
    @test length(tipped.ticks) == 9 && length(plain.ticks) == 10
    @test length(NumberLine((0, 3, 1); include_numbers = true, include_tip = true).labels) == 3
    @test length(NumberLine((0, 3.5, 1); include_tip = true).ticks) == 4           # x_max is no tick here
    big = NumberLine((0, 3, 1); include_tip = true, tip_config = (width = 0.1, length = 0.4), color = RED)
    @test near((get_width(big.tip), get_height(big.tip)), (0.4, 0.1)) && color_to_hex(get_fill_color(big.tip)) == RED
    # the axes take the keyword, and a copy keeps a map of its own
    ax = Axes((-1, 4, 1), (-1, 2, 1); include_tip = true)
    reference = Axes((-1, 4, 1), (-1, 2, 1))
    centred = c2p(reference, 0, 0) - c2p(ax, 0, 0)
    @test near(c2p(ax, 4, 2) + centred, c2p(reference, 4, 2); atol = 1e-5)
    twin = shift!(copy(ax), 2 * RIGHT)
    @test near(c2p(twin, 4, 2), c2p(ax, 4, 2) + 2 * RIGHT; atol = 1e-5) && twin.x_axis.tip !== ax.x_axis.tip
    @test Axes((-1, 4, 1), (-1, 2, 1); x_axis_config = (include_tip = true,)).y_axis.tip === nothing
    # a plane keeps the line of its grid at the end of the range
    grid(pl) = length(pl.background_lines)
    @test grid(NumberPlane((-2, 2, 1), (-1, 1, 1); include_tip = true)) == grid(NumberPlane((-2, 2, 1), (-1, 1, 1)))
end

@testset "the point of a graph above x" begin
    ax = shift!(Axes((-4, 4, 1), (-2, 2, 1); width = 7, height = 3), Point3f(0.7, -0.4, 0))
    graph = plot(ax, sin; x_range = (-3, 3))
    for x in (-3, -1.234, 0, 0.7, 2.99, 3)
        @test near(i2gp(ax, x, sin), c2p(ax, x, sin(x)))
        @test near(i2gp(ax, x, graph), c2p(ax, x, sin(x)); atol = 5e-4)       # on the drawn line, between samples
        @test abs(p2c(ax, i2gp(ax, x, graph))[1] - x) < 1e-5
    end
    @test_throws ArgumentError i2gp(ax, 3.2, graph)
    @test_throws ArgumentError i2gp(ax, 0, VMobject())
    # wherever the pair goes, and on a curve that is not a polyline
    both = VGroup(ax.group, graph)
    rotate!(scale!(both, 1.4), 0.6)
    @test near(i2gp(ax, 1.5, graph), c2p(ax, 1.5, sin(1.5)); atol = 1e-3)
    arch = VMobject()
    start_new_path!(arch, c2p(ax, 0, 0))
    add_quadratic_bezier_to!(arch, c2p(ax, 1, 2), c2p(ax, 3, 0))              # x = 2t + t², y = 4t(1 − t)
    t = 0.4
    @test near(i2gp(ax, 2t + t^2, arch), c2p(ax, 2t + t^2, 4t * (1 - t)); atol = 1e-5)
    # a discontinuity: each side on its own piece
    broken = plot(ax, x -> x < 0 ? -1.0 : 1.0; discontinuities = [0.0])
    @test near(p2c(ax, i2gp(ax, -1, broken)), (-1, -1); atol = 1e-5) && near(p2c(ax, i2gp(ax, 1, broken)), (1, 1); atol = 1e-5)
    @test near(p2c(ax, i2gp(ax, 0, broken)), (0, 1); atol = 1e-5)
    @test_throws ArgumentError i2gp(ax, -0.01, broken)          # in the jump between them there is no graph
    # a plane answers as its axes
    plane = NumberPlane((-2, 2, 1), (-2, 2, 1))
    @test i2gp(plane, 1.5, x -> x / 2) == c2p(plane, 1.5, 0.75) && input_to_graph_point === i2gp
end

@testset "the lines from an axis to a point" begin
    ax = shift!(Axes((-4, 4, 1), (-2, 2, 1); width = 7, height = 3), Point3f(0.7, -0.4, 0))
    p = c2p(ax, 2, 1.5)
    v, h = get_v_line(ax, p), get_h_line(ax, p)
    # a dashed line ends with its last dash, a hair before the point: Janim.py's numbers
    @test near(get_start(v), c2p(ax, 2, 0); atol = 1e-5) && near(get_end(v), (2.45, 0.72296196, 0); atol = 1e-6)
    @test near(get_start(h), c2p(ax, 0, 1.5); atol = 1e-5) && near(get_end(h), (2.4486113, 0.725, 0); atol = 1e-6)
    @test Janim.tag(v) === :DashedLine && get_stroke_width(v) == 2 && color_to_hex(get_stroke_color(v)) == GREY_A
    solid = get_v_line(ax, p; line_func = Line, color = RED, stroke_width = 5)
    @test solid isa Line && get_stroke_width(solid) == 5 && color_to_hex(get_stroke_color(solid)) == RED
    @test near(get_start(solid), c2p(ax, 2, 0); atol = 1e-5) && near(get_end(solid), p; atol = 1e-5)
    # the coordinates' form, as it was
    @test get_v_line(ax, 2, 1.5) isa Line && near(get_end(get_v_line(ax, 2, 1.5)), p)
    @test color_to_hex(get_stroke_color(get_h_line(ax, 2, 1.5))) == GREY_B
end

@testset "Riemann rectangles" begin
    box(r) = (get_left(r)[1], get_bottom(r)[2], get_right(r)[1], get_top(r)[2])
    # f(x) = x − 1 on these axes: the bottoms and tops measured on ManimGL 1.7.2.
    # A positive one stands on the axis, a negative one hangs from it.
    ax = Axes((-1, 5, 1), (-3, 5, 1); width = 6, height = 8)
    graph = plot(ax, x -> x - 1; x_range = (0, 4))
    rects = get_riemann_rectangles(ax, graph; x_range = (0, 4), dx = 1)
    measured = [(-2, -1), (-1, -1), (-1, 0), (-1, 1)]
    @test length(rects) == 4 && all(near(box(r)[[2, 4]], m; atol = 1e-5) for (r, m) in zip(rects, measured))
    @test rects["negative"].submobjects == rects[1:2].submobjects && rects["positive"].submobjects == rects[3:4].submobjects
    # Janim.py's rectangles, for the three samples, of the graph and of the function
    ax = shift!(Axes((-4, 4, 1), (-2, 2, 1); width = 7, height = 3), Point3f(0.7, -0.4, 0))
    graph = plot(ax, sin; x_range = (-3, 3))
    there = [(split(name), parse.(Float64, values)) for (name, values...) in rows_of("riemann")]
    @test length(there) == 24
    for sample in ("left", "right", "center"), (of, atol) in ((sin, 1e-5), (graph, 5e-4))
        rects = get_riemann_rectangles(ax, of; x_range = (-3, 3), dx = 0.75, input_sample_type = sample)
        @test all(near(box(rects[parse(Int, n)]), values; atol) for ((kind, n), values) in there if kind == sample)
        @test length(rects) == 8
    end
    # the defaults: the graph's own ends and the axis's step; the whole axis for a function
    @test length(get_riemann_rectangles(ax, graph)) == 6 && length(get_riemann_rectangles(ax, sin)) == 8
    @test length(get_riemann_rectangles(ax, graph; dx = 0.5)) == 12
    @test length(get_riemann_rectangles(ax, sin; x_range = (0, 1, 0.25))) == 4
    @test length(get_riemann_rectangles(ax, sin; x_range = (0, 1), dx = 0.3)) == 4       # the last one passes the end, as in GL
    # colours: a ramp, the negative ones apart unless asked otherwise, the outline behind the fill
    hex(r) = color_to_hex(get_fill_color(r))
    rects = get_riemann_rectangles(ax, x -> 1; colors = (BLUE, YELLOW))
    @test hex(rects[1]) == BLUE && hex(rects[8]) == YELLOW && hex(rects[4]) ∉ (BLUE, YELLOW)
    @test all(r -> r.stroke_behind && get_stroke_width(r) == 1, rects)
    below = get_riemann_rectangles(ax, x -> -1; negative_color = PURPLE, stroke_background = false, stroke_width = 0)
    @test all(r -> hex(r) == PURPLE && !r.stroke_behind, below)
    @test hex(get_riemann_rectangles(ax, x -> -1; show_signed_area = false)[1]) == BLUE
    # on turned axes they turn with them
    turned = rotate!(Axes((0, 4, 1), (0, 4, 1)), PI / 2)
    tall = get_riemann_rectangles(turned, x -> 2; dx = 1)
    @test near((get_width(tall[1]), get_height(tall[1])), (2, 1); atol = 1e-5)
    @test_throws ArgumentError get_riemann_rectangles(ax, sin; input_sample_type = :middle)
    @test_throws ArgumentError get_riemann_rectangles(ax, sin; dx = 0)
    @test get_riemann_rectangles(NumberPlane((-2, 2, 1), (-2, 2, 1)), sin) isa VGroup
end

@testset "what an outline encloses" begin
    # flatten: on the curve, closed where it was, no more than the tolerance away
    circle = Circle(radius = 2)
    loop = only(flatten(circle))
    @test loop[1] ≈ loop[end] && all(p -> abs(norm(p) - 2) < 2e-3, loop)
    middle(line) = [(line[i] + line[i+1]) / 2 for i in 1:length(line)-1]
    @test all(p -> abs(norm(p) - 2) < 2e-3, middle(loop))
    @test length(only(flatten(circle; tolerance = 1e-5))) > 5 * length(loop)
    @test only(flatten(Square())) == [UR, UL, DL, DR, UR]
    @test length(flatten(Annulus())) == 2 && length(flatten(VGroup(Square(), Circle()))) == 2 && isempty(flatten(VGroup()))
    # a partial path: its collapsed curves add nothing
    half = pointwise_become_partial!(VMobject(), Line(LEFT, RIGHT), 0, 0.5)
    square = pointwise_become_partial!(VMobject(), Square(side_length = 2), 0, 0.3)
    @test only(flatten(half)) ≈ [LEFT, ORIGIN] && length(only(flatten(square))) == 3
    @test_throws ArgumentError flatten(circle; tolerance = 0)

    # signed_area: counterclockwise positive, holes subtract, an open path closed by its chord
    @test signed_area(Square(side_length = 3)) ≈ 9 && signed_area(reverse_points!(Square(side_length = 3))) ≈ -9
    @test isapprox(signed_area(circle), 4π; rtol = 3e-4)                  # an arc of quadratics bulges a little
    @test isapprox(abs(signed_area(Annulus(; inner_radius = 1, outer_radius = 2))), 3π; rtol = 5e-3)
    @test signed_area(Polyline(ORIGIN, 2 * RIGHT, 2 * RIGHT + UP)) ≈ 1 && signed_area(Line()) == 0
    @test signed_area(VGroup(Square(), shift!(Square(), 5 * RIGHT))) ≈ 8
    polygon(line) = sum(line[i][1] * line[i+1][2] - line[i+1][1] * line[i][2] for i in 1:length(line)-1) / 2
    letter = Tex("a"; size = 4)
    @test isapprox(signed_area(letter), sum(polygon, flatten(letter; tolerance = 1e-5)); rtol = 1e-3)

    # winding_number: the fill's own rule
    @test winding_number(circle, ORIGIN) == 1 && winding_number(reverse_points!(Circle()), ORIGIN) == -1
    @test winding_number(circle, 1.999 * RIGHT) == 1 && winding_number(circle, 2.001 * RIGHT) == 0
    @test winding_number(circle, (0, 1.999)) == 1 && winding_number(circle, (0, -2.001)) == 0
    ring = Annulus(; inner_radius = 1, outer_radius = 2)
    @test winding_number(ring, ORIGIN) == 0 && winding_number(ring, 1.5 * UP) != 0
    @test winding_number(Polyline(ORIGIN, 2 * RIGHT, 2 * UP), (0.5, 0.5)) == 1                  # open: closed by its chord
    twice = append_vectorized_mobject!(Circle(), Circle())
    @test winding_number(twice, ORIGIN) == 2
    # on the exact curves, against the polylines, over a lattice that misses no case of the ray (corners, tops, flat sides)
    function by_polyline(m, x, y)
        turns = 0
        for line in flatten(m; tolerance = 1e-6), i in 1:length(line)
            a, b = Float64.(line[i]), Float64.(line[mod1(i + 1, length(line))])      # closed, as the fill closes it
            left = (b[1] - a[1]) * (y - a[2]) - (x - a[1]) * (b[2] - a[2])
            a[2] <= y < b[2] && left > 0 && (turns += 1)
            b[2] <= y < a[2] && left < 0 && (turns -= 1)
        end
        return turns
    end
    for m in (letter, Star(), Square(), RoundedRectangle(; corner_radius = 0.5), circle, ring, Tex(raw"\&"; size = 3))
        w, h = get_width(m), get_height(m)
        c = get_center(m)
        spots = [(c[1] + w * (i / 24 - 0.5) * 1.1, c[2] + h * (j / 24 - 0.5) * 1.1) for i in 0:24 for j in 0:24]
        @test all(p -> winding_number(m, p) == by_polyline(m, p...), spots)
    end
end

@testset "a mesh from its own vertices" begin
    corners = [(-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0), (0, 0, 1)]
    sides = [(1, 2, 5), (2, 3, 5), (3, 4, 5), (4, 1, 5)]
    tent = Surface(corners, sides; color = RED, opacity = 0.5)
    @test tent.points == [Point3f(c) for c in corners] && tent.indices == Int32[0, 1, 4, 1, 2, 4, 2, 3, 4, 3, 0, 4]
    @test tent.rgba == fill(Janim._rgba(RED, 0.5), 5) && tent.depth_test && get_height(tent) == 2
    @test near(unit_normals(tent)[5], OUT; atol = 1e-4) && unit_normals(tent)[1][3] > 0        # outwards
    @test Surface(corners, sides; color = [RED, RED, BLUE, BLUE, WHITE]).rgba[3] == Janim._rgba(BLUE, 1)
    given = Surface(corners, sides; normals = fill(3 * RIGHT, 5))
    @test all(n -> near(n, RIGHT; atol = 1e-3), unit_normals(given))
    @test copy(tent).indices == tent.indices && shift!(copy(tent), RIGHT).points[5] == Point3f(1, 0, 1)
    @test_throws ArgumentError Surface(corners, [(1, 2, 6)])
    @test_throws ArgumentError Surface(corners, [(0, 1, 2)])
    @test_throws ArgumentError Surface(corners, [(1, 2, 3, 4)])
    @test_throws ArgumentError Surface(corners, sides; color = [RED, BLUE])
    @test_throws ArgumentError Surface(corners, sides; normals = [OUT])
    # a grid is the surface that sampling it gives
    f(x, y) = 0.3 * sin(2x) * cos(y)
    xs, ys = range(-2, 2; length = 33), range(-1, 1; length = 17)
    sampled = Surface((u, v) -> (u, v, f(u, v)); u_range = (-2, 2), v_range = (-1, 1), resolution = (33, 17))
    grid = Surface([Point3f(x, y, f(x, y)) for x in xs, y in ys]; color = GREY_C)
    @test grid.points ≈ sampled.points && grid.indices == sampled.indices && grid.resolution == (33, 17)
    @test_throws ArgumentError Surface([1.0 2.0; 3.0 4.0])
    away(a, b) = maximum(norm(p - q) for (p, q) in zip(unit_normals(a), unit_normals(b)))
    @test away(grid, sampled) < 0.08                                    # its border only has triangles on one side
end

@testset "mesh_normals!: the light follows the vertices" begin
    away(s, exact) = maximum(norm(n - Point3f(normalize(collect(Float64, exact(p))))) for (n, p) in zip(unit_normals(s), s.points))
    # closed both ways, closed one way with two poles, closed one way: the normals
    # it was sampled with, so no seam and no pole stands out
    for s in (Torus(; r1 = 2, r2 = 0.7, resolution = (49, 33)), Sphere(; radius = 1.5, resolution = (41, 21)), Cylinder(; resolution = (5, 49)))
        sampled = unit_normals(s)
        fill!(s.d_normal_points, ORIGIN)
        @test maximum(norm(p - q) for (p, q) in zip(unit_normals(mesh_normals!(s)), sampled)) < 0.03
    end
    # an apex: every copy of it looks along the axis
    cone = mesh_normals!(Cone(; resolution = (5, 49)))
    apex = [n for (n, p) in zip(unit_normals(cone), cone.points) if norm(p) < 1e-6]
    @test length(apex) == 49 && all(n -> near(n, apex[1]; atol = 1e-3) && abs(n[3]) > 0.999, apex)
    # a sheet moved by hand: stale until asked
    sheet = PlaneXY(; resolution = (41, 41))
    for (i, p) in enumerate(sheet.points)
        sheet.points[i] = Point3f(p[1], p[2], 0.4 * sin(p[1]))
    end
    slope(p) = (-0.4 * cos(p[1]), 0, 1)
    @test away(sheet, slope) > 0.2
    @test mesh_normals!(sheet) === sheet && away(sheet, slope) < 0.02
    # a collapsed mesh has no direction to give, and gets one all the same
    flat = scale!(Sphere(; resolution = (5, 5)), 0)
    @test all(n -> all(isfinite, n), unit_normals(mesh_normals!(flat)))
    # triangles share their light where they share vertices, and only there
    crease = Surface([(0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 0), (1, 0, 0), (0, 0, 1)], [(1, 2, 3), (4, 6, 5)])
    n = unit_normals(crease)
    @test near(n[1], OUT; atol = 1e-3) && near(n[4], UP; atol = 1e-3)
    skin = TexturedSurface(PlaneXY(; resolution = (9, 9)), fill(UInt8(200), 4, 4, 4))
    for (i, p) in enumerate(skin.points)
        skin.points[i] = Point3f(p[1], p[2], p[1])
    end
    @test mesh_normals!(skin) === skin
    @test near(normalize(skin.d_normal_points[41] - skin.points[41]), normalize(Point3f(-1, 0, 1)); atol = 1e-3)
end

@testset "count_frames (GPU)" begin
    scene(sc) = (play!(sc, FadeIn(Square()); run_time = 1.5); wait!(sc, 0.5); play!(sc, FadeOut(Square())))
    @test count_frames(scene; fps = 10) == (30, 3) && count_frames(scene; fps = 10)[1] == animation_map(scene; fps = 10)[2]
end

end

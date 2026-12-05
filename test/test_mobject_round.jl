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

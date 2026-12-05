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

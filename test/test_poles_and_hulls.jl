# polylabel, LabeledPolygram and ConvexHull3D, against ManimCE 0.22.
#
# A port of Janim.py's tests/test_poles_and_hulls.py. The first block is CE's
# `tests/utils/test_polylabels.py`, ported (its parametrizations become
# loops); the rest pins CE's results, measured on CE itself: the same poles
# to the last bit and the same hull triangles. Indices are 1-based here, so
# CE's triangles carry a +1. Run it alone with
# `julia --project test/test_poles_and_hulls.jl`.

using Janim
using Test

const _Polygon = Janim._PolylabelPolygon
const _Cell = Janim._PolylabelCell
_inside(poly, p) = Janim._polylabel_inside(poly, Float64(p[1]), Float64(p[2]))
_distance(poly, p) = Janim._polylabel_distance(poly, p)
_triangles(points; kw...) = Janim._convex_hull_triangles(points; kw...)
# NumPy's allclose: element by element, |a - b| ≤ atol + rtol·|b|
_allclose(a, b; atol = 1e-8, rtol = 1e-5) =
    all(abs(Float64(x) - Float64(y)) <= atol + rtol * abs(Float64(y)) for (x, y) in zip(a, b))

const SQUARE = [[[0, 0], [4, 0], [4, 4], [0, 4], [0, 0]]]
const DONUT = [
    [[1, 1], [5, 1], [5, 5], [1, 5], [1, 1]],
    [[2, 2], [2, 4], [4, 4], [4, 2], [2, 2]],
]
const FLAG = [[[0, 0], [2, 2], [4, 0], [4, 4], [0, 4], [0, 0]]]
const GRAPHICAL = [
    [[-2.5, -2.5, 0], [2.5, -2.5, 0], [2.5, 2.5, 0], [-2.5, 2.5, 0], [-2.5, -2.5, 0]],
    [[-1, -1, 0], [0.5, -1, 0], [0.5, 0.5, 0], [-1, 0.5, 0], [-1, -1, 0]],
    [[1, 1, 0], [2, 1, 0], [2, 2, 0], [1, 2, 0], [1, 1, 0]],
]
const EXAMPLE = [
    [[-3.8, -2.4, 0], [-2.4, -2.5, 0], [-1.3, -1.6, 0], [-0.2, -1.7, 0], [1.7, -2.5, 0],
     [2.9, -2.6, 0], [3.5, -1.5, 0], [4.9, -1.4, 0], [4.5, 0.2, 0], [4.7, 1.6, 0],
     [3.5, 2.4, 0], [1.1, 2.5, 0], [-0.1, 0.9, 0], [-1.2, 0.5, 0], [-1.6, 0.7, 0],
     [-1.4, 1.9, 0], [-2.6, 2.6, 0], [-4.4, 1.2, 0], [-4.9, -0.8, 0], [-3.8, -2.4, 0]],
    [[0.2, -1.2, 0], [0.9, -1.2, 0], [1.4, -2.0, 0], [2.1, -1.6, 0], [2.2, -0.5, 0],
     [1.4, 0.0, 0], [0.4, -0.2, 0], [0.2, -1.2, 0]],
    [[-2.7, 1.4, 0], [-2.3, 1.7, 0], [-2.8, 1.9, 0], [-2.7, 1.4, 0]],
]
const FIVE = [[-2.7, -0.6, 3.5], [0.2, -1.7, -2.8], [1.9, 1.2, 0.7], [-2.7, 0.9, 1.9],
              [1.6, 2.2, -4.2]]
const FIFTEEN = [
    [1.93192757, 0.44134585, -1.52407061], [-0.93302521, 1.23206983, 0.64117067],
    [-0.44350918, -0.61043677, 0.21723705], [-0.42640268, -1.05260843, 1.61266094],
    [-1.84449637, 0.91238739, -1.85172623], [1.72068132, -0.11880457, 0.51881751],
    [0.41904805, 0.44938012, -1.86440686], [0.83864666, 1.66653337, 1.88960123],
    [0.22240514, -0.80986286, 1.34249326], [-1.29585759, 1.01516189, 0.46187522],
    [1.7776499, -1.59550796, -1.70240747], [0.80065226, -0.12530398, 1.70063977],
    [1.28960948, -1.44158255, 1.39938582], [-0.93538943, 1.33617705, -0.24852643],
    [-1.54868271, 1.7444399, -0.46170734],
]

_three_d(rings) = [[[Float64(p[1]), Float64(p[2]), 0.0] for p in ring] for ring in rings]
_cross(a, b) = [a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]]

@testset "Poles and hulls" begin
    # ───────────────────────────────────────────────────────────── CE's tests

    @testset "polygon inside / outside" begin
        for (rings, inside_points, outside_points) in (
            (SQUARE,
             [[2, 2], [1, 1], [3.9, 3.9], [0, 0], [2, 0], [0, 2], [0, 4], [4, 0], [4, 2], [2, 4], [4, 4]],
             [[-1, -1], [5, 5], [4.1, 2]]),
            (DONUT, [[1.5, 1.5], [3, 1.5], [1.5, 3]], [[3, 3], [6, 6], [0, 0]]),
            (FLAG, [[1, 3], [3.9, 3.9], [2, 3.5]],
             [[0.1, 0], [1, 0], [2, 0], [2, 1], [2, 1.9], [3, 0], [3.9, 0]]),
        )
            polygon = _Polygon(rings)
            for p in inside_points
                @test _inside(polygon, p)
            end
            for p in outside_points
                @test !_inside(polygon, p)
            end
        end
    end

    @testset "polygon compute_distance" begin
        for (rings, points, expected) in ((SQUARE, [[2, 2]], 2.0),
                                          (SQUARE, [[0, 0], [2, 0], [4, 2], [2, 4], [0, 2]], 0.0),
                                          (SQUARE, [[5, 5]], -sqrt(2)))
            polygon = _Polygon(rings)
            for p in points
                @test abs(_distance(polygon, p) - expected) <= 1e-3 * abs(expected) + 1e-12
            end
        end
    end

    @testset "cell" begin
        for (center, h, rings) in (([2, 2], 1.0, SQUARE), ([3, 1.5], 0.5, DONUT))
            polygon = _Polygon(rings)
            cell = _Cell(center, h, polygon)
            @test cell.d isa Float64
            @test cell.p isa Float64
            @test _allclose(cell.c, center)
            @test cell.h == h
            @test cell.p == cell.d + h * sqrt(2)
        end
    end

    @testset "polylabel" begin
        for (rings, expected_centers) in ((SQUARE, [[2.0, 2.0]]),
                                          (DONUT, [[1.5, 1.5], [1.5, 4.5], [4.5, 1.5], [4.5, 4.5]]))
            result = Janim._polylabel(_three_d(rings); precision = 0.01)
            @test result isa _Cell
            @test result.h <= 0.01
            @test result.d >= 0.0
            @test any(c -> _allclose(result.c, c; atol = 0.1), expected_centers)
        end
    end

    # ──────────────────────────────────────────────────────────── Janim's own

    @testset "polylabel is CE's to the last bit" begin
        # CE 0.22 measured on itself (2026-10-26)
        for (rings, center, distance, h) in (
            (SQUARE, (2.0, 2.0), 2.0, 0.0),
            (DONUT, (4.4140625, 1.5859375), 0.5855728031701096, 0.0078125),
            (FLAG, (1.171875, 2.828125), 1.1711456063402192, 0.015625),
            (GRAPHICAL, (-1.4501953125, 1.4501953125), 1.0498046875, 0.0048828125),
            (EXAMPLE, (-2.883984375, -0.563671875), 1.795168089312348, 0.005078125),
        )
            cell = Janim._polylabel(_three_d(rings); precision = 0.01)
            @test cell.c == center
            @test cell.d == distance
            @test cell.h == h
        end
    end

    @testset "polylabel, degenerate inputs" begin
        flat = Janim._polylabel([[[0, 0], [2, 0], [4, 0], [0, 0]]])
        @test _allclose(flat.c, [2, 0])
        @test flat.d == 0.0
        repeated = _Polygon([[[0, 0], [4, 0], [4, 0], [4, 4], [0, 4], [0, 0]]])
        @test _distance(repeated, [2.0, 2.0]) == 2.0
    end

    @testset "LabeledPolygram puts its label at the pole" begin
        polygram = LabeledPolygram(GRAPHICAL...; label = "C")
        @test _allclose(get_pole(polygram), [-1.4501953125, 1.4501953125, 0]; atol = 1e-6)
        @test get_radius(polygram) == 1.0498046875
        @test length(polygram.submobjects) == 1
        @test length(get_subpaths(polygram)) == 3
        # an open ring is closed for the search and drawn the same
        opened = LabeledPolygram((ring[1:end-1] for ring in GRAPHICAL)...; label = "C")
        @test get_pole(opened) == get_pole(polygram)
        @test opened.points == polygram.points
        # a mobject label is used as it is
        square = Square(; side_length = 0.3)
        framed = LabeledPolygram(GRAPHICAL...; label = square)
        @test _allclose(get_center(square), get_pole(framed); atol = 1e-6)
        # the pole and its radius follow a transform
        scale!(polygram, 2.0; about_point = ORIGIN)
        @test _allclose(get_pole(polygram), [-2.900390625, 2.900390625, 0]; atol = 1e-5)
        @test abs(get_radius(polygram) - 2 * 1.0498046875) < 1e-5
    end

    @testset "LabeledPolygram translates CE's configs" begin
        polygram = LabeledPolygram(
            GRAPHICAL...;
            label = "C",
            label_config = (size = 0.8,),
            box_config = Dict("color" => "#123456", "fill_opacity" => 0.5),
            frame_config = (color = "#ABCDEF", stroke_width = 3.0),
        )
        background, text, border = polygram[1].submobjects
        @test isapprox(background.fill_rgba[1], color_to_rgba("#123456", 0.5); atol = 1e-6)
        @test isapprox(border.stroke_rgba[1], color_to_rgba("#ABCDEF"); atol = 1e-6)
        @test border.stroke_width[1] == 3
        @test_throws ArgumentError LabeledPolygram(GRAPHICAL...; label = "C",
                                                   box_config = (corner_radius = 1,))
        @test_throws ArgumentError LabeledPolygram(GRAPHICAL...; label = "C",
                                                   frame_config = (dash = 1,))
    end

    @testset "the hull's triangles are CE's triangles" begin
        # CE 0.22's QuickHull on its own examples, as sorted vertex indices (+1)
        expected = Dict(
            "five" => [[0, 1, 2], [0, 1, 3], [0, 2, 3], [1, 2, 4], [1, 3, 4], [2, 3, 4]],
            "fifteen" => [
                [0, 4, 6], [0, 4, 14], [0, 5, 7], [0, 5, 10], [0, 6, 10], [0, 7, 14], [1, 7, 9],
                [1, 7, 14], [1, 9, 14], [3, 4, 9], [3, 4, 10], [3, 7, 9], [3, 7, 11], [3, 10, 12],
                [3, 11, 12], [4, 6, 10], [4, 9, 14], [5, 7, 12], [5, 10, 12], [7, 11, 12],
            ],
        )
        for (name, points) in (("five", FIVE), ("fifteen", FIFTEEN))
            faces = _triangles(points)
            @test sort([sort(collect(f)) for f in faces]) == [t .+ 1 for t in expected[name]]
            centroid = sum(points) / length(points)
            for (a, b, c) in faces
                normal = _cross(points[b] - points[a], points[c] - points[a])
                @test sum(normal .* (points[a] - centroid)) > 0     # it looks outward
            end
            @test _triangles(points) == faces                    # the order is the points'
        end
    end

    @testset "the hull leaves inner and flat points out" begin
        cube = [[x, y, z] for x in (0, 1) for y in (0, 1) for z in (0, 1)]
        faces = _triangles([cube; [[0.5, 0.5, 0.5], [0.5, 0.5, 1.0]]])
        @test length(faces) == 12
        @test maximum(maximum, faces) <= 8
        for bad in ([[0, 0, 0], [1, 0, 0], [0, 1, 0], [1, 1, 0]],
                    [[0, 0, 0], [1, 1, 1], [2, 2, 2], [3, 3, 3]],
                    fill([0, 0, 0], 4),
                    FIVE[1:3])
            @test_throws ArgumentError _triangles(bad)
        end
    end

    @testset "ConvexHull3D is a Polyhedron of its triangles" begin
        hull = ConvexHull3D([FIFTEEN; [[0.0, 0.0, 0.0]]]...; fill_opacity = 0.5)
        @test hull isa Polyhedron
        @test length(hull.submobjects) == 20
        # three of CE's fifteen points, and the added origin, are inside
        corners = unique([round.(Float64.(p); digits = 5)
                          for polygon in hull.submobjects for p in get_vertices(polygon)])
        @test length(corners) == 12
        cloud = [round.(Float64.(Point3f(p...)); digits = 5) for p in FIFTEEN]
        @test all(c -> c in cloud, corners)
        @test all(p -> length(get_vertices(p)) == 3, hull.submobjects)
    end

    @testset "a rotated cube is seeded the same as Janim.py" begin
        # several corners are equally far from the seed plane, so one ulp picks the
        # fourth seed; both ports write the dot products out in the same order
        # (Janim.py's `@` went through BLAS and picked another seed until 2026-11-22)
        cube = [
            (1.2823408459715693, 3.435179340320226, 2.3878907882245457),
            (1.42574215025347, 3.8294314126535904, -1.0005345148047657),
            (3.4761454386204407, -0.5219703217397516, -1.4200564219906753),
            (3.33274413433854, -0.9162223940731162, 1.9683688810386364),
            (0.2675079803728697, 0.6451073647699143, -1.4200564219906753),
            (4.634379608501041, 2.662353726143924, -1.0005345148047657),
            (4.490978304219141, 2.26810165381056, 2.3878907882245457),
            (0.12410667609096881, 0.2508552924365499, 1.9683688810386364),
        ]
        faces = [Tuple(f) for f in Janim._convex_hull_triangles(cube)]
        @test faces == [(1, 2, 5), (3, 5, 2), (5, 3, 4), (3, 2, 6), (2, 1, 6), (4, 3, 6), (1, 4, 7), (4, 6, 7), (6, 1, 7), (1, 5, 8), (5, 4, 8), (4, 1, 8)]
    end
end

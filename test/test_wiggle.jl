# Wiggle starts every frame from the starting pose and leaves nothing behind.
#
#   julia --project=. test/test_wiggle.jl
#
# Wiggle used to put back the points of path members only, then call scale!.
# Two things compounded frame after frame and outlived the animation: the
# scale's side effects (a DecimalNumber's size; a DotCloud's radii; a shape
# whose own scale! thickens its stroke) and the turn and swell of members that
# are not paths (a surface, an image), which ended displaced. The swell now
# moves points only and every member with points is put back. Rotate had the
# same restore and the same drift; it puts every member back too.
#
# The cases are Janim.py's tests/test_wiggle.py. The animations are driven
# without a scene, at 30 alphas as a 1 s wiggle at 30 fps would, then
# finish!ed. No GPU.

using Janim
using Test

# A shape whose outline grows with its size, written the Julia way: its own
# scale! method, which runs whenever the shape itself is scaled.
function Janim.scale!(m::VMobject{:Thickening}, factor::Real; kw...)
    invoke(Janim.scale!, Tuple{VMobject,Real}, m, factor; kw...)
    set_stroke!(m; width = Float64(m.stroke_width[1]) * Float64(factor))
    return m
end

# The same through the hook a scale walks into the members of a group.
Janim._scale_side_effects!(m::VMobject{:ThickeningMember}, s::Float64) =
    (set_stroke!(m; width = Float64(m.stroke_width[1]) * s); nothing)

function thickening_square(tag::Symbol)
    m = VMobject(tag)
    set_points_as_corners!(m, Point3f[DL, DR, UR, UL, DL])
    set_stroke!(m; width = 4.0)
    return m
end

function run_animation!(a; frames = 30)
    Janim.begin!(a)
    for k in 0:frames-1
        Janim.interpolate!(a, (k + 0.5) / frames)
    end
    Janim.finish!(a)
    return a
end

max_drift(after, before) = maximum(maximum(abs.(a - b)) for (a, b) in zip(after, before))

@testset "Wiggle leaves nothing behind" begin
    @testset "scale side effects do not compound" begin
        square = thickening_square(:Thickening)
        run_animation!(Wiggle(square; scale_value = 1.3, n_wiggles = 4))
        @test square.stroke_width[1] ≈ 4.0
        member = thickening_square(:ThickeningMember)
        run_animation!(Wiggle(VGroup(member); scale_value = 1.3, n_wiggles = 4))
        @test member.stroke_width[1] ≈ 4.0
    end

    @testset "a DecimalNumber keeps its size" begin
        number = DecimalNumber(3.14; num_decimal_places = 2, size = 0.6)
        run_animation!(Wiggle(number; scale_value = 1.2))
        @test number.size ≈ 0.6
        # a rebuild after the wiggle uses the size it had before
        set_number!(number, 2.72)
        fresh = DecimalNumber(2.72; num_decimal_places = 2, size = 0.6)
        @test isapprox(get_height(number), get_height(fresh); atol = 1e-4)
        inside = DecimalNumber(3.14; num_decimal_places = 2, size = 0.6)
        run_animation!(Wiggle(VGroup(inside); scale_value = 1.2))
        @test inside.size ≈ 0.6
    end

    @testset "every member comes back" begin
        ball = shift!(Sphere(; radius = 0.6, resolution = (12, 12)), Point3f(1.5, 0, 0))
        image = shift!(ImageMobject(fill(UInt8(200), 4, 8, 8); height = 1.0), Point3f(-1.5, 0.5, 0))
        cloud = DotCloud([Point3f(0, 0, 0), Point3f(1, 0, 0), Point3f(0, 1, 0)])
        before = (copy(ball.points), copy(ball.d_normal_points), copy(image.points), copy(cloud.points))
        radii = copy(cloud.radii)
        run_animation!(Wiggle(Group(Square(), ball, image, cloud); scale_value = 1.2, rotation_angle = 0.2, n_wiggles = 5))
        @test max_drift(ball.points, before[1]) < 1e-5
        @test max_drift(ball.d_normal_points, before[2]) < 1e-5
        @test max_drift(image.points, before[3]) < 1e-5
        @test max_drift(cloud.points, before[4]) < 1e-5
        @test cloud.radii == radii            # a DotCloud's scale! grows its radii: the swell does not
    end

    @testset "it still wiggles" begin
        square = Square()
        start = copy(square.points)
        a = Wiggle(square; scale_value = 1.5, rotation_angle = 0.3, n_wiggles = 2)
        Janim.begin!(a)
        # there_and_back(0.5) = 1 and sin(2π·0.5) = 0: the full swell, no turn
        Janim.interpolate!(a, 0.5)
        @test max_drift(square.points, 1.5f0 .* start) < 1e-5
        # sin(2π·0.25) = 1: turned by rotation_angle
        Janim.interpolate!(a, 0.25)
        first = square.points[1] - get_center(square)
        turned = atan(first[2], first[1]) - atan(start[1][2], start[1][1])
        @test isapprox(mod(turned + π, 2π) - π, 0.3; atol = 1e-3)
        Janim.finish!(a)
        @test max_drift(square.points, start) < 1e-6      # it ends where it began
    end

    @testset "plain paths end where they began" begin
        thick = set_stroke!(shift!(Square(), Point3f(2, 0, 0)); width = 6.0)
        shapes = VGroup(Square(), thick)
        start = [copy(s.points) for s in shapes.submobjects]
        run_animation!(Wiggle(shapes))
        for (shape, points) in zip(shapes.submobjects, start)
            @test max_drift(shape.points, points) < 1e-6
        end
        @test thick.stroke_width[1] ≈ 6.0
    end
end

@testset "Rotate puts every member back too" begin
    ball = shift!(Sphere(; radius = 0.6, resolution = (12, 12)), Point3f(1.5, 0, 0))
    image = shift!(ImageMobject(fill(UInt8(200), 4, 8, 8); height = 1.0), Point3f(-1.5, 0.5, 0))
    group = Group(Square(), ball, image)
    centre = get_center(group)
    ball_ref = rotate!(copy(ball), PI / 2; about_point = centre)
    image_ref = rotate!(copy(image), PI / 2; about_point = centre)
    run_animation!(Rotate(group, PI / 2))
    @test max_drift(ball.points, ball_ref.points) < 1e-5
    @test max_drift(image.points, image_ref.points) < 1e-5
    alone = shift!(Sphere(; radius = 0.6, resolution = (12, 12)), Point3f(1.5, 0, 0))
    alone_ref = rotate!(copy(alone), PI / 2)
    run_animation!(Rotate(alone, PI / 2))
    @test max_drift(alone.points, alone_ref.points) < 1e-5
end

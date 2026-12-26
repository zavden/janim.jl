# GrowArrow: a double arrow grows from its middle, and `along = true` draws an
# arrow along its own spine.
#
#   julia --project=. test/test_grow_arrow.jl
#
# GrowArrow is ManimGL's: GrowFromPoint at the arrow's start, the whole contour
# scaled up. A straight arrow grows; a curved one swells as a whole, its shaft
# far from where it will be. `along = true` reads the spine off the arrow's
# points when the animation begins and draws the first α of it: what is drawn
# stays where it will be, the tip keeps its size, and the play ends on the
# arrow itself. A DoubleArrow is a group of two arrows out of the middle of its
# spine; GrowArrow raised a BoundsError on it, since a group has no points of
# its own.
#
# The cases are Janim.py's tests/test_grow_arrow_along.py,
# test_grow_double_arrow.py and test_grow_double_arrow_along.py, and
# data/grow_arrow.tsv holds points of its own contours (data/grow_arrow.py
# writes it). No GPU.

using Janim
using LinearAlgebra: norm
using Test

const S, E = Point3f(-2, 0.3, 0), Point3f(2, -0.2, 0)
const SHORT = (Point3f(-0.6, 0, 0), Point3f(0.6, 0.1, 0))

curved_arrows() = [
    "arc -0.75" => Arrow(S, E; buff = 0, path_arc = -0.75, thickness = 3.4),
    "arc +0.75, default buff" => Arrow(S, E; path_arc = 0.75, thickness = 3.6),
    "arc -0.87, buff 0.08" => Arrow(S, E; buff = 0.08, path_arc = -0.87, thickness = 3.6),
    "arc -2.4" => Arrow(S, E; buff = 0, path_arc = -2.4, thickness = 3.6),
    "loop, arc +4.01" => Arrow(Point3f(0.98, 0.61, 0), Point3f(-0.98, 0.61, 0); buff = 0, path_arc = 4.01, thickness = 4.2),
    "short, arc +2.4" => Arrow(SHORT...; buff = 0, path_arc = 2.4, thickness = 3.6),
    "short, arc -1.5, buff 0.04" => Arrow(SHORT...; buff = 0.04, path_arc = -1.5, thickness = 2.6),
    "tiny, capped tip and width" => Arrow(ORIGIN, Point3f(0.35, 0.2, 0); buff = 0.05, path_arc = -1, thickness = 3.6),
    "CurvedArrow" => CurvedArrow(S, E; thickness = 3),
    "shifted after" => shift!(Arrow(S, E; buff = 0, path_arc = -1), UR),
    "turned after" => rotate!(Arrow(S, E; buff = 0, path_arc = -1), 0.7),
    "scaled after" => scale!(Arrow(S, E; buff = 0, path_arc = -1), 0.6),
    "mirrored after" => stretch!(Arrow(S, E; buff = 0, path_arc = -1), -1, 1),
    "put_start_and_end_on!" => put_start_and_end_on!(Arrow(S, E; buff = 0, path_arc = -1), DL, Point3f(2, 1, 0)),
    "lifted off z = 0" => shift!(Arrow(S, E; buff = 0, path_arc = -1), 0.7 * OUT),
]
curved(name) = Dict(curved_arrows())[name]

const V2 = NTuple{2,Float64}
flat(ps) = V2[(p[1], p[2]) for p in ps]
apart(a::V2, b::V2) = hypot(a[1] - b[1], a[2] - b[2])
midway(a::V2, b::V2) = (0.5 * (a[1] + b[1]), 0.5 * (a[2] + b[2]))
"The largest coordinate gap between two point lists."
gap(a, b) = maximum(maximum(abs, Float64.(p) - Float64.(q)) for (p, q) in zip(a, b))
points_of(m) = reduce(vcat, [copy(x.points) for x in get_family(m) if x isa VMobject && has_points(x)])

"The circle through three points of the plane: its centre and its radius."
function circle(a::V2, b::V2, c::V2)
    sq(p) = p[1]^2 + p[2]^2
    d = 2 * (a[1] * (b[2] - c[2]) + b[1] * (c[2] - a[2]) + c[1] * (a[2] - b[2]))
    centre = ((sq(a) * (b[2] - c[2]) + sq(b) * (c[2] - a[2]) + sq(c) * (a[2] - b[2])) / d,
              (sq(a) * (c[1] - b[1]) + sq(b) * (a[1] - c[1]) + sq(c) * (b[1] - a[1])) / d)
    return centre, apart(a, centre)
end

"Centre and the two radii of a curved arrow's shaft (its contour: 17 + 9 + 17 points)."
function shaft_circles(points)
    p = flat(points)
    centre, r1 = circle(p[1], p[9], p[17])
    _, r2 = circle(p[25], p[33], p[41])
    return centre, r1, r2
end

"How far the two sides of the drawn shaft are from the finished shaft's two circles."
function off_the_shaft(points, final)
    centre, r1, r2 = shaft_circles(final)
    p = flat(points)
    return max(maximum(i -> abs(apart(p[i], centre) - r1), 1:2:17),
               maximum(i -> abs(apart(p[i], centre) - r2), 25:2:41))
end

"The width and the length of the tip."
function tip_size(points)
    p, m = flat(points), (length(points) - 9) ÷ 2
    c1, apex, c2 = p[m+2], p[m+4], p[m+6]
    return apart(c1, c2), apart(apex, midway(c1, c2))
end

begun(a) = Janim.begin!(a)
pose!(a, α) = (Janim.interpolate!(a, α); copy(Janim.mobject_of(a).points))
along(m; kw...) = GrowArrow(m; along = true, kw...)
reads_a_spine(a) = any(!isnothing, a.spines)

@testset "GrowArrow" begin

@testset "without `along` it is ManimGL's, to the bit" begin
    for build in (() -> Arrow(S, E; thickness = 3.6), () -> Arrow(S, E; buff = 0.08, path_arc = -0.87, thickness = 3.6))
        ours, reference = build(), build()
        a = begun(GrowArrow(ours; rate_func = smooth))
        b = begun(GrowFromPoint(reference, get_start(reference); rate_func = smooth))
        for α in (0.0, 0.1, 0.37, 0.5, 0.9, 0.983, 1.0)
            @test pose!(a, α) == pose!(b, α)
        end
        Janim.finish!(a)
        Janim.finish!(b)
        @test ours.points == reference.points
    end
    @test GrowArrow(Arrow(S, E)) isa Transform
end

@testset "along: the end of the play is the arrow" begin
    # α → 1 tends to the arrow's own points, and finish! leaves exactly those
    @testset "$name" for (name, arrow) in curved_arrows()
        final = copy(arrow.points)
        a = begun(along(arrow; rate_func = linear))
        @test reads_a_spine(a)
        @test gap(pose!(a, 1 - 1e-7), final) < 2e-5
        Janim.finish!(a)
        @test arrow.points == final
    end
end

@testset "along: what is drawn stays where it will be" begin
    # from the moment the shaft has its width, both of its sides lie on the
    # finished shaft's circles; scaled from the start they are far from them
    for name in ("arc -0.87, buff 0.08", "arc -2.4", "loop, arc +4.01", "mirrored after")
        arrow = curved(name)
        final = copy(arrow.points)
        a = begun(along(arrow; rate_func = linear))
        @test all(α -> off_the_shaft(pose!(a, α), final) < 2e-5, (0.3, 0.5, 0.75, 0.9, 0.99))
        @test off_the_shaft(pose!(begun(GrowArrow(curved(name); rate_func = linear)), 0.5), final) > 0.1
    end
end

@testset "along: the tip rides the end at its size" begin
    # the drawn length is α times the whole, and the tip has its final size as
    # soon as the arrow is two tips long
    arrow = curved("arc -2.4")
    final = copy(arrow.points)
    centre, r1, r2 = shaft_circles(final)
    width, len = tip_size(final)
    function spine_length(points)
        p = flat(points)
        from, to = midway(p[1], p[41]) .- centre, midway(p[17], p[25]) .- centre
        sweep = abs(atan(from[1] * to[2] - from[2] * to[1], from[1] * to[1] + from[2] * to[2]))
        return 0.5 * (r1 + r2) * sweep + tip_size(points)[2]
    end
    whole = spine_length(final)
    a = begun(along(arrow; rate_func = linear))
    for α in (0.25, 0.5, 0.75, 0.9)
        points = pose!(a, α)
        @test abs(spine_length(points) - α * whole) < 1e-4
        @test all(<(1e-5), abs.(tip_size(points) .- (width, len)))
    end
    w, h = tip_size(pose!(a, 0.02))                     # a short stage: Arrow's own caps
    @test h < 0.5 * 0.02 * whole + 1e-6 && abs(w / h - width / len) < 1e-4
end

@testset "along: a straight arrow lengthens and its tip does not" begin
    for arrow in (Arrow(S, E; buff = 0, thickness = 3.6), VectorMobject(Point3f(2, 1, 0); thickness = 3))
        final = copy(arrow.points)
        a = begun(along(arrow; rate_func = linear))
        @test reads_a_spine(a)
        half = pose!(a, 0.5)
        @test all(<(1e-6), abs.(tip_size(half) .- tip_size(final)))
        start = midway(flat(final)[1], flat(final)[13])
        @test abs(apart(flat(half)[7], start) - 0.5 * apart(flat(final)[7], start)) < 1e-5
        @test gap(pose!(a, 1 - 1e-7), final) < 2e-5
        Janim.finish!(a)
        @test arrow.points == final
    end
end

@testset "along: a short stage has the proportions of a short arrow" begin
    # thinner, and its tip smaller, exactly as Arrow builds one that short; the
    # tip's cap only binds with a wide tip
    for ratio in (5.0, 8.0)
        arrow = Arrow(S, E; buff = 0, thickness = 3.6, tip_width_ratio = ratio)
        start, apex = get_start(arrow), get_end(arrow)
        a = begun(along(arrow; rate_func = linear))
        for α in (0.01, 0.03, 0.06, 0.1, 0.3, 0.7)
            mine = pose!(a, α)
            short = Arrow(start, start + Float32(α) * (apex - start); buff = 0, thickness = 3.6, tip_width_ratio = ratio)
            wide(p) = Float64(norm(p[1] - p[end-2]))
            @test abs(wide(mine) - wide(short.points)) < 1e-6
            @test all(<(1e-6), abs.(tip_size(mine) .- tip_size(short.points)))
        end
    end
end

@testset "along: a contour that is no arc is scaled" begin
    # stretched in one direction the shaft is an ellipse; tilted it leaves the plane
    for bend! in (m -> stretch!(m, 1.5, 2), m -> rotate!(m, 0.5; axis = RIGHT))
        arrow = bend!(Arrow(S, E; buff = 0, path_arc = -1))
        reference = copy(arrow)
        a, b = begun(along(arrow; rate_func = linear)), begun(GrowArrow(reference; rate_func = linear))
        @test !reads_a_spine(a)
        @test all(α -> pose!(a, α) == pose!(b, α), (0.2, 0.6, 1.0))
    end
end

@testset "along: a rate function past 1 runs on along the spine" begin
    # ease_out_back reaches 1.1: past the end on the same circle, and back
    arrow = curved("arc -2.4")
    final = copy(arrow.points)
    centre, _, _ = shaft_circles(final)
    start = midway(flat(final)[1], flat(final)[41]) .- centre
    function turned(points)                             # how far round the apex is from the start
        apex = flat(points)[21] .- centre
        return abs(atan(start[1] * apex[2] - start[2] * apex[1], start[1] * apex[1] + start[2] * apex[2]))
    end
    a = begun(along(arrow; rate_func = ease_out_back))
    @test all(α -> off_the_shaft(pose!(a, α), final) < 2e-5, range(0.3, 1; length = 43))
    @test turned(pose!(a, 0.567)) > turned(final) + 0.05      # ease_out_back(0.567) = 1.100
    Janim.finish!(a)
    @test arrow.points == final
end

@testset "along: path_arc bends a scaling, and there is none" begin
    @test_throws ArgumentError along(curved("arc -0.75"); path_arc = 1.0)
    @test along(curved("arc -0.75"); path_arc = 0) isa Animation
    @test GrowArrow(curved("arc -0.75"); path_arc = 1.0) isa Transform
end

@testset "along: in a play the frame after does not step back" begin
    # rebuilt from its ends every frame, a loop stepped back 0.02 there
    arrow = curved("loop, arc +4.01")
    final = copy(arrow.points)
    centre, _, _ = shaft_circles(final)
    start = midway(flat(final)[1], flat(final)[41]) .- centre
    turned = Float64[]
    tl = Timeline(; fps = 30, sink = (_, _) -> begin
        apex = flat(arrow.points)[21] .- centre
        push!(turned, mod(atan(start[1] * apex[2] - start[2] * apex[1], start[1] * apex[1] + start[2] * apex[2]), TAU))
    end)
    play!(tl, along(arrow); run_time = 0.9)
    wait!(tl, 0.1)
    steps = diff(turned)
    @test length(turned) == 30 && all(>(-1e-6), steps)
    @test abs(steps[27]) <= abs(steps[26]) + 1e-6
    @test arrow.points == final
end

@testset "along: inside a LaggedStart, beside other animations" begin
    arrows = [Arrow(Point3f(-3, 1, 0), Point3f(0, 1.5, 0); buff = 0, path_arc = -1.2, thickness = 3.6),
              Arrow(Point3f(0, -1, 0), Point3f(3, -0.5, 0); buff = 0, path_arc = 2.4, thickness = 3.6)]
    finals = [copy(a.points) for a in arrows]
    seen = [Vector{Point3f}[] for _ in arrows]
    tl = Timeline(; fps = 30, sink = (_, _) -> foreach((s, a) -> push!(s, copy(a.points)), seen, arrows))
    play!(tl, LaggedStart(map(along, arrows)...; lag_ratio = 0.5), FadeIn(Dot()); run_time = 2)
    played = length(seen[1])
    wait!(tl, 0.1)
    span(p) = maximum(maximum(q[i] for q in p) - minimum(q[i] for q in p) for i in 1:2)
    for (frames, final) in zip(seen, finals)
        @test all(p -> span(p) < 0.3 * span(final) || off_the_shaft(p, final) < 2e-5, frames[1:played])
        @test gap(frames[played+1], frames[played]) <= gap(frames[played], frames[played-1]) + 1e-6
        @test frames[end] == final
    end
end

@testset "along: with a time_span it waits, draws and holds" begin
    # each arrow against the same animation without the span, at its own clock
    late = (0.5, 1.6)
    for build in (() -> Arrow(Point3f(-2, -2, 0), Point3f(2, -1.5, 0); buff = 0, path_arc = 4, thickness = 3.6),
                  () -> CurvedDoubleArrow(S, E; angle = 1.4))
        ours, reference = build(), build()
        final = points_of(ours)
        frames = Vector{Point3f}[]
        tl = Timeline(; fps = 30, sink = (_, _) -> push!(frames, points_of(ours)))
        play!(tl, along(ours; time_span = late), FadeIn(Dot()); run_time = 2)
        b = begun(along(reference))
        clock(k) = clamp(((k - 0.5) / 30 - late[1]) / (late[2] - late[1]), 0, 1)       # a frame is its middle
        pose(α) = (Janim.interpolate!(b, α); points_of(reference))
        @test length(frames) == 60
        @test all(k -> gap(frames[k], pose(clock(k))) < 1e-5, 1:60)
        @test frames[14] == frames[1] && frames[60] == final          # still before it, itself after
        wait!(tl, 0.1)
        @test frames[end] == final
    end
end

@testset "along: it draws with the mobject's own style" begin
    arrow = Arrow(S, E; path_arc = 1, fill_color = RED, fill_opacity = 0.5)
    a = begun(along(arrow; rate_func = linear, point_color = BLUE))
    Janim.interpolate!(a, 0.5)
    reference = begun(GrowArrow(Arrow(S, E; path_arc = 1, fill_color = RED, fill_opacity = 0.5); rate_func = linear, point_color = BLUE))
    Janim.interpolate!(reference, 0.5)
    @test arrow.fill_rgba == Janim.mobject_of(reference).fill_rgba
end

doubles() = [
    "straight" => DoubleArrow(S, E; thickness = 3.6),
    "straight, buff 0" => DoubleArrow(S, E; buff = 0),
    "arc +1" => DoubleArrow(S, E; path_arc = 1, thickness = 3.6),
    "arc -2.4" => DoubleArrow(S, E; path_arc = -2.4),
    "CurvedDoubleArrow" => CurvedDoubleArrow(S, E; angle = 1.2),
    "short" => DoubleArrow(Point3f(-0.3, 0, 0), Point3f(0.3, 0.05, 0); buff = 0.05, path_arc = -1),
    "moved and turned after" => rotate!(shift!(DoubleArrow(S, E; path_arc = -1), UR), 0.6),
]

@testset "a double arrow grows as its two halves would, along = $spine" for spine in (false, true)
    @testset "$name" for (name, built) in doubles()
        mine, theirs = copy(built), copy(built)
        one = begun(GrowArrow(mine; along = spine, rate_func = smooth))
        two = begun(AnimationGroup((GrowArrow(theirs[i]; along = spine, rate_func = smooth) for i in 1:2)...))
        for α in (0.0, 0.05, 0.37, 0.5, 0.9, 0.99)
            Janim.interpolate!(one, α)
            Janim.interpolate!(two, α)
            @test gap(points_of(mine), points_of(theirs)) < 1e-6
        end
        Janim.finish!(one)
        @test points_of(mine) == points_of(built)
    end
end

@testset "a double arrow grows from the middle towards both tips" begin
    double = DoubleArrow(2 * LEFT, 2 * RIGHT; buff = 0)
    a = begun(GrowArrow(double; rate_func = linear))
    for α in (0.25, 0.5, 0.75)
        Janim.interpolate!(a, α)
        @test isapprox(get_width(double), 4α; atol = 2e-5) && isapprox(get_center(double)[1], 0; atol = 1e-5)
    end
    # along: both halves on their shafts, out of the middle; scaled, off them
    double = CurvedDoubleArrow(S, E; angle = 1.8)
    finals, middle = [copy(h.points) for h in double.submobjects], get_start(double[1])
    a = begun(along(double; rate_func = linear))
    for α in (0.3, 0.5, 0.75, 0.95)
        Janim.interpolate!(a, α)
        @test all(i -> off_the_shaft(double[i].points, finals[i]) < 2e-5, 1:2)
        @test all(i -> norm(get_start(double[i]) - middle) < 1e-5, 1:2)
    end
    swollen = CurvedDoubleArrow(S, E; angle = 1.8)
    Janim.interpolate!(begun(GrowArrow(swollen; rate_func = linear)), 0.5)
    @test off_the_shaft(swollen[1].points, finals[1]) > 0.05
end

@testset "a lag staggers the two halves" begin
    double = DoubleArrow(S, E; path_arc = 1)
    a = begun(along(double; rate_func = linear, lag_ratio = 0.5))
    Janim.interpolate!(a, 0.4)
    reach(h) = Float64(norm(get_end(h) - get_start(h)))
    @test reach(double[1]) > reach(double[2]) + 0.1
end

@testset "in a play a double arrow ends on itself, along = $spine" for spine in (false, true)
    double = CurvedDoubleArrow(S, E; angle = -1.5)
    final = points_of(double)
    seen = Vector{Point3f}[]
    tl = Timeline(; fps = 30, sink = (_, _) -> push!(seen, points_of(double)))
    play!(tl, GrowArrow(double; along = spine), FadeIn(Dot()); run_time = 0.8)
    played = length(seen)
    wait!(tl, 0.1)
    @test gap(seen[played+1], seen[played]) <= gap(seen[played], seen[played-1]) + 1e-6
    @test seen[end] == final
end

@testset "a double arrow that became one arrow grows as that arrow" begin
    # the root holds the points then, and the halves are gone or hidden
    one = Arrow(S, E; buff = 0, path_arc = -1.4)
    became() = become!(DoubleArrow(S, E), one)
    function transformed()
        double = DoubleArrow(S, E; path_arc = 1)
        play!(Timeline(; fps = 10), Transform(double, copy(one)); run_time = 0.3)
        return double
    end
    for make in (became, transformed)
        ours, reference = make(), make()
        @test has_points(ours)
        a = begun(GrowArrow(ours; rate_func = smooth))
        b = begun(GrowFromPoint(reference, get_start(reference); rate_func = smooth))
        @test all(α -> pose!(a, α) == pose!(b, α), (0.0, 0.2, 0.5, 0.93, 1.0))
        a, b = begun(along(make(); rate_func = smooth)), begun(along(copy(one); rate_func = smooth))
        @test reads_a_spine(a)
        @test all(α -> gap(pose!(a, α), pose!(b, α)) < 1e-6, (0.1, 0.5, 0.9))
    end
end

@testset "a mobject without points says what to write" begin
    for m in (VGroup(Arrow(S, E), Arrow(E, S)), VGroup(Arrow(), Arrow(), Arrow()), Group(Arrow()))
        error = try
            GrowArrow(m)
            nothing
        catch e
            e
        end
        @test error isa ArgumentError && occursin("LaggedStart", error.msg)
    end
end

@testset "the same contours as Janim.py" begin
    arrows = Dict(
        "straight" => Arrow(Point3f(-2, -1, 0), Point3f(3, 1, 0)),
        "short" => Arrow(ORIGIN, Point3f(0.7, 0.1, 0)),
        "curved" => Arrow(Point3f(-2, 0, 0), Point3f(2, 0.5, 0); path_arc = 1.5),
        "the other way" => Arrow(Point3f(-2, 0, 0), Point3f(2, 0.5, 0); path_arc = -2.2),
        "nearly a turn" => Arrow(LEFT, RIGHT; path_arc = 4.5),
        "turned" => shift!(scale!(rotate!(Arrow(Point3f(-2, 0, 0), Point3f(2, 0.5, 0); path_arc = 1.5), 2.0), 0.6), Point3f(1, 2, 0)),
        "mirrored" => flip!(Arrow(Point3f(-2, 0, 0), Point3f(2, 0.5, 0); path_arc = 1.5)),
    )
    begun_ones = Dict(name => begun(along(a; rate_func = linear)) for (name, a) in arrows)
    lines = readlines(joinpath(@__DIR__, "data", "grow_arrow.tsv"))
    @test length(lines) == 1 + 7 * 4
    for line in lines[2:end]
        fields = split(line, '\t')
        points = pose!(begun_ones[fields[1]], parse(Float64, fields[2]))
        m = (length(points) - 9) ÷ 2
        # both ends of the first side, one handle of it, the tip, one handle of the second side
        here = [Float64(points[i][k]) for i in (1, 2, m, m + 2, m + 4, m + 6, m + 9, 2m + 7) for k in 1:2]
        @test maximum(abs, here - parse.(Float64, fields[3:end])) < 1e-6
    end
end

end

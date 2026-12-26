# `time_span = (start, stop)`: an animation keeps still until `start` seconds,
# does its whole motion by `stop` and holds the end (ManimGL's, which Janim.py
# has too).
#
#   julia --project=. test/test_time_span.jl
#
# The property, for every kind of animation: with the span (s, e) in a run of T
# seconds, the animation at α is the same animation without a span at
# clamp(αT − s, 0, e − s) / (e − s), to the bit, and it ends the same. The
# figures come from Janim.py: its tests/test_composition_timing.py and
# tests/test_numbers.py, and data/time_span.tsv (data/time_span.py writes it).
# No GPU.

using Janim
using Test

"Points, colours and widths of the family (a number's value, a tracker's too), to compare to the bit."
function _look(m::Mobject)
    seen = Vector{Float32}[]
    m isa DecimalNumber && push!(seen, Float32[get_value(m)])
    for x in get_family(m)
        x isa VMobject || continue
        push!(seen, collect(Iterators.flatten(x.points)), collect(Iterators.flatten(x.stroke_rgba)),
              collect(Iterators.flatten(x.fill_rgba)), copy(x.stroke_width))
    end
    return seen
end

_painted(m, colour, opacity = 1) = set_fill!(m; color = colour, opacity)
_square() = _painted(Square(), BLUE)
_row() = VGroup(_square(), shift!(_painted(Circle(), RED, 0.5), 3 * RIGHT), shift!(_square(), 2 * UP))

# An animation of one's own, written with the per-member hook alone.
mutable struct SlideRight <: Animation
    base::AnimBase
end
SlideRight(m; kw...) = SlideRight(AnimBase(; mobject = m, kw...))
Janim.interpolate_submobject(::SlideRight, sub::Mobject, from::Mobject, α::Real) =
    (sub isa VMobject && set_points!(sub, [p + Float32(α) * RIGHT for p in from.points]); nothing)

# Each entry builds its mobject anew and hands `kw` to the constructor.
const SPANNED = [
    "FadeIn" => (; kw...) -> FadeIn(_square(); shift = UP, kw...),
    "FadeOut" => (; kw...) -> FadeOut(_square(); shift = UP, kw...),
    "animate" => (; kw...) -> animate(_square(), (shift!, 2 * RIGHT), (rotate!, 1.0); kw...),
    "Transform" => (; kw...) -> Transform(_row(), VGroup(Circle(), Square()); lag_ratio = 0.3, path_arc = 1, kw...),
    "ReplacementTransform" => (; kw...) -> ReplacementTransform(_square(), Circle(); kw...),
    "TransformFromCopy" => (; kw...) -> TransformFromCopy(_square(), Circle(); kw...),
    "FadeTransform" => (; kw...) -> FadeTransform(_square(), Circle(); kw...),
    "TransformMatchingShapes" => (; kw...) -> TransformMatchingShapes(_row(), VGroup(Circle(), Square()); kw...),
    "TransformMatchingTex" => (; kw...) -> TransformMatchingTex(Tex("a + b"), Tex("b - a"); kw...),
    "ShowCreation" => (; kw...) -> ShowCreation(_row(); kw...),
    "ShowCreation(by_length)" => (; kw...) -> ShowCreation(_row(); by_length = true, kw...),
    "Uncreate" => (; kw...) -> Uncreate(_row(); kw...),
    "Write" => (; kw...) -> Write(_row(); kw...),
    "Unwrite" => (; kw...) -> Unwrite(_row(); kw...),
    "GrowFromCenter" => (; kw...) -> GrowFromCenter(_square(); kw...),
    "GrowArrow" => (; kw...) -> GrowArrow(Arrow(LEFT, RIGHT); kw...),
    "DrawCurvedArrow" => (; kw...) -> DrawCurvedArrow(LEFT, 2 * RIGHT; kw...),
    "SpinInFromNothing" => (; kw...) -> SpinInFromNothing(_square(); kw...),
    "Rotating" => (; kw...) -> Rotating(_square(), PI / 2; kw...),
    "Rotate" => (; kw...) -> Rotate(_row(), PI / 2; kw...),
    "MoveAlongPath" => (; kw...) -> MoveAlongPath(_square(), Line(LEFT, 2 * RIGHT); kw...),
    "UpdateFromAlphaFunc" => (; kw...) -> UpdateFromAlphaFunc(_square(), (m, a) -> move_to!(m, a * RIGHT); kw...),
    "Homotopy" => (; kw...) -> Homotopy((x, y, z, t) -> (x + t * y, y + t, z), _square(); kw...),
    "ApplyWave" => (; kw...) -> ApplyWave(_row(); kw...),
    "PhaseFlow" => (; kw...) -> PhaseFlow(p -> Point3f(-p[2], p[1], 0), _square(); kw...),
    "ApplyMatrix" => (; kw...) -> ApplyMatrix([1 1; 0 1], _square(); kw...),
    "Indicate" => (; kw...) -> Indicate(_square(); kw...),
    "Wiggle" => (; kw...) -> Wiggle(_square(); kw...),
    "FocusOn" => (; kw...) -> FocusOn(ORIGIN; kw...),
    "Flash" => (; kw...) -> Flash(ORIGIN; kw...),
    "Circumscribe" => (; kw...) -> Circumscribe(_square(); kw...),
    "CircleIndicate" => (; kw...) -> CircleIndicate(_square(); kw...),
    "ShowPassingFlash" => (; kw...) -> ShowPassingFlash(Circle(); kw...),
    "FlashAround" => (; kw...) -> FlashAround(_square(); kw...),
    "ShowPassingFlashAround" => (; kw...) -> ShowPassingFlashAround(_square(); kw...),
    "FlashyFadeIn" => (; kw...) -> FlashyFadeIn(_square(); kw...),
    "ShowPassingFlashWithThinningStrokeWidth" => (; kw...) -> ShowPassingFlashWithThinningStrokeWidth(Circle(); time_width = 0.4, kw...),
    "SpiralIn" => (; kw...) -> SpiralIn(_row(); kw...),
    "ShowIncreasingSubsets" => (; kw...) -> ShowIncreasingSubsets(_row(); kw...),
    "ShowSubmobjectsOneByOne" => (; kw...) -> ShowSubmobjectsOneByOne(_row(); kw...),
    "VFadeIn" => (; kw...) -> VFadeIn(_square(); kw...),
    "VFadeOut" => (; kw...) -> VFadeOut(_square(); kw...),
    "VFadeInThenOut" => (; kw...) -> VFadeInThenOut(_square(); kw...),
    "Blink" => (; kw...) -> Blink(_square(); times = 2, kw...),
    "BroadcastRipple" => (; kw...) -> BroadcastRipple(Circle(); n = 3, kw...),
    "CyclicReplace" => (; kw...) -> CyclicReplace(_square(), shift!(Circle(), RIGHT); kw...),
    "ClockPassesTime" => (; kw...) -> ClockPassesTime(Clock(); hours_passed = 3, kw...),
    "AddTextLetterByLetter" => (; kw...) -> AddTextLetterByLetter(TextMobject("span"); kw...),
    "RemoveTextLetterByLetter" => (; kw...) -> RemoveTextLetterByLetter(TextMobject("span"); kw...),
    "TypeWithCursor" => (; kw...) -> TypeWithCursor(TextMobject("span"), Rectangle(width = 0.1, height = 0.5); kw...),
    "UntypeWithCursor" => (; kw...) -> UntypeWithCursor(TextMobject("span"), Rectangle(width = 0.1, height = 0.5); kw...),
    "UntypeWithCursor without one" => (; kw...) -> UntypeWithCursor(TextMobject("span"); kw...),
    "ChangeDecimalToValue" => (; kw...) -> ChangeDecimalToValue(DecimalNumber(0), 10; kw...),
    "a DecimalNumber that morphs" => (; kw...) -> animate(DecimalNumber(1), (set_value!, 30); kw...),
    "LaggedStart" => (; kw...) -> LaggedStart(FadeIn(_square(); shift = UP), animate(shift!(Circle(), RIGHT), (shift!, 2 * UP)); lag_ratio = 0.4, kw...),
    "Succession" => (; kw...) -> (a = _square(); Succession(animate(a, (shift!, RIGHT)), animate(a, (shift!, 2 * UP)), FadeOut(a); kw...)),
    "LaggedStartMap" => (; kw...) -> LaggedStartMap(FadeIn, _row(); shift = UP, kw...),
    "an animation of one's own" => (; kw...) -> SlideRight(_row(); lag_ratio = 0.5, kw...),
]

@testset "time_span" begin

@testset "every animation moves inside its span and nowhere else" begin
    T, span = 2.0, (0.5, 1.5)
    s, e = span
    @testset "$name" for (name, build) in SPANNED
        spanned, plain = build(; run_time = T, time_span = span), build(; run_time = T)
        @test get_run_time(spanned) == get_run_time(plain) == T
        Janim.begin!(spanned)
        Janim.begin!(plain)
        m, reference = Janim.mobject_of(spanned), Janim.mobject_of(plain)
        same, moved = true, false
        start = _look(m)
        for k in 0:40
            α = k / 40
            Janim.interpolate!(spanned, α)
            Janim.interpolate!(plain, clamp(α * T - s, 0, e - s) / (e - s))
            same &= _look(m) == _look(reference)
            moved |= _look(m) != start
        end
        @test same
        @test moved                                       # there was something to place
        Janim.finish!(spanned)
        Janim.finish!(plain)
        @test _look(m) == _look(reference)
    end
end

@testset "the span lengthens a shorter run_time, and only that" begin
    @test get_run_time(FadeIn(Square(); time_span = (1, 2.5))) == 2.5
    @test get_run_time(FadeIn(Square(); run_time = 4, time_span = (1, 2.5))) == 4
    # play!'s run_time is the animation's, so the span still counts
    for (given, frames) in ((1, 25), (3, 30))
        tl = Timeline(; fps = 10)
        play!(tl, FadeIn(Square(); time_span = (1, 2.5)); run_time = given)
        @test tl.frames == frames
    end
    # a group counts a member's stop, and a Succession starts the next one after it
    @test get_run_time(AnimationGroup(FadeIn(Square(); time_span = (1, 2.5)), FadeIn(Circle()))) == 2.5
    @test get_run_time(Succession(FadeIn(Square(); time_span = (1, 2.5)), FadeIn(Circle()))) == 3.5
end

@testset "several animations of one play!, by the second" begin
    a, b, c = Dot(), Dot(), Dot()
    rows = NTuple{3,Float64}[]
    x(m) = round(Float64(get_center(m)[1]); digits = 3)
    tl = Timeline(; fps = 4, sink = (_, _) -> push!(rows, (x(a), x(b), x(c))))
    slide(m; kw...) = animate(m, (shift!, RIGHT); rate_func = linear, kw...)
    play!(tl, slide(a), slide(b; time_span = (1, 1.5)), slide(c; time_span = (1.5, 2.5)))
    @test [r[1] for r in rows] == [0.125, 0.375, 0.625, 0.875, 1, 1, 1, 1, 1, 1]
    @test [r[2] for r in rows] == [0, 0, 0, 0, 0.25, 0.75, 1, 1, 1, 1]
    @test [r[3] for r in rows] == [0, 0, 0, 0, 0, 0, 0.125, 0.375, 0.625, 0.875]
    @test all(m -> x(m) == 1, (a, b, c))
end

# Janim.py's tests/test_composition_timing.py, on a Timeline
@testset "a group's span places the whole group" begin
    x(m) = round(Float64(get_center(m)[1]); digits = 6)
    linearly(m, v; kw...) = animate(m, (shift!, v); rate_func = linear, kw...)

    # ManimGL's LaggedStart fix (b44ba3d4): still for half a second, then 2 units in the other half
    dot, xs = Dot(LEFT), Float64[]
    group = AnimationGroup(linearly(dot, 2 * RIGHT); time_span = (0.5, 1.0))
    @test get_run_time(group) == 1
    play!(Timeline(; fps = 10, sink = (_, _) -> push!(xs, x(dot))), group; run_time = 1)
    @test isapprox(xs, [-1, -1, -1, -1, -1, -0.8, -0.4, 0, 0.4, 0.8]; atol = 1e-6)
    @test x(dot) == 1

    # a Succession: its two turns share the second it was given
    first_dot, second, rows = Dot(LEFT), Dot(LEFT + UP), NTuple{2,Float64}[]
    play!(Timeline(; fps = 10, sink = (_, _) -> push!(rows, (x(first_dot), x(second)))),
          Succession(linearly(first_dot, RIGHT), linearly(second, RIGHT); time_span = (1.0, 2.0)))
    @test length(rows) == 20 && all(==((-1.0, -1.0)), rows[1:10])
    @test rows[11][1] > -1 && rows[15][2] == -1 && rows[17][2] > -1

    # a group inside a group
    inner, xs = Dot(LEFT), Float64[]
    play!(Timeline(; fps = 10, sink = (_, _) -> push!(xs, x(inner))),
          AnimationGroup(AnimationGroup(linearly(inner, 2 * RIGHT); time_span = (1.0, 2.0)), Wait(2.0)))
    @test xs[1:10] == fill(-1.0, 10) && xs[11] > -1

    # LaggedStartMap's span is the group's, not every member's
    dots, shown = VGroup((Dot(k * UP) for k in 0:2)...), Float32[]
    mapped = LaggedStartMap(FadeIn, dots; time_span = (1.0, 2.0))
    @test all(a -> a.base.time_span === nothing, mapped.animations) && mapped.base.time_span == (1.0, 2.0)
    play!(Timeline(; fps = 10, sink = (_, _) -> push!(shown, maximum(c[4] for c in dots[1].fill_rgba))), mapped)
    @test shown[1:10] == zeros(Float32, 10) && shown[12] > 0

    # control: no span, the clock of always
    dot = Dot(LEFT)
    group = LaggedStart(linearly(dot, 2 * RIGHT), Wait(0.5); lag_ratio = 0.5)
    Janim.begin!(group)
    for α in (0.1, 0.37, 0.8)
        Janim.interpolate!(group, α)
        @test x(dot) == round(-1 + 2 * min(1.0, α * group.max_end_time); digits = 6)
    end
end

# Janim.py's tests/test_numbers.py (ManimGL reads 0, 0, 0, 5, 8)
@testset "a counter applies its span once" begin
    function counted(; kw...)
        number = DecimalNumber(0)
        count = ChangeDecimalToValue(number, 10; kw...)
        Janim.begin!(count)
        return [round((Janim.interpolate!(count, α); get_value(number)); digits = 6) for α in (0.1, 0.25, 0.5, 0.75, 0.9)]
    end
    @test counted(; time_span = (0.5, 1.0)) == [0, 0, 0, 5, 8]
    @test counted(; time_span = (0.0, 0.5), rate_func = smooth) ==
          [round(10 * smooth(0.2); digits = 6), round(10 * smooth(0.5); digits = 6), 10, 10, 10]
end

@testset "it closes where it closes without a span" begin
    # VFadeInThenOut lands on the top of there_and_back, α = 0.5 of its motion
    # and not of the run: it hands the mobject back at its own opacity
    square = _painted(Square(), BLUE, 0.7)
    before = _look(square)
    play!(Timeline(; fps = 10), VFadeInThenOut(square; time_span = (1, 2)))
    @test _look(square) == before
    # a FadeOut hands it back as it was; a number ends as the number itself
    play!(Timeline(; fps = 10), FadeOut(square; shift = UP, time_span = (1, 2)))
    @test _look(square) == before
    number = DecimalNumber(1)
    play!(Timeline(; fps = 10), animate(number, (set_value!, 30); time_span = (0.2, 0.7)))
    @test get_value(number) == 30 && length(number.group.submobjects) == length(DecimalNumber(30).group.submobjects)
end

@testset "a span that is not one fails when the animation is built" begin
    for bad in ((2, 1), (1, 1), (-1, 2), (0, NaN), (0, Inf), (1,), (1, 2, 3), 3)
        @test_throws ArgumentError FadeIn(Square(); time_span = bad)
    end
    @test_throws ArgumentError AnimationGroup(FadeIn(Square()); time_span = (2, 1))
    @test FadeIn(Square(); time_span = [1, 2]).base.time_span === (1.0, 2.0)
    @test FadeIn(Square()).base.time_span === nothing
end

@testset "the same values as Janim.py" begin
    window = (; run_time = 2, time_span = (0.5, 1.5))
    cases = Dict(SPANNED)
    function reading(m)
        m isa DecimalNumber && return Float64[get_value(m), 0, 0, 0, 0]
        c = get_center(m)
        inked = [x for x in get_family(m) if has_points(x)]
        ink = sum(x -> Float64(x.stroke_rgba[1][4]) + Float64(x.fill_rgba[1][4]), inked)
        return Float64[c[1], c[2], get_width(m), get_height(m), ink]
    end
    lines = readlines(joinpath(@__DIR__, "data", "time_span.tsv"))
    @test length(lines) == 1 + 19 * 9
    name, anim = "", nothing
    for line in lines[2:end]
        fields = split(line, '\t')
        if fields[1] != name
            name = fields[1]
            anim = cases[name](; window...)
            Janim.begin!(anim)
        end
        Janim.interpolate!(anim, parse(Float64, fields[2]))
        here, there = reading(Janim.mobject_of(anim)), parse.(Float64, fields[3:end])
        same = maximum(abs, here - there) < 2e-5
        same || @info "differs from Janim.py" name alpha = fields[2] here there
        @test same
    end
end

end

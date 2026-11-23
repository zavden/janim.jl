# The composed animations of course 4.2: what each one does, frame by frame.
#
# A port of Janim.py's tests/test_composed_animations.py, with its pinned
# numbers. No scene is rendered: every test drives an animation through its
# own life cycle (`begin!`, `interpolate!`, `finish!`) and reads the mobjects
# back. Run it alone with `julia --project test/test_composed_animations.jl`.

using Janim
using Test

_visible(glyphs) = [maximum(c[4] for c in g.fill_rgba) > 0 for g in glyphs]

@testset "Composed animations" begin
    @testset "AddTextWordByWord shows whole words" begin
        line = "hello brave new  world"
        text = TextMobject(line; size = 0.5)
        animation = AddTextWordByWord(text, line)
        @test length.(animation.children) == [5, 5, 3, 5]
        @test abs(get_run_time(animation) - 0.2 * 4) < 1e-12
        begin!(animation)
        interpolate!(animation, 0.3)                 # ceil(0.3 · 4) = 2 words
        @test _visible(text.submobjects) == [fill(true, 10); fill(false, 8)]
        interpolate!(animation, 0.76)                # ceil(0.76 · 4) = 4 words
        @test all(_visible(text.submobjects))
        interpolate!(animation, 0.01)
        @test _visible(text.submobjects) == [fill(true, 5); fill(false, 13)]
        finish!(animation)
        @test all(_visible(text.submobjects))
        # the letter-by-letter reveal is a different thing: one glyph per step
        letters = AddTextLetterByLetter(TextMobject("hello brave"; size = 0.5))
        begin!(letters)
        interpolate!(letters, 0.3)
        @test sum(_visible(letters.base.mobject.submobjects)) == ceil(Int, 0.3 * 10)
        # the glyphs do not remember the spaces: the string is asked for, and checked
        @test_throws ArgumentError AddTextWordByWord(text)
        @test_throws ArgumentError AddTextWordByWord(text, "hello brave")
    end

    @testset "AddTextWordByWord on a group uses its children" begin
        group = VGroup(Square(), Circle(), Triangle())
        animation = AddTextWordByWord(group; time_per_word = 0.5)
        @test length.(animation.children) == [1, 1, 1]
        @test abs(get_run_time(animation) - 1.5) < 1e-12
        @test_throws ArgumentError AddTextWordByWord(VGroup())
    end

    @testset "RemoveTextLetterByLetter erases from the end and hands back" begin
        text = TextMobject("erase me"; size = 0.5)
        count = length(text)
        animation = RemoveTextLetterByLetter(text)
        @test is_remover(animation)
        @test abs(get_run_time(animation) - max(0.5, count * 0.06)) < 1e-12
        begin!(animation)
        @test all(_visible(text.submobjects))
        interpolate!(animation, 0.25)
        shown = ceil(Int, 0.75 * count)
        @test _visible(text.submobjects) == [fill(true, shown); fill(false, count - shown)]
        interpolate!(animation, 0.99)
        @test _visible(text.submobjects) == [true; fill(false, count - 1)]
        finish!(animation)
        # like Uncreate, the mobject comes back intact
        @test all(_visible(text.submobjects))
    end

    @testset "UntypeWithCursor follows the last glyph left" begin
        text = TextMobject("abcdef"; size = 0.5)
        cursor = Rectangle(; width = 0.05, height = 0.4)
        animation = UntypeWithCursor(text, cursor)
        @test animation isa AnimationGroup
        begin!(animation)
        interpolate!(animation, 0.5)
        left = text[ceil(Int, 0.5 * 6)]
        gap = get_left(cursor)[1] - get_right(left)[1]
        @test abs(gap - 0.1) < 1e-5
        @test abs(get_y(cursor) - get_y(left)) < 1e-5
        interpolate!(animation, 0.6)                 # ceil(0.4 · 6) = 3 glyphs left
        @test abs(get_left(cursor)[1] - get_right(text[3])[1] - 0.1) < 1e-5
        interpolate!(animation, 1.0)
        @test isapprox(get_center(cursor), get_center(text[1]); atol = 1e-6)
        finish!(animation)
        @test all(_visible(text.submobjects))
        @test UntypeWithCursor(TextMobject("ab")) isa RemoveTextLetterByLetter
    end

    @testset "ApplyPointwiseFunctionToCenter moves without deforming" begin
        square = shift!(Square(; side_length = 1.5), RIGHT + 0.5 * UP)
        width, height = get_width(square), get_height(square)
        center = get_center(square)
        animation = ApplyPointwiseFunctionToCenter(p -> 2 * p + DOWN, square)
        @test get_run_time(animation) == 1.0
        begin!(animation)
        finish!(animation)
        @test isapprox(get_center(square), 2 * center + DOWN; atol = 1e-6)
        @test abs(get_width(square) - width) < 1e-6
        @test abs(get_height(square) - height) < 1e-6
    end

    @testset "the thinning flash is CE's linspace without the empty copy" begin
        circle = set_stroke!(Circle(); width = 6)
        animation = ShowPassingFlashWithThinningStrokeWidth(circle; n_segments = 10,
                                                           time_width = 0.3, run_time = 2)
        flashes = animation.animations
        @test length(flashes) == 9
        @test all(f -> f isa VShowPassingFlash, flashes)
        widths = [Float64(f.base.mobject.stroke_width[1]) for f in flashes]
        @test isapprox(widths, collect(range(0, 6; length = 10))[1:9]; atol = 1e-6)
        @test isapprox([f.time_width for f in flashes],
                       collect(range(0.3, 0; length = 10))[1:9])
        @test all(f -> f.base.mobject !== circle && get_run_time(f) == 2, flashes)
        @test length(ShowPassingFlashWithThinningStrokeWidth(circle; n_segments = 1).animations) == 1
        # NumPy's linspace, to the bit (CE's, and Janim.py's)
        @test [f.time_width for f in flashes] ==
              [0.3, 0.26666666666666666, 0.23333333333333334, 0.19999999999999998,
               0.16666666666666666, 0.13333333333333333, 0.09999999999999998,
               0.06666666666666665, 0.033333333333333326]
    end

    @testset "SpiralIn starts far and ends exactly where it was" begin
        shapes = VGroup(
            set_fill!(Square(; side_length = 0.8); opacity = 0.5),
            set_fill!(shift!(Circle(; radius = 0.4), 2 * RIGHT); opacity = 1.0),
            shift!(Triangle(), 2 * UP),
        )
        points = [copy(s.points) for s in shapes]
        fills = [copy(s.fill_rgba) for s in shapes]
        centers = [get_center(s) for s in shapes]
        center = get_center(shapes)
        animation = SpiralIn(shapes; scale_factor = 4)
        # building it moves nothing (CE moves the shapes in __init__)
        @test all(s.points == p for (s, p) in zip(shapes, points))
        begin!(animation)                   # α 0: four times further out, transparent
        for (s, final) in zip(shapes, centers)
            @test isapprox(get_center(s), final + (final - center) * 4; atol = 1e-4)
            @test maximum(c[4] for c in s.fill_rgba) == 0
        end
        interpolate!(animation, 0.5)        # orientation kept: a translated copy
        for (s, before) in zip(shapes, points)
            offset = s.points .- before
            @test all(o -> isapprox(o, offset[1]; atol = 1e-4), offset)
        end
        interpolate!(animation, 0.15)       # fades in over the first 30 %
        expected_fade = min(1.0, animation.base.rate_func(0.15) / 0.3)
        @test abs(shapes[2].fill_rgba[1][4] - expected_fade) < 1e-6
        finish!(animation)
        for (s, before, fill) in zip(shapes, points, fills)
            @test s.points == before
            @test s.fill_rgba == fill
        end
    end

    @testset "SpiralIn flies a surface too, and fades only the vector members" begin
        group = Group(shift!(Square(; side_length = 0.5), LEFT), Dot3D(RIGHT; radius = 0.2))
        dot_points = copy(group[2].points)
        animation = SpiralIn(group; scale_factor = 3)
        begin!(animation)
        interpolate!(animation, 0.5)
        @test !isapprox(get_center(group[2]), RIGHT; atol = 0.1)        # it flies
        @test all(c -> c[4] == 1, group[2].rgba)                        # and keeps its colour
        finish!(animation)
        @test group[2].points == dot_points
    end

    @testset "SpiralIn without children flies as one piece" begin
        square = shift!(Square(), RIGHT)
        animation = SpiralIn(square)
        begin!(animation)
        interpolate!(animation, 0.4)
        finish!(animation)
        @test isapprox(get_center(square), RIGHT; atol = 1e-6)
    end

    @testset "FlashyFadeIn is a fade and an outline flash" begin
        circle = set_stroke!(set_fill!(Circle(); opacity = 0.7); width = 1)
        animation = FlashyFadeIn(circle; stroke_width = 3.0)
        fade, flash = animation.animations
        @test fade.base.mobject === circle
        @test flash.base.mobject !== circle
        @test flash.base.mobject.fill_rgba[1][4] == 0
        @test flash.base.mobject.stroke_width[1] == 3
        @test flash.time_width == 1.0
    end

    @testset "the …Around family runs its gesture on a rectangle" begin
        for (make, kind) in ((ShowPassingFlashAround, VShowPassingFlash),
                             (ShowCreationThenDestructionAround, ShowCreation),
                             (ShowCreationThenFadeAround, Succession))
            square = Square(; side_length = 1.0)
            animation = make(square; buff = 0.2, stroke_width = 3.0)
            @test animation isa AnimationOnSurroundingRectangle
            @test animation.animations[1] isa kind
            rectangle = animation.rectangle
            @test abs(get_width(rectangle) - 1.4) < 1e-6
            @test rectangle.stroke_width[1] == 3
            # placed again on the mobject when it begins, before its snapshot
            shift!(square, 2 * LEFT)
            begin!(animation)
            inner = animation.animations[1]
            first_one = inner isa Succession ? inner.animations[1] : inner
            @test isapprox(get_center(first_one.base.starting_mobject), get_center(square);
                           atol = 1e-6)
            finish!(animation)
        end
    end

    @testset "ClockPassesTime turns both hands" begin
        clock = Clock(; radius = 1.0)
        animation = ClockPassesTime(clock; hours_passed = 3)
        @test animation isa AnimationGroup
        @test get_run_time(animation) == 5.0
        begin!(animation)
        interpolate!(animation, 0.5)     # an hour and a half: the minute hand at six
        tip = clock[3].points[end]
        @test isapprox(tip / sqrt(sum(abs2, tip)), DOWN; atol = 1e-5)
        finish!(animation)
        hour_tip, minute_tip = clock[2].points[end], clock[3].points[end]
        @test isapprox(hour_tip / sqrt(sum(abs2, hour_tip)), RIGHT; atol = 1e-5)
        @test isapprox(minute_tip / sqrt(sum(abs2, minute_tip)), UP; atol = 1e-5)
        # every part runs the whole run_time: the hands finish at any length
        long = Clock(; radius = 1.0)
        late = ClockPassesTime(long; hours_passed = 3, run_time = 10)
        begin!(late)
        interpolate!(late, 1.0)
        tip = long[2].points[end]
        @test isapprox(tip / sqrt(sum(abs2, tip)), RIGHT; atol = 1e-5)
        @test_throws ArgumentError ClockPassesTime(Circle())
    end

    @testset "the Around family leaves nothing on the stage" begin
        # GL's ShowCreationThenDestruction is a ShowPassingFlash, a remover: the
        # rectangle must not stay behind, collapsed, one more per call
        for make in (ShowPassingFlashAround, ShowCreationThenDestructionAround, ShowCreationThenFadeAround)
            tl = Janim.Timeline(; fps = 15)
            circle = Circle()
            add!(tl, circle)
            play!(tl, make(circle))
            @test length(tl.mobjects) == 1 && tl.mobjects[1] === circle
        end
    end
end

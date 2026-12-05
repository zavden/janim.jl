# What `play!` puts on stage and when, and how a scene runs its clock: the port
# of Janim.py's round over ManimGL's composed animations (its
# tests/test_composition_timing.py, test_scene_staging.py and
# test_render_frame_motion.py, with their cases).
#
# - A `Succession` brings each turn's mobjects on stage when that turn begins
#   (a new one on top, one already on stage left where it is), and runs every
#   turn in order, even one shorter than a frame; `finish!` closes them all.
#
# The scenes here draw nothing: `capture_t` far ahead keeps every frame off
# the GPU, so `play!` runs its real loop (adding, beginning, interpolating,
# finishing, cleaning up) and a `frame_hook` reads the stage after each frame.
# Building a `Scene` still opens the process's render VM, so the file needs a
# GPU (or `JANIM_HEADLESS=1`). Run it alone with
# `julia --project test/test_scene_round.jl`.

using Janim
using Test

"A scene that simulates every frame and draws none."
function _quiet_scene(; fps::Int = 10)
    scene = Scene(; fps, resolution = (64, 36), progress = false)
    scene.capture_t = 1.0e9
    return scene
end

"Run `f(scene)` on a quiet scene and close it whatever happens."
function _with_scene(f; kw...)
    scene = _quiet_scene(; kw...)
    try
        return f(scene)
    finally
        close(scene)
    end
end

"Whether `m` is on the stage: a root or inside one."
_on_stage(scene, m) = any(r -> r === m || any(x -> x === m, get_family(r)), scene.mobjects)

_x(m) = round(Float64(get_center(m)[1]); digits = 6)
_stroke_alpha(m) = maximum(c[4] for c in m.stroke_rgba)

function _white_square(x)
    s = Square(; side_length = 0.5)
    set_fill!(s; color = "#FFFFFF", opacity = 1)
    shift!(s, x * RIGHT)
    return s
end

@testset "Scene round" begin

@testset "Succession" begin
    @testset "each turn brings its mobject at its turn" begin
        # Succession(FadeIn(a), FadeIn(b), FadeIn(c)) over 3 s at 10 fps: b is
        # off stage in frames 1-10 and c in frames 1-20 (they used to sit there
        # at full opacity until their turn, vanish, and fade in again)
        _with_scene() do scene
            a, b, c = _white_square(-2), _white_square(0), _white_square(2)
            rows = NTuple{3,Bool}[]
            scene.frame_hook = s -> push!(rows, (_on_stage(s, a), _on_stage(s, b), _on_stage(s, c)))
            play!(scene, Succession(FadeIn(a), FadeIn(b), FadeIn(c)); run_time = 3)
            @test length(rows) == 30
            @test all(first, rows)
            @test [r[2] for r in rows] == [fill(false, 10); fill(true, 20)]
            @test [r[3] for r in rows] == [fill(false, 20); fill(true, 10)]
            # each arrives on top, in its turn's order, and all end opaque
            @test scene.mobjects[end-2:end] == [a, b, c]
            @test all(m -> minimum(c[4] for c in m.fill_rgba) == 1, (a, b, c))
        end
        # the same on a Timeline, the other stage
        a, b = _white_square(-1), _white_square(1)
        seen = Bool[]
        tl = Timeline(; fps = 10, sink = (mobs, _) -> push!(seen, any(m -> m === b, mobs)))
        play!(tl, Succession(FadeIn(a), FadeIn(b)); run_time = 2)
        @test seen == [fill(false, 10); fill(true, 10)]
    end

    @testset "what was on stage stays on stage" begin
        # A later turn whose mobject the scene already holds changes nothing on
        # the stage before its turn, and one that brings a new mobject brings
        # it at its turn only
        _with_scene() do scene
            shown, dot = Square(), Dot(LEFT)
            add!(scene, shown)
            seen = Tuple{Bool,Float32,Bool}[]
            scene.frame_hook = s -> push!(seen, (_on_stage(s, shown), _stroke_alpha(shown), _on_stage(s, dot)))
            play!(scene, Succession(Wait(1), FadeOut(shown), FadeIn(dot)); run_time = 3)
            @test all(r -> r[1], seen[1:10])
            @test length(Set(r[2] for r in seen[1:10])) == 1      # untouched during the wait
            @test [r[3] for r in seen] == [fill(false, 20); fill(true, 10)]
            @test scene.mobjects == Mobject[dot]
        end
        # a Succession over ONE mobject brings it with its first turn, once
        _with_scene() do scene
            trav = Dot()
            play!(scene, Succession(
                FadeIn(trav),
                ApplyMethod(trav, (shift!, RIGHT)),
                ApplyMethod(trav, (shift!, UP)),
            ); run_time = 1.5)
            @test isapprox(get_center(trav), Point3f(RIGHT + UP); atol = 1e-6)
            @test count(m -> m === trav, scene.mobjects) == 1
        end
    end

    @testset "every turn runs, even one shorter than a frame" begin
        # five shifts in 0.2 s at 10 fps (two frames): all five, in order. The
        # turns jumped by index, so the third and the fifth never ran
        _with_scene() do scene
            dots = [Dot(UP * k) for k in 0:4]
            add!(scene, dots...)
            play!(scene, Succession((ApplyMethod(d, (shift!, RIGHT)) for d in dots)...); run_time = 0.2)
            @test _x.(dots) == fill(1.0, 5)
        end
        # skipped (what `--from` does before its label): finish! closes every
        # turn, and the last one's mobject comes on stage
        _with_scene() do scene
            dots = [Dot(UP * k) for k in 0:2]
            late = Square()
            add!(scene, dots...)
            scene.skipping = true
            play!(scene, Succession((ApplyMethod(d, (shift!, RIGHT)) for d in dots)..., FadeIn(late)); run_time = 4)
            @test _x.(dots) == fill(1.0, 3)
            @test _on_stage(scene, late) && _stroke_alpha(late) == 1
        end
    end
end

end

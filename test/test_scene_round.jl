# What `play!` puts on stage and when, and how a scene runs its clock: the port
# of Janim.py's round over ManimGL's composed animations (its
# tests/test_composition_timing.py, test_scene_staging.py and
# test_render_frame_motion.py, with their cases).
#
# - A `Succession` brings each turn's mobjects on stage when that turn begins
#   (a new one on top, one already on stage left where it is), and runs every
#   turn in order, even one shorter than a frame; `finish!` closes them all.
# - Animating a part of something on stage (`text["x"]`, a slice) leaves the
#   stage as it is: the parent stays a root and the part keeps its draw
#   order. A group of roots, a group with updaters or with a new member of
#   its own is still added, and so is a view that `begin!` pads.
# - TransformMatchingTex/Shapes decide which part goes where when they are
#   built and copy the parts when they begin (and only once until their
#   clean-up).
# - With a composition mounted, what an animation builds for itself (an
#   outline, lines, a disc, rings, copies: whatever names a `drawn_with`) is
#   drawn in the first layer that draws what it decorates, the top plain layer
#   for a point, with a warning when there is none; a later turn of a
#   Succession shows its own at its turn.
# - A play skipped before the label of `--from` jumps to its end, ticks the
#   updaters frame by frame without drawing, then finishes (ManimGL 1.7's
#   order); a skipped wait runs its frames. The skipped run then matches the
#   full one after the label.
# - `render_frame_motion` takes its n sub-exposures from ONE run on the
#   scene's clock, spread over `shutter / fps` and centred on the frame at t:
#   each frame's dt is split at them and the playing animation is sampled at
#   each instant, forward only. It used to call `render_frame` per instant,
#   which snaps to the frame grid: a double image, and n runs of the scene.
#   These tests render (256×144); the references are stills of the same bar
#   placed by hand where each exposure should see it, averaged in linear
#   light.
#
# The scenes here draw nothing but those stills: `capture_t` far ahead keeps
# every frame off the GPU, so `play!` runs its real loop (adding, beginning,
# interpolating, finishing, cleaning up) and a `frame_hook` reads the stage
# after each frame.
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

"Every mobject on the stage, by identity: the roots and their families."
function _stage_members(scene)
    members = IdDict{Mobject,Nothing}()
    for r in scene.mobjects
        members[r] = nothing
        for x in get_family(r)
            members[x] = nothing
        end
    end
    return members
end
_stroke_alpha(m) = maximum(c[4] for c in m.stroke_rgba)

_with_points(m) = m isa VMobject && has_points(m)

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

@testset "Part views" begin
    @testset "animating a formula part keeps its parent" begin
        _with_scene() do scene
            text = TextMobject("x + y")
            other = Square()
            add!(scene, text, other)
            play!(scene, animate(text["x"], m -> set_color!(m; color = RED)); run_time = 0.2)
            @test scene.mobjects == Mobject[text, other]
            @test isapprox(collect(text[1].fill_rgba[1][1:3]), collect(color_to_rgb(RED)); atol = 1e-3)
        end
    end

    @testset "a slice keeps the draw order; other groups are still added" begin
        # the bulb: the glass first, the filament on top; animating the glass
        # must not draw it last
        _with_scene() do scene
            glass = Circle(; radius = 1.0)
            set_fill!(glass; opacity = 1.0)
            filament = Square(; side_length = 0.4)
            set_fill!(filament; opacity = 1.0)
            bulb = VGroup(glass, filament)
            add!(scene, bulb)
            play!(scene, animate(bulb[1:1], m -> set_fill!(m; color = RED)); run_time = 0.2)
            @test scene.mobjects == Mobject[bulb]
            @test bulb.submobjects == Mobject[glass, filament]
        end
        # the controls: the groups that are still added.
        # A view with an updater of its own: added, or the updater never runs
        _with_scene() do scene
            text = TextMobject("ab")
            add!(scene, text)
            view = text["a"]
            add_updater!(view, (m, dt) -> nothing)
            play!(scene, animate(view, (shift!, UP)); run_time = 0.2)
            @test any(m -> m === view, scene.mobjects)
        end
        # a group of roots becomes their root, drawn last (unchanged on purpose)
        _with_scene() do scene
            a, b, c = Square(), Circle(), shift!(Square(), RIGHT)
            add!(scene, a, b, c)
            group = VGroup(a, b)
            play!(scene, animate(group, (shift!, UP)); run_time = 0.2)
            @test scene.mobjects == Mobject[c, group]
        end
        # a group with a new member is added
        _with_scene() do scene
            text = TextMobject("ab")
            add!(scene, text)
            group = VGroup(text["a"].submobjects..., Square())
            play!(scene, FadeIn(group); run_time = 0.2)
            @test any(m -> m === group, scene.mobjects)
        end
        # and a FadeOut of a part still takes the part off the stage
        _with_scene() do scene
            text = TextMobject("ab")
            add!(scene, text)
            first, second = text[1], text[2]
            play!(scene, FadeOut(text["a"]); run_time = 0.2)
            members = _stage_members(scene)
            @test !haskey(members, first) && haskey(members, second)
        end
    end

    # Transform(text["x"], three squares): begin! pads the view with two
    # members of its own (align_data!). Per frame, how many of the view's
    # members with points are on stage.
    function _drawn_members_of_a_padded_view(wrap, run_time)
        return _with_scene() do scene
            text = TextMobject("x + y")
            add!(scene, text)
            view = text["x"]
            target = VGroup((shift!(Square(; side_length = 0.3), RIGHT * k) for k in 0:2)...)
            shift!(target, DOWN)
            seen = Int[]
            scene.frame_hook = s -> push!(seen, count(m -> has_points(m) && haskey(_stage_members(s), m),
                                                      get_family(view)))
            play!(scene, wrap(Transform(view, target)); run_time)
            return seen
        end
    end

    @testset "a part view that begin! pads is drawn" begin
        # play! looked at the view before begin!, when its one member was a
        # glyph the text draws; begin! then gave it two more. ManimGL's
        # begin_animations looks after begin, and so does play! now
        @test _drawn_members_of_a_padded_view(identity, 0.3) == [3, 3, 3]
        # the same view padded by the second turn of a Succession: one member
        # (the glyph) through the first turn, the three from the turn that pads it
        wrap = a -> Succession(FadeIn(shift!(Square(), 2UP)), a)
        @test _drawn_members_of_a_padded_view(wrap, 1.0) == [fill(1, 5); fill(3, 5)]
    end
end

@testset "Matching transforms copy in begin!" begin
    function _parts()
        source = VGroup(
            Square(; side_length = 0.6),
            shift!(Circle(; radius = 0.3), RIGHT),
            shift!(scale!(Triangle(), 0.3), 2RIGHT),
        )
        target = VGroup(Circle(; radius = 0.3), shift!(Square(; side_length = 0.6), RIGHT))
        shift!(target, 2DOWN)
        return source, target
    end

    @testset "built, then the source moves, then played" begin
        # the morph starts from where the source IS: it started from where it
        # was when built, against the engine's rule (snapshot in begin!)
        _with_scene() do scene
            source, target = _parts()
            add!(scene, source)
            morph = TransformMatchingShapes(source, target)
            play!(scene, animate(source, (shift!, 3LEFT)))
            play!(scene, morph)
            starts = [a.base.starting_mobject for a in morph.group.animations]
            @test isapprox(get_center(starts[1]), get_center(source[1]); atol = 1e-5)
            @test isapprox(get_center(starts[2]), get_center(source[2]); atol = 1e-5)
            @test count(m -> m === target, scene.mobjects) == 1
            @test !any(m -> m === source, scene.mobjects)
            @test morph.base.mobject.submobjects == Mobject[Janim.mobject_of(a) for a in morph.group.animations]
        end
        # the same with TransformMatchingTex, by keys
        _with_scene() do scene
            source, target = Tex("a+b"), shift!(Tex("b+a"), DOWN)
            add!(scene, source)
            morph = TransformMatchingTex(source, target)
            play!(scene, animate(source, (shift!, 3LEFT)))
            play!(scene, morph)
            @test all(a -> get_center(a.base.starting_mobject)[1] < -2, morph.group.animations[1:2])
        end
        # control: a group built by hand (the five-argument form) plays as
        # built, its copies taken when it was built
        _with_scene() do scene
            source, target = _parts()
            add!(scene, source)
            mine = Transform(copy(source[1]), copy(target[2]))
            built = Janim.mobject_of(mine)
            group = AnimationGroup(mine, FadeOut(copy(source[2])))
            morph = TransformMatchingTex(group.base, group, source, target, Janim._HiddenStyle[])
            play!(scene, animate(source, (shift!, 3LEFT)))
            play!(scene, morph)
            @test morph.group.animations[1] === mine && Janim.mobject_of(mine) === built
            @test isapprox(get_center(mine.base.starting_mobject), Point3f(0, 0, 0); atol = 1e-5)
            @test count(m -> m === target, scene.mobjects) == 1
        end
    end

    @testset "inside a Succession it sees the previous turn" begin
        _with_scene() do scene
            source, target = _parts()
            add!(scene, source)
            morph = TransformMatchingShapes(source, target)
            rows = Bool[]
            scene.frame_hook = s -> push!(rows, _on_stage(s, morph.base.mobject))
            play!(scene, Succession(ApplyMethod(source, (shift!, 3LEFT)), morph); run_time = 2)
            @test rows == [fill(false, 10); fill(true, 10)]
            start = morph.group.animations[1].base.starting_mobject
            @test isapprox(get_center(start), get_center(source[1]); atol = 1e-5)
            @test isapprox(get_center(source[1]), Point3f(-3, 0, 0); atol = 1e-5)
            @test count(m -> m === target, scene.mobjects) == 1
        end
    end

    @testset "begun twice it keeps its copies" begin
        # begin!, finish!, begin! again (a Succession driven back across its
        # turn does it): the second begin! must not copy the source the first
        # one hid, or the copies come out transparent
        white(m) = set_fill!(m; color = "#FFFFFF", opacity = 1)
        source = VGroup(white(Square(; side_length = 0.6)), shift!(white(Circle(; radius = 0.3)), RIGHT))
        target = VGroup(white(Circle(; radius = 0.3)), shift!(white(Square(; side_length = 0.6)), RIGHT))
        morph = TransformMatchingShapes(source, shift!(target, 2DOWN))
        begin!(morph)
        copies = copy(morph.base.mobject.submobjects)
        interpolate!(morph, 0.5)
        finish!(morph)
        begin!(morph)
        interpolate!(morph, 0.0)
        alphas = [maximum(c[4] for c in m.fill_rgba) for m in morph.base.mobject.submobjects]
        @test alphas == [1, 1]
        @test morph.base.mobject.submobjects == copies
        @test all(part -> maximum(c[4] for c in part.fill_rgba) == 0, source.submobjects)   # still hidden
    end
end

@testset "What an animation builds for itself, under a composition" begin
    indications = (
        ("Circumscribe", t -> Circumscribe(t)),
        ("FlashAround", t -> FlashAround(t)),
        ("FlashUnder", t -> FlashUnder(t)),
        ("Flash", t -> Flash(t)),
        ("FocusOn", t -> FocusOn(t)),
        ("ShowPassingFlashAround", t -> ShowPassingFlashAround(t)),
        ("ShowCreationThenFadeAround", t -> ShowCreationThenFadeAround(t)),
        ("ShowCreationThenDestructionAround", t -> ShowCreationThenDestructionAround(t)),
        ("CircleIndicate", t -> CircleIndicate(t)),
        ("BroadcastRipple", t -> BroadcastRipple(t; n = 2, run_time = 0.6)),
        ("ShowPassingFlashWithThinningStrokeWidth", t -> ShowPassingFlashWithThinningStrokeWidth(t; n_segments = 3)),
    )

    @testset "indications draw in the layer of their target" begin
        @testset "$name" for (name, make) in indications
            _with_scene() do scene
                target = set_fill!(Square(); opacity = 0.5)
                below = shift!(Square(), 3LEFT)
                home, other = Layer(target), Layer(below)
                use_composition!(scene, Composition(home, other))
                seen = Vector{Mobject}[]
                scene.frame_hook = s -> push!(seen, [m for m in home.content if m !== target])
                play!(scene, make(target); run_time = 0.6)
                extras = reduce(vcat, seen)
                @test !isempty(extras) && all(m -> any(_with_points, get_family(m)), extras)
                @test other.content == Mobject[below]       # the other layer is untouched
                @test home.content == Mobject[target]       # and nothing is left behind
            end
        end
        # FlashyFadeIn files its flash, not the mobject that fades in
        _with_scene() do scene
            target = Square()
            layer = Layer(target)
            use_composition!(scene, Composition(layer))
            seen = Int[]
            scene.frame_hook = s -> push!(seen, length(layer.content))
            play!(scene, FlashyFadeIn(target); run_time = 0.4)
            @test maximum(seen) == 2 && layer.content == Mobject[target]
        end
        # control: what the scene adds is still drawn only when a layer holds it
        _with_scene() do scene
            layer = Layer(Square())
            use_composition!(scene, Composition(layer))
            new = Circle()
            play!(scene, FadeIn(new); run_time = 0.2)
            @test !haskey(Janim._family_set(layer.content), new)
            @test any(m -> m === new, scene.mobjects)
        end
        # control: an outline a layer holds already (a scene that files its
        # own additions) is not placed again
        _with_scene() do scene
            target = Square()
            first_layer, second_layer = Layer(target), Layer(Circle())
            use_composition!(scene, Composition(first_layer, second_layer))
            gesture = Circumscribe(target)
            push!(second_layer.content, Janim.mobject_of(gesture))
            seen = NTuple{2,Int}[]
            scene.frame_hook = s -> push!(seen, (length(first_layer.content), length(second_layer.content)))
            play!(scene, gesture; run_time = 0.4)
            @test Set(seen) == Set([(1, 2)])
        end
        # control: without a composition nothing changes
        _with_scene() do scene
            target = Square()
            add!(scene, target)
            seen = Int[]
            scene.frame_hook = s -> push!(seen, length(s.mobjects))
            play!(scene, Circumscribe(target); run_time = 0.4)
            @test Set(seen) == Set([2]) && scene.mobjects == Mobject[target]
        end
    end

    @testset "a point, a matte's coverage, no layer at all" begin
        # a Flash at a point goes to the top PLAIN layer: not a masked one, not a blurred one
        _with_scene() do scene
            plain = Layer(Square())
            masked = Layer(Circle(); mask = Mask(Square()))
            blurred = Layer(Circle(); effects = [Blur(0.1)])
            use_composition!(scene, Composition(plain, masked, blurred))
            seen = NTuple{3,Int}[]
            scene.frame_hook = s -> push!(seen, (length(plain.content), length(masked.content),
                                                 length(blurred.content)))
            play!(scene, Flash(ORIGIN); run_time = 0.4)
            @test seen[1] == (1 + 12, 1, 1)
            @test (length(plain.content), length(masked.content), length(blurred.content)) == (1, 1, 1)
        end
        # the layer a matte consumes as coverage is no home: the target's
        # outline goes to the top plain layer
        _with_scene() do scene
            target = Square()
            picture, coverage, top = Layer(Circle(); matte = :alpha), Layer(target), Layer(shift!(Circle(), RIGHT))
            use_composition!(scene, Composition(picture, coverage, top))
            seen = Int[]
            scene.frame_hook = s -> push!(seen, length(top.content))
            play!(scene, Circumscribe(target); run_time = 0.4)
            @test coverage.content == Mobject[target] && maximum(seen) == 2
        end
        # with no layer to go to, a warning that names the play!'s line, also
        # when a Succession's later turn (deeper in the play loop) raises it
        for make in (() -> Flash(ORIGIN), () -> Succession(FadeIn(Square()), Flash(ORIGIN)))
            _with_scene() do scene
                use_composition!(scene, Composition(Layer(Square(); mask = Mask(Circle()))))
                line = 0
                logs, _ = Test.collect_test_logs() do
                    line = (@__LINE__); play!(scene, make(); run_time = 0.4)
                end
                mine = [l for l in logs if occursin("no layer to draw it in", string(l.message))]
                @test !isempty(mine)
                @test all(l -> l.file == (@__FILE__) && l.line == line, mine)
            end
        end
    end

    @testset "copies of transforms draw where their source is" begin
        # TransformFromCopy's copy moves in the source's layer and leaves its target there
        _with_scene() do scene
            source = set_fill!(Square(); opacity = 1)
            layer = Layer(source)
            use_composition!(scene, Composition(layer, Layer(shift!(Circle(), 3RIGHT))))
            target = shift!(Circle(), 2DOWN)
            seen = Int[]
            scene.frame_hook = s -> push!(seen, length(layer.content))
            play!(scene, TransformFromCopy(source, target); run_time = 0.4)
            @test maximum(seen) == 2
            @test layer.content == Mobject[source, target]
        end
        _with_scene() do scene
            source = TextMobject("ab")
            layer = Layer(source)
            use_composition!(scene, Composition(layer))
            seen = Int[]
            scene.frame_hook = s -> push!(seen, length(layer.content))
            play!(scene, TransformMatchingShapes(source, shift!(TextMobject("ba"), DOWN)); run_time = 0.4)
            @test maximum(seen) == 2 && length(layer.content) == 1 && layer.content[1] !== source
        end
        _with_scene() do scene
            source = Square()
            layer = Layer(source)
            use_composition!(scene, Composition(layer))
            seen = Int[]
            scene.frame_hook = s -> push!(seen, length(layer.content))
            play!(scene, FadeTransform(source, Circle()); run_time = 0.4)
            @test maximum(seen) == 2 && length(layer.content) == 1
        end
        # a target another layer draws already is not drawn twice, nor moved
        _with_scene() do scene
            source, target = Square(), shift!(Circle(), 3RIGHT)
            first_layer, second_layer = Layer(source), Layer(target)
            use_composition!(scene, Composition(first_layer, second_layer))
            seen = Int[]
            scene.frame_hook = s -> push!(seen, length(first_layer.content))
            play!(scene, TransformFromCopy(source, target); run_time = 0.4)
            @test maximum(seen) == 2                    # the copy is drawn while it moves
            @test first_layer.content == Mobject[source] && second_layer.content == Mobject[target]
        end
    end

    @testset "a later turn of a Succession shows its own at its turn" begin
        # placed when the play began, FlashAround's outline and
        # TransformFromCopy's copy would be drawn through the first turn
        for make in (src -> FlashAround(src), src -> TransformFromCopy(src, shift!(Circle(), 2DOWN)))
            _with_scene() do scene
                source = set_fill!(Square(); opacity = 1)
                use_composition!(scene, Composition(Layer(source), Layer(shift!(Circle(), 3RIGHT))))
                second = make(source)
                own = Janim._family_set((Janim.mobject_of(second),))
                seen = Bool[]
                scene.frame_hook = s -> push!(seen, any(m -> haskey(own, m),
                                                        Janim._content_mobjects(s.composition)))
                play!(scene, Succession(FadeIn(shift!(Square(), 2UP)), second); run_time = 2.0)
                @test !any(seen[1:10])
                @test all(seen[11:19])
            end
        end
    end

end

@testset "A skipped prefix" begin
    # what render_from does with a valid snapshot, here without one: the
    # prefix is skipped until the label, and checkpoint! carries on live
    function _run_both(construct)
        full = _with_scene() do scene
            seen = construct(scene)
            (scene.frames, seen)
        end
        skipped = _with_scene() do scene
            scene.skipping = true
            scene.skip_until = "after"
            seen = construct(scene)
            (scene.frames, seen)
        end
        return full, skipped
    end

    @testset "still ticks the updaters" begin
        # a clock kept in a closure and a square only a layer holds, both
        # driven by dt, across the label: the skipped prefix ran no updater,
        # so after the label both lagged 1.2 s behind the full render
        clocks = function (scene)
            clock = Ref(0.0)
            seen = Tuple{Float64,Float64}[]
            square = shift!(Square(; side_length = 0.2), 3LEFT)
            add_updater!(square, (m, dt) -> shift!(m, RIGHT * dt))
            ticker = set_fill!(Square(); opacity = 0)
            add_updater!(ticker, (m, dt) -> (clock[] += dt; nothing))
            add!(scene, ticker)
            use_composition!(scene, Composition(Layer(square)))
            play!(scene, FadeIn(Circle()); run_time = 0.5)
            wait!(scene, 0.7)
            checkpoint!(scene, "after")
            scene.frame_hook = s -> push!(seen, (clock[], Float64(get_center(square)[1])))
            wait!(scene, 0.3)
            return seen
        end
        (full_frames, full), (skipped_frames, skipped) = _run_both(clocks)
        @test skipped_frames == full_frames
        @test length(full) == length(skipped) == 3
        @test skipped == full
    end

    @testset "a skipped play ends where the full render does" begin
        # a square only a layer holds, animated to UP for 1 s while a dt
        # updater shifts it right: the full render ends the play with finish!,
        # which puts it at x = 0 over what the updater did meanwhile. Finished
        # first and ticked after, it ended 1 s of updater further (1.6, 1.7);
        # never ticked, 1.2 s short (0.1, 0.2)
        spinner = function (scene)
            seen = Float64[]
            square = Square(; side_length = 0.3)
            add_updater!(square, (m, dt) -> shift!(m, RIGHT * dt))
            use_composition!(scene, Composition(Layer(square)))
            play!(scene, animate(square, (move_to!, UP)); run_time = 1.0)
            wait!(scene, 0.5)
            checkpoint!(scene, "after")
            scene.frame_hook = s -> push!(seen, Float64(get_center(square)[1]))
            wait!(scene, 0.2)
            return seen
        end
        (_, full), (_, skipped) = _run_both(spinner)
        @test isapprox(full, [0.6, 0.7]; atol = 1e-6)
        @test skipped == full
    end
end

@testset "render_frame_motion" begin
    FPS = 30
    SIZE = (256, 144)
    to_linear = [srgb_to_linear(v / 255) for v in 0:255]

    function bar(x)
        b = Rectangle(; width = 0.3, height = 3)
        set_fill!(b; color = WHITE, opacity = 1)
        set_stroke!(b; width = 0)
        move_to!(b, Point3f(x, 0, 0))
        return b
    end
    runs = Ref(0)
    # x from -6 to 6 in one second: 0.4 units a frame at 30 fps
    function slide(scene)
        runs[] += 1
        b = bar(-6)
        add!(scene, b)
        play!(scene, animate(b, (move_to!, Point3f(6, 0, 0)); rate_func = linear); run_time = 1.0)
        wait!(scene, 0.2)
    end
    # the same speed from a dt-updater: x = -6 + 12 · clock
    function drift(scene)
        b = bar(-6)
        add_updater!(b, (m, dt) -> shift!(m, RIGHT * (12 * dt)))
        add!(scene, b)
        wait!(scene, 1.0)
    end
    still(x) = scene -> (add!(scene, bar(x)); wait!(scene, 0.1))
    offsets(n, shutter) = [shutter * ((k + 0.5) / n - 0.5) for k in 0:n-1]
    function average_of_stills(positions)
        total = zeros(Float64, 3, SIZE...)
        for x in positions
            frame = render_frame(still(x), 0.05; fps = FPS, resolution = SIZE)
            total .+= getindex.(Ref(to_linear), Int.(frame) .+ 1)
        end
        return clamp.(round.(Int, 255 .* linear_to_srgb.(total ./ length(positions))), 0, 255)
    end
    worst(image, reference) = maximum(abs.(Int.(image) .- reference))

    @testset "an animation's sub-exposures" begin
        frame, count = 15, 30
        for (n, shutter) in ((4, 1.0), (8, 0.5))
            image = render_frame_motion(slide, frame / FPS; n, shutter, fps = FPS, resolution = SIZE)
            positions = [-6 + 12 * (frame - 0.5 + u) / count for u in offsets(n, shutter)]
            @test worst(image, average_of_stills(positions)) <= 2
        end
        # a shutter wider than a frame (the finer-clock call: shutter = n) spans n frames
        image = render_frame_motion(slide, frame / FPS; n = 4, shutter = 4.0, fps = FPS, resolution = SIZE)
        positions = [-6 + 12 * (frame - 0.5 + u) / count for u in offsets(4, 4.0)]
        @test worst(image, average_of_stills(positions)) <= 2
    end

    @testset "a dt-updater's sub-exposures" begin
        frame, n, shutter = 15, 4, 1.0
        image = render_frame_motion(drift, frame / FPS; n, shutter, fps = FPS, resolution = SIZE)
        positions = [-6 + 12 * (frame + u) / FPS for u in offsets(n, shutter)]
        @test worst(image, average_of_stills(positions)) <= 2
    end

    @testset "the exposures go forward through a Succession" begin
        # Two turns, right 2 then up 2, 1 s each (ApplyMethod makes its target
        # when its turn begins). The frame's own α applied before the exposures
        # drove the animation BACKWARDS, and a Succession driven back across a
        # turn begins the earlier turn again: half the exposures of the frame
        # after t = 1 showed the bar at (3.97, 2), not short of the corner
        # (2, 0). No drawing: each exposure records where the bar is.
        frame, count, n, shutter = 30, 60, 8, 1.0
        seen = NTuple{2,Float64}[]
        _with_scene(; fps = FPS) do scene
            mover = bar(0)
            scene.exposure = Janim._Exposure(Janim._exposure_positions(frame / FPS, n, shutter, FPS), 1,
                                             s -> push!(seen, (get_center(mover)[1], get_center(mover)[2])))
            add!(scene, mover)
            play!(scene, Succession(
                ApplyMethod(mover, (shift!, 2RIGHT); rate_func = linear),
                ApplyMethod(mover, (shift!, 2UP); rate_func = linear),
            ); run_time = 2.0)
        end
        wanted = [(4 * (frame - 0.5 + u) / count, 0.0) for u in offsets(n, shutter)]
        @test length(seen) == n
        @test all(isapprox.(first.(seen), first.(wanted); atol = 1e-5))
        @test all(isapprox.(last.(seen), last.(wanted); atol = 1e-5))
    end

    @testset "one run, n = 1 is the frame at t, the shutter's range" begin
        runs[] = 0
        render_frame_motion(slide, 0.5; n = 8, fps = FPS, resolution = SIZE)
        @test runs[] == 1
        # the frame whose clock first reaches t. On the grid (t = 0.5 = 15/30)
        # that is frame 15, which render_frame gives for t a hair earlier:
        # render_frame(0.5) draws frames 15 AND 16 (the clock lands one ulp
        # short of 0.5, both pass its test) and returns 16
        for (t, same) in ((0.51, 0.51), (0.49, 0.49), (0.5, 0.5 - 1e-9), (2.0, 2.0))
            sharp = render_frame(slide, same; fps = FPS, resolution = SIZE)
            @test render_frame_motion(slide, t; n = 1, fps = FPS, resolution = SIZE) == sharp
        end
        for shutter in (-0.5, NaN, Inf)
            @test_throws ArgumentError render_frame_motion(slide, 0.5; n = 2, shutter, fps = FPS, resolution = SIZE)
        end
        @test_throws ArgumentError render_frame_motion(slide, 0.5; n = 0, fps = FPS, resolution = SIZE)
    end
end

end

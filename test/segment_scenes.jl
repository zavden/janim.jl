# The two scenes of test_segments.jl, in a file of their own because the render
# farm's workers include it (and `bin/janim render test/segment_scenes.jl` can
# draw it). 45 and 25 frames at 10 fps.

using Janim

"""
In a worker of the test's farm (`JANIM_TEST_FRAMES` names a folder): write the
hash of every frame of the segment, one `frame<TAB>hash` line each, as the
encoder gets it.
"""
function _log_frames(scene)
    folder = get(ENV, "JANIM_TEST_FRAMES", "")
    (isempty(folder) || scene.frame_range === nothing) && return nothing
    start = first(scene.frame_range)
    Janim._FRAME_TAP[] = (k, bytes) -> open(joinpath(folder, "segment_$start.tsv"), "a") do io
        println(io, start + k, '\t', bytes2hex(Janim.sha256(bytes)))
    end
    return nothing
end

"A spring stepped by the frame's dt: where it is depends on every frame before."
function _springing!(m, x0)
    x, v = Ref(x0), Ref(0.0)
    return add_updater!(m, (mob, dt) -> begin
        v[] += dt * (-9 * x[] - 0.4 * v[])
        x[] += dt * v[]
        set_x!(mob, x[])
    end)
end

"No composition: 600 shapes of one group that all move (enough for the renderer to use its threads), parallel updaters, text drawn and morphed, the camera, a wait."
function construct(scene)
    _log_frames(scene)
    crowd = VGroup((begin
        s = Square(side_length = 0.12)
        set_fill!(s; color = isodd(k) ? BLUE : TEAL, opacity = 0.8)
        set_stroke!(s; color = WHITE, width = 2)
        move_to!(s, Point3f(-6 + 0.41 * (k % 30), -3.4 + 0.25 * (k ÷ 30), 0))
    end for k in 0:599)...)
    add!(scene, crowd)
    add_updater!(crowd, (m, dt) -> (for (k, s) in enumerate(m.submobjects); rotate!(s, dt * (1 + k % 3)); end))
    weight = _springing!(set_fill!(Circle(radius = 0.3); color = RED, opacity = 1), 4.0)
    shift!(weight, 2.4 * UP)
    fans = [add_updater!(shift!(set_fill!(Triangle(); color = GOLD, opacity = 1), Point3f(2k - 5, 3, 0)),
                         (m, dt) -> rotate!(m, 2dt); parallel = true) for k in 1:4]
    add!(scene, weight, fans...)
    word = TextMobject("a part"; size = 1.2)
    play!(scene, Write(word); run_time = 1.0)
    play!(scene, Transform(word, TextMobject("the whole"; size = 1.2)), animate(scene.frame, (scale_frame!, 0.8));
          run_time = 1.0)
    play!(scene, Succession(FadeIn(Square()), ShowCreation(Circle(radius = 2.0))); run_time = 1.0)
    wait!(scene, 0.5)
    play!(scene, FadeOut(crowd), FadeOut(word; shift = DOWN); run_time = 1.0)
end

"Layers: effects that read the frame index, a mask, a second camera, a precomp."
function construct_layers(scene)
    _log_frames(scene)
    ring = VGroup((move_to!(set_stroke!(set_fill!(Circle(radius = 0.3); color = c, opacity = 1); width = 0),
                            Point3f(2 * cos(k * TAU / 6), 2 * sin(k * TAU / 6), 0))
                   for (k, c) in enumerate((RED, GOLD, GREEN, TEAL, BLUE, PURPLE)))...)
    title = shift!(TextMobject("layers"; size = 0.9), 3 * UP)
    window = set_fill!(Circle(radius = 2.2); color = WHITE, opacity = 1)
    near = set_frame_height!(move_to!(CameraFrame(), Point3f(1, 0, 0)), 4.0)
    glow = Bloom(threshold = 0.3, intensity = 0.8, sigma = 0.1)
    use_composition!(scene, Composition(
        Layer(ring; effects = [glow], mask = Mask(window; feather = 0.1)),
        Layer(Composition(Layer(ring; camera = near)); opacity = 0.4,
              effects = [Glitch(intensity = 0.6), Grain(amount = 0.3)]),
        Layer(title; effects = [VHS()]);
        background = (0.02f0, 0.02f0, 0.05f0, 1f0)))
    add!(scene, ring)
    add_updater!(ring, (m, dt) -> rotate!(m, 1.5dt; about_point = ORIGIN))
    play!(scene, UpdateFromAlphaFunc(title, (m, a) -> (glow.intensity = 0.8 + a; set_opacity!(m, 1 - 0.5a))); run_time = 1.5)
    wait!(scene, 1.0)
end

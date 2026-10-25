# Example 06 · DESIGN: the coordinate map is DERIVED, not stored.
#
#   julia --project=. examples/scenes/06_design_map.jl
#
# The design decision, made visible. `c2p` reads the axis line's CURRENT endpoints,
# so moving the axes moves the whole coordinate world with them — no
# invalidation, nothing to keep in sync.
#
# The alternative (storing the map as numbers, or equivalently computing a
# point once and keeping it) is simulated HONESTLY on the right: the dot is
# placed at `c2p(1,1)` ONCE, before the axes move. That is exactly what a
# cached map does, and the drift is the bug you would ship.
#
# Both halves get the same scale and the same shift.

using Janim

const RESOLUTION = (1280, 720)

marker(color) = begin
    d = Dot(ORIGIN; radius = 0.11)
    set_color!(d; color)
    d
end

make_plane() = begin
    pl = NumberPlane((-3, 3, 1), (-2, 2, 1); width = 4.4, height = 3.0,
                     background_stroke_width = 2.5, faded_line_ratio = 2)
    pl
end

function construct(scene)
    title = TextMobject("The coordinate map: derived vs cached";
                        size = 0.5, color = GREY_A)
    to_edge!(title, UP; buff = 0.3)
    add!(scene, title)

    left, right = make_plane(), make_plane()
    shift!(left, 3.3 * LEFT + 0.4 * DOWN)
    shift!(right, 3.3 * RIGHT + 0.4 * DOWN)

    live_dot = marker(YELLOW)
    cached_dot = marker(RED)
    add!(scene, left, right, live_dot, cached_dot)

    # LEFT · the point is queried every frame: it follows the plane
    add_updater!(live_dot, m -> (move_to!(m, coords_to_point(left, 1, 1)); nothing))

    # RIGHT · the point was computed ONCE, before moving anything. That is
    # a cached map, and why it gets left behind.
    move_to!(cached_dot, coords_to_point(right, 1, 1))

    left_label = TextMobject("c2p(1,1) queried every frame"; size = 0.28, color = YELLOW)
    right_label = TextMobject("c2p(1,1) calculated once"; size = 0.28, color = RED)
    move_to!(left_label, Point3f(-3.3, -3.0, 0))
    move_to!(right_label, Point3f(3.3, -3.0, 0))
    add!(scene, left_label, right_label)

    wait!(scene, 0.5)
    # the SAME movement on both sides
    play!(scene, AnimationGroup(animate(left, (scale!, 0.62)),
                               animate(right, (scale!, 0.62))); run_time = 1.2)
    play!(scene, AnimationGroup(animate(left, (shift!, 0.9 * UP + 0.5 * RIGHT)),
                               animate(right, (shift!, 0.9 * UP + 0.5 * RIGHT))),
          run_time = 1.2)
    play!(scene, AnimationGroup(animate(left, (rotate!, TAU / 14)),
                               animate(right, (rotate!, TAU / 14))); run_time = 1.2)

    # and highlight the one left behind
    play!(scene, Circumscribe(cached_dot; shape = :circle, buff = 0.25, color = RED);
          run_time = 1.0)
    wait!(scene, 0.8)
end

if abspath(PROGRAM_FILE) == @__FILE__
    path = joinpath(@__DIR__, "output", "06_design_map.mp4")
    mkpath(dirname(path))
    Scene(construct; output = path, fps = 30, resolution = RESOLUTION)
    println("written ", path)
end

# Course 4 · 2.2 — A steady pen
#
# `ShowCreation` (CE's `Create`) draws a path the way ManimGL's does: it hands
# every CURVE of the path the same share of the time. A long straight run and a
# tight rounded corner each take one curve's worth, so the pen dawdles through
# the corner and rushes down the straight.
#
#   ShowCreation(m)                      every curve the same time (GL, CE)
#   ShowCreation(m; by_length = true)    the same speed along the whole path
#   Uncreate(m; by_length = true)        the same, backwards
#
# `by_length` works path by path: each path's arc length is sampled once when
# the animation begins (16 samples per curve), and the jump from one subpath to
# the next takes no time, because nothing is drawn there. Across the members of
# a group, `lag_ratio` still decides who starts when.
#
# The two hooks below are the same path, a long run up, a small rounded turn
# and a run down, drawn with a stroke 30 pixels wide. Watch the turn: on the
# left the pen slows down to go round it; on the right it keeps its pace, and
# both reach the end together.
#
# Watch the moving end too. A path being drawn keeps all its points, the
# undrawn curves collapsed onto the moving end (as in ManimGL), and that end
# used to turn a corner that is not there: a thick stroke grew a slanted spike
# at its tip. A segment with no length makes no turn, so the tip is cut square
# at every frame.
#
#   julia --project=. examples/tutorial/c4_02_animation_zoo/02_steady_pen.jl

using Janim

const PREVIEW_T = 1.2

"Up 4, a rounded turn of radius 0.3, down 1.5."
function hook()
    path = VMobject()
    start_new_path!(path, Point3f(0, -2, 0))
    add_line_to!(path, Point3f(0, 2, 0))
    turn = Arc(;
        radius = 0.3,
        start_angle = PI,
        angle = -PI,
        arc_center = Point3f(0.3, 2, 0),
    )
    append_points!(path, get_points(turn)[2:end])
    add_line_to!(path, Point3f(0.6, 0.5, 0))
    set_fill!(path; opacity = 0)
    return path
end

function construct(scene)
    title = TextMobject("a steady pen"; size = 0.4, color = GREY_A)
    to_edge!(title, UP; buff = 0.25)
    add!(scene, title)

    by_curve = hook()
    set_stroke!(by_curve; color = BLUE_C, width = 30)
    shift!(by_curve, 3.0 * LEFT)
    by_length = hook()
    set_stroke!(by_length; color = ORANGE, width = 30)
    shift!(by_length, 2.4 * RIGHT)
    labels = VGroup(
        TextMobject("by curve"; size = 0.32, color = BLUE_C),
        TextMobject("by_length = true"; size = 0.32, color = ORANGE),
    )
    next_to!(labels[1], by_curve, DOWN; buff = 0.3)
    next_to!(labels[2], by_length, DOWN; buff = 0.3)
    add!(scene, labels)

    play!(
        scene,
        ShowCreation(by_curve; rate_func = linear),
        ShowCreation(by_length; by_length = true, rate_func = linear);
        run_time = 3.0,
    )
    wait!(scene, 0.5)
    play!(
        scene,
        Uncreate(by_curve; rate_func = linear),
        Uncreate(by_length; by_length = true, rate_func = linear);
        run_time = 2.0,
    )
    wait!(scene, 0.3)
end

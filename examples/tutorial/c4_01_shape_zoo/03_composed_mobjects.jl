# Course 4 · 1.3 — Composed mobjects
#
# Seven objects that Manim builds out of others, and Janim too:
#
#   TangentialArc(line1, line2, radius; corner = (1, 1))
#                   CE's; tangent to two crossing lines, in the corner
#                   picked by the signs
#   ArcPolygonFromArcs(arcs...)
#                   CE's; one closed path through the arcs, with a straight
#                   piece wherever an arc does not meet the next
#   SampleSpace(; width = 3, height = 3)
#                   GL's; divide_horizontally! / divide_vertically! by
#                   probabilities, braces and labels from the parts
#   Disk3D(; radius = 1)
#                   GL's; a flat disc as a shaded mesh, for 3D scenes
#   Variable(value, label; var_type = DecimalNumber)
#                   CE's; "label = value", the value following
#                   `variable.tracker`
#   ExponentialValueTracker(value)
#                   GL's; stores log(value), so it moves geometrically:
#                   halfway from 1 to 1000 it reads about 31.6
#   AnimatedBoundary(vmobject)
#                   GL's; an outline that keeps drawing itself in cycling
#                   colours, on its own updater
#
# One deliberate difference: ManimGL 1.7.2 stores the argument of
# `ExponentialValueTracker(5)` as the logarithm, so it reads e⁵; Janim's
# reads 5, as `set_value!(tracker, 5)` does in both.
#
# `Variable` and `SampleSpace` keep handles Manim reaches by attribute
# (`x.tracker`, `space.horizontal_parts`), so they are wrappers, like
# `DecimalNumber`: they move and lay out as the group they draw. Their string
# labels are `Tex` on the default route — no LaTeX.
#
#   julia --project=. examples/tutorial/c4_01_shape_zoo/03_composed_mobjects.jl

using Janim

const PREVIEW_T = 2.5

function construct(scene)
    title = TextMobject("composed mobjects"; size = 0.4, color = GREY_A)
    to_edge!(title, UP; buff = 0.25)

    # ── tangential arcs: the four corners of two crossing lines ──────────
    line1 = set_stroke!(DashedLine(1.8 * LEFT, 1.8 * RIGHT); color = GREY_B, width = 2)
    line2 = set_stroke!(DashedLine(1.4 * DOWN, 1.4 * UP); color = GREY_B, width = 2)
    rotate!(line2, 20 * DEGREES; about_point = ORIGIN)
    corners = VGroup(
        (
            set_stroke!(TangentialArc(line1, line2, 0.6; corner); color, width = 4)
            for (corner, color) in (
                ((1, 1), RED),
                ((1, -1), GREEN),
                ((-1, 1), BLUE),
                ((-1, -1), YELLOW),
            )
        )...,
    )
    tangents = move_to!(VGroup(line1, line2, corners), Point3f(-4.6, 1.6, 0))

    # ── a Reuleaux triangle from three arcs ──────────────────────────────
    a, b, c = Point3f(-0.9, 0, 0), Point3f(0.9, 0, 0), Point3f(0, 0.9 * sqrt(3), 0)
    reuleaux = ArcPolygonFromArcs(
        ArcBetweenPoints(a, b; angle = PI / 3, stroke_width = 0),
        ArcBetweenPoints(b, c; angle = PI / 3, stroke_width = 0),
        ArcBetweenPoints(c, a; angle = PI / 3, stroke_width = 0);
        fill_color = PURPLE,
        fill_opacity = 0.8,
        stroke_color = WHITE,
        stroke_width = 4,
    )
    move_to!(reuleaux, Point3f(0, 1.5, 0))

    # ── a sample space divided by probabilities ──────────────────────────
    space = SampleSpace(; width = 2.4, height = 2.4)
    divide_horizontally!(space, [0.3])
    # `\bar{A}` with braces: the default route reads `\bar A` as a bar BESIDE
    # the A (LaTeX takes either)
    sides = get_side_braces_and_labels(space, ["P(A)", raw"P(\bar{A})"])
    move_to!(VGroup(space, sides), Point3f(4.6, 1.4, 0))

    # ── a disc as a mesh, tilted to show its shading ─────────────────────
    disk = Disk3D(; radius = 1.2, color = TEAL)
    rotate!(disk, 60 * DEGREES; axis = RIGHT)
    move_to!(disk, Point3f(-4.6, -2.2, 0))

    # ── a variable, and a tracker that moves geometrically ───────────────
    x = Variable(1.0, "x"; num_decimal_places = 2)
    growth = ExponentialValueTracker(1.0)
    readout = DecimalNumber(1.0; num_decimal_places = 1, size = 0.45, color = ORANGE)
    add_updater!(readout, number -> set_value!(number, get_value(growth)))
    caption = TextMobject("exponential tracker"; size = 0.3, color = GREY_B)
    numbers = VGroup(x, arrange!(VGroup(caption, readout), RIGHT; buff = 0.25))
    arrange!(numbers, DOWN; buff = 0.5, aligned_edge = LEFT)
    move_to!(numbers, Point3f(0, -2.2, 0))

    # ── a boundary that keeps drawing itself ─────────────────────────────
    square = Square(; side_length = 1.8)
    set_fill!(square; color = GREY_E, opacity = 1)
    set_stroke!(square; width = 0)
    move_to!(square, Point3f(4.6, -2.2, 0))
    boundary = AnimatedBoundary(square; cycle_rate = 1.0)

    add!(scene, title, tangents, reuleaux, space, sides, disk, numbers, square,
         boundary, readout)
    play!(
        scene,
        animate(x.tracker, (set_value!, 10.0); rate_func = linear),
        animate(growth, (set_value!, 1000.0); rate_func = linear);
        run_time = 3.0,
    )
    wait!(scene, 0.5)
end

if abspath(PROGRAM_FILE) == @__FILE__
    out = joinpath(@__DIR__, "..", "output", basename(@__DIR__),
                   "03_composed_mobjects.mp4")
    mkpath(dirname(out))
    Scene(construct; output = out, fps = 30, resolution = (854, 480))
    println("→ ", out)
end

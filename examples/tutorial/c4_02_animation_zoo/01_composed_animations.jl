# Course 4 · 2.1 — Composed animations
#
# Ten animations that Manim ships as compositions of others, and Janim too:
# each is a few lines over an animation this course has already met.
#
#   AddTextWordByWord(text, string; time_per_word = 0.2)
#                         GL's; words are the glyphs between the spaces of
#                         the string the text was built from
#   RemoveTextLetterByLetter(text; time_per_char = 0.06)
#                         CE's; last glyph first, and the text comes back
#                         INTACT, like Uncreate
#   UntypeWithCursor(text, cursor)
#                         CE's; TypeWithCursor backwards
#   SpiralIn(group; scale_factor = 8, fade_in_fraction = 0.3)
#                         CE's; every child flies in on a spiral
#   ApplyPointwiseFunctionToCenter(f, m)
#                         GL's; moves m, unchanged, to f(its centre)
#   ShowPassingFlashWithThinningStrokeWidth(m; n_segments = 10, time_width = 0.1)
#                         CE's; flashes of copies, thick and short to thin
#                         and long
#   FlashyFadeIn(m; stroke_width = 2, time_width = 1)
#                         GL's; FadeIn plus a flash along the outline
#   ShowPassingFlashAround(m), ShowCreationThenDestructionAround(m),
#   ShowCreationThenFadeAround(m)
#                         GL's; the same three gestures on a
#                         SurroundingRectangle
#   ClockPassesTime(clock; hours_passed = 12)
#                         GL's; turns a Clock's hands
#
# Two of them do on purpose what their source does not. ManimGL 1.7.2 groups
# a whole `Text` into one part, so its `AddTextWordByWord` shows everything at
# once (CE calls its own version broken); Janim's shows words. And GL's
# `…Around` family re-centres the rectangle's partial path on the mobject
# every frame, which drags the flash through the middle; Janim places the
# rectangle when the animation begins and leaves the path alone.
#
# One thing is Janim.jl's own: a `TextMobject` keeps its glyphs but not its
# string — a space draws nothing, so it leaves no child — and the gap a space
# leaves cannot be told from a wide pair of letters by geometry. That is why
# `AddTextWordByWord` takes the string beside the text.
#
#   julia --project=. examples/tutorial/c4_02_animation_zoo/01_composed_animations.jl

using Janim

const PREVIEW_T = 9.0

function construct(scene)
    title = TextMobject("composed animations"; size = 0.4, color = GREY_A)
    to_edge!(title, UP; buff = 0.25)
    add!(scene, title)

    # ── text: by words, by letters, with a cursor ────────────────────────
    line = "one word at a time"
    words = TextMobject(line; size = 0.55)
    shift!(words, 1.6 * UP)
    play!(scene, AddTextWordByWord(words, line))
    play!(scene, RemoveTextLetterByLetter(words))

    typed = TextMobject("typed, then untyped"; size = 0.55, color = TEAL)
    shift!(typed, 0.6 * UP)
    cursor = Rectangle(; width = 0.06, height = 0.5)
    set_fill!(cursor; color = GREY_A, opacity = 1.0)
    set_stroke!(cursor; width = 0)
    next_to!(cursor, typed[1], LEFT; buff = 0.1)
    play!(scene, TypeWithCursor(typed, cursor))
    play!(scene, UntypeWithCursor(typed, cursor))
    remove!(scene, cursor)

    # ── shapes: a spiral, a function of the centre ───────────────────────
    shapes = VGroup(
        set_fill!(Square(; side_length = 0.9); color = BLUE_D, opacity = 0.8),
        set_fill!(Circle(; radius = 0.5); color = RED_D, opacity = 0.8),
        set_fill!(scale!(Triangle(), 0.6); color = GREEN_D, opacity = 0.8),
    )
    arrange!(shapes, RIGHT; buff = 0.6)
    shift!(shapes, 0.4 * DOWN)
    # CE flies them in from 8 times as far; 3 keeps them on screen.
    play!(scene, SpiralIn(shapes; scale_factor = 3); run_time = 1.6)
    play!(
        scene,
        ApplyPointwiseFunctionToCenter(p -> p + 2.2 * LEFT + 1.0 * DOWN, shapes[1]),
        ApplyPointwiseFunctionToCenter(p -> 1.6 * p + 0.4 * DOWN, shapes[3]),
    )

    # ── flashes along a path and around a mobject ────────────────────────
    star = Star(; outer_radius = 0.9)
    set_stroke!(star; color = YELLOW, width = 8)
    set_fill!(star; opacity = 0)
    move_to!(star, Point3f(-4.2, 1.5, 0))
    play!(scene, ShowPassingFlashWithThinningStrokeWidth(star; time_width = 0.4);
          run_time = 1.4)

    label = TextMobject("FlashyFadeIn"; size = 0.45, color = ORANGE)
    move_to!(label, Point3f(3.6, 1.5, 0))
    play!(scene, FlashyFadeIn(label; stroke_width = 1.5); run_time = 1.4)

    play!(scene, ShowPassingFlashAround(shapes[2]; stroke_width = 4); run_time = 1.0)
    play!(scene, ShowCreationThenDestructionAround(label); run_time = 1.0)
    play!(scene, ShowCreationThenFadeAround(shapes[3]); run_time = 1.2)

    # ── a clock that passes three hours ──────────────────────────────────
    clock = to_corner!(Clock(; radius = 0.8), DR; buff = 0.5)
    play!(scene, ClockPassesTime(clock; hours_passed = 3); run_time = 2.0)
    wait!(scene, 0.4)
end

if abspath(PROGRAM_FILE) == @__FILE__
    out = joinpath(@__DIR__, "..", "output", basename(@__DIR__),
                   "01_composed_animations.mp4")
    mkpath(dirname(out))
    Scene(construct; output = out, fps = 30, resolution = (854, 480))
    println("→ ", out)
end

# Example 02 · Deriving the quadratic formula in 5 STEPS.
#
#   julia --project=. examples/scenes/02_quadratic.jl
#
# A single formula MORPHS by completing the square: shared glyphs travel
# (glyph-by-glyph Transform), the step counter morphs in the corner,
# and the key step has its own caption.

using Janim

const STEPS = [
    raw"ax^2 + bx + c = 0",
    raw"x^2 + \frac{b}{a}x = -\frac{c}{a}",
    raw"\left(x + \frac{b}{2a}\right)^2 = \frac{b^2 - 4ac}{4a^2}",
    raw"x + \frac{b}{2a} = \pm\frac{\sqrt{b^2 - 4ac}}{2a}",
    raw"x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}",
]
const NOTES = ["the general equation", "divide by a and rearrange",
               "complete the square", "take the square root of both sides",
               "solve for x"]

function construct(scene)
    title = TextMobject("The quadratic formula")
    set_height!(title, 0.42)
    move_to!(title, 3.05 * UP)
    set_fill!(title; color = "#8899AA", opacity = 1.0)

    make_formula(k) = begin
        t = Tex(STEPS[k]; color = "#FFFFFF", size = 1.15)
        get_width(t) > 10.5 && set_width!(t, 10.5)
        move_to!(t, 0.3 * UP); t
    end
    make_step(k) = begin
        p = Tex("$k"; color = "#FFD25E", size = 1.0)
        move_to!(p, 5.9 * RIGHT + 3.05 * UP); p
    end
    make_note(k) = begin
        n = TextMobject(NOTES[k])
        set_height!(n, 0.3)
        set_fill!(n; color = "#58C4DD", opacity = 1.0)
        move_to!(n, 2.35 * DOWN); n
    end

    f = make_formula(1)
    step_label = make_step(1)
    note = make_note(1)

    play!(scene, AnimationGroup(FadeIn(title; shift = 0.25 * DOWN),
                              FadeIn(f; shift = 0.4 * UP),
                              FadeIn(step_label), FadeIn(note)); run_time = 1.0)
    wait!(scene, 1.6)

    for k in 2:5
        play!(scene, AnimationGroup(Transform(f, make_formula(k)),
                                  Transform(step_label, make_step(k)),
                                  Transform(note, make_note(k))); run_time = 1.3)
        wait!(scene, k == 5 ? 2.4 : 1.7)
    end

    # the result, highlighted with a box that draws itself
    box = Rectangle(width = get_width(f) + 0.7, height = get_height(f) + 0.55)
    set_stroke!(box; color = "#FFD25E", width = 4.0)
    move_to!(box, get_center(f))
    play!(scene, ShowCreation(box); run_time = 0.9)
    wait!(scene, 1.6)
    play!(scene, AnimationGroup(FadeOut(f), FadeOut(box), FadeOut(title),
                              FadeOut(step_label), FadeOut(note)); run_time = 1.0)
    wait!(scene, 0.3)
end

if abspath(PROGRAM_FILE) == @__FILE__
    path = joinpath(@__DIR__, "output", "02_quadratic.mp4")
    mkpath(dirname(path))
    Scene(construct; output = path, fps = 30, resolution = (1280, 720))
    println("→ ", path)
end

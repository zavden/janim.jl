# Example 01 · Set theory with CLIPPING MASKS.
#
#   julia --project=. examples/scenes/01_sets.jl
#
# Two sets A and B; regions A∩B, A∖B, B∖A and A∪B are highlighted
# using `crop` (masks from ordinary VMobjects), with titles morphing
# between formulas.

using Janim

const SET_BLUE = "#58C4DD"
const SET_ORANGE = "#F0A045"
const SET_YELLOW = "#FFD25E"

function construct(scene)
    center_a = 1.05 * LEFT + 0.45 * DOWN
    center_b = 1.05 * RIGHT + 0.45 * DOWN

    outline(pos, color) = begin
        c = Circle(radius = 1.9, fill_opacity = 0.0)
        set_stroke!(c; color, width = 5.0)
        shift!(c, pos); c
    end
    filled_circle(pos, color, opacity) = begin
        c = Circle(radius = 1.9, fill_opacity = opacity)
        set_fill!(c; color, opacity = opacity)
        set_stroke!(c; opacity = 0)
        shift!(c, pos); c
    end
    mask_shape(pos) = filled_circle(pos, "#FFFFFF", 1.0)      # the clipping shape

    A, B = outline(center_a, SET_BLUE), outline(center_b, SET_ORANGE)

    # highlighted regions: complete fills CLIPPED by the other circle
    hi_int = filled_circle(center_a, SET_YELLOW, 0.85)       # A ∩ B (inside B)
    hi_AmB = filled_circle(center_a, SET_BLUE, 0.6)            # A ∖ B (minus B)
    hi_BmA = filled_circle(center_b, SET_ORANGE, 0.6)         # B ∖ A (minus A)
    hi_uA, hi_uB = filled_circle(center_a, SET_BLUE, 0.45), filled_circle(center_b, SET_ORANGE, 0.45)

    background = Rectangle(width = 16.0, height = 9.0, fill_color = "#101418",
                      fill_opacity = 1.0, stroke_opacity = 0, stroke_width = 0)

    label(s, pos) = begin
        t = Tex(s; color = "#FFFFFF", size = 1.1)
        move_to!(t, pos); t
    end
    label_a = label("A", center_a + 2.1 * UL)
    label_b = label("B", center_b + 2.1 * UR)

    title = Tex(raw"A \cap B"; color = SET_YELLOW, size = 1.35)
    move_to!(title, 2.85 * UP)
    formula(s, color) = begin
        t = Tex(s; color, size = 1.35)
        move_to!(t, 2.85 * UP); t
    end

    use_composition!(scene, Composition(
        Layer(background),
        crop(hi_int; inside = mask_shape(center_b), feather = 0.02),
        crop(hi_AmB; minus = mask_shape(center_b), feather = 0.02),
        crop(hi_BmA; minus = mask_shape(center_a), feather = 0.02),
        Layer(hi_uA, hi_uB),
        Layer(A, B, label_a, label_b, title),
    ))

    # start: only outlines and labels (highlights off)
    for m in (hi_int, hi_AmB, hi_BmA, hi_uA, hi_uB)
        set_fill!(m; opacity = 0.0)
    end
    # "appear" = Transform toward a copy with the target opacity
    # (FadeIn fades toward the CURRENT state, which here is 0)
    appear(m, op) = Transform(m, (c = copy(m); set_fill!(c; opacity = op); c))

    play!(scene, LaggedStart(ShowCreation(A), ShowCreation(B); lag_ratio = 0.35);
          run_time = 1.8)
    play!(scene, AnimationGroup(FadeIn(label_a; shift = 0.3 * DOWN),
                              FadeIn(label_b; shift = 0.3 * DOWN)); run_time = 0.7)
    wait!(scene, 0.4)

    # A ∩ B — the yellow lens exists only where A overlaps B
    play!(scene, AnimationGroup(FadeIn(title), appear(hi_int, 0.85)); run_time = 0.9)
    wait!(scene, 1.8)

    # A ∖ B
    play!(scene, AnimationGroup(Transform(title, formula(raw"A \setminus B", SET_BLUE)),
                              FadeOut(hi_int), appear(hi_AmB, 0.6)); run_time = 1.0)
    wait!(scene, 1.8)

    # B ∖ A
    play!(scene, AnimationGroup(Transform(title, formula(raw"B \setminus A", SET_ORANGE)),
                              FadeOut(hi_AmB), appear(hi_BmA, 0.6)); run_time = 1.0)
    wait!(scene, 1.8)

    # A ∪ B
    play!(scene, AnimationGroup(Transform(title, formula(raw"A \cup B", "#7FDD58")),
                              FadeOut(hi_BmA), appear(hi_uA, 0.45), appear(hi_uB, 0.45));
          run_time = 1.0)
    wait!(scene, 2.0)

    play!(scene, AnimationGroup(FadeOut(hi_uA), FadeOut(hi_uB), FadeOut(title),
                              FadeOut(label_a), FadeOut(label_b),
                              FadeOut(A), FadeOut(B)); run_time = 1.2)
    wait!(scene, 0.4)
end

if abspath(PROGRAM_FILE) == @__FILE__
    path = joinpath(@__DIR__, "output", "01_sets.mp4")
    mkpath(dirname(path))
    Scene(construct; output = path, fps = 30, resolution = (1280, 720))
    println("→ ", path)
end

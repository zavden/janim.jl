# Example 05 · DESIGN: per-layer effects, which Manim cannot do.
#
#   julia --project=. examples/scenes/05_design_layers.jl
#
# Manim draws EVERYTHING into the final framebuffer in z order. There are no
# intermediate textures, so there is nowhere to apply a blend mode or an
# effect "to this group and not that one". It is not a missing feature — it
# follows from the architecture.
#
# Janim's single compositing primitive is the layer: one texture plus its
# compositing parameters. The right half of this scene is the consequence.
#
# The two halves draw the SAME three shapes. The only difference is whether
# they go through layers.

using Janim

const RESOLUTION = (1280, 720)

# the same three shapes, built twice so each half owns its own copies
build_shapes() = begin
    back = Circle(radius = 1.6, fill_opacity = 1.0)
    set_fill!(back; color = "#2C5F8A")
    set_stroke!(back; opacity = 0)

    middle = Square(side_length = 2.2, fill_opacity = 1.0)
    rotate!(middle, TAU / 16)
    set_fill!(middle; color = "#F0A045")
    set_stroke!(middle; opacity = 0)

    front = Triangle(radius = 1.1, fill_opacity = 1.0)
    set_fill!(front; color = "#7FDD58")
    set_stroke!(front; opacity = 0)
    (back, middle, front)
end

function construct(scene)
    title = TextMobject("PER-LAYER effects: what Manim's design prevents";
                        size = 0.5, color = GREY_A)
    to_edge!(title, UP; buff = 0.3)

    left = TextMobject("one framebuffer, z order"; size = 0.3, color = GREY_B)
    right = TextMobject("one layer per group, with effects"; size = 0.3, color = GREY_B)

    # ── left: flat, as Manim draws ────────────────────────────
    a1, b1, c1 = build_shapes()
    flat = VGroup(a1, b1, c1)
    shift!(flat, 3.4 * LEFT + 0.3 * DOWN)

    # ── right: the SAME shapes, through the compositor ──────────
    a2, b2, c2 = build_shapes()
    for m in (a2, b2, c2)
        shift!(m, 3.4 * RIGHT + 0.3 * DOWN)
    end

    # the blur belongs to the BACKGROUND layer, not the scene: the foreground
    # triangle stays sharp even where it overlaps
    blur = Blur(0.09)
    for (lab, x) in ((left, -3.4), (right, 3.4))
        move_to!(lab, Point3f(x, -2.7, 0))
    end

    # NOTE: once a composition is mounted, the scene renders IT and not
    # `scene.mobjects` — so the flat half and the captions have to be layers
    # too. That is the honest shape of the design: everything on screen is a
    # layer, there is no privileged "just draw this" path.
    comp = Composition(
        Layer(a2; effects = [blur]),
        Layer(b2; blend = :multiply),          # blends with what is below
        Layer(c2),
        Layer(flat, title, left, right);         # the flat half and the labels
        background = (0.04f0, 0.04f0, 0.05f0, 1f0))
    use_composition!(scene, comp)

    # the background becomes blurrier: the difference between the two halves
    # grows before your eyes, and nothing on the left changes
    add_updater!(a2, (m, dt) -> (blur.sigma = min(blur.sigma + 0.06dt, 0.16);
                                 nothing))
    wait!(scene, 2.0)
end

if abspath(PROGRAM_FILE) == @__FILE__
    path = joinpath(@__DIR__, "output", "05_design_layers.mp4")
    mkpath(dirname(path))
    Scene(construct; output = path, fps = 30, resolution = RESOLUTION)
    println("written ", path)
end

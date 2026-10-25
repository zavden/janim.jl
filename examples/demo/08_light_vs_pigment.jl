# Demo 08 · LIGHT ADDS, PIGMENT MULTIPLIES — per-layer blend modes.
#
# On the left, three pure-light discs (R, G, B), each in its own layer with
# `blend = :add`: two overlapping discs produce yellow, cyan or magenta,
# and all three produce WHITE. On the right, three inks (C, M, Y) on paper,
# each in its own layer with `blend = :multiply`: overlaps produce red,
# green and blue, and all three together produce BLACK.
#
# Each disc deliberately has ITS OWN layer: within a layer, mobjects are
# drawn over one another (covering), and the blend mode acts between the
# whole layer and what is below it. The three light discs go inside a
# precomposition (`Layer(Composition(...))`) to apply Bloom to the group
# without affecting the paper.
#
# And the compositor works in LINEAR LIGHT: red + green + blue really makes
# white, not the muddy gray of adding sRGB bytes. Manim has no blend modes:
# one disc with opacity 0.5 over another is alpha blending, which neither
# adds nor multiplies.
#
#   julia --project=. examples/demo/08_light_vs_pigment.jl

using Janim

"A flat-colored disc, without a border, at `pos`."
function disc(color, pos)
  c = Circle(radius = 1.15, fill_opacity = 1.0)
  set_fill!(c; color, opacity = 1.0)
  set_stroke!(c; opacity = 0)
  move_to!(c, pos)
  c
end

"The k-th of three points at distance r from the center, spaced 120° apart."
spread(center, k, r) = center + Point3f(
  r * cos(TAU / 4 + k * TAU / 3),
  r * sin(TAU / 4 + k * TAU / 3),
  0,
)

function construct(scene)
  c_light = Point3f(-3.6, -0.35, 0)
  c_pig = Point3f(3.6, -0.35, 0)
  far, near = 1.45, 0.62

  light = [
    disc(c, spread(c_light, k, far))
    for (k, c) in enumerate(("#FF0000", "#00FF00", "#0000FF"))
  ]
  pigment = [
    disc(c, spread(c_pig, k, far))
    for (k, c) in enumerate(("#00FFFF", "#FF00FF", "#FFFF00"))
  ]

  paper = RoundedRectangle(
    width = 6.2,
    height = 5.6,
    corner_radius = 0.3,
  )
  set_fill!(paper; color = "#F4F1E8", opacity = 1.0)
  set_stroke!(paper; opacity = 0)
  move_to!(paper, c_pig)

  title = TextMobject(
    "light ADDS, pigment MULTIPLIES";
    size = 0.5,
    color = GREY_A,
  )
  to_edge!(title, UP; buff = 0.3)
  t_light = TextMobject("blend = :add"; size = 0.34, color = GREY_B)
  t_pig = TextMobject("blend = :multiply"; size = 0.34, color = GREY_B)
  move_to!(t_light, Point3f(-3.6, -3.35, 0))
  move_to!(t_pig, Point3f(3.6, -3.35, 0))

  glow = Bloom(threshold = 0.55, intensity = 0.55, sigma = 0.14)
  use_composition!(
    scene,
    Composition(
      Layer(paper),
      Layer(
        Composition(
          Layer(light[1]; blend = :add),
          Layer(light[2]; blend = :add),
          Layer(light[3]; blend = :add),
        );
        blend = :add,
        effects = [glow],
      ),
      Layer(pigment[1]; blend = :multiply),
      Layer(pigment[2]; blend = :multiply),
      Layer(pigment[3]; blend = :multiply),
      Layer(title, t_light, t_pig);
      background = (0.02f0, 0.02f0, 0.03f0, 1f0),
    ),
  )

  # all six rotate together while grouped: the blend does not depend
  # on which is on top, because there is no "on top"
  spinning = Ref(false)
  clock = VGroup()
  add_updater!(clock, (m, dt) -> begin
    (spinning[] && dt > 0) || return
    for d in light
      rotate!(d, 0.6dt; about_point = c_light)
    end
    for d in pigment
      rotate!(d, 0.6dt; about_point = c_pig)
    end
    nothing
  end)
  add!(scene, clock)

  wait!(scene, 0.8)
  play!(
    scene,
    AnimationGroup(
      (
        animate(d, (move_to!, spread(c_light, k, near)))
        for (k, d) in enumerate(light)
      )...,
      (
        animate(d, (move_to!, spread(c_pig, k, near)))
        for (k, d) in enumerate(pigment)
      )...,
    );
    run_time = 2.5,
  )
  wait!(scene, 1.0)
  spinning[] = true
  wait!(scene, 4.5)
  spinning[] = false
  play!(
    scene,
    AnimationGroup(
      (
        animate(d, (move_to!, spread(c_light, k, far)))
        for (k, d) in enumerate(light)
      )...,
      (
        animate(d, (move_to!, spread(c_pig, k, far)))
        for (k, d) in enumerate(pigment)
      )...,
    );
    run_time = 2.0,
  )
  wait!(scene, 1.0)
end

if abspath(PROGRAM_FILE) == @__FILE__
  Scene(
    construct;
    output = joinpath(@__DIR__, "08_light_vs_pigment.mp4"),
    fps = 30,
    resolution = (1280, 720),
  )
end

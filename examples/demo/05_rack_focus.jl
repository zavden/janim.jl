# Demo 05 · RACK FOCUS — manually focused depth of field PER LAYER.
#
# Five cards at five depths, each in its own layer with a `Dof`. Each
# layer's blur is recalculated EVERY FRAME from its distance to the camera's
# focal plane:
#
#     σ = min(aperture · |d − focus|, max_sigma)
#
# and `focus` is a field of a mutable struct: focusing means writing a number.
# That is exactly what a focus puller does, and what Manim cannot do because
# it has no layers: everything goes into a single framebuffer, so a blur
# that only affects "what is far away" has nowhere to apply.
#
# As a bonus, the camera sways sideways slightly: because the cards have
# different z coordinates and the camera uses perspective, PARALLAX comes naturally.
#
#   julia --project=. examples/demo/05_rack_focus.jl

using Janim

"A card: a rounded panel with a formula, placed at `pos` (including z)."
function card(formula, color, pos)
  panel = RoundedRectangle(
    width = 3.7,
    height = 1.55,
    corner_radius = 0.25,
  )
  set_fill!(panel; color = "#121A29", opacity = 0.94)
  set_stroke!(panel; color, width = 3.0)
  tex = Tex(formula; color, size = 0.95)
  get_width(tex) > 3.2 && set_width!(tex, 3.2)
  g = VGroup(panel, tex)
  move_to!(g, pos)
  g
end

const DEPTHS = [1.6, 0.8, 0.0, -0.8, -1.6]

function construct(scene)
  cards = [
    card(raw"e^{i\Pi} + 1 = 0", "#FFD25E", Point3f(-3.6, -1.9, DEPTHS[1])),
    card(raw"i\hbar \, \partial_t \psi = H \psi", "#58C4DD", Point3f(-1.8, -1.0, DEPTHS[2])),
    card(raw"\nabla \cdot E = \rho / \varepsilon_0", "#7FDD58", Point3f(0.0, -0.1, DEPTHS[3])),
    card(raw"G_{\mu\nu} = 8 \pi G \, T_{\mu\nu}", "#F0A045", Point3f(1.8, 0.8, DEPTHS[4])),
    card(raw"\Delta S \geq 0", "#FF3D8B", Point3f(3.6, 1.7, DEPTHS[5])),
  ]
  # σ in scene units: 0.23 is ~21 px at 720p, what the compositor kernel
  # held in one pass when this demo was tuned (a larger σ is just as exact
  # now: it takes a second pass per axis)
  dofs = [Dof(; aperture = 0.22, max_sigma = 0.23) for _ in cards]

  title = TextMobject(
    "depth of field per layer: focusing is animating a number";
    size = 0.4,
    color = GREY_A,
  )
  to_edge!(title, UP; buff = 0.3)
  fix_in_frame!(title)

  # layers run from farthest to nearest: the near one covers the others
  layers = [
    Layer(c; effects = [d])
    for (c, d) in zip(reverse(cards), reverse(dofs))
  ]
  use_composition!(
    scene,
    Composition(
      layers...,
      Layer(title);
      background = (0.02f0, 0.03f0, 0.05f0, 1f0),
    ),
  )

  # the focal plane at depth z: the camera looks along -z from `focal`
  focal = get_focal_distance(scene.camera)
  set_focus(z) = begin
    for d in dofs
      d.focus = focal - z
    end
    nothing
  end
  set_focus(DEPTHS[1])

  # the camera sways: parallax between depths, for free
  pilot = VGroup()
  add_updater!(pilot, (m, dt) -> begin
    move_to!(scene.frame, Point3f(0.35 * sin(0.4 * scene.t), 0, 0))
    nothing
  end)
  add!(scene, pilot)

  wait!(scene, 1.0)
  # from nearest to farthest, stopping at each
  for k in 1:4
    z0, z1 = DEPTHS[k], DEPTHS[k + 1]
    play!(
      scene,
      UpdateFromAlphaFunc(cards[k], (m, a) -> set_focus(z0 + a * (z1 - z0)));
      run_time = 1.2,
    )
    wait!(scene, 0.8)
  end
  # and back in one continuous move
  play!(
    scene,
    UpdateFromAlphaFunc(cards[1], (m, a) -> set_focus(DEPTHS[5] + a * (DEPTHS[1] - DEPTHS[5])));
    run_time = 2.4,
  )
  wait!(scene, 1.2)
end

if abspath(PROGRAM_FILE) == @__FILE__
  Scene(
    construct;
    output = joinpath(@__DIR__, "05_rack_focus.mp4"),
    fps = 30,
    resolution = (1280, 720),
  )
end

# Demo 10 · MOTION BLUR — each frame is the average of 8 exposures.
#
#     Scene(construct; motion_blur = 8, shutter = 0.5)
#
# This is not a directional smear painted over the image: the engine advances
# the scene's STATE between sub-exposures and averages (in linear light).
# Each object then blurs along ITS trajectory — straight lines, arcs,
# rotations, camera movement — and with `shutter = 0.5` (cinema's 180°
# shutter), a fast wheel's spokes merge into a disc, as in a real camera.
#
# Three things in one shot: a title whipping in, an accelerating wheel,
# four orbiting particles, and finally a camera sweep that blurs everything
# at once. Manim has no motion blur.
#
# NOTE: the engine does not support motion blur inside the render loop:
# `Scene` with `motion_blur > 1` raises an error. This scene keeps its
# original entry point; use `render_frame_motion` for a single blurred frame.
#
#   julia --project=. examples/demo/10_motion_blur.jl

using Janim

function construct(scene)
  title = TextMobject("motion blur"; size = 0.95, color = WHITE)
  move_to!(title, Point3f(-10.0, 2.4, 0))       # off screen, to the left

  # a spoked wheel: when spinning fast, its spokes merge into a disc
  wheel = VGroup()
  for k in 0:5
    spoke = Rectangle(width = 3.0, height = 0.16)
    set_fill!(spoke; color = "#FFD25E", opacity = 1.0)
    set_stroke!(spoke; opacity = 0)
    rotate!(spoke, k * TAU / 12)
    add!(wheel, spoke)
  end
  rim = Circle(radius = 1.55)
  set_stroke!(rim; color = "#FFD25E", width = 8.0)
  add!(wheel, rim)
  hub = Circle(radius = 0.22, fill_opacity = 1.0)
  set_fill!(hub; color = "#FF3D8B", opacity = 1.0)
  set_stroke!(hub; opacity = 0)
  wheel_center = Point3f(-3.4, -0.9, 0)
  move_to!(wheel, wheel_center)
  move_to!(hub, wheel_center)

  # rotation is a CLOSED-FORM function of time: accelerates for 3 s, then runs at 3 rev/s
  ω_max, T_acc = 3.0 * TAU, 3.0
  angle(t) = t < T_acc ? ω_max * t^2 / (2T_acc) : ω_max * (t - T_acc / 2)
  θ_prev = Ref(0.0)
  add_updater!(wheel, (m, dt) -> begin
    θ = angle(scene.t)
    rotate!(m, θ - θ_prev[]; about_point = wheel_center)
    θ_prev[] = θ
    nothing
  end)

  # four particles in fast orbits: each follows its own arc
  orbit_center = Point3f(3.4, -0.9, 0)
  ring = Circle(radius = 1.8)
  move_to!(ring, orbit_center)
  set_stroke!(ring; color = "#25405C", width = 2.0)
  orbiters = VGroup()
  for (k, c) in enumerate(("#FF3D8B", "#39D0FF", "#7FDD58", "#FFFFFF"))
    d = Dot(ORIGIN; radius = 0.18)
    set_fill!(d; color = c)
    add!(orbiters, d)
  end
  add_updater!(orbiters, (m, dt) -> begin
    t = scene.t
    for (k, d) in enumerate(m.submobjects)
      φ = 1.3 * TAU * t + (k - 1) * TAU / 4
      move_to!(d, orbit_center + Point3f(1.8cos(φ), 1.8sin(φ), 0))
    end
    nothing
  end)

  caption = TextMobject(
    "motion_blur = 8, shutter = 0.5: the state advances between sub-exposures";
    size = 0.32,
    color = GREY_C,
  )
  to_edge!(caption, DOWN; buff = 0.35)

  add!(scene, wheel, hub, ring, orbiters, title, caption)

  # 1 · the title whips in
  play!(
    scene,
    animate(title, (move_to!, Point3f(0, 2.4, 0)); rate_func = ease_out_quint);
    run_time = 0.6,
  )
  # 2 · the wheel accelerates and the particles orbit
  wait!(scene, 5.0)
  # 3 · camera sweep: everything blurs at once, including stationary objects
  play!(
    scene,
    animate(scene.frame, (move_to!, Point3f(3.2, -0.6, 0)), (scale_frame!, 0.6));
    run_time = 0.7,
  )
  wait!(scene, 0.8)
  play!(
    scene,
    animate(scene.frame, (move_to!, ORIGIN), (scale_frame!, 1 / 0.6));
    run_time = 0.7,
  )
  wait!(scene, 1.2)
end

if abspath(PROGRAM_FILE) == @__FILE__
  Scene(
    construct;
    output = joinpath(@__DIR__, "10_motion_blur.mp4"),
    fps = 30,
    resolution = (1280, 720),
    motion_blur = 8,
    shutter = 0.5,
  )
end

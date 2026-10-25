# Demo 11 · CHASE AND MINIMAP — three cameras and a fixed HUD.
#
# A comet travels along a trefoil knot through three gates. On screen,
# three views of the SAME world at once:
#
#   · the main view, with the scene camera orbiting through `animate` in
#     two segments: the original example's 11 s and another 10 continuing
#     around the orbit, so the comet makes two passes through the gates;
#   · CHASE: a layer whose camera follows the comet with an updater
#     (`move_to!` the comet's center, every frame) — the idiom that requires
#     a `ZoomedScene` in CE is an updater on a `CameraFrame` here;
#   · TOP: an overhead minimap in a SQUARE window — the window crops its
#     camera view to the largest central section with its aspect ratio,
#     so a square window on a 16:9 camera shows the central square.
#
# The entire HUD (frames, labels, caption) uses `fix_in_frame!`: a layer's
# window is projected by the PARENT's camera, and a screen-fixed mobject
# stays still even when the main camera orbits — this is why the boxes
# do not drift during the camera flight.
#
# The trail is ONE `TracedPath` shared by all three layers: the updater
# list is deduplicated by identity, so it records one point per frame,
# not three.
#
# This is `examples/scenes/12_chase_camera.jl` with English labels and ten
# more seconds of flight.
#
#   julia --project=. examples/demo/11_chase_camera.jl

using Janim
using LinearAlgebra: cross, norm, normalize

knot(t) = Point3f(
  0.85 * (sin(t) + 2sin(2t)),
  0.85 * (cos(t) - 2cos(2t)),
  -0.85 * sin(3t),
)

function construct(scene)
  reorient!(scene.frame, -30.0, 66.0; height = 9.5)

  # ── the world: floor, gates, comet and its trail ─────────────────────
  floor = NumberPlane(
    (-4.0, 4.0, 1.0),
    (-4.0, 4.0, 1.0);
    width = 8.0,
    height = 8.0,
    background_line_color = "#1E3350",
    faded_opacity = 0.10,
  )

  gate(t0) = begin
    g = Torus(;
      r1 = 0.42,
      r2 = 0.055,
      resolution = (49, 25),
    )
    set_color!(g; color = "#8AE08A")
    apply_depth_test!(g)
    p = knot(t0)
    v = normalize(Point3f(knot(t0 + 1e-3) - p))
    axis = cross([0.0, 0.0, 1.0], [v...])
    s = norm(axis)
    s > 1e-6 && rotate!(g, atan(s, v[3]); axis = axis)
    move_to!(g, p)
    g
  end
  gates = [gate(0.8), gate(2.9), gate(5.0)]

  comet = Sphere(; radius = 0.14)
  set_color!(comet; color = "#FFD25E")
  apply_depth_test!(comet)
  τ = Ref(0.0)
  add_updater!(comet, (m, dt) -> begin
    τ[] += 0.55 * dt
    move_to!(m, knot(τ[]))
  end)
  trail = TracedPath(
    () -> get_center(comet);
    stroke_color = "#FFD25E",
    stroke_width = 2.5,
    time_traced = 4.0,
  )

  world = [floor.group, gates..., trail, comet]

  # ── the other two cameras ────────────────────────────────────────────
  cam_chase = CameraFrame()
  reorient!(cam_chase, -30.0, 66.0)
  set_frame_height!(cam_chase, 2.4)
  add_updater!(cam_chase, f -> move_to!(f, get_center(comet)))

  cam_map = CameraFrame()
  set_frame_height!(cam_map, 7.5)             # overhead: φ = 0 is the top view

  # ── the HUD, fixed to the screen ────────────────────────────────────────
  w_chase = Rectangle(
    width = 4.2,
    height = 4.2 * 9 / 16,
  )
  set_stroke!(w_chase; color = GREY_B, width = 3.0)
  set_fill!(w_chase; opacity = 0)
  to_corner!(w_chase, UR; buff = 0.35)

  w_map = Square(side_length = 2.9)
  set_stroke!(w_map; color = GREY_B, width = 3.0)
  set_fill!(w_map; opacity = 0)
  to_corner!(w_map, DR; buff = 0.35)

  tag(txt, w) = begin
    t = TextMobject(txt; size = 0.24, color = GREY_B)
    align_to!(t, w, UL)
    shift!(t, Point3f(0.14, -0.26, 0))
    t
  end
  caption = TextMobject(
    "three cameras, one world — the HUD does not drift: fix_in_frame";
    size = 0.34,
    color = GREY_C,
  )
  to_corner!(caption, DL; buff = 0.4)
  hud = [w_chase, w_map, tag("CHASE", w_chase), tag("TOP", w_map), caption]
  foreach(fix_in_frame!, hud)

  use_composition!(
    scene,
    Composition(
      Layer(world...),
      Layer(world...; camera = cam_chase, window = w_chase),
      Layer(world...; camera = cam_map, window = w_map),
      Layer(hud...);
      background = (0.015f0, 0.02f0, 0.04f0, 1f0),
    ),
  )

  # two flight segments: the original and ten more seconds continuing around the orbit
  wait!(scene, 0.5)
  play!(scene, animate(scene.frame, (reorient!, 25.0, 58.0)); run_time = 11.0)
  play!(scene, animate(scene.frame, (reorient!, 85.0, 64.0)); run_time = 10.0)
  wait!(scene, 0.5)
end

if abspath(PROGRAM_FILE) == @__FILE__
  Scene(
    construct;
    output = joinpath(@__DIR__, "11_chase_camera.mp4"),
    fps = 30,
    resolution = (1280, 720),
  )
end

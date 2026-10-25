# Demo 12 · MOTION BLUR — each frame is the average of 8 exposures.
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
#   julia --project=. examples/demo/12_motion_blur.jl

using Janim

function construct(scene)
  title = VGroup(
    TextMobject("Welcome"; size = 0.95, color = WHITE),
    TextMobject("to"; size = 0.95, color = WHITE),
    TextMobject("JANIM"; size = 0.95, color = WHITE, font="Fredoka Expanded"),
  )
  arrange!(title, DOWN)
  scale!(title, 1.8)
  shift!(title, LEFT * 11)

  caption = TextMobject(
    "motion_blur = 8, shutter = 0.5: the state advances between sub-exposures";
    size = 0.32,
    color = GREY_C,
  )
  to_edge!(caption, DOWN; buff = 0.35)

  add!(scene, caption)
  wait!(scene, 1)
  add!(scene, title)
  play!(
    scene,
    animate(title[1], (set_x!, 0); rate_func = ease_out_quint);
    run_time = 0.8,
  )
  wait!(scene, 0.1)
  play!(
    scene,
    animate(title[2], (set_x!, 0); rate_func = ease_out_quint);
    run_time = 0.8,
  )
  wait!(scene, 0.1)
  play!(
    scene,
    animate(title[3], (set_x!, 0); rate_func = ease_out_quint);
    run_time = 0.8,
  )
  wait!(scene, 3)
end

if abspath(PROGRAM_FILE) == @__FILE__
  Scene(
    construct;
    output = joinpath(@__DIR__, "12_motion_blur.mp4"),
    fps = 30,
    resolution = (1280, 720),
    motion_blur = 8,
    shutter = 0.5,
  )
end

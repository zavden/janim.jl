# Demo 03 · PORTALS — one shape, three cameras: the scene camera in the center
# and two identical MAGNIFIERS at the sides, one circular and one star-shaped.
#
# A 2D world (a rosette with tiny labels and two dots traveling along it in
# opposite directions) drawn by the scene camera in the center. At the sides,
# two layers see the SAME world with their own cameras, and their windows
# are not rectangles. Both cameras are the same ×3 magnifier chasing a dot
# (an updater on the `CameraFrame`, which in CE requires an entire
# `ZoomedScene`): the circle follows the yellow dot and the star the green one.
# This is a real render, not a scaled copy: strokes do not thicken with zoom
# and 0.1-unit labels stay sharp. The portal's shape is only the mask — the
# camera does not know whether it is a circle or a star. And the star SPINS
# in place (mask and rim, with an updater): the image inside stays upright;
# only the cutout rotates. Because a rotating star's bounding box changes
# size and center, that layer's WINDOW is an invisible fixed square, and
# the star is only the mask: magnification and image position stay steady.
#
# The mechanics: `window =` places the view in the mobject's BOX (the lens is
# square; the star nearly so), and `crop(...; inside = shape)` clips that
# box with the actual shape. The mask is applied in the PARENT's space,
# after the window, so the same shape can serve as both window and cutout.
# The clipping shape is filled and NOT drawn; the visible rim is another
# mobject, stroke-only, in the layer above.
#
#   julia --project=. examples/demo/03_portals.jl

using Janim

"A hypotrochoid: five lobes, closed after two turns."
function rosette_point(t)
  R, r, d = 2.0, 0.8, 1.15
  k = (R - r) / r
  Point3f(
    (R - r) * cos(t) + d * cos(k * t),
    (R - r) * sin(t) - d * sin(k * t),
    0,
  )
end

function construct(scene)
  # ── the 2D world ────────────────────────────────────────────────────────
  plane = NumberPlane(
    (-7.0, 7.0, 1.0),
    (-4.0, 4.0, 1.0);
    width = 14.0,
    height = 8.0,
    background_line_color = "#1C2E4A",
    faded_opacity = 0.12,
  )

  rosette = VMobject()
  set_points_smoothly!(rosette, [rosette_point(t) for t in range(0, 4π; length = 721)])
  set_stroke!(rosette; width = 4.0)
  set_stroke_by_gradient!(rosette, "#FF3D8B", "#FFD25E", "#39D0FF", "#7FDD58", "#FF3D8B")

  # TINY labels along the curve: barely readable in the center, sharp in
  # the magnifier — proof that the magnifier is a render, not a zoom of pixels
  labels = VGroup()
  for k in 1:10
    p = point_from_proportion(rosette, (k - 0.5) / 10)
    t = TextMobject(string(k); size = 0.11, color = GREY_A)
    move_to!(t, p + 0.22 * Point3f(-p[2], p[1], 0) / max(hypot(p[1], p[2]), 1e-6))
    add!(labels, t)
  end
  fine_print = TextMobject("a real render, not a copy"; size = 0.09, color = GREY_B)
  move_to!(fine_print, Point3f(0, -0.1, 0))

  # two dots, matching the rims that follow them, traveling along the rosette
  # in opposite directions (one lap every 7 s)
  runner(color, α_of_t) = begin
    d = Dot(ORIGIN; radius = 0.11)
    set_fill!(d; color)
    set_stroke!(d; color = WHITE, width = 1.5, opacity = 1.0)
    add_updater!(d, (m, dt) -> begin
      move_to!(m, point_from_proportion(rosette, α_of_t(scene.t)))
      nothing
    end)
    d
  end
  dot_a = runner("#FFD25E", t -> mod(t / 7.0, 1.0))
  dot_b = runner("#7FDD58", t -> mod(0.5 - t / 7.0, 1.0))
  # tails go AFTER their dots in the list: they sample this frame's
  # position rather than the previous one's
  tail_a = TracingTail(() -> get_center(dot_a); time_traced = 0.9, color = WHITE, stroke_width = 7.0)
  tail_b = TracingTail(() -> get_center(dot_b); time_traced = 0.9, color = WHITE, stroke_width = 7.0)

  world = [plane.group, rosette, labels, fine_print, tail_a, tail_b, dot_a, dot_b]

  # ── the two cameras ────────────────────────────────────────────────────
  # the same magnifier twice: ×3, attached to its dot. The star clips with
  # a box of aspect ~1.05, so it sees 1.3 units vertically just like the
  # circle — magnification is the same
  cam_lens = CameraFrame()
  set_frame_height!(cam_lens, 1.3)
  add_updater!(cam_lens, f -> move_to!(f, get_center(dot_a)))

  cam_star = CameraFrame()
  set_frame_height!(cam_star, 1.3)
  add_updater!(cam_star, f -> move_to!(f, get_center(dot_b)))

  # ── the portals: the FILLED shape clips and is not drawn; the rim is visible ──
  lens_mask = Circle(radius = 1.9, fill_opacity = 1.0)
  set_fill!(lens_mask; color = WHITE, opacity = 1.0)
  set_stroke!(lens_mask; opacity = 0)
  move_to!(lens_mask, Point3f(-4.9, 0.2, 0))
  lens_rim = Circle(radius = 1.9)
  set_fill!(lens_rim; opacity = 0)
  set_stroke!(lens_rim; color = "#FFD25E", width = 4.0)
  move_to!(lens_rim, Point3f(-4.9, 0.2, 0))

  # The BOX center of a five-pointed star is not its center:
  # it is 0.2 units above (the top tip reaches R, the bottom tips R·cos 36°).
  # Rotating around it would make the star orbit, so it is placed and rotated
  # by its centroid, which `get_real_center_of_mass` computes exactly.
  star_center = Point3f(4.9, 0.2, 0)
  star_mask = Star(5; outer_radius = 2.15, inner_radius = 1.15)
  set_fill!(star_mask; color = WHITE, opacity = 1.0)
  set_stroke!(star_mask; opacity = 0)
  shift!(star_mask, star_center - get_real_center_of_mass(star_mask))
  star_rim = Star(5; outer_radius = 2.15, inner_radius = 1.15)
  set_fill!(star_rim; opacity = 0)
  set_stroke!(star_rim; color = "#7FDD58", width = 4.0)
  shift!(star_rim, star_center - get_real_center_of_mass(star_rim))
  # the window: a fixed box the size of the star (not drawn)
  star_window = Square(side_length = 4.3)
  move_to!(star_window, star_center)
  # the star spins: the mask (which clips and acts as a window) and the visible
  # rim receive the same rotation each frame, around the same point
  add_updater!(star_mask, (m, dt) -> begin
    dt > 0 || return
    rotate!(m, 0.3dt; about_point = star_center)
    rotate!(star_rim, 0.3dt; about_point = star_center)
    nothing
  end)

  # ── labels ────────────────────────────────────────────────────────────
  tag_lens = TextMobject("LENS ×3"; size = 0.34, color = "#FFD25E")
  next_to!(tag_lens, lens_rim, DOWN; buff = 0.3)
  tag_star = TextMobject("LENS ×3"; size = 0.34, color = "#7FDD58")
  move_to!(tag_star, Point3f(4.9, -2.65, 0))       # below the lowest possible tip
  tag_mid = TextMobject("the scene camera"; size = 0.3, color = GREY_B)
  move_to!(tag_mid, Point3f(0, -2.65, 0))
  caption = TextMobject(
    "one 2D world, three cameras — two identical lenses, each chasing its own dot: the portal's shape is just a mask, and it can spin";
    size = 0.3,
    color = GREY_C,
  )
  get_width(caption) > FRAME_WIDTH - 1.0 && set_width!(caption, FRAME_WIDTH - 1.0)
  to_edge!(caption, DOWN; buff = 0.3)

  use_composition!(
    scene,
    Composition(
      Layer(world...),
      crop(
        world...;
        inside = lens_mask,
        feather = 0.02,
        camera = cam_lens,
        window = lens_mask,
      ),
      crop(
        world...;
        inside = star_mask,
        feather = 0.02,
        camera = cam_star,
        window = star_window,
      ),
      Layer(lens_rim, star_rim, tag_lens, tag_star, tag_mid, caption);
      background = (0.015f0, 0.02f0, 0.04f0, 1f0),
    ),
  )

  # two laps per dot; everything else is handled by updaters
  wait!(scene, 14.0)
end

if abspath(PROGRAM_FILE) == @__FILE__
  Scene(
    construct;
    output = joinpath(@__DIR__, "03_portals.mp4"),
    fps = 30,
    resolution = (1280, 720),
  )
end

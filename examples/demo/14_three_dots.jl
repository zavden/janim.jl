# Demo 14 · THREE DOTS, A MILLION TIMES — chaos you can watch tearing.
#
# Three bodies attract each other. Not once: 1,000,000 copies of the same
# three, each one moved about a millionth from the others. They are drawn on
# top of one another, so for several seconds there are just three dots and
# their trails. Then the copies disagree, the dots stretch into threads and
# tear into clouds: that is what "sensitive to the initial conditions" looks
# like. The number at the bottom is read from the simulation itself: the
# median distance from the copies to the first one.
#
# The picture is not made of mobjects. Every frame the copies are counted into
# an image (one channel of light for each body), the light of the frames
# before fades instead of being erased, and the array is written straight into
# an `ImageMobject`, in a layer with `Bloom`. A count of light is what three
# million points need: a crowd is bright and a stray copy is still visible.
#
# The integration and the count are plain loops, split among the threads Julia
# was started with: give it several.
#
#   julia -t 6 --project=. examples/demo/14_three_dots.jl

using Janim
using Random

const COPIES = 1_000_000
const DT, SOFTENING = 0.004f0, 0.0064f0        # leapfrog step; the bodies never quite collide
const POSITIONS = (0.104159f0, 0.036870f0, -0.617303f0, 0.639445f0, 0.513144f0, -0.676315f0)
const VELOCITIES = (0.291057f0, 0.622840f0, -0.091804f0, 0.364427f0, -0.199253f0, -0.987267f0)
const COLORS = ((1.00f0, 0.42f0, 0.14f0), (0.18f0, 0.58f0, 1.00f0), (0.50f0, 0.88f0, 0.35f0))
const WIDTH, HEIGHT = 640, 360
const PIXELS_PER_UNIT = 112.0f0

"Half a kick from one body on another."
@inline function pull(x1, y1, x2, y2)
  dx, dy = x2 - x1, y2 - y1
  r = dx * dx + dy * dy + SOFTENING
  k = DT / (r * sqrt(r))
  return dx * k, dy * k
end

"`steps` leapfrog steps for the copies of `range`, counting their light in `sheet`."
function advance!(state, range, steps, sheet)
  x1, y1, x2, y2, x3, y3, u1, v1, u2, v2, u3, v3 = state
  for step in 1:steps
    @inbounds @simd for i in range
      ax, ay = pull(x1[i], y1[i], x2[i], y2[i])
      bx, by = pull(x1[i], y1[i], x3[i], y3[i])
      cx, cy = pull(x2[i], y2[i], x3[i], y3[i])
      u1[i] += ax + bx; v1[i] += ay + by
      u2[i] += cx - ax; v2[i] += cy - ay
      u3[i] -= bx + cx; v3[i] -= by + cy
      x1[i] += DT * u1[i]; y1[i] += DT * v1[i]
      x2[i] += DT * u2[i]; y2[i] += DT * v2[i]
      x3[i] += DT * u3[i]; y3[i] += DT * v3[i]
    end
    # each step marks a different part of the copies: the trail has no gaps
    # and every frame receives the same light
    first_marked = first(range) + mod(step - first(range), steps)
    for (body, (x, y)) in enumerate(((x1, y1), (x2, y2), (x3, y3)))
      @inbounds for i in first_marked:steps:last(range)
        column = x[i] * PIXELS_PER_UNIT + WIDTH / 2f0 + 30
        row = HEIGHT / 2f0 - y[i] * PIXELS_PER_UNIT
        (0 <= column < WIDTH && 0 <= row < HEIGHT) || continue
        sheet[body, unsafe_trunc(Int, column) + 1, unsafe_trunc(Int, row) + 1] += 1f0
      end
    end
  end
end

"From light counted to colors: a crowd is dimmed, a lonely copy is not lost."
function develop!(pixels, light)
  Threads.@threads for row in 1:HEIGHT
    @inbounds for column in 1:WIDTH
      # a tenth of the count, so that a million looks like a hundred thousand
      a, b, c = ntuple(body -> 0.055f0 * (light[body, column, row] / 10)^0.42f0, 3)
      for channel in 1:3
        value = a * COLORS[1][channel] + b * COLORS[2][channel] + c * COLORS[3][channel]
        pixels[channel, column, row] = unsafe_trunc(UInt8, 255 * (1 - exp(-1.6f0 * value)))
      end
    end
  end
end

"Linear interpolation through the keys."
function between(t, times, values)
  t >= times[end] && return values[end]
  k = findlast(<=(t), times)
  values[k] + (values[k+1] - values[k]) * (t - times[k]) / (times[k+1] - times[k])
end

function construct(scene)
  # twelve arrays of a million: x and y of three bodies, then their velocities.
  # The copies differ by about 1e-6
  rng = Xoshiro(1)
  state = ntuple(12) do k
    k <= 6 ? POSITIONS[k] .+ 1f-6 .* randn(rng, Float32, COPIES) : fill(VELOCITIES[k-6], COPIES)
  end

  # one sheet of counts for each thread, added at the end of the frame
  chunks = collect(Iterators.partition(1:COPIES, cld(COPIES, Threads.nthreads())))
  sheets = [zeros(Float32, 3, WIDTH, HEIGHT) for _ in chunks]
  light = zeros(Float32, 3, WIDTH, HEIGHT)
  pixels = fill(0x00, 4, WIDTH, HEIGHT)
  pixels[4, :, :] .= 0xff
  picture = ImageMobject(pixels; height = FRAME_HEIGHT)

  steps_done = 0
  add_updater!(picture, (m, dt) -> begin
    # the clock of the bodies: brisk at first, faster once they begin to tear
    target = floor(Int, between(scene.t, (0.0, 7.0, 11.0), (0.4, 11.3, 17.6)) / DT)
    steps = target - steps_done
    steps > 0 || return
    Threads.@threads for k in eachindex(chunks)
      advance!(state, chunks[k], steps, sheets[k])
    end
    light .*= exp(-steps * DT / 0.3f0)
    for sheet in sheets
      light .+= sheet
      fill!(sheet, 0)
    end
    steps_done = target
    develop!(m.pixels, light)
    nothing
  end)

  # ── the words ───────────────────────────────────────────────────────────
  count = TextMobject("1,000,000 copies of three bodies"; size = 0.34, color = GREY_A)
  to_corner!(count, DL; buff = 0.4)
  word = TextMobject("apart:"; size = 0.34, color = GREY_A)
  to_corner!(word, DR; buff = 0.4)
  shift!(word, 1.7 * LEFT)
  apart = DecimalNumber(0.0; num_decimal_places = 6, size = 0.34, color = WHITE)

  x1, y1, x2, y2, x3, y3 = state
  function measure(m)
    sample = 501:500:COPIES
    away = [hypot(x[i] - x[1], y[i] - y[1]) for (x, y) in ((x1, y1), (x2, y2), (x3, y3)) for i in sample]
    sort!(away)
    set_value!(m, Float64(away[end÷2]))
    next_to!(m, word, RIGHT; buff = 0.2)
    nothing
  end
  measure(apart)
  add_updater!(apart, measure)

  use_composition!(
    scene,
    Composition(
      Layer(picture; effects = [Bloom(threshold = 0.5, intensity = 0.7, sigma = 0.08)]),
      Layer(count, word, apart);
      background = (0f0, 0f0, 0f0, 1f0),
    ),
  )
  wait!(scene, 12.0)
end

if abspath(PROGRAM_FILE) == @__FILE__
  Scene(
    construct;
    output = joinpath(@__DIR__, "14_three_dots.mp4"),
    fps = 30,
    resolution = (1280, 720),
  )
end

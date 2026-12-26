# Demo 14 · TRES PUNTOS, UN MILLÓN DE VECES — el caos que se ve rasgarse.
#
# Tres cuerpos se atraen. No una vez: 1.000.000 copias de los mismos tres, cada una
# movida cerca de una millonésima respecto a las demás. Se dibujan unas sobre
# otras, así que durante varios segundos solo hay tres puntos y sus estelas.
# Luego las copias dejan de coincidir, los puntos se estiran en hilos y se rasgan
# en nubes: así se ve ser «sensible a las condiciones iniciales». El número de
# abajo se lee de la propia simulación: la distancia mediana de las copias a la
# primera.
#
# La imagen no está hecha de mobjects. En cada fotograma las copias se cuentan en
# una imagen (un canal de luz por cuerpo), la luz de los fotogramas anteriores se
# apaga poco a poco en vez de borrarse, y la matriz se escribe directamente en un
# `ImageMobject`, en una capa con `Bloom`. Contar luz es lo que piden tres millones de
# puntos: una multitud brilla y una copia suelta se sigue viendo.
#
# La integración y la cuenta son bucles corrientes, repartidos entre los hilos con
# los que se ha arrancado Julia: conviene darle varios.
#
#   julia -t 6 --project=. examples/demo/14_three_dots.jl

using Janim
using Random

const COPIES = 1_000_000
const DT, SOFTENING = 0.004f0, 0.0064f0        # paso de salto de rana; los cuerpos nunca llegan a chocar
const POSITIONS = (0.104159f0, 0.036870f0, -0.617303f0, 0.639445f0, 0.513144f0, -0.676315f0)
const VELOCITIES = (0.291057f0, 0.622840f0, -0.091804f0, 0.364427f0, -0.199253f0, -0.987267f0)
const COLORS = ((1.00f0, 0.42f0, 0.14f0), (0.18f0, 0.58f0, 1.00f0), (0.50f0, 0.88f0, 0.35f0))
const WIDTH, HEIGHT = 640, 360
const PIXELS_PER_UNIT = 112.0f0

"El empujón de un cuerpo sobre otro."
@inline function pull(x1, y1, x2, y2)
  dx, dy = x2 - x1, y2 - y1
  r = dx * dx + dy * dy + SOFTENING
  k = DT / (r * sqrt(r))
  return dx * k, dy * k
end

"`steps` pasos de salto de rana para las copias de `range`, contando su luz en `sheet`."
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
    # cada paso marca una parte distinta de las copias: la estela no tiene huecos
    # y cada fotograma recibe la misma luz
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

"De la luz contada a colores: la multitud se atenúa y la copia suelta no se pierde."
function develop!(pixels, light)
  Threads.@threads for row in 1:HEIGHT
    @inbounds for column in 1:WIDTH
      # un décimo de la cuenta, para que un millón se vea como cien mil
      a, b, c = ntuple(body -> 0.055f0 * (light[body, column, row] / 10)^0.42f0, 3)
      for channel in 1:3
        value = a * COLORS[1][channel] + b * COLORS[2][channel] + c * COLORS[3][channel]
        pixels[channel, column, row] = unsafe_trunc(UInt8, 255 * (1 - exp(-1.6f0 * value)))
      end
    end
  end
end

"Interpolación lineal por las claves."
function between(t, times, values)
  t >= times[end] && return values[end]
  k = findlast(<=(t), times)
  values[k] + (values[k+1] - values[k]) * (t - times[k]) / (times[k+1] - times[k])
end

function construct(scene)
  # doce vectores de un millón: x e y de tres cuerpos y luego sus velocidades.
  # Las copias difieren en cerca de 1e-6
  rng = Xoshiro(1)
  state = ntuple(12) do k
    k <= 6 ? POSITIONS[k] .+ 1f-6 .* randn(rng, Float32, COPIES) : fill(VELOCITIES[k-6], COPIES)
  end

  # una hoja de cuentas por hilo, que se suman al final del fotograma
  chunks = collect(Iterators.partition(1:COPIES, cld(COPIES, Threads.nthreads())))
  sheets = [zeros(Float32, 3, WIDTH, HEIGHT) for _ in chunks]
  light = zeros(Float32, 3, WIDTH, HEIGHT)
  pixels = fill(0x00, 4, WIDTH, HEIGHT)
  pixels[4, :, :] .= 0xff
  picture = ImageMobject(pixels; height = FRAME_HEIGHT)

  steps_done = 0
  add_updater!(picture, (m, dt) -> begin
    # el reloj de los cuerpos: vivo al principio, más rápido cuando empiezan a rasgarse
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

  # ── los rótulos ───────────────────────────────────────────────────────────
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

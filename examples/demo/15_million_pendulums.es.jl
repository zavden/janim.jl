# Demo 15 · UN PÉNDULO DOBLE EN CADA PÍXEL — y la isla que nunca da la vuelta.
#
# Cada píxel de la imagen es un péndulo doble: los dos ángulos con los que
# empieza son su sitio en la pantalla, ambos de −180° a 180°, y su color dice
# dónde están ahora sus dos brazos. 921.600 péndulos se sueltan en reposo; el
# mapa liso se rompe en polvo. En el centro una región se mantiene entera. Sobre
# la imagen en movimiento se deduce el porqué: un péndulo empieza con menos
# energía de la que hace falta para dar la vuelta a un brazo siempre que
# 2 cos θ₁ + cos θ₂ > 1, así que nunca la dará. La curva de esa ecuación se
# dibuja sobre los péndulos, y la última línea se lee de la propia simulación:
# quién ha pasado por arriba, y cuántos de ellos estaban dentro de la curva.
#
# Una línea de Julia, `island`, dibuja la curva y elige quién está dentro. Los
# péndulos se integran con Runge-Kutta de cuarto orden, repartidos entre los
# hilos con los que se ha arrancado Julia (las ecuaciones
# de movimiento del péndulo doble, como en cualquier libro de mecánica); la matriz
# de colores se escribe directamente en un `ImageMobject`. La paleta cíclica se
# calcula en OKLab (B. Ottosson, 2020).
#
#   julia -t 6 --project=. examples/demo/15_million_pendulums.jl

using Janim

const WIDTH, HEIGHT = 1280, 720
const GRAVITY = 9.81f0
const STEP = 1.0f0 / 120                       # segundos de un paso de Runge-Kutta

"Positivo donde la energía en reposo no basta para dar la vuelta a un brazo."
island(a, b) = 2cos(a) + cos(b) - 1

"La derivada de ángulos y velocidades, con brazos y masas iguales."
@inline function swing(a, b, u, v)
  s, c = sincos(a - b)
  sa, sb = sin(a), sin(b)
  d = 2 - c * c
  du = (-s * c * u * u - s * v * v + GRAVITY * sb * c - 2GRAVITY * sa) / d
  dv = (2s * u * u + s * c * v * v + 2GRAVITY * sa * c - 2GRAVITY * sb) / d
  return u, v, du, dv
end

@inline function runge_kutta(y, h)
  p = swing(y...)
  q = swing((y .+ 0.5f0 .* h .* p)...)
  r = swing((y .+ 0.5f0 .* h .* q)...)
  s = swing((y .+ h .* r)...)
  return y .+ (h / 6) .* (p .+ 2 .* q .+ 2 .* r .+ s)
end

"`steps` pasos de cada péndulo, anotando quién ha pasado por arriba."
function advance!(state, over, steps)
  a, b, u, v = state
  Threads.@threads for block in collect(Iterators.partition(eachindex(a), 1024))
    for _ in 1:steps
      @inbounds @simd for i in block
        a[i], b[i], u[i], v[i] = runge_kutta((a[i], b[i], u[i], v[i]), STEP)
        over[i] |= (abs(a[i]) > Float32(π)) | (abs(b[i]) > Float32(π))
      end
    end
  end
end

"Un color para cada par de ángulos, continuo en toda la vuelta, en luz lineal."
@inline function palette(a, b)
  s, c = sincos(b)
  k = 0.80f0 + 0.20f0 * cos(a)
  L = (0.575f0 + 0.285f0c) * k
  A = (0.022f0 + 0.004f0c - 0.115f0s) * k
  B = (0.012f0 + 0.078f0c - 0.046f0s) * k
  l = (L + 0.396338f0A + 0.215804f0B)^3
  m = (L - 0.105561f0A - 0.063854f0B)^3
  n = (L - 0.089484f0A - 1.291486f0B)^3
  return (clamp(4.076742f0l - 3.307712f0m + 0.230970f0n, 0f0, 1f0),
          clamp(-1.268438f0l + 2.609757f0m - 0.341319f0n, 0f0, 1f0),
          clamp(-0.004196f0l - 0.703419f0m + 1.707615f0n, 0f0, 1f0))
end

"Los colores a `pixels`; `dim` los oscurece, a la isla menos que al resto."
function paint!(pixels, state, inside, dim)
  a, b = state
  Threads.@threads for i in eachindex(a)
    shade = 1 - dim * ifelse(inside[i], 0.35f0, 0.7f0)
    color = palette(a[i], b[i])
    for channel in 1:3
      pixels[4i-4+channel] = round(UInt8, 255 * (color[channel] * shade)^(1 / 2.2f0))
    end
  end
end

function construct(scene)
  # los ángulos de cada píxel, en reposo; la fila 1 es la de arriba
  a = vec(Float32[((i - 0.5) / WIDTH - 0.5) * TAU for i in 1:WIDTH, j in 1:HEIGHT])
  b = vec(Float32[(0.5 - (j - 0.5) / HEIGHT) * TAU for i in 1:WIDTH, j in 1:HEIGHT])
  state = (a, b, zero(a), zero(a))
  inside = island.(a, b) .> 0
  over = fill(false, length(a))
  dim = ValueTracker(0.0)

  pixels = fill(0xff, 4, WIDTH, HEIGHT)
  board = ImageMobject(pixels; height = FRAME_HEIGHT)
  paint!(pixels, state, inside, 0f0)

  clock, simulated = 0.0, 0.0
  add_updater!(board, (m, dt) -> begin
    dt > 0 || return
    # cámara lenta cuando llega la fórmula
    clock += dt * (scene.t < 6.0 ? 1.0 : 0.25)
    steps = floor(Int, (clock - simulated) / STEP + 1e-9)
    advance!(state, over, steps)
    simulated += steps * STEP
    paint!(m.pixels, state, inside, Float32(get_value(dim)))
    nothing
  end)
  add!(scene, dim, board)

  # ── la fórmula, deducida sobre los péndulos ────────────────────────
  outlined(m) = (set_stroke!(m; color = BLACK, width = 7, behind = true); m)
  function formula(tex)
    f = outlined(Tex(tex; size = 0.8, isolate = [raw"2\cos\theta_1+\cos\theta_2"]))
    move_to!(f, 0.35 * UP)
    f
  end
  function words(text, y)
    w = outlined(TextMobject(text; size = 0.36))
    move_to!(w, y * UP)
    w
  end

  energy = formula(raw"-mg\ell\,(2\cos\theta_1+\cos\theta_2)<-mg\ell\,(2-1)")
  note = words("energy at the start  <  energy to turn an arm over", -0.45)
  short = formula(raw"2\cos\theta_1+\cos\theta_2>1")
  edge = formula(raw"2\cos\theta_1+\cos\theta_2=1")
  note_edge = words("not enough energy to flip", -0.45)
  curve = ImplicitFunction(
    (x, y) -> island(TAU * x / FRAME_WIDTH, TAU * y / FRAME_HEIGHT);
    x_range = (-7.0, 7.0),
    y_range = (-4.0, 4.0),
  )
  set_stroke!(curve; color = WHITE, width = 5)

  wait!(scene, 5.6)
  play!(scene, animate(dim, (set_value!, 1.0)), FadeIn(energy), FadeIn(note); run_time = 0.8)
  wait!(scene, 1.2)
  play!(scene, TransformMatchingTex(energy, short; path_arc = 0.6), FadeOut(note); run_time = 1.2)
  play!(scene, TransformMatchingTex(short, edge), ShowCreation(curve), FadeIn(note_edge); run_time = 1.4)

  # ── la comprobación, leída de los péndulos ──────────────────────────────────
  counter(value) = outlined(IntegerMobject(value; size = 0.42))
  flipped = counter(0)
  label = words("flipped, of them inside the curve:", 0)
  broke = counter(0)
  row = VGroup(flipped, label, broke)
  place!() = (arrange!(row, RIGHT; buff = 0.2); move_to!(row, 1.25 * DOWN))
  function count!(m)
    set_value!(flipped, sum(over))
    set_value!(broke, sum(over .& inside))
    place!()
    nothing
  end
  count!(row)
  add_updater!(row, count!)
  play!(scene, FadeIn(row); run_time = 0.6)
  wait!(scene, 1.7)
end

if abspath(PROGRAM_FILE) == @__FILE__
  Scene(
    construct;
    output = joinpath(@__DIR__, "15_million_pendulums.mp4"),
    fps = 30,
    resolution = (1280, 720),
  )
end

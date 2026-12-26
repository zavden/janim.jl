# Demo 13 · CUATRO ESFERAS — cuatro bolas espejo que se tocan y el fractal que nadie dibuja.
#
# Tres bolas sobre un suelo azul, una cuarta baja sobre ellas y las paredes se
# encienden: roja, verde, azul y blanca detrás de la cámara. Luego la cámara
# entra ×500 por el hueco entre las bolas. Allí cada color se rompe en triángulos
# de los otros, y entre dos colores cualesquiera siempre hay un tercero: son las
# cuencas de la luz que sale de un billar de cuatro espejos (un dispersor caótico
# abierto; ver Sweet, Ott y Yorke, «Topology in chaotic scattering», Nature 399,
# 1999).
#
# No hay ninguna malla ni textura. Toda la imagen es un efecto de capa propio,
# escrito en WGSL: por cada píxel sale un rayo de la cámara, rebota de bola en
# bola (esferas exactas) hasta que escapa y toma el color de la pared a la que
# llega. La escena solo escribe en el efecto la cámara y las luces, fotograma a
# fotograma. La capa bajo el efecto es un rectángulo cualquiera: una plantilla.
#
#   julia --project=. examples/demo/13_four_baubles.jl

using Janim
import Janim: _apply_effect!

# cuatro bolas de radio 1 que se tocan, centradas en su punto medio común
const CORNERS = [[-1, -1 / √3, 0], [1, -1 / √3, 0], [0, 2 / √3, 0], [0, 0, 2 * √(2 / 3)]]
const BALLS = [c - sum(CORNERS) / 4 for c in CORNERS]

# la pared k mira al lado contrario de la bola k; la opuesta a la de arriba es el suelo
const GAPS = [-b / hypot(b...) for b in BALLS]

normalized(v) = v / hypot(v...)
cross3(a, b) = [a[2]b[3] - a[3]b[2], a[3]b[1] - a[1]b[3], a[1]b[2] - a[2]b[1]]

# la última vista: desde el lado de la pared del fondo, por un hueco, hacia un punto de él
const OUT_AXIS = GAPS[3]
const RIGHT_AXIS = [1.0, 0.0, 0.0]
const UP_AXIS = cross3(OUT_AXIS, RIGHT_AXIS) * sign(cross3(OUT_AXIS, RIGHT_AXIS)[3])
const GOAL = 0.332032 * RIGHT_AXIS + 0.309562 * UP_AXIS
const WIDE, NARROW = 1.9, 0.0038               # media anchura de la imagen, antes y después

effect_shader!(:mirror_balls, """
fn linear(c: vec3<f32>) -> vec3<f32> { return pow(c, vec3<f32>(2.2)); }

// el color que se ve por un rayo: P.w[4..7] son las bolas, P.w[8] la luz de cada pared
fn trace(origin: vec3<f32>, direction: vec3<f32>) -> vec3<f32> {
    var normals = array<vec3<f32>, 4>(
        vec3<f32>(0.8165, 0.4714, 0.3333), vec3<f32>(-0.8165, 0.4714, 0.3333),
        vec3<f32>(0.0, -0.9428, 0.3333), vec3<f32>(0.0, 0.0, -1.0));
    var colors = array<vec3<f32>, 4>(
        vec3<f32>(0.06, 0.56, 0.30), vec3<f32>(0.81, 0.11, 0.17),
        vec3<f32>(1.0, 0.95, 0.85), vec3<f32>(0.14, 0.31, 0.85));
    var o = origin; var d = direction;
    var last = -1;                        // la bola que el rayo acaba de dejar
    var kept = 1.0;                       // un espejo conserva el 96,5 % de la luz
    for (var bounce = 0; bounce < 32; bounce++) {
        var near = 1e9; var hit = -1;
        for (var i = 0; i < 4; i++) {
            if (i == last) { continue; }
            let c = o - P.w[4 + i].xyz; let b = dot(c, d);
            let e = c - b * d;            // el punto más cercano: exacto también en float32
            let q = 1.0 - dot(e, e);
            if (q <= 0.0) { continue; }
            let t = -b - sqrt(q);
            if (t > 1e-6 && t < near) { near = t; hit = i; }
        }
        if (hit < 0) {                    // escapa: ¿a qué pared llega?
            var wall = 0; var far = 1e9; var point = vec3<f32>(0.0);
            for (var k = 0; k < 4; k++) {
                let reach = select(15.0, 0.8165, k == 3);
                let q = dot(d, normals[k]);
                if (q <= 1e-7) { continue; }
                let t = (reach - dot(o, normals[k])) / q;
                if (t < far) { far = t; wall = k; point = o + t * d - reach * normals[k]; }
            }
            let r = length(point) / select(13.0, 6.0, wall == 3);
            let dark = select(vec3<f32>(0.020, 0.022, 0.027), vec3<f32>(0.007, 0.008, 0.010), wall == 3);
            return kept * mix(dark, linear(colors[wall]), P.w[8][wall]) * (0.3 + 0.7 / (1.0 + r * r));
        }
        let n = normalize(o + near * d - P.w[4 + hit].xyz);
        o = P.w[4 + hit].xyz + n;
        d = reflect(d, n);
        last = hit; kept *= 0.965;
    }
    return vec3<f32>(0.0);
}

@fragment
fn fs_mirror_balls(in: QuadOut) -> @location(0) vec4<f32> {
    let size = vec2<f32>(textureDimensions(tex_a));
    var sum = vec3<f32>(0.0);
    // 16 rayos por píxel, en una rejilla regular
    for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 4; j++) {
            let p = floor(in.position.xy) + (vec2<f32>(f32(i), f32(j)) + 0.5) / 4.0;
            let s = p / size * 2.0 - 1.0;
            let d = normalize(P.w[1].xyz + s.x * P.w[2].xyz - s.y * P.w[3].xyz);
            sum += trace(P.w[0].xyz, d);
        }
    }
    return vec4<f32>(sum / 16.0, 1.0);
}
""")

"El efecto: una cámara estenopeica, las cuatro bolas y la luz de las cuatro paredes."
mutable struct MirrorBalls
  eye::Vector{Float64}
  look::Vector{Float64}
  right::Vector{Float64}
  up::Vector{Float64}
  balls::Vector{Vector{Float64}}
  lights::Vector{Float64}
end
MirrorBalls() = MirrorBalls(zeros(3), [0, 1, 0], [1, 0, 0], [0, 0, 1], copy(BALLS), zeros(4))

function _apply_effect!(cg::Janim.GPUCompositor, rv, fx::MirrorBalls, src::Int)
  rows = [fx.eye, fx.look, fx.right, fx.up, fx.balls...]
  values = Float32[x for row in rows for x in (row..., 0)]
  append!(values, fx.lights)
  return Janim._quad!(cg, rv, :mirror_balls, Janim._scratch(cg, src); a = src,
                      params = Janim.QuadParams(w = values))
end

"0 antes de `start`, 1 después de `stop`, sin tirones en ninguno."
function ramp(t, start, stop)
  u = clamp((t - start) / (stop - start), 0.0, 1.0)
  u * u * u * (u * (6u - 15) + 10)
end

"Ojo, punto mirado y media anchura de la imagen en el segundo t."
function camera(t)
  middle = -0.25 * UP_AXIS
  # primero de frente y un poco de lado; luego la vuelta hasta el hueco
  turn = ramp(t, 0.0, 4.0)
  angle = deg2rad(-34) * (1 - turn)
  rise = deg2rad(9) * (1 - turn) + asin(OUT_AXIS[3]) * turn
  far = 8.2 - 4.2turn
  eye = far * [sin(angle) * cos(rise), -cos(angle) * cos(rise), sin(rise)]
  t < 4.0 && return eye, middle * (1 - turn), 3.6 - (3.6 - WIDE) * turn
  # después el zoom: el mismo factor cada segundo, así que la anchura es una potencia
  half = WIDE * (NARROW / WIDE)^ramp(t, 4.0, 10.8)
  target = GOAL * (1 - (half / WIDE)^1.35)
  return eye, target, half
end

function construct(scene)
  fx = MirrorBalls()
  stencil = Rectangle(width = FRAME_WIDTH, height = FRAME_HEIGHT)
  set_fill!(stencil; color = WHITE, opacity = 1.0)
  set_stroke!(stencil; width = 0)

  function pose(t)
    eye, target, half = camera(t)
    look = target - eye
    right = normalized(cross3(look, [0, 0, 1]))
    up = cross3(right, look) / hypot(look...)
    fx.eye, fx.look = eye, look
    fx.right, fx.up = right * half, up * half * 9 / 16
    fx.balls[4] = BALLS[4] + [0, 0, 3.6 * (1 - ramp(t, 0.0, 2.4))]
    fx.lights = [ramp(t, 2.6, 3.6), ramp(t, 2.3, 3.3), 0.8 + 0.15 * ramp(t, 2.2, 4.0), ramp(t, 3.0, 3.9)]
    nothing
  end

  pose(0.0)
  add_updater!(stencil, (m, dt) -> pose(scene.t))

  caption = TextMobject("four mirror balls: nobody draws this pattern"; size = 0.34, color = GREY_A)
  to_edge!(caption, DOWN; buff = 0.4)
  closing = TextMobject("between any two colors there is always a third"; size = 0.34, color = WHITE)
  move_to!(closing, get_center(caption))
  for words in (caption, closing)
    set_stroke!(words; color = BLACK, width = 7, behind = true)
  end

  use_composition!(
    scene,
    Composition(
      Layer(stencil; effects = [fx]),
      Layer(caption, closing);
      background = (0f0, 0f0, 0f0, 1f0),
    ),
  )
  remove!(scene, closing)

  play!(scene, FadeIn(caption); run_time = 1.0)
  wait!(scene, 3.0)
  play!(scene, FadeOut(caption); run_time = 1.0)
  wait!(scene, 5.6)
  play!(scene, FadeIn(closing); run_time = 0.8)
  wait!(scene, 1.1)
end

if abspath(PROGRAM_FILE) == @__FILE__
  Scene(
    construct;
    output = joinpath(@__DIR__, "13_four_baubles.mp4"),
    fps = 30,
    resolution = (1280, 720),
  )
end

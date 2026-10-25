# Example 10 · THE LORENZ ATTRACTOR — a million glowing particles.
#
# The combination only this library offers in full: a `GlowDots` cloud of
# 100³ particles whose updater MUTATES points in place (the primitive's
# idiom: `get_points(dc)` returns the live vector), on an `:add` layer
# with gentle Bloom.
#
# The measurement behind the recipe: in VOLUMETRIC clouds, per-fragment
# glow wins on cost (2.7×) and readability — local density becomes brightness.
# Bloom is an accent, not the driving effect: with a high threshold it only
# lights the attractor's core. In DENSE clouds on a curve, the reverse holds
# (alpha saturates and Bloom supplies the halo) — that is the rule taught
# by lesson c1_06/05.
#
# Color is the initial condition: each particle keeps its original z band
# forever (the 3b1b colormap). Watching the bands mix IS watching sensitivity
# to initial conditions — at ~8 s the ordered cube becomes veined marble.
#
#   julia --project=. examples/scenes/10_lorenz_glow.jl

using Janim

const Σ10, Ρ10, Β10 = 10f0, 28f0, 8f0 / 3f0
const CENTER10 = Point3f(0f0, 0f0, 25f0)
const SCALE10 = 0.125f0

function _lorenz_step!(raw::Vector{Point3f}, dt::Float32)
    @inbounds for i in eachindex(raw)
        p = raw[i]
        x, y, z = p[1], p[2], p[3]
        raw[i] = Point3f(x + dt * Σ10 * (y - x),
                         y + dt * (x * (Ρ10 - z) - y),
                         z + dt * (x * y - Β10 * z))
    end
end

function construct(scene)
    reorient!(scene.frame, -50.0, 65.0; height = 9.5)

    # 100³ seeds in a small cube near the attractor
    side = 100
    raw = Point3f[Point3f(0.4 + 1.1i / side, 0.4 + 1.1j / side, 19.6 + 1.1k / side)
                  for i in 1:side for j in 1:side for k in 1:side]

    dc = GlowDots(fill(ORIGIN, length(raw)); radius = 0.024, glow_factor = 2.0)
    set_opacity!(dc, 0.13)
    # color IS the initial condition: the original z band, forever
    # (the 3b1b colormap through the public gradient API)
    band = color_gradient(["#1C758A", "#83C167", "#FFFF00", "#FC6255"], 256)
    zs = [p[3] for p in raw]
    zlo, zhi = extrema(zs)
    set_colors!(dc, [band[1 + round(Int, 255 * (z - zlo) / (zhi - zlo))]
                     for z in zs]; opacity = 0.13)

    proyecta!(pts) = @inbounds for i in eachindex(pts)
        pts[i] = SCALE10 * (raw[i] - CENTER10)
    end
    proyecta!(get_points(dc))

    add_updater!(dc, (m, dt) -> begin
        dt <= 0 && return
        h = Float32(dt) / 4
        for _ in 1:4                       # 4 substeps: Lorenz needs a small dt
            _lorenz_step!(raw, h)
        end
        proyecta!(get_points(m))
    end)

    title = TextMobject("the Lorenz attractor — 10⁶ particles";
                         size = 0.4, color = GREY_A)
    to_corner!(title, UL; buff = 0.35)
    fix_in_frame!(title)

    use_composition!(scene, Composition(
        Layer(dc; effects = [Bloom(threshold = 0.6, sigma = 0.09)], blend = :add),
        Layer(title)))

    wait!(scene, 1.0)                      # the ordered cube, for a moment
    play!(scene, animate(scene.frame, (reorient!, 30.0, 55.0)); run_time = 11.0)
    wait!(scene, 2.0)
end

if abspath(PROGRAM_FILE) == @__FILE__
    Scene(construct; output = joinpath(@__DIR__, "output", "10_lorenz_glow.mp4"),
          fps = 30, resolution = (1280, 720))
end

# Example 03 · THE FIELD AND CHAOS — ~62 s using the entire 2D stack:
# Tsit5 streamlines, a DiffEq double pendulum in an updater with a Bloom
# trail on an :add layer, spotlight = ANIMATED MASK following the pendulum,
# per-layer background DOF, animated transition blur, morphing formulas,
# and the finale: a Fourier curve_at that follows GRADIENT DESCENT
# to a star (ForwardDiff).
#
#   julia --project=. examples/scenes/03_field_and_chaos.jl          # direct render
#   (or via render_parallel: see the final block — 4 processes)

using Janim
using OrdinaryDiffEqTsit5
using ForwardDiff

# ── physics: the double pendulum ─────────────────────────────────────────────
const G03 = 9.8
function _dp!(du, u, p, t)
    θ1, θ2, ω1, ω2 = u
    Δ = θ1 - θ2
    den = 3 - cos(2Δ)
    du[1] = ω1; du[2] = ω2
    du[3] = (-3G03 * sin(θ1) - G03 * sin(θ1 - 2θ2) - 2sin(Δ) * (ω2^2 + ω1^2 * cos(Δ))) / den
    du[4] = 2sin(Δ) * (2ω1^2 + 2G03 * cos(θ1) + ω2^2 * cos(Δ)) / den
end

# ── the target star and Fourier curve_at ──────────────────────────
const KF, SF = 12, 160
function _star()
    verts = [(r * cos(θ), r * sin(θ))
             for (r, θ) in [((i % 2 == 1 ? 2.0 : 0.85), PI / 2 + (i - 1) * TAU / 10) for i in 1:10]]
    sides = [hypot((verts[mod1(i + 1, 10)] .- verts[i])...) for i in 1:10]
    cumulative = cumsum([0.0; sides])
    obj = zeros(SF, 2)
    for (j, s) in enumerate(range(0, sum(sides); length = SF + 1)[1:SF])
        i = min(something(findlast(<=(s + 1e-12), cumulative), 1), 10)
        α = (s - cumulative[i]) / sides[i]
        obj[j, :] .= verts[i] .+ α .* (verts[mod1(i + 1, 10)] .- verts[i])
    end
    obj
end
function _fourier(params)
    M = 2KF + 1
    T = eltype(params)
    pts = Matrix{T}(undef, SF, 2)
    for (j, s) in enumerate(range(0, 1; length = SF + 1)[1:SF])
        x = zero(T); y = zero(T)
        for (i, k) in enumerate(-KF:KF)
            c, sn = cos(2π * k * s), sin(2π * k * s)
            x += params[i] * c - params[M+i] * sn
            y += params[i] * sn + params[M+i] * c
        end
        pts[j, 1] = x; pts[j, 2] = y
    end
    pts
end

function construct(scene)
    # ── the cast ───────────────────────────────────────────────────────
    background = Rectangle(width = 16.0, height = 9.0, fill_color = "#0B0E14",
                      fill_opacity = 1.0, stroke_opacity = 0, stroke_width = 0)

    # streamlines of the rotational field (Tsit5 — real circles)
    lines = VGroup()
    for r in 0.7:0.45:3.4
        prob = ODEProblem((du, u, p, t) -> (du[1] = -u[2]; du[2] = u[1]),
                          [r, 0.0], (0.0, 2π))
        sol = solve(prob, Tsit5(); reltol = 1e-8, abstol = 1e-8, saveat = 0.06)
        v = VMobject()
        set_points_as_corners!(v, [Point3f(u[1], u[2], 0) for u in sol.u])
        set_stroke!(v; color = "#58C4DD", width = 3.0, opacity = 0.95)
        add!(lines, v)
    end

    # grid revealed by the SPOTLIGHT (animated mask)
    grid = VGroup()
    for x in -7.2:0.8:7.2
        l = VMobject(); start_new_path!(l, Point3f(x, -4.2, 0)); add_line_to!(l, Point3f(x, 4.2, 0))
        set_stroke!(l; color = "#2A3B55", width = 1.6); add!(grid, l)
    end
    for y in -4.0:0.8:4.0
        l = VMobject(); start_new_path!(l, Point3f(-7.2, y, 0)); add_line_to!(l, Point3f(7.2, y, 0))
        set_stroke!(l; color = "#2A3B55", width = 1.6); add!(grid, l)
    end
    spotlight = Circle(radius = 1.35, fill_opacity = 1.0)
    move_to!(spotlight, Point3f(99, 99, 0))            # parked: the grid is hidden

    # double pendulum + trail
    pivot = Point3f(0, 1.55, 0)
    scale_factor = 1.25
    rod = VMobject(); set_stroke!(rod; color = "#C8D2DC", width = 3.5)
    bob1 = Circle(radius = 0.11, fill_opacity = 1.0)
    set_fill!(bob1; color = "#C8D2DC", opacity = 0.0); set_stroke!(bob1; opacity = 0)
    bob2 = Circle(radius = 0.13, fill_opacity = 1.0)
    set_fill!(bob2; color = "#FFD25E", opacity = 0.0); set_stroke!(bob2; opacity = 0)
    trail = VMobject(); set_stroke!(trail; color = "#58C4DD", width = 2.6, opacity = 0.85)

    integ = init(ODEProblem(_dp!, [2.1, 2.6, 0.0, 0.0], (0.0, 1e4)), Tsit5();
                 reltol = 1e-9, abstol = 1e-9)
    track = Point3f[]
    p2_ref = Ref(Point3f(99, 99, 0))
    pendulum_on = Ref(false)
    add_updater!(rod, (m, dt) -> begin
        (pendulum_on[] && dt > 0) || return
        step!(integ, dt, true)
        u = integ.u
        p1 = pivot + Point3f(scale_factor * sin(u[1]), -scale_factor * cos(u[1]), 0)
        p2 = p1 + Point3f(scale_factor * sin(u[2]), -scale_factor * cos(u[2]), 0)
        set_points_as_corners!(m, [pivot, p1, p2])
        move_to!(bob1, p1); move_to!(bob2, p2)
        p2_ref[] = p2
        push!(track, p2)
        length(track) > 260 && popfirst!(track)
        length(track) > 1 && set_points_as_corners!(trail, copy(track))
        nothing
    end)
    add_updater!(spotlight, (m, dt) -> (pendulum_on[] && move_to!(m, p2_ref[]); nothing))

    # Fourier curve_at vs ghost star
    target = _star()
    loss(p) = sum(abs2, _fourier(p) .- target) / SF
    params = zeros(2 * (2KF + 1)); params[KF+2] = 1.0
    curve_at = VMobject(); set_stroke!(curve_at; color = "#FFD25E", width = 4.0)
    ghost = VMobject()
    set_points_as_corners!(ghost, [Point3f(target[j, 1], target[j, 2], 0) for j in [1:SF; 1]])
    shift!(ghost, 0.6 * DOWN); set_stroke!(ghost; color = "#3A4558", width = 2.0, opacity = 0.0)
    gradient_on = Ref(false)
    add_updater!(curve_at, (m, dt) -> begin
        gradient_on[] || return
        for _ in 1:2
            params .-= 0.33 .* ForwardDiff.gradient(loss, params)
        end
        pts = _fourier(params)
        set_points_as_corners!(m, [Point3f(pts[j, 1], pts[j, 2] - 0.6, 0) for j in [1:SF; 1]])
        nothing
    end)

    title = Tex(raw"\frac{dx}{dt} = F(x)"; color = "#FFFFFF", size = 1.05)
    move_to!(title, 3.0 * UP)
    make_title(s, color) = (t = Tex(s; color, size = 1.05); move_to!(t, 3.0 * UP); t)

    blur_adj = Blur(0.001)

    use_composition!(scene, Composition(
        Layer(background),
        crop(grid; inside = spotlight, feather = 0.3),
        Layer(lines; effects = [Dof(get_focal_distance(scene.camera) - 1.5; aperture = 0.04)]),
        Layer(trail; blend = :add, effects = [Bloom(threshold = 0.25, intensity = 1.5, sigma = 0.16)]),
        Layer(rod, bob1, bob2),
        Layer(ghost, curve_at; blend = :add,
              effects = [Bloom(threshold = 0.3, intensity = 1.2, sigma = 0.12)]),
        Layer(; effects = [blur_adj]),
        Layer(title),
    ))

    appear(m, op) = Transform(m, (c = copy(m); set_stroke!(c; opacity = op); c))
    appear_fill(m, op) = Transform(m, (c = copy(m); set_fill!(c; opacity = op); c))

    # ── act 1 · the field (0–9 s) ────────────────────────────────────────
    play!(scene, AnimationGroup(FadeIn(title; shift = 0.3 * DOWN),
                              LaggedStart([ShowCreation(l) for l in lines.submobjects]...;
                                          lag_ratio = 0.12)); run_time = 4.0)
    wait!(scene, 2.4)

    # ── act 2 · chaos (9–36 s) ────────────────────────────────────────
    play!(scene, AnimationGroup(Transform(title, make_title(raw"E = T + V", "#C8D2DC")),
                              appear(lines, 0.16),
                              appear_fill(bob1, 1.0), appear_fill(bob2, 1.0));
          run_time = 1.4)
    pendulum_on[] = true
    wait!(scene, 9.0)
    play!(scene, Transform(title, make_title(raw"\dot\theta_1, \; \dot\theta_2", "#FFD25E"));
          run_time = 1.0)
    wait!(scene, 18.0)

    # ── dream transition: animated blur (36–41 s) ────────────────────────
    rising = Ref(true)
    blur_clock = VGroup()
    add_updater!(blur_clock, (m, dt) -> begin
        blur_adj.sigma = clamp(blur_adj.sigma + (rising[] ? 0.09 : -0.11) * dt, 0.001, 0.22)
        nothing
    end)
    add!(scene, blur_clock)
    pendulum_on[] = false                # freeze: otherwise the updater reapplies
    move_to!(spotlight, Point3f(99, 99, 0))  # the default style and the fade is invisible
    play!(scene, AnimationGroup(FadeOut(rod), FadeOut(bob1), FadeOut(bob2),
                              FadeOut(trail), appear(lines, 0.0)); run_time = 2.2)
    rising[] = false
    wait!(scene, 1.6)

    # ── act 3 · the gradient (41–58 s) ──────────────────────────────────
    play!(scene, AnimationGroup(Transform(title, make_title(raw"\theta \leftarrow \theta - \eta \nabla L", "#FFD25E")),
                              appear(ghost, 0.8)); run_time = 1.4)
    gradient_on[] = true
    wait!(scene, 14.0)
    gradient_on[] = false
    play!(scene, Transform(title, make_title(raw"L(\theta) \to 0", "#7FDD58")); run_time = 1.0)
    wait!(scene, 2.6)

    # ── coda (58–62 s) ───────────────────────────────────────────────────
    play!(scene, AnimationGroup(FadeOut(curve_at), FadeOut(ghost), FadeOut(title));
          run_time = 1.6)
    wait!(scene, 1.4)
end

if abspath(PROGRAM_FILE) == @__FILE__
    path = joinpath(@__DIR__, "output", "03_field_and_chaos.mp4")
    mkpath(dirname(path))
    # the FINAL render, split into segments across 4 processes
    render_parallel(@__FILE__, path; n = 4, frames_total = 1848, fps = 30,
                    resolution = (1280, 720))
    println("→ ", path)
end

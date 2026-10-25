# Example 09 · THE SMOOTH TRAIL — the equivalent of Manim's make_smooth().
#
# One double pendulum, with its trail drawn TWICE from the SAME samples:
# as-is on the left (polygonal, unsmoothed), with `smooth=true` on the right.
# Comparing two separate pendulums would not work: the double pendulum is
# chaotic, so two integrations would diverge on their own, making it
# impossible to distinguish the curve's benefit from chaos.
#
# Sampling is at 20 fps ON PURPOSE. With fine sampling the polyline already
# fools the eye; this shows what happens when the object moves quickly
# between frames, which is when make_smooth becomes noticeable.
#
#   julia --project=. examples/scenes/09_pendulum_trail.jl

using Janim
using OrdinaryDiffEqTsit5

const G09 = 9.8
function _dp09!(du, u, p, t)
    θ1, θ2, ω1, ω2 = u
    Δ = θ1 - θ2
    den = 3 - cos(2Δ)
    du[1] = ω1; du[2] = ω2
    du[3] = (-3G09 * sin(θ1) - G09 * sin(θ1 - 2θ2) - 2sin(Δ) * (ω2^2 + ω1^2 * cos(Δ))) / den
    du[4] = 2sin(Δ) * (2ω1^2 + 2G09 * cos(θ1) + ω2^2 * cos(Δ)) / den
end

# The trail reaches 2L from the pivot, so the two columns need at least
# 4L of separation to avoid overlapping. Measured by inspecting the render,
# the house rule for any geometric number.
const L09 = 1.15
const OFFSET = Point3f(6.0, 0, 0)
const PIVOT = Point3f(-3.0, 0.95, 0)

function construct(scene)
    title = TextMobject("The same trail, joined two ways"; size = 0.55)
    to_edge!(title, UP; buff = 0.3)
    left = TextMobject("polygonal"; size = 0.42, color = "#8894A6")
    right = TextMobject("make_smooth!"; size = 0.42, color = "#58C4DD")
    move_to!(left, Point3f(-3.0, -3.15, 0))
    move_to!(right, Point3f(3.0, -3.15, 0))
    add!(scene, title, left, right)

    integ = init(ODEProblem(_dp09!, [2.3, 2.7, 0.0, 0.0], (0.0, 1e4)), Tsit5();
                 reltol = 1e-10, abstol = 1e-10)
    state = Ref((PIVOT, PIVOT))          # (elbow, tip)

    # ONE integrator: the left rod's. Everything else reads it.
    rod = VMobject(); set_stroke!(rod; color = "#C8D2DC", width = 3.0)
    add_updater!(rod, function (m, dt)
        if dt > 0
            step!(integ, dt, true)
            θ1, θ2 = integ.u[1], integ.u[2]
            a = PIVOT + Point3f(L09 * sin(θ1), -L09 * cos(θ1), 0)
            state[] = (a, a + Point3f(L09 * sin(θ2), -L09 * cos(θ2), 0))
        end
        set_points_as_corners!(m, [PIVOT, state[][1], state[][2]])
        nothing
    end)

    "The same pendulum drawn in column `off`: rod and two bobs."
    function column(off)
        v = off == OFFSET ? VMobject() : rod
        if off == OFFSET
            set_stroke!(v; color = "#C8D2DC", width = 3.0)
            add_updater!(v, (m, dt) -> (set_points_as_corners!(m,
                [PIVOT + off, state[][1] + off, state[][2] + off]); nothing))
        end
        b1 = Circle(radius = 0.085); set_fill!(b1; color = "#C8D2DC", opacity = 1.0)
        b2 = Circle(radius = 0.105); set_fill!(b2; color = "#FFD25E", opacity = 1.0)
        set_stroke!(b1; opacity = 0); set_stroke!(b2; opacity = 0)
        add_updater!(b1, (m, dt) -> (move_to!(m, state[][1] + off); nothing))
        add_updater!(b2, (m, dt) -> (move_to!(m, state[][2] + off); nothing))
        return (v, b1, b2)
    end

    # THE COMPARISON: two trails fed by the SAME point. `time_traced` keeps
    # a rolling trail instead of a tangle: we compare how samples are joined,
    # which requires being able to see the segments.
    raw_trail = TracedPath(() -> state[][2]; stroke_color = "#8894A6",
                       stroke_width = 2.8, time_traced = 5.0)
    smooth_trail = TracedPath(() -> state[][2] + OFFSET; stroke_color = "#58C4DD",
                       stroke_width = 2.8, time_traced = 5.0, smooth = true)

    # ORDER MATTERS, and getting it wrong costs a whole frame. `add!` sets
    # both DRAW and UPDATE order, so the trail must be added AFTER what it
    # follows: placed before it, it samples the previous frame's position
    # and lags exactly one frame behind the pendulum (measured: 0.618 units,
    # exactly how far the tip travels in one frame at 20 fps). To draw it
    # UNDERNEATH, use `set_z_index!`, which changes drawing but NOT updater
    # order — `bring_to_back!` would change it and silently reintroduce the lag.
    add!(scene, column(Point3f(0, 0, 0))..., column(OFFSET)..., raw_trail, smooth_trail)
    set_z_index!(raw_trail, -1); set_z_index!(smooth_trail, -1)
    wait!(scene, 14.0)
end

if abspath(PROGRAM_FILE) == @__FILE__
    Scene(construct; output = joinpath(@__DIR__, "output", "09_pendulum_trail.mp4"),
          fps = 20, resolution = (1280, 720))
end

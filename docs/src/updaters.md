# Updaters and trackers

An updater is a function that runs once per frame, for as long as its mobject
is on stage. It is how anything behaves rather than merely being animated.

```julia
add_updater!(m, (m, dt) -> shift!(m, dt * RIGHT))     # 1 unit per second
add_updater!(label, m -> next_to!(m, dot, UP))        # a follower
add_updater!(m) do mob, dt                            # do-block, for several lines
    rotate!(mob, dt * TAU / 4)
end
```

The arity is DETECTED: a function of `(mob, dt)` gets the frame's time step, one
of `(mob)` does not. A `dt`-taking updater INTEGRATES and therefore depends on
how it got here; a position-following one is a pure function of the current
state. [`has_time_based_updaters`](@ref) is how the scene tells them apart.

## The four traps

These are not edge cases. Every one of them is something a scene hits on the
way to working.

### 1 · Registration calls the updater with `dt = 0`

`add_updater!` runs it once immediately, which is what places a follower
correctly on the frame it is created. Anything that steps an integrator must
therefore guard:

```julia
add_updater!(m, (m, dt) -> begin
    dt > 0 && step!(integrator, dt, true)
    move_to!(m, point_of(integrator))
end)
```

Pass `call = false` to skip the initial call.

### 2 · Points rebuilt from empty take the factory style

A mobject whose points are made every frame must be BORN with its final
style. How much is lost otherwise depends on how the updater writes them
(measured on the pixels in the middle of a FadeOut):

- REWRITING the points — `set_points_as_corners!`, `set_points_smoothly!`,
  even with a new count, `put_start_and_end_on!` — keeps each point's style:
  a later gradient, a `set_stroke!` and the fade all show.
- Rebuilding from EMPTY — `clear_points!` then new points,
  `set_points_by_ends!` — refills the style from the factory one, which only
  the scalar setters update: a fade is undone every frame and a gradient
  collapses to its last colour, while `set_stroke!(m; color = RED)` survives.
- [`always_redraw`](@ref) adopts the whole style of what its function
  returns, so its function builds the mobject COMPLETE.

```julia
trail = VMobject(; color = YELLOW, stroke_width = 3)   # right
add_updater!(trail, m -> set_points_smoothly!(m, history))
```

### 3 · Freeze before fading out

An updater that rebuilds or restyles its mobject while [`FadeOut`](@ref)
runs undoes the fade every frame (trap 2), and one that only moves it keeps
moving while it fades. The idiom is a flag the updater checks:

```julia
alive = Ref(true)
add_updater!(m, mob -> begin
    alive[] || return
    next_to!(mob, dot, UP)
end)
…
alive[] = false
play!(scene, FadeOut(m))
```

[`suspend_updating!`](@ref) does the same for every updater on a mobject, and
[`resume_updating!`](@ref) brings them back.

### 4 · `bring_to_back!` also moves the UPDATE order

A [`TracedPath`](@ref) sent to the back reads last frame's position and lags
exactly one frame. When a mobject's updater reads state another updater writes,
order matters — use [`set_z_index!`](@ref), which changes what draws on top
without touching who runs first.

## Trackers

A [`ValueTracker`](@ref) is a number that lives in the scene, so it can be
animated like anything else and read from anywhere.

```julia
vt = ValueTracker(0.0)
add!(scene, vt)

dot = Dot()
add_updater!(dot, m -> move_to!(m, c2p(ax, get_value(vt), f(get_value(vt)))))

play!(scene, animate(vt, (set_value!, 10.0)); run_time = 4, rate_func = linear)
```

This is the central idiom for a graph being traced, a parameter being swept, a
counter running: ONE animated number, and everything else follows it through
updaters. [`increment_value!`](@ref) adds to it.

[`DecimalNumber`](@ref) is the number as text, and it keeps its LEFT edge
where it was when the value changes (`edge_to_fix = LEFT`, ManimGL's) — so a
counter going 9.9 → 10.0, or gaining a minus sign, grows to the right
instead of pushing its digits outwards; `edge_to_fix = ORIGIN` re-centres:

```julia
counter = DecimalNumber(0.0; num_decimal_places = 1)
add_updater!(counter, m -> set_number!(m, get_value(vt)))
```

A number that only has to count once, with no tracker behind it, is an
animation: `ChangeDecimalToValue(counter, 10)`, `CountInFrom(counter, 0)` or
`ChangingDecimal(counter, α -> f(α))`. They rebuild the digits every frame
and are linear, as ManimGL's are, unless you give them a `rate_func`.
`animate(counter, (set_value!, 10.0))` is something else: it MORPHS the
glyphs of the old number into those of the new one (as ManimGL and ManimCE
do), and ends as the number 10.

Three more are built on the same idea. [`ExponentialValueTracker`](@ref)
stores the logarithm, so animating it from 1 to 1000 passes 31.6 halfway: it
moves by equal FACTORS. [`Variable`](@ref) is "label = value" with its own
tracker — animate `x.tracker` and the value follows. And
[`AnimatedBoundary`](@ref) is an outline that keeps drawing itself in cycling
colours, on an updater of its own:

```julia
x = Variable(1.0, "x")
play!(scene, animate(x.tracker, (set_value!, 10.0)); run_time = 3)
add!(scene, square, AnimatedBoundary(square; cycle_rate = 1.0))
```

## A value that passes through its keys

A camera that goes by four places, a dial that follows the words of the
narration: with one eased animation per leg it brakes at every stop. A
[`Track`](@ref) is one motion through all of them, called with the time:

```julia
eye = Track([(0, ORIGIN), (2.5, 4RIGHT), (6, 4RIGHT + 2UP), (8, 4RIGHT + 2UP)])
add_updater!(scene.frame, f -> move_to!(f, eye(scene.t)))
add!(scene, scene.frame)                  # the frame's updaters run once it is on stage
```

It never passes a key (no overshoot between two values), rests where two keys in
a row are equal, as between 6 and 8 here, and holds its ends outside them. The
values are numbers or points.

## `always_redraw`

When something is easier to REBUILD than to update, rebuild it:

```julia
vt = ValueTracker(1.0)
circle = always_redraw(() -> Circle(; radius = get_value(vt)))
```

The function builds a mobject from scratch every frame and the result is
adopted through [`become!`](@ref), so the object's IDENTITY is stable: the
scene, a group holding it and the compositor all keep pointing at the same
thing, with nothing to re-add and no dangling references.

## Physics inside an updater

Julia's differential-equation ecosystem works inside an updater with no
adapter, which is one of the things Janim can do that Manim cannot:

```julia
integrator = init(ODEProblem(pendulum!, u0, (0.0, 1e6), p), Tsit5())

add_updater!(bob, (m, dt) -> begin
    dt > 0 && step!(integrator, dt, true)
    move_to!(m, c2p(ax, integrator.u[1], integrator.u[2]))
end)
```

Keep the integrator OUTSIDE the updater — it holds the state — and guard on
`dt > 0` for the reason in trap 1. A double pendulum driven this way holds its
energy to about 3·10⁻¹⁰ over a scene.

There is no in-loop motion blur, so nothing subdivides `dt` behind an
integrator's back; [`render_frame_motion`](@ref) makes a blurred still.

## Determinism

Two renders of the same code produce the same frames, and updaters are where
that promise is easiest to break. No unseeded randomness and no wall-clock
time: seed your generator explicitly, and derive anything periodic from the
frame number or from a tracker rather than from `time()`.

[`hash01`](@ref)`(k1, k2, k3)` is randomness with no generator to seed: a number
in [0, 1) that depends on its integer arguments and on nothing else, the same
on every machine and in Janim.py.

```julia
stars = [Point3f(14 * hash01(k, 1) - 7, 8 * hash01(k, 2) - 4, 0) for k in 1:300]
```

## Reference

[`add_updater!`](@ref) · [`remove_updater!`](@ref) ·
[`clear_updaters!`](@ref) · [`suspend_updating!`](@ref) ·
[`resume_updating!`](@ref) · [`update!`](@ref) · [`Updater`](@ref) ·
[`ValueTracker`](@ref) · [`get_value`](@ref) · [`set_value!`](@ref) ·
[`always_redraw`](@ref) · [`DecimalNumber`](@ref) — in
[the mobject](api_mobjects.md) and [trackers](api_trackers.md) references.

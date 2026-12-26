# Animations

An animation is a PLAN. Building one changes nothing; [`play!`](@ref) runs it.

```julia
play!(scene, FadeIn(c; shift = 0.5 * UP); run_time = 0.8)
play!(scene, a, b, c)                       # three at once
```

## The life cycle

Every animation goes through the same three calls, and `play!` makes them:

```
begin!(a)                 snapshot the starting state, align, jump to α = 0
interpolate!(a, α) × N    once per frame
finish!(a)                land on exactly α = 1 and clean up
```

The snapshot is why ORDER matters: everything the animation reads off the
mobject is read in `begin!`, so styling it after that changes the target rather
than the starting point.

You can drive the cycle yourself when you want a frame at a particular α — that
is exactly what [`render_frame`](@ref) and the live window do.

Shared keywords, on every constructor: `run_time`, `rate_func`, `lag_ratio`,
`time_span`, `remover`. See [`Animation`](@ref).

## Transforming

```julia
Transform(m, target)                    # m becomes target; the scene keeps m
ReplacementTransform(m, target)         # …and the scene keeps TARGET
TransformFromCopy(m, target)            # m stays put, a copy flies over
FadeTransform(m, target)                # cross-fade rather than morph
Transform(m, target; path_arc = TAU/4)  # a curved trajectory
```

The difference between the first two is a classic source of confusion, and it
is about what you are left holding. After `Transform`, the scene holds `m`
wearing the target's shape. After `ReplacementTransform`, it holds `target`.
Use the second when the target is the thing you will keep manipulating.

[`Transform`](@ref) speaks only the interpolation contract, never `VMobject` —
which is why it works on a [`ValueTracker`](@ref), on a [`Surface`](@ref) and
on any type of your own that fulfils it. See [Extending the
engine](extending.md).

### `.animate`, without the proxy

Manim's `m.animate.shift(RIGHT).rotate(PI)` is a chainable proxy. Julia has no
such thing, so the same idea is spelled as a list of calls:

```julia
play!(scene, animate(m, (shift!, 2 * RIGHT), (rotate!, TAU / 4)))
play!(scene, animate(m, center!))                  # a bare function
play!(scene, animate(vt, (set_value!, 10.0)); run_time = 2)
```

Each tuple is `(function, args...)`, applied in order to a COPY, and the result
becomes the target of a `Transform`.

**Tuple arguments are positional.** Julia has no `;` inside a tuple —
`(to_edge!, RIGHT; buff = 1)` is a syntax error, not a runtime one — so
anything with a KEYWORD is written as a function of the mobject instead:

```julia
play!(scene, animate(c, m -> to_edge!(m, RIGHT; buff = 1)))
play!(scene, animate(m, m -> set_fill!(m; color = RED, opacity = 1)))
```

That form takes any signature at all, chains as many calls as you like, and
mixes freely with the tuples:

```julia
play!(scene, animate(c, (shift!, UP), m -> to_edge!(m, RIGHT; buff = 1)))

play!(scene, animate(c, m -> begin
    to_edge!(m, RIGHT; buff = 1)
    scale!(m, 1.5; about_edge = RIGHT)
end))
```

A named adapter is worth it only when the same call repeats across a scene:

```julia
paint!(m, c) = set_color!(m; color = c)
play!(scene, animate(m, (paint!, RED)))
```

## Appearing and disappearing

```julia
FadeIn(m; shift = 0.5 * UP)
FadeOut(m; shift = 0.5 * DOWN)
ShowCreation(m)            # Create(m) — the same object
Uncreate(m)
Write(m)                   # for text and formulas
Unwrite(m)
DrawBorderThenFill(m)
GrowFromCenter(m)
GrowFromPoint(m, p)
GrowFromEdge(m, LEFT)
GrowArrow(arrow)                    # scaled from its tail; a DoubleArrow, from its middle
GrowArrow(arrow; along = true)      # drawn along its own spine
SpinInFromNothing(m; angle = PI)
ShrinkToCenter(m)
```

[`ShowCreation`](@ref) draws the path as if with a pen and depends on where the
path starts. Like ManimGL's, it gives every CURVE of a path the same time, so
the pen slows down along a short curve (a rounded corner) and speeds up along a
long one; `ShowCreation(m; by_length = true)` moves it at a steady speed along
the path's arc length instead (`Uncreate` takes it too). [`Write`](@ref) is the
text version, drawing glyph by glyph.
[`Uncreate`](@ref) and [`Unwrite`](@ref) hand the mobject back INTACT rather
than leaving an empty husk, so `add!` after one of them shows something.

[`GrowArrow`](@ref) is ManimGL's: the arrow scaled up from its tail, head and
all. On a curved arrow that reads as a bent shape swelling, so `along = true`
draws it instead: the shaft is the first stretch of the finished shaft and the
head rides its end at full size. It reads the arc off the arrow's points when
the animation begins, so the arrow may have been moved, turned or scaled since
it was built. [`DrawCurvedArrow`](@ref) is the same gesture from the arguments
of an arrow that does not exist yet.

**`FadeIn` fades towards the CURRENT state.** To reveal something that is
already hidden, `Transform` it towards a copy carrying the target opacity —
otherwise you are fading towards invisible.

The removers ([`FadeOut`](@ref), [`Uncreate`](@ref), [`Unwrite`](@ref)) take
the mobject off stage when they finish; [`is_remover`](@ref) is how the scene
knows. Leaving something at opacity zero is not the same thing.

## Emphasis

```julia
Indicate(m; scale_factor = 1.2, color = YELLOW)
Flash(point_or_mobject; line_length = 0.2, num_lines = 12)
Circumscribe(m; shape = :rectangle, buff = 0.1)
FocusOn(point_or_mobject; opacity = 0.2)
Wiggle(m; scale_value = 1.1, n_wiggles = 6)
```

These end where they started, so nothing needs undoing afterwards.
[`Wiggle`](@ref) restarts every frame from the starting pose, for every member
with points (a surface or an image as well as a path), and its swell moves
points only, so no scale side effect (a [`DecimalNumber`](@ref)'s size) is
left behind. [`Rotate`](@ref) restarts the same way.

## Motion

```julia
Rotate(m, PI; axis = OUT, about_point = nothing)
Rotating(m, TAU; run_time = 4, rate_func = linear)
MoveAlongPath(m, path; run_time = 3, rate_func = linear)
```

[`Rotate`](@ref) is a fixed turn; [`Rotating`](@ref) keeps going. For
[`MoveAlongPath`](@ref) the default rate is [`smooth`](@ref), like manimlib's —
say `linear` if you want a steady pace.

## Text

```julia
Write(formula)
TransformMatchingTex(a, b; key_map = Dict("x" => "y"))
```

[`TransformMatchingTex`](@ref) pairs glyphs by KEY instead of by position.
**When it ends the scene holds the TARGET** — carry on with `b`, not with `a`.
See [Text and formulas](text.md).

## The generic escape valve

When nothing in the catalogue fits, drive the mobject from α directly:

```julia
play!(scene, UpdateFromAlphaFunc(surface, (m, α) -> begin
    set_shading!(m; reflectiveness = α)
end); run_time = 2)

play!(scene, UpdateFromFunc(label, m -> set_number!(m, get_value(vt))))
```

[`UpdateFromAlphaFunc`](@ref) takes no snapshot, which is why it can drive a
[`Surface`](@ref) and other things a morph cannot. This is almost always the
right answer before writing a new `Animation` type.

## Composing

```julia
AnimationGroup(a, b, c)                       # all at once
AnimationGroup(a, b; lag_ratio = 0.3)         # overlapping
LaggedStart(anims...; lag_ratio = 0.05)       # a cascade
Succession(a, b, c)                           # strictly one after another
```

The three are the same time algebra with different lags: `0` is simultaneous,
`1` is sequential, in between overlaps.

But [`Succession`](@ref) is NOT just `lag_ratio = 1`: it begins each animation
LAZILY, when its turn arrives. That is what makes chaining several animations
over the SAME mobject correct, because the second one snapshots what the first
one left rather than the state everything had at the start.

A mobject a later turn brings comes on stage at that turn too:
`Succession(FadeIn(a), FadeIn(b))` shows nothing of `b` until its fade
begins, and a mobject already on stage stays where it is. That is ManimCE's
order; ManimGL 1.7 adds the whole group when the play begins, so `b` sat there
at full opacity through the first turn. Every turn begins and finishes in
order, even a turn shorter than a frame, and a Succession skipped by `--from`
applies them all.

`lag_ratio` also works on the CHILDREN of a single animation, which is what
turns "draw these five things" into a ripple:

```julia
play!(scene, ShowCreation(g; lag_ratio = 0.2))
```

## Composed of animations that exist

Ten of Manim's names are a few lines over an animation above, and they are
here under the same names:

```julia
AddTextWordByWord(text, "the string it was built from")
RemoveTextLetterByLetter(text)            # last glyph first; hands it back intact
UntypeWithCursor(text, cursor)
SpiralIn(group; scale_factor = 8)         # every child flies in on a spiral
ApplyPointwiseFunctionToCenter(p -> 2p, m)
ShowPassingFlashWithThinningStrokeWidth(path; time_width = 0.1)
FlashyFadeIn(m)
ShowPassingFlashAround(m)                 # and …ThenDestructionAround, …ThenFadeAround
ClockPassesTime(clock; hours_passed = 3)
```

A [`TextMobject`](@ref) keeps its glyphs and not its string — a space draws
nothing and leaves no child — so [`AddTextWordByWord`](@ref) takes the string
beside the text. The `…Around` family places its rectangle when the animation
begins, not on every frame. Lesson
`examples/tutorial/c4_02_animation_zoo/01_composed_animations.jl` runs all ten,
and [their reference](api_composed.md) has the full signatures.

## Timing

`run_time` on the animation is its natural length; `run_time` on `play!`
overrides it for that call. `rate_func` never goes on `play!` — see [Rate
functions](rate_functions.md).

`time_span = (start, stop)` says WHEN inside the play an animation moves, in
seconds (ManimGL's keyword):

```julia
play!(scene,
    animate(ball, (shift!, 4RIGHT); run_time = 3),
    FadeIn(label; shift = UP, time_span = (1, 1.5)),
    FadeOut(arrow; time_span = (2, 3)),
)
```

It keeps still until `start`, does its whole motion by `stop` — its
`rate_func` and its `lag_ratio` inside those seconds — and holds the end. The
animation lasts `max(run_time, stop)`, so a span lengthens a shorter one and
never cuts it. On an [`AnimationGroup`](@ref), a [`LaggedStart`](@ref), a
[`LaggedStartMap`](@ref) or a [`Succession`](@ref) the span is the group's, and
each member's own counts on the member's clock. A span that is not one (the
stop before the start, a negative time) is an error where the animation is
built.

To lay animations out on a timeline without a scene, there is
[`Timeline`](@ref), which is what the precompilation workload and the tests
use.

## Reference

[The animation reference](api_animation.md) lists all of them.
Starting points: [`Animation`](@ref), [`Transform`](@ref), [`animate`](@ref),
[`FadeIn`](@ref), [`ShowCreation`](@ref), [`Write`](@ref),
[`AnimationGroup`](@ref), [`UpdateFromAlphaFunc`](@ref).

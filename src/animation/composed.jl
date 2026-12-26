# animation/composed.jl — animations composed of animations (course 4.2).
#
# Ten names Manim ships as a few lines over an animation that already exists,
# and so does Janim: every one here is built from pieces of this folder —
# `ShowIncreasingSubsets`, `UpdateFromAlphaFunc`, `Transform`,
# `ShowPassingFlash`, `FadeIn`, `Rotating`, `AnimationGroup` — and only two
# need a type of their own (`SpiralIn`, which moves every child on its own
# spiral, and the `…Around` family, which places its rectangle when it begins).
#
# Two follow their NAME instead of their source, both measured on ManimGL
# 1.7.2: its `AddTextWordByWord` gives a whole `Text` one part (the text
# appears at once; CE calls its own version broken), and its `…Around` family
# re-centres the PARTIAL path on the mobject every frame, which drags the
# flash through the middle. Here words are words, and the rectangle is placed
# when the animation begins.

# ═══════════════════════════════════════════════════════════════════════
# Text: by words, by letters backwards, with a cursor
# ═══════════════════════════════════════════════════════════════════════

"""
The words of `m`: the glyphs between the spaces of `string`, or one child
per word when there is no string.

A `TextMobject` keeps no string — a space draws nothing, so it leaves no
child, and the gap it leaves cannot be told from a wide letter pair by
geometry (measured in DejaVu Sans: the in-word gap of «!!» is 0.30 em, the
spaced gap of «K J» 0.25). So the string is asked for, and walked the way it
was laid out: a character whose key the next glyph carries is that glyph,
whitespace ends a word, and any other character (one the font lacks) left
no child.
"""
function _word_groups(m::VMobject, text_string::Union{Nothing,AbstractString})
    kids = m.submobjects
    if text_string === nothing
        tag(m) === :TextMobject && throw(ArgumentError(
            "AddTextWordByWord needs the string of a TextMobject — the glyphs " *
            "do not remember where the spaces were. Pass it: " *
            "`AddTextWordByWord(text, \"the same string\")`"))
        return Mobject[m[i:i] for i in eachindex(kids)]
    end
    words = Mobject[]
    start = 0
    index = 1
    for character in text_string
        if isspace(character)
            start > 0 && index > start && push!(words, m[start:index-1])
            start = 0
            continue
        end
        if index <= length(kids) && string(character) in get_keys(kids[index])
            start == 0 && (start = index)
            index += 1
        end
    end
    start > 0 && index > start && push!(words, m[start:index-1])
    index == length(kids) + 1 || throw(ArgumentError(
        "that string is not the text's: it accounts for $(index - 1) of its " *
        "$(length(kids)) glyphs — pass the string the TextMobject was built from"))
    return words
end

"""
    AddTextWordByWord(text, string; time_per_word = 0.2, run_time = -1, rate_func = linear)
    AddTextWordByWord(group; time_per_word = 0.2, …)

Show a text one WORD at a time — ManimGL's name and signature:

```julia
line = "one word at a time"
words = TextMobject(line; size = 0.55)
play!(scene, AddTextWordByWord(words, line))
```

A word is the glyphs between two spaces of `string`, the string the
`TextMobject` was built from: the glyphs keep no spaces (a space draws
nothing), so the text alone cannot say where its words end, and leaving the
string out on a `TextMobject` is an error that says so. On any other group
each child is a word — a `VGroup` of `TextMobject`s, one per word, needs no
string.

`run_time = -1` gives each word `time_per_word` seconds. It is
[`ShowIncreasingSubsets`](@ref) over the words, which is what GL's is; GL's
own gives a whole `Text` ONE part, so it shows everything at once (measured
on ManimGL 1.7.2), and CE's docstring calls its version broken — Janim does
what the name says.
"""
function AddTextWordByWord(m::VMobject, text_string::Union{Nothing,AbstractString} = nothing;
                           time_per_word::Real = 0.2, run_time::Real = -1.0,
                           rate_func::Function = linear, kw...)
    words = _word_groups(m, text_string)
    isempty(words) && throw(ArgumentError(
        "AddTextWordByWord needs a text with words, or a group with children"))
    rt = run_time < 0 ? Float64(time_per_word) * length(words) : Float64(run_time)
    return ShowIncreasingSubsets(AnimBase(; mobject = m, run_time = rt, rate_func, kw...),
                                 false, words, Mobject[])
end

"""
    RemoveTextLetterByLetter(text; time_per_char = 0.06, run_time = -1, …)

Erase a text one glyph at a time, the LAST glyph first — Manim CE's:

```julia
play!(scene, RemoveTextLetterByLetter(line))
```

[`AddTextLetterByLetter`](@ref) backwards, and a remover: the text leaves the
stage when it ends. It hands the text back INTACT, as [`Uncreate`](@ref)
does, so a later `add!` shows every glyph — CE leaves them all hidden.
`run_time = -1` picks the duration from the glyph count, as the typing does.
"""
mutable struct RemoveTextLetterByLetter <: Animation
    base::AnimBase
    subsets::ShowIncreasingSubsets      # shares `base`: the reveal, run backwards
end

function RemoveTextLetterByLetter(text::VMobject; run_time::Real = -1,
                                  time_per_char::Real = 0.06,
                                  rate_func::Function = linear,
                                  remover::Bool = true, kw...)
    n = length(text)
    n > 0 || throw(ArgumentError(
        "that mobject has no glyphs to remove — RemoveTextLetterByLetter wants " *
        "a TextMobject or a Tex, whose children are the glyphs"))
    rt = run_time < 0 ? max(0.5, n * Float64(time_per_char)) : Float64(run_time)
    inner = ShowIncreasingSubsets(text; run_time = rt, remover,
                                  rate_func = t -> rate_func(1 - t), kw...)
    return RemoveTextLetterByLetter(inner.base, inner)
end

begin!(r::RemoveTextLetterByLetter) = (begin!(r.subsets); r)
interpolate!(r::RemoveTextLetterByLetter, alpha::Real) = (interpolate!(r.subsets, alpha); r)

function finish!(r::RemoveTextLetterByLetter)
    finish!(r.subsets)
    # the last frame is already drawn: what leaves the stage is the whole text
    s = r.subsets
    for (i, child) in enumerate(s.children)
        _set_visible!(child, true, get(s.saved, i, nothing))
    end
    return r
end

"""
    UntypeWithCursor(text, cursor = nothing; time_per_char = 0.06, buff = 0.1, run_time = -1, …)

[`RemoveTextLetterByLetter`](@ref) with a cursor that follows the last glyph
still standing — [`TypeWithCursor`](@ref) backwards, Manim CE's:

```julia
play!(scene, TypeWithCursor(line, cursor))
play!(scene, UntypeWithCursor(line, cursor))
```

The cursor ends where the first glyph was, and stays on stage; remove it
yourself when you are done with it. Without a cursor this is plain
`RemoveTextLetterByLetter`.
"""
function UntypeWithCursor(text::VMobject, cursor::Union{Nothing,Mobject} = nothing;
                          run_time::Real = -1, time_per_char::Real = 0.06,
                          buff::Real = 0.1, time_span = nothing, kw...)
    n = length(text)
    n > 0 || throw(ArgumentError("that mobject has no glyphs to remove"))
    rt = run_time < 0 ? max(0.5, n * Float64(time_per_char)) : Float64(run_time)
    # the span is the pair's: on `erasing` alone, the cursor would run ahead
    erasing = RemoveTextLetterByLetter(text; run_time = rt, time_per_char,
                                       time_span = cursor === nothing ? time_span : nothing, kw...)
    cursor === nothing && return erasing
    # NOT a do-block: `UpdateFromAlphaFunc` takes the MOBJECT first
    chase = function (c, a)
        shown = clamp(ceil(Int, (1 - a) * n), 0, n)
        shown == 0 && return move_to!(c, text[1])
        return next_to!(c, text[shown], RIGHT; buff)
    end
    follow = UpdateFromAlphaFunc(cursor, chase; run_time = rt, rate_func = linear)
    return AnimationGroup(erasing, follow; run_time = rt, time_span)
end

# ═══════════════════════════════════════════════════════════════════════
# Shapes: a spiral, a function of the centre
# ═══════════════════════════════════════════════════════════════════════

"""
Copy points and colours back from the snapshot, every alpha scaled by
`factor` — the start of each frame of [`SpiralIn`](@ref). A member that is
not vector geometry (a surface, an image) takes its snapshot back whole and
does not fade.
"""
function _spiral_restore!(m::Mobject, start::Mobject, factor::Real = 1.0)
    f = Float32(factor)
    for (mob, src) in zip(get_family(m), get_family(start))
        if mob isa VMobject && src isa VMobject
            set_points!(mob, src.points)
            for (rows, before) in ((mob.fill_rgba, src.fill_rgba),
                                   (mob.stroke_rgba, src.stroke_rgba))
                for k in 1:min(length(rows), length(before))
                    c = before[k]
                    rows[k] = f == 1 ? c : Vec4f(c[1], c[2], c[3], c[4] * f)
                end
            end
        elseif has_points(mob) && has_points(src) && is_interpolable(mob)
            become!(mob, src)
        end
    end
    return m
end

"""
    SpiralIn(group; scale_factor = 8, fade_in_fraction = 0.3, run_time = 1, …)

Fly every child in from far out on a spiral, fading in — Manim CE's:

```julia
play!(scene, SpiralIn(shapes; scale_factor = 3))
```

Each child starts `scale_factor` times as far from the group's centre as it
ends, turns once around that centre while it keeps its own orientation, and
reaches its full opacity after `fade_in_fraction` of the animation. A
mobject without children flies in as one piece. Only vector members fade; a
surface or an image only flies.

Unlike CE nothing moves when the animation is BUILT: the start is computed
in `begin!`, so building it and then laying the group out still works, and
it ends EXACTLY on the snapshot (a whole turn would otherwise leave a float
residue behind).
"""
mutable struct SpiralIn <: Animation
    base::AnimBase
    scale_factor::Float64
    fade_in_fraction::Float64
    shape_center::Point3f
    pairs::Vector{NTuple{2,Mobject}}    # (child, its snapshot), filled in begin!
end

function SpiralIn(shapes::Mobject; scale_factor::Real = 8.0,
                  fade_in_fraction::Real = 0.3, kw...)
    fade_in_fraction >= 0 || throw(ArgumentError(
        "fade_in_fraction must be nonnegative, got $fade_in_fraction"))
    return SpiralIn(AnimBase(; mobject = shapes, kw...), Float64(scale_factor),
                    Float64(fade_in_fraction), Point3f(ORIGIN), NTuple{2,Mobject}[])
end

_spiral_children(m::Mobject) =
    hasfield(typeof(m), :submobjects) && !isempty(m.submobjects) ? m.submobjects : Mobject[m]

"""
Where a child turns back about, to keep its orientation: its
[`get_center_of_mass`](@ref), or — for a member that has none of its own (a
surface, a group holding one) — the mean of every point its family holds,
summed in 64 bits, which is what GL's generic one is.
"""
function _spiral_pivot(m::Mobject)
    applicable(get_center_of_mass, m) && return get_center_of_mass(m)
    sx = sy = sz = 0.0
    n = 0
    for mob in get_family(m)
        has_points(mob) || continue
        for p in get_points(mob)
            sx += p[1]; sy += p[2]; sz += p[3]
            n += 1
        end
    end
    n == 0 && return Point3f(ORIGIN)
    return Point3f(sx / n, sy / n, sz / n)
end

function begin!(s::SpiralIn)
    mob = s.base.mobject
    s.shape_center = get_center(mob)
    s.base.starting_mobject = copy(mob)
    s.pairs = collect(NTuple{2,Mobject}, zip(_spiral_children(mob),
                                             _spiral_children(s.base.starting_mobject)))
    interpolate!(s, 0.0)
    return s
end

function interpolate!(s::SpiralIn, alpha::Real)
    a = _sub_alpha(s.base, alpha, 1, 1)
    fade = s.fade_in_fraction == 0 ? 1.0 : min(1.0, a / s.fade_in_fraction)
    center = s.shape_center
    for (shape, start) in s.pairs
        _spiral_restore!(shape, start, fade)
        # f32 throughout, one rounding per factor: the offset is the stored
        # geometry's, scaled the way GL scales stored points
        offset = (get_center(start) - center) * Float32(s.scale_factor) * Float32(1 - a)
        shift!(shape, offset)
        rotate!(shape, TAU * a; about_point = center)
        rotate!(shape, -TAU * a; about_point = _spiral_pivot(shape))
    end
    return s
end

function finish!(s::SpiralIn)
    s.base.final_alpha == 1 || return (interpolate!(s, _closing_alpha(s.base)); s)
    for (shape, start) in s.pairs
        _spiral_restore!(shape, start)
    end
    return s
end

"""
    ApplyPointwiseFunctionToCenter(f, m; run_time = 1, …)

Move `m`, unchanged, to `f(its centre)` — ManimGL's:

```julia
play!(scene, ApplyPointwiseFunctionToCenter(p -> 1.6p + 0.4DOWN, triangle))
```

Where [`ApplyPointwiseFunction`](@ref) sends every POINT through `f` (and
deforms the shape), this sends only the centre and carries the shape along.
It is a [`Transform`](@ref) towards a moved copy, built when the animation
begins, so it composes in a [`Succession`](@ref).
"""
function ApplyPointwiseFunctionToCenter(f::Function, m::Mobject; kw...)
    make_target = function ()
        t = copy(m)
        move_to!(t, Point3f(f(get_center(m))))
        return t
    end
    return Transform(AnimBase(; mobject = m, kw...), nothing, nothing,
                     make_target, nothing, NTuple{3,Mobject}[], Bool[])
end

# ═══════════════════════════════════════════════════════════════════════
# Flashes along a path, and around a mobject
# ═══════════════════════════════════════════════════════════════════════

"NumPy's `linspace(a, b, n)` to the bit: `a + i·step`, and the last one IS `b`."
function _numpy_linspace(a::Real, b::Real, n::Int)
    n == 1 && return [Float64(a)]
    step = (Float64(b) - Float64(a)) / (n - 1)
    xs = [i * step + Float64(a) for i in 0:n-1]
    xs[end] = Float64(b)
    return xs
end

"The stroke width a mobject reports: its first row, or its factory width when it has no points."
_reported_stroke_width(m::VMobject) =
    Float64(has_points(m) ? m.stroke_width[1] : m.default_stroke_width)

"""
    ShowPassingFlashWithThinningStrokeWidth(m; n_segments = 10, time_width = 0.1, …)

Several passing flashes at once, over copies of `m` — thick and short to
thin and long — Manim CE's:

```julia
play!(scene, ShowPassingFlashWithThinningStrokeWidth(star; time_width = 0.4))
```

The copies get stroke widths from 0 up to `m`'s and time widths from
`time_width` down to 0, both CE's `linspace`. The copy whose time width is 0
draws nothing in CE and cannot be built here (a [`ShowPassingFlash`](@ref)
needs a positive window), so it is left out: `n_segments = 10` makes nine
flashes. The other keywords (`run_time`, `rate_func`…) go to every flash;
`remover` is in CE's signature only — every flash removes its own copy, and
`m` itself is never touched.
"""
function ShowPassingFlashWithThinningStrokeWidth(m::VMobject; n_segments::Integer = 10,
                                                 time_width::Real = 0.1,
                                                 remover::Bool = true, kw...)
    n_segments >= 1 || throw(ArgumentError(
        "ShowPassingFlashWithThinningStrokeWidth needs at least one segment, got $n_segments"))
    n = Int(n_segments)
    widths = _numpy_linspace(0.0, _reported_stroke_width(m), n)
    windows = _numpy_linspace(Float64(time_width), 0.0, n)
    flashes = Animation[]
    for (width, window) in zip(widths, windows)
        window > 0 || continue
        c = copy(m)
        set_stroke!(c; width)
        push!(flashes, ShowPassingFlash(c; time_width = window, kw...))
    end
    isempty(flashes) && throw(ArgumentError(
        "every segment has a time width of 0; give n_segments > 1 or a positive time_width"))
    g = AnimationGroup(flashes...)
    g.base.drawn_with = m                    # the copies are drawn in m's layer
    return g
end

"""
    FlashyFadeIn(m; stroke_width = 2, fade_lag = 0, time_width = 1, …)

Fade in while a flash runs along the outline — ManimGL's:

```julia
play!(scene, FlashyFadeIn(label; stroke_width = 1.5); run_time = 1.4)
```

A [`FadeIn`](@ref) of `m` beside a [`VShowPassingFlash`](@ref) over a copy
of its outline (no fill, `stroke_width`, fully opaque). `fade_lag` holds
the fade back for that fraction of the run, so the flash leads. The other
keywords go to the group, as in GL, and its `rate_func` shapes the fade.
"""
function FlashyFadeIn(m::VMobject; stroke_width::Real = 2.0, fade_lag::Real = 0.0,
                      time_width::Real = 1.0, kw...)
    outline = copy(m)
    set_fill!(outline; opacity = 0)
    set_stroke!(outline; width = stroke_width, opacity = 1)
    rate_func = get(kw, :rate_func, smooth)
    flash = VShowPassingFlash(outline; time_width)
    flash.base.drawn_with = m                # the flash only: m itself is the scene's
    return AnimationGroup(
        FadeIn(m; rate_func = squish_rate_func(rate_func, fade_lag, 1)),
        flash;
        kw...,
    )
end

"""
    AnimationOnSurroundingRectangle(m, animation; stroke_width = 2, stroke_color = YELLOW, buff = SMALL_BUFF, …)

Run `animation(rectangle; kw...)` on a [`SurroundingRectangle`](@ref) of
`m` — ManimGL's base of the `…Around` family:

```julia
play!(scene, AnimationOnSurroundingRectangle(answer, ShowCreationThenFadeOut))
play!(scene, ShowPassingFlashAround(answer))         # the same, named
```

`animation` is anything called as `animation(rectangle; kw...)` that returns
an animation; the other keywords go to it. The rectangle is placed on `m`
again when the animation BEGINS, so a mobject that moved between building
and playing is still surrounded. It does not follow a mobject that moves
DURING the animation: GL attaches `move_to(m)` as an updater instead, which in
ManimGL 1.7.2 re-centres the PARTIAL path on the mobject every frame
(measured) and drags the flash through the middle.
"""
mutable struct AnimationOnSurroundingRectangle <: Animation
    base::AnimBase
    animations::Vector{Animation}       # the one gesture, on the rectangle
    rectangle::VMobject
    surrounded::Mobject
end

function AnimationOnSurroundingRectangle(m::Mobject, animation; stroke_width::Real = 2.0,
                                         stroke_color = YELLOW, buff::Real = SMALL_BUFF,
                                         kw...)
    rectangle = SurroundingRectangle(m; buff, color = stroke_color, stroke_width)
    inner = animation(rectangle; kw...)
    inner isa Animation || throw(ArgumentError(
        "AnimationOnSurroundingRectangle: `animation(rectangle; kw...)` must " *
        "return an animation, and this one returned a $(typeof(inner))"))
    base = AnimBase(; mobject = rectangle, run_time = get_run_time(inner), drawn_with = m)
    return AnimationOnSurroundingRectangle(base, Animation[inner], rectangle, m)
end

function begin!(a::AnimationOnSurroundingRectangle)
    move_to!(a.rectangle, a.surrounded)
    begin!(a.animations[1])
    return a
end
interpolate!(a::AnimationOnSurroundingRectangle, alpha::Real) =
    (interpolate!(a.animations[1], alpha); a)
finish!(a::AnimationOnSurroundingRectangle) = (finish!(a.animations[1]); a)
clean_up!(a::AnimationOnSurroundingRectangle, stage) =
    (clean_up!(a.animations[1], stage); a)

"""
    ShowPassingFlashAround(m; stroke_width = 2, stroke_color = YELLOW, buff = SMALL_BUFF, …)

A [`ShowPassingFlash`](@ref) around `m`'s [`SurroundingRectangle`](@ref) —
ManimGL's. See [`AnimationOnSurroundingRectangle`](@ref) for the keywords
and for where the rectangle is placed.
"""
ShowPassingFlashAround(m::Mobject; kw...) =
    AnimationOnSurroundingRectangle(m, ShowPassingFlash; kw...)

"""
    ShowCreationThenDestructionAround(m; stroke_width = 2, stroke_color = YELLOW, buff = SMALL_BUFF, …)

A [`ShowCreationThenDestruction`](@ref) of `m`'s
[`SurroundingRectangle`](@ref) — ManimGL's. See
[`AnimationOnSurroundingRectangle`](@ref). The rectangle leaves the stage
when it is done, whole: GL's gesture is a `ShowPassingFlash`, a remover, and
a collapsed rectangle left behind would pile up one per call.
"""
ShowCreationThenDestructionAround(m::Mobject; kw...) =
    AnimationOnSurroundingRectangle(m, ShowCreationThenDestruction; remover = true, kw...)

"""
    ShowCreationThenFadeAround(m; stroke_width = 2, stroke_color = YELLOW, buff = SMALL_BUFF, …)

A [`ShowCreationThenFadeOut`](@ref) of `m`'s [`SurroundingRectangle`](@ref)
— ManimGL's. See [`AnimationOnSurroundingRectangle`](@ref).
"""
ShowCreationThenFadeAround(m::Mobject; kw...) =
    AnimationOnSurroundingRectangle(m, ShowCreationThenFadeOut; kw...)

# ═══════════════════════════════════════════════════════════════════════
# A clock that passes time
# ═══════════════════════════════════════════════════════════════════════

"""
    ClockPassesTime(clock; hours_passed = 12, run_time = 5, rate_func = linear)

Turn a [`Clock`](@ref)'s hands through `hours_passed` hours — ManimGL's:

```julia
clock = Clock(; radius = 0.8)
play!(scene, ClockPassesTime(clock; hours_passed = 3))
```

The hands are the clock's second and third children (`clock[2]` the hour
hand, `clock[3]` the minute hand), turned with [`Rotating`](@ref) about the
clock's centre at the moment the animation is built; the minute hand turns
twelve times as far. Playing it puts the whole clock on stage, as GL's
`group = clock` does.

Every part runs for the whole `run_time`, so the hands always finish their
turn, whatever it is — GL's timing (its two `Rotating`s are the longest
members of the group at any `run_time`).
"""
function ClockPassesTime(clock::Mobject; run_time::Real = 5.0, hours_passed::Real = 12.0,
                         rate_func::Function = linear, kw...)
    kids = hasfield(typeof(clock), :submobjects) ? clock.submobjects : Mobject[]
    (length(kids) >= 3 && kids[2] isa VMobject && kids[3] isa VMobject) || throw(ArgumentError(
        "ClockPassesTime needs a Clock: a group whose second and third " *
        "children are the hour and minute hands"))
    center = get_center(clock)
    hour_radians = -Float64(hours_passed) * TAU / 12
    rt = Float64(run_time)
    return AnimationGroup(
        UpdateFromFunc(clock, identity; run_time = rt),
        Rotating(kids[2], hour_radians; axis = OUT, about_point = center, run_time = rt),
        Rotating(kids[3], 12 * hour_radians; axis = OUT, about_point = center, run_time = rt);
        run_time = rt,
        rate_func,
        kw...,
    )
end

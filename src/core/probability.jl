# core/probability.jl — ManimGL's sample space: a rectangle that splits into
# probabilities (`mobject/probability.py`).
#
# A WRAPPER, like `Variable` (core/composed.jl) and the coordinate objects:
# the rectangle is the group it draws, and the divisions, braces, labels and
# title GL keeps as attributes are fields here — `space.horizontal_parts`,
# `space.title` — because a `VMobject` has nowhere to keep them. The parts of
# a division are sample spaces too, so a part divides again.

const _SAMPLE_SPACE_EPSILON = 0.0001

"""
    SampleSpace(; width = 3, height = 3, fill_color = GREY_D, fill_opacity = 1,
                stroke_width = 0.5, stroke_color = GREY_B, default_label_scale_val = 1)

A rectangle of probabilities — ManimGL's:

```julia
space = SampleSpace(; width = 2.4, height = 2.4)
divide_horizontally!(space, [0.3])                  # two parts: 0.3 and 0.7
sides = get_side_braces_and_labels(space, ["P(A)", raw"P(\\bar{A})"])
add!(scene, space, sides)
```

[`divide_horizontally!`](@ref) stacks parts whose heights are the
probabilities (the rest up to 1 is added as a last part) and
[`divide_vertically!`](@ref) does the same with widths; `space[i]` is then
the i-th part, and every part is a `SampleSpace` that divides again. Braces
and labels come from [`get_side_braces_and_labels`](@ref),
[`get_top_braces_and_labels`](@ref) and
[`get_bottom_braces_and_labels`](@ref) (a string label is a [`Tex`](@ref), on
the default route: no LaTeX), [`add_braces_and_labels!`](@ref) puts the ones
made so far inside the space, and [`add_title!`](@ref) writes a title above
it.

The parts of the last division are `space.horizontal_parts` and
`space.vertical_parts`, the title `space.title`; until there is one they are
`nothing`. A sample space lays out, moves and animates as its rectangle with
everything added to it.
"""
mutable struct SampleSpace <: Mobject
    group::VMobject                         # the rectangle; what is added goes in it
    default_label_scale_val::Float64
    horizontal_parts::Union{Nothing,VMobject}
    vertical_parts::Union{Nothing,VMobject}
    horizontal_braces_and_labels::Union{Nothing,VMobject}   # VGroup(braces, labels)
    vertical_braces_and_labels::Union{Nothing,VMobject}
    title::Union{Nothing,Mobject}
    label::Any
    parents::Vector{Mobject}                # the node contract
end

"The rectangle a `SampleSpace` draws (`_Wrapper`'s contract, core/wrappers.jl)."
_inner(s::SampleSpace) = s.group

function SampleSpace(; width::Real = 3.0, height::Real = 3.0, fill_color = GREY_D,
                     fill_opacity::Real = 1.0, stroke_width::Real = 0.5,
                     stroke_color = GREY_B, default_label_scale_val::Real = 1.0, kw...)
    g = _init_polygon!(vmob(:SampleSpace; kw...), (UR, UL, DL, DR))
    set_width!(g, width; stretch = true)
    set_height!(g, height; stretch = true)
    set_fill!(g; color = fill_color, opacity = fill_opacity)
    set_stroke!(g; color = stroke_color, width = stroke_width)
    return _link_wrapper!(SampleSpace(g, Float64(default_label_scale_val), nothing, nothing,
                                      nothing, nothing, nothing, nothing, Mobject[]))
end

"""
    space[i]

The i-th part of the last horizontal division, or of the vertical one when
there is no horizontal one — GL's `__getitem__`. Undivided, the i-th child.
"""
function Base.getindex(s::SampleSpace, i::Integer)
    s.horizontal_parts === nothing || return s.horizontal_parts[i]
    s.vertical_parts === nothing || return s.vertical_parts[i]
    return s.group.submobjects[i]
end

"""
    add_title!(space, title = "Sample space"; buff = MED_SMALL_BUFF) → space

Write `title` above the space, narrowed to its width when it is wider, and
keep it as `space.title`. A string is a [`TextMobject`](@ref) — GL's is a
`TexText`, which needs LaTeX; a mobject is used as it is.
"""
function add_title!(s::SampleSpace, title = "Sample space"; buff::Real = MED_SMALL_BUFF)
    t = title isa Mobject ? title : TextMobject(String(title))
    get_width(t) > get_width(s) && set_width!(t, get_width(s))
    next_to!(t, s, UP; buff)
    s.title = t
    add!(s.group, t)
    return s
end

"`add_label!(space, label)`: keep `label` as `space.label` (GL's; nothing is drawn)."
add_label!(s::SampleSpace, label) = (s.label = label; s)

"""
    complete_p_list(p_list) → Vector{Float64}

The probabilities with what is missing up to 1 added as one more, unless
they already sum to 1 within 1e-4 — GL's rule. A single number is a list of
one.
"""
function complete_p_list(p_list)
    ps = p_list isa Real ? [Float64(p_list)] : Float64[Float64(p) for p in p_list]
    remainder = 1.0 - sum(ps; init = 0.0)
    abs(remainder) > _SAMPLE_SPACE_EPSILON && push!(ps, remainder)
    return ps
end

"""
    get_division_along_dimension(space, p_list, dim, colors, vect) → VGroup

The parts of `space` along axis `dim` (1 = x, 2 = y), each a filled
`SampleSpace` whose size along that axis is its probability, laid end to end
from the `-vect` edge towards `vect`, coloured along the gradient `colors`.
"""
function get_division_along_dimension(s::SampleSpace, p_list, dim::Integer, colors, vect)
    ps = complete_p_list(p_list)
    palette = color_gradient(colors, length(ps))
    v = Point3f(vect)
    last_point = get_edge_center(s, -v)
    parts = VGroup()
    for (factor, color) in zip(ps, palette)
        part = SampleSpace()
        set_fill!(part; color, opacity = 1)
        replace!(part, s.group; stretch = true)
        stretch!(part, factor, Int(dim))
        move_to!(part, last_point; aligned_edge = -v)
        last_point = get_edge_center(part, v)
        add!(parts, part)
    end
    return parts
end

"The horizontal division: parts stacked by height, from the top down by default."
get_horizontal_division(s::SampleSpace, p_list; colors = (GREEN_E, BLUE_E), vect = DOWN) =
    get_division_along_dimension(s, p_list, 2, colors, vect)

"The vertical division: parts side by side by width, from the left by default."
get_vertical_division(s::SampleSpace, p_list; colors = (MAROON_B, YELLOW), vect = RIGHT) =
    get_division_along_dimension(s, p_list, 1, colors, vect)

"""
    divide_horizontally!(space, p_list; colors = (GREEN_E, BLUE_E), vect = DOWN) → space

Split `space` into parts stacked by height, one per probability (the rest up
to 1 becomes a last part), and add them inside it as `space.horizontal_parts`.
"""
function divide_horizontally!(s::SampleSpace, p_list; kw...)
    s.horizontal_parts = get_horizontal_division(s, p_list; kw...)
    add!(s.group, s.horizontal_parts)
    return s
end

"""
    divide_vertically!(space, p_list; colors = (MAROON_B, YELLOW), vect = RIGHT) → space

Split `space` into parts side by side by width, and add them inside it as
`space.vertical_parts`.
"""
function divide_vertically!(s::SampleSpace, p_list; kw...)
    s.vertical_parts = get_vertical_division(s, p_list; kw...)
    add!(s.group, s.vertical_parts)
    return s
end

"Braces beside `parts` and their labels beyond them, as VGroup(braces, labels)."
function _sample_space_braces(s::SampleSpace, parts::VMobject, labels, direction; buff::Real)
    d = Point3f(direction)
    braces = VGroup()
    label_mobs = VGroup()
    for (label, part) in zip(labels, parts)
        brace = Brace(part, d; buff)
        label_mob = label isa Mobject ? label :
                    scale!(Tex(String(label)), s.default_label_scale_val)
        next_to!(label_mob, brace, d; buff)
        add!(braces, brace)
        add!(label_mobs, label_mob)
    end
    return VGroup(braces, label_mobs)
end

"""
    get_side_braces_and_labels(space, labels; direction = LEFT, buff = SMALL_BUFF) → VGroup

Braces beside the parts of the horizontal division, one per part, and the
labels beyond them: `VGroup(braces, labels)`. A string label is a
[`Tex`](@ref) scaled by `default_label_scale_val`; a mobject is used as it
is. [`add_braces_and_labels!`](@ref) puts them inside the space.
"""
function get_side_braces_and_labels(s::SampleSpace, labels; direction = LEFT,
                                    buff::Real = SMALL_BUFF)
    s.horizontal_parts === nothing && throw(ArgumentError(
        "divide_horizontally! first: the side braces measure the horizontal parts"))
    s.horizontal_braces_and_labels =
        _sample_space_braces(s, s.horizontal_parts, labels, direction; buff)
    return s.horizontal_braces_and_labels
end

"""
    get_top_braces_and_labels(space, labels; buff = SMALL_BUFF) → VGroup

Braces above the parts of the vertical division and their labels.
"""
function get_top_braces_and_labels(s::SampleSpace, labels; buff::Real = SMALL_BUFF)
    s.vertical_parts === nothing && throw(ArgumentError(
        "divide_vertically! first: the top braces measure the vertical parts"))
    s.vertical_braces_and_labels = _sample_space_braces(s, s.vertical_parts, labels, UP; buff)
    return s.vertical_braces_and_labels
end

"""
    get_bottom_braces_and_labels(space, labels; buff = SMALL_BUFF) → VGroup

Braces below the parts of the vertical division and their labels.
"""
function get_bottom_braces_and_labels(s::SampleSpace, labels; buff::Real = SMALL_BUFF)
    s.vertical_parts === nothing && throw(ArgumentError(
        "divide_vertically! first: the bottom braces measure the vertical parts"))
    s.vertical_braces_and_labels = _sample_space_braces(s, s.vertical_parts, labels, DOWN; buff)
    return s.vertical_braces_and_labels
end

"""
    add_braces_and_labels!(space) → space

Put the braces and labels made so far for each division inside the space,
so they move with it.
"""
function add_braces_and_labels!(s::SampleSpace)
    for pair in (s.horizontal_braces_and_labels, s.vertical_braces_and_labels)
        pair === nothing && continue
        add!(s.group, pair.submobjects...)
    end
    return s
end

# ── the copy and the interpolation contract ────────────────────────────────
# The copy rebuilds the wrapper around the COPIED rectangle: every field that
# names one of its children names the copy's child at the same place; one
# that was never added is copied on its own.
function _sample_space_twin(old::VMobject, new::VMobject, x)
    x === nothing && return nothing
    i = findfirst(c -> c === x, old.submobjects)
    i === nothing || return new.submobjects[i]
    return x isa Mobject ? copy(x) : x
end

function _sample_space_twin_pair(old::VMobject, new::VMobject, pair)
    pair === nothing && return nothing
    braces, labels = pair.submobjects
    return VGroup(_sample_space_twin(old, new, braces), _sample_space_twin(old, new, labels))
end

function Base.copy(s::SampleSpace)
    g = copy(s.group)
    c = SampleSpace(g, s.default_label_scale_val,
                    _sample_space_twin(s.group, g, s.horizontal_parts),
                    _sample_space_twin(s.group, g, s.vertical_parts),
                    _sample_space_twin_pair(s.group, g, s.horizontal_braces_and_labels),
                    _sample_space_twin_pair(s.group, g, s.vertical_braces_and_labels),
                    _sample_space_twin(s.group, g, s.title), s.label, Mobject[])
    _rebind_wrapper_calls!(g, s, c)
    return _link_wrapper!(c)
end

is_interpolable(::SampleSpace) = true
interpolate!(dst::SampleSpace, a::SampleSpace, b::SampleSpace, alpha::Real) =
    (interpolate!(dst.group, a.group, b.group, alpha); dst)
become!(dst::SampleSpace, src::SampleSpace) = (become!(dst.group, src.group); dst)
align_data!(a::SampleSpace, b::SampleSpace) = (align_data!(a.group, b.group); a)
_align_pair!(a::SampleSpace, b::SampleSpace, padding::Symbol) =
    (align_data!(a.group, b.group; padding); a)

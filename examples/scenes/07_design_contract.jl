# Example 07 · DESIGN: the interpolation contract.
#
#   julia --project=. examples/scenes/07_design_contract.jl
#
# In Manim, `Transform` knows about VMobject. Animating anything else means
# either making it a VMobject or writing a new animation class.
#
# Here, `Transform` speaks only a contract of four functions. This file
# defines a type the engine has never heard of — a thermometer — IN USER
# CODE, gives it those four lines, and animates it with the ordinary
# `animate`. Not one line of `animation/` needs to know it exists.
#
# That is the whole point of the contract, and this is what it looks like from outside.

using Janim

const RESOLUTION = (1280, 720)

# ═══════════════════════════════════════════════════════════════════════
# A type the engine does not know about
# ═══════════════════════════════════════════════════════════════════════

mutable struct Thermometer <: Janim.Mobject
    group::VGroup
    tube::VMobject
    mercury::VMobject
    level::Float64          # 0..1
    column_height::Float64
end

function Thermometer(; level = 0.2, column_height = 3.0, column_width = 0.45)
    tube = Rectangle(width = column_width, height = column_height)
    set_stroke!(tube; color = GREY_A, width = 3.0)
    set_fill!(tube; opacity = 0)
    mercury_column = Rectangle(width = column_width * 0.6, height = 0.01)
    set_fill!(mercury_column; color = RED, opacity = 1.0)
    set_stroke!(mercury_column; opacity = 0)
    t = Thermometer(VGroup(), tube, mercury_column, Float64(level), Float64(column_height))
    add!(t.group, tube, mercury_column)
    _redraw!(t)
    return t
end

"Rebuild the mercury column for the current level, anchored at the bottom."
function _redraw!(t::Thermometer)
    h = max(1e-3, t.level * t.column_height)
    base = get_bounding_box_point(t.tube, DOWN)
    fresh = Rectangle(width = get_width(t.tube) * 0.6, height = h)
    set_fill!(fresh; color = RED, opacity = 1.0)
    set_stroke!(fresh; opacity = 0)
    move_to!(fresh, base + Point3f(0, h / 2, 0))
    become!(t.mercury, fresh)
    return t
end

set_level!(t::Thermometer, x::Real) = (t.level = clamp(Float64(x), 0, 1); _redraw!(t))
get_level(t::Thermometer) = t.level

# ── THE FOUR LINES OF THE CONTRACT ─────────────────────────────────────
# With these, `animate`, `Transform`, `AnimationGroup` and any rate_func
# work on this type. No engine changes are needed.

Janim.is_interpolable(::Thermometer) = true

# BEWARE — `copy` must copy ALL state, and position is state.
# A `copy` returning a new thermometer at the origin makes Transform
# interpolate toward the origin, moving the object to the screen center
# mid-animation. This is the easiest mistake to make when implementing
# the contract, and no type tells you: the render does.
function Base.copy(t::Thermometer)
    c = Thermometer(; level = t.level, column_height = t.column_height, column_width = get_width(t.tube))
    shift!(c, get_center(t.group) - get_center(c.group))
    return c
end

Janim.interpolate!(d::Thermometer, a::Thermometer, b::Thermometer, α::Real) =
    set_level!(d, a.level + α * (b.level - a.level))
Janim.become!(d::Thermometer, s::Thermometer) = set_level!(d, s.level)

# ── and the minimum to LIVE in a scene (draw, move) ──────────
# The family includes ITSELF: `Transform` pairs families, and if the
# thermometer is not in its own family, its `interpolate!` is never called —
# only its children would interpolate, like ordinary VMobjects.
Janim.get_family(t::Thermometer) =
    vcat(Janim.Mobject[t], Janim.get_family(t.group))
Janim.has_points(::Thermometer) = false      # draws through its children
Janim.get_num_points(::Thermometer) = 0
Janim.get_bounding_box(t::Thermometer) = Janim.get_bounding_box(t.group)
Janim.get_bounding_box_point(t::Thermometer, d) = Janim.get_bounding_box_point(t.group, d)
Janim.apply_points_function!(f, t::Thermometer; kw...) =
    (Janim.apply_points_function!(f, t.group; kw...); t)
Janim.shift!(t::Thermometer, d) = (shift!(t.group, d); t)

# ═══════════════════════════════════════════════════════════════════════

function construct(scene)
    title = TextMobject("The interpolation contract: 4 lines to animate";
                        size = 0.48, color = GREY_A)
    to_edge!(title, UP; buff = 0.3)

    term = Thermometer(; level = 0.15)
    shift!(term, 3.6 * LEFT + 0.3 * DOWN)

    reading = DecimalNumber(15.0; num_decimal_places = 0, size = 0.9, color = RED)
    add_updater!(reading, d -> set_number!(d, 100 * get_level(term)))
    move_to!(reading.group, Point3f(-2.2, -0.9, 0))

    # an ordinary VMobject, animated IN THE SAME AnimationGroup as the
    # thermometer: to the engine both are "something that fulfills the contract"
    ball = Circle(radius = 0.55, fill_opacity = 1.0)
    set_fill!(ball; color = BLUE)
    set_stroke!(ball; opacity = 0)
    move_to!(ball, Point3f(1.6, -0.4, 0))

    code = TextMobject("is_interpolable · copy · interpolate! · become!";
                         size = 0.34, color = GREY_B)
    move_to!(code, Point3f(0.0, -2.9, 0))
    note = TextMobject("Transform never mentions this type";
                       size = 0.3, color = GREY_C)
    next_to!(note, code, DOWN; buff = 0.25)

    add!(scene, title, term, reading, ball, code, note)
    wait!(scene, 0.4)

    play!(scene, AnimationGroup(animate(term, (set_level!, 0.85)),
                               animate(ball, (shift!, 3.0 * RIGHT), (scale!, 1.5)));
          run_time = 1.8)
    wait!(scene, 0.5)
    # the rate_func belongs to the ANIMATION, not to play! — same as in Manim
    play!(scene, animate(term, (set_level!, 0.35); rate_func = there_and_back);
          run_time = 1.2)
    wait!(scene, 0.5)
end

if abspath(PROGRAM_FILE) == @__FILE__
    path = joinpath(@__DIR__, "output", "07_design_contract.mp4")
    mkpath(dirname(path))
    Scene(construct; output = path, fps = 30, resolution = RESOLUTION)
    println("written ", path)
end

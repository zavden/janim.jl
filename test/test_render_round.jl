# The renderer and compositor round that follows Janim.py's fix-manimgl
# branch: each testset names the Janim.py commit it ports and what was wrong
# here before it. The testsets marked (GPU) render; the rest run on the CPU.

using Janim
using Test
using LinearAlgebra: norm, normalize
using StaticArrays: SVector

const _RR_OUT = Point3f(0, 0, 1)

# ── 1 · dashes and short flashes end clean (Janim.py 98b7101) ─────────────
#
# `pointwise_become_partial!` keeps the point count: with a > 0 every curve
# before the start collapses onto the start, so a dash of `DashedVMobject` and
# a `ShowPassingFlash` window begin with sides of no length. When the anchors
# enclose no area (one curve, or collinear anchors) `unit_normal_of` fell back
# on `points[2] - points[1]`, a zero vector, `normalize` made it NaN, and the
# NaN normal made every joint angle NaN: the stroke shader clamped the miter of
# both tips, blades at each end (10 of the 15 dashes of
# `DashedVMobject(Square())`, 22 of 30 of a circle's). The fallback now reads
# the first two segments that HAVE length, the pair the piece cut off by
# itself reads; fewer than two is OUT.

function _rr_partial(source, a, b)
    piece = copy(source)
    pointwise_become_partial!(piece, source, a, b)
    return piece
end

_rr_moves(v) = any(!iszero, v)

"`piece` without its collapsed curves: the piece as if it had been drawn by itself."
function _rr_cut_off(piece)
    p = piece.points
    moving = findall(i -> _rr_moves(p[i+1] - p[i]), 1:length(p)-1)
    first, last = (moving[1] - 1) ÷ 2, (moving[end] - 1) ÷ 2      # 0-based curves
    alone = copy(piece)
    set_points!(alone, p[2first+1:2last+3])
    return alone
end

function _rr_dashes()
    standing = Square()
    rotate!(standing, π / 2; axis = RIGHT)          # a square standing in the xz plane
    shapes = (Square(), Circle(), Triangle(), RoundedRectangle(), Annulus(), standing)
    return [piece for shape in shapes for piece in DashedVMobject(shape; num_dashes = 30).submobjects]
end

"The fallback as it was, for the paths it never got wrong."
function _rr_old_fallback(p)
    v1 = normalize(SVector{3,Float64}(p[2] - p[1]))
    v2 = normalize(SVector{3,Float64}(p[3] - p[2]))
    cp = SVector{3,Float64}(v1[2]v2[3] - v1[3]v2[2], v1[3]v2[1] - v1[1]v2[3], v1[1]v2[2] - v1[2]v2[1])
    norm(cp) < 1e-6 && return _RR_OUT
    return Point3f(cp / norm(cp))
end

_rr_bits(p::Point3f) = reinterpret(UInt32, collect(p))

function _rr_thick_dash(shape, index)
    piece = DashedVMobject(shape; num_dashes = 15).submobjects[index]
    set_stroke!(piece; color = WHITE, width = 40)
    set_fill!(piece; opacity = 0)
    return piece
end


# ── 2 · a group draws member by member (Janim.py 3417653) ─────────────────
#
# A run of consecutive VMobjects of one root with the same batch key drew all
# of its fills, then one instanced stroke over every member: the stroke of an
# earlier member landed on the fill of a later one (`VGroup(halo, text)` came
# out as dark text). A run now draws each member's fill, then its stroke; the
# strokes of consecutive members stay one draw, cut only where a member with a
# fill follows a member with a stroke. Every image is compared with the same
# members drawn as separate roots, the order nobody disputes.

"A run record by hand: (curves, fill, stroke) per member, one after another, at base 30."
function _rr_record(members)
    offsets, counts, n = Int[], Int[], 0
    for (curves, _, _) in members
        push!(offsets, n)
        push!(counts, 3curves)
        n += 3curves
    end
    return (base = 30, n = n, offsets = offsets, counts = counts,
            fills = [f for (_, f, _) in members], strokes = [s for (_, _, s) in members])
end

"The run's draws as (kind, first curve, curves)."
function _rr_draws(members; depth = false, behind = false)
    cmds = Janim._run_commands!(Janim.DrawCmd[], _rr_record(members), 0, depth, 6, true,
                                :stencil, :cover, Janim.WGPUBindGroup(C_NULL); behind)
    return [(c.z_pass ? Symbol(c.kind, :_z) : c.kind, c.first, c.instances) for c in cmds]
end

"What a run drew before: every fill, then one stroke over the whole run."
function _rr_old_draws(members)
    rec = _rr_record(members)
    out = Tuple{Symbol,Int,Int}[]
    for (offset, count, fill) in zip(rec.offsets, rec.counts, rec.fills)
        fill && count > 0 || continue
        f = (rec.base + offset) ÷ 3
        push!(out, (:stencil, f, count ÷ 3), (:cover, f, count ÷ 3))
    end
    any(rec.strokes) && push!(out, (:stroke, rec.base ÷ 3, rec.n ÷ 3))
    return out
end

const _RR_SIZE = (640, 360)
_rr_cam() = Camera(width = _RR_SIZE[1], height = _RR_SIZE[2])
_rr_frame(mobs...) = render_mobjects(collect(Mobject, mobs), _rr_cam())

"The pixel (RGB) at scene point (x, y) of a 640×360 frame (8 units high)."
function _rr_pixel(image, x, y)
    scale = _RR_SIZE[2] / 8
    return Tuple(image[:, floor(Int, (x + _RR_SIZE[1] / scale / 2) * scale) + 1, floor(Int, (4 - y) * scale) + 1])
end

_rr_differ(image, reference) = count(i -> any(image[:, i] .!= reference[:, i]), CartesianIndices(size(image)[2:3]))

"A: blue with a thick white stroke; B: red, no stroke, over A's right side and its stroke."
function _rr_overlapping()
    a = Square(side_length = 3)
    set_fill!(a; color = BLUE, opacity = 1)
    set_stroke!(a; color = WHITE, width = 40)
    shift!(a, LEFT)
    b = Square(side_length = 3)
    set_fill!(b; color = RED, opacity = 1)
    set_stroke!(b; width = 0)
    shift!(b, RIGHT)
    return a, b
end

function _rr_text(s; fill = WHITE)
    t = TextMobject(s; size = 1.5)
    set_fill!(t; color = fill, opacity = 1)
    set_stroke!(t; width = 0)
    return t
end

# ── 3 · set_backstroke! draws its stroke behind the fill (Janim.py 744576b) ─
#
# Janim.jl had no set_backstroke (the docstring of set_style! said so). In
# ManimGL it is set_stroke(color, width, behind=True), drawn under the
# mobject's own fill: a square's backstroke shows only its outer half, a
# label's outline sits behind every glyph. `stroke_behind` is in the batch
# key, and a behind run draws all of its strokes, then all of its fills.

"`m` with its stroke on top and no fill: the outline a backstroke draws."
function _rr_outline(m)
    o = copy(m)
    set_fill!(o; opacity = 0)
    set_stroke!(o; behind = false)
    return o
end

function _rr_unstroked(m)
    u = copy(m)
    set_stroke!(u; width = 0)
    return u
end

"A square under a hand-made linear fill gradient (an SVG <linearGradient> gives the same): a gradient run of its own."
function _rr_gradient_square()
    square = Square(side_length = 3)
    set_fill!(square; color = RED, opacity = 1)
    ramp = Float32[]
    for k in 1:Janim.RAMP_RESOLUTION
        append!(ramp, k <= Janim.RAMP_RESOLUTION ÷ 2 ? (0.9f0, 0.2f0, 0.2f0, 1f0) : (0.2f0, 0.3f0, 0.9f0, 1f0))
    end
    n = length(square.points)
    uv = [Janim.Vec2f((k - 1) / (n - 1), 0) for k in 1:n]
    square.fill_gradient = Janim.FillGradient(:linear, uv, (0f0, 0f0), Int32(0), ramp, copy(square.fill_rgba))
    return square
end

# ── 4 · a track matte is the next layer's whole picture (Janim.py 5a506cc) ─
#
# Layer(content; matte = …) consumed the next layer by drawing its raw
# content only: the matte layer's effects and mask were skipped (a blurred
# matte cut with a hard edge) and a precomp as matte threw at the first frame.
# The references are built with what already worked: a blurred matte equals a
# Mask with the same feather (both blur the cutter's coverage with the same
# pass).

const _RR_MCAM = Camera(width = 256, height = 144)

function _rr_band()
    r = Rectangle(width = 10, height = 6)
    set_fill!(r; color = "#FFD25E", opacity = 1)
    set_stroke!(r; width = 0)
    return r
end

function _rr_disc()
    c = Circle(radius = 1.5)
    set_fill!(c; color = "#FFFFFF", opacity = 1)
    set_stroke!(c; width = 0)
    return c
end

"Every layer list rendered on one compositor, as Int arrays (3×W×H, top row first)."
function _rr_compose(layer_lists...; cam = _RR_MCAM, flip_y = false)
    rv = Janim.setup_render_vm(cam.width, cam.height)
    cg = Janim.setup_compositor(cam.width, cam.height)
    try
        return [Int.(render_composition(Composition(layers...; background = (0, 0, 0, 1)), cam; rv, cg, flip_y))
                for layers in layer_lists]
    finally
        Janim.close_compositor!(cg)
        Janim.close_render_vm!(rv)
    end
end

"Pixels of the middle row, red channel, strictly between dark and bright: the soft edge."
_rr_soft(image) = count(v -> 8 < v < 247, image[1, :, size(image, 3) ÷ 2 + 1])
_rr_maxdiff(a, b) = maximum(abs.(a .- b))

# ── 5 · a gradient with direction is a true ramp (Janim.py e1bc405, aa55d0e) ─
#
# set_fill_by_gradient! gives the colours to the POINTS by their index along
# the path (GL 1.7's per-point colour, which rainbow strokes rely on): on a
# rectangle that is four corners of colour blended across the fill's
# triangles, a grey with a diagonal seam, not the luma ramp two lessons
# (c3_01/06, c3_03/05) used it as. With `direction` the colours run across the
# bounding box, mixed linearly by channel (GL master's shader, CE's sheen:
# BLACK→WHITE is 255·t), and a fill gets the per-pixel ramp of the
# FillGradient SVG gradients use.

function _rr_ramp_rect()
    r = Rectangle(width = 8, height = 4)
    set_fill_by_gradient!(r, BLACK, WHITE; direction = RIGHT)
    return r
end

_rr_red(rows) = Float64[c[1] for c in rows]
_rr_ramp_red(g) = Float64[g.ramp[4k-3] for k in 1:Janim.RAMP_RESOLUTION]

# ── 6 · an image written in place is uploaded again (Janim.py 6503c9e) ────
#
# The renderer keeps one texture per pixel array (keyed by objectid) and never
# looked at the array again: an array written in place, or handed again to
# set_pixels!, stayed at its first picture in the video (render_mobjects with
# a fresh VM hid it), until the cache flushed at 64 textures. Every lookup now
# compares a CRC-32C of the bytes with the uploaded one and writes changed
# bytes into the SAME texture, so the bind group stays valid.

function _rr_rgba(value; w = 6, h = 4)
    px = zeros(UInt8, 4, w, h)
    px[1:3, :, :] .= UInt8(value)
    px[4, :, :] .= 0xff
    return px
end

_rr_uploads() = Janim._GPU_UPLOAD_CALLS[]

@testset "Render round" begin

@testset "dash tips: a collapsed head leaves the normal finite (98b7101)" begin
    @testset "every dash has a finite normal and finite joints" begin
        pieces = _rr_dashes()
        bad = count(p -> !all(isfinite, Janim.unit_normal_of(p)), pieces)
        @test bad == 0                                  # 126 of 180 before
        @test all(p -> all(isfinite, Janim.joint_angles_of(p, Janim.unit_normal_of(p))), pieces)
    end

    @testset "a dash reads the normal of the same piece cut off" begin
        @test all(_rr_dashes()) do piece
            _rr_bits(Janim.unit_normal_of(piece)) == _rr_bits(Janim.unit_normal_of(_rr_cut_off(piece)))
        end
    end

    @testset "a short flash has a finite normal all the way" begin
        for shape in (Square(), Circle(), Line(), Triangle())
            flash = ShowPassingFlash(shape; time_width = 0.1)
            Janim.begin!(flash)
            @test all(range(0, 1; length = 23)) do alpha
                Janim.interpolate!(flash, alpha)
                all(isfinite, Janim.unit_normal_of(shape))
            end
        end
    end

    @testset "no segment with length is no plane" begin
        @test Janim.unit_normal_of(_rr_partial(Circle(), 0, 0)) == _RR_OUT
        one = VMobject()
        set_points!(one, [Point3f(0, 0, 0), Point3f(1, 0, 0), Point3f(1, 0, 0)])
        @test Janim.unit_normal_of(one) == _RR_OUT     # one segment with length: no plane
    end

    @testset "a curved dash keeps the turning side" begin
        clockwise = Circle()
        flip!(clockwise; axis = RIGHT)
        @test Janim.unit_normal_of(clockwise)[3] == -1
        @test all(p -> Janim.unit_normal_of(p)[3] == -1, DashedVMobject(clockwise; num_dashes = 30).submobjects)
    end

    @testset "paths without a zero side keep their normal bit for bit (control)" begin
        curve = VMobject()
        set_points!(curve, [Point3f(0, 0, 0), Point3f(1, 1, 0), Point3f(2, 0, 0)])
        tilted = VMobject()
        set_points!(tilted, [Point3f(0, 0, 0), Point3f(1, 0, 1), Point3f(2, 1, 0)])
        for path in (Line(), Line(Point3f(0, 0, 0), Point3f(0, 0, 2)), curve, tilted,
                     _rr_partial(Circle(), 0, 0.05))
            @test _rr_bits(Janim.unit_normal_of(path)) == _rr_bits(_rr_old_fallback(path.points))
        end
    end

    @testset "a straight and a curved dash render as the piece cut off (GPU)" begin
        cam = Camera(width = 640, height = 360)
        for dash in (_rr_thick_dash(Square(side_length = 5), 7),    # collinear anchors
                     _rr_thick_dash(Circle(radius = 2.5), 5))       # inside one curve
            reference = render_mobjects([_rr_cut_off(dash)], cam)
            @test any(!iszero, reinterpret(UInt8, reference))
            @test render_mobjects([dash], cam) == reference
        end
    end
end

@testset "draw order: a group draws member by member (3417653)" begin
    @testset "text, planes and shapes followed by lines keep their draws" begin
        glyphs = [(5, true, false), (7, true, false), (3, true, false)]
        lines = fill((1, false, true), 40)
        shapes_then_lines = [(4, true, true), (1, false, true), (1, false, true)]
        for members in (glyphs, lines, shapes_then_lines, vcat(glyphs, lines))
            @test _rr_draws(members) == _rr_old_draws(members)
        end
        @test [k for (k, _, _) in _rr_draws(lines)] == [:stroke]
    end

    @testset "a fill after a stroke cuts the stroke draw" begin
        members = [(4, true, true), (4, true, true), (2, false, true), (2, false, true), (4, true, false)]
        @test _rr_draws(members) == [
            (:stencil, 10, 4), (:cover, 10, 4), (:stroke, 10, 4),
            (:stencil, 14, 4), (:cover, 14, 4), (:stroke, 14, 8),
            (:stencil, 22, 4), (:cover, 22, 4),
        ]
        # a run that opens with a stroked member without curves (a point): no empty draw
        @test _rr_draws([(0, false, true), (4, true, false)]) == [(:stencil, 10, 4), (:cover, 10, 4)]
    end

    @testset "a depth-tested member keeps fill, prepass, stroke" begin
        @test _rr_draws([(4, true, true)]; depth = true) ==
              [(:stencil, 10, 4), (:cover, 10, 4), (:stroke_z, 10, 4), (:stroke, 10, 4)]
    end

    @testset "a later fill lies over an earlier stroke (GPU)" begin
        a, b = _rr_overlapping()
        image = _rr_frame(VGroup(a, b))
        # A's right edge runs through B: B's red lies over A's white stroke
        @test _rr_pixel(image, 0.5, 0.0) == _rr_pixel(_rr_frame(copy(b)), 0.5, 0.0)
        @test _rr_differ(image, _rr_frame(copy(a), copy(b))) == 0
    end

    @testset "a grouped halo leaves its text white (GPU)" begin
        text = _rr_text("halo")
        halo = copy(text)
        set_fill!(halo; color = BLACK, opacity = 1)
        set_stroke!(halo; color = BLACK, width = 12)
        image = _rr_frame(VGroup(halo, text))
        alone = _rr_frame(copy(text))
        inside = [all(==(0xff), alone[:, i]) for i in CartesianIndices(size(alone)[2:3])]
        @test count(inside) > 1000
        @test count(i -> inside[i] && all(==(0xff), image[:, i]), CartesianIndices(inside)) == count(inside)
        @test _rr_differ(image, _rr_frame(copy(halo), copy(text))) == 0
    end

    @testset "the old workaround draws what the plain group draws (GPU)" begin
        a, b = _rr_overlapping()
        plain = _rr_frame(VGroup(a, b))
        shaded = copy(a)
        set_shading!(shaded; reflectiveness = 0, gloss = 0, shadow = 1e-6)   # a run of its own
        @test _rr_differ(_rr_frame(VGroup(shaded, copy(b))), plain) == 0
    end

    @testset "mutations between frames on one render VM (GPU)" begin
        a, b = _rr_overlapping()
        set_stroke!(a; width = 0)
        group = VGroup(a, b)
        @test _rr_differ(_rr_frame(group), _rr_frame(copy(a), copy(b))) == 0
        set_stroke!(a; color = WHITE, width = 40)              # a stroke from 0 to 40
        reference = _rr_frame(copy(a), copy(b))
        for _ in 1:3
            @test _rr_differ(_rr_frame(group), reference) == 0
        end
        remove!(group, a, b); add!(group, b, a)                # the children swap
        @test _rr_differ(_rr_frame(group), _rr_frame(copy(b), copy(a))) == 0
        remove!(group, a, b); add!(group, a, b)
        set_fill!(b; opacity = 0)                              # the later fill fades to nothing
        @test _rr_differ(_rr_frame(group), _rr_frame(copy(a), copy(b))) == 0
        set_fill!(b; opacity = 1)
        @test _rr_differ(_rr_frame(group), _rr_frame(copy(a), copy(b))) == 0
    end
end

@testset "backstroke: the stroke behind the fill (744576b)" begin
    @testset "strokes drawn behind go before every fill of the run" begin
        @test _rr_draws([(4, true, true), (5, true, true), (2, false, true)]; behind = true) == [
            (:stroke, 10, 11),
            (:stencil, 10, 4), (:cover, 10, 4),
            (:stencil, 14, 5), (:cover, 14, 5),
        ]
    end

    @testset "behind travels with copy, restore! and match_style!" begin
        square = Square()
        @test set_backstroke!(square; color = WHITE, width = 6) === square
        @test square.stroke_behind && square.stroke_width[1] == 6
        @test copy(square).stroke_behind
        @test !Square().stroke_behind
        plain = Square()
        match_style!(plain, square)
        @test plain.stroke_behind
        other = Square()
        save_state!(other)
        set_stroke!(other; behind = true)
        restore!(other)
        @test !other.stroke_behind
        group = VGroup(Square(), Square())
        set_stroke!(group; behind = true)
        @test all(m -> m.stroke_behind, get_family(group))
        set_stroke!(group; behind = false)
        @test !any(m -> m.stroke_behind, get_family(group))
        @test Janim._batch_key(square) != Janim._batch_key(Square())
    end

    @testset "the backstroke lies under the fill (GPU)" begin
        square = Square(side_length = 3)
        set_fill!(square; color = RED, opacity = 1)
        set_backstroke!(square; color = WHITE, width = 40)
        image = _rr_frame(square)
        # 0.1 inside the edge: the fill; 0.1 outside: the stroke
        @test _rr_pixel(image, 1.4, 0.0) == _rr_pixel(_rr_frame(_rr_unstroked(square)), 0.0, 0.0)
        @test _rr_pixel(image, 1.6, 0.0) == (0xff, 0xff, 0xff)
        @test _rr_differ(image, _rr_frame(_rr_outline(square), _rr_unstroked(square))) == 0
    end

    @testset "a backstroke lies under a gradient fill (GPU)" begin
        square = _rr_gradient_square()
        set_backstroke!(square; color = WHITE, width = 40)
        @test Janim.active_fill_gradient(square) !== nothing
        @test _rr_differ(_rr_frame(square), _rr_frame(_rr_outline(square), _rr_unstroked(square))) == 0
    end

    @testset "a backstroked text keeps every glyph over every outline (GPU)" begin
        text = _rr_text("ill")
        set_backstroke!(text; color = BLUE, width = 16)
        image = _rr_frame(text)
        @test _rr_differ(image, _rr_frame(_rr_outline(text), _rr_unstroked(text))) == 0
        @test _rr_differ(image, _rr_frame(_rr_unstroked(text))) > 0      # the outline shows
    end

    @testset "two backstroked members put both outlines behind both fills (GPU)" begin
        a, b = _rr_overlapping()
        set_stroke!(b; color = WHITE, width = 40)
        group = VGroup(a, b)
        set_stroke!(group; behind = true)
        outlines = VGroup(copy(a), copy(b))
        set_fill!(outlines; opacity = 0)
        set_stroke!(outlines; behind = false)
        fills = VGroup(copy(a), copy(b))
        set_stroke!(fills; width = 0)
        @test _rr_differ(_rr_frame(group), _rr_frame(outlines, fills)) == 0
    end

    @testset "behind switched between frames on one render VM (GPU)" begin
        a, b = _rr_overlapping()
        set_stroke!(b; color = YELLOW, width = 40)              # its left edge crosses A's fill
        group = VGroup(a, b)
        set_stroke!(a; behind = true)                           # one member behind: the run splits
        @test _rr_differ(_rr_frame(group), _rr_frame(copy(a), copy(b))) == 0
        @test _rr_differ(_rr_frame(a), _rr_frame(_rr_outline(a), _rr_unstroked(a))) == 0
        set_stroke!(a; behind = false)
        @test _rr_differ(_rr_frame(group), _rr_frame(copy(a), copy(b))) == 0
        set_stroke!(group; behind = true)                       # the whole run, no array changes:
        both = _rr_frame(group)                                 # both outlines behind both fills
        @test _rr_differ(both, _rr_frame(_rr_outline(a), _rr_outline(b), _rr_unstroked(a), _rr_unstroked(b))) == 0
        @test _rr_differ(both, _rr_frame(copy(a), copy(b))) > 0  # B's outline no longer over A
        set_stroke!(group; behind = false)
        @test _rr_differ(_rr_frame(group), _rr_frame(copy(a), copy(b))) == 0
    end
end

@testset "track matte: the next layer's whole picture (5a506cc)" begin
    reference, inverted_ref = _rr_compose(
        [Layer(_rr_band(); mask = Mask(_rr_disc(); feather = 0.3))],
        [Layer(_rr_band(); mask = Mask(_rr_disc(); feather = 0.3, invert = true, luma = true))])
    @testset "a plain matte cuts with a hard edge (control)" begin
        plain, = _rr_compose([Layer(_rr_band(); matte = :alpha), Layer(_rr_disc())])
        @test plain[1, 129, 73] == 255 && plain[1, 6, 73] == 0
        @test _rr_soft(plain) <= 4
    end
    @testset "the matte layer's effects are applied" begin
        blurred, = _rr_compose([Layer(_rr_band(); matte = :alpha), Layer(_rr_disc(); effects = [Blur(0.3)])])
        @test _rr_soft(reference) > 20
        @test _rr_soft(blurred) > 20
        @test _rr_maxdiff(blurred, reference) <= 1
    end
    @testset "a precomp matte" begin
        precomp, = _rr_compose([Layer(_rr_band(); matte = :alpha),
                                Layer(Composition(Layer(_rr_disc(); effects = [Blur(0.3)])))])
        @test _rr_maxdiff(precomp, reference) <= 1
    end
    @testset "a precomp content with a precomp matte" begin
        # the content's precomp lives in the accumulators the matte's precomp uses next
        both, = _rr_compose([Layer(Composition(Layer(_rr_band())); matte = :alpha),
                             Layer(Composition(Layer(_rr_disc(); effects = [Blur(0.3)])))])
        @test _rr_maxdiff(both, reference) <= 1
    end
    @testset "an inverted luma matte with effects" begin
        inverted, = _rr_compose([Layer(_rr_band(); matte = :luma_inv), Layer(_rr_disc(); effects = [Blur(0.3)])])
        @test _rr_maxdiff(inverted, inverted_ref) <= 1
    end
    @testset "the matte layer's own mask is applied" begin
        right_half = Rectangle(width = 6, height = 6)
        set_fill!(right_half; color = "#FFFFFF", opacity = 1)
        set_stroke!(right_half; width = 0)
        move_to!(right_half, Point3f(3, 0, 0))
        image, whole = _rr_compose(
            [Layer(_rr_band(); matte = :alpha), Layer(_rr_disc(); mask = Mask(right_half))],
            [Layer(_rr_band(); mask = Mask(_rr_disc()))])
        @test whole[1, 129 - 15, 73] == 255
        @test image[1, 129 - 15, 73] == 0          # the matte's mask cut the disc's left half
        @test _rr_maxdiff(image[:, 131:end, :], whole[:, 131:end, :]) <= 1
    end
end

@testset "gradient direction: a true ramp across the box (e1bc405, aa55d0e)" begin
    @testset "the colours run across the box, linearly" begin
        ramp = _rr_ramp_rect()
        set_fill!(ramp; opacity = 1)
        g = ramp.fill_gradient
        @test g !== nothing && g.kind === :linear
        x = Float64[p[1] for p in ramp.points]
        expected = (x .- minimum(x)) ./ (maximum(x) - minimum(x))
        @test maximum(abs.([u[1] for u in g.uv] .- expected)) <= 1e-6
        @test all(u -> u[2] == 0, g.uv)
        @test maximum(abs.(_rr_red(ramp.fill_rgba) .- expected)) <= 1e-6      # 255·t, not 255·√t
        @test maximum(abs.(_rr_ramp_red(g) .- range(0, 1; length = Janim.RAMP_RESOLUTION))) <= 1e-6
        @test g.ramp[1:3] == [0, 0, 0] && g.ramp[end-3:end] == [1, 1, 1, 1]
        @test Janim.active_fill_gradient(ramp) === g
    end

    @testset "the ramp follows the opacity and yields to a colour" begin
        ramp = _rr_ramp_rect()
        @test Janim.active_fill_gradient(ramp) !== nothing      # set before the opacity, as the lessons do
        set_fill!(ramp; opacity = 0.5)
        @test Janim.active_fill_gradient(ramp) !== nothing
        set_fill!(ramp; color = RED)
        @test Janim.active_fill_gradient(ramp) === nothing      # a plain colour replaces the ramp
    end

    @testset "a group gets one gradient" begin
        left = Square(side_length = 2); move_to!(left, Point3f(-1, 0, 0))
        right = Square(side_length = 2); move_to!(right, Point3f(1, 0, 0))
        set_fill_by_gradient!(VGroup(left, right), BLUE, YELLOW; direction = RIGHT)
        lu, ru = [u[1] for u in left.fill_gradient.uv], [u[1] for u in right.fill_gradient.uv]
        @test minimum(lu) == 0 && abs(maximum(lu) - 0.5) < 1e-6
        @test abs(minimum(ru) - 0.5) < 1e-6 && maximum(ru) == 1
    end

    @testset "diagonal and reversed directions" begin
        corners(sq) = Dict((round(Int, p[1]), round(Int, p[2])) => u[1] for (p, u) in zip(sq.points, sq.fill_gradient.uv))
        square = Square(side_length = 2)
        set_fill_by_gradient!(square, BLACK, WHITE; direction = UP + RIGHT)
        c = corners(square)
        @test abs(c[(-1, -1)]) < 1e-6 && abs(c[(1, 1)] - 1) < 1e-6 && abs(c[(1, -1)] - 0.5) < 1e-6
        set_fill_by_gradient!(square, BLACK, WHITE; direction = DOWN)
        c = corners(square)
        @test abs(c[(-1, 1)]) < 1e-6 && abs(c[(1, -1)] - 1) < 1e-6
    end

    @testset "the stroke takes the colour where each point lies" begin
        square = Square(side_length = 2)
        set_color_by_gradient!(square, BLACK, WHITE; direction = RIGHT)
        x = Float64[p[1] for p in square.points]
        @test maximum(abs.(_rr_red(square.stroke_rgba) .- (x .+ 1) ./ 2)) <= 1e-6
    end

    @testset "without direction nothing changed (control)" begin
        square = Square()
        set_fill_by_gradient!(square, RED, BLUE)
        set_stroke_by_gradient!(square, RED, YELLOW, BLUE)
        @test square.fill_gradient === nothing
        n = length(square.points)
        @test [c[1:3] for c in square.fill_rgba] == [c[1:3] for c in color_gradient([RED, BLUE], n)]
        @test [c[1:3] for c in square.stroke_rgba] == [c[1:3] for c in color_gradient([RED, YELLOW, BLUE], n)]
    end

    @testset "a bad direction is refused" begin
        for direction in (ORIGIN, (1, 0), (NaN, 0, 0))
            @test_throws ArgumentError set_fill_by_gradient!(Square(), RED, BLUE; direction)
        end
    end

    @testset "the rendered ramp has no seam and is 255·t (GPU)" begin
        ramp = _rr_ramp_rect()
        set_fill!(ramp; opacity = 1)
        set_stroke!(ramp; width = 0)
        image = Int.(render_mobjects([ramp], Camera(width = 854, height = 480))[1, :, :])
        columns = 195:659                                   # 0-based; inside x 187…667, y 120…360
        inside = image[columns .+ 1, 151:330]
        spread = vec(maximum(inside; dims = 2) .- minimum(inside; dims = 2))
        @test maximum(spread) <= 1                          # every column one grey: no seam
        x = (columns .+ 0.5 .- 427) ./ (854 / (8 * 16 / 9))
        t = clamp.((x .+ 4) ./ 8, 0, 1)
        @test maximum(abs.(inside[:, 91] .- 255 .* t)) <= 2
        # ManimCE 0.22's five measured greys (Janim.py's probe)
        for (proportion, grey) in zip((0.05, 0.25, 0.5, 0.75, 0.95), (13, 64, 128, 191, 242))
            column = argmin(abs.(t .- proportion))
            @test abs(inside[column, 91] - grey) <= 2
        end
    end
end

@testset "texture cache: an image written in place is uploaded again (6503c9e)" begin
    rv = Janim.setup_render_vm(64, 36)
    try
        @testset "an unchanged array is uploaded once (control)" begin
            px = _rr_rgba(10)
            n0 = _rr_uploads()
            bg = Janim._ensure_texture!(rv, px)
            @test all(_ -> Janim._ensure_texture!(rv, px) == bg, 1:3)
            @test _rr_uploads() == n0 + 1
        end
        @testset "an in-place write goes into the same texture" begin
            px = _rr_rgba(10)
            bg = Janim._ensure_texture!(rv, px)
            texture = rv.tex_cache[objectid(px)].texture
            n0 = _rr_uploads()
            px[1:3, 3, 2] .= (200, 100, 50)
            @test Janim._ensure_texture!(rv, px) == bg          # a new bind group would retire the draws
            @test _rr_uploads() == n0 + 1                       # written again…
            @test rv.tex_cache[objectid(px)].texture == texture  # …into the same texture
            @test Janim._ensure_texture!(rv, px) == bg && _rr_uploads() == n0 + 1   # and only once
        end
        @testset "set_pixels! with the same array is uploaded" begin
            buffer = _rr_rgba(0)
            image = ImageMobject(buffer; height = 1.0)
            @test image.pixels === buffer
            Janim._ensure_texture!(rv, image.pixels)
            n0 = _rr_uploads()
            buffer[1:3, :, :] .= 90
            Janim.set_pixels!(image, buffer)
            Janim._ensure_texture!(rv, image.pixels)
            @test _rr_uploads() == n0 + 1
        end
        @testset "copies share one texture and see the write" begin
            image = ImageMobject(_rr_rgba(30); height = 1.0)
            twin = copy(image)
            bg = Janim._ensure_texture!(rv, image.pixels)
            @test Janim._ensure_texture!(rv, twin.pixels) == bg
            n0 = _rr_uploads()
            image.pixels[1:3, :, :] .= 60
            @test Janim._ensure_texture!(rv, twin.pixels) == bg && _rr_uploads() == n0 + 1
        end
        @testset "a gradient's ramp written in place is uploaded again" begin
            ramp = fill(0.5f0, 4 * Janim.RAMP_RESOLUTION)
            bg = Janim._ensure_ramp!(rv, ramp)
            n0 = _rr_uploads()
            @test Janim._ensure_ramp!(rv, ramp) == bg && _rr_uploads() == n0
            ramp[1:4] .= 1
            @test Janim._ensure_ramp!(rv, ramp) == bg && _rr_uploads() == n0 + 1
        end
        # a frame submits the queued writes before the VM releases the textures they target
        render_mobjects([ImageMobject(_rr_rgba(0); height = 1.0)], Camera(width = 64, height = 36); rv)
    finally
        Janim.close_render_vm!(rv)
    end

    @testset "frames of one render VM follow an in-place write (GPU)" begin
        cam = Camera(width = 160, height = 90)
        rv2 = Janim.setup_render_vm(cam.width, cam.height)
        try
            px = _rr_rgba(40; w = 16, h = 9)
            image = ImageMobject(px; height = 8.0)
            first = render_mobjects([image], cam; rv = rv2)
            px[1:3, :, :] .= 220                                 # written in place between frames
            second = render_mobjects([image], cam; rv = rv2)
            fresh = render_mobjects([ImageMobject(copy(px); height = 8.0)], cam; rv = rv2)
            @test second != first
            @test second == fresh
        finally
            Janim.close_render_vm!(rv2)
        end
    end
end

end # Render round

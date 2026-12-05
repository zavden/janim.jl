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

# ── 7 · effects follow the scene's axes in every route (Janim.py 1d43885) ──
#
# A Scene draws its layers with flip_y = true: every texture holds the picture
# top row first. The effects were written for the other order, the one of
# render_composition's default and read_layer_rgba, so in a Scene they were
# mirrored: RadialBlur(center_point = (3, 2)) stayed sharp at (3, -2),
# DirectionalBlur and Wave acted at -angle, the VHS head-switch band tore the
# TOP of the picture and a positive CRT roll moved it up. Each check reads
# pixels in BOTH routes (both come back top-down) at 640×360.

const _RR_W, _RR_H = 640, 360
const _RR_FW, _RR_FH = 8.0 * 16 / 9, 8.0
const _RR_PPU = _RR_W / _RR_FW
const _RR_ROUTES = (("scene", true), ("direct", false))

"A scene point → (row, column) of a top-down image, 1-based."
_rr_row_col(x, y) = (round(Int, _RR_H / 2 - y * _RR_PPU - 0.5) + 1, round(Int, _RR_W / 2 + x * _RR_PPU - 0.5) + 1)

"The grey levels (H×W, top row first) of one composition through the two routes."
function _rr_routes(layers...)
    cam = Camera(width = _RR_W, height = _RR_H)
    rv = Janim.setup_render_vm(_RR_W, _RR_H)
    cg = Janim.setup_compositor(_RR_W, _RR_H)
    try
        return Dict(name => permutedims(dropdims(sum(Float64.(render_composition(
                        Composition(layers...; background = (0, 0, 0, 1)), cam; rv, cg, flip_y)); dims = 1); dims = 1)) ./ 3
                    for (name, flip_y) in _RR_ROUTES)
    finally
        Janim.close_compositor!(cg)
        Janim.close_render_vm!(rv)
    end
end

function _rr_white(m)
    set_fill!(m; color = "#FFFFFF", opacity = 1)
    set_stroke!(m; width = 0)
    return m
end

function _rr_lattice()
    g = VGroup()
    for x in -6.5:0.5:6.5, y in -3.5:0.5:3.5
        d = _rr_white(Circle(radius = 0.05))
        move_to!(d, Point3f(x, y, 0))
        add!(g, d)
    end
    return g
end

function _rr_peak(image, x, y; r = 8)
    row, col = _rr_row_col(x, y)
    return maximum(image[row-r:row+r-1, col-r:col+r-1])
end

"The direction of the smear: the principal axis of the lit pixels, in degrees mod 180."
function _rr_principal_angle(image)
    idx = findall(>(2), image)
    w = [image[i] for i in idx]
    xs = [(i[2] - 0.5 - _RR_W / 2) / _RR_PPU for i in idx]
    ys = [(_RR_H / 2 - i[1] + 0.5) / _RR_PPU for i in idx]
    W = sum(w)
    mx, my = sum(w .* xs) / W, sum(w .* ys) / W
    cxx = sum(w .* (xs .- mx) .^ 2) / W
    cyy = sum(w .* (ys .- my) .^ 2) / W
    cxy = sum(w .* (xs .- mx) .* (ys .- my)) / W
    θ = 0.5 * atan(2cxy, cxx - cyy)           # the major axis of the 2×2 covariance
    return mod(rad2deg(θ), 180)
end

"The bar's centre at each y (a vertical bar: its x) or at each x (a horizontal bar: its y)."
function _rr_centres(image, positions; vertical)
    out = Float64[]
    for p in positions
        if vertical
            row, _ = _rr_row_col(0, p)
            hits = findall(>(128), image[row, :])
            push!(out, (sum(hits) / length(hits) - 1 + 0.5 - _RR_W / 2) / _RR_PPU)
        else
            _, col = _rr_row_col(p, 0)
            hits = findall(>(128), image[:, col])
            push!(out, (_RR_H / 2 - (sum(hits) / length(hits) - 1) - 0.5) / _RR_PPU)
        end
    end
    return out
end

"A custom effect that keeps the UPPER half of the picture, written with the upright uv."
struct _RRUpperHalf end
Janim._apply_effect!(cg::Janim.GPUCompositor, rv::Janim.GPURenderVM, ::_RRUpperHalf, src::Int) =
    Janim._quad!(cg, rv, :test_upper_half, Janim._scratch(cg, src); a = src)

# ── 8 · VHS's intensity scales its chroma bleed too (Janim.py 5af66bb, 1c5ddf9) ─
#
# The shader multiplied the jitter, the tear and the noise by `intensity` but
# not the colour smear: at intensity 0.01 the smear was already at full
# strength. Now it is multiplied too, and the default chroma_bleed is 0.30 so
# that a default VHS() (intensity 0.5) smears 0.15 as it always did.

"Colour bars, a translucent disc and text: alpha above 1 at fill edges, partial coverage, colour."
function _rr_dials_content()
    bars = VGroup()
    for (k, c) in enumerate(("#FF3D8B", "#FFD25E", "#39D0FF", "#7FDD58", "#FFFFFF", "#8A5CF6", "#F0A045", "#222222"))
        r = Rectangle(width = 0.9, height = 5.0)
        set_fill!(r; color = c, opacity = 1)
        set_stroke!(r; width = 0)
        move_to!(r, Point3f(-4.5 + 0.9 * (k - 1), 0, 0))
        add!(bars, r)
    end
    disc = Circle(radius = 1.4)
    set_fill!(disc; color = "#58C4DD", opacity = 0.6)
    set_stroke!(disc; color = "#FFFFFF", width = 4)
    move_to!(disc, Point3f(3.2, 0.5, 0))
    label = TextMobject("identity"; size = 0.6)
    move_to!(label, Point3f(3.2, -2.5, 0))
    return Mobject[bars, disc, label]
end

"Top-down RGB (Int) of the content with `effects` in a Scene's route, and the quad passes the effects cost."
function _rr_frame_and_passes(effects; w = 640, h = 360)
    cam = Camera(width = w, height = h)
    rv = Janim.setup_render_vm(w, h)
    cg = Janim.setup_compositor(w, h)
    try
        comp = Composition(Layer(_rr_dials_content()...); background = (0.02, 0.03, 0.05, 1))
        render_composition(comp, cam; rv, cg, flip_y = true)
        q0 = Janim._GPU_QUADS[]
        render_composition(comp, cam; rv, cg, flip_y = true)
        plain = Janim._GPU_QUADS[] - q0
        comp = Composition(Layer(_rr_dials_content()...; effects = collect(Any, effects));
                           background = (0.02, 0.03, 0.05, 1))
        q0 = Janim._GPU_QUADS[]
        pixels = Int.(render_composition(comp, cam; rv, cg, flip_y = true))
        return pixels, Janim._GPU_QUADS[] - q0 - plain
    finally
        Janim.close_compositor!(cg)
        Janim.close_render_vm!(rv)
    end
end

_rr_vhs(intensity, chroma) = VHS(; intensity, chroma_bleed = chroma, jitter = 0.0, noise = 0.0, head_switch = 0.0)

# ── 9 · a Gaussian is the same σ in scene units at every size (Janim.py 265a4b0) ─
#
# The blur pass carries 64 weights: radius 63, so ceil(3σ) ≤ 63 means σ ≤ 21
# px, and a wider σ was cut there with a warning: `Blur(0.3)` is 18 px at 854
# wide (whole) and 54 px at 2560 (cut), so the blur's reach in scene units
# SHRANK as the resolution grew. A wider σ is now a tent of 2s − 1 px and the
# Gaussian sampled every s px. The edge profile is compared with Φ(x/σ): the
# kernel's own 3σ truncation costs ≤ 0.32 of a level and the alpha readback
# rounds to ½, hence 1.5 levels.

using Test: collect_test_logs

const _RR_SIZES = ((854, 480), (1280, 720), (1920, 1080), (2560, 1440))
const _RR_TRUNCATED = String[]       # every gaussian-kernel-radius-limit warning raised while rendering

"erf by its Taylor series (|x| ≤ 3) or the continued fraction of erfc beyond: 1e-12 here."
function _rr_erf(x::Float64)
    ax = abs(x)
    if ax <= 3
        term, total, k = ax, ax, 0
        while abs(term) > 1e-17 * abs(total)
            k += 1
            term *= -ax * ax / k
            total += term / (2k + 1)
        end
        return sign(x) * 2 / sqrt(π) * total
    end
    f = 0.0                                          # erfc(x) = e^{-x²}/√π · 1/(x + 1/2/(x + 1/(x + …)))
    for k in 60:-1:1
        f = (k / 2) / (ax + f)
    end
    return sign(x) * (1 - exp(-ax * ax) / sqrt(π) / (ax + f))
end
_rr_phi(x, σ) = 0.5 * (1 + _rr_erf(x / (σ * sqrt(2))))

"One channel (alpha by default) of read_layer_rgba for each layer (W×H, the bottom row first), as Float64."
function _rr_layer_channel(width, height, layers; channel = 4)
    cam = Camera(width = width, height = height)
    rv = Janim.setup_render_vm(width, height)
    cg = Janim.setup_compositor(width, height)
    try
        images = Matrix{Float64}[]
        logs, _ = collect_test_logs() do
            for layer in layers
                push!(images, Float64.(Janim.read_layer_rgba(cg, rv, nothing, layer; cam)[channel, :, :]))
            end
        end
        append!(_RR_TRUNCATED, [string(l.message) for l in logs if occursin("radius-limit", string(l.message))])
        return images
    finally
        Janim.close_compositor!(cg)
        Janim.close_render_vm!(rv)
    end
end

function _rr_no_truncation()
    found = copy(_RR_TRUNCATED)
    empty!(_RR_TRUNCATED)
    return isempty(found)
end

"max |profile − 255·Φ(x/σ)| over ±3σ, in 8-bit levels."
function _rr_edge_error(profile, coordinates, σ)
    near = findall(c -> abs(c) <= 3σ, coordinates)
    return maximum(abs(profile[i] - 255 * _rr_phi(coordinates[i], σ)) for i in near)
end

"A half plane past x = 0 and one past y = 0, blurred, against Φ at every size: (width, error x, error y)."
function _rr_check_edges(effect_for, σ)
    errors = Tuple{Int,Float64,Float64}[]
    for (width, height) in _RR_SIZES
        ppu = width / _RR_FW
        right = _rr_white(Rectangle(width = _RR_FW, height = _RR_FH + 2))
        move_to!(right, Point3f(_RR_FW / 2, 0, 0))
        top = _rr_white(Rectangle(width = _RR_FW + 2, height = _RR_FH))
        move_to!(top, Point3f(0, _RR_FH / 2, 0))
        across, up = _rr_layer_channel(width, height, [Layer(right; effects = [effect_for(0)]),
                                                       Layer(top; effects = [effect_for(1)])])
        xs = ((0:width-1) .+ 0.5 .- width / 2) ./ ppu
        ys = ((0:height-1) .+ 0.5 .- height / 2) .* _RR_FH ./ height    # the bottom row first
        push!(errors, (width, _rr_edge_error(across[:, height ÷ 2 + 1], xs, σ),
                       _rr_edge_error(up[width ÷ 3 + 1, :], ys, σ)))
    end
    return errors
end

"`profile` (sampled at `xs`) linearly interpolated at `at`."
function _rr_interp(at, xs, profile)
    return [begin
                k = clamp(searchsortedlast(xs, a), 1, length(xs) - 1)
                t = (a - xs[k]) / (xs[k+1] - xs[k])
                (1 - t) * profile[k] + t * profile[k+1]
            end for a in at]
end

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

@testset "effect orientation: the scene's axes in every route (1d43885)" begin
    @testset "RadialBlur is sharp at its centre point" begin
        for (name, image) in _rr_routes(Layer(_rr_lattice(); effects = [RadialBlur(0.5; center_point = (3.0, 2.0))]))
            @test _rr_peak(image, 3, 2) >= 250          # the dot at the centre stays whole
            @test _rr_peak(image, 3, -2) <= 200         # its mirror image is smeared
        end
    end

    @testset "RadialBlur's centre in a Scene's render_frame" begin
        image = render_frame(0.0; resolution = (_RR_W, _RR_H)) do scene
            use_composition!(scene, Composition(
                Layer(_rr_lattice(); effects = [RadialBlur(0.5; center_point = (3.0, 2.0))]);
                background = (0, 0, 0, 1)))
            wait!(scene, 0.1)
        end
        grey = permutedims(dropdims(sum(Float64.(image); dims = 1); dims = 1)) ./ 3
        @test _rr_peak(grey, 3, 2) >= 250 && _rr_peak(grey, 3, -2) <= 200
    end

    @testset "DirectionalBlur smears along its angle" begin
        for degrees in (30.0, 45.0, 120.0)
            for (name, image) in _rr_routes(Layer(_rr_white(Circle(radius = 0.05));
                                                  effects = [DirectionalBlur(0.3, deg2rad(degrees))]))
                @test abs(_rr_principal_angle(image) - degrees) < 2.0
            end
        end
    end

    @testset "Wave is the same picture in both routes" begin
        for (angle, phase) in ((π / 2, 0.0), (π / 3, 1.0), (0.0, 0.5))
            vertical = angle != 0.0
            bar = _rr_white(vertical ? Rectangle(width = 0.2, height = 7.0) : Rectangle(width = 13.0, height = 0.2))
            r = _rr_routes(Layer(bar; effects = [Wave(; amplitude = 0.4, wavelength = 4.0, angle, phase)]))
            positions = vertical ? range(-3.0, 3.0; length = 13) : range(-6.0, 6.0; length = 25)
            scene = _rr_centres(r["scene"], positions; vertical)
            direct = _rr_centres(r["direct"], positions; vertical)
            @test maximum(abs.(scene .- direct)) <= 1.5 / _RR_PPU
        end
    end

    @testset "Wave travels along its angle" begin
        # angle π/2 travels UP from the picture's bottom edge: at y = −3 (a quarter
        # wavelength above it) the phase is π/2, the bar displaced by the full amplitude
        bar = _rr_white(Rectangle(width = 0.2, height = 7.0))
        for (name, image) in _rr_routes(Layer(bar; effects = [Wave(; amplitude = 0.4, wavelength = 4.0, angle = π / 2)]))
            @test maximum(abs.(_rr_centres(image, [-3.0, -1.0]; vertical = true) .- [0.4, -0.4])) < 0.05
        end
    end

    @testset "the VHS head switch tears the bottom of the picture" begin
        stripes = VGroup([begin
                              r = _rr_white(Rectangle(width = 0.25, height = _RR_FH))
                              move_to!(r, Point3f(x, 0, 0))
                          end for x in -6.75:0.5:6.75]...)
        clean = _rr_routes(Layer(stripes))
        vhs = VHS(; intensity = 1.0, seed = 1, rate = 1, chroma_bleed = 0.0, jitter = 0.0, noise = 0.0,
                  head_switch = 0.2)
        torn = _rr_routes(Layer(stripes; effects = [vhs]))
        for (name, _) in _RR_ROUTES
            rows = findall(vec(maximum(abs.(torn[name] .- clean[name]); dims = 2)) .> 8)
            @test length(rows) > 0.1 * _RR_H
            @test minimum(rows) - 1 >= 0.8 * _RR_H - 1        # top-down: the bottom fifth
        end
    end

    @testset "a positive CRT roll moves the picture down" begin
        roll = CRT(; intensity = 1.0, scanlines = 0.0, scan_depth = 0.0, mask = 0.0, curvature = 0.0,
                   vignette = 0.0, roll = 0.1)
        bar = _rr_white(Rectangle(width = _RR_FW, height = 0.5))
        move_to!(bar, Point3f(0, 1.0, 0))
        for (name, image) in _rr_routes(Layer(bar; effects = [roll]))
            rows = findall(>(128), image[:, _RR_W ÷ 2 + 1]) .- 1
            middle = (_RR_H / 2 - (minimum(rows) + maximum(rows) + 1) / 2) / _RR_PPU
            @test abs(middle - (1.0 - 0.1 * _RR_FH)) < 0.05      # a tenth of the frame down
        end
        # the dark sync bar: the picture's bottom rows, drawn just above the seam at y = 4 − 0.8
        full = _rr_white(Rectangle(width = _RR_FW + 1, height = _RR_FH + 1))
        for (name, image) in _rr_routes(Layer(full; effects = [roll]))
            rows = findall(<(200), image[:, _RR_W ÷ 2 + 1]) .- 1
            ys = (_RR_H / 2 .- rows .- 0.5) ./ _RR_PPU
            @test !isempty(rows) && minimum(ys) > 3.2 - 0.05 && maximum(ys) < 3.2 + 0.02 * _RR_FH + 0.05
        end
    end

    @testset "an effect of one's own written with the upright uv" begin
        effect_shader!(:test_upper_half, """
            @fragment
            fn fs_test_upper_half(in: QuadOut) -> @location(0) vec4<f32> {
                let up = janim_upright_uv(in.uv);
                let c = sample_a(janim_texture_uv(up));      // the round trip lands on the same texel
                return select(vec4<f32>(0.0), c, up.y > 0.5);
            }
            """)
        full = _rr_white(Rectangle(width = _RR_FW + 1, height = _RR_FH + 1))
        for (name, image) in _rr_routes(Layer(full; effects = [_RRUpperHalf()]))
            @test minimum(image[1:_RR_H÷2-1, :]) == 255 && maximum(image[_RR_H÷2+2:end, :]) == 0
        end
    end
end

@testset "VHS: the master dial scales the smear (5af66bb, 1c5ddf9)" begin
    plain, _ = _rr_frame_and_passes([])
    @testset "chroma_bleed follows intensity" begin
        # only the smear acting: VHS(intensity = k, chroma_bleed = c) is VHS(intensity = 1, chroma_bleed = k·c)
        half, _ = _rr_frame_and_passes([_rr_vhs(0.5, 0.3)])
        full, _ = _rr_frame_and_passes([_rr_vhs(1.0, 0.15)])
        @test half == full
        faint, _ = _rr_frame_and_passes([_rr_vhs(0.001, 0.3)])
        strong, _ = _rr_frame_and_passes([_rr_vhs(1.0, 0.3)])
        @test maximum(abs.(faint .- plain)) <= 1         # at 0.001 the smear is gone
        @test maximum(abs.(strong .- plain)) > 40
    end
    @testset "a default VHS() smears as before the master dial" begin
        default = VHS()
        @test (default.intensity, default.chroma_bleed) == (0.5, 0.30)
        @test default.chroma_bleed * default.intensity == 0.15
        smear_only = (; jitter = 0.0, noise = 0.0, head_switch = 0.0)
        pixels, _ = _rr_frame_and_passes([VHS(; smear_only...)])
        before, _ = _rr_frame_and_passes([VHS(; intensity = 1.0, chroma_bleed = 0.15, smear_only...)])
        @test pixels == before                            # ×0.5 and ×1 are exact in Float32
        @test maximum(abs.(pixels .- plain)) > 40
    end
end

@testset "wide blurs: the same σ in scene units at every size (265a4b0)" begin
    @testset "Blur matches the Gaussian at every size" begin
        for σ in (0.3, 0.6), (width, ex, ey) in _rr_check_edges(_ -> Blur(σ), σ)
            @test ex <= 1.5 && ey <= 1.5
        end
        @test _rr_no_truncation()
    end

    @testset "DirectionalBlur matches the Gaussian at every size" begin
        σ = 0.45
        for (width, ex, ey) in _rr_check_edges(axis -> DirectionalBlur(σ, axis * π / 2), σ)
            @test ex <= 1.5 && ey <= 1.5
        end
        @test _rr_no_truncation()
    end

    @testset "Blur in pixels past the kernel" begin
        width, height = _RR_SIZES[1]                       # σ = 40 px: half again past the kernel
        right = _rr_white(Rectangle(width = _RR_FW, height = _RR_FH + 2))
        move_to!(right, Point3f(_RR_FW / 2, 0, 0))
        image, = _rr_layer_channel(width, height, [Layer(right; effects = [Blur(40.0; in_pixels = true)])])
        columns = (0:width-1) .+ 0.5 .- width / 2
        @test _rr_edge_error(image[:, height ÷ 2 + 1], columns, 40.0) <= 1.5
        @test _rr_no_truncation()
    end

    @testset "Bloom reaches as far at every size" begin
        # Bloom()'s default σ 0.15 puts its 4σ level past the kernel at every size
        profiles = Vector{Float64}[]
        for (width, height) in (_RR_SIZES[1], _RR_SIZES[4])
            ppu = width / _RR_FW
            image, = _rr_layer_channel(width, height, [Layer(_rr_white(Circle(radius = 0.3));
                                                             effects = [Bloom(; threshold = 0.0, intensity = 1.0)])])
            xs = ((0:width-1) .+ 0.5 .- width / 2) ./ ppu
            push!(profiles, _rr_interp(range(0.6, 3.0; length = 49), xs, image[:, height ÷ 2 + 1]))
        end
        @test maximum(profiles[1]) > 20                    # there IS a halo out there
        @test maximum(abs.(profiles[1] .- profiles[2])) <= 2.0
        @test _rr_no_truncation()
    end

    @testset "Sharpen's undershoot is as wide at every size" begin
        profiles = Vector{Float64}[]
        for (width, height) in (_RR_SIZES[1], _RR_SIZES[4])
            ppu = width / _RR_FW
            grey = Rectangle(width = _RR_FW / 2 + 1, height = _RR_FH + 2)
            set_fill!(grey; color = "#4D4D4D", opacity = 1); set_stroke!(grey; width = 0)
            move_to!(grey, Point3f(-_RR_FW / 4 - 0.5, 0, 0))
            white = _rr_white(Rectangle(width = _RR_FW / 2 + 1, height = _RR_FH + 2))
            move_to!(white, Point3f(_RR_FW / 4 + 0.5, 0, 0))
            red, = _rr_layer_channel(width, height, [Layer(grey, white; effects = [Sharpen(0.6; sigma = 0.3)])];
                                     channel = 1)
            xs = ((0:width-1) .+ 0.5 .- width / 2) ./ ppu
            push!(profiles, _rr_interp(range(-1.2, -0.05; length = 47), xs, red[:, height ÷ 2 + 1]))
        end
        @test minimum(profiles[1]) < 0.8 * 0x4D            # there IS an undershoot
        @test maximum(abs.(profiles[1] .- profiles[2])) <= 3.0
        @test _rr_no_truncation()
    end

    @testset "a wide blur stays on its side of the camera edge" begin
        # σ past the kernel (25.2 px at 256 wide): a full-height strip 36 px into
        # the frame reaches neither the other half nor below Φ(35.5/25.2) at the edge
        width, height = 256, 144
        σ = 1.4 * width / _RR_FW
        for side in (-1, 1)
            tile = _rr_white(Rectangle(width = 4, height = _RR_FH + 2))
            move_to!(tile, Point3f(side * _RR_FW / 2, 0, 0))
            a, = _rr_layer_channel(width, height, [Layer(tile; effects = [Blur(1.4)])])
            opposite = side < 0 ? a[width÷2+1:end, :] : a[1:width÷2, :]
            @test all(iszero, opposite)
            edge = a[side < 0 ? 1 : width, height ÷ 2 + 1]
            @test abs(edge - 255 * _rr_phi(35.5, σ)) <= 2.0
        end
        @test _rr_no_truncation()
    end
end

@testset "blend modes: an unknown one fails when the Layer is built (af5f727)" begin
    # Layer(square; blend = :lighten) was accepted and the error came at the
    # first frame, from the draw-time check, far from the line that wrote it
    for blend in (:lighten, :Add, "add", nothing, [:add])
        err = try
            Layer(Square(); blend)
            nothing
        catch e
            e
        end
        @test err isa ArgumentError
        @test err isa ArgumentError && all(m -> occursin(":$m", err.msg), keys(Janim._BLEND_MODES))
        @test_throws ArgumentError Layer(Composition(Layer(Square())); blend)
    end
    for blend in keys(Janim._BLEND_MODES)
        @test Layer(Square(); blend).blend === blend
    end
    # an adjustment layer keeps its own message
    err = try
        Layer(; effects = [], blend = :add)
    catch e
        e
    end
    @test err isa ArgumentError && occursin("adjustment layer", err.msg)
end

@testset "dials at identity skip their pass (202ddf7)" begin
    # each case checked for what the pass did to the picture before skipping it
    plain, _ = _rr_frame_and_passes([])
    @testset "RadialBlur(0) is skipped" begin
        pixels, passes = _rr_frame_and_passes([RadialBlur(0.0; center_point = (1.0, -2.0))])
        @test passes == 0
        @test pixels == plain                         # its 32 samples of one texel were the texel
    end
    @testset "Bloom(intensity = 0) is one saturating pass" begin
        # the pyramid added zero; what it did to the picture was min(layer, 1)
        pixels, passes = _rr_frame_and_passes([Bloom(; threshold = 0.2, intensity = 0.0, sigma = 0.3)])
        full, _ = _rr_frame_and_passes([Bloom(; threshold = 0.2, intensity = 1e-30, sigma = 0.3)])
        @test passes == 1
        @test pixels == full
    end
    @testset "VHS and CRT with every dial at zero are skipped" begin
        vhs = VHS(; intensity = 1.0, chroma_bleed = 0.0, jitter = 0.0, noise = 0.0, head_switch = 0.0)
        crt = CRT(; intensity = 1.0, scan_depth = 0.0, mask = 0.0, curvature = 0.0, vignette = 0.0, roll = 0.0)
        for effect in (vhs, crt)
            pixels, passes = _rr_frame_and_passes([effect])
            @test passes == 0
            @test pixels == plain
        end
    end
    @testset "BoxBlur(0) still blurs one pixel (control)" begin
        pixels, passes = _rr_frame_and_passes([BoxBlur(0.0)])
        @test passes == 2 && pixels != plain
    end
end

end # Render round

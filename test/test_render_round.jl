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

end # Render round

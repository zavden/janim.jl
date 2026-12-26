# A line bent the other way is trimmed by the same `buff`: path_arc = -x is the
# mirror of path_arc = x.
#
#   julia --project=. test/test_line_negative_arc_buff.jl
#
# `set_points_by_ends!` trims `buff` off each end as a fraction of the arc's
# length, and read that length off its chord only for a POSITIVE arc: a
# negative one was trimmed as if it were its chord, so by more. Between
# (-2, 0) and (2, 0) with buff = 0.2 the two bends started 0.0078 apart once
# mirrored at ±1, and 0.10 at ±3. Everything whose spine is a `Line` had it:
# `DashedLine` (43 dashes against 44 at ∓2), `DoubleArrow` (its tips 0.29 apart
# at ∓4), `LabeledLine`. ManimGL has the same asymmetry
# (`if self.path_arc > 0` in `Line.get_arc_length`); ManimCE mirrors. `Arrow`
# has its own trim and does not change.
#
# Janim.py's tests/test_line_negative_arc_buff.py holds the same cases. No GPU.

using Janim
using Test

const A, B = 2 * LEFT, 2 * RIGHT          # the chord on the x axis: the mirror is y → -y
const ARCS = (0.3, 1.0, 2.0, 3.0, 4.0)

mirrored(p::Point3f) = Point3f(p[1], -p[2], p[3])
mirror_gap(up, down) = maximum(maximum(abs, p - mirrored(q)) for (p, q) in zip(up, down))

"The trim as it was, for the lines that must not move."
function old_trim(start, stop, buff, path_arc)
    m = VMobject()
    start_new_path!(m, start)
    add_arc_to!(m, stop, path_arc)
    chord = sqrt(sum(abs2, stop - start))
    len = path_arc > 0 ? chord * path_arc / (2 * sin(path_arc / 2)) : Float64(chord)
    if buff > 0 && len > 0
        alpha = min(buff / len, 0.5)
        pointwise_become_partial!(m, m, alpha, 1 - alpha)
    end
    return m
end

@testset "buff on the other bend of a line" begin

@testset "path_arc = ∓$arc" for arc in ARCS
    up, down = Line(A, B; buff = 0.2, path_arc = arc), Line(A, B; buff = 0.2, path_arc = -arc)
    @test mirror_gap(up.points, down.points) < 1e-6
    # both lose 0.2 along the arc at each end
    @test abs(get_arc_length(up) - get_arc_length(down)) < 1e-5
    whole = get_arc_length(Line(A, B; path_arc = -arc))
    @test abs(whole - get_arc_length(down) - 0.4) < 0.01 * whole

    up, down = DashedLine(A, B; buff = 0.2, path_arc = arc), DashedLine(A, B; buff = 0.2, path_arc = -arc)
    @test length(up.submobjects) == length(down.submobjects)
    @test all(mirror_gap(p.points, q.points) < 1e-6 for (p, q) in zip(up.submobjects, down.submobjects))

    tips(d) = [get_start(d[1]), get_end(d[1]), get_end(d[2])]
    @test mirror_gap(tips(DoubleArrow(A, B; path_arc = arc)), tips(DoubleArrow(A, B; path_arc = -arc))) < 1e-6
    @test mirror_gap(tips(CurvedDoubleArrow(A, B; angle = arc)), tips(CurvedDoubleArrow(A, B; angle = -arc))) < 1e-6

    # an Arrow trims itself: its ends mirrored already
    ends(a) = [get_start(a), get_end(a)]
    @test mirror_gap(ends(Arrow(A, B; path_arc = arc)), ends(Arrow(A, B; path_arc = -arc))) < 1e-5
end

@testset "positive arcs, straight lines and no buff keep their bits" begin
    cases = [(A, B, 0.2, arc) for arc in ARCS]
    append!(cases, [(Point3f(-1, 0.5, 0), Point3f(3, -1, 0), buff, 0.0) for buff in (0.0, 0.2, 1.0)])
    append!(cases, [(Point3f(-2, 1, 0), Point3f(1, -1, 0), 0.0, -arc) for arc in ARCS])
    push!(cases, (Point3f(0, 0, 0), Point3f(0.1, 0, 0), 0.2, 1.0))      # a buff past half the length
    for (start, stop, buff, arc) in cases
        @test Line(start, stop; buff, path_arc = arc).points == old_trim(start, stop, buff, arc).points
    end
end

end

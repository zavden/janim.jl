# `ordered_sum`: the same last bit on every CPU. `sum` of a vector of floats
# leaves the order of its additions to LLVM, which picks it by the width of the
# vector registers, so two computers could disagree in the last bit of a path's
# length. The order is written down now, and it is Janim.py's: its sums are in
# test/data/sums.tsv (written by test/data/sums.py) and must come out bit by
# bit. No GPU. Run it alone with `julia --project test/test_reductions.jl`; with
# `-C x86-64` too, which is another CPU's order for `sum` and the same numbers
# here.

using Janim
using Test
using StaticArrays: SVector

"Janim.py's `hash01`, under the name it has here."
const _rd_hash = isdefined(Janim, :hash01) ? Janim.hash01 : Janim._hash01

"The i-th number of the vector of length n, as test/data/sums.py writes it."
_rd_number(i, n) = ldexp(2 * _rd_hash(11, i, n) - 1, floor(Int, 12 * _rd_hash(12, i, n)) - 6)

_rd_same(a, b) = a === b || (println("    ", a, " and not ", b); false)

@testset "Sums in a fixed order" begin
    rows = [split(line, '\t') for line in eachline(joinpath(@__DIR__, "data", "sums.tsv"))]
    @testset "$(row[1]) numbers" for row in rows
        n = parse(Int, row[1])
        expected = parse.(Float64, row[2:end])
        v = [_rd_number(i, n) for i in 1:n]
        @test _rd_same(Janim.ordered_sum(v), expected[1])
        @test _rd_same(Float64(Janim.ordered_sum(Float32.(v))), expected[2])
        p = [Point3f(_rd_number(3i - 2, 5000 + n), _rd_number(3i - 1, 5000 + n), _rd_number(3i, 5000 + n)) for i in 1:n]
        @test Tuple(Float64.(Janim.ordered_sum(p))) === Tuple(expected[3:5])
        # where the engine uses it: a path walked by its length (`TransformMatchingShapes`)
        path = [SVector(0.01i, _rd_hash(13, i, n), 0.0) for i in 1:2n+1]
        @test Tuple(Janim._resample(path, 64)[41]) === Tuple(expected[6:8])
    end

    @testset "of nothing, of zeros, of a view" begin
        @test Janim.ordered_sum(Float64[]) === 0.0
        @test Janim.ordered_sum(Point3f[]) === Point3f(0, 0, 0)
        @test Janim.ordered_sum(fill(-0.0, 40)) === -0.0
        @test Janim.ordered_sum(fill(-0f0, 100)) === -0f0
        v = [_rd_number(i, 200) for i in 1:200]
        @test Janim.ordered_sum(view(v, 21:120)) === Janim.ordered_sum(v[21:120])
        @test !isfinite(Janim.ordered_sum([v; NaN])) && Janim.ordered_sum([v; Inf]) == Inf
    end

    @testset "it is a sum" begin
        for n in (40, 777, 2500)
            v = [_rd_number(i, n) for i in 1:n]
            @test isapprox(Janim.ordered_sum(v), Float64(sum(big.(v))); atol = 1e-14 * sum(abs, v))
        end
    end
end

# Sums whose order is written down.
#
# `sum` of a `Vector{Float64}` or a `Vector{Float32}` leaves the order of its
# additions to LLVM, which picks it by the width of the CPU's vector registers:
# from 16 numbers on, the last bit of `sum(v)` changes from one computer to
# another (measured: AVX2, AVX-512 and plain x86-64 give three answers). These
# are the sums Julia 1.12 gives on an AVX-512 CPU, spelled out, so they are the
# same everywhere. Janim.py's `core/_reductions.py` spells out the same ones,
# and the two agree to the bit.
#
# A sum over a generator, `sum(f(x) for x in v)`, goes in sequence on any CPU and
# needs none of this.

using StaticArrays: SVector

"""
    ordered_sum(v)

The sum of a vector of `Float64`, `Float32` or `Point3f`, in one fixed order
whatever the CPU: by halves down to blocks of 1024, and inside a block the
numbers go to four accumulators of 8 `Float64` (16 `Float32`) in turn. Points
go one after another.
"""
function ordered_sum(v::AbstractVector{T}) where {T}
    n = length(v)
    n == 0 && return zero(T)
    return _ordered_sum(v, firstindex(v), lastindex(v))
end

function _ordered_sum(v::AbstractVector, lo::Int, hi::Int)
    if hi - lo >= 1024
        mid = lo + ((hi - lo) >> 1)
        return _ordered_sum(v, lo, mid) + _ordered_sum(v, mid + 1, hi)
    end
    return _sum_block(v, lo, hi)
end

"In sequence: a point has no lanes to spread over."
function _sum_block(v::AbstractVector, lo::Int, hi::Int)
    s = v[lo]
    for i in lo+1:hi
        s += v[i]
    end
    return s
end

function _sum_block(v::AbstractVector{T}, lo::Int, hi::Int) where {T<:Union{Float32,Float64}}
    lo == hi && return v[lo]
    s, i = _sum_lanes(v, lo + 2, hi, v[lo] + v[lo+1], T === Float64 ? Val(8) : Val(16))
    if T === Float32 && hi - lo >= 15 && hi - i >= 7        # what is left of a Float32 block still goes by eights
        a = Base.setindex(_neutral(SVector{8,T}), s, 1)
        while hi - i >= 7
            a += _lane(v, i, Val(8))
            i += 8
        end
        s = _sum_halves(a)
    end
    @inbounds while i <= hi
        s += v[i]
        i += 1
    end
    return s
end

"As many rounds of four accumulators of `W` as fit from `i` on, `s` already in the first: the sum and the next index."
function _sum_lanes(v::AbstractVector{T}, i::Int, hi::Int, s::T, ::Val{W}) where {T,W}
    rounds = (hi - i + 1) ÷ 4W
    rounds == 0 && return s, i
    b = c = d = _neutral(SVector{W,T})
    a = Base.setindex(b, s, 1)
    for _ in 1:rounds
        a += _lane(v, i, Val(W))
        b += _lane(v, i + W, Val(W))
        c += _lane(v, i + 2W, Val(W))
        d += _lane(v, i + 3W, Val(W))
        i += 4W
    end
    return _sum_halves(((b + a) + c) + d), i
end

"All −0.0, which added to any `x` gives `x` bit for bit (+0.0 would turn −0.0 into +0.0)."
_neutral(::Type{V}) where {V<:SVector} = -zero(V)

@inline _lane(v::AbstractVector, i::Int, ::Val{W}) where {W} = SVector(ntuple(k -> (@inbounds v[i+k-1]), Val(W)))

_sum_halves(v::SVector{1}) = v[1]
_sum_halves(v::SVector{N}) where {N} = _sum_halves(SVector(ntuple(k -> v[k] + v[k+N÷2], Val(N ÷ 2))))

# Track: one motion through all its keys, called with the time.
#
#   julia --project=. test/test_tracks.jl
#
# data/tracks.tsv holds seven tracks and their values, float64 by float64,
# written by plain arithmetic (data/tracks.py) and not by either Janim: this
# file and Janim.py's tests/test_tracks.py read the same one. No GPU.

using Janim
using Test

"The tracks of data/tracks.tsv: name => (keys, questions), each a list of (time, components)."
function reference_tracks()
    tracks = Pair{String,NTuple{2,Vector{Tuple{Float64,Vector{Float64}}}}}[]
    for line in eachline(joinpath(@__DIR__, "data", "tracks.tsv"))
        kind, name, numbers... = split(line, '\t')
        t, value... = parse.(Float64, numbers)
        (isempty(tracks) || first(tracks[end]) != name) && push!(tracks, name => ([], []))
        push!(last(tracks[end])[kind == "key" ? 1 : 2], (t, value))
    end
    return tracks
end
as_value(v) = length(v) == 1 ? v[1] : Tuple(v)

@testset "Track" begin

@testset "the reference, bit by bit: $name" for (name, (keys, questions)) in reference_tracks()
    track = Track([(t, as_value(v)) for (t, v) in keys])
    @test length(questions) == length(keys) + 24
    @test all(((t, v),) -> Float64[track(t)...] == v, questions)
end

@testset "it passes through every key and never past one" begin
    pseudo(k) = mod(k * 0.6180339887498949, 1)
    for n in 1:60
        times = cumsum([0.05 + 3 * pseudo(17n + k) for k in 1:6])
        values = [round(5 * pseudo(31n + 7k); digits = 1) for k in 1:6]
        track = Track(collect(zip(times, values)))
        @test all(track.(times) .== values)
        for (i, t) in enumerate(times[1:end-1])
            low, high = minmax(values[i], values[i+1])
            leg = track.(range(t, times[i+1]; length = 41))
            @test all(v -> low - 1e-12 <= v <= high + 1e-12, leg)
            @test issorted(leg; rev = values[i+1] < values[i], lt = (a, b) -> a < b - 1e-12)
        end
        # both sides of a key move at one speed: no corner, no stop
        for i in 2:5
            h = 1e-6
            @test isapprox((track(times[i] + h) - values[i]) / h, (values[i] - track(times[i] - h)) / h; atol = 1e-2)
        end
    end
    # it does not brake at a key it goes by; it rests at the ends and where two are equal
    track = Track([(0, 0), (1, 1), (2, 2), (3, 2), (4, 3)])
    speed(t) = (track(t + 1e-6) - track(t - 1e-6)) / 2e-6
    @test speed(1) > 0.9 && abs(speed(2)) < 1e-4 && track(2.5) == 2 && abs(track(1e-3)) < 1e-5
end

@testset "outside its keys it holds the ends" begin
    track = Track([(1, 5), (2, 7), (4, 6)])
    @test track(-3) == track(1) == 5 && track(4) == track(99) == 6
    @test track(1.5) isa Float64 && isnan(track(NaN))
end

@testset "numbers and points, by pairs or by tuples" begin
    a, b, c = Point3f(0, 0, 0), Point3f(4, 1, 0), Point3f(4, 3, -1)
    path = Track([(0, a), (2.5, b), (6, c)])
    @test path(2.5) == b && eltype(path(2.5)) === Float64
    @test [path(t)[2] for t in 0:0.5:6] == Track([(0, 0), (2.5, 1), (6, 3)]).(0:0.5:6)       # each component on its own
    # what a scene writes: a point to move to, to add to, to draw with
    dot = move_to!(Dot(), path(1.2))
    @test isapprox(get_center(dot), Point3f(path(1.2)); atol = 1e-6) && get_end(Line(a, path(1) + UP)) == Point3f(path(1)) + UP
    for keys in ([0 => a, 2.5 => b, 6 => c], ((0, (0, 0, 0)), (2.5, (4, 1, 0)), (6, [4, 3, -1])), Dict(0 => a, 6 => c) |> d -> [(0, d[0]), (2.5, b), (6, d[6])])
        @test Track(keys)(3.3) == path(3.3)
    end
    @test Track([(0, (0, 0)), (1, (1, 2))])(0.5) == [0.5, 1.0]
    @test sprint(show, path) == "Track(3 keys, 0.0 to 6.0)"
end

@testset "keys that are not a track" begin
    for bad in ([(0, 1)], [], [(0, 1), (0, 2)], [(1, 1), (0, 2)], [(0, 1), (NaN, 2)], [(0, 1), (Inf, 2)],
                [(0, 1), (1, ORIGIN)], [(0, (1, 2)), (1, (1, 2, 3))])
        @test_throws ArgumentError Track(bad)
    end
end

@testset "carried along a track" begin
    # on a clock that is animated; the manual's is `scene.t`
    path = Track([(0, ORIGIN), (2.5, 4 * RIGHT), (6, 4 * RIGHT + 2 * UP)])
    clock, dot, seen = ValueTracker(0.0), Dot(), Point3f[]
    add_updater!(dot, m -> move_to!(m, path(get_value(clock))))
    tl = Timeline(; fps = 10, sink = (_, _) -> push!(seen, get_center(update!(dot, 0.1))))
    play!(tl, animate(clock, (set_value!, 6.0)); run_time = 6)
    @test length(seen) == 60 && all(i -> maximum(abs, seen[i] - path(6 * smooth((i - 0.5) / 60))) < 1e-5, 1:60)
end

end

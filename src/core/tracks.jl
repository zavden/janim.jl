# core/tracks.jl — a value that passes through its keys: the path of a camera,
# a dial, any number a scene moves by the clock.
#
# Pure arithmetic: no mobject, no animation. The curve is the monotone cubic of
# Fritsch and Carlson, with the slope at each key the harmonic mean of its two
# legs weighted by their lengths and zero at both ends. Janim.py's
# `core/tracks.py` is the same class, operation by operation, so the two give
# the same float64 (test/data/tracks.tsv).

"""
    Track([(t, value), …]) → a function of time

One motion through all its keys: `Track(keys)(t)` is the value at `t`.

```julia
eye = Track([(0, ORIGIN), (2.5, 4RIGHT), (6, 4RIGHT + 2UP)])
add_updater!(scene.frame, f -> move_to!(f, eye(scene.t)))
add!(scene, scene.frame)                    # the frame's updaters run once it is on stage
```

It does not stop at each key, as a row of eased animations does, and it never
passes one: between two keys it stays between their values. It rests where two
keys in a row are equal and at both ends, and outside them it holds the first
and the last value. The times are whatever clock you call it with — the
seconds of a scene, an α, the words of a narration — and must grow.

The values are numbers, or points of any size (`Point3f`, a tuple, a vector),
each component on its own curve. It answers in `Float64`, a point as a static
vector that every verb takes.
"""
struct Track{V}
    times::Vector{Float64}
    values::Vector{V}
    steps::Vector{Float64}          # between one time and the next
    slopes::Vector{V}               # at each key
end

function Track(keys)
    times = Float64[t for (t, _) in keys]
    values = [_track_value(v) for (_, v) in keys]
    length(times) >= 2 && all(isfinite, times) && all(>(0), diff(times)) || throw(ArgumentError(
        "a Track needs two keys or more, at growing times: $times"))
    isconcretetype(eltype(values)) || throw(ArgumentError(
        "the values of a Track are all numbers, or all points with as many components"))
    steps = diff(times)
    slopes = [zero(values[1]) for _ in values]
    for i in 2:length(times)-1
        a, b = 2 * steps[i] + steps[i-1], steps[i] + 2 * steps[i-1]
        before = (values[i] - values[i-1]) / steps[i-1]
        after = (values[i+1] - values[i]) / steps[i]
        slopes[i] = _track_slope.(a, b, before, after)
    end
    return Track(times, values, steps, slopes)
end

"The weighted harmonic mean of two legs' rates; a key where the motion turns back is rested on."
_track_slope(a, b, before, after) = before * after > 0 ? (a + b) / (a / before + b / after) : 0.0

_track_value(v::Real) = Float64(v)
_track_value(v) = SVector{length(v),Float64}(v...)

function (track::Track)(time::Real)
    t = clamp(Float64(time), track.times[1], track.times[end])
    i = min(searchsortedlast(track.times, t), length(track.steps))
    h = track.steps[i]
    s = (t - track.times[i]) / h
    r = 1 - s
    return (1 + 2 * s) * (r * r) * track.values[i] + s * (r * r) * h * track.slopes[i] +
           s * s * (3 - 2 * s) * track.values[i+1] + s * s * (s - 1) * h * track.slopes[i+1]
end

Base.show(io::IO, track::Track) =
    print(io, "Track(", length(track.times), " keys, ", track.times[1], " to ", track.times[end], ")")

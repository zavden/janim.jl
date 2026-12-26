"""Writes tracks.tsv: tracks, and the value each has at some times. Both Janims must give these float64.

    python test/data/tracks.py > test/data/tracks.tsv

It needs neither of them: the curve is written out below in plain floats, one
IEEE operation at a time, in the order Janim.jl's src/core/tracks.jl and
Janim.py's janim/core/tracks.py follow. The file says everything a test needs:

    key   TRACK   TIME   VALUE...     a key of that track, in order
    at    TRACK   TIME   VALUE...     its value at that time, digit by digit
"""

KEYS = {
    "number": [(0, 0), (2, 1), (5, 4)],
    "two keys": [(-1, 3), (4, -2)],
    "camera": [(0, (0, 0, 0)), (1, (2, 1, 0)), (2.5, (3, -1, 0.5)), (2.8, (3, 0, 0.5)), (6, (-1, 0.5, 2))],
    "rests": [(0, 0), (1, 2), (2, 2), (3, 2), (4.5, 7)],
    "turns back": [(0, 0), (0.7, 1), (1.1, -1), (1.9, 1), (2, 0.3)],
    "uneven": [(0, 0), (0.01, 1), (10, 1.5), (10.5, 9)],
    "plane": [(0, (0, 1)), (1 / 3, (1, 1)), (0.9, (1 / 7, 1.1)), (1, (0.1, -5))],
}


def curve(times, values, t):
    """One component."""
    steps = [b - a for a, b in zip(times, times[1:])]
    rates = [(b - a) / h for a, b, h in zip(values, values[1:], steps)]
    slopes = [0.0] * len(times)
    for i in range(1, len(times) - 1):
        a, b = 2 * steps[i] + steps[i - 1], steps[i] + 2 * steps[i - 1]
        if rates[i - 1] * rates[i] > 0:
            slopes[i] = (a + b) / (a / rates[i - 1] + b / rates[i])
    t = min(max(t, times[0]), times[-1])
    i = max(k for k in range(len(steps)) if times[k] <= t)
    h = steps[i]
    s = (t - times[i]) / h
    r = 1 - s
    return (
        (1 + 2 * s) * (r * r) * values[i] + s * (r * r) * h * slopes[i]
        + s * s * (3 - 2 * s) * values[i + 1] + s * s * (s - 1) * h * slopes[i + 1]
    )


def main():
    for name, keys in KEYS.items():
        times = [float(t) for t, _ in keys]
        rows = [[float(x) for x in (v if isinstance(v, tuple) else (v,))] for _, v in keys]
        for t, row in zip(times, rows):
            print("\t".join(("key", name, repr(t), *map(repr, row))))
        first, last = times[0], times[-1]
        asked = [first - 1, *times, last + 1] + [first + (last - first) * k / 23 for k in range(1, 23)]
        for t in asked:
            print("\t".join(("at", name, repr(t), *(repr(curve(times, [row[c] for row in rows], t)) for c in range(len(rows[0]))))))


if __name__ == "__main__":
    main()

"""Writes names.tsv, the numbers test/test_scene_names.jl compares with: numpy's and Janim.py's own.

    python test/data/names.py > test/data/names.tsv        # with Janim.py's Python

One value or group of values per row, with every digit of the float64:

    interp    x                 numpy.interp(x, XS, YS)
    hash01    k1 k2 k3          janim.core.fields.hash01(k1, k2, k3)
    riemann   sample number     left x, bottom y, right x, top y of that rectangle, for the graph of
                                sin on moved axes and each input_sample_type

No GPU.
"""

import numpy as np

from janim import Axes
from janim.core.fields import hash01

XS = (-1.0, 0.0, 0.3, 2.0, 2.5, 7.0)
YS = (4.0, -1.0, 0.25, 0.25, 9.0, 1.0 / 3.0)


def row(kind, name, *values):
    print("\t".join((kind, name, *(repr(float(value)) for value in values))))


def main():
    print("what\tof\tvalues")
    # at 0.109, 0.189 and 3.524 another order of the same operations gives another last bit
    for x in (-3.0, -1.0, -0.4, 0.0, 0.1, 0.109, 0.189, 0.29999, 0.3, 1.7, 2.0, 2.2, 2.5, 3.3, 3.524, 6.999, 7.0, 8.0):
        row("interp", repr(x), np.interp(x, XS, YS))
    for keys in ((0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1), (7, 2, 0), (2026, 12, 26), (-1, 0, 0), (3, -2, 9), (123456789012, 5, 0)):
        row("hash01", " ".join(map(str, keys)), hash01(*keys))
    axes = Axes((-4.0, 4.0, 1.0), (-2.0, 2.0, 1.0), width=7.0, height=3.0).shift((0.7, -0.4, 0.0))
    graph = axes.plot(np.sin, x_range=(-3.0, 3.0))
    for sample in ("left", "right", "center"):
        rects = axes.get_riemann_rectangles(graph, x_range=(-3.0, 3.0), dx=0.75, input_sample_type=sample)
        for number, rect in enumerate(rects):
            low, high = rect.points.min(0), rect.points.max(0)
            row("riemann", f"{sample} {number + 1}", low[0], low[1], high[0], high[1])


if __name__ == "__main__":
    main()

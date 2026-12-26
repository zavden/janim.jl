"""The reference of test/test_reductions.jl: Janim.py's fixed-order sums, bit by bit.

    python -B test/data/sums.py > test/data/sums.tsv        # with Janim.py importable

One line per vector: its length, its sum as Float64, as Float32 and as points of
three Float32, and the last point of `_resample` over the path they make, as
C99 hexadecimal floats. The numbers of the vectors are `hash01`'s, times a power
of two, so both libraries write the same ones.
"""
import math

import numpy as np

from janim.animation.matching import _resample
from janim.core._reductions import julia_sum
from janim.core.alignment import _subpath_sum
from janim.core.fields import hash01

SIZES = (1, 2, 3, 8, 15, 16, 17, 31, 33, 34, 40, 64, 65, 66, 73, 100, 200, 500, 1000, 1024, 1025, 3000)


def number(i, n):
    return math.ldexp(2 * hash01(11, i, n) - 1, int(12 * hash01(12, i, n)) - 6)


for n in SIZES:
    v = np.array([number(i, n) for i in range(1, n + 1)])
    points = np.array([number(i, 5000 + n) for i in range(1, 3 * n + 1)]).reshape(n, 3)
    path = np.array([(0.01 * i, hash01(13, i, n), 0) for i in range(1, 2 * n + 2)])
    sums = [julia_sum(v), julia_sum(v.astype(np.float32)), *_subpath_sum(points.astype(np.float32)), *_resample(path, 64)[40]]
    print(n, *(float(x).hex() for x in sums), sep="\t")

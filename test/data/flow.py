"""The reference of test/test_unboxed.jl: what Janim.py's flow integrator and stream lines give, bit by bit.

    python -B test/data/flow.py > test/data/flow.tsv        # with Janim.py importable

One line per result: its name, then its numbers as C99 hexadecimal floats.
"""
import numpy as np

from janim import Axes, StreamLines
from janim.core.fields import ode_solution_points


def swirl(s):
    return (-s[1], s[0] - 0.1 * s[0] * s[0])


def lorenz(s):
    return (10 * (s[1] - s[0]), s[0] * (28 - s[2]) - s[1], s[0] * s[1] - 8 / 3 * s[2])


def say(name, numbers):
    print(name, *(float(x).hex() for x in numbers), sep="\t")


for k in range(4):
    states = ode_solution_points(swirl, (0.3 * k, 0.1 + 0.2 * k), 3.0, dt=0.01)
    say(f"swirl_{k}", np.ravel([states[1], states[150], states[-1]]))
    states = ode_solution_points(lorenz, (0.5 * k, 1.0, 20.0 + k), 2.0, dt=0.01)
    say(f"lorenz_{k}", np.ravel([states[1], states[100], states[-1]]))
lines = StreamLines(swirl, Axes((-3, 3, 1), (-2, 2, 1)), density=1.0, dt=0.2).submobjects
for k in (0, 17, 34):
    say(f"stream_{k}", lines[k].points.ravel())

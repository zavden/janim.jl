"""Writes dashed_by_length.tsv, the cuts test/test_dashed_by_length.jl compares with: Janim.py's own.

    python test/data/dashed_by_length.py > test/data/dashed_by_length.tsv        # with Janim.py's Python

One row per dash of `DashedVMobject(m, num_dashes=n, by_length=True)`: where it
starts and where it ends, as proportions of the path by curve count, with every
digit of the float64. No GPU.
"""

from janim import *  # noqa: F403
from janim.core.annotations import _dashes_by_length


def two():
    corner = VMobject().set_points_as_corners(((0, 0, 0), (3, 0, 0), (3, 1, 0)))
    return corner.add_subpath(Circle(radius=0.5).points)


FIGURES = (
    ("circle", Circle(radius=1.3), 15),
    ("rounded", RoundedRectangle(width=4, height=1.5, corner_radius=0.4), 24),
    ("line", Line((-3, 0, 0), (3, 0, 0)), 7),
    ("two", two(), 13),
)

if __name__ == "__main__":
    print("figure\tstart\tend")
    for name, figure, count in FIGURES:
        for start, end in _dashes_by_length(figure, count, 0.5):
            print(f"{name}\t{float(start)!r}\t{float(end)!r}")

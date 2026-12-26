"""Writes grow_arrow.tsv, the points test/test_grow_arrow.jl compares with: Janim.py's own.

    python test/data/grow_arrow.py > test/data/grow_arrow.tsv        # with Janim.py's Python

One row per arrow and alpha of `GrowArrow(arrow, along=True, rate_func=linear)`:
x and y of eight points of the drawn contour (two sides of m points and the tip
between them): the first, a handle and the last of one side, the three corners
of the tip, a handle and the last of the other side. No GPU.
"""

from janim import *  # noqa: F403

ARROWS = {
    "straight": lambda: Arrow((-2, -1, 0), (3, 1, 0)),
    "short": lambda: Arrow((0, 0, 0), (0.7, 0.1, 0)),
    "curved": lambda: Arrow((-2, 0, 0), (2, 0.5, 0), path_arc=1.5),
    "the other way": lambda: Arrow((-2, 0, 0), (2, 0.5, 0), path_arc=-2.2),
    "nearly a turn": lambda: Arrow((-1, 0, 0), (1, 0, 0), path_arc=4.5),
    "turned": lambda: Arrow((-2, 0, 0), (2, 0.5, 0), path_arc=1.5).rotate(2.0).scale(0.6).shift((1, 2, 0)),
    "mirrored": lambda: Arrow((-2, 0, 0), (2, 0.5, 0), path_arc=1.5).flip(),
}


def main():
    names = ("start", "handle", "neck", "corner", "apex", "corner2", "handle2", "start2")
    print("\t".join(("arrow", "alpha", *(f"{name}.{axis}" for name in names for axis in "xy"))))
    for name, build in ARROWS.items():
        anim = GrowArrow(build(), along=True, rate_func=linear).begin()
        for alpha in (0.05, 0.3, 0.77, 1.0):
            anim.interpolate(alpha)
            points = anim.mobject.points
            m = (len(points) - 9) // 2
            seen = (points[i, axis] for i in (0, 1, m - 1, m + 1, m + 3, m + 5, m + 8, 2 * m + 6) for axis in (0, 1))
            print("\t".join((name, f"{alpha:g}", *(f"{float(value) + 0.0:.7f}" for value in seen))))


if __name__ == "__main__":
    main()

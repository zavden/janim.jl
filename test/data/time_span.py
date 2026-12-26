"""Writes time_span.tsv, the values test/test_time_span.jl compares with: Janim.py's own.

    python test/data/time_span.py > test/data/time_span.tsv        # with Janim.py's Python

Every animation below lasts 2 s and moves inside `time_span=(0.5, 1.5)`. One row
per animation and alpha: the centre, the width and the height of its mobject, and
the opacities of its family (the first row of each member) added up. No GPU.
"""

import math

from janim import *  # noqa: F403

WINDOW = {"run_time": 2, "time_span": (0.5, 1.5)}
ALPHAS = (0.0, 0.2, 0.25, 0.3, 0.45, 0.6, 0.75, 0.8, 1.0)


def square():
    return Square().set_fill(BLUE, 1)


def row():
    return VGroup(square(), Circle().set_fill(RED, 0.5).shift(3 * RIGHT), square().shift(2 * UP))


def lagged():
    a, b = square(), Circle().shift(RIGHT)
    return LaggedStart(FadeIn(a, shift=UP), b.animate.shift(2 * UP), lag_ratio=0.4, **WINDOW)


def turns():
    a = square()
    return Succession(ApplyMethod(a.shift, RIGHT), ApplyMethod(a.shift, 2 * UP), FadeOut(a), **WINDOW)


CASES = {
    "FadeIn": lambda: FadeIn(square(), shift=UP, **WINDOW),
    "animate": lambda: square().animate(**WINDOW).shift(2 * RIGHT).rotate(1.0),
    "ShowCreation": lambda: ShowCreation(row(), **WINDOW),
    "Write": lambda: Write(row(), **WINDOW),
    "GrowFromCenter": lambda: GrowFromCenter(square(), **WINDOW),
    "Rotating": lambda: Rotating(square(), PI / 2, **WINDOW),
    "Indicate": lambda: Indicate(square(), **WINDOW),
    "Wiggle": lambda: Wiggle(square(), **WINDOW),
    "ShowPassingFlash": lambda: ShowPassingFlash(Circle(), **WINDOW),
    "MoveAlongPath": lambda: MoveAlongPath(square(), Line(LEFT, 2 * RIGHT), **WINDOW),
    "UpdateFromAlphaFunc": lambda: UpdateFromAlphaFunc(square(), lambda m, a: m.move_to(a * RIGHT), **WINDOW),
    "Homotopy": lambda: Homotopy(lambda x, y, z, t: (x + t * y, y + t, z), square(), **WINDOW),
    "SpiralIn": lambda: SpiralIn(row(), **WINDOW),
    "ShowIncreasingSubsets": lambda: ShowIncreasingSubsets(row(), **WINDOW),
    "VFadeInThenOut": lambda: VFadeInThenOut(square(), **WINDOW),
    "LaggedStart": lagged,
    "Succession": turns,
    "LaggedStartMap": lambda: LaggedStartMap(FadeIn, row(), shift=UP, **WINDOW),
    "ChangeDecimalToValue": lambda: ChangeDecimalToValue(DecimalNumber(0), 10, **WINDOW),
}


def reading(mob):
    if isinstance(mob, DecimalNumber):
        return [mob.get_value(), 0, 0, 0, 0]
    x, y, _ = mob.get_center()
    inked = [m for m in mob.get_family() if m.has_points()]
    ink = sum(float(m.stroke_rgba[0, 3]) + float(m.fill_rgba[0, 3]) for m in inked)
    return [x, y, mob.get_width(), mob.get_height(), ink]


def main():
    print("animation\talpha\tx\ty\twidth\theight\topacity")
    for name, build in CASES.items():
        anim = prepare_animation(build())
        assert math.isclose(anim.get_run_time(), 2.0)
        anim.begin()
        for alpha in ALPHAS:
            anim.interpolate(alpha)
            print("\t".join((name, f"{alpha:g}", *(f"{float(v) + 0.0:.6f}" for v in reading(anim.mobject)))))


if __name__ == "__main__":
    main()

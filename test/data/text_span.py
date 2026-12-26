"""Writes text_span.tsv, the glyphs test/test_text_span.jl compares with: Janim.py's own.

    python test/data/text_span.py > test/data/text_span.tsv        # with Janim.py's Python and LaTeX

One row per question: what was typeset (`math`: Tex, `text`: TexText, `plain`:
Text), its source, the piece asked for, the children it has, and the positions,
from 1, of the glyphs `span` gives for every occurrence and for the last one.
Both are empty where Janim.py refuses the piece. No GPU.
"""

from janim import Tex, TexText, Text

QUESTIONS = (
    ("math", r"\frac{a+b}{c} = \sqrt{a^2 + b^2}", ("a", "b^2", r"\sqrt{a^2 + b^2}", "+")),
    ("math", r"\sum_{n=1}^{\infty} \frac{1}{n^2} = \frac{\pi^2}{6}", ("n", r"\pi^2", r"\frac{1}{n^2}", r"\sum")),
    ("text", "We find the efficient final office", ("find", "efficient", "ff", "fin", "office")),
    ("text", r"$P$ is \textit{necessary} and \textit{sufficient} for $Q$", ("necessary", "sufficient", "suf", "it", "$Q$")),
    ("plain", "a stable orbit is a stable orbit", ("stable orbit", "a", "is", "orbits")),
)
BUILD = {"math": Tex, "text": TexText, "plain": Text}


def main():
    print("route\tsource\tpiece\tchildren\tevery\tlast")
    for route, source, pieces in QUESTIONS:
        line = BUILD[route](source)
        place = {id(glyph): str(index + 1) for index, glyph in enumerate(line.submobjects)}
        for piece in pieces:
            try:
                every, last = line.span(piece), line.span(piece, -1)
            except ValueError:
                every = last = ()
            print("\t".join((route, source, piece, str(len(place)), *(" ".join(place[id(g)] for g in part) for part in (every, last)))))


if __name__ == "__main__":
    main()

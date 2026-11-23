# Third-party notices

Janim.jl is released under the MIT License (see `LICENSE`). Parts of it are
ported from, or follow closely, the projects below. All of them are
distributed under the MIT License; their copyright notices are reproduced
here, and the MIT permission notice that applies to each of them is the one
at the end of this file.

| Project | What Janim takes from it | Copyright |
|---|---|---|
| [ManimGL](https://github.com/3b1b/manim) | the API and behaviour Janim follows (mobjects, animations, rate functions, paths, layout, the camera frame); the structure of the stroke, fill and surface shaders | Copyright (c) 2020-2023 3Blue1Brown LLC |
| [Manim Community](https://github.com/ManimCommunity/manim) | the colour catalogues in `src/core/palette_catalogs.jl` and the CE palette; the CE spellings of several names; the brace path and placement of `Brace` in `src/core/annotations.jl`; the `Code` listing of `src/text/code.jl` and the tests of `test/test_code.jl`; the polylabel search of `src/core/polylabel.jl` (CE's implementation of Vladimir Agafonkin's algorithm); the CE-only objects and animations of course 4 (`SpiralIn`, `RemoveTextLetterByLetter`, `UntypeWithCursor`, `ShowPassingFlashWithThinningStrokeWidth`, `TangentialArc`, `ArcPolygonFromArcs`, `Variable`, `LabeledPolygram`, `ConvexHull3D`); the tests of `test/test_poles_and_hulls.jl` | Copyright (c) 2018 3Blue1Brown LLC; Copyright (c) 2024, the Manim Community Developers |
| [isosurfaces](https://github.com/jared-hughes/isosurfaces) | the quadtree isoline tracer of `ImplicitFunction` in `src/core/implicit.jl` | Copyright (c) 2024 Jared Hughes |

Janim also depends on Julia packages (MathTeXEngine, Colors, GeometryBasics,
OrdinaryDiffEqTsit5, ForwardDiff, VideoIO, GLFW and others) and on
wgpu-native, which are installed by the package manager under their own
licenses and are not redistributed here. `Code` runs the program `pygmentize`
of [Pygments](https://pygments.org) (BSD-2-Clause) when the user has
installed it; it is not redistributed either.

## MIT License

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

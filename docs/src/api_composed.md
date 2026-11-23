# Reference · Composed of what exists

The names course 4 adds that Manim builds out of others: animations made of
animations, mobjects made of mobjects, and the two built by an algorithm — a
polygram labelled at its pole of inaccessibility and the convex hull of a
cloud of points.

The narrative versions are [Animations](animations.md), [The shape
zoo](shapes.md) and [Updaters and trackers](updaters.md); the lessons are
`examples/tutorial/c4_01_shape_zoo/03_composed_mobjects.jl`,
`04_poles_and_hulls.jl` and `c4_02_animation_zoo/01_composed_animations.jl`.

```@index
Pages = ["api_composed.md"]
```

## Animations composed of animations

```@autodocs
Modules = [Janim]
Pages = ["animation/composed.jl"]
Public = true
Private = false
```

## Mobjects composed of mobjects

```@autodocs
Modules = [Janim]
Pages = ["core/composed.jl"]
Public = true
Private = false
```

## Sample spaces

```@autodocs
Modules = [Janim]
Pages = ["core/probability.jl"]
Public = true
Private = false
```

## Poles and hulls

```@autodocs
Modules = [Janim]
Pages = ["core/polylabel.jl", "core/hull3d.jl"]
Public = true
Private = false
```

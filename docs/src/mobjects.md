# Mobjects

A *mobject* is anything that can be put on stage. Everything you draw is one,
and so is the camera.

## One type, no hierarchy

The abstract supertype is [`Mobject`](@ref), and under it sits the workhorse:
[`VMobject`](@ref), a shape made of quadratic Bézier curves. The familiar names
are not subclasses — they are the same struct with a different type parameter:

```julia
Circle === VMobject{:Circle}
Square === VMobject{:Square}
VGroup === VMobject{:VGroup}
```

One struct, no inherited fields, no method forwarding, and dispatch still works
per shape: `interpolate(::Circle, ::Square, α)` can be a method. [`tag`](@ref)
reads the parameter back off an instance.

The other mobjects are the ones a Bézier path cannot describe:
[`ImageMobject`](@ref) and [`TexturedSurface`](@ref) (raster),
[`Surface`](@ref) (a uv mesh), [`DotCloud`](@ref) (particles),
[`ValueTracker`](@ref) (a number), [`CameraFrame`](@ref) (the camera).

## Points and style

A `VMobject` holds its points in one flat vector, in the interleaved layout
`anchor, handle, anchor, handle, …, anchor` — already the layout the GPU wants,
with no conversion step anywhere.

Style lives **per point**, one array per attribute, which is what makes a
gradient along a curve a column of colours rather than a special case:

```julia
set_fill!(m; color = YELLOW, opacity = 1.0)
set_stroke!(m; color = WHITE, width = 4)
set_color!(m; color = BLUE)               # both at once
set_opacity!(m, 0.5)                      # both opacities
```

**A shape is born with `fill_opacity = 0`.** Setting only the colour changes
nothing you can see; the opacity is the half people forget.

The stroke is drawn over the fill. [`set_backstroke!`](@ref) — ManimGL's
`set_backstroke`, `set_stroke!(m; color, width, behind = true)` — draws it
UNDER the fill instead: on a filled shape only its outer half shows, and on
text every glyph lies over every outline, the halo that keeps a label legible
over a busy background.

```julia
label = TextMobject("x = 3")
set_backstroke!(label; color = BLACK, width = 8)
```

Colour is a hex `String`, a `Colorant`, or a `Vec4f`. There is no colour type
to construct, so `"#D147BD"` is as valid as [`BLUE`](@ref).

### The palette

The 94 exported colour names are **ManimGL's 70 together with Manim CE's 89**,
at the engines' own hex values, so a scene ported from either keeps its
colours. They come in nine families of five, lightest to darkest, and the bare
name is the middle one:

```julia
BLUE_A, BLUE_B, BLUE_C, BLUE_D, BLUE_E        # and BLUE === BLUE_C
```

The families are `BLUE`, `TEAL`, `GREEN`, `YELLOW`, `GOLD`, `RED`, `MAROON`,
`PURPLE` and `GREY`, plus [`WHITE`](@ref), [`BLACK`](@ref), the browns, the
pinks, [`ORANGE`](@ref), the pure channels ([`PURE_RED`](@ref) and friends) and
Manim CE's logo colours. Every grey answers to both spellings — [`GREY_B`](@ref)
and [`GRAY_B`](@ref) are the same constant.

**On three names the two engines disagree, and Janim follows ManimGL**, which
is what it ports:

| | ManimGL | Manim CE | Janim |
|---|---|---|---|
| [`YELLOW`](@ref) / [`YELLOW_C`](@ref) | `#FFFF00` | `#F7D96F` | `#FFFF00` |
| [`BLUE_E`](@ref) | `#1C758A` | `#236B8E` | `#1C758A` |

Neither CE value is lost: `#236B8E` is [`DARK_BLUE`](@ref), the name CE itself
also gives it, and the whole CE palette lives at CE's values in
`Janim.ManimCE` for a scene that has to match a CE render:

```julia
set_fill!(m; color = Janim.ManimCE.YELLOW)     # "#F7D96F", CE's soft gold
```

A gradient set with [`set_fill_by_gradient!`](@ref) (or `set_stroke_by_gradient!`,
`set_color_by_gradient!`) runs along a shape's points by index, and across a
group's children one colour each. With `direction = RIGHT` (any vector) the
colours run across the bounding box instead — one gradient for the whole
group, mixed linearly by channel as ManimGL master and ManimCE do — and a fill
becomes a true per-pixel ramp that moves with the shape: what a luma mask or a
soft wipe wants (`set_fill_by_gradient!(rect, BLACK, WHITE; direction = RIGHT)`
is 255·t across the rectangle; by point index it would be four grey corners
blended with a diagonal seam).

Beyond the named palette, `colorant"tomato"` reaches every CSS name through
Colors.jl, [`color_gradient`](@ref) and [`colormap_colors`](@ref) build ramps,
and Manim CE's six catalogues are submodules of their own — `Janim.X11`,
`Janim.XKCD`, `Janim.SVGNAMES`, `Janim.AS2700`, `Janim.BS381`,
`Janim.DVIPSNAMES`, 2138 names that are deliberately NOT exported:

```julia
set_fill!(m; color = Janim.XKCD.MUDDYGREEN)    # "#657432"
using Janim.DVIPSNAMES                         # or bring one in whole
```

The full list with every hex is [the palette reference](api_palette.md).

Ask, rather than remember:

```julia
get_color(m)          # the fill's if it is visible, the stroke's otherwise
get_opacity(m)
get_fill_color(m)     # each of the two by name, shown or not…
get_stroke_color(m)
get_fill_opacity(m)   # …and get_stroke_opacity(m), get_stroke_width(m)
get_num_points(m)
has_points(m)         # false for a group: it has children, not points
```

The colours are `Vec4f` (red, green, blue, alpha), which every `color =` takes;
`color_to_hex(get_fill_color(m))` is the hex both Manims answer with.

### Writing the points by hand

`m.points` is a `Vector{Point3f}`, and an updater that moves thousands of them
may write into it. Then it has to say so:

```julia
for i in eachindex(m.points)
    m.points[i] = f(m.points[i])
end
note_changed_data!(m)
```

The picture is right either way; what [`note_changed_data!`](@ref) refreshes is
what `m` remembers about its points, first of all the bounding box that
`next_to!` and `get_center` read. Every verb of Janim does it by itself.

### The factory style, and the updater trap

Every mobject also carries a *factory* style that NEW points inherit. That is
the mechanism behind the most common Janim bug:

> A mobject whose points are rebuilt inside an updater must be born with its
> final style. New points re-stamp the factory style, so a `set_fill!`
> afterwards — or a fade — writes on water.

```julia
trail = VMobject(; color = YELLOW, stroke_width = 3)   # born right
add_updater!(trail, m -> set_points_smoothly!(m, history))
```

## The family

Mobjects form a tree. [`add!`](@ref) makes children, [`remove!`](@ref) unlinks
them, and children know their parents, so invalidation travels upwards.

```julia
g = VGroup(a, b, c)
add!(g, d)
get_family(g)          # g first, then every descendant, depth first

insert_submobject!(g, 1, e)            # under all the others: 1 is the first child
replace_submobject!(g, 2, f)           # f where the second one was
set_submobjects!(g, reverse(g.submobjects))    # the same children in another order
```

Those three are the way to reorder children. Writing into `g.submobjects`
itself moves nothing else: the family, the boxes and the parents stay as they
were.

[`get_family`](@ref) is what almost everything walks: a transform, a fade, a
bounding box, the renderer. It is cached, and any change in the subtree
invalidates it up through the parents.

Two consequences worth holding on to:

- **Transforms and style recurse by default.** `shift!(g, RIGHT)` moves
  everything in `g`; `set_fill!(g; color = RED)` paints everything in `g`.
  Pass `recurse = false` to touch only the node.
- **Children inherit nothing at creation.** Adding a child does not give it the
  parent's colour or position. What it joins is being moved and faded together.

### Groups

[`VGroup`](@ref) holds vector mobjects; [`Group`](@ref) holds anything,
including a `Surface` or a `ValueTracker`. Julia has no `*` splat:

```julia
g = VGroup(mobs...)                # Manim: VGroup(*mobs)
```

Watch the comprehension that feeds it — `[Dot() for i in 1:3, j in 1:3]` is a
`Matrix`, not a flat list. Two separate `for` clauses give the flat one, and
`vec(...)` flattens a matrix you already have.

## Addressing children by key

A mobject can carry labels saying what it REPRESENTS, as opposed to what it IS:

```julia
set_key!(m, "highlight")
add_key!(m, "row 2")            # one more, keeping the others
find_by_key(g, "highlight")     # the children that match
g["highlight"]                  # the same, memoised, as a VGroup
```

This is one mechanism, not four: it is what `tex["x"]`,
[`TransformMatchingTex`](@ref), a [`Table`](@ref)'s `"(2,3)"` cells and an
imported SVG's element ids all use. Indexing also works positionally — `g[1]`,
`g[end]`, `g[2:4]`.

## Copies, and becoming something else

```julia
b = copy(a)             # a deep copy: points, style, children
become!(a, b)           # a takes on b's shape and style, keeping its identity
match_style!(a, b)      # style only
```

[`become!`](@ref) is recursive over the children. When the two structures
differ it REPLACES the children with copies of the other's — so a reference you
were holding to an old child is left orphaned. That is the price of the
identity staying stable, and identity stability is what lets a group, the
scene and the compositor keep pointing at the same object across a rebuild.

[`pointwise_become_partial!`](@ref) is NOT recursive: on a parent with no
points of its own — a [`Tex`](@ref), a group — it does nothing at all. The
creation animations walk the family themselves for exactly this reason.

## Draw order

The order is the order of the lists, and it is stable.

```julia
set_z_index!(m, 1)         # higher draws later, i.e. on top
bring_to_front!(g, child)
bring_to_back!(g, child)
```

Equal z keeps insertion order, so a scene that never sets one draws exactly as
it always did.

`set_z_index!` is recursive (`recurse = false` sets the root alone). What it
orders:

- **Roots among all roots, whenever they are drawn.** A root halo at z = −1
  goes under the grid added before it too; to back one formula only, add the
  halo right before it. ManimCE and ManimGL's post-WebGPU renderer do the
  same. ManimGL 1.7, the version Janim ports, sorts the roots only when
  something is added (`scene.add`), so there a halo lowered after it was
  added stays on top.
- **A child among its siblings only.** In a group, a child at z = 1 draws
  over its siblings and stays in its parent's slot: `VGroup(a, b)` with `a`
  raised and a root `c` after it draws b, a, c. CE and post-WebGPU GL sort
  one flattened list (b, c, a: the child rises over every other root);
  GL 1.7 reads no child's z (a, b, c).

**Inside a mobject, a later child lies over all of an earlier one**, its fill
and its stroke: the family is drawn member by member, each fill before its
own stroke, as ManimCE and ManimGL's WebGPU renderer draw it. A dark,
thick-stroked copy put first in a [`VGroup`](@ref) is a halo behind its text,
and a card laid over another hides the outline of the one below. (ManimGL
1.7.2 on OpenGL drew all the fills of a batch, then all its strokes — a side
effect of its batched winding canvas — so its halo darkened the text.) The
strokes of consecutive members still go out as one instanced draw, cut only
where a member with a fill follows a member with a stroke, so text, planes and
graphs cost what they always did.

**`bring_to_back!` also moves the UPDATE order.** A [`TracedPath`](@ref) sent
to the back reads last frame's position and lags exactly one frame behind. When
a mobject's updater reads state another updater writes, use
[`set_z_index!`](@ref) instead — it changes what is drawn on top without
touching who runs first.

## How a stroke turns a corner

```julia
set_joint_type!(m, :miter)     # :auto (default), :miter, :bevel, :no_joint
get_joint_type(m)
```

[`JOINT_TYPES`](@ref) are manimlib's four codes with manimlib's default, so a
scene that never calls this renders exactly as it did before the setting
existed. It only shows where a corner is SHARP and the stroke thick: `:auto`
behaves like `:miter` until the turn passes the threshold and then eases
towards `:bevel`.

**There is no `:round`**, and asking for one is an error rather than a silent
substitution. The join is computed in a geometry shader ported from manimlib,
which has no round join; ManimCE's `LineJointType.ROUND` comes from its Cairo
backend — so a scene ported from CE is exactly the case that would otherwise
get something else without being told.

One measured divergence from manimlib, kept on purpose: at a hairpin, `:bevel`
extends less here (tip at 555 px against manimlib's 687 on the same frame),
because the miter shift is clamped to ±4. Unclamped, that shift opened real
holes in a helix under a grazing view, and a truncated spike is the cheaper
price. `:auto` and `:miter` agree with manimlib to the pixel.

An imported SVG's `stroke-linejoin` is honoured when the document states it
(`miter`, `bevel`); absent, the engine's `:auto` stands — SVG's own default is
`miter`, and taking it literally would retag every path ever imported.

## Reference

The whole mobject API is in [the mobject reference](api_mobjects.md).
Starting points: [`Mobject`](@ref), [`VMobject`](@ref), [`VGroup`](@ref),
[`add!`](@ref), [`get_family`](@ref), [`set_fill!`](@ref),
[`set_stroke!`](@ref), [`set_key!`](@ref), [`become!`](@ref),
[`set_z_index!`](@ref).

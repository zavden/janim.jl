# The renderer remembers and batches; neither may show. The same story, frame
# after frame on one render VM, is drawn four times: with the draw cache and
# the batches (what a Scene does), without the cache (`_DISABLE_DRAW_CACHE`:
# every record built, drawn and released on the spot), without the batches
# (`_DISABLE_DRAW_BATCH`: every member its own run) and without either. The
# four must agree to the byte in every frame.
#
# The story does to its mobjects what a scene does: they move alone, in
# stretches and all together, change colour, get a stroke and lose it while
# they move, gain points, leave their group and come back, change order, root
# and group, stand twice in one root, leave for longer than the cache keeps
# them (its sweep comes every 64 passes), and one frame brings more curves than
# the vertex arena holds. Meshes, clouds, images and gradients cut the runs in
# between.
#
# The tests render (320×180): a GPU, or `JANIM_HEADLESS=1`. Run them alone with
# `julia --project test/test_draw_cache.jl`.

using Janim
using Test

const _DC_SIZE = (320, 180)

_dc_at!(m, x, y) = move_to!(m, Point3f(x, y, 0))

function _dc_tile(x, y; color = BLUE, side = 0.5)
    tile = Square(side_length = side)
    set_fill!(tile; color, opacity = 0.7)
    set_stroke!(tile; color = WHITE, width = 3)
    return _dc_at!(tile, x, y)
end

"A picture of its own for an image: a diagonal grey ramp."
function _dc_pixels(w = 8, h = 6)
    pixels = zeros(UInt8, 4, w, h)
    for j in 1:h, i in 1:w
        pixels[1:3, i, j] .= UInt8(15 * (i + j))
        pixels[4, i, j] = 0xff
    end
    return pixels
end

"The story: the camera, the list of roots a frame draws, and what happens before each frame, by name."
function _dc_story()
    cam = Camera(width = _DC_SIZE[1], height = _DC_SIZE[2])
    tiles = VGroup((_dc_tile(-5.6 + 0.62k, 3.0) for k in 0:11)...)
    text = _dc_at!(TextMobject("memory"; size = 1.2), -3.5, 1.4)      # fills with no stroke
    wave = ParametricCurve(t -> (t, 0.4 * sin(3t) - 0.2, 0); t_range = (-6, 6, 0.1))
    zigzag = VMobject(; stroke_width = 14, stroke_color = YELLOW)        # corners: the joint angles show
    start_new_path!(zigzag, Point3f(-6, -2.2, 0))
    for k in 1:6
        add_line_to!(zigzag, Point3f(-6 + 0.5k, isodd(k) ? -1.4 : -2.2, 0))
    end
    dashes = _dc_at!(DashedVMobject(Circle(radius = 0.9); num_dashes = 11), 5.2, 1.6)
    halo = set_backstroke!(set_fill!(_dc_at!(Star(), 3.0, 1.6); color = GREEN, opacity = 1); color = RED, width = 12)
    ramp = set_fill!(_dc_at!(Rectangle(width = 2, height = 1), 0.6, 1.6); opacity = 1)
    set_fill_by_gradient!(ramp, BLUE, YELLOW; direction = RIGHT)
    a, b, c = _dc_tile(-1.4, -2.0; color = RED), _dc_tile(-1.0, -1.7; color = GREEN), _dc_tile(-0.6, -2.0; color = TEAL)
    twice = VGroup(VGroup(a, b), VGroup(b, c))                         # b belongs to both: it is drawn twice
    cloud = DotCloud([Point3f(0.6 + 0.4k, -2.0 + 0.1 * (k % 3), 0) for k in 0:6]; radius = 0.12, color = GOLD)
    ball = shift!(Sphere(radius = 0.7, resolution = (21, 11), color = TEAL), Point3f(4.6, -1.8, 0))
    cube = shift!(rotate!(VCube(side_length = 0.9), 0.6; axis = UR), Point3f(6.0, -1.6, 0))   # depth-tested members
    image = shift!(ImageMobject(_dc_pixels(); height = 1.0), Point3f(-3.4, -2.8, 0))
    mixed = Group(_dc_tile(-6.2, 0.4; color = RED), cloud, _dc_tile(-5.8, 0.4; color = GOLD), image, _dc_tile(-5.4, 0.4))
    # 4 400 curves, more than the arena is born with
    crowd = VGroup((_dc_tile(-6.6 + 0.2 * (k % 66), -3.9 + 0.06 * (k ÷ 66); side = 0.05) for k in 0:1099)...)
    roots = Mobject[tiles, text, wave, zigzag, dashes, halo, ramp, twice, mixed, ball, cube]
    fifth = tiles[5]
    some(range) = [tiles[k] for k in range]                             # as they stand at that moment
    outlined!(letter) = set_stroke!(letter; color = RED, width = 8, opacity = 1)
    grown = copy(crowd[1])
    acts = Pair{String,Function}[
        "the first frame" => () -> nothing,
        "nothing moves" => () -> nothing,
        "one tile turns" => () -> rotate!(tiles[4], 0.3),
        "a stretch of tiles and a lone one move" => () -> foreach(k -> shift!(tiles[k], 0.1 * UP), (2, 3, 4, 9)),
        "the first and the last tile move" => () -> (shift!(tiles[1], 0.1 * UP); shift!(tiles[12], 0.1 * UP)),
        "everything moves" => () -> foreach(m -> shift!(m, 0.05 * RIGHT), roots),
        "a tile changes colour" => () -> set_fill!(tiles[7]; color = RED, opacity = 1),
        "two letters get an outline" => () -> foreach(k -> outlined!(text[k]), (3, 4)),
        "the outlined letters turn" => () -> foreach(k -> rotate!(text[k], 0.2), (3, 4)),
        "one of them loses its outline" => () -> set_stroke!(text[3]; opacity = 0),
        "it turns without it" => () -> rotate!(text[3], 0.5),
        "and gets it back, standing still" => () -> set_stroke!(text[3]; opacity = 1),
        "the zigzag hides its stroke" => () -> set_stroke!(zigzag; width = 0),
        "it bends, hidden" => () -> stretch!(zigzag, 1.4, 1),
        "and shows it again" => () -> set_stroke!(zigzag; width = 14),
        "the tiles lose their fill" => () -> set_fill!(tiles; opacity = 0),
        "and take it back" => () -> set_fill!(tiles; opacity = 0.6),
        "the zigzag grows" => () -> add_line_to!(zigzag, Point3f(-2.2, -1.2, 0)),
        "a tile leaves its group" => () -> remove!(tiles, fifth),
        "it comes back as the last" => () -> add!(tiles, fifth),
        "it goes under its neighbour" => () -> (bring_to_back!(tiles, fifth); shift!(fifth, 0.3 * RIGHT)),
        "another slides over the next" => () -> shift!(tiles[3], 0.3 * RIGHT),
        "a z-index lifts it" => () -> set_z_index!(tiles[3], 1),
        "the tiles are regrouped" => () -> (roots[1] = VGroup(VGroup(some(1:6)...), tiles[8], VGroup(some(9:12)...))),
        "two roots become one" => () -> (popfirst!(roots); roots[1] = VGroup(tiles, text)),
        "the member drawn twice moves" => () -> shift!(b, 0.2 * UP),
        "the shared member's group moves" => () -> shift!(twice, 0.2 * LEFT),
        "the dots and the ball move" => () -> (shift!(cloud, 0.2 * UP); shift!(rotate!(ball, 0.4; axis = RIGHT), 0.2 * UP)),
        "the cube turns" => () -> rotate!(cube, 0.5; axis = UP),
        "the image is written in place" => () -> (image.pixels[1, :, :] .= 0xff),
        "the gradient fades" => () -> set_fill!(ramp; opacity = 0.4),
        "the gradient is painted over" => () -> set_fill!(ramp; color = GREEN, opacity = 1),
        "the wave turns its corners another way" => () -> (set_stroke!(wave; width = 20); set_joint_type!(wave, :bevel)),
        "the camera goes near" => () -> Janim.scale_frame!(cam, 0.5; about = Point3f(-3, 0, 0)),
        "the camera tilts" => () -> reorient!(cam, 20, 40),
        "the camera is itself again" => () -> Janim.reset_camera!(cam),
        "the dashes and the halo leave" => () -> filter!(m -> m !== dashes && m !== halo, roots),
        ("only the ball turns, $k" => () -> rotate!(ball, 0.05; axis = UP) for k in 1:75)...,
        "the dashes are back, moved" => () -> push!(roots, shift!(dashes, 0.3 * DOWN)),
        "and the halo as it was" => () -> push!(roots, halo),
        "a crowd comes: the arena grows" => () -> push!(roots, crowd),
        "the crowd moves" => () -> shift!(crowd, 0.05 * UP),
        "every third of it moves" => () -> foreach(k -> shift!(crowd[k], 0.04 * RIGHT), 1:3:length(crowd)),
        "one of the crowd gains a corner" => () -> insert_n_curves!(crowd[500], 3),
        "the crowd and one more" => () -> add!(crowd, _dc_at!(grown, 6.5, 3.5)),
        "the crowd leaves" => () -> pop!(roots),
        "the tiles move in its place" => () -> shift!(tiles, 0.1 * DOWN),
    ]
    return cam, roots, acts
end

"The frames of the story on one render VM, one per act, with the memory and the batches on or off."
function _dc_play(; cache::Bool, batch::Bool)
    cam, roots, acts = _dc_story()
    rv = Janim.setup_render_vm(_DC_SIZE...)
    Janim._DISABLE_DRAW_CACHE[], Janim._DISABLE_DRAW_BATCH[] = !cache, !batch
    try
        return map(acts) do (name, act)
            act()
            name => render_mobjects(roots, cam; rv)
        end
    finally
        Janim._DISABLE_DRAW_CACHE[] = Janim._DISABLE_DRAW_BATCH[] = false
        Janim.close_render_vm!(rv)
    end
end

"The frames of `other` that are not the reference's, by name."
_dc_differing(reference, other) = [name for ((name, x), (_, y)) in zip(reference, other) if x != y]

@testset "The draw cache and the batches do not show" begin
    frames = _dc_play(cache = true, batch = true)

    @testset "the story draws, and every act of it shows" begin
        # what an act changes has to be seen, or the comparison below proves nothing about it
        @test all(any(!iszero, image) for (_, image) in frames)
        still = [name for ((_, before), (name, after)) in zip(frames, frames[2:end]) if before == after]
        @test still == ["nothing moves", "it bends, hidden"]
    end

    @testset "without the $what" for (what, cache, batch) in
                                     (("cache", false, true), ("batches", true, false), ("cache or batches", false, false))
        @test _dc_differing(frames, _dc_play(; cache, batch)) == String[]
    end

    @testset "drawn again, the same" begin
        @test _dc_differing(frames, _dc_play(cache = true, batch = true)) == String[]
    end
end

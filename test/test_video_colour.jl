# The video's colours: untagged BT.601 by default, BT.709 and tagged with the switch.
#
#   julia --project=. test/test_video_colour.jl
#
# The encoder is handed RGB frames and writes yuv420p (or ProRes 4444 for
# `transparent = true`). It converts with the BT.601 matrix and the file says
# nothing about its colours; a player takes untagged HD video for BT.709 and
# shows other colours than the frames hold. `colorspace = "bt709"`, or
# `JANIM_VIDEO_COLOR=bt709`, converts with the BT.709 matrix and tags the file.
# The default stays "untagged", with the numbers it has always had. The twin of
# Janim.py's tests/test_video_colour.py.

using Janim
using Test

const WIDTH, HEIGHT = 1280, 720                     # HD: where players assume BT.709
const COLOURS = [(0, 255, 0), (252, 98, 85), (200, 40, 40), (88, 196, 221), (128, 128, 128), (255, 255, 255)]

"Two frames with a stripe of each colour, through the encoder as the pipeline feeds it."
function write_stripes(path; transparent = false, extra...)
    Janim._ensure_video!()
    channels = transparent ? 4 : 3
    frame = fill(0xc8, channels, WIDTH, HEIGHT)     # alpha 200 where there is one
    for x in 1:WIDTH
        colour = COLOURS[(x-1) * length(COLOURS) ÷ WIDTH + 1]
        # the pipeline's frames are premultiplied
        frame[1:3, x, :] .= transparent ? round.(UInt8, colour .* (200 / 255)) : UInt8.(colour)
    end
    bufs = [vec(copy(frame)) for _ in 1:2]
    free, filled = Channel{Int}(2), Channel{Int}(2)
    encoder = Base.invokelatest(Janim._spawn_encoder, path, bufs, WIDTH, HEIGHT, free, filled,
                                30, 4, "medium", 1, transparent, values(extra)...)
    foreach(i -> put!(filled, i), 1:2)
    close(filled)
    @test fetch(encoder) == 2
    return path
end

"What ffprobe says of the colours: matrix, primaries, transfer, range."
function tags(path)
    out = read(`$(Janim.FFMPEG_jll.ffprobe()) -v error -select_streams v -show_entries stream=color_space,color_primaries,color_transfer,color_range -of default=nw=1 $path`, String)
    said = Dict(Pair(split(line, '=')...) for line in split(strip(out), '\n'))
    return Tuple(get(said, key, "unknown") for key in ("color_space", "color_primaries", "color_transfer", "color_range"))
end

"The middle of each stripe as a player that takes the video for `matrix` shows it."
function shown(path, matrix; alpha = false)
    n = alpha ? 4 : 3
    raw = read(`$(Janim.FFMPEG_jll.ffmpeg()) -v error -i $path -vf scale=in_color_matrix=$matrix:flags=accurate_rnd+full_chroma_int -frames:v 1 -f rawvideo -pix_fmt $(alpha ? "rgba" : "rgb24") -`)
    image = reshape(raw, n, WIDTH, HEIGHT)
    return [Int.(image[:, round(Int, (k - 0.5) * WIDTH / length(COLOURS)), HEIGHT÷2]) for k in eachindex(COLOURS)]
end
off(seen, colours) = maximum(maximum(abs, s[1:3] .- c) for (s, c) in zip(seen, colours))

construct(scene) = (add!(scene, set_fill!(Square(); color = GREEN, opacity = 1)); wait!(scene, 0.3))

@testset "the colours of a video" begin

mktempdir() do folder
    file(name) = joinpath(folder, name)

    @testset "the default is the video of always: untagged BT.601" begin
        # what a player shows of it: the colours of COLOURS, shifted
        today = [(0, 216, 0), (255, 112, 81), (213, 55, 37), (79, 187, 224), (128, 128, 128), (255, 255, 255)]
        for (name, transparent) in (("a.mp4", false), ("a.mov", true))
            path = write_stripes(file(name); transparent)
            @test tags(path)[1:3] == ("unknown", "unknown", "unknown")
            @test off(shown(path, "bt601"), COLOURS) <= 2
            @test off(shown(path, "bt709"), today) <= 2
        end
    end

    @testset "bt709 shows the colours drawn" begin
        for (name, transparent) in (("b.mp4", false), ("b.mov", true))
            path = write_stripes(file(name); transparent, colorspace = "bt709")
            @test tags(path) == ("bt709", "bt709", "bt709", "tv")
            seen = shown(path, "bt709"; alpha = transparent)
            @test off(seen, COLOURS) <= 2
            transparent && @test all(s -> abs(s[4] - 200) <= 1, seen)
        end
    end

    @testset "the switch" begin
        space(value, asked...) = withenv(() -> Janim._video_colorspace(asked...), "JANIM_VIDEO_COLOR" => value)
        @test space(nothing) == space("") == space("untagged") == "untagged"
        @test space("bt709") == "bt709" && space("bt709", "untagged") == "untagged"     # the argument wins
        @test space(nothing, "bt709") == "bt709"
        for wrong in (() -> space("rec2020"), () -> space(nothing, "BT.709"))
            @test_throws "must be untagged or bt709" wrong()
        end
    end

    @testset "a scene reads the switch, and its frames do not change (GPU)" begin
        seen = Dict{Any,Vector{UInt64}}()
        for (value, matrix) in ((nothing, "unknown"), ("bt709", "bt709")), name in ("c.mp4", "c.mov")
            hashes = UInt64[]
            Janim._FRAME_TAP[] = (_, bytes) -> push!(hashes, hash(bytes))
            try
                withenv("JANIM_VIDEO_COLOR" => value) do
                    Scene(construct; output = file(name), resolution = (320, 180), fps = 10,
                          transparent = endswith(name, ".mov"), progress = false)
                end
            finally
                Janim._FRAME_TAP[] = nothing
            end
            @test tags(file(name))[1:3] == (matrix, matrix, matrix)
            @test length(hashes) == 3 && get!(seen, name, hashes) == hashes
        end
        withenv("JANIM_VIDEO_COLOR" => "rec2020") do
            @test_throws "rec2020" Scene(construct; output = file("d.mp4"), resolution = (320, 180), fps = 10, progress = false)
        end
    end

    @testset "the CLI's render takes the variable of its shell to the daemon" begin
        scene = file("scene.jl")
        write(scene, "using Janim\nconstruct(scene) = (add!(scene, Square()); wait!(scene, 0.3))\n")
        # what the client sends: the request line of a real `janim render`, to a socket that answers OK
        if Sys.which("bash") !== nothing
            server = Janim.Sockets.listen(Janim.Sockets.localhost, 0)
            port = Int(last(Janim.Sockets.getsockname(server)))
            function request(value)
                lines = Channel{String}(1)
                @async begin
                    sock = Janim.Sockets.accept(server)
                    put!(lines, readline(sock))
                    println(sock, "OK a.mp4")
                    close(sock)
                end
                cli = joinpath(pkgdir(Janim), "bin", "janim")
                run(pipeline(addenv(`bash $cli render $scene -o $(file("e.mp4")) --only-cli`,
                                    "JANIM_PORT" => port, "JANIM_VIDEO_COLOR" => value); stdout = devnull, stderr = devnull, stdin = devnull))
                return split(take!(lines))
            end
            @test last(request("bt709")) == "bt709" && last(request(nothing)) == "-"
            @test length(request("bt709")) == length(request(nothing)) == 14
            close(server)
        end
        # what the daemon does with it (GPU)
        for (own, asked, matrix) in ((nothing, "bt709", "bt709"), (nothing, "-", "unknown"), ("bt709", "-", "bt709"), ("bt709", "untagged", "unknown"))
            withenv("JANIM_VIDEO_COLOR" => own) do
                reply = Janim._serve("mp4 $scene $(file("e.mp4")) 10 320x180 1 - - - - false false 0 $asked")
                @test startswith(reply, "OK") && tags(file("e.mp4"))[1] == matrix
                @test get(ENV, "JANIM_VIDEO_COLOR", nothing) == own
            end
        end
    end
end

end

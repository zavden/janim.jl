# test/frame_hashes.jl says whether a change moved a frame, so what it says is
# tested: two folders of made-up seals, compared as `compare` does from the
# shell, by the exit code and the line it prints for each scene. Nothing is
# drawn, except the last testset, which seals one example.

using Janim
using Test

isdefined(@__MODULE__, :FrameHashes) || include("frame_hashes.jl")

"A made-up seal: name => hashes, and the route that drew it."
function _fh_seal(folder, scenes; driver = "# driver: radv · vulkan · Mesa 26.2.8", size = "640x360")
    mkpath(folder)
    write(joinpath(folder, "driver.txt"),
          "$driver\n# julia: 1.12.6, 1 thread(s)\n# git: $(basename(folder))\n# size: $size @ 10 fps\n")
    write(joinpath(folder, "summary.tsv"), "this file is not a scene\n")
    for (name, hashes) in scenes
        write(joinpath(folder, name * ".tsv"), join("$(k - 1)\t$h\n" for (k, h) in enumerate(hashes)))
    end
    return folder
end

"The exit code and the lines `compare` prints."
function _fh_compare(before, after, only...)
    io = IOBuffer()
    code = FrameHashes.compare([before, after, (x for s in only for x in ("--only", s))...]; io)
    return code, split(chomp(String(take!(io))), '\n')
end

@testset "Two seals compared" begin
    mktempdir() do root
        seal(name, scenes; kw...) = _fh_seal(joinpath(root, name), scenes; kw...)
        base = seal("base", ["demo__01_a__construct" => ["aa", "bb", "cc"], "gallery__02_b__construct" => ["dd"]])

        code, lines = _fh_compare(base, base)
        @test code == 0
        @test lines == ["SAME     demo__01_a__construct  3", "SAME     gallery__02_b__construct  1",
                        "same 2  differ 0  missing 0  total 2  frames 4"]

        moved = seal("moved", ["demo__01_a__construct" => ["aa", "xx", "yy"], "gallery__02_b__construct" => ["dd"]])
        code, lines = _fh_compare(base, moved)
        @test code == 1
        @test lines[1] == "DIFFER   demo__01_a__construct  2/3 (first frame 1)"

        # a video one frame short, a scene that failed on one side, a scene that drew nothing on both
        short = seal("short", ["demo__01_a__construct" => ["aa", "bb"], "gallery__02_b__construct" => ["dd"]])
        @test _fh_compare(base, short)[1] == 1
        @test _fh_compare(base, short)[2][1] == "DIFFER   demo__01_a__construct  1/3 (first frame 2)"
        lost = seal("lost", ["demo__01_a__construct" => ["aa", "bb", "cc"]])
        @test _fh_compare(base, lost)[1] == 1
        @test _fh_compare(base, lost)[2][2] == "MISSING  gallery__02_b__construct  (only in before)"
        @test _fh_compare(lost, base)[2][2] == "MISSING  gallery__02_b__construct  (only in after)"
        empty = seal("empty", ["demo__01_a__construct" => String[]])
        @test _fh_compare(empty, empty)[1] == 1

        # part of a seal, by path
        @test _fh_compare(base, lost, "demo/")[1] == 0
        @test _fh_compare(base, moved, "gallery/")[1] == 0
        @test _fh_compare(base, moved, "gallery/", "demo/01")[1] == 1
        @test _fh_compare(base, base, "no such scene")[1] == 1

        # another route or another size is not a comparison
        cpu = seal("cpu", ["demo__01_a__construct" => ["aa", "bb", "cc"]];
                   driver = "# driver: llvmpipe · vulkan · Mesa 26.2.8 (LLVM 23.1.5)")
        @test _fh_compare(base, cpu)[1] == 2
        @test startswith(only(_fh_compare(base, cpu)[2]), "REFUSED")
        @test _fh_compare(base, seal("large", ["demo__01_a__construct" => ["aa"]]; size = "1280x720"))[1] == 2

        # the other library names the scene after its class: paired by file, and by place in it
        ours = seal("jl", ["scenes__08_c__construct_a" => ["11"], "scenes__08_c__construct_b" => ["22"]])
        python = seal("py", ["scenes__08_c__First" => ["11"], "scenes__08_c__Second" => ["99"]])
        code, lines = _fh_compare(ours, python)
        @test code == 1
        @test lines[1:2] == ["SAME     scenes__08_c  1", "DIFFER   scenes__08_c#2  1/1 (first frame 0)"]
    end
end

@testset "An example sealed (GPU)" begin
    # both the numbering and the names of the files, and that a part added later stays with the rest
    mktempdir() do folder
        redirect_stdout(devnull) do
            for part in ("gallery/01", "gallery/03")
                FrameHashes.seal([folder, "--only", part, "--size", "128x72", "--fps", "2"])
            end
        end
        names = filter(endswith(".tsv"), readdir(folder))
        @test names == ["gallery__01_square_to_circle__construct.tsv", "gallery__03_updaters__construct.tsv", "summary.tsv"]
        rows = [split(line, '\t') for line in eachline(joinpath(folder, names[1]))]
        @test parse.(Int, first.(rows)) == 0:length(rows)-1
        @test all(row -> occursin(r"^[0-9a-f]{64}$", row[2]), rows)
        @test length(unique(last.(rows))) > 1
        @test length(readlines(joinpath(folder, "summary.tsv"))) == 2
        @test startswith(first(eachline(joinpath(folder, "driver.txt"))), "# driver:")
        @test FrameHashes.compare([folder, folder]; io = devnull) == 0
        @test_throws ErrorException FrameHashes.seal([folder, "--size", "64x36"])       # another size in the same folder
    end
end

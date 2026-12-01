ids = [parse(Int, line) for line in eachline(joinpath(@__DIR__, "data", "01_data.txt")) if !isempty(strip(line))]

counts = Dict{Int,Int}()
for id in ids
    counts[id] = get(counts, id, 0) + 1
end

favourites = sort(collect(counts), by = p -> (-p[2], p[1]))[1:3]

result = prod(first, favourites)
println(result)

least_common = sort(collect(counts), by = p -> (p[2], p[1]))[1:3]

second_result = prod(first, least_common)
println(second_result)

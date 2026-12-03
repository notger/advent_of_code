lines = readlines(joinpath(@__DIR__, "data", "03.txt"))

points = Set{Tuple{Int,Int}}()
columns_by_row = Dict{Int,Vector{Int}}()
rows_by_column = Dict{Int,Vector{Int}}()

for (x, line) in enumerate(lines)
    for (y, char) in enumerate(line)
        if char == '#'
            push!(points, (x, y))
            push!(get!(columns_by_row, x, Int[]), y)
            push!(get!(rows_by_column, y, Int[]), x)
        end
    end
end

bitmasks = [BitSet(get(columns_by_row, l, Int[])) for l in 1:length(lines)]

# Search for all possible rectangles:
function count_rectangles(bitmasks)
    rectangles_found = 0
    for i in 1:length(bitmasks), j in i + 1:length(bitmasks)
        m = length(bitmasks[i] ∩ bitmasks[j])
        rectangles_found += m * (m - 1) ÷ 2
    end
    return rectangles_found
end

# Search for all possible squares:
function count_squares(bitmasks)
    squares_found = 0

    for i in 1:length(bitmasks), j in i + 1:length(bitmasks)
        # Generate the potential side length of the square we are looking for:
        d = j - i

        # Generate the set of indices, where the two lines are aligned, i.e. both lines have a value:
        shared_indices = bitmasks[i] ∩ bitmasks[j]

        # For each index in the shared_indices, we are now checking whether the one with the expected exists as well:
        for a in shared_indices
            if a + d in shared_indices
                squares_found += 1
            end
        end
    end

    return squares_found
end

println("Squares found:", count_squares(bitmasks))
println("Rectangles found: ", count_rectangles(bitmasks))

# Tackling part 2 requires a different solution, as bitmasks won't work any longer.
# Instead we are going to check for each pair of points P1 and P2 whether their diference
# vector d can be used to find points P3 and P4 such that P3 = P2 + d*-90 and P4 = P1 + d*-90.
# d*-90 here is the distance vector rotated by -90 degrees, i.e. if d = (dx, dy), then d*-90 = (-dy, dx)
function count_rotated_squares(all_points::Set{Tuple{Int, Int}})
    points = copy(all_points)
    squares = Set()
    # Loop until we are out of points to check:
    while length(points) > 1
        p1 = pop!(points)

        for p2 in points
            d = (p2[1] - p1[1], p2[2] - p1[2])
            dr = (-d[2], d[1])

            p4 = (p1[1] + dr[1], p1[2] + dr[2])
            p3 = (p2[1] + dr[1], p2[2] + dr[2])

            if (p3 in all_points) && (p4 in all_points)
                push!(squares, Tuple(sort([p1, p2, p3, p4])))
            end
        end
    end
    return length(squares)
end

println("Number of rotated squares:", count_rotated_squares(points))

const pos_vals = Dict('r' => 1, 'o' => 2, 'y' => 3, 'g' => 4, 'b' => 5, 'v' => 6)

function get_distance(cur::Char, nxt::Char)
    distance = pos_vals[nxt] - pos_vals[cur]
    return distance > 0 ? distance : distance + 6
end

function total_distance(sequence::AbstractString)
    cur = 'r'
    total = 0
    for nxt in sequence
        total += get_distance(cur, nxt)
        cur = nxt
    end
    return total
end

@assert total_distance("roygbv") == 11
@assert total_distance("vbgyor") == 30
@assert total_distance("vvvvvv") == 35

input = strip(read(joinpath(@__DIR__, "data", "02.txt"), String))
println(total_distance(input))

# Warning: This solution is not general. It makes use of the fact that we know the ideal ordering
# beforehand and that for a large sequence, we can assume that nearly all letters are there. It's a hack.
unique_letters = length(Set(input))
println(length(input) * 6 - unique_letters)

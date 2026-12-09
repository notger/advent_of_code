
function solve_part1(seed, start, pw_length)
    k = 1
    word = seed[:]
    while length(word) <= start + pw_length + 1
        word *= reverse(word[k:k + k - 1])
        k += 1
    end
    return word[start: start + pw_length - 1]
end

# Find the first repeated sequence in longer sequence.
# I.e. find X such that S = X + X + R with R being an arbitrary rest.
function find_subsequence_length(word, min_L)
    for x in range(min_L, length(word) ÷ 2)
        if word[1:x] == word[x+1:2*x]
            return x
        end
    end
    return -1
end

# Define a function which calculates the total length of the sequence after k steps:
function L(k, L0)
    return L0 + k * (k + 1) ÷ 2
end

# Define the inverse of L for a given target length L1:
function L_inv(L0, L1)
    return Int(ceil(-1/2 + sqrt(0.25 + 2 * (L1 - L0))))
end

#=
    Part 2 asks for the password in a considerably longer sequence, with a huge offset.
    We want to solve it like this:
        - Until we hit an index below the initial length of the sequence, 
          i.e. an index where we can directly read off the value, we do the following ...
        - Determine the minimum number of steps needed to create a sequence which is at least as long as the requested index position.
        - Determine the index in the array where this value came from before it was appended:
            - Given step k and L(k), then the last k entries have been copied from x[k:2*k-1].
            - This means any given entry with index z = L(k) - y has previously been sitting a x[k + y].
        - Now, we again determine the minimum number of steps needed to have created the now much shorter sequence, 
          in which at least k + y elements exist. Say that number of steps becomes the new k at this point.
        - We then again determine the index in the array where this value came from before it was appended, see above.
    We repeat this process for every single letter in the password, until we have a mapping for all of them.
=#
function solve_part2(seed, start, pw_length)
    password = []
    L0 = length(seed)

    # For every letter we need to find, defined by their offset ...
    for offset in 1:pw_length
        x = start + offset - 1

        # We check until the target index is within the initial sequence:
        while x > L0
            k = L_inv(L0, x)
            L1 = L(k, L0)
            y = L1 - x
            x = k + y
        end

        push!(password, seed[x])

    end
    return join(password)
end


function main()
    inp = readlines(joinpath(@__DIR__, "data", "08.txt"))
    seed = strip(split(inp[1], ":")[2])
    start = parse(Int, split(inp[2], ":")[2])
    pw_length = parse(Int, split(inp[3], ":")[2])

    println("Part 1: ", solve_part1(seed, start, pw_length))

    println("Part 2: ", solve_part2(seed, start + 100000000000000, pw_length))
end

main()

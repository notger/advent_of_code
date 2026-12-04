barcodes = readlines(joinpath(@__DIR__, "data", "04.txt"))

# Part 1
# For any barcode B, going from 1 to L = length(B), cut up B into pieces C of length L and then check for each position x in each piece C, whether they have the same letters.
#= 
We encounter the following cases:
1. In position x, there are only "?".
2. In position x, there are all the same letters.
3. In position x, there are all the same letters but also at least one "?".
4. In position x, there are differing letters.

These cases mean:
1. Any letter here is eligible for x.
2. Nothing to do.
3. The letter which is present in the pieces has to fill in the "?".
4. We have a contradiction.

In cases 1 to 3, we continue to the next position x + 1 and if that is greater than L, we stop and have found a candidate.

In case 4, we have found no candidate and continue to the next iteration, checking a longer sequence.
 =#

test_cases_part1 = [
    # Examples from the puzzle statement
    ("rgbrgbrgbr", 3),
    ("?rv", 2),
    ("o??v???y", 5),
    ("??bg?v??", 4),
    ("??b?????", 1),
    ("???", 1),
    # Only one known colour -> a single instruction suffices
    ("r", 1),
    ("?", 1),
    ("rr", 1),
    ("rr?", 1),
    ("r?r?", 1),
    ("??r??", 1),
    # Two known colours
    ("rg", 2),
    ("rgrg", 2),
    ("??rg??", 2),
    # A gap of "?" must not hide a conflict: r and g sit in the same residue
    # class for k = 2, so the answer is 3, not 2 (and definitely not 1).
    ("r?g", 3),
    ("?r?g?", 3),
    ("r?v?g?", 3),
    # Three known colours
    ("rgb", 3),
    ("rgbrg", 3),
    ("rgb???", 3),
    ("??r???g", 3),
    # Four or more known colours
    ("rgby", 4),
    ("rgby??", 4),
    ("rgby???", 4),
    ("roygbv", 6),
]

function smallest_subsequence(barcode::String)
    # Checks the barcode and returns the length of the smallest possible sequence to replicate the barcode.
    for k in 1:length(barcode)
        # Maximum number of distinct known letters in any residue class mod k.
        max_distinct = 0
        for i in 1:k
            # Collect all known letters of this residue class, ignoring "?".
            found = Set{Char}()
            x = i
            while x <= length(barcode)
                if barcode[x] != '?'
                    push!(found, barcode[x])
                end

                x += k
            end
            max_distinct = max(max_distinct, length(found))

            # Early breaking to save some time:
            # If we already found two different letters in our test, we are in case 4,
            # so it makes no sense to check the rest of the sequence.
            if max_distinct > 1
                break
            end
        end

        # No residue class may contain two different known letters.
        if max_distinct <= 1
            return k
        end
    end

    return length(barcode)
end

function run_tests_part1(test_cases)
    failures = 0
    for (input, expected) in test_cases
        got = smallest_subsequence(input)
        if got != expected
            failures += 1
            println("FAIL ", repr(input), " expected=", expected, " got=", got)
        end
    end

    if failures == 0
        println("All ", length(test_cases), " test cases passed.")
    else
        println(failures, " of ", length(test_cases), " test cases failed.")
    end

    return failures
end

function main(test_cases_part1, barcodes)
    failures = run_tests_part1(test_cases_part1)
    failures == 0 || error("test cases failed")

    res = 0
    for barcode in barcodes
        res += smallest_subsequence(barcode)
    end

    println("Part 1:", res)

    # For part 2, we will have to create one huge barcode out of all the barcodes, which we then test:
    println("Part 2:", smallest_subsequence(join(barcodes)))

end

main(test_cases_part1, barcodes)
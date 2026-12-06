#
# Day 5: Rhythmic Factory
#
# Part 1: every number that can be shown on the fancy microwave screen after at
#         most three button presses, starting from 0. The buttons are:
#
#   [A]      append the digit A (0 is replaced by A instead)
#   [*A]     multiply by A
#   [/A]     divide by A, rounding down
#   [A->B]   replace all occurrences of the digit A by the digit B
#   [oct]    show the octal representation of the value
#   [bksp]   remove the rightmost digit (0 if only one digit was shown)
#
# Part 2: the same, but with any number of button presses and a screen that can
#         only show four digits. A button that would push the value beyond four
#         digits does nothing.
#

struct Button
    kind::Symbol  # :digit, :mul, :div, :replace, :oct, :bksp
    a::Int       # digit to append / factor / divisor / digit to replace
    b::Int       # replacement digit for :replace
end

function parse_buttons(spec::AbstractString)
    buttons = Button[]
    for m in eachmatch(r"\[([^\]]+)\]", spec)
        body = m.captures[1]
        if body == "bksp"
            push!(buttons, Button(:bksp, 0, 0))
        elseif body == "oct"
            push!(buttons, Button(:oct, 0, 0))
        elseif occursin("->", body)
            a, b = split(body, "->")
            push!(buttons, Button(:replace, parse(Int, a), parse(Int, b)))
        elseif startswith(body, "*")
            push!(buttons, Button(:mul, parse(Int, body[2:end]), 0))
        elseif startswith(body, "/")
            push!(buttons, Button(:div, parse(Int, body[2:end]), 0))
        else
            push!(buttons, Button(:digit, parse(Int, body), 0))
        end
    end
    return buttons
end

function press(button::Button, value::Int)
    if button.kind === :digit
        # Appending to 0 replaces the 0, appending otherwise extends the number.
        return value == 0 ? button.a : 10 * value + button.a
    elseif button.kind === :mul
        return value * button.a
    elseif button.kind === :div
        return fld(value, button.a)
    elseif button.kind === :replace
        return parse(Int, replace(string(value), string(button.a) => string(button.b)))
    elseif button.kind === :oct
        return parse(Int, string(value; base = 8))
    else # :bksp
        return value < 10 ? 0 : fld(value, 10)
    end
end

# Part 1: breadth-first search over the reachable screen values. The frontier
# holds all values reachable with exactly `depth` presses, so values that are
# reachable via several path lengths are still expanded at every depth.
function reachable_values(buttons::Vector{Button}, max_presses::Int)
    seen = Set{Int}()
    frontier = Set{Int}([0])
    for _ in 0:max_presses
        union!(seen, frontier)
        next_frontier = Set{Int}()
        for value in frontier, button in buttons
            push!(next_frontier, press(button, value))
        end
        frontier = next_frontier
    end
    return seen
end

# Part 2: the screen only shows four digits, so values are capped at 9999 and a
# button press that would exceed that is a no-op. The state space is finite,
# so a plain worklist search with a visited set finds all reachable values.
function reachable_values_capped(buttons::Vector{Button}, max_value::Int)
    seen = Set{Int}([0])
    frontier = [0]
    while !isempty(frontier)
        next_frontier = Int[]
        for value in frontier, button in buttons
            new_value = press(button, value)
            new_value > max_value && continue  # the button does nothing
            if !(new_value in seen)
                push!(seen, new_value)
                push!(next_frontier, new_value)
            end
        end
        frontier = next_frontier
    end
    return seen
end

# Example from the puzzle statement.
example_buttons = parse_buttons("[9] [*9] [/2] [1->9] [oct] [bksp]")
@assert sum(reachable_values(example_buttons, 3)) == 4268
@assert sum(reachable_values_capped(example_buttons, 9999)) == 35332647

input = strip(read(joinpath(@__DIR__, "data", "05.txt"), String))
buttons = parse_buttons(input)

part1_values = reachable_values(buttons, 3)
println("Buttons:  ", input)
println("Reachable: ", length(part1_values), " distinct values (at most three presses)")
println("Part 1:   ", sum(part1_values))

part2_values = reachable_values_capped(buttons, 9999)
println("Reachable: ", length(part2_values), " distinct values (four digit screen)")
println("Part 2:   ", sum(part2_values))

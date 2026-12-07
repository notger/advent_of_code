#
# Day 7: Lava Flows
#
# Every line of the input describes one location, in one of three ways:
#
#   "X is at 123,456"        ->  the location has absolute coordinates
#   "Y is -2,+8 from X"      ->  the location is an offset away from another one
#   "Z is between X and Y"   ->  the location is the midpoint of two others
#
# The SHOVEL is what the puzzle asks for, and it is easy: follow the chain of
# instructions back until every reference has been resolved.
#
# X is harder.  Its chain runs into locations that are never given a position
# of their own -- they only ever show up as a reference -- so plain propagation
# stalls.  (About a third of the file consists of such dead ends.)  X is still
# pinned down, though, because the dead ends cancel each other out: "TKRRD" and
# "PF" share an offset from "KMJ", and "BR" can be reached from "BWQR" without
# ever needing the positions of "N" and "HMVF".  Finding that cancellation
# means solving the whole system rather than following one chain.
#
# The way out is that all three instruction forms are *linear* in the unknown
# coordinates:
#
#   "X is at a,b"         ->  1*x_X                    = a
#   "Y is +dx,+dy from X" ->  1*x_Y - 1*x_X            = dx
#   "Z is between X and Y" ->  2*x_Z - 1*x_X - 1*x_Y    = 0
#
# (and the same again for the y coordinates).  So the whole file is a linear
# system over the location names, and the answer to any question about a
# location is found by solving that system.
#
# The system is not fully determined -- some locations really are free -- so we
# solve it in a way that keeps track of *which* locations are pinned down and
# which are not.  Every location's coordinates come out as an affine expression
# in the still-free parameters; a location whose expression has no free
# parameters left is uniquely determined.
#
# Run with:  julia --project=. 07_lava_flows.jl
#

using Printf

const RE_AT = r"^([A-Z]+) is at (-?\d+),(-?\d+)$"
const RE_FROM = r"^([A-Z]+) is ([+-]?\d+),([+-]?\d+) from ([A-Z]+)$"
const RE_BETWEEN = r"^([A-Z]+) is between ([A-Z]+) and ([A-Z]+)$"

"""
One instruction from the input file.
"""
struct Instruction
    name::String     # the location being described
    kind::Symbol     # :at, :from or :between
    dx::Int          # absolute x (:at) or the offset x (:from)
    dy::Int          # absolute y (:at) or the offset y (:from)
    a::String        # the first referenced location
    b::String        # the second referenced location (:between)
end

"""
Parse a single input line into an `Instruction`.
"""
function parse_line(line::AbstractString)
    m = match(RE_AT, line)
    m === nothing || return Instruction(m[1], :at, parse(Int, m[2]), parse(Int, m[3]), "", "")

    m = match(RE_FROM, line)
    m === nothing || return Instruction(m[1], :from, parse(Int, m[2]), parse(Int, m[3]), m[4], "")

    m = match(RE_BETWEEN, line)
    m === nothing || return Instruction(m[1], :between, 0, 0, m[2], m[3])

    error("cannot parse instruction: $line")
end

"""
One linear equation: the sum of `coeff * location` equals `rhs`.
"""
struct Equation
    coeff::Dict{String,Rational{BigInt}}
    rhs::Rational{BigInt}
end

"""
Turn the instructions into the linear system for one axis (`:x` or `:y`).
"""
function build_system(instructions::Vector{Instruction}, axis::Symbol)
    equations = Equation[]
    for i in instructions
        coeff = Dict{String,Rational{BigInt}}()
        rhs = Rational{BigInt}(0)
        if i.kind === :at
            coeff[i.name] = 1
            rhs = axis === :x ? i.dx : i.dy
        elseif i.kind === :from
            coeff[i.name] = 1
            coeff[i.a] = get(coeff, i.a, Rational{BigInt}(0)) - 1
            rhs = axis === :x ? i.dx : i.dy
        else
            coeff[i.name] = 2
            coeff[i.a] = get(coeff, i.a, Rational{BigInt}(0)) - 1
            coeff[i.b] = get(coeff, i.b, Rational{BigInt}(0)) - 1
        end
        push!(equations, Equation(coeff, rhs))
    end
    equations
end

"""
An affine expression: `constant + sum(coeff * free parameter)`.

A location whose expression has no free parameters left is uniquely determined;
one that still carries some can be anywhere.
"""
struct Affine
    constant::Rational{BigInt}
    terms::Dict{String,Rational{BigInt}}
end

"""
Combine `weight * other` into `constant` and `terms`.
"""
function combine(constant::Rational{BigInt}, terms::Dict{String,Rational{BigInt}},
                 weight::Rational{BigInt}, other::Affine)
    constant += weight * other.constant
    for (k, v) in other.terms
        terms[k] = get(terms, k, Rational{BigInt}(0)) + weight * v
    end
    for (k, v) in collect(terms)
        v == 0 && delete!(terms, k)
    end
    constant, terms
end

"""
Solve the system for one axis.

Returns a dictionary mapping every location to its `Affine` expression.
"""
function solve_axis(instructions::Vector{Instruction}, axis::Symbol)
    equations = build_system(instructions, axis)

    # --- peeling ---------------------------------------------------------
    # A location that occurs in exactly one equation can be solved for, and
    # the equation then drops out: it constrains nothing else, because the
    # location could always absorb the difference.
    peeled = Dict{String,Affine}()
    order = String[]
    while true
        counts = Dict{String,Int}()
        for e in equations, v in keys(e.coeff)
            counts[v] = get(counts, v, 0) + 1
        end
        var = ""
        for v in sort(collect(keys(counts)))
            if counts[v] == 1
                var = v
                break
            end
        end
        isempty(var) && break

        index = findfirst(e -> haskey(e.coeff, var), equations)
        e = equations[index]
        cv = e.coeff[var]
        rest = copy(e.coeff)
        delete!(rest, var)
        # var = (rhs - sum(rest)) / cv
        terms = Dict{String,Rational{BigInt}}(w => -c / cv for (w, c) in rest)
        peeled[var] = Affine(e.rhs / cv, terms)
        push!(order, var)
        deleteat!(equations, index)
    end

    # --- the leftover core -----------------------------------------------
    # Every location in these equations occurs at least twice, so they have to
    # be solved simultaneously.
    core = sort(unique(v for e in equations for v in keys(e.coeff)))
    position = Dict(v => k for (k, v) in enumerate(core))
    forms = Dict{String,Affine}()

    if !isempty(equations)
        n = length(core)
        m = length(equations)
        A = zeros(Rational{BigInt}, m, n)
        b = zeros(Rational{BigInt}, m)
        for (r, e) in enumerate(equations)
            b[r] = e.rhs
            for (v, c) in e.coeff
                A[r, position[v]] = c
            end
        end

        # exact Gauss-Jordan elimination: pivot columns are the determined
        # locations, the remaining columns are the free ones
        pivots = Int[]
        r = 1
        for c in 1:n
            p = 0
            for i in r:m
                if A[i, c] != 0
                    p = i
                    break
                end
            end
            p == 0 && continue
            if r != p
                A[r, :], A[p, :] = A[p, :], A[r, :]
                b[r], b[p] = b[p], b[r]
            end
            pivot = A[r, c]
            for i in 1:m
                i == r && continue
                f = A[i, c] / pivot
                f == 0 && continue
                for j in c:n
                    A[i, j] -= f * A[r, j]
                end
                b[i] -= f * b[r]
            end
            push!(pivots, c)
            r += 1
            r > m && break
        end
        # rows that lost all their coefficients must be consistent
        for i in r:m
            if all(iszero, A[i, :])
                b[i] == 0 || error("the instructions contradict each other")
            end
        end

        free = [c for c in 1:n if !(c in pivots)]
        for (k, c) in enumerate(pivots)
            constant = b[k]
            terms = Dict{String,Rational{BigInt}}()
            for j in free
                A[k, j] == 0 && continue
                terms[core[j]] = get(terms, core[j], Rational{BigInt}(0)) - A[k, j]
            end
            forms[core[c]] = Affine(constant, terms)
        end
    end

    # --- resolve the peeled locations ------------------------------------
    # A peeled location was expressed in terms of the locations that were
    # still around at the time, so we resolve those recursively.  A location
    # that is never mentioned in any equation is a free parameter.
    resolved = Dict{String,Affine}()
    function resolve(name::String)
        haskey(resolved, name) && return resolved[name]
        if haskey(peeled, name)
            form = peeled[name]
            constant = form.constant
            terms = Dict{String,Rational{BigInt}}()
            for (w, c) in form.terms
                constant, terms = combine(constant, terms, c, resolve(w))
            end
            resolved[name] = Affine(constant, terms)
        elseif haskey(forms, name)
            resolved[name] = forms[name]
        else
            resolved[name] = Affine(Rational{BigInt}(0),
                                    Dict{String,Rational{BigInt}}(name => 1))
        end
        resolved[name]
    end
    for name in order
        resolve(name)
    end
    for name in core
        resolve(name)
    end
    resolved
end

"""
Solve both axes and report the coordinates of the locations we care about.
"""
function main()
    input = read(joinpath(@__DIR__, "data", "07.txt"), String)
    instructions = [parse_line(line) for line in split(input, '\n') if !isempty(strip(line))]

    forms_x = solve_axis(instructions, :x)
    forms_y = solve_axis(instructions, :y)

    free = count(f -> !isempty(f.terms), values(forms_x))
    @printf("%d instructions, %d locations, %d of them free\n",
            length(instructions), length(forms_x), free)

    # self check: the coordinates we computed must satisfy every instruction
    violations = 0
    for i in instructions
        px = forms_x[i.name].constant
        py = forms_y[i.name].constant
        ok = if i.kind === :at
            (px == i.dx && py == i.dy)
        elseif i.kind === :from
            (px == forms_x[i.a].constant + i.dx && py == forms_y[i.a].constant + i.dy)
        else
            (2 * px == forms_x[i.a].constant + forms_x[i.b].constant &&
             2 * py == forms_y[i.a].constant + forms_y[i.b].constant)
        end
        ok || (violations += 1)
    end
    @assert violations == 0 "$violations instructions are not satisfied by the solution"

    for name in ("SHOVEL", "X")
        fx = get(forms_x, name, nothing)
        fy = get(forms_y, name, nothing)
        fx === nothing && error("the location $name does not appear in the instructions")
        if !isempty(fx.terms) || !isempty(fy.terms)
            error("$name is not uniquely determined: it still depends on free locations")
        end
        @assert isinteger(fx.constant) && isinteger(fy.constant) "$name is not on integer coordinates"
        @printf("%-8s is at %d,%d\n", name, Int(fx.constant), Int(fy.constant))
    end
end

main()

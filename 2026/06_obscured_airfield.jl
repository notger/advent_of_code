#
# Day 6: Obscured Airfield
#
# Part 1: the data file holds a partial (and therefore "obscured") definition
#         of a graph. Every line has the shape
#
#           <node>-<node>[,<node>...]
#
#         The node in front of the dash is connected to every node behind it,
#         but the list behind the dash is *not* complete: a node can be missing
#         neighbours which are only mentioned on the line of one of its own
#         neighbours.
#
#         To recover the complete definition we treat every mentioned pair as
#         an edge and collect, for every node, all nodes it is connected to:
#
#           1 - 2, 3
#           2 - 3, 4
#           5 - 1, 3
#
#         results in
#
#           1 => [2, 3, 5]   (2 and 3 from its own line, 5 from the line of 5)
#
#         The outcome is a dictionary mapping every node to the sorted list of
#         all of its adjacent nodes.
#
# Part 2: the completed graph is converted into a `Graphs.SimpleGraph` so that
#         the graph algorithms of Graphs.jl (the Julia counterpart of
#         NetworkX) can be used on it. The nodes are then classified by their
#         (recovered) degree:
#
#           degree 2 -> corner node
#           degree 3 -> edge node
#           degree 4 -> inner node
#
#         and we look for the inner node that has the same minimal distance to
#         all four corner nodes.
#
# Requires Graphs.jl (see Project.toml next to this file):
#   julia --project=. -e 'using Pkg; Pkg.instantiate()'
#   julia --project=. 06_obscured_airfield.jl
#

using Graphs

# Degrees that define the three kinds of nodes.
const CORNER_DEGREE = 2
const EDGE_DEGREE = 3
const INNER_DEGREE = 4

"""
    parse_line(line) -> (source, targets)

Parse one line of the input file. The node in front of the dash is the
`source`, the comma separated nodes behind it are its `targets`.
"""
function parse_line(line::AbstractString)
    fields = split(line, '-'; limit = 2)
    length(fields) == 2 || error("malformed line: $(repr(line))")

    source = parse(Int, strip(fields[1]))

    targets = Int[]
    for field in split(fields[2], ',')
        field = strip(field)
        isempty(field) && continue
        push!(targets, parse(Int, field))
    end

    return source, targets
end

"""
    build_graph(lines) -> Dict{Int,Vector{Int}}

Build the complete adjacency dictionary from the raw lines.

Every node mentioned in a line becomes a key, and every node it is connected
to becomes an entry of its list. This adds the implicit definitions: if node
`b` is listed behind the dash of node `a`, then `a` is also a neighbour of
`b`, even when `b` never mentions `a` itself.
"""
function build_graph(lines::AbstractVector{<:AbstractString})
    adjacency = Dict{Int,Set{Int}}()

    for line in lines
        isempty(strip(line)) && continue
        source, targets = parse_line(line)

        source_set = get!(adjacency, source, Set{Int}())
        for target in targets
            target == source && continue  # a node is not its own neighbour
            push!(source_set, target)
            push!(get!(adjacency, target, Set{Int}()), source)
        end
    end

    return Dict(node => sort(collect(neighbours)) for (node, neighbours) in adjacency)
end

"""
    to_simple_graph(adjacency) -> (graph, index, labels)

Convert the adjacency dictionary into a `Graphs.SimpleGraph`, the standard
undirected graph type of Graphs.jl.

`SimpleGraph` numbers its vertices `1:n`, while the node labels of the data
file are sparse (1681 nodes with labels up to 2026), so the labels are mapped
onto consecutive vertex numbers. `index` translates a label into its vertex
number, `labels` translates a vertex number back into its label.
"""
function to_simple_graph(adjacency::Dict{Int,Vector{Int}})
    labels = sort(collect(keys(adjacency)))
    index = Dict(node => vertex for (vertex, node) in enumerate(labels))

    graph = SimpleGraph(length(labels))
    for (node, neighbours) in adjacency
        for neighbour in neighbours
            add_edge!(graph, index[node], index[neighbour])
        end
    end

    return graph, index, labels
end

"""
    classify_nodes(graph, labels) -> (corners, edges, inner)

Split the nodes into corner nodes (two neighbours), edge nodes (three
neighbours) and inner nodes (four neighbours).
"""
function classify_nodes(graph::SimpleGraph, labels::Vector{Int})
    corners = Int[]
    edges = Int[]
    inner = Int[]

    for (vertex, label) in enumerate(labels)
        d = degree(graph, vertex)
        if d == CORNER_DEGREE
            push!(corners, label)
        elseif d == EDGE_DEGREE
            push!(edges, label)
        elseif d == INNER_DEGREE
            push!(inner, label)
        else
            @warn "node $label has an unexpected degree $d"
        end
    end

    return corners, edges, inner
end

"""
    equidistant_inner_nodes(graph, index, corners, inner) -> Vector{Int}

All inner nodes that have the same distance to every corner node.
"""
function equidistant_inner_nodes(graph::SimpleGraph, index::Dict{Int,Int},
                                  corners::Vector{Int}, inner::Vector{Int})
    distance_maps = [gdistances(graph, index[corner]) for corner in corners]

    result = Int[]
    for node in inner
        vertex = index[node]
        distances = [distance_map[vertex] for distance_map in distance_maps]
        any(d -> d == typemin(Int), distances) && continue  # not connected
        all(==(distances[1]), distances) && push!(result, node)
    end

    return result
end

"""
    write_definition(graph, path)

Write the complete definition to `path`, one node per line.
"""
function write_definition(graph::Dict{Int,Vector{Int}}, path::AbstractString)
    open(path, "w") do io
        for node in sort(collect(keys(graph)))
            println(io, node, " => ", graph[node])
        end
    end
end

function solve_part1_with_graph_lib(adjacency)

    # --- Part 2: the graph itself -------------------------------------------
    graph, index, labels = to_simple_graph(adjacency)

    corners, edges, inner = classify_nodes(graph, labels)

    # The inner node with an equal distance to all four corner nodes.
    return equidistant_inner_nodes(graph, index, corners, inner)
end


"""
    Calculates the nodes in `nodes` which have the distance `d0` to `p0`,
    by fanning out from p0 and travelling through the graph.
    As in each step, the next point is exactly one unit of distance further away,
    we will eventually get a set of all points of that distance.

The node labels are small integers, so the distance of every node is kept in
a vector that is indexed by the label (a dictionary would work for arbitrary
labels, but is slower). All neighbours of a node are keys of `nodes` as well.
"""
function bfs_dist(nodes::AbstractDict, d0::Integer, p0::Integer)
    # The distance of every node from p0, -1 means "not visited yet":
    distance = fill(-1, maximum(keys(nodes)) + 1)
    distance[p0] = 0

    # Breadth first search with a queue, so that every node is visited once:
    queue = [p0]
    head = 1
    while head ≤ length(queue)
        node = queue[head]
        head += 1

        d = distance[node]
        d ≥ d0 && continue  # nodes further away are of no interest
        for neighbour in nodes[node]
            distance[neighbour] ≥ 0 && continue
            distance[neighbour] = d + 1
            push!(queue, neighbour)
        end
    end

    return Set(node for node in queue if distance[node] == d0)
end


"""
    The center node is equidistant to the corner nodes and we know the distance:
    It is the length of the rectangle's sides minus one.
"""
function solve_part1_manually(adjacency)
    # The number of neighbours of a node is its degree, so the nodes can be
    # classified without building a graph for them.
    corners = Int[]
    edge_nodes = Int[]
    inner = Int[]
    for (node, neighbours) in adjacency
        d = length(neighbours)
        if d == CORNER_DEGREE
            push!(corners, node)
        elseif d == EDGE_DEGREE
            push!(edge_nodes, node)
        elseif d == INNER_DEGREE
            push!(inner, node)
        end
    end

    d0 = (length(edge_nodes) + 4) ÷ 4

    # Calculate the sets of points of the correct distance and then create the joint across all sets.
    equidistant_sets = [bfs_dist(adjacency, d0, corner) for corner in corners]
    return intersect(equidistant_sets...)
end


function main()
    # Load the data:
    path = joinpath(@__DIR__, "data", "06.txt")
    lines = readlines(path)
    adjacency = build_graph(lines)

    # Try two different solvers:
    # The first call of a function also compiles it, so both solvers are run
    # once as a warm-up before they are measured.
    solve_part1_with_graph_lib(adjacency)
    solve_part1_manually(adjacency)

    time_graph_lib = @elapsed (result_graph_lib = solve_part1_with_graph_lib(adjacency))
    time_manual = @elapsed (result_manual = solve_part1_manually(adjacency))

    println()
    println("Inner nodes with an equal distance to all corners: ", result_graph_lib)
    println("Part 1, manual solution: ", result_manual)

    println()
    println("Timing:")
    println("  Graphs.jl variant: ", round(time_graph_lib * 1000; digits = 2), " ms")
    println("  manual variant:    ", round(time_manual * 1000; digits = 2), " ms")
end


main()
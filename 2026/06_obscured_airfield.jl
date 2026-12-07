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
using Random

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
    recover_grid(adjacency; rng = Random.default_rng())

Recover the coordinates of the nodes in the grid.

The graph is the grid graph of a square grid: every node is connected to its
horizontal and vertical neighbours, but the coordinates are missing. The four
corner nodes are the ones with only two neighbours.

The position of a node follows from its distance to the corners. With `A` a
corner, `B` the corner next to it in its row and `C` the corner next to it in
its column:

    d(A) + d(B) = 2 * (row - 1) + (side - 1)
    d(A) + d(C) = 2 * (column - 1) + (side - 1)

The side length of the grid is derived from the distance between two corners
that are diagonally opposite.

The grid has eight symmetries (four rotations and the reflection), so the
corner in (1,1) is picked at random.

Returns a named tuple with

* `grid`: a matrix with the label of the node in every cell,
* `positions`: the positions (row, column) of the nodes 1, 2, 3 and 7, in
  that order and
* `node_positions`: the position of every node.
"""
function recover_grid(adjacency::Dict{Int,Vector{Int}}; rng::Random.AbstractRNG = Random.default_rng())
    # The corners of the grid are the nodes with only two neighbours:
    corners = sort([node for (node, neighbours) in adjacency if length(neighbours) == CORNER_DEGREE])
    length(corners) == 4 || error("expected 4 corner nodes, got $(length(corners))")

    # The distance of every node to every corner:
    distance_to = Dict(corner => distances_from(adjacency, corner) for corner in corners)

    # Two corners that are diagonally opposite are twice as far away from each
    # other as two corners next to each other, which gives the side length:
    diagonal = maximum(distance_to[a][b] for a in corners for b in corners if a != b)
    side = diagonal ÷ 2 + 1

    # The corner in (1,1) and the two corners next to it:
    a = rand(rng, corners)
    adjacent = [c for c in corners if c != a && distance_to[a][c] == side - 1]
    length(adjacent) == 2 || error("the corners are not the corners of a grid")
    # One of the two corners next to `a` is in its row, the other one is in
    # its column:
    b, c = shuffle(rng, adjacent)

    # The position of a node follows from its distance to the three corners:
    grid = zeros(Int, side, side)
    node_positions = Dict{Int,Tuple{Int,Int}}()
    for node in keys(adjacency)
        row = (distance_to[a][node] + distance_to[b][node] - (side - 1)) ÷ 2 + 1
        column = (distance_to[a][node] + distance_to[c][node] - (side - 1)) ÷ 2 + 1
        grid[row, column] = node
        node_positions[node] = (row, column)
    end

    # Every node must be in a cell of its own and every edge must connect two
    # cells that are next to each other:
    all(!iszero, grid) || error("the grid is not filled completely")
    for (node, neighbours) in adjacency, neighbour in neighbours
        (row, column) = node_positions[node]
        (other_row, other_column) = node_positions[neighbour]
        abs(row - other_row) + abs(column - other_column) == 1 ||
            error("the nodes $node and $neighbour are not next to each other")
    end

    return (grid = grid,
            positions = [node_positions[node] for node in (1, 2, 3, 2026)],
            node_positions = node_positions)
end

function solve_part1_with_graph_lib(adjacency)

    # --- Part 2: the graph itself -------------------------------------------
    graph, index, labels = to_simple_graph(adjacency)

    corners, edges, inner = classify_nodes(graph, labels)

    # The inner node with an equal distance to all four corner nodes.
    return equidistant_inner_nodes(graph, index, corners, inner)
end


"""
    distances_from(nodes, source; max_distance = typemax(Int)) -> Dict{Int,Int}

The distance of every node from `source`, computed with a breadth first search.

With `max_distance` the search stops at that distance, the nodes that are
further away are not visited at all.

The node labels are small integers, so the distances are kept in a vector that
is indexed by the label (a dictionary would work for arbitrary labels, but is
slower). All neighbours of a node are keys of `nodes` as well.
"""
function distances_from(nodes::AbstractDict, source::Integer;
                        max_distance::Integer = typemax(Int))
    # The distance of every node from source, -1 means "not visited yet":
    distance = fill(-1, maximum(keys(nodes)) + 1)
    distance[source] = 0

    # Breadth first search with a queue, so that every node is visited once:
    queue = [source]
    head = 1
    while head ≤ length(queue)
        node = queue[head]
        head += 1

        distance[node] ≥ max_distance && continue
        for neighbour in nodes[node]
            distance[neighbour] ≥ 0 && continue
            distance[neighbour] = distance[node] + 1
            push!(queue, neighbour)
        end
    end

    return Dict(node => distance[node] for node in queue)
end


"""
    Calculates the nodes in `nodes` which have the distance `d0` to `p0`,
    by fanning out from p0 and travelling through the graph.
    As in each step, the next point is exactly one unit of distance further away,
    we will eventually get a set of all points of that distance.
"""
function bfs_dist(nodes::AbstractDict, d0::Integer, p0::Integer)
    distance = distances_from(nodes, p0; max_distance = d0)
    return Set(node for (node, d) in distance if d == d0)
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


function solve_part2(adjacency)
    grid = recover_grid(adjacency)

    println("Part 2: the grid of the nodes")
    println("  side length: ", size(grid.grid, 1))
    println("  positions of the nodes 1, 2, 3 and 7: ", grid.positions)
    return grid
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

    solve_part2(adjacency)

    println()
    println("Inner nodes with an equal distance to all corners: ", result_graph_lib)
    println("Part 1, manual solution: ", result_manual)

    println()
    println("Timing:")
    println("  Graphs.jl variant: ", round(time_graph_lib * 1000; digits = 2), " ms")
    println("  manual variant:    ", round(time_manual * 1000; digits = 2), " ms")
end


if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
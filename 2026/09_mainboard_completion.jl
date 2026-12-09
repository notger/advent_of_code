# Load the board into a dictionary mapping 1-based (row, column) positions to characters.
# Returns the board together with the number of rows and columns.
function load_board(path = joinpath(@__DIR__, "data", "09.txt"))
    board = Dict{Tuple{Int, Int}, Char}()
    n_rows = 0
    n_cols = 0
    for (row, line) in enumerate(eachline(path))
        for (col, char) in enumerate(line)
            board[(row, col)] = char
        end
        n_rows = row
        n_cols = max(n_cols, length(line))
    end
    return board, n_rows, n_cols
end


# The two directions each valid trace shape connects to.
const SHAPES = Dict(
    '|' => ((-1, 0), (1, 0)),
    '-' => ((0, -1), (0, 1)),
    'F' => ((1, 0), (0, 1)),
    '7' => ((1, 0), (0, -1)),
    'L' => ((-1, 0), (0, 1)),
    'J' => ((-1, 0), (0, -1)),
)

const DIRECTIONS = ((-1, 0), (0, 1), (1, 0), (0, -1))

const PRINT_TIMES = Dict(
    '|' => 2,
    '-' => 3,
    'F' => 5,
    '7' => 7,
    'L' => 11,
    'J' => 13,
)


# Return all trace shapes that are compatible with the current board at pos.
function possible_shapes(board, pos)
    row, col = pos
    options = Char[]

    for (shape, connections) in SHAPES
        valid = true

        for dir in DIRECTIONS
            neighbour = get(board, (row + dir[1], col + dir[2]), '#')
            wants_connection = dir in connections

            if neighbour == '#'
                if wants_connection
                    valid = false
                    break
                end
            elseif neighbour != '.'
                gives_connection = (-dir[1], -dir[2]) in SHAPES[neighbour]
                if wants_connection != gives_connection
                    valid = false
                    break
                end
            end
        end

        valid && push!(options, shape)
    end

    return options
end


# Deduce every damaged trace whose shape is forced by its neighbours.
function deduce!(board)
    candidates = Set(pos for (pos, tile) in board if tile == '.')

    while !isempty(candidates)
        pos = pop!(candidates)

        # The tile may have been deduced through another neighbour.
        board[pos] == '.' || continue

        options = possible_shapes(board, pos)

        if length(options) == 1
            board[pos] = only(options)
            row, col = pos

            for dir in DIRECTIONS
                neighbour = (row + dir[1], col + dir[2])
                if get(board, neighbour, '#') == '.'
                    push!(candidates, neighbour)
                end
            end
        elseif isempty(options)
            error("Contradiction at position $pos")
        end
    end

    return board
end


function total_print_time(board)
    total = 0

    for ((row, col), tile) in board
        time = get(PRINT_TIMES, tile, 0)
        total += time * (row + 1000 * (col - 1))
    end

    return total
end


# ---------------------------------------------------------------------------
# Part 2
#
# A completed board is a single closed loop, so every trace cell has exactly
# two connections and the connection graph is one connected component.  That
# can be solved by constraint propagation alone; no backtracking is needed:
#
#   1. Shrink each cell's set of possible shapes against its neighbours.
#   2. Union cells joined by a *forced* connection to label the current paths.
#   3. Cut any still-open connection between two cells already on the same
#      path, because it would close a separate loop early.
#   4. Repeat until all but one of the loop's edges are forced.
#
# A cell's shape set is a 6-bit mask over the shapes | - F 7 L J.  Directions
# are indexed up, right, down, left, matching DIRECTIONS above.
# ---------------------------------------------------------------------------

const SHAPE_BITS = Dict(
    '|' => 0b000001,
    '-' => 0b000010,
    'F' => 0b000100,
    '7' => 0b001000,
    'L' => 0b010000,
    'J' => 0b100000,
)

# Shapes that connect in each direction: up, right, down, left.
const SIDE_SHAPES = (0b110001, 0b010110, 0b001101, 0b101010)

const ALL_SHAPES = 0b111111
const WALL = -1


# Encode one board tile as a bitmask of the shapes it may still be.
function shape_mask(tile)
    tile == '#' && return WALL
    tile == '.' && return ALL_SHAPES
    return SHAPE_BITS[tile]
end


# Restrict `cell` by one neighbour.  `exists` is false past the board edge.
function agree_with(cell, neighbour, exists, toward, facing)
    available = (exists && neighbour != WALL) ? neighbour : 0
    can_connect = (available & toward) != 0
    can_stay_apart = !exists || neighbour == WALL || (available & ~toward) != 0

    kept = cell
    can_connect || (kept &= ~facing)
    can_stay_apart || (kept &= facing)
    return kept
end


# Shapes the cell at (row, col) can still be, given its four neighbours.
function narrowed(cells, row, col)
    height, width = size(cells)
    kept = cells[row, col]

    kept = agree_with(kept, row > 1 ? cells[row - 1, col] : WALL,
                      row > 1, 0b001101, 0b110001)   # neighbour above connects down
    kept = agree_with(kept, col < width ? cells[row, col + 1] : WALL,
                      col < width, 0b101010, 0b010110)  # neighbour right connects left
    kept = agree_with(kept, row < height ? cells[row + 1, col] : WALL,
                      row < height, 0b110001, 0b001101)  # neighbour below connects up
    kept = agree_with(kept, col > 1 ? cells[row, col - 1] : WALL,
                      col > 1, 0b010110, 0b101010)   # neighbour left connects right

    return kept
end


# Shrink every cell against its neighbours until nothing changes.
function narrow_all!(cells)
    height, width = size(cells)

    while true
        changed = false

        for col in 1:width, row in 1:height
            cells[row, col] == WALL && continue
            kept = narrowed(cells, row, col)
            if kept != cells[row, col]
                cells[row, col] = kept
                changed = true
            end
        end

        changed || return cells
    end
end


function dsu_find(parent, x)
    while parent[x] != x
        parent[x] = parent[parent[x]]
        x = parent[x]
    end
    return x
end


function dsu_union!(parent, a, b)
    root_a = dsu_find(parent, a)
    root_b = dsu_find(parent, b)
    root_a == root_b && return false

    if root_a < root_b
        parent[root_b] = root_a
    else
        parent[root_a] = root_b
    end
    return true
end


# A connection across `side` is forced when every remaining shape uses it.
is_joined(cell, side) = cell != WALL && cell != 0 && (cell & ~SIDE_SHAPES[side]) == 0


# Whether the cell and this neighbour may still be connected across `side`.
function is_open(cell, neighbour, side)
    cell_may = (cell & SIDE_SHAPES[side]) != 0 && !is_joined(cell, side)
    facing = side <= 2 ? side + 2 : side - 2
    neighbour_may = neighbour != WALL && (neighbour & SIDE_SHAPES[facing]) != 0
    return cell_may && neighbour_may
end


# Label the connected components formed by forced connections.
function label_paths(cells)
    height, width = size(cells)
    parent = collect(1:(height * width))

    for col in 1:width, row in 1:height
        cell = cells[row, col]
        cell == WALL && continue

        # Right and down count each undirected edge once.
        for side in (2, 3)
            dr, dc = DIRECTIONS[side]
            nr, nc = row + dr, col + dc
            (1 <= nr <= height && 1 <= nc <= width) || continue
            cells[nr, nc] == WALL && continue

            if is_joined(cell, side)
                dsu_union!(parent, (row - 1) * width + col, (nr - 1) * width + nc)
            end
        end
    end

    return parent
end


# Number of forced connections in the board.
function count_joins(cells)
    height, width = size(cells)
    joins = 0

    for col in 1:width, row in 1:height
        cell = cells[row, col]
        cell == WALL && continue

        for side in (2, 3)
            dr, dc = DIRECTIONS[side]
            nr, nc = row + dr, col + dc
            (1 <= nr <= height && 1 <= nc <= width) || continue
            cells[nr, nc] == WALL && continue

            is_joined(cell, side) && (joins += 1)
        end
    end

    return joins
end


# Complete all damaged traces into one closed loop.
function complete_loop!(cells)
    height, width = size(cells)
    trace_count = count(!=(WALL), cells)

    while true
        narrow_all!(cells)
        parent = label_paths(cells)

        # With all but one edge forced the closing edge is determined.
        if count_joins(cells) + 1 >= trace_count
            break
        end

        cut_any = false

        for col in 1:width, row in 1:height
            cell = cells[row, col]
            (cell == WALL || count_ones(cell) <= 1) && continue

            component = dsu_find(parent, (row - 1) * width + col)
            kept = cell

            for side in 1:4
                dr, dc = DIRECTIONS[side]
                nr, nc = row + dr, col + dc
                (1 <= nr <= height && 1 <= nc <= width) || continue

                neighbour = cells[nr, nc]
                neighbour == WALL && continue
                is_open(cell, neighbour, side) || continue

                if dsu_find(parent, (nr - 1) * width + nc) == component
                    kept &= ~SIDE_SHAPES[side]
                end
            end

            if kept != cell
                cells[row, col] = kept
                cut_any = true
            end
        end

        cut_any || break
    end

    return cells
end


# Build the bitmask board for one loaded board.
function shape_cells(board, height, width)
    cells = Matrix{Int}(undef, height, width)

    for col in 1:width, row in 1:height
        cells[row, col] = shape_mask(get(board, (row, col), '#'))
    end

    return cells
end


# Write the completed shapes back into a board dictionary.
function apply_cells!(board, cells)
    inverse = Dict(mask => tile for (tile, mask) in SHAPE_BITS)
    height, width = size(cells)

    for col in 1:width, row in 1:height
        mask = cells[row, col]
        mask == WALL && continue
        haskey(inverse, mask) || error("Undecided trace at ($row, $col): $mask")
        board[(row, col)] = inverse[mask]
    end

    return board
end


function main()
    board, _, _ = load_board()
    deduce!(board)
    println("Part 1: ", total_print_time(board))

    loop_board, height, width = load_board()
    cells = shape_cells(loop_board, height, width)
    complete_loop!(cells)
    apply_cells!(loop_board, cells)
    println("Part 2: ", total_print_time(loop_board))
end


main()
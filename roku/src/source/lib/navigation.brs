' Logical navigation never infers a destination from artwork positions.
function DRowStep(counts as object, row as integer, column as integer, key as string) as object
    result = {row: row, column: column, sidebar: false, header: false}
    if counts.Count() = 0 then result.sidebar = key = "left" : return result
    row = DClamp(row, 0, counts.Count() - 1) : column = DClamp(column, 0, counts[row] - 1)
    result.row = row : result.column = column
    if key = "left"
        if column = 0 then result.sidebar = true else result.column = column - 1
    else if key = "right"
        result.column = DClamp(column + 1, 0, counts[row] - 1)
    else if key = "up"
        if row = 0 then result.header = true else result.row = row - 1
        result.column = DClamp(column, 0, counts[result.row] - 1)
    else if key = "down"
        result.row = DClamp(row + 1, 0, counts.Count() - 1)
        result.column = DClamp(column, 0, counts[result.row] - 1)
    end if
    return result
end function

function DGridStep(count as integer, columns as integer, index as integer, key as string) as object
    result = {index: index, sidebar: false, header: false}
    if count <= 0 or columns <= 0 then return result
    index = DClamp(index, 0, count - 1) : result.index = index
    column = index Mod columns
    if key = "left"
        if column = 0 then result.sidebar = true else result.index = index - 1
    else if key = "right"
        if column < columns - 1 and index < count - 1 then result.index = index + 1
    else if key = "up"
        if index < columns then result.header = true else result.index = index - columns
    else if key = "down"
        if Int(index / columns) < Int((count - 1) / columns) then result.index = DClamp(index + columns, 0, count - 1)
    end if
    return result
end function

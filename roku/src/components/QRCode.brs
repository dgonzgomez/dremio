sub renderCode()
    m.top.RemoveChildrenIndex(m.top.GetChildCount(), 0)
    matrix = DQr(m.top.value)
    if matrix.Count() = 0 then return
    white = m.top.CreateChild("Rectangle") : white.width = 287 : white.height = 287 : white.color = "0xffffffff"
    for y = 0 to 32
        x = 0
        while x < 33
            if matrix[y][x]
                start = x
                while x < 33
                    if not matrix[y][x] then exit while
                    x++
                end while
                line = m.top.CreateChild("Rectangle") : line.color = "0x000000ff"
                line.translation = [(start + 4) * 7, (y + 4) * 7] : line.width = (x - start) * 7 : line.height = 7
            else
                x++
            end if
        end while
    end for
end sub

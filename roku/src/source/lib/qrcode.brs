function DQrXor(a as integer, b as integer) as integer
    return (a or b) - (a and b)
end function

' Fixed QR version 4-L, byte mode, one Reed-Solomon block, mask 0.
' Public Letterboxd URLs fit its 78-byte capacity. No network encoder is used.
function DQrMultiply(a as integer, b as integer) as integer
    out = 0
    while b > 0
        if (b and 1) <> 0 then out = DQrXor(out, a)
        a = a * 2
        if a >= 256 then a = DQrXor(a, 285)
        b = Int(b / 2)
    end while
    return out
end function

sub DQrBits(bits as object, value as integer, count as integer)
    for shift = count - 1 to 0 step -1
        bits.Push((Int(value / (2 ^ shift)) and 1) <> 0)
    end for
end sub

sub DQrSet(qr as object, x as integer, y as integer, dark as boolean)
    if x < 0 or y < 0 or x >= 33 or y >= 33 then return
    qr.modules[y][x] = dark : qr.reserved[y][x] = true
end sub

function DQr(value as string) as object
    if Len(value) > 78 then return []
    bits = [] : DQrBits(bits, 4, 4) : DQrBits(bits, Len(value), 8)
    for i = 1 to Len(value) : DQrBits(bits, Asc(Mid(value, i, 1)), 8) : end for
    count = DClamp(640 - bits.Count(), 0, 4) : DQrBits(bits, 0, count)
    while bits.Count() Mod 8 <> 0 : bits.Push(false) : end while
    data = []
    for i = 0 to bits.Count() - 1 step 8
        word = 0
        for j = 0 to 7
            word = word * 2
            if bits[i + j] then word++
        end for
        data.Push(word)
    end for
    pad = 236
    while data.Count() < 80
        data.Push(pad) : pad = DQrXor(pad, 253)
    end while
    generator = [1] : root = 1
    for i = 0 to 19
        nextPoly = [] : for j = 0 to generator.Count() : nextPoly.Push(0) : end for
        for j = 0 to generator.Count() - 1
            nextPoly[j] = DQrXor(nextPoly[j], generator[j])
            nextPoly[j + 1] = DQrXor(nextPoly[j + 1], DQrMultiply(generator[j], root))
        end for
        generator = nextPoly : root = DQrMultiply(root, 2)
    end for
    remainder = [] : for i = 0 to 19 : remainder.Push(0) : end for
    for each word in data
        factor = DQrXor(word, remainder[0]) : remainder.Shift() : remainder.Push(0)
        for j = 0 to 19 : remainder[j] = DQrXor(remainder[j], DQrMultiply(generator[j + 1], factor)) : end for
    end for
    data.Append(remainder) : bits = []
    for each word in data : DQrBits(bits, word, 8) : end for
    qr = {modules: [], reserved: []}
    for y = 0 to 32
        row = [] : reserve = []
        for x = 0 to 32 : row.Push(false) : reserve.Push(false) : end for
        qr.modules.Push(row) : qr.reserved.Push(reserve)
    end for
    for each center in [[3, 3], [29, 3], [3, 29]]
        for dy = -4 to 4
            for dx = -4 to 4
                dist = Abs(dx)
                if Abs(dy) > dist then dist = Abs(dy)
                DQrSet(qr, center[0] + dx, center[1] + dy, dist <> 2 and dist <> 4)
            end for
        end for
    end for
    for i = 8 to 24
        DQrSet(qr, 6, i, i Mod 2 = 0) : DQrSet(qr, i, 6, i Mod 2 = 0)
    end for
    for dy = -2 to 2
        for dx = -2 to 2
            dist = Abs(dx)
            if Abs(dy) > dist then dist = Abs(dy)
            DQrSet(qr, 26 + dx, 26 + dy, dist <> 1)
        end for
    end for
    format = 30660
    for i = 0 to 5 : DQrSet(qr, 8, i, (Int(format / (2 ^ i)) and 1) <> 0) : end for
    DQrSet(qr, 8, 7, (Int(format / 64) and 1) <> 0)
    DQrSet(qr, 8, 8, (Int(format / 128) and 1) <> 0)
    DQrSet(qr, 7, 8, (Int(format / 256) and 1) <> 0)
    for i = 9 to 14 : DQrSet(qr, 14 - i, 8, (Int(format / (2 ^ i)) and 1) <> 0) : end for
    for i = 0 to 7 : DQrSet(qr, 32 - i, 8, (Int(format / (2 ^ i)) and 1) <> 0) : end for
    for i = 8 to 14 : DQrSet(qr, 8, 18 + i, (Int(format / (2 ^ i)) and 1) <> 0) : end for
    DQrSet(qr, 8, 25, true)
    bitIndex = 0 : columnRight = 32
    while columnRight >= 1
        if columnRight = 6 then columnRight = 5
        upward = ((columnRight + 1) and 2) = 0
        for vertical = 0 to 32
            y = vertical
            if upward then y = 32 - vertical
            for offset = 0 to 1
                x = columnRight - offset
                if not qr.reserved[y][x]
                    dark = false
                    if bitIndex < bits.Count() then dark = bits[bitIndex]
                    if (x + y) Mod 2 = 0 then dark = not dark
                    qr.modules[y][x] = dark : bitIndex++
                end if
            end for
        end for
        columnRight -= 2
    end while
    return qr.modules
end function

sub init()
    m.row = 0 : m.column = 0 : m.controls = []
    m.values = [["a","b","c","d","e","f"],["g","h","i","j","k","l"],["m","n","o","p","q","r"],["s","t","u","v","w","x"],["y","z","1","2","3","4"],["5","6","7","8","9","0"],["Space","Delete","Clear"],["Search"]]
    font = CreateObject("roSGNode", "Font") : font.uri = "pkg:/fonts/Roboto-Medium.ttf" : font.size = 18
    for r = 0 to m.values.Count() - 1
        controls = [] : width = 44 : gap = 10 : h = 44
        if r = 6 then width = 98
        if r = 7 then width = 314
        for c = 0 to m.values[r].Count() - 1
            group = m.top.FindNode("keys").CreateChild("Group") : group.translation = [c * (width + gap), r * 54]
            background = group.CreateChild("Poster") : background.width = width : background.height = h
            assetWidth = DClamp(Int(width * 46 / h / 2 + .5) * 2, 46, 760)
            background.uri = "pkg:/images/pills/" + DText(assetWidth) + ".png"
            text = group.CreateChild("Label") : text.width = width : text.height = h : text.horizAlign = "center" : text.vertAlign = "center" : text.text = m.values[r][c] : text.font = font
            if r = 6 or r = 7 then text.font = CreateObject("roSGNode", "Font") : text.font.uri = "pkg:/fonts/Roboto-Medium.ttf" : text.font.size = 14
            controls.Push({background: background, text: text})
        end for
        m.controls.Push(controls)
    end for
    m.top.ObserveField("focusedChild", "paint") : paint() : showQuery()
end sub
sub showQuery()
    text = m.top.query
    if text = "" then text = "Search"
    m.top.FindNode("heading").text = text
    m.top.FindNode("heading").visible = not m.top.collapsed
    m.top.FindNode("keys").visible = not m.top.collapsed
    m.top.FindNode("empty").visible = m.top.query = "" and not m.top.collapsed
end sub
sub paint()
    for r = 0 to m.controls.Count() - 1
        for c = 0 to m.controls[r].Count() - 1
            card = m.controls[r][c] : color = "0x202b23cc" : foreground = "0xf4f8f1ff"
            if r = m.row and c = m.column and m.top.IsInFocusChain() then color = "0xd5ff91ff" : foreground = "0x070c09ff"
            card.background.blendColor = color : card.text.color = foreground
        end for
    end for
end sub
sub focusKeyboard()
    m.top.collapsed = false
    m.top.SetFocus(true) : paint()
end sub
function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "left"
        if m.column = 0 then m.top.requestSidebar = true else m.column--
    else if key = "right"
        if m.column = m.values[m.row].Count() - 1 then m.top.requestResults = true else m.column++
    else if key = "up"
        m.row = DClamp(m.row - 1, 0, m.values.Count() - 1) : m.column = DClamp(m.column, 0, m.values[m.row].Count() - 1)
    else if key = "down"
        m.row = DClamp(m.row + 1, 0, m.values.Count() - 1) : m.column = DClamp(m.column, 0, m.values[m.row].Count() - 1)
    else if key = "OK"
        value = m.values[m.row][m.column]
        if value = "Search" then m.top.submit = true : return true
        query = m.top.query
        if value = "Space"
            query += " "
        else if value = "Delete"
            if Len(query) > 0 then query = Left(query, Len(query) - 1)
        else if value = "Clear"
            query = ""
        else
            query += value
        end if
        m.top.query = Left(query, 100) : m.top.changed = m.top.query
    else if Len(key) = 1
        m.top.query = Left(m.top.query + key, 100) : m.top.changed = m.top.query
    else
        return false
    end if
    paint() : return true
end function

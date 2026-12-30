sub paint()
    if m.top.itemContent = invalid then return
    m.top.FindNode("name").text = m.top.itemContent.title
    color = "0xf4f8f1ff"
    if m.top.itemContent.selected then color = "0xbdff59ff"
    m.top.FindNode("check").visible = m.top.itemContent.selected
    m.top.FindNode("name").color = color
    amount = 0
    if m.top.listHasFocus then amount = m.top.focusPercent
    m.top.FindNode("focus").opacity = amount * .7
end sub

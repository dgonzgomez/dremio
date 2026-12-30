sub init()
    m.list = m.top.FindNode("list") : m.list.ObserveField("itemSelected", "chosen")
end sub
sub build()
    if m.top.labels = invalid then return
    count = m.top.labels.Count() : rows = count
    if rows > 10 then rows = 10
    height = rows * 48 + 88
    if height < 136 then height = 136
    m.top.FindNode("panel").translation = [320, (720 - height) / 2]
    m.top.FindNode("middle").height = height - 112 : m.top.FindNode("bottom").translation = [0, height - 56]
    m.top.FindNode("heading").text = m.top.heading : m.list.numRows = rows
    root = CreateObject("roSGNode", "ContentNode")
    for i = 0 to count - 1
        node = CreateObject("roSGNode", "ContentNode") : node.title = m.top.labels[i] : node.AddFields({selected: i = m.top.selectedIndex}) : root.AppendChild(node)
    end for
    m.list.content = root
    if m.top.selectedIndex >= 0 and m.top.selectedIndex < count then m.list.jumpToItem = m.top.selectedIndex
end sub
sub open()
    m.top.visible = true : m.list.SetFocus(true)
end sub
sub chosen()
    m.top.itemSelected = m.list.itemSelected
end sub
function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "back" then m.top.cancelled = true : return true
    if key = "up" and m.list.itemFocused <= 0 then return true
    if key = "down" and m.list.itemFocused >= m.top.labels.Count() - 1 then return true
    if key = "left" or key = "right" then return true
    return false
end function

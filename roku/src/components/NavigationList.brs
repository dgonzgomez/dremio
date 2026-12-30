sub init()
    m.items = []
    m.top.ObserveField("focusedChild", "syncFocus")
end sub
sub buildItems()
    m.top.RemoveChildrenIndex(m.top.GetChildCount(), 0) : m.items = []
    root = m.top.content
    if root = invalid then return
    entries = []
    if m.top.decades
        entries.Push(root.GetChild(0))
        back = CreateObject("roSGNode", "ContentNode") : back.title = "Lookback" : back.hdPosterUrl = "pkg:/images/back.png" : back.AddFields({selected: false}) : entries.Push(back)
        for decade = 1940 to 2010 step 10
            entry = CreateObject("roSGNode", "ContentNode") : entry.title = decade.ToStr() + "s" : entry.AddFields({selected: false, badge: "'" + Right(decade.ToStr(), 2) + "s"}) : entries.Push(entry)
        end for
        entries.Push(root.GetChild(8))
    else
        for i = 0 to root.GetChildCount() - 1 : entries.Push(root.GetChild(i)) : end for
    end if
    middleCount = entries.Count() - 2 : start = 98 + (572 - middleCount * 38) / 2
    for i = 0 to entries.Count() - 1
        item = m.top.CreateChild("MenuItem") : item.itemContent = entries[i]
        y = start + (i - 1) * 38
        if i = 0 then y = 60
        if i = entries.Count() - 1 then y = 670
        item.translation = [12, y] : m.items.Push(item)
    end for
    m.top.itemFocused = clampIndex(m.top.itemFocused) : syncFocus()
end sub
function clampIndex(index as integer) as integer
    if index < 0 then return 0
    if index >= m.items.Count() then return m.items.Count() - 1
    return index
end function
sub jumpItem()
    m.top.itemFocused = clampIndex(m.top.jumpToItem) : syncFocus()
end sub
sub syncFocus()
    if m.items = invalid then return
    open = m.top.IsInFocusChain()
    for i = 0 to m.items.Count() - 1
        item = m.items[i] : item.listHasFocus = open
        amount = 0
        if i = m.top.itemFocused then amount = 1
        item.focusPercent = amount
    end for
end sub
function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "up" or key = "down"
        delta = 1
        if key = "up" then delta = -1
        m.top.itemFocused = clampIndex(m.top.itemFocused + delta) : syncFocus() : return true
    else if key = "OK"
        m.top.itemSelected = m.top.itemFocused : return true
    end if
    return false
end function

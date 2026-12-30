sub init()
    m.target = 0 : m.top.cursor = 0 : m.top.ObserveField("content", "contentChanged")
end sub
sub contentChanged()
    m.target = 0 : m.top.cursor = 0
end sub
sub applyTarget()
    if m.top.content = invalid or m.top.content.GetChildCount() = 0 then return
    m.target = DClamp(m.top.targetIndex, 0, m.top.content.GetChildCount() - 1)
    m.top.cursor = m.target : m.top.jumpToItem = m.target
end sub
function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "OK" then m.top.picked = m.target : return true
    if key <> "left" and key <> "right" and key <> "up" and key <> "down" then return false
    if m.top.content = invalid then return true
    destination = DGridStep(m.top.content.GetChildCount(), m.top.numColumns, m.target, key)
    if destination.sidebar
        m.top.requestSidebar = true
    else if destination.header
        m.top.requestHeader = true
    else if destination.index <> m.target
        m.target = destination.index : m.top.cursor = m.target : m.top.jumpToItem = m.target
    end if
    return true
end function

sub init()
    m.target = [0,0] : m.top.cursor = m.target : m.rowCounts = []
    m.top.ObserveField("content", "contentChanged")
end sub
sub contentChanged()
    m.target = [0,0] : m.top.cursor = m.target : m.rowCounts = []
end sub
sub applyTarget()
    if m.top.targetPosition.Count() < 2 then return
    m.target = m.top.targetPosition : m.top.cursor = m.target : m.top.jumpToRowItem = m.target
end sub
function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "OK" then m.top.picked = m.target : return true
    if key <> "left" and key <> "right" and key <> "up" and key <> "down" then return false
    if m.top.content = invalid then return true
    if m.rowCounts.Count() <> m.top.content.GetChildCount()
        m.rowCounts = []
        for i = 0 to m.top.content.GetChildCount() - 1 : m.rowCounts.Push(m.top.content.GetChild(i).GetChildCount()) : end for
    end if
    counts = m.rowCounts : position = m.target
    if position.Count() < 2 then position = [0, 0]
    destination = DRowStep(counts, position[0], position[1], key)
    if destination.sidebar
        m.top.requestSidebar = true
    else if destination.header
        m.top.requestHeader = true
    else if destination.row <> position[0] or destination.column <> position[1]
        m.target = [destination.row, destination.column] : m.top.cursor = m.target : m.top.jumpToRowItem = m.target
    end if
    ' Consume even when already at the edge; never let the native grid wrap.
    return true
end function

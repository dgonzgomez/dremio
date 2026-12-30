sub init()
    m.top.ObserveField("focusedChild", "paint")
end sub
sub paint()
    x = m.top.fraction * 1010
    m.top.FindNode("fill").width = x
    thumb = m.top.FindNode("thumb") : thumb.translation = [10 + x, 18]
    thumb.blendColor = "0xbdff59ff"
    if m.top.IsInFocusChain() then thumb.blendColor = "0xd5ff91ff"
end sub
function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "left"
        m.top.requestSeek = -10 : return true
    else if key = "right"
        m.top.requestSeek = 10 : return true
    else if key = "OK"
        m.top.requestToggle = true : return true
    end if
    return false
end function

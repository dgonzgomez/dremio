sub showContent()
    if m.top.itemContent = invalid then return
    m.top.FindNode("title").text = m.top.itemContent.title
    m.top.FindNode("icon").uri = m.top.itemContent.hdPosterUrl
    m.top.FindNode("selected").visible = m.top.itemContent.selected
    badge = m.top.itemContent.GetFields().Lookup("badge")
    m.top.FindNode("decadeBadge").visible = badge <> invalid
    if badge <> invalid then m.top.FindNode("decadeBadge").text = badge
    m.top.FindNode("icon").visible = badge = invalid
    avatar = Left(m.top.itemContent.hdPosterUrl, 4) = "http"
    icon = m.top.FindNode("icon") : icon.width = 20 : icon.height = 20 : icon.translation = [16,7]
    m.top.FindNode("avatarCover").visible = avatar
    if avatar then icon.width = 30 : icon.height = 30 : icon.translation = [11,2] : icon.loadDisplayMode = "scaleToZoom"
    showFocus()
end sub
sub showFocus()
    open = m.top.listHasFocus
    amount = 0
    if open then amount = m.top.focusPercent
    m.top.FindNode("title").visible = open
    m.top.FindNode("focus").opacity = amount
    m.top.FindNode("focus").width = 52
    m.top.FindNode("focus").uri = "pkg:/images/nav-closed.png"
    if open then m.top.FindNode("focus").width = 188 : m.top.FindNode("focus").uri = "pkg:/images/nav-open.png"
    color = "0xb9c5baff"
    if amount > .5 then color = "0xf4f8f1ff"
    if m.top.itemContent <> invalid
        if m.top.itemContent.selected then color = "0xbdff59ff"
    end if
    m.top.FindNode("title").color = color : m.top.FindNode("icon").blendColor = color
    m.top.FindNode("decadeBadge").color = color
    if m.top.itemContent <> invalid
        if Left(m.top.itemContent.hdPosterUrl, 8) <> "pkg:/ima" then m.top.FindNode("icon").blendColor = "0xffffffff"
    end if
end sub

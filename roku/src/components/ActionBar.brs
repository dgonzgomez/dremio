sub init()
    m.hovered = -1
    m.hover = CreateObject("roSGNode", "Animation") : m.hover.duration = 3 : m.hover.repeat = true
    m.hoverTrack = m.hover.CreateChild("Vector2DFieldInterpolator") : m.hoverTrack.key = [0, .5, 1]
    m.top.AppendChild(m.hover)
    m.cards = [] : m.top.ObserveField("focusedChild", "paintButtons")
    m.font = CreateObject("roSGNode", "Font") : m.font.uri = "pkg:/fonts/Roboto-Medium.ttf" : m.font.size = 14
end sub
sub buildButtons()
    m.hover.control = "stop" : m.hovered = -1
    for each card in m.cards : m.top.RemoveChild(card.visual) : end for
    m.cards = [] : x = 0
    if m.top.buttons = invalid then return
    h = m.top.buttonHeight
    for each value in m.top.buttons
        index = m.cards.Count() : iconName = ""
        if m.top.icons <> invalid
            if index < m.top.icons.Count() then iconName = m.top.icons[index]
        end if
        width = DClamp(DTextWidth(value, 14, true) + m.top.leftPadding + m.top.rightPadding, m.top.minWidth, m.top.maxWidth)
        if iconName <> "" then width += 20 + m.top.iconGap
        if m.top.iconOnly then width = h
        if index = m.top.buttons.Count() - 1 and m.top.lastButtonX >= 0 then x = m.top.lastButtonX
        card = m.top.CreateChild("Group") : card.id = "action" + DText(index) : card.translation = [x, 0] : card.scaleRotateCenter = [width / 2, h / 2]
        background = card.CreateChild("Poster") : background.visible = not m.top.iconOnly
        assetWidth = DClamp(Int(width * 46 / h / 2 + .5) * 2, 46, 760)
        background.uri = "pkg:/images/pills/" + DText(assetWidth) + ".png" : background.width = width : background.height = h
        label = card.CreateChild("Label") : label.width = width : label.height = h
        label.horizAlign = "center" : label.vertAlign = "center" : label.text = value : label.font = m.font : label.visible = not m.top.iconOnly
        icon = card.CreateChild("Poster") : icon.width = 20 : icon.height = 20 : icon.translation = [m.top.leftPadding, (h - 20) / 2] : icon.visible = iconName <> ""
        if iconName <> "" and not m.top.iconOnly then label.translation = [m.top.leftPadding + 20 + m.top.iconGap, 0] : label.width = width - m.top.leftPadding - 20 - m.top.iconGap - m.top.rightPadding
        if m.top.iconOnly then icon.width = h : icon.height = h : icon.translation = [0, 0]
        m.cards.Push({visual: card, background: background, label: label, icon: icon, iconName: iconName, x: x}) : x += width + m.top.buttonGap
    end for
    m.top.buttonFocused = DClamp(m.top.buttonFocused, 0, m.cards.Count() - 1) : paintButtons()
end sub
sub setButton()
    m.top.buttonFocused = DClamp(m.top.focusButton, 0, m.cards.Count() - 1) : paintButtons()
end sub
sub paintButtons()
    focused = -1
    if m.top.IsInFocusChain() then focused = m.top.buttonFocused
    changed = focused <> m.hovered
    if changed then m.hover.control = "stop"
    for i = 0 to m.cards.Count() - 1
        card = m.cards[i] : state = "normal" : foreground = "0xf4f8f1ff" : color = m.top.normalColor
        if i = m.top.primaryIndex and not m.top.focusOnly then state = "primary" : color = "0xbdff59ff" : foreground = "0x070c09ff"
        if i = m.top.buttonFocused and m.top.IsInFocusChain() then state = "focused" : color = m.top.focusColor : foreground = "0x070c09ff"
        card.visual.scale = [1, 1]
        if changed then card.visual.translation = [card.x, 0]
        if i = focused then card.visual.scale = [1.045, 1.045]
        card.label.color = foreground
        card.background.blendColor = color
        if card.iconName <> ""
            if m.top.iconOnly
                card.icon.uri = "pkg:/images/button-" + card.iconName + "-" + state + ".png"
            else
                suffix = ""
                if state <> "normal" then suffix = "-ink"
                card.icon.uri = "pkg:/images/" + card.iconName + suffix + ".png"
            end if
        end if
    end for
    if changed and focused >= 0 and focused < m.cards.Count()
        card = m.cards[focused] : m.hoverTrack.fieldToInterp = card.visual.id + ".translation"
        m.hoverTrack.keyValue = [[card.x, -2], [card.x, -5], [card.x, -2]] : m.hover.control = "start"
    end if
    m.hovered = focused
end sub
function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    count = m.top.buttons.Count()
    if count = 0 then return false
    if key = "left"
        if m.top.buttonFocused = 0 then return false
        m.top.buttonFocused-- : paintButtons() : return true
    else if key = "right"
        if m.top.carousel and m.top.buttonFocused = count - 1 then m.top.requestNext = true : return true
        m.top.buttonFocused = DClamp(m.top.buttonFocused + 1, 0, count - 1) : paintButtons() : return true
    else if key = "OK"
        m.top.buttonSelected = m.top.buttonFocused : return true
    end if
    return false
end function

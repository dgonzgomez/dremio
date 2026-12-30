sub init()
    m.controls = [] : m.focusIndex = 0 : m.scroll = 0
end sub
function font(size as integer, medium = false as boolean) as object
    node = CreateObject("roSGNode", "Font") : weight = "Regular"
    if medium then weight = "Medium"
    node.uri = "pkg:/fonts/Roboto-" + weight + ".ttf" : node.size = size : return node
end function
function label(parent as object, text as string, x as float, y as float, size as integer, color = "0x99ab9cff" as string) as object
    node = parent.CreateChild("Label") : node.translation = [x, y] : node.width = 1032 - x : node.height = size * 1.5
    node.font = font(size) : node.text = text : node.color = color : return node
end function
sub build()
    if m.top.sections = invalid then return
    oldId = "" : oldButton = 0 : active = m.top.IsInFocusChain()
    if m.focusIndex >= 0 and m.focusIndex < m.controls.Count()
        oldId = m.controls[m.focusIndex].model.id : oldButton = m.controls[m.focusIndex].bar.buttonFocused
    end if
    host = m.top.FindNode("sections") : host.RemoveChildrenIndex(host.GetChildCount(), 0)
    m.controls = [] : y = 177
    for each model in m.top.sections
        group = host.CreateChild("Group") : group.translation = [0, y]
        kind = DText(DGet(model, "kind")) : caption = DText(DGet(model, "caption"))
        if kind = "text"
            text = label(group, caption, 0, 0, DNum(DGet(model, "size", 12))) : text.wrap = true : text.numLines = 2 : text.height = 40
        else if kind = "profile"
            avatar = group.CreateChild("Poster") : avatar.uri = DText(DGet(model, "avatar")) : avatar.width = 36 : avatar.height = 36
            corners = group.CreateChild("Poster") : corners.uri = "pkg:/images/avatar-cover.png" : corners.width = 36 : corners.height = 36
            text = label(group, caption, 48, 7, 15, "0xf4f8f1ff")
        else
            if caption <> ""
                text = label(group, caption, 0, 0, 13)
                if kind = "source" then text.font = font(15) : text.height = 42 : text.vertAlign = "center" : text.color = "0xf4f8f1ff"
                if kind = "inline" then text.height = 44 : text.vertAlign = "center"
            end if
            bar = group.CreateChild("ActionBar") : bar.minWidth = 0 : bar.maxWidth = 600 : bar.buttonHeight = 42 : bar.buttonGap = 12
            bar.primaryIndex = DNum(DGet(model, "selected", -1))
            bar.icons = DList(DGet(model, "icons", [])) : bar.iconOnly = DGet(model, "iconOnly", false)
            controlY = 0 : controlX = 0
            if caption <> "" and kind <> "source" and kind <> "inline" then controlY = 26
            if kind = "inline" then controlX = DNum(DGet(model, "controlX", 72)) : bar.buttonHeight = 44
            if kind = "source" then controlX = 882
            bar.translation = [controlX, controlY] : bar.buttons = model.buttons
            bar.AddFields({settingsRow: m.controls.Count()}) : bar.ObserveField("buttonSelected", "chosen")
            m.controls.Push({bar: bar, model: model, y: y + controlY})
            if model.id = oldId then m.focusIndex = m.controls.Count() - 1 : bar.focusButton = DClamp(oldButton, 0, model.buttons.Count() - 1)
            description = DText(DGet(model, "description"))
            if description <> ""
                width = 0.0
                for each value in model.buttons : width += DTextWidth(value, 14, true) + 44 + 12 : end for
                width -= 12
                text = label(group, description, width + 16, controlY + 11, 13)
            end if
        end if
        y += DNum(DGet(model, "height", 102))
        if model.id = "addons" and m.top.feedback <> ""
            text = label(host, m.top.feedback, 0, y - 6, 13) : y += 26
        end if
    end for
    m.focusIndex = DClamp(m.focusIndex, 0, m.controls.Count() - 1)
    if active then focusCurrent()
end sub
sub focusCurrent()
    if m.controls.Count() = 0 then return
    current = m.controls[m.focusIndex]
    if current.y - m.scroll < 90 then m.scroll = current.y - 90
    if current.y + 46 - m.scroll > 650 then m.scroll = current.y + 46 - 650
    if m.focusIndex = 0 then m.scroll = 0
    m.top.FindNode("content").translation = [0, -m.scroll]
    current.bar.SetFocus(true)
end sub
sub chosen(event as object)
    bar = event.GetRoSGNode() : model = m.controls[bar.settingsRow].model
    index = event.GetData()
    if index >= 0 and index < model.actions.Count() then m.top.action = model.actions[index]
end sub
function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "up" or key = "down"
        button = m.controls[m.focusIndex].bar.buttonFocused : delta = 1
        if key = "up" then delta = -1
        m.focusIndex = DClamp(m.focusIndex + delta, 0, m.controls.Count() - 1)
        bar = m.controls[m.focusIndex].bar : bar.focusButton = DClamp(button, 0, bar.buttons.Count() - 1)
        focusCurrent() : return true
    else if key = "left"
        m.top.requestSidebar = true : return true
    end if
    return false
end function

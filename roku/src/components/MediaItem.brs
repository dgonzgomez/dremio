sub init()
    m.floating = false
    display = CreateObject("roDeviceInfo").GetUIResolution() : m.maskPixelScale = display.width / 1280.0
    m.poster = m.top.FindNode("poster") : m.name = m.top.FindNode("name")
    m.poster.AddHeader("User-Agent","Dremio/0.6 (Roku)")
    m.poster.ObserveField("loadStatus","posterLoaded")
    m.global.ObserveField("artworkCache","cachedArtworkReady")
end sub
sub showContent()
    content = m.top.itemContent
    if content = invalid then return
    if m.observedContent <> invalid then m.observedContent.UnobserveField("overview")
    m.observedContent = content : content.ObserveField("overview", "showOverview")
    width = 150 : height = 222 : corners = "pkg:/images/poster-corners.png" : outline = "pkg:/images/outline.png"
    if content.wide then width = 244.5 : height = 137.53125 : corners = "pkg:/images/wide-corners.png" : outline = "pkg:/images/wide-outline.png"
    m.top.FindNode("posterBackground").width = width : m.top.FindNode("posterBackground").height = height
    role = "poster"
    if content.wide then role = "episode"
    m.posterFallback = content.hdPosterUrl
    m.posterSource = DArtworkUrl(content.hdPosterUrl,role)
    m.poster.loadWidth = Int(width * 1.5 + .5) : m.poster.loadHeight = Int(height * 1.5 + .5)
    m.poster.width = width : m.poster.height = height : m.poster.uri = DArtworkUri(content.hdPosterUrl,role) : m.name.text = content.title
    m.name.width = width : m.name.translation = [0, height + 8]
    m.name.font.size = 13
    if content.wide then m.name.font.size = 14
    m.top.FindNode("overview").width = width : m.top.FindNode("overview").translation = [0, height + 31]
    m.top.FindNode("overview").visible = content.wide : m.top.FindNode("overview").text = content.overview
    m.posterSize = [width,height]
    mask = m.top.FindNode("mask") : mask.maskSize = [width * m.maskPixelScale,height * m.maskPixelScale] : mask.maskUri = "pkg:/images/poster-mask.png"
    if content.wide then mask.maskUri = "pkg:/images/wide-mask.png"
    m.top.FindNode("outline").uri = outline : m.top.FindNode("outline").width = width + 12 : m.top.FindNode("outline").height = height + 12
    m.top.FindNode("progressBg").width = width : m.top.FindNode("progressBg").translation = [0, height - 4]
    m.top.FindNode("progress").translation = [0, height - 4]
    m.top.FindNode("saved").translation = [width - 31, 5] : m.top.FindNode("saved").visible = content.saved
    m.top.FindNode("glow").width = width + 16 : m.top.FindNode("glow").translation = [-8, height - 10]
    m.top.FindNode("cardVisual").scaleRotateCenter = [width / 2, height / 2]
    noteX = 0 : avatar = content.noteAvatar <> ""
    m.top.FindNode("noteAvatar").uri = content.noteAvatar
    m.top.FindNode("noteAvatar").visible = avatar : m.top.FindNode("noteAvatarCover").visible = avatar
    m.top.FindNode("noteAvatar").translation = [0, height + 33] : m.top.FindNode("noteAvatarCover").translation = [0, height + 33]
    if avatar then noteX = 22
    m.top.FindNode("note").translation = [noteX, height + 31] : m.top.FindNode("note").width = width - noteX : m.top.FindNode("note").text = content.note
    m.top.FindNode("badge").text = ""
    m.top.FindNode("progress").width = width * content.progress
    m.top.FindNode("progressBg").visible = content.progress > 0
end sub
sub cachedArtworkReady()
    if m.poster.loadStatus = "ready" or m.top.itemContent = invalid then return
    role = "poster"
    if m.top.itemContent.wide then role = "episode"
    uri = DArtworkUri(m.top.itemContent.hdPosterUrl,role)
    if Left(uri,9) = "cachefs:/" and m.poster.uri <> uri then m.poster.uri = uri
end sub
sub posterLoaded()
    if m.poster.loadStatus = "failed" then m.global.artworkFailedUri = m.posterSource
    if m.poster.loadStatus = "failed" and m.posterFallback <> "" and m.poster.uri <> m.posterFallback
        ' cachefs may be reclaimed by Roku; provider size variants can also disappear.
        fallback = m.posterFallback : m.posterFallback = "" : m.poster.uri = fallback
    end if
end sub
sub showOverview()
    if m.top.itemContent <> invalid then m.top.FindNode("overview").text = m.top.itemContent.overview
end sub
sub showFocus()
    amount = m.top.focusPercent * m.top.rowFocusPercent
    if not m.top.rowListHasFocus then amount = 0
    if m.top.gridHasFocus then amount = m.top.focusPercent
    m.top.FindNode("outline").opacity = 0
    m.top.FindNode("glow").opacity = amount
    grow = 1 + .045 * amount
    m.top.FindNode("cardVisual").scale = [grow, grow]
    floating = amount >= .99
    if floating <> m.floating
        animation = m.top.FindNode("floatAnimation")
        if floating then animation.control = "start" else animation.control = "stop" : m.top.FindNode("floatVisual").translation = [0, 0]
        m.floating = floating
    end if
end sub

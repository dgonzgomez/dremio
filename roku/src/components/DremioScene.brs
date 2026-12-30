sub init()
    m.top.backgroundColor = "0x070c09ff" : m.top.backgroundURI = ""
    m.state = DLoad() : m.pageName = "Home" : m.mode = "browse" : m.rowsData = [] : m.pool = DBundled()
    m.browsePool = m.pool : m.recCatalogs = DRecSeed(m.pool)
    mexican = ParseJson(ReadAsciiFile("pkg:/data/mexican-cinema.json"))
    m.recCatalogs["movie/x-mexican-cinema"] = DNormalized(DList(DGet(mexican,"metas",[])),"movie")
    m.recommendationContext = DRecContext(m.recCatalogs)
    m.token = 0 : m.jobCounter = 0 : m.workers = {} : m.stack = [] : m.season = 0 : m.heroItems = [] : m.heroCandidates = []
    m.playing = false : m.choices = [] : m.choiceIndex = 0 : m.lastPosition = 0.0 : m.lastDuration = 0.0 : m.persistedAt = 0
    for each name in ["background", "page", "heroHeader", "eyebrow", "title", "info", "description", "actions", "heroActions", "heroTimer", "rows", "settings", "status", "sidebar", "nav", "sideBackground", "brandTitle", "video", "playerHud", "playerTitle", "playerStatus", "playerTimeline", "playerBack", "loadingOverlay", "loadingLabel", "spinnerAnimation", "playerTime", "playerButtons", "hideControls", "saveTimer", "watchdog", "refreshTimer", "toast", "toastTimer"]
        m[name] = m.top.FindNode(name)
    end for
    shelfFont = CreateObject("roSGNode", "Font") : shelfFont.uri = "pkg:/fonts/Roboto-Medium.ttf" : shelfFont.size = 20
    m.rows.rowLabelFont = shelfFont
    m.nav.ObserveField("itemSelected", "navSelected") : m.nav.ObserveField("focusedChild", "navFocus")
    m.rows.ObserveField("requestSidebar", "focusNav") : m.rows.ObserveField("requestHeader", "focusHeader")
    m.rows.ObserveField("picked", "rowSelected") : m.rows.ObserveField("rowItemFocused", "rowFocused")
    m.heroActions.ObserveField("buttonSelected", "heroSelected") : m.heroTimer.ObserveField("fire", "rotateHero")
    m.heroActions.ObserveField("requestNext", "nextFeatured")
    m.actions.ObserveField("buttonSelected", "actionSelected") : m.settings.ObserveField("action", "settingActivated") : m.settings.ObserveField("requestSidebar", "focusNav")
    m.top.ObserveField("focusedChild", "sceneFocusChanged")
    m.video.ObserveField("state", "videoState") : m.video.ObserveField("position", "videoPosition") : m.video.ObserveField("duration", "videoDuration")
    m.playerButtons.ObserveField("buttonSelected", "playerAction") : m.hideControls.ObserveField("fire", "hideHud")
    m.playerBack.icons = ["back"] : m.playerBack.buttons = ["Back"] : m.playerBack.ObserveField("buttonSelected", "exitPlayer")
    m.playerTimeline.ObserveField("requestSeek", "timelineSeek") : m.playerTimeline.ObserveField("requestToggle", "timelineToggle")
    m.saveTimer.ObserveField("fire", "saveProgress") : m.watchdog.ObserveField("fire", "playbackTimeout")
    m.refreshTimer.ObserveField("fire", "refreshPage") : m.toastTimer.ObserveField("fire", "hideToast")
    m.audioGuard = m.top.FindNode("audioGuard") : m.audioGuard.ObserveField("fire", "checkAudio")
    m.grid = m.top.FindNode("grid") : m.searchChip = m.top.FindNode("searchChip") : m.seasonBar = m.top.FindNode("seasonBar") : m.detailBack = m.top.FindNode("detailBack")
    m.grid.ObserveField("requestSidebar", "gridSidebar") : m.grid.ObserveField("requestHeader", "focusHeader") : m.grid.ObserveField("picked", "gridSelected")
    m.searchChip.ObserveField("buttonSelected", "editSearch") : m.seasonBar.ObserveField("buttonSelected", "seasonSelected")
    m.detailBack.icons = ["back"] : m.detailBack.buttons = ["Back"] : m.detailBack.ObserveField("buttonSelected", "detailGoBack")
    m.choiceSheet = m.top.FindNode("choiceSheet") : m.choiceSheet.ObserveField("itemSelected", "optionChosen") : m.choiceSheet.ObserveField("cancelled", "choiceCancelled")
    m.searchView = m.top.FindNode("searchView") : m.searchDelay = m.top.FindNode("searchDelay")
    m.searchView.ObserveField("changed", "searchChanged") : m.searchView.ObserveField("submit", "submitSearch")
    m.searchView.ObserveField("requestSidebar", "focusNav") : m.searchView.ObserveField("requestResults", "searchResults")
    m.searchDelay.ObserveField("fire", "runSearch")
    m.searchView.ObserveField("collapsed","layoutSearchResults")
    m.detailPreload = m.top.FindNode("detailPreload") : m.detailPreload.ObserveField("fire", "preloadDetail")
    m.grid.ObserveField("itemFocused", "preloadFocused")
    m.artworkPreload = m.top.FindNode("artworkPreload") : m.artworkPreload.ObserveField("fire","preloadArtwork")
    availability = ParseJson(ReadAsciiFile("pkg:/data/artwork-availability.json"))
    m.global.AddFields({artworkCache: {}, artworkLocalReads: 0, artworkAvailability: availability, artworkMissingPaths: {}})
    m.global.AddField("artworkFailedUri","string",true)
    m.global.ObserveField("artworkFailedUri","checkFailedArtwork")
    m.global.ObserveField("artworkMissingPaths","missingArtworkChanged")
    m.global.ObserveField("artworkCache","cachedArtworkChanged")
    m.background.ObserveField("loadStatus","backgroundLoaded")
    m.background.AddHeader("User-Agent","Dremio/0.6 (Roku)")
    m.artworkWorker = CreateObject("roSGNode","ArtworkTask") : m.artworkWorker.request = [] : m.artworkWorker.ObserveField("stats","artworkCacheIdle") : m.artworkWorker.control = "RUN"
    m.profileHeader = m.top.FindNode("profileHeader") : m.profileAction = m.top.FindNode("profileAction")
    m.profileAction.ObserveField("buttonSelected", "openProfile")
    m.pageCache = {} : m.detailCache = {} : m.pageOrder = [] : m.detailOrder = []
    m.top.FindNode("launchReady").ObserveField("fire", "launchReady")
    m.top.FindNode("launchFade").ObserveField("state", "launchFaded")
    buildNav() : showPage("Home") : m.refreshTimer.control = "start"
    m.top.FindNode("launchReady").control = "start"
end sub

sub onLaunch()
    args = m.top.launchArgs
    if args = invalid then return
    if DGet(args, "dremioUI") <> invalid and CreateObject("roAppInfo").GetID() = "dev"
        shelves = []
        for each row in m.rowsData
            kinds = {}
            for each item in row.items
                kind = DText(DGet(item,"type"))
                if kind <> "" then kinds[kind] = true
            end for
            shelves.Push({title: row.title, kinds: kinds.Keys()})
            if shelves.Count() >= 4 then exit for
        end for
        print "Dremio shelf diagnostics: "; FormatJson({shelves: shelves, eyebrowVisible: m.eyebrow.visible})
        print "Dremio artwork diagnostics: "; FormatJson(m.artworkWorker.stats)
        print "Dremio artwork display: "; FormatJson({localReads: m.global.artworkLocalReads, cachedBackground: Left(m.background.uri,9) = "cachefs:/", backgroundReady: m.background.loadStatus, sourceHost: artworkHost(DText(DGet(m,"backgroundOriginal"))), featured: m.heroItems.Count()})
        print "Dremio UI diagnostics: "; FormatJson({page: m.pageName, mode: m.mode, nav: m.nav.IsInFocusChain(), navIndex: m.nav.itemFocused, decades: m.nav.decades, grid: m.grid.IsInFocusChain(), gridIndex: m.grid.itemFocused, rows: m.rows.IsInFocusChain(), rowIndex: m.rows.rowItemFocused, rowTarget: m.rows.targetPosition, season: m.season, seasonButtons: DList(m.seasonBar.buttons).Count(), detailRows: m.rowsData.Count(), summariesReady: DGet(DGet(m,"detail",{}),"summariesChecked",false), seasonFocus: m.seasonBar.IsInFocusChain(), actions: m.actions.IsInFocusChain(), choice: m.choiceSheet.visible, hero: m.heroActions.IsInFocusChain(), keyboard: m.searchView.IsInFocusChain(), query: DText(DGet(m, "searchQuery")), profile: m.state.letterboxd, friends: m.state.friends.Count(), loading: m.loadingOverlay.visible, playing: m.playing, pageVisible: m.page.visible, sideVisible: m.sidebar.visible, videoVisible: m.video.visible, launchVisible: m.top.FindNode("launchCover").visible, description: {height: m.description.height, width: m.description.width, wrap: m.description.wrap, lines: m.description.wrappedLines, measured: DWrappedLines(m.description.text,540,15)}})
        return
    end if
    if DGet(args, "dremioProfile") <> invalid and CreateObject("roAppInfo").GetID() = "dev"
        showSettings() : request({action: "profile", input: args.dremioProfile}) : return
    end if
    if DGet(args, "dremioImport") <> invalid and CreateObject("roAppInfo").GetID() = "dev"
        request({action: "following", user: m.state.letterboxd}) : return
    end if
    if DGet(args, "dremioAudio") <> invalid and CreateObject("roAppInfo").GetID() = "dev"
        device = CreateObject("roDeviceInfo") : capabilities = {}
        for each codec in ["aac", "ac3", "eac3", "dts", "opus", "flac", "mp3"]
            capabilities[codec] = device.CanDecodeAudio({codec: codec})
        end for
        print "Dremio audio diagnostics: "; FormatJson({format: m.video.audioFormat, muted: m.video.mute, selected: m.video.audioTrack, current: m.video.currentAudioTrack, tracks: m.video.availableAudioTracks, samples: m.video.positionInfo, output: device.GetAudioOutputChannel(), capabilities: capabilities})
        return
    end if
    smoke = DText(DGet(args, "dremioSmoke"))
    if (smoke = "flower" or smoke = "audio") and CreateObject("roAppInfo").GetID() = "dev"
        cancelJobs() : m.smoke = true
        m.detail = {id: "test:flower", type: "movie", name: "Flower · playback check", genres: []}
        m.playVideoId = m.detail.id : m.resumeVideo = "" : m.choiceIndex = 0 : m.subtitles = []
        m.choices = [{url: "https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4", quality: "1080p", label: "Public CC0 sample · native Roku playback", provider: "Playback check", headers: {}}]
        if smoke = "audio"
            m.detail.name = "Audio check · Big Buck Bunny" : m.playVideoId = "test:audio"
            m.choices = [{url: "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8", quality: "Auto", format: "hls", label: "HLS AAC stereo · audio check", provider: "Playback check", headers: {}}]
        end if
        startChoice() : return
    end if
    m.smoke = false
    if DGet(args, "dremioAddon") <> invalid and CreateObject("roAppInfo").GetID() = "dev"
        showSettings() : m.status.text = "Connecting add-on…"
        request({action: "addon", input: args.dremioAddon}) : return
    end if
    id = DText(DGet(args, "contentId")) : kind = DText(DGet(args, "mediaType", "movie"))
    if id <> "" and DMatches(id, "^tt[0-9]+(:[0-9]+:[0-9]+)?$")
        parts = id.Split(":") : meta = {id: parts[0], type: kind, name: "Loading…"}
        if parts.Count() > 1 then meta.resumeVideo = id
        openDetail(meta)
    end if
end sub

function contentItem(meta as object) as object
    node = CreateObject("roSGNode", "ContentNode")
    node.title = DText(DGet(meta, "name", DGet(meta, "title", ""))) : node.hdPosterUrl = DText(DGet(meta, "poster", DGet(meta, "thumbnail", "")))
    progress = DNum(DGet(meta, "progress"))
    history = DGet(m.state.history, meta.id, {})
    if DNum(DGet(history, "duration")) > 0 then progress = DClamp(history.position / history.duration, 0, 1)
    node.AddFields({meta: meta, overview: DText(DGet(meta, "overview", DGet(meta, "description", ""))), progress: progress, badge: DText(DGet(meta, "badge")), note: DText(DGet(meta, "note")), noteAvatar: DText(DGet(meta, "noteAvatar")), saved: m.state.saved.DoesExist(meta.id), wide: DGet(meta, "episodeId") <> invalid})
    return node
end function

sub buildNav()
    labels = ["Link Letterboxd", "Search", "Home", "Orbit", "Movies", "Series", "Lookback", "My List", "Settings"]
    icons = ["profile", "search", "home", "orbit", "movies", "series", "lookback", "list", "settings"]
    root = CreateObject("roSGNode", "ContentNode")
    for i = 0 to labels.Count() - 1
        item = CreateObject("roSGNode", "ContentNode") : item.title = labels[i]
        if i = 0 and m.state.letterboxd <> "" then item.title = DText(DGet(m.state.lbMe, "name", m.state.letterboxd))
        item.hdPosterUrl = "pkg:/images/" + icons[i] + ".png"
        if i = 0 and DText(DGet(m.state.lbMe, "avatar")) <> "" then item.hdPosterUrl = m.state.lbMe.avatar
        item.AddFields({selected: (labels[i] = m.pageName or (i = 0 and m.pageName = "History") or (i = 6 and m.mode = "lookback")) and m.mode <> "detail"})
        root.AppendChild(item)
    end for
    oldIndex = m.nav.itemFocused
    m.nav.content = root
    if oldIndex >= 0 then m.nav.jumpToItem = oldIndex
end sub

sub navFocus()
    open = m.nav.IsInFocusChain()
    m.nav.CallFunc("syncFocus")
    if open
        m.sideBackground.width = 212 : m.nav.clippingRect = [0, 0, 212, 720] : m.brandTitle.visible = true
    else
        m.sideBackground.width = 76 : m.nav.clippingRect = [0, 0, 76, 720] : m.brandTitle.visible = false
    end if
end sub

sub focusNav()
    m.nav.SetFocus(true) : navFocus()
end sub

sub focusRows()
    m.pageFocus = "rows"
    m.top.FindNode("cast").visible = false
    if m.pageName = "History" then m.profileHeader.translation = [0,-300]
    if m.grid.visible
        if m.gridData.Count() > 0 then m.grid.SetFocus(true) else if m.searchChip.visible then m.searchChip.SetFocus(true) else focusNav()
        if m.grid.IsInFocusChain() then preloadFocused()
        navFocus() : return
    end if
    if m.mode = "detail" or m.mode = "lookback" or (m.mode = "browse" and (m.pageName = "Home" or m.pageName = "Movies" or m.pageName = "Series" or m.pageName = "Orbit"))
        m.heroHeader.translation = [0, -448] : m.rows.translation = [117, 100] : m.background.opacity = .15 : m.heroActions.visible = false
        m.detailBack.visible = false
        if m.seasonBar.visible then m.seasonBar.translation = [124, 60] : m.rows.translation = [117, 122]
    else
        m.heroHeader.translation = [0, 0] : m.rows.translation = [117, 220]
        m.description.visible = false : m.info.visible = false : m.title.translation = [124, 90]
    end if
    if m.rowsData.Count() > 0 then m.rows.SetFocus(true) else focusNav()
    if m.rows.IsInFocusChain() then preloadFocused()
    navFocus()
end sub

sub navSelected()
    index = m.nav.itemSelected
    if m.nav.decades
        if index = 1 then m.nav.decades = false : m.nav.jumpToItem = 6 : return
        if index = 10 then m.nav.decades = false : showSettings() : return
        if index >= 2 and index <= 9
            decade = 1940 + (index - 2) * 10 : m.nav.decades = false : m.nav.jumpToItem = 6
            openDecade(decade) : return
        end if
    end if
    if index = 0
        if m.state.letterboxd = "" then showSettings() else showPage("History")
    else if index = 1
        showSearch()
    else if index = 6
        m.nav.decades = true : m.nav.jumpToItem = 2 : navFocus()
    else if index = 8
        showSettings()
    else
        pages = {"2": "Home", "3": "Orbit", "4": "Movies", "5": "Series", "7": "My List"}
        showPage(pages[DText(index)])
    end if
end sub

sub openDecade(decade as integer)
    m.nav.SetFocus(false)
    resetPage() : m.mode = "lookback" : m.pageName = "Lookback · " + DText(decade) + "s"
    buildNav()
    m.title.text = "The " + DText(decade) + "s" : m.eyebrow.text = "Lookback"
    setRows([]) : m.status.text = "Loading this decade…" : m.awaitingPageFocus = true
    m.top.FindNode("pageFocusAnchor").SetFocus(true) : navFocus() : setLoading(true) : request({action: "lookback", decade: decade})
end sub

sub cancelJobs()
    m.token++
    for each key in m.workers
        m.workers[key].UnobserveField("result") : m.workers[key].control = "STOP"
    end for
    m.workers = {}
end sub

sub request(job as object)
    job.token = m.token : job.state = m.state
    if job.action = "page" then job.catalogs = m.recCatalogs
    worker = CreateObject("roSGNode", "DataTask") : worker.job = job
    m.jobCounter++ : key = job.action + DText(m.jobCounter) : worker.AddFields({jobKey: key})
    worker.ObserveField("result", "jobFinished") : m.workers[key] = worker : worker.control = "RUN"
end sub

sub resetPage()
    m.detailPreload.control = "stop" : m.preloadCandidate = invalid : m.summaryRequested = ""
    m.artworkPreload.control = "stop" : m.artworkWorker.request = []
    m.profileHeader.visible = false : m.pageHeroes = [] : m.rows.content = invalid : m.rowSignatures = []
    setLoading(false)
    m.searchView.visible = false : m.searchView.collapsed = false : m.searchDelay.control = "stop"
    m.searchInFlight = false : m.searchComplete = false : m.searchWantsResults = false
    m.top.FindNode("heroDots").visible = false
    m.heroHeader.visible = true
    m.grid.numRows = 1 : m.grid.numColumns = 6 : m.grid.itemSize = [164, 286] : m.grid.itemSpacing = [0, 0]
    m.grid.visible = false : m.searchChip.visible = false : m.seasonBar.visible = false : m.detailBack.visible = false : m.title.visible = true : m.title.font.size = 46
    m.top.FindNode("cast").visible = false : m.hasCast = false
    cancelJobs() : m.rows.visible = true : m.settings.visible = false : m.actions.visible = false : m.heroActions.visible = false : m.heroTimer.control = "stop"
    m.description.visible = true : m.description.height = 84 : m.info.visible = true : m.rows.translation = [117, 448]
    m.heroHeader.translation = [0, 0] : m.background.opacity = 1 : m.title.translation = [124, 140] : m.eyebrow.visible = false
    m.status.text = "" : m.description.text = "" : m.info.text = "" : m.background.uri = ""
end sub

sub showPage(name as string)
    resetPage() : m.mode = "browse" : m.pageName = name : m.stack = [] : buildNav()
    if name = "Home" or name = "Movies" or name = "Series" then m.pool = m.browsePool
    m.title.text = name : m.eyebrow.text = "dremio" : m.loadedPage = false : m.loadedHero = false
    local = DLocalRows(name, m.state)
    cached = m.pageCache.DoesExist(name) and name <> "My List"
    if cached
        if DNum(DGet(m.pageCache[name],"day")) <> DCivilDay() then cached = false
    end if
    if cached then local = m.pageCache[name].rows : m.pageHeroes = DList(DGet(m.pageCache[name], "heroes", []))
    if not cached and name <> "My List" and name <> "History" and name <> "Orbit"
        local = DCombineRows(DInitialBrowseRows(name,m.state,m.pool,m.recommendationContext,false), name)
    end if
    setRows(local)
    if name = "Home" or name = "Movies" or name = "Series" or (name = "Orbit" and m.pageHeroes.Count() > 0)
        setupFeatured(true)
    else if name = "History"
        showProfile() : m.profileAction.SetFocus(true) : navFocus()
    else
        focusRows()
    end if
    if name = "Orbit" and local.Count() = 0 then setLoading(true) : m.nav.SetFocus(false) : m.top.FindNode("pageFocusAnchor").SetFocus(true) : navFocus()
    if name = "My List"
        m.status.text = "Select a title to play or remove it from My List."
    else if not cached
        m.status.text = "" : request({action: "page", page: name})
    end if
end sub

sub refreshPage()
    if not m.playing and m.mode = "browse" and not hasDialog()
        request({action: "page", page: m.pageName})
    end if
end sub

sub setRows(rows as object)
    signatures = []
    for each row in rows
        if row.items.Count() > 0
            signature = row.title
            for each meta in row.items : signature += "|" + meta.id + ":" + DText(DGet(meta, "note")) : end for
            signatures.Push(signature)
        end if
    end for
    appendOnly = m.rows.content <> invalid and m.mode <> "search" and m.pageName <> "My List"
    old = DList(DGet(m, "rowSignatures", []))
    if old.Count() > signatures.Count() then appendOnly = false
    if appendOnly
        for i = 0 to old.Count() - 1
            if signatures[i] <> old[i] then appendOnly = false : exit for
        end for
    end if
    previousCount = 0 : root = CreateObject("roSGNode", "ContentNode")
    if appendOnly then root = m.rows.content : previousCount = root.GetChildCount()
    m.rowsChanged = not appendOnly
    m.rowSignatures = signatures
    m.rowsData = [] : sizes = [] : heights = [] : labels = [] : spacing = []
    for each row in rows
        if row.items.Count() > 0
            if m.rowsData.Count() >= previousCount
                section = CreateObject("roSGNode", "ContentNode") : section.title = row.title
                for each meta in row.items : section.AppendChild(contentItem(meta)) : end for
                root.AppendChild(section)
            end if
            m.rowsData.Push(row)
            labels.Push(row.title <> "")
            if DGet(row.items[0], "episodeId") <> invalid
                sizes.Push([258.5,226]) : heights.Push(232) : spacing.Push([4,0])
            else
                noted = false
                for each meta in row.items
                    if DText(DGet(meta,"note")) <> "" then noted = true : exit for
                end for
                itemHeight = 266 : rowHeight = 310
                if noted then itemHeight = 286 : rowHeight = 330
                sizes.Push([164,itemHeight]) : heights.Push(rowHeight) : spacing.Push([0,0])
            end if
        end if
    end for
    m.rows.rowItemSize = sizes : m.rows.rowHeights = heights : m.rows.showRowLabel = labels : m.rows.rowItemSpacing = spacing
    if not appendOnly then m.rows.content = root
    if m.mode = "search" or m.pageName = "My List"
        m.gridData = [] : gridRoot = CreateObject("roSGNode", "ContentNode")
        for each row in m.rowsData
            for each meta in row.items : m.gridData.Push(meta) : gridRoot.AppendChild(contentItem(meta)) : end for
        end for
        m.grid.visible = m.gridData.Count() > 0 : m.rows.visible = false
        m.title.font.size = 34 : m.title.translation = [124, 110] : m.grid.translation = [117, 180]
        if m.mode = "search" and m.pageName = "Search"
            m.title.visible = false : m.searchChip.visible = false : m.grid.numRows = 2
            layoutSearchResults()
        end if
        m.grid.content = gridRoot
    end if
    if m.rowsData.Count() = 0 then m.status.text = "Nothing here yet."
end sub

function focusedMeta() as dynamic
    if m.grid.visible
        index = m.grid.itemFocused
        if index >= 0 and index < m.gridData.Count() then return m.gridData[index] else return invalid
    end if
    position = m.rows.rowItemFocused
    if position.Count() < 2 then return invalid
    if position[0] < 0 or position[0] >= m.rowsData.Count() then return invalid
    if position[1] < 0 or position[1] >= m.rowsData[position[0]].items.Count() then return invalid
    return m.rowsData[position[0]].items[position[1]]
end function

sub gridSelected()
    index = m.grid.picked
    if index >= 0 and index < m.gridData.Count() then openDetail(m.gridData[index])
end sub

sub editSearch()
    m.searchView.CallFunc("focusKeyboard") : navFocus()
end sub

sub showSearch(query = "" as string)
    resetPage() : m.mode = "search" : m.pageName = "Search" : m.searchQuery = query
    m.heroHeader.visible = false : m.searchView.visible = true : m.searchView.query = query
    setRows([]) : m.searchChip.visible = false : m.searchView.CallFunc("focusKeyboard") : buildNav() : navFocus()
    if query <> "" then runSearch()
end sub

sub searchChanged()
    query = m.searchView.query.Trim()
    if query = m.searchQuery then return
    m.searchQuery = query : m.searchWantsResults = false : m.searchInFlight = false : m.searchComplete = false
    cancelJobs() : m.searchDelay.control = "stop"
    setRows([]) : m.status.text = ""
    if query <> "" then m.searchDelay.control = "start"
end sub

sub runSearch()
    if m.mode <> "search" or not m.searchView.visible then return
    query = m.searchView.query.Trim()
    if query = "" or m.searchInFlight or m.searchComplete then return
    m.searchQuery = query : m.searchInFlight = true
    request({action: "search", query: query})
end sub

sub submitSearch()
    m.searchDelay.control = "stop" : runSearch() : searchResults()
end sub

sub searchResults()
    if m.gridData.Count() > 0
        m.searchView.collapsed = true : layoutSearchResults()
        m.grid.SetFocus(true) : m.searchWantsResults = false : navFocus()
    else
        m.searchWantsResults = not m.searchComplete and m.searchView.query.Trim() <> ""
    end if
end sub

sub layoutSearchResults()
    if m.mode <> "search" or m.pageName <> "Search" then return
    index = m.grid.cursor
    if m.searchView.collapsed
        m.grid.numColumns = 6 : m.grid.translation = [117,68]
    else
        m.grid.numColumns = 4 : m.grid.translation = [497,68]
    end if
    if index >= 0 and index < DList(DGet(m,"gridData",[])).Count() then m.grid.targetIndex = index
end sub

sub seasonSelected()
    index = m.seasonBar.buttonSelected
    if index < m.seasons.Count() then m.season = m.seasons[index] : renderDetail() : m.seasonBar.SetFocus(true)
end sub

sub detailGoBack()
    onKeyEvent("back", true)
end sub

sub showHero(meta as object)
    m.title.text = DText(DGet(meta, "name")) : m.backgroundOriginal = DText(DGet(meta,"background"))
    m.background.uri = DArtworkUri(m.backgroundOriginal,"background")
    m.description.height = 72 : m.description.numLines = 0 : m.description.maxLines = 3
    m.description.ellipsizeOnBoundary = true
    m.description.text = DText(DGet(meta, "description", DGet(meta, "overview", "")))
    info = DText(DGet(meta, "releaseInfo", DGet(meta, "year", "")))
    genres = DList(DGet(meta, "genres", []))
    if genres.Count() > 0 then info += "   •   " + genres[0]
    if DText(DGet(meta, "imdbRating")) <> "" then info += "   •   IMDb " + DText(meta.imdbRating)
    if m.mode = "detail" and DText(DGet(meta, "runtime")) <> "" then info += "   •   " + DText(meta.runtime)
    m.info.text = info
    width = DTextWidth(m.title.text, 46, true) : size = 46
    if width > 540 then size = DClamp(46 * 540 / width, 24, 46)
    m.title.font.size = size : m.title.width = 540 : m.title.height = 58
    if m.mode <> "detail"
        m.title.translation = [124, 149] : m.info.translation = [124, 217] : m.description.translation = [124, 247] : m.description.height = 72 : m.description.numLines = 0
    end if
end sub

sub checkFailedArtwork(event as object)
    url = DText(event.GetData())
    if DPublicArtwork(url) then m.artworkWorker.check = url
end sub

sub backgroundLoaded()
    if m.background.loadStatus = "failed" and DText(DGet(m,"backgroundOriginal")) <> "" then m.artworkWorker.check = DArtworkUrl(m.backgroundOriginal,"background")
end sub

sub cachedArtworkChanged()
    if m.mode = "browse" or m.mode = "lookback" then refreshFeaturedArtwork(false)
    if m.background.loadStatus <> "ready" and DText(DGet(m,"backgroundOriginal")) <> ""
        uri = DArtworkUri(m.backgroundOriginal,"background")
        if Left(uri,9) = "cachefs:/" and m.background.uri <> uri then m.background.uri = uri
    end if
end sub

sub missingArtworkChanged()
    m.pageCache = {} : m.pageOrder = []
    if m.mode = "detail" or m.playing then return
    rows = [] : position = m.rows.cursor : inRows = m.rows.IsInFocusChain()
    for each row in m.rowsData
        items = []
        for each meta in row.items
            keep = DHasArtwork(meta)
            if row.title = "Recommended" or row.title = "Recommended for You" then keep = keep and DHasArtwork(meta,"background")
            if row.title = "Continue Watching" or m.pageName = "My List" or m.pageName = "History" then keep = true
            if keep then items.Push(meta)
        end for
        if items.Count() > 0 then rows.Push(DRow(row.title,items))
    end for
    setRows(rows)
    if inRows and m.rowsData.Count() > 0 and position.Count() = 2
        r = DClamp(position[0],0,m.rowsData.Count() - 1)
        m.rows.targetPosition = [r,DClamp(position[1],0,m.rowsData[r].items.Count() - 1)] : focusRows()
    end if
    if m.pageName = "Home" or m.pageName = "Movies" or m.pageName = "Series" then setupFeatured(false)
end sub

sub rowFocused()
    meta = focusedMeta()
    if meta = invalid then return
    scheduleDetailPreload(meta)
    if m.rows.IsInFocusChain() then return
    if m.mode = "lookback" or (m.mode = "browse" and (m.pageName = "Home" or m.pageName = "Movies" or m.pageName = "Series" or m.pageName = "Orbit"))
        m.heroActions.visible = false
        showHero(meta) : m.eyebrow.text = m.pageName
        if DGet(meta, "episode") <> invalid
            episode = meta.episode
            m.info.text += "  ·  S" + DText(DGet(episode, "season")) + " E" + DText(DGet(episode, "episode"))
        end if
    else if m.mode = "detail" and DGet(meta, "episodeId") <> invalid
        m.description.text = DText(DGet(meta, "overview", DGet(meta, "description", "")))
    end if
end sub

sub preloadFocused()
    meta = focusedMeta()
    if meta <> invalid then scheduleDetailPreload(meta)
end sub

function artworkFocusedMeta() as dynamic
    if m.heroActions.IsInFocusChain() and DGet(m,"heroItems",[]).Count() > 0 then return m.heroItems[m.heroIndex]
    return focusedMeta()
end function

function showArtworkImages(meta as object) as object
    images = [{url: DText(DGet(meta,"background")), role: "background"}]
    episodes = DPlayableEpisodes(meta) : season = -1 : count = 0
    for each ep in episodes
        if DNum(DGet(ep,"season")) > 0 then season = DNum(ep.season) : exit for
    end for
    history = DGet(m.state.history,meta.id,{}) : video = DText(DGet(history,"video"))
    for each ep in episodes
        if ep.id = video then season = DNum(DGet(ep,"season")) : exit for
    end for
    for each ep in episodes
        if DNum(DGet(ep,"season")) = season
            images.Push({url: DText(DGet(ep,"thumbnail")), role: "episode"}) : count++
            if count >= 4 then exit for
        end if
    end for
    return images
end function

sub preloadShowArtwork(meta as object)
    if DGet(m,"heroAuditPending",false) then return
    selected = artworkFocusedMeta()
    if selected = invalid then return
    if selected.id = meta.id then m.artworkWorker.request = showArtworkImages(meta)
end sub

sub preloadArtwork()
    if DGet(m,"heroAuditPending",false) then return
    if m.playing or m.nav.IsInFocusChain() then return
    images = [] : selected = artworkFocusedMeta()
    if selected <> invalid and m.mode <> "detail"
        images.Push({url: DText(DGet(selected,"background")),role: "background"})
        if m.detailCache.DoesExist(selected.id) then images.Append(showArtworkImages(m.detailCache[selected.id]))
    end if
    if m.grid.IsInFocusChain()
        start = m.grid.cursor + m.grid.numColumns * 2
        for i = start to DClamp(start + 5,start,m.gridData.Count() - 1)
            if i < m.gridData.Count() then images.Push({url: DText(DGet(m.gridData[i],"poster")),role:"poster"})
        end for
    else if m.rows.IsInFocusChain() or m.mode = "detail"
        position = m.rows.cursor
        if position.Count() <> 2 then position = [0,0]
        if m.mode = "detail" and not m.rows.IsInFocusChain() then position = [0,0]
        for each rowIndex in [position[0],position[0] + 2]
            if rowIndex >= 0 and rowIndex < m.rowsData.Count()
                start = 0
                if rowIndex = position[0] then start = position[1] + 6
                items = m.rowsData[rowIndex].items
                for i = start to DClamp(start + 5,start,items.Count() - 1)
                    if i < items.Count()
                        role = "poster"
                        if DGet(items[i],"episodeId") <> invalid then role = "episode"
                        images.Push({url: DText(DGet(items[i],"poster")),role:role})
                    end if
                end for
            end if
        end for
    else if m.heroActions.IsInFocusChain()
        for offset = 1 to 2
            item = m.heroItems[(m.heroIndex + offset) Mod m.heroItems.Count()]
            images.Push({url: DText(DGet(item,"background")),role:"background"})
        end for
    end if
    m.artworkWorker.request = images
end sub

sub scheduleDetailPreload(meta as object)
    m.artworkPreload.control = "stop" : m.artworkPreload.control = "start"
    m.detailPreload.control = "stop" : m.preloadCandidate = invalid
    if m.mode = "detail" or m.playing then return
    ' One small public metadata request after a pause, never a request per key press.
    if DGet(meta, "type") <> "series" or m.detailCache.DoesExist(meta.id) then return
    m.preloadCandidate = {id: meta.id, type: meta.type}
    m.detailPreload.control = "start"
end sub

sub preloadDetail()
    if m.preloadCandidate = invalid or m.preloadWorker <> invalid then return
    if m.mode = "detail" or m.playing or m.nav.IsInFocusChain() then return
    meta = m.preloadCandidate
    if m.detailCache.DoesExist(meta.id) then return
    worker = CreateObject("roSGNode", "DataTask")
    worker.job = {action: "prefetchDetail", kind: meta.type, id: meta.id, token: 0}
    worker.ObserveField("result", "preloadedDetail") : m.preloadWorker = worker : m.preloadId = meta.id
    worker.control = "RUN"
end sub

sub preloadedDetail(event as object)
    result = event.GetData() : id = m.preloadId
    m.preloadWorker.UnobserveField("result") : m.preloadWorker = invalid : m.preloadId = ""
    if m.preloadCandidate <> invalid
        if m.preloadCandidate.id = id then m.preloadCandidate = invalid
    end if
    if DGet(result.value, "meta") <> invalid
        cacheDetail(result.value.meta)
        if m.mode <> "detail" and not m.playing then preloadShowArtwork(result.value.meta)
        if CreateObject("roAppInfo").GetID() = "dev" then print "Dremio detail preloaded: "; id
        if m.mode = "detail" and m.detail.id = id and not m.playing then acceptDetail(result.value.meta)
    else if m.mode = "detail" and m.detail.id = id and not m.playing
        ' A speculative failure must not leave an explicitly opened show waiting forever.
        request({action: "detail", kind: m.detail.type, id: id})
    end if
    if m.preloadCandidate <> invalid and m.mode <> "detail" then m.detailPreload.control = "start"
end sub

sub cacheDetail(meta as object)
    if not m.detailCache.DoesExist(meta.id)
        m.detailOrder.Push(meta.id)
        if m.detailOrder.Count() > 12 then m.detailCache.Delete(m.detailOrder.Shift())
    end if
    m.detailCache[meta.id] = meta
end sub

sub enrichEpisodes()
    if not DNeedsEpisodeSummaries(m.detail) or m.summaryRequested = m.detail.id then return
    m.summaryRequested = m.detail.id
    request({action: "episodeSummaries", meta: m.detail})
end sub

sub acceptDetail(meta as object)
    cacheDetail(meta)
    background = DText(DGet(m.detail, "background"))
    m.detail = DMerge(m.detail, meta)
    if background <> "" then m.detail.background = background
    showHero(m.detail) : m.status.text = "" : renderDetail(true)
    if m.detailClock <> invalid and CreateObject("roAppInfo").GetID() = "dev" then print "Dremio detail ready: "; m.detail.id; " "; m.detailClock.TotalMilliseconds(); "ms; episodes="; DList(DGet(m.detail,"videos",[])).Count()
    enrichEpisodes()
    if DGet(m, "autoPlayHero", false) then m.autoPlayHero = false : playTitle(m.detail.id)
end sub

sub applyEpisodeSummaries(meta as object)
    cacheDetail(meta)
    if m.mode <> "detail" or m.detail.id <> meta.id then return
    m.detail = DMerge(m.detail, meta) : byId = {}
    for each ep in DList(DGet(meta, "videos", [])) : byId[ep.id] = DText(DGet(ep,"overview",DGet(ep,"description",""))) : end for
    ' Update text only: preserve focus, scroll position, decoded posters, and button nodes.
    for r = 0 to m.rowsData.Count() - 1
        for c = 0 to m.rowsData[r].items.Count() - 1
            card = m.rowsData[r].items[c]
            if DGet(card,"episodeId") <> invalid and byId.DoesExist(card.episodeId)
                card.overview = byId[card.episodeId]
                node = m.rows.content.GetChild(r).GetChild(c) : node.overview = card.overview
            end if
        end for
    end for
    if m.detailClock <> invalid and CreateObject("roAppInfo").GetID() = "dev" then print "Dremio episode descriptions ready: "; meta.id; " "; m.detailClock.TotalMilliseconds(); "ms"
end sub

sub rowSelected()
    position = m.rows.picked
    if position.Count() < 2 then return
    if position[0] >= m.rowsData.Count() then return
    meta = m.rowsData[position[0]].items[position[1]]
    if DGet(meta, "episodeId") <> invalid then playTitle(meta.episodeId) else openDetail(meta)
end sub

sub openDetail(meta as object)
    m.detailClock = CreateObject("roTimespan")
    m.stack.Push({page: m.pageName, mode: m.mode, rows: m.rowsData, position: m.rows.cursor, gridPosition: m.grid.cursor, title: m.title.text, query: DGet(m, "searchQuery", ""), meta: DGet(m, "detail"), resumeVideo: DGet(m, "resumeVideo", ""), episodeView: DGet(m, "episodeView", false), season: DGet(m, "season", -1)})
    resetPage() : m.mode = "detail" : m.detail = meta : m.resumeVideo = DText(DGet(meta, "resumeVideo"))
    m.episodeView = m.resumeVideo <> ""
    if m.detailCache.DoesExist(meta.id) then m.detail = DMerge(meta, m.detailCache[meta.id])
    if DText(DGet(meta,"background")) <> "" then m.detail.background = meta.background
    m.season = -1 : showHero(m.detail) : m.eyebrow.text = "dremio" : m.status.text = "Loading details…"
    renderDetail() : buildNav()
    if m.detailCache.DoesExist(meta.id)
        if CreateObject("roAppInfo").GetID() = "dev" then print "Dremio detail ready (memory): "; meta.id; " "; m.detailClock.TotalMilliseconds(); "ms"
        enrichEpisodes()
    else if DGet(m,"preloadId", "") <> meta.id
        request({action: "detail", kind: DText(DGet(meta, "type", "movie")), id: meta.id})
    end if
end sub

sub renderDetail(keepFocus = false as boolean)
    preserveRows = keepFocus and m.rows.IsInFocusChain() : previousPosition = m.rows.rowItemFocused
    showDetailHero()
    height = 72
    m.description.height = height : m.description.numLines = 0 : m.description.translation = [124, 359 - height]
    m.info.translation = [124, 329 - height] : m.title.translation = [124, 261 - height]
    m.actions.visible = true : m.actions.translation = [124, 381]
    history = DGet(m.state.history, m.detail.id, {})
    playLabel = "Play"
    if DNum(DGet(history, "position")) > 0 then playLabel = "Resume"
    savedLabel = "My List" : savedIcon = "add"
    if m.state.saved.DoesExist(m.detail.id) then savedLabel = "In My List" : savedIcon = "check"
    m.actionCodes = ["play", "save"] : buttons = [playLabel, savedLabel]
    icons = ["play", savedIcon]
    if DGet(m.detail, "type") <> "series" and m.state.letterboxd <> ""
        buttons.Push("Log on Letterboxd") : m.actionCodes.Push("log") : icons.Push("star")
    end if
    m.actions.icons = icons : m.actions.primaryIndex = 0 : m.actions.minWidth = 82 : m.actions.buttons = buttons
    m.detailBack.visible = true
    rows = [] : episodes = DPlayableEpisodes(m.detail)
    if episodes.Count() > 0
        if m.season < 0
            m.season = DNum(DGet(episodes[0], "season"))
            for each episode in episodes
                if DNum(DGet(episode, "season")) > 0 then m.season = DNum(episode.season) : exit for
            end for
            if m.resumeVideo <> ""
                for each ep in episodes
                if ep.id = m.resumeVideo then m.season = DNum(DGet(ep, "season"))
                end for
            end if
        end if
        cards = []
        for each ep in episodes
            if DNum(DGet(ep, "season")) = m.season
                card = DMerge({}, ep) : card.episodeId = ep.id : card.id = ep.id
                card.name = "E" + DText(DGet(ep, "episode", "")) + " · " + DText(DGet(ep, "name", DGet(ep, "title", "Episode")))
                card.poster = DGet(ep, "thumbnail", DGet(m.detail, "poster", ""))
                progress = DGet(m.state.progress, ep.id, {})
                if DNum(DGet(progress, "duration")) > 0 then card.progress = progress.position / progress.duration
                cards.Push(card)
            end if
        end for
        seasonLabels = [] : m.seasons = [] : seenSeasons = {} : chosenSeason = 0
        for each ep in episodes
            key = DText(DGet(ep, "season"))
            if not seenSeasons.DoesExist(key) and (DNum(DGet(ep, "season")) > 0 or m.season = 0)
                if DNum(DGet(ep, "season")) = m.season then chosenSeason = m.seasons.Count()
                m.seasons.Push(DNum(DGet(ep, "season"))) : seasonLabels.Push("Season " + key) : seenSeasons[key] = true
            end if
        end for
        m.seasonBar.primaryIndex = chosenSeason : m.seasonBar.buttons = seasonLabels : m.seasonBar.visible = true
        for start = 0 to cards.Count() - 1 step 4
            chunk = []
            for c = start to DClamp(start + 3, start, cards.Count() - 1) : chunk.Push(cards[c]) : end for
            rows.Push(DRow("", chunk, chunk.Count()))
        end for
    end if
    similar = DSimilar(m.detail,m.pool,m.state,m.recommendationContext)
    if similar.Count() > 0 then rows.Push(DRow("More Like This", similar))
    setRows(rows)
    cast = DList(DGet(m.detail, "cast", [])) : castLabel = m.top.FindNode("cast")
    m.hasCast = DGet(m.detail, "type") <> "series" and cast.Count() > 0 : castLabel.visible = m.hasCast
    castLabel.text = "Starring  " + DTake(cast, 4).Join(" · ")
    if preserveRows
        if previousPosition.Count() = 2 and previousPosition[0] < m.rowsData.Count() then m.rows.targetPosition = [previousPosition[0], DClamp(previousPosition[1], 0, m.rowsData[previousPosition[0]].items.Count() - 1)]
        focusRows()
    else
        m.heroHeader.translation = [0, 0] : m.rows.translation = [117, 487] : m.background.opacity = 1 : m.pageFocus = "header"
        if castLabel.visible then m.rows.translation = [117, 527]
        if m.seasonBar.visible then m.seasonBar.translation = [124, 482] : m.rows.translation = [117, 555]
        m.actions.SetFocus(true)
    end if
    navFocus()
    m.artworkPreload.control = "stop" : m.artworkPreload.control = "start"
end sub

sub actionSelected()
    code = m.actionCodes[m.actions.buttonSelected]
    if code = "play"
        videoId = m.detail.id
        history = DGet(m.state.history, m.detail.id, {})
        if m.resumeVideo <> "" then videoId = m.resumeVideo
        if DGet(m.detail, "type") = "series"
            if m.resumeVideo = "" then videoId = DText(DGet(history, "video"))
            if videoId = ""
                episodes = DPlayableEpisodes(m.detail)
                if episodes.Count() = 0 then notify("No aired episodes are available.") : return
                videoId = episodes[0].id
                for each episode in episodes
                    if DNum(DGet(episode, "season")) > 0 then videoId = episode.id : exit for
                end for
            end if
        end if
        playTitle(videoId)
    else if code = "save"
        previous = DMerge({}, m.state.saved) : DToggleSaved(m.state, m.detail)
        if not persist() then m.state.saved = previous
        renderDetail()
    else if code = "season"
        labels = [] : m.seasons = [] : seen = {}
        for each ep in DPlayableEpisodes(m.detail)
            season = DNum(DGet(ep, "season")) : key = DText(season)
            if not seen.DoesExist(key) then seen[key] = true : labels.Push("Season " + key) : m.seasons.Push(season)
        end for
        options("season", "Choose a season", labels)
    else if code = "log"
        showLog()
    else if code = "genres"
        options("genre", "Browse a genre", DGenres(DText(DGet(m.detail, "type", "movie"))))
    end if
end sub

function persist() as boolean
    saved = DPersist(m.state)
    if not saved then notify("Couldn’t save changes. Local storage may be full; remove older history in Settings.")
    return saved
end function

sub jobFinished(event as object)
    result = event.GetData()
    if result.token <> m.token then return
    worker = event.GetRoSGNode()
    if not DGet(result, "partial", false) then m.workers.Delete(worker.jobKey)
    value = result.value : action = result.action
    if DGet(value, "error") <> invalid
        if action = "streams" or action = "preflight" then m.pendingPlay = false : setLoading(false) : restoreFocus()
        if action = "streams" and DGet(value, "noStreams", false)
            m.state.noStreams[m.detail.id] = DNow() : persist()
        end if
        m.status.text = value.error : notify(value.error)
        return
    end if
    if action = "page" or action = "lookback"
        if action = "page" and DGet(value,"context") <> invalid
            m.recommendationContext = value.context : m.recCatalogs.Append(DGet(value,"catalogDelta",{}))
        end if
        if DGet(value, "heroes") <> invalid then m.pageHeroes = value.heroes
        if DList(DGet(value, "rows", [])).Count() > 0 then setLoading(false)
        if not DGet(result, "partial", false) then cachePage(value) : setLoading(false)
        if action = "lookback" and DGet(result, "partial", false) then return
        old = m.rows.rowItemFocused : inRows = m.rows.IsInFocusChain() : current = focusedMeta()
        if current <> invalid
            found = false
            if old.Count() = 2 and old[0] < value.rows.Count()
                for c = 0 to value.rows[old[0]].items.Count() - 1
                    if value.rows[old[0]].items[c].id = current.id then old = [old[0], c] : found = true : exit for
                end for
            end if
            if not found
                for r = 0 to value.rows.Count() - 1
                    for c = 0 to value.rows[r].items.Count() - 1
                        if value.rows[r].items[c].id = current.id then old = [r, c] : found = true : exit for
                    end for
                    if found then exit for
                end for
            end if
        end if
        setRows(DList(DGet(value, "rows", []))) : m.pool = DList(DGet(value, "pool", m.pool))
        if action = "page" and (m.pageName = "Home" or m.pageName = "Movies" or m.pageName = "Series") then m.browsePool = m.pool
        m.status.text = "" : m.loadedPage = true
        if m.rowsData.Count() = 0 and m.pageName = "Orbit" then m.status.text = "Add Letterboxd friends in Settings to see your Orbit."
        if m.rowsData.Count() = 0 and m.pageName = "History" then m.status.text = "Play a title or link your Letterboxd profile to see your history."
        if m.rowsChanged and m.rowsData.Count() > 0 and old.Count() = 2 and old[0] < m.rowsData.Count() then m.rows.targetPosition = [old[0], DClamp(old[1], 0, m.rowsData[old[0]].items.Count() - 1)]
        if inRows then focusRows()
        if DGet(m, "awaitingPageFocus", false) and m.rowsData.Count() > 0 then m.awaitingPageFocus = false : setupFeatured(true)
        if m.pageName = "History" then showProfile(DNum(DGet(value, "diaryCount", -1)))
        if m.mode = "lookback" or (m.mode = "browse" and (m.pageName = "Home" or m.pageName = "Movies" or m.pageName = "Series" or m.pageName = "Orbit"))
            takeFocus = m.pageName = "Orbit" and not m.loadedHero and not m.nav.IsInFocusChain()
            setupFeatured(takeFocus) : m.loadedHero = m.pageHeroes.Count() > 0
        end if
    else if action = "search" or action = "genre"
        items = DList(DGet(value, "items"))
        if action = "search" then m.searchInFlight = false : m.searchComplete = true
        setRows([DRow("Results", items, items.Count())]) : m.status.text = ""
        if items.Count() = 0 then m.status.text = "No results."
        if m.searchView.visible and m.searchWantsResults and m.searchView.IsInFocusChain() then searchResults()
        m.searchWantsResults = false
        if not m.searchView.visible and items.Count() > 0 then focusRows()
    else if action = "detail"
        acceptDetail(value.meta)
    else if action = "episodeSummaries"
        applyEpisodeSummaries(value.meta)
    else if action = "streams"
        m.choices = value.choices : m.subtitles = value.subtitles : m.choiceIndex = 0 : startChoice()
    else if action = "preflight"
        if value.ok
            m.choices[m.choiceIndex].format = value.format : startNativeChoice()
        else
            m.choiceIndex++ : startChoice()
        end if
    else if action = "addon"
        previous = DMerge({}, m.state.sources) : m.state.sources[value.id] = value.link
        if m.state.defaultSource = "" then m.state.defaultSource = value.id
        if not persist() then m.state.sources = previous
        showSettings()
    else if action = "profile"
        m.state.letterboxd = value.member.username : m.state.lbMe = value.member : persist() : buildNav() : showSettings()
    else if action = "friend"
        exists = value.member.username = m.state.letterboxd
        for each member in m.state.friends
        if member.username = value.member.username then exists = true
        end for
        if not exists then m.state.friends.Push(value.member) : persist()
        showSettings()
    else if action = "following"
        for each member in value.friends
            exists = member.username = m.state.letterboxd
            for each old in m.state.friends
            if old.username = member.username then exists = true
            end for
            if not exists then m.state.friends.Push(member)
        end for
        persist() : m.pageCache.Delete("Orbit") : showSettings()
    else if action = "updates"
        version = DText(DGet(value.release, "tag_name"))
        options("update", "Installed " + DVersion() + " · latest " + version, ["View update instructions", "Close"])
    end if
end sub

sub keyboard(action as string, title as string, initial as string, secure as boolean)
    m.dialogAction = action
    dialog = CreateObject("roSGNode", "KeyboardDialog") : dialog.title = title : dialog.text = initial
    dialog.buttons = ["Continue", "Cancel"] : dialog.keyboard.textEditBox.secureMode = secure
    dialog.ObserveField("buttonSelected", "keyboardDone") : m.top.dialog = dialog
end sub

sub keyboardDone()
    dialog = m.top.dialog
    if dialog = invalid then return
    index = dialog.buttonSelected : value = dialog.text.Trim() : action = m.dialogAction
    dialog.close = true
    if index <> 0 or value = "" then restoreFocus() : return
    if action = "search"
        resetPage() : m.mode = "search" : m.pageName = "Search" : m.title.text = value : m.eyebrow.text = "Search"
        m.searchQuery = value : setRows([]) : m.status.text = "Searching…" : request({action: "search", query: value})
    else if action = "addon" or action = "profile" or action = "friend"
        request({action: action, input: value})
    end if
end sub

sub options(action as string, title as string, labels as object)
    if labels.Count() = 0 then notify("Nothing available yet.") : return
    m.dialogAction = action : m.optionLabels = labels
    selected = -1
    if action = "streamPick" then selected = m.choiceIndex
    if action = "audio"
        for i = 0 to m.audioTracks.Count() - 1
            if m.audioTracks[i].Track = m.video.currentAudioTrack then selected = i
        end for
    else if action = "subtitles"
        selected = 0
        if m.video.globalCaptionMode <> "Off"
            for i = 0 to m.subtitleTracks.Count() - 1
                if DGet(m.subtitleTracks[i], "TrackName", DGet(m.subtitleTracks[i], "Track")) = m.video.currentSubtitleTrack then selected = i + 1
            end for
        end if
    end if
    m.choiceSheet.heading = title : m.choiceSheet.selectedIndex = selected : m.choiceSheet.labels = labels
    m.hideControls.control = "stop" : m.choiceSheet.CallFunc("open")
end sub

function hasDialog() as boolean
    return m.top.dialog <> invalid or m.choiceSheet.visible
end function

sub choiceCancelled()
    m.choiceSheet.visible = false
    if m.playing then showHud() else restoreFocus()
end sub

sub optionChosen()
    index = m.choiceSheet.itemSelected : action = m.dialogAction : m.choiceSheet.visible = false
    if m.playing then showHud() else restoreFocus()
    if action = "decade"
        resetPage() : m.mode = "lookback" : decade = 1940 + index * 10
        m.pageName = "Lookback · " + DText(decade) + "s" : m.title.text = m.pageName : m.eyebrow.text = "Lookback"
        setRows([]) : m.status.text = "Loading this decade…" : request({action: "lookback", decade: decade})
    else if action = "season"
        m.season = m.seasons[index] : renderDetail() : focusRows()
    else if action = "genre"
        resetPage() : m.mode = "search" : m.pageName = m.optionLabels[index] : m.title.text = m.pageName : m.status.text = "Loading…"
        request({action: "genre", genre: m.optionLabels[index], kind: DText(DGet(m.detail, "type", "movie"))})
    else if action = "resolution"
        m.state.resolution = m.optionLabels[index] : persist() : showSettings()
    else if action = "sourceDefault"
        m.state.defaultSource = m.sourceIds[index] : persist() : showSettings()
    else if action = "sourceRemove"
        m.removeSourceId = m.sourceIds[index] : options("confirmSourceRemove", "Remove " + m.removeSourceId + "?", ["Remove", "Cancel"])
    else if action = "confirmSourceRemove"
        if index = 0 then m.state.sources.Delete(m.removeSourceId) : persist() : showSettings()
    else if action = "unlink"
        if index = 0 then m.state.letterboxd = "" : m.state.lbMe = {} : m.state.friends = [] : persist() : buildNav() : showSettings()
    else if action = "confirmFriendRemove"
        if index = 0 and m.removeFriendIndex >= 0 then m.state.friends.Delete(m.removeFriendIndex) : persist() : showSettings()
    else if action = "friendRemove"
        m.state.friends.Delete(index) : persist() : showSettings()
    else if action = "clearHistory"
        if index = 0 then m.state.history = {} : m.state.progress = {} : m.state.learned = {} : persist() : showSettings()
    else if action = "reset"
        if index = 0
            connected = m.state.sources : preferredSource = m.state.defaultSource
            m.state = DDefaults() : m.state.sources = connected : m.state.defaultSource = preferredSource
            persist() : buildNav() : showSettings()
        end if
    else if action = "audio"
        if index < m.audioTracks.Count() then m.video.audioTrack = m.audioTracks[index].Track
        showHud()
    else if action = "subtitles"
        if index = 0
            m.video.globalCaptionMode = "Off" : CreateObject("roDeviceInfo").SetCaptionsMode("Off")
        else
            track = m.subtitleTracks[index - 1]
            m.video.subtitleTrack = DText(DGet(track, "TrackName", DGet(track, "Track")))
            m.video.globalCaptionMode = "On" : CreateObject("roDeviceInfo").SetCaptionsMode("On")
        end if
        showHud()
    else if action = "streamPick"
        m.choiceIndex = index : startChoice()
    else if action = "finished"
        if index = 0 then showLog() else restoreFocus()
    else if action = "update"
        if index = 0 then message("Roku updates", "Download Dremio-roku.zip from github.com/dgonzgomez/dremio/releases and upload it through your TV’s developer installer. This preserves data when the same developer key is used.")
    end if
end sub

sub message(title as string, body as string)
    dialog = CreateObject("roSGNode", "Dialog") : dialog.title = title : dialog.message = body : dialog.buttons = ["Close"]
    dialog.ObserveField("buttonSelected", "closeMessage") : m.top.dialog = dialog
end sub
sub closeMessage()
    if m.top.dialog <> invalid then m.top.dialog.close = true
    restoreFocus()
end sub

sub restoreFocus()
    if m.playing then showHud() : return
    if m.searchView.visible then m.searchView.CallFunc("focusKeyboard") else if m.mode = "settings" then m.settings.CallFunc("focusCurrent") else if m.mode = "detail" then m.actions.SetFocus(true) else focusRows()
    navFocus()
end sub

sub notify(text as string)
    message("Dremio", text)
end sub
sub hideToast()
    m.toast.visible = false
end sub

sub showSettings()
    resetPage() : m.mode = "settings" : m.pageName = "Settings"
    buildNav()
    m.rows.visible = false : m.description.visible = false : m.info.visible = false : m.title.visible = false : m.eyebrow.visible = false
    rows = [{id: "addons", kind: "inline", caption: "Add-ons", buttons: ["Add add-on"], icons: ["add"], iconOnly: true, actions: ["addon"], selected: 0, height: 58}]
    for each id in DSourceOrder(m.state)
        name = UCase(Left(id, 1)) + Mid(id, 2) : selected = -1 : firstIcon = "star"
        if id = m.state.defaultSource then name += "  ·  Default" : selected = 0 : firstIcon = "check"
        rows.Push({id: "source:" + id, kind: "source", caption: name, buttons: ["Make default", "Replace link", "Remove add-on"], icons: [firstIcon, "edit", "delete"], iconOnly: true, actions: ["default:" + id, "replace:" + id, "remove:" + id], selected: selected, height: 56})
    end for
    rows.Push({id: "lbCaption", kind: "text", size: 13, caption: "Letterboxd", height: 30})
    if m.state.letterboxd = ""
        rows.Push({id: "lbAccount", buttons: ["Link account"], actions: ["profile"], height: 60})
    else
        rows.Push({id: "lbProfile", kind: "profile", caption: DText(DGet(m.state.lbMe, "name", m.state.letterboxd)) + "  ·  @" + m.state.letterboxd, avatar: DText(DGet(m.state.lbMe, "avatar")), height: 50})
        rows.Push({id: "lbAccount", buttons: ["Add friend", "Import who I follow", "Unlink"], actions: ["friend", "following", "unlink"], height: 64})
    end if
    if m.state.friends.Count() > 0
        rows.Push({id: "friendsCaption", kind: "text", size: 13, caption: "Friends  ·  select one to remove it", height: 26})
        names = [] : codes = [] : width = 0.0 : chunk = 0
        for each friend in m.state.friends
            nextWidth = DTextWidth(friend.name, 14, true) + 56
            if width + nextWidth > 1032 and names.Count() > 0
                rows.Push({id: "friends" + DText(chunk), buttons: names, actions: codes, height: 50}) : names = [] : codes = [] : width = 0 : chunk++
            end if
            names.Push(friend.name) : codes.Push("friendRemove:" + friend.username) : width += nextWidth
        end for
        if names.Count() > 0 then rows.Push({id: "friends" + DText(chunk), buttons: names, actions: codes, height: 50})
    end if
    rows.Push({id: "lbHint", kind: "text", caption: "Your diary needs to be public. Dremio only reads it; logging and rating happen on Letterboxd.", height: 66})
    qualities = ["4K", "1080p", "720p", "480p"] : selected = 1 : actions = []
    for i = 0 to qualities.Count() - 1
        if qualities[i] = m.state.resolution then selected = i
        actions.Push("resolution:" + qualities[i])
    end for
    rows.Push({id: "resolution", caption: "Resolution", buttons: qualities, actions: actions, selected: selected, height: 102})
    selected = 1 : about = "HDR sources are skipped."
    if m.state.hdr then selected = 0 : about = "HDR sources are allowed."
    rows.Push({id: "hdr", caption: "HDR", buttons: ["On", "Off"], actions: ["hdr:on", "hdr:off"], selected: selected, description: about, height: 102})
    selected = 1 : about = "Picks the best match regardless of file size."
    if m.state.dataSaver then selected = 0 : about = "Prefers files under 7 GB, so playback starts faster."
    rows.Push({id: "dataSaver", caption: "Data Saver", buttons: ["On", "Off"], actions: ["saver:on", "saver:off"], selected: selected, description: about, height: 102})
    rows.Push({id: "updates", caption: "Updates  ·  version " + DVersion(), buttons: ["Check for updates"], actions: ["updates"], height: 102})
    rows.Push({id: "reset", buttons: ["Reset my list"], actions: ["reset"], height: 102})
    m.settings.visible = true : m.settings.feedback = "" : m.settings.sections = rows : m.settings.CallFunc("focusCurrent") : navFocus()
    m.status.text = ""
end sub


sub settingActivated(event as object)
    code = event.GetData() : parts = code.Split(":") : action = parts[0]
    if action = "default"
        m.state.defaultSource = parts[1] : persist() : showSettings()
    else if action = "replace"
        keyboard("addon", "Add-on manifest link", m.state.sources[parts[1]], true)
    else if action = "remove"
        m.removeSourceId = parts[1] : options("confirmSourceRemove", "Remove " + parts[1] + "?", ["Remove", "Cancel"])
    else if action = "resolution"
        m.state.resolution = parts[1] : persist() : showSettings()
    else if action = "hdr"
        m.state.hdr = parts[1] = "on" : persist() : showSettings()
    else if action = "saver"
        m.state.dataSaver = parts[1] = "on" : persist() : showSettings()
    else if action = "addon"
        keyboard("addon", "Add-on manifest link", "", true)
    else if action = "profile" or action = "friend"
        keyboard(action, "Letterboxd username", "", false)
    else if action = "following"
        request({action: "following", user: m.state.letterboxd})
    else if action = "unlink"
        options("unlink", "Unlink Letterboxd?", ["Unlink", "Cancel"])
    else if action = "friendRemove"
        m.removeFriendIndex = -1
        for i = 0 to m.state.friends.Count() - 1
            if m.state.friends[i].username = parts[1] then m.removeFriendIndex = i
        end for
        options("confirmFriendRemove", "Remove this friend?", ["Remove", "Cancel"])
    else if action = "updates"
        request({action: "updates"})
    else if action = "reset"
        options("reset", "Reset your list and preferences? Add-ons stay connected.", ["Reset", "Cancel"])
    end if
end sub

sub showLog()
    if DGet(m.detail, "type", "movie") <> "movie" then return
    publicLink("Log " + DText(DGet(m.detail, "name")) + " on Letterboxd", "https://letterboxd.com/imdb/" + m.detail.id + "/")
end sub

sub publicLink(title as string, url as string)
    ' QR is encoded locally. No viewing history or links go to a QR web service.
    m.dialogAction = "publicLink"
    dialog = CreateObject("roSGNode", "Dialog") : dialog.title = title
    dialog.message = "Scan with your phone, or open:" + Chr(10) + url
    dialog.buttons = ["Close"]
    qr = CreateObject("roSGNode", "QRCode") : qr.value = url
    dialog.AddFields({qr: qr})
    dialog.AppendChild(qr) : qr.translation = [740, 100]
    dialog.ObserveField("buttonSelected", "closeMessage") : m.top.dialog = dialog
end sub

sub playTitle(videoId as string)
    if DSourceOrder(m.state).Count() = 0
        notify("Connect an add-on in Settings first.") : showSettings() : return
    end if
    cancelJobs() : m.playVideoId = videoId
    m.pendingPlay = true : setLoading(true, "Finding streams…") : m.top.SetFocus(true)
    if DGet(m, "episodeView", false) then m.resumeVideo = videoId
    m.status.text = "Finding streams…"
    m.choices = [] : m.choiceIndex = 0 : m.streamAttempts = 0
    device = CreateObject("roDeviceInfo") : capabilities = {}
    for each codec in ["aac", "ac3", "eac3", "dts", "mat", "opus", "flac", "mp3"]
        capabilities[codec] = DGet(device.CanDecodeAudio({codec: codec}), "result", false)
    end for
    request({action: "streams", kind: DText(DGet(m.detail, "type", "movie")), videoId: videoId, audioCapabilities: capabilities})
end sub

sub startChoice()
    if m.choiceIndex >= m.choices.Count()
        stopPlayback(false) : message("Couldn’t play this title", "All sources failed or use a format this Roku cannot play. Try another resolution or add-on.") : return
    end if
    if DGet(m, "smoke", false) then startNativeChoice() : return
    if m.playing then saveProgress()
    m.switching = true : m.video.control = "stop" : m.watchdog.control = "stop" : m.hasPlayed = false
    m.audioGuard.control = "stop"
    m.status.text = "Checking source " + DText(m.choiceIndex + 1) + "…"
    m.playerStatus.text = m.status.text
    setLoading(true, "Checking source…")
    request({action: "preflight", choice: m.choices[m.choiceIndex]})
end sub

sub startNativeChoice()
    if m.choiceIndex >= m.choices.Count()
        stopPlayback(false) : message("Couldn’t play this title", "All available sources failed or use a format this Roku cannot play. Try a different resolution or add-on.") : return
    end if
    m.switching = true : m.video.control = "stop" : m.watchdog.control = "stop"
    choice = m.choices[m.choiceIndex] : content = CreateObject("roSGNode", "ContentNode")
    content.url = choice.url : content.title = DText(DGet(m.detail, "name"))
    parts = m.playVideoId.Split(":")
    if parts.Count() >= 3 then content.title += " · S" + parts[1] + " E" + parts[2]
    url = LCase(choice.url.Split("?")[0])
    format = DGet(choice, "format", "mp4")
    if Right(url, 5) = ".m3u8" then format = "hls"
    if Right(url, 4) = ".mpd" then format = "dash"
    if Right(url, 4) = ".mkv" then format = "mkv"
    content.streamFormat = format : content.SubtitleTracks = m.subtitles
    headers = ["User-Agent: Dremio/" + DVersion() + " (Roku)"]
    for each key in choice.headers
        headers.Push(key + ": " + choice.headers[key])
    end for
    content.HttpHeaders = headers
    content.HttpCertificatesFile = "common:/certs/ca-bundle.crt"
    history = DGet(m.state.history, m.detail.id, {})
    resume = 0
    progress = DGet(m.state.progress, m.playVideoId, {})
    resume = DNum(DGet(progress, "position"))
    if resume = 0 and DGet(history, "video") = m.playVideoId then resume = DNum(DGet(history, "position"))
    if m.lastPosition > 0 and DGet(m, "currentVideoId") = m.playVideoId then resume = m.lastPosition
    duration = DNum(DGet(progress, "duration", DGet(history, "duration", 0)))
    if duration > 0 and resume >= duration - 20 then resume = 0
    content.playStart = Int(resume) : m.pendingResume = resume
    m.currentVideoId = m.playVideoId : m.lastPosition = resume : m.lastDuration = 0
    m.video.mute = false : m.video.audioTrack = ""
    m.video.content = content : m.video.notificationInterval = 1
    m.video.visible = true : m.page.visible = false : m.sidebar.visible = false
    m.artworkWorker.request = [] : m.artworkPreload.control = "stop"
    m.playing = true : m.hasPlayed = false : m.switching = false
    m.playerTitle.text = content.title
    m.playerStatus.text = "Buffering… · " + DText(m.choiceIndex + 1) + "/" + DText(m.choices.Count()) + " · " + choice.label
    m.pendingPlay = false : m.playerHud.visible = true : m.displayPaused = invalid : setPlayerLabels(false)
    m.playerButtons.focusButton = 1 : m.playerButtons.SetFocus(true) : m.video.control = "play" : m.watchdog.duration = 30 : m.watchdog.control = "start"
    m.saveTimer.control = "start" : m.hideControls.control = "start"
end sub

sub videoState()
    if not m.playing or m.switching then return
    state = m.video.state
    if state = "playing"
        setLoading(false)
        m.hasPlayed = true : m.lastAdvancedAt = DNow() : m.watchdog.duration = 30 : m.watchdog.control = "start"
        m.playerStatus.text = m.choices[m.choiceIndex].label : m.status.text = ""
        setPlayerLabels(false)
        m.audioGuard.control = "start"
        if not DGet(m, "smoke", false) then DRecord(m.state, m.detail, m.playVideoId, m.lastPosition, m.lastDuration)
    else if state = "paused"
        setPlayerLabels(true) : m.watchdog.control = "stop" : m.audioGuard.control = "stop"
    else if state = "buffering"
        setLoading(true)
        m.playerStatus.text = "Buffering…" : m.playerHud.visible = true
        m.watchdog.duration = 30 : m.watchdog.control = "start"
    else if state = "error"
        print "Dremio playback error code: "; m.video.errorCode
        nextChoice()
    else if state = "finished"
        if DGet(m, "smoke", false) then stopPlayback(false) : return
        saveProgress() : completed = m.playVideoId
        if DGet(m.detail, "type") = "series" and nextEpisode() then return
        stopPlayback(true)
        if DGet(m.detail, "type") = "movie" and m.state.letterboxd <> "" then options("finished", "Finished " + DText(DGet(m.detail, "name")) + "?", ["Log on Letterboxd", "Not now"])
    end if
end sub

sub checkAudio()
    if not m.playing or DGet(m, "smoke", false) or m.video.state <> "playing" then return
    if hasDialog() then m.audioGuard.control = "start" : return
    format = LCase(m.video.audioFormat)
    if format = "none" or (format = "unknown" and DNum(DGet(m.video.positionInfo, "audio")) <= 0)
        m.status.text = "This source has no playable audio. Trying another…"
        m.playerStatus.text = m.status.text
        nextChoice()
    end if
end sub

sub videoPosition()
    if not m.playing then return
    position = m.video.position
    if position > m.lastPosition or position < m.lastPosition - 1 then m.lastAdvancedAt = DNow()
    m.lastPosition = position
    updateTimeline()
end sub

sub videoDuration()
    if m.playing then m.lastDuration = m.video.duration : updateTimeline()
end sub

sub updateTimeline()
    fraction = 0
    if m.lastDuration > 0 then fraction = DClamp(m.lastPosition / m.lastDuration, 0, 1)
    m.playerTimeline.fraction = fraction
    m.playerTime.text = timeText(m.lastPosition) + " / " + timeText(m.lastDuration)
end sub

function timeText(seconds as float) as string
    seconds = Int(seconds) : hours = Int(seconds / 3600) : minutes = Int(seconds / 60) Mod 60 : sec = seconds Mod 60
    value = DText(minutes) + ":" + Right("0" + DText(sec), 2)
    if hours > 0 then value = DText(hours) + ":" + Right("0" + DText(minutes), 2) + ":" + Right("0" + DText(sec), 2)
    return value
end function

sub saveProgress()
    if not m.playing or not m.hasPlayed or DGet(m, "smoke", false) then return
    DRecord(m.state, m.detail, m.playVideoId, m.lastPosition, m.lastDuration)
    persist()
end sub

sub playbackTimeout()
    if not m.playing or m.video.state = "paused" then return
    if m.video.state = "playing" and DNow() - DGet(m, "lastAdvancedAt", DNow()) < 25
        m.watchdog.duration = 10 : m.watchdog.control = "start"
    else
        nextChoice()
    end if
end sub

sub nextChoice()
    if not m.playing then return
    saveProgress() : m.choiceIndex++ : startChoice()
end sub

sub stopPlayback(completed as boolean)
    cancelJobs()
    m.pendingPlay = false : setLoading(false)
    m.audioGuard.control = "stop"
    if m.playing then saveProgress()
    m.playing = false : m.switching = true : m.video.control = "stop"
    m.watchdog.control = "stop" : m.saveTimer.control = "stop" : m.hideControls.control = "stop"
    m.video.visible = false : m.playerHud.visible = false : m.page.visible = true : m.sidebar.visible = true
    m.switching = false : m.status.text = ""
    if DGet(m, "smoke", false) then m.smoke = false : showPage("Home") : return
    m.mode = "detail" : renderDetail()
end sub

function nextEpisode() as boolean
    episodes = DPlayableEpisodes(m.detail)
    for i = 0 to episodes.Count() - 2
        if episodes[i].id = m.playVideoId
            saveProgress() : m.watchdog.control = "stop" : m.saveTimer.control = "stop"
            m.switching = true : m.video.control = "stop" : m.playing = false
            m.resumeVideo = episodes[i + 1].id : m.lastPosition = 0
            playTitle(m.resumeVideo) : return true
        end if
    end for
    return false
end function

sub playerAction()
    index = m.playerButtons.buttonSelected
    if index = 0
        seekBy(-10)
    else if index = 1
        performPlayerAction(0)
    else if index = 2
        seekBy(10)
    else if index = 3
        performPlayerAction(1)
    else if index = 4
        performPlayerAction(2)
    else if index = 5
        performPlayerAction(3)
    else if index = 6
        m.video.mute = not m.video.mute : m.displayPaused = invalid : setPlayerLabels(m.video.state = "paused")
    end if
end sub

sub exitPlayer()
    stopPlayback(false)
end sub

sub timelineSeek(event as object)
    seekBy(event.GetData()) : m.playerTimeline.SetFocus(true)
end sub

sub timelineToggle()
    performPlayerAction(0)
end sub

sub setLoading(show as boolean, label = "Buffering…" as string)
    m.loadingOverlay.visible = show : m.loadingLabel.visible = false
    if show then m.spinnerAnimation.control = "start" else m.spinnerAnimation.control = "stop"
end sub

sub performPlayerAction(index as integer)
    if index = 0
        if m.video.state = "paused"
            m.video.control = "resume"
            setPlayerLabels(false)
        else
            m.video.control = "pause"
            setPlayerLabels(true)
        end if
    else if index = 1
        m.audioTracks = DList(m.video.availableAudioTracks) : labels = []
        for each track in m.audioTracks : labels.Push(DText(DGet(track, "Name", DGet(track, "Language", "Audio")))) : end for
        options("audio", "Audio track", labels)
    else if index = 2
        m.subtitleTracks = DList(m.video.availableSubtitleTracks) : labels = ["Off"]
        for each track in m.subtitleTracks : labels.Push(DText(DGet(track, "Description", DGet(track, "Language", "Subtitles")))) : end for
        options("subtitles", "Subtitles", labels)
    else if index = 3
        labels = [] : for each choice in m.choices : labels.Push(choice.provider + " · " + choice.label) : end for
        options("streamPick", "Choose a source", labels)
    else if index = 4
        if not nextEpisode() then notify("No next aired episode.")
    else if index = 5
        stopPlayback(false)
    end if
    if m.playing then m.hideControls.control = "start"
end sub

sub seekBy(seconds as integer)
    if not m.playing then return
    target = m.lastPosition + seconds
    if m.lastDuration > 0 then target = DClamp(target, 0, m.lastDuration - 1) else target = DClamp(target, 0, 86400)
    m.video.seek = target : m.lastPosition = target : updateTimeline()
    m.watchdog.duration = 30 : m.watchdog.control = "start" : showHud()
end sub

sub showHud()
    m.playerHud.visible = true : m.playerButtons.SetFocus(true) : m.hideControls.control = "start"
end sub
sub hideHud()
    if not m.playing or hasDialog() then return
    m.playerHud.visible = false : m.top.SetFocus(true)
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if press and key = "down" and DGet(m,"awaitingHeroFocus",false) and m.top.FindNode("pageFocusAnchor").IsInFocusChain() then m.awaitingHeroFocus = false : focusRows() : return true
    if not press then return false
    if hasDialog() then return false
    if DGet(m, "pendingPlay", false) and key = "back" then cancelJobs() : m.pendingPlay = false : setLoading(false) : restoreFocus() : return true
    if m.playing
        if key = "back"
            if m.playerHud.visible then hideHud() else stopPlayback(false)
        else if key = "play"
            performPlayerAction(0)
        else if key = "rewind"
            seekBy(-30)
        else if key = "fastforward"
            seekBy(30)
        else if key = "left" and not m.playerHud.visible
            seekBy(-10)
        else if key = "right" and not m.playerHud.visible
            seekBy(10)
        else if key = "replay"
            seekBy(-10)
        else if key = "options"
            performPlayerAction(2)
        else if key = "up"
            m.playerHud.visible = true
            if m.playerTimeline.IsInFocusChain() or m.playerBack.IsInFocusChain() then m.playerBack.SetFocus(true) else m.playerTimeline.SetFocus(true)
            m.hideControls.control = "start"
        else if key = "down"
            if m.playerBack.IsInFocusChain() then m.playerTimeline.SetFocus(true) else showHud()
        else if key = "OK"
            performPlayerAction(0) : showHud()
        else
            return false
        end if
        return true
    end if
    if m.nav.IsInFocusChain()
        if key = "right"
            if m.searchView.visible
                m.searchView.CallFunc("focusKeyboard")
            else if m.mode = "settings"
                m.settings.CallFunc("focusCurrent")
            else if DGet(m, "pageFocus", "rows") = "rows"
                focusRows()
            else
                focusHeader()
            end if
            navFocus() : return true
        end if
        if key = "up" or key = "down" then return true
    end if
    if m.searchView.visible and m.grid.IsInFocusChain() and (key = "left" or key = "up") then m.searchView.CallFunc("focusKeyboard") : navFocus() : return true
    if m.profileAction.IsInFocusChain() and key = "down" then focusRows() : return true
    if m.profileAction.IsInFocusChain() and key = "left" then focusNav() : return true
    if key = "options" then focusNav() : return true
    if key = "left"
        if m.settings.IsInFocusChain() or m.actions.IsInFocusChain() or m.heroActions.IsInFocusChain() or m.searchChip.IsInFocusChain() or m.seasonBar.IsInFocusChain() or m.detailBack.IsInFocusChain() then focusNav() : return true
        position = m.rows.rowItemFocused
        if position.Count() = 2 and position[1] = 0 then focusNav() : return true
    else if key = "up" and m.mode = "detail" and m.rows.IsInFocusChain()
        if m.seasonBar.visible then m.seasonBar.SetFocus(true) else focusHeader()
        return true
    else if key = "up" and m.actions.IsInFocusChain()
        m.detailBack.SetFocus(true) : return true
    else if key = "down" and m.detailBack.IsInFocusChain()
        m.actions.SetFocus(true) : return true
    else if key = "up" and m.seasonBar.IsInFocusChain()
        focusHeader() : return true
    else if key = "down" and m.seasonBar.IsInFocusChain()
        focusRows() : return true
    else if key = "down" and m.searchChip.IsInFocusChain()
        focusRows() : return true
    else if key = "down" and m.heroActions.IsInFocusChain()
        m.heroActions.visible = false : focusRows() : return true
    else if key = "up" and m.heroActions.IsInFocusChain()
        focusNav() : return true
    else if key = "down" and m.actions.IsInFocusChain()
        if m.seasonBar.visible then m.seasonBar.SetFocus(true) else focusRows()
        return true
    else if key = "back"
        if m.searchView.visible and m.searchView.collapsed
            m.searchView.CallFunc("focusKeyboard") : navFocus() : return true
        end if
        if m.mode = "detail" and m.stack.Count() > 0
            previous = m.stack.Pop() : resetPage() : m.pageName = previous.page : m.mode = previous.mode
            m.eyebrow.text = m.pageName : m.title.text = previous.title : m.searchQuery = previous.query : setRows(previous.rows)
            if previous.position.Count() = 2 then m.rows.targetPosition = previous.position
            if m.grid.visible and previous.gridPosition >= 0 then m.grid.targetIndex = previous.gridPosition
            if previous.mode = "detail" and previous.meta <> invalid
                m.detail = previous.meta : m.resumeVideo = previous.resumeVideo : m.episodeView = previous.episodeView : m.season = previous.season : renderDetail()
            else
                if previous.mode = "search" and previous.page = "Search"
                    m.searchView.visible = true : m.searchView.query = previous.query : m.searchView.collapsed = true : layoutSearchResults() : m.heroHeader.visible = false : m.searchComplete = true
                end if
                if previous.page = "History" then showProfile()
                if m.pageCache.DoesExist(previous.page) then m.pageHeroes = DList(DGet(m.pageCache[previous.page], "heroes", []))
                focusRows()
            end if
            buildNav()
        else if m.pageName <> "Home"
            showPage("Home")
        else if not m.nav.IsInFocusChain()
            focusNav()
        else
            return false
        end if
        return true
    else if key = "OK" and m.rowsData.Count() = 0
        if m.mode = "search" then m.searchView.CallFunc("focusKeyboard")
        return true
    end if
    return false
end function

sub focusHeader()
    if m.pageName = "History" and m.mode <> "detail"
        m.profileHeader.translation = [0,0] : m.rows.translation = [117,300] : m.profileAction.SetFocus(true)
    else if m.mode = "detail"
        if m.seasonBar.visible and m.rows.IsInFocusChain() then m.seasonBar.SetFocus(true) : return
        m.heroHeader.translation = [0, 0] : m.rows.translation = [117, 487] : m.background.opacity = 1 : m.pageFocus = "header"
        m.top.FindNode("cast").visible = DGet(m, "hasCast", false)
        if DGet(m, "hasCast", false) then m.rows.translation = [117, 527]
        m.detailBack.visible = true
        if m.seasonBar.visible then m.seasonBar.translation = [124, 482] : m.rows.translation = [117, 555]
        m.actions.SetFocus(true)
    else if m.searchView.visible
        m.searchView.CallFunc("focusKeyboard")
    else if m.searchChip.visible
        m.searchChip.SetFocus(true)
    else if (m.mode = "browse" or m.mode = "lookback") and (m.pageName = "Home" or m.pageName = "Movies" or m.pageName = "Series" or m.pageName = "Orbit" or m.mode = "lookback") and DGet(m, "heroItems", []).Count() > 0
        showFeatured() : m.heroActions.SetFocus(true)
    else
        focusNav()
    end if
    navFocus()
end sub

sub sceneFocusChanged()
    if not m.top.IsInFocusChain() and m.playing then saveProgress()
end sub

sub setupFeatured(takeFocus as boolean)
    ' Ranking runs in DataTask. Render callbacks only admit artwork already downloaded.
    m.heroCandidates = DList(m.pageHeroes)
    if takeFocus and m.heroCandidates.Count() = 0
        m.awaitingHeroFocus = true : m.top.FindNode("pageFocusAnchor").SetFocus(true)
    end if
    refreshFeaturedArtwork(takeFocus)
    audit = []
    for each meta in m.heroCandidates
        if DHasArtwork(meta) and DHasArtwork(meta,"background")
            audit.Push({url:DText(DGet(meta,"poster")),role:"poster"})
            audit.Push({url:DText(DGet(meta,"background")),role:"background"})
        end if
    end for
    if audit.Count() > 0
        m.heroAuditPending = true : m.artworkWorker.request = audit
    end if
end sub

sub artworkCacheIdle(event as object)
    stats = event.GetData()
    if DNum(DGet(stats,"active")) = 0 and DNum(DGet(stats,"queued")) = 0 then m.heroAuditPending = false
end sub

sub refreshFeaturedArtwork(takeFocus as boolean)
    if m.mode <> "browse" and m.mode <> "lookback" then return
    current = ""
    if m.heroItems.Count() > 0 then current = m.heroItems[m.heroIndex].id
    items = []
    for each meta in m.heroCandidates
        if DFeaturedArtworkReady(meta) then items.Push(meta)
    end for
    m.heroItems = items : m.heroIndex = 0
    for i = 0 to items.Count() - 1
        if items[i].id = current then m.heroIndex = i : exit for
    end for
    if items.Count() = 0
        wasHero = m.heroActions.IsInFocusChain()
        m.heroActions.visible = false : m.heroTimer.control = "stop" : m.top.FindNode("heroDots").visible = false
        if takeFocus or wasHero
            m.awaitingHeroFocus = true : m.background.uri = "" : m.backgroundOriginal = ""
            m.title.text = m.pageName : m.info.text = "" : m.description.text = ""
            m.top.FindNode("pageFocusAnchor").SetFocus(true) : navFocus()
        end if
        return
    end if
    waiting = DGet(m,"awaitingHeroFocus",false) and not m.nav.IsInFocusChain() and not m.rows.IsInFocusChain() and not m.grid.IsInFocusChain()
    if takeFocus or waiting or m.heroActions.IsInFocusChain()
        showFeatured()
        if takeFocus or waiting then m.heroActions.SetFocus(true) : navFocus()
    end if
    m.awaitingHeroFocus = false : m.heroTimer.control = "start"
end sub

sub showFeatured()
    if m.heroItems.Count() = 0 then return
    m.top.FindNode("heroDots").visible = true
    m.heroHeader.translation = [0, 0] : m.rows.translation = [117, 461] : m.background.opacity = 1 : m.pageFocus = "hero"
    showHero(m.heroItems[m.heroIndex])
    scheduleDetailPreload(m.heroItems[m.heroIndex])
    m.eyebrow.text = m.pageName + " · " + DText(m.heroIndex + 1) + "/" + DText(m.heroItems.Count())
    m.heroActions.icons = ["play", "info"]
    m.heroActions.buttons = ["Play", "More info"] : m.heroActions.visible = true
    dots = m.top.FindNode("heroDots") : dots.RemoveChildrenIndex(dots.GetChildCount(), 0)
    x = 0
    for i = 0 to m.heroItems.Count() - 1
        dot = dots.CreateChild("Poster") : dot.translation = [x, 0] : dot.height = 6 : dot.width = 6 : dot.uri = "pkg:/images/dot.png" : dot.opacity = .35
        if i = m.heroIndex then dot.width = 18 : dot.uri = "pkg:/images/dot-active.png" : dot.opacity = 1
        x += dot.width + 6
    end for
end sub

sub nextFeatured()
    if m.heroItems.Count() < 2 then return
    m.heroIndex = (m.heroIndex + 1) Mod m.heroItems.Count() : showFeatured()
end sub

sub rotateHero()
    if (m.mode <> "browse" and m.mode <> "lookback") or m.playing or hasDialog() then return
    if not m.heroActions.IsInFocusChain() or m.heroItems.Count() < 2 then return
    m.heroIndex = (m.heroIndex + 1) Mod m.heroItems.Count() : showFeatured()
end sub

sub heroSelected()
    if m.heroItems.Count() = 0 then return
    index = m.heroActions.buttonSelected
    if index = 2 or index = 3
        heroDelta = 1
        if index = 2 then heroDelta = -1
        m.heroIndex = (m.heroIndex + heroDelta + m.heroItems.Count()) Mod m.heroItems.Count() : showFeatured()
    else
        meta = m.heroItems[m.heroIndex]
        m.autoPlayHero = index = 0 and DGet(meta, "type") = "movie"
        openDetail(meta)
    end if
end sub

sub setPlayerLabels(paused as boolean)
    if DGet(m, "displayPaused") = paused then return
    m.displayPaused = paused : label = "Pause"
    if paused then label = "Play"
    icon = "pause"
    if paused then icon = "play"
    volumeIcon = "volume"
    if m.video.mute then volumeIcon = "muted"
    m.playerButtons.icons = ["replay", icon, "forward", "audio", "subtitles", "sources"]
    m.playerButtons.buttons = ["Back 10 seconds", label, "Forward 10 seconds", "Audio", "Subtitles", "Sources"]
end sub

sub showDetailHero()
    showHero(m.detail) : m.eyebrow.visible = false
    if not DGet(m, "episodeView", false) or m.resumeVideo = "" then return
    episode = DGet(DGet(m.state.progress, m.resumeVideo, {}), "episode", {})
    for each video in DList(DGet(m.detail, "videos", []))
        if DGet(video, "id") = m.resumeVideo then episode = video : exit for
    end for
    if DText(DGet(episode, "name", DGet(episode, "title"))) <> ""
        hero = DMerge({}, m.detail) : hero.name = DText(DGet(episode, "name", DGet(episode, "title")))
        hero.description = DGet(episode, "overview", DGet(episode, "description", "Resume from where you left off."))
        if DHttps(DText(DGet(episode, "thumbnail"))) then hero.background = episode.thumbnail
        showHero(hero)
    end if
    parts = m.resumeVideo.Split(":")
    if parts.Count() >= 3 then m.info.text = "S" + parts[1] + " · E" + parts[2]
    m.eyebrow.text = "" : m.eyebrow.visible = false
end sub

sub showProfile(diaryCount = -1 as integer)
    m.heroHeader.visible = false : m.profileHeader.visible = true
    m.top.FindNode("profileAvatar").uri = DText(DGet(m.state.lbMe, "avatar"))
    m.top.FindNode("profileAvatar").visible = m.state.letterboxd <> ""
    m.top.FindNode("profileAvatarCover").visible = m.state.letterboxd <> ""
    x = 124
    if m.state.letterboxd <> "" then x = 232
    m.top.FindNode("profileName").text = DText(DGet(m.state.lbMe, "name", "History"))
    m.top.FindNode("profileName").translation = [x,96] : m.top.FindNode("profileInfo").translation = [x,154] : m.profileAction.translation = [x,197]
    count = DHistory(m.state).Count() : info = DText(count) + " played in Dremio"
    if m.state.letterboxd <> "" then info = "@" + m.state.letterboxd + "  ·  " + info
    if diaryCount < 0 and m.pageCache.DoesExist("History") then diaryCount = DNum(DGet(m.pageCache.History, "diaryCount", -1))
    if diaryCount >= 0 then info += "  ·  " + DText(diaryCount) + " recent diary entries"
    m.top.FindNode("profileInfo").text = info
    buttons = ["Link Letterboxd"]
    if m.state.letterboxd <> "" then buttons = ["Open on Letterboxd"]
    m.profileAction.buttons = buttons
    if not m.rows.IsInFocusChain() then m.rows.translation = [117,300]
end sub
sub openProfile()
    if m.state.letterboxd = "" then showSettings() else publicLink(DText(DGet(m.state.lbMe, "name", m.state.letterboxd)), "https://letterboxd.com/" + m.state.letterboxd + "/")
end sub

sub cachePage(value as object)
    if not m.pageCache.DoesExist(m.pageName)
        m.pageOrder.Push(m.pageName)
        if m.pageOrder.Count() > 4 then m.pageCache.Delete(m.pageOrder.Shift())
    end if
    heroes = DList(DGet(value,"heroes",[]))
    if heroes.Count() = 0 and (m.pageName = "Home" or m.pageName = "Movies" or m.pageName = "Series") then heroes = DList(DGet(m,"heroItems",[]))
    m.pageCache[m.pageName] = {day: DCivilDay(), rows: DList(DGet(value, "rows", [])), heroes: heroes, diaryCount: DNum(DGet(value, "diaryCount", -1))}
end sub

sub launchReady()
    m.top.FindNode("launchFade").control = "start"
end sub
sub launchFaded(event as object)
    if event.GetData() = "stopped" then m.top.FindNode("launchCover").visible = false
end sub

sub gridSidebar()
    if m.searchView.visible then editSearch() else focusNav()
end sub

function artworkHost(url as string) as string
    parts = url.Split("/")
    if parts.Count() > 2 then return parts[2]
    return ""
end function

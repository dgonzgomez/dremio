function DDefaults() as object
    return {schema: 1, noStreams: {}, sources: {}, defaultSource: "", resolution: "1080p", hdr: true, dataSaver: false, saved: {}, history: {}, progress: {}, genres: {}, learned: {}, letterboxd: "", friends: [], lbMe: {}}
end function

function DLoad() as object
    section = CreateObject("roRegistrySection", "Dremio")
    if not section.Exists("state") then return DDefaults()
    state = ParseJson(section.Read("state"))
    if GetInterface(state, "ifAssociativeArray") = invalid then return DDefaults()
    return DMerge(DDefaults(), state)
end function

function DPersist(state as object) as boolean
    ' Registry is the only durable local app store. Never evict favorites or credentials.
    raw = FormatJson(state)
    if Len(raw) > 1048576 then return false
    section = CreateObject("roRegistrySection", "Dremio")
    if not section.Write("state", raw) then return false
    return section.Flush()
end function

function DRemember(meta as object) as object
    ' Keep durable records compact; descriptions/episode arrays are fetched on demand.
    out = {id: meta.id, type: DGet(meta, "type", "movie"), name: DGet(meta, "name", ""), poster: DGet(meta, "poster", ""), genres: DGet(meta, "genres", [])}
    if DGet(meta, "diary") <> invalid then out.tmdb = DGet(meta.diary, "tmdb", "")
    return out
end function

function DToggleSaved(state as object, meta as object) as object
    out = DMerge({}, state.saved)
    delta = 1
    if out.DoesExist(meta.id)
        out.Delete(meta.id) : delta = -1
    else
        out[meta.id] = DRemember(meta)
    end if
    for each genre in DList(DGet(meta, "genres", []))
        state.genres[genre] = DClamp(DGet(state.genres, genre, 0) + delta, 0, 1073741824)
    end for
    state.saved = out
    return state
end function

function DHistory(state as object) as object
    out = []
    for each id in state.history
        out.Push(state.history[id])
    end for
    return DSort(out, "opened")
end function

function DRecord(state as object, meta as object, videoId as string, position as float, duration as float) as object
    entry = {meta: DRemember(meta), id: meta.id, video: videoId, position: position, duration: duration, opened: DNow()}
    for each ep in DList(DGet(meta, "videos", []))
        if DGet(ep, "id") = videoId then entry.episode = {name: DGet(ep, "name", DGet(ep, "title", "")), season: DGet(ep, "season", 0), episode: DGet(ep, "episode", 0)}
    end for
    old = DGet(state.history, meta.id, {})
    if not entry.DoesExist("episode") and DGet(old, "video") = videoId and old.DoesExist("episode") then entry.episode = old.episode
    state.history[meta.id] = entry
    progress = {position: position, duration: duration}
    if entry.DoesExist("episode") then progress.episode = entry.episode
    state.progress[videoId] = progress
    if position >= 120 and not state.learned.DoesExist(meta.id)
        state.learned[meta.id] = true
        for each genre in DList(DGet(meta, "genres", []))
            state.genres[genre] = DGet(state.genres, genre, 0) + 1
        end for
    end if
    return state
end function

function DSourceOrder(state as object) as object
    out = []
    if state.sources.DoesExist(state.defaultSource) then out.Push(state.defaultSource)
    for each id in ["debridio", "torrentio", "comet"]
        if id <> state.defaultSource and state.sources.DoesExist(id) then out.Push(id)
    end for
    return out
end function

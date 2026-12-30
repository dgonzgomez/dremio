function DHttp(url as string, timeout = 15 as integer) as object
    if not DHttps(url) then return {ok: false, code: 0, body: "", data: invalid}
    port = CreateObject("roMessagePort") : transfer = CreateObject("roUrlTransfer")
    transfer.SetMessagePort(port) : transfer.SetUrl(url)
    transfer.SetCertificatesFile("common:/certs/ca-bundle.crt") : transfer.InitClientCertificates()
    transfer.EnableEncodings(true) : transfer.AddHeader("User-Agent", "Dremio/" + DVersion() + " (Roku)")
    if not transfer.AsyncGetToString() then return {ok: false, code: 0, body: "", data: invalid}
    event = Wait(timeout * 1000, port)
    if Type(event) <> "roUrlEvent"
        transfer.AsyncCancel() : return {ok: false, code: 0, body: "", data: invalid}
    end if
    code = event.GetResponseCode() : body = event.GetString()
    if Len(body) > 4194304 then return {ok: false, code: code, body: "", data: invalid}
    data = invalid : trimmed = body.Trim()
    if Left(trimmed, 1) = "{" or Left(trimmed, 1) = "[" then data = ParseJson(body)
    return {ok: code >= 200 and code < 300, code: code, body: body, data: data}
end function

function DCached(url as string, seconds = 21600 as integer) as object
    ' Only public catalog/feed responses are cached, never stream links or manifests.
    fs = CreateObject("roFileSystem")
    name = "tmp:/dremio-" + DText(Int(DHash(url) * 65521)) + ".json"
    old = invalid
    if fs.Exists(name) then old = ParseJson(ReadAsciiFile(name))
    if DGet(old, "url") = url and DNow() - DGet(old, "at", 0) < seconds then return DGet(old, "value", {})
    response = DHttp(url)
    if response.ok and response.data <> invalid
        WriteAsciiFile(name, FormatJson({url: url, at: DNow(), value: response.data}))
        return response.data
    end if
    if DGet(old, "url") = url then return DGet(old, "value", {})
    return {}
end function

function DCinemeta() as string
    return "https://v3-cinemeta.strem.io"
end function

function DFullMeta(kind as string, id as string) as dynamic
    response = DCached(DCinemeta() + "/meta/" + DEncode(kind) + "/" + DEncode(id) + ".json", 86400)
    meta = DGet(response, "meta")
    if meta = invalid then return invalid
    if DText(DGet(meta, "id")) = "" then meta.id = id
    meta.type = kind
    return meta
end function

function DNormalized(items as object, kind as string) as object
    out = []
    for each raw in items
        if GetInterface(raw, "ifAssociativeArray") <> invalid
            id = DImdb(raw)
            if id <> ""
                meta = DMeta(raw, kind) : meta.id = id : out.Push(meta)
            end if
        end if
    end for
    return DUnique(out)
end function

function DCatalog(spec as string) as object
    parts = spec.Split("/") : kind = parts[0]
    if Instr(1, spec, "/x-") = 0
        response = DCached(DCinemeta() + "/catalog/" + spec.Replace(" ", "%20") + ".json")
        return DNormalized(DList(DGet(response, "metas", [])), kind)
    end if
    key = parts[1] : url = ""
    if key = "x-trending"
        url = "https://tmdb.elfhosted.com/catalog/" + kind + "/tmdb.trending/genre=Day.json"
    else if key = "x-week" or key = "x-fresh"
        maps = {"movie/x-week": "top-watched-movies-of-the-week", "series/x-week": "most-popular-shows-top-50", "movie/x-fresh": "latest-certified-fresh-releases", "series/x-fresh": "best-new-shows"}
        data = DCached("https://mdblist.com/lists/linaspurinis/" + maps[spec] + "/json", 43200)
        out = [] : ids = [] : urls = []
        for each raw in DTake(DList(data), 30)
            id = DText(DGet(raw, "imdb_id"))
            if Left(id, 2) = "tt"
                ids.Push(id) : urls.Push(DCinemeta() + "/meta/" + DEncode(kind) + "/" + DEncode(id) + ".json")
            end if
        end for
        ' Reuse the bounded public fetch queue instead of twenty serial requests.
        fetched = DPublicBatch(urls)
        for i = 0 to ids.Count() - 1
            meta = DGet(DGet(fetched, urls[i]), "meta")
            if meta <> invalid
                meta.id = ids[i] : meta.type = kind : out.Push(DMeta(meta, kind))
            end if
        end for
        return out
    else
        url = "https://7a82163c306e-stremio-netflix-catalog-addon.baby-beamup.club/catalog/" + kind + "/" + Mid(key, 3) + ".json"
    end if
    response = DCached(url, 43200)
    return DNormalized(DList(DGet(response, "metas", [])), kind)
end function

function DSearchCatalogs(queries as object) as object
    urls = []
    kinds = []
    for each phrase in queries
        for each kind in ["movie", "series"]
            urls.Push(DCinemeta() + "/catalog/" + kind + "/top/search=" + DEncode(phrase) + ".json")
            kinds.Push(kind)
        end for
    end for
    fetched = DPublicBatch(urls, 3600) : lists = []
    for i = 0 to urls.Count() - 1
        lists.Push(DNormalized(DList(DGet(DGet(fetched, urls[i]), "metas")), kinds[i]))
    end for
    return lists
end function

function DResolve(job as object) as object
    choices = [] : hadFailure = false
    for each provider in DSourceOrder(job.state)
        manifest = job.state.sources[provider]
        response = DHttp(DAddonResourceLink(manifest,"stream/" + DEncode(job.kind) + "/" + DEncode(job.videoId) + ".json"),40)
        if response.ok
            found = DSelectStreams(DList(DGet(response.data, "streams", [])), job.state, DGet(job, "audioCapabilities"))
            for each item in found
                item.provider = provider : choices.Push(item)
            end for
        else
            hadFailure = true
        end if
    end for
    if choices.Count() = 0
        if hadFailure then return {error: "Couldn’t reach your add-ons. Check the connection and try again."}
        return {noStreams: true, error: "No compatible streams found. Try another episode or resolution."}
    end if
    subtitles = []
    response = DHttp("https://opensubtitles-v3.strem.io/subtitles/" + DEncode(job.kind) + "/" + DEncode(job.videoId) + ".json", 3)
    counts = {eng: 0, spa: 0} : limits = {eng: 3, spa: 2} : names = {eng: "English", spa: "Spanish"}
    for each item in DList(DGet(response.data, "subtitles", []))
        lang = DText(DGet(item, "lang")) : url = DText(DGet(item, "url"))
        if limits.DoesExist(lang) and DHttps(url)
            if counts[lang] < limits[lang]
                counts[lang]++ : subtitles.Push({Language: lang, Description: names[lang] + " · online " + DText(counts[lang]), TrackName: url})
            end if
        end if
    end for
    return {choices: choices, subtitles: subtitles}
end function

function DInspect(input as string) as object
    link = DAddonLink(input)
    if not DValidAddonLink(link) then return {error: "Enter a Debridio, Torrentio, or Comet HTTPS manifest link."}
    response = DHttp(link)
    if not response.ok then return {error: "Couldn’t connect to this add-on. Check the link."}
    manifest = DGet(response, "data", {})
    if not DStreamManifest(manifest) then return {error: "This add-on does not provide streams."}
    id = DAddonId(link, manifest)
    if id = "" then return {error: "Unsupported add-on. Use Debridio, Torrentio, or Comet."}
    return {id: id, link: link}
end function

function DNeedsEpisodeSummaries(meta as object) as boolean
    if DGet(meta, "type") <> "series" or DGet(meta, "summariesChecked", false) then return false
    for each episode in DList(DGet(meta, "videos", []))
        if DText(DGet(episode, "overview", DGet(episode, "description", ""))) = "" then return true
    end for
    return false
end function

function DEpisodeSummaries(meta as object) as object
    if not DNeedsEpisodeSummaries(meta) then return meta
    ' Optional enrichment must never hold up seasons, thumbnails, or playback.
    meta.summariesChecked = true
    response = DCached("https://api.tvmaze.com/lookup/shows?imdb=" + DEncode(meta.id), 86400)
    id = DText(DGet(response, "id"))
    if id = "" then return meta
    summaries = DCached("https://api.tvmaze.com/shows/" + id + "/episodes", 86400) : byEpisode = {}
    for each episode in DList(summaries)
        byEpisode[DText(DGet(episode, "season")) + ":" + DText(DGet(episode, "number"))] = DPlain(DText(DGet(episode, "summary")))
    end for
    for each episode in DList(DGet(meta, "videos", []))
        key = DText(DGet(episode, "season")) + ":" + DText(DGet(episode, "episode"))
        if DText(DGet(episode, "overview")) = "" and byEpisode.DoesExist(key) then episode.overview = byEpisode[key]
    end for
    return meta
end function

function DPreflight(choice as object) as object
    transfer = CreateObject("roUrlTransfer") : port = CreateObject("roMessagePort")
    transfer.SetMessagePort(port) : transfer.SetUrl(choice.url)
    transfer.SetCertificatesFile("common:/certs/ca-bundle.crt") : transfer.InitClientCertificates()
    transfer.AddHeader("User-Agent", "Dremio/" + DVersion() + " (Roku)")
    for each key in choice.headers : transfer.AddHeader(key, choice.headers[key]) : end for
    ' HEAD cannot accidentally download a multi-gigabyte file when Range is ignored.
    if not transfer.AsyncHead() then return {ok: true, format: DGet(choice, "format", "mp4")}
    event = Wait(7000, port)
    if Type(event) <> "roUrlEvent"
        transfer.AsyncCancel() : return {ok: true, format: DGet(choice, "format", "mp4")}
    end if
    code = event.GetResponseCode()
    if code = 401 or code = 403 or code = 404 or code = 410 then return {ok: false}
    headers = event.GetResponseHeaders() : mime = "" : disposition = ""
    if GetInterface(headers, "ifAssociativeArray") <> invalid
        for each key in headers
            if LCase(key) = "content-type" then mime = LCase(DText(headers[key]))
            if LCase(key) = "content-disposition" then disposition = DText(headers[key])
        end for
    end if
    if code >= 200 and code < 300 and (Instr(1, mime, "text/html") > 0 or Instr(1, mime, "application/json") > 0) then return {ok: false}
    format = DGet(choice, "format", "mp4")
    if Instr(1, mime, "matroska") > 0 or Instr(1, mime, "webm") > 0 or DMatches(disposition, "\.(mkv|webm)\b") then format = "mkv"
    if Instr(1, mime, "mpegurl") > 0 then format = "hls"
    if Instr(1, mime, "dash+xml") > 0 then format = "dash"
    return {ok: true, format: format}
end function

function DCachedText(url as string, seconds = 7200 as integer) as string
    ' Public Letterboxd feeds only; never use this helper for add-on credentials.
    if not DMatches(url, "^https://letterboxd\.com/[a-z0-9_]{2,40}/(rss|following)/") then return ""
    path = "tmp:/dremio-feed-" + DText(Int(DHash(url) * 65521)) + ".json"
    old = invalid : fs = CreateObject("roFileSystem")
    if fs.Exists(path) then old = ParseJson(ReadAsciiFile(path))
    if DGet(old, "url") = url and DNow() - DGet(old, "at", 0) < seconds then return DText(DGet(old, "body"))
    response = DHttp(url)
    if response.ok
        WriteAsciiFile(path, FormatJson({url: url, at: DNow(), body: response.body})) : return response.body
    end if
    if DGet(old, "url") = url then return DText(DGet(old, "body"))
    return ""
end function

function DPublicBatch(urls as object, seconds = 86400 as integer, textMode = false as boolean) as object
    ' Public metadata/diaries only. Four requests at a time, all off the render thread.
    result = {} : queue = [] : active = {} : port = CreateObject("roMessagePort")
    fs = CreateObject("roFileSystem") : clock = CreateObject("roTimespan")
    for each url in urls
        if not result.DoesExist(url) and DHttps(url)
            prefix = "tmp:/dremio-"
            if textMode then prefix = "tmp:/dremio-feed-"
            path = prefix + DText(Int(DHash(url) * 65521)) + ".json" : old = invalid
            if fs.Exists(path) then old = ParseJson(ReadAsciiFile(path))
            cached = DGet(old, "value", {})
            if textMode then cached = DText(DGet(old, "body"))
            if DGet(old, "url") <> url then cached = invalid
            result[url] = cached
            if cached = invalid or DNow() - DNum(DGet(old, "at")) >= seconds then queue.Push({url: url, path: path})
        end if
    end for
    while queue.Count() > 0 or active.Count() > 0
        while queue.Count() > 0 and active.Count() < 4
            job = queue.Shift() : transfer = CreateObject("roUrlTransfer")
            transfer.SetMessagePort(port) : transfer.SetUrl(job.url) : transfer.SetCertificatesFile("common:/certs/ca-bundle.crt") : transfer.InitClientCertificates()
            transfer.EnableEncodings(true) : transfer.AddHeader("User-Agent", "Dremio/" + DVersion() + " (Roku)")
            if transfer.AsyncGetToString() then active[DText(transfer.GetIdentity())] = {transfer: transfer, url: job.url, path: job.path, started: clock.TotalMilliseconds()}
        end while
        if active.Count() > 0
            event = Wait(100, port)
            if Type(event) = "roUrlEvent"
                id = DText(event.GetSourceIdentity()) : job = DGet(active, id)
                if job <> invalid
                    body = event.GetString() : code = event.GetResponseCode()
                    if code >= 200 and code < 300 and Len(body) <= 4194304
                        if textMode
                            result[job.url] = body : WriteAsciiFile(job.path, FormatJson({url: job.url, at: DNow(), body: body}))
                        else
                            parsed = ParseJson(body)
                            if parsed <> invalid then result[job.url] = parsed : WriteAsciiFile(job.path, FormatJson({url: job.url, at: DNow(), value: parsed}))
                        end if
                    end if
                    active.Delete(id)
                end if
            end if
            expired = []
            for each id in active
                if clock.TotalMilliseconds() - active[id].started >= 12000 then active[id].transfer.AsyncCancel() : expired.Push(id)
            end for
            for each id in expired : active.Delete(id) : end for
        end if
    end while
    return result
end function

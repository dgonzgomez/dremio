sub init()
    m.top.functionName = "cacheArtwork"
end sub

sub cacheArtwork()
    fs = CreateObject("roFileSystem") : fs.CreateDirectory("cachefs:/dremio-art")
    m.port = CreateObject("roMessagePort") : m.top.ObserveField("request",m.port) : m.top.ObserveField("check",m.port)
    m.index = {} : m.bytes = 0 : m.downloaded = 0 : m.hits = 0 : m.failed = 0
    saved = invalid
    if fs.Exists("cachefs:/dremio-art/index.json") then saved = ParseJson(ReadAsciiFile("cachefs:/dremio-art/index.json"))
    if GetInterface(saved,"ifAssociativeArray") <> invalid
        for each path in saved
            stat = fs.Stat(path)
            if DNum(DGet(stat,"size")) > 0
                m.index[path] = saved[path] : m.bytes += DNum(stat.size)
            end if
        end for
    end if
    for each name in fs.GetDirectoryListing("cachefs:/dremio-art")
        path = "cachefs:/dremio-art/" + name
        if name <> "index.json" and not m.index.DoesExist(path) then fs.Delete(path)
    end for
    m.global.artworkCache = m.index
    active = {} : failedAt = {} : queue = DArtworkPlan(m.top.request)
    clock = CreateObject("roTimespan")
    while true
        delay = 0
        if active.Count() > 0 or queue.Count() > 0 then delay = 100
        event = Wait(delay,m.port)
        if Type(event) = "roSGNodeEvent"
            ' Replace speculative work when focus moves; old slow downloads must not block it.
            if event.GetField() = "check"
                url = DText(event.GetData())
                if DPublicArtwork(url) then queue.Unshift(url)
            else
                queue = DArtworkPlan(event.GetData())
            end if
            if failedAt.Count() > 128 then failedAt = {}
            cancelled = []
            for each key in active
                wanted = false
                for each url in queue
                    if active[key].url = url then wanted = true : exit for
                end for
                if not wanted
                    active[key].transfer.AsyncCancel() : fs.Delete(active[key].temp) : cancelled.Push(key)
                end if
            end for
            for each key in cancelled : active.Delete(key) : end for
        else if Type(event) = "roUrlEvent"
            key = DText(event.GetSourceIdentity()) : job = DGet(active,key)
            if job <> invalid
                stat = fs.Stat(job.temp) : size = DNum(DGet(stat,"size"))
                mime = "" : headers = event.GetResponseHeaders()
                if GetInterface(headers,"ifAssociativeArray") <> invalid
                    for each name in headers
                        if LCase(name) = "content-type" then mime = LCase(headers[name])
                    end for
                end if
                if event.GetResponseCode() = 200 and Left(mime,6) = "image/" and size > 32 and size <= 2097152
                    if fs.Rename(job.temp,job.path)
                        m.index[job.path] = {at: DNow(), size: size} : m.bytes += size : m.downloaded++
                        trimArtworkCache(fs,active)
                        m.global.artworkCache = m.index
                        WriteAsciiFile("cachefs:/dremio-art/index.json",FormatJson(m.index))
                    end if
                else
                    fs.Delete(job.temp) : failedAt[job.url] = DNow() : m.failed++
                    if event.GetResponseCode() = 404 or event.GetResponseCode() = 410
                        missing = m.global.artworkMissingPaths : missing[job.path] = true : m.global.artworkMissingPaths = missing
                    end if
                end if
                active.Delete(key)
            end if
        end if
        expired = []
        for each key in active
            if clock.TotalMilliseconds() - active[key].started > 8000
                active[key].transfer.AsyncCancel() : fs.Delete(active[key].temp)
                failedAt[active[key].url] = DNow() : expired.Push(key) : m.failed++
            end if
        end for
        for each key in expired : active.Delete(key) : end for
        while queue.Count() > 0 and active.Count() < 2
            url = queue.Shift() : path = DArtworkPath(url) : duplicate = false
            for each key in active
                if active[key].url = url then duplicate = true
            end for
            recentFailure = DNum(DGet(failedAt,url))
            if fs.Exists(path)
                m.hits++
                if m.index.DoesExist(path) then m.index[path].at = DNow()
            else if not duplicate and (recentFailure = 0 or DNow() - recentFailure > 300)
                transfer = CreateObject("roUrlTransfer") : transfer.SetMessagePort(m.port) : transfer.SetUrl(url)
                transfer.SetCertificatesFile("common:/certs/ca-bundle.crt") : transfer.InitClientCertificates()
                transfer.AddHeader("User-Agent","Dremio/0.6 (Roku)")
                if transfer.AsyncGetToFile(path + ".part") then active[DText(transfer.GetIdentity())] = {transfer: transfer, path: path, temp: path + ".part", url: url, started: clock.TotalMilliseconds()}
            end if
        end while
        m.top.stats = {downloaded: m.downloaded, hits: m.hits, failed: m.failed, bytes: m.bytes, entries: m.index.Count(), active: active.Count(), queued: queue.Count()}
    end while
end sub

sub trimArtworkCache(fs as object, active as object)
    while m.bytes > 16777216 or m.index.Count() > 80
        oldest = "" : at = 2147483647
        for each path in m.index
            protected = false
            for each key in active
                if active[key].path = path then protected = true
            end for
            if not protected and m.index[path].at <= at then oldest = path : at = m.index[path].at
        end for
        if oldest = "" then exit while
        fs.Delete(oldest) : m.bytes -= m.index[oldest].size : m.index.Delete(oldest)
    end while
end sub

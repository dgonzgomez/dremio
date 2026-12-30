function DStreamFormat(stream as object) as string
    url = LCase(DText(DGet(stream, "url"))).Split("?")[0]
    description = DDescription(stream)
    if Right(url, 5) = ".m3u8" or DMatches(description, "\.m3u8\b") then return "hls"
    if Right(url, 4) = ".mpd" or DMatches(description, "\.mpd\b") then return "dash"
    if DMatches(url + " " + description, "\.(mkv|webm)(\b|$)") then return "mkv"
    return "mp4"
end function

function DDescription(stream as object) as string
    hints = DGet(stream, "behaviorHints", {})
    return LCase(DText(DGet(stream, "name")) + " " + DText(DGet(stream, "title")) + " " + DText(DGet(stream, "description")) + " " + DText(DGet(hints, "filename")))
end function

function DQuality(stream as object) as string
    description = DDescription(stream)
    if Instr(1, description, "2160") > 0 or Instr(1, description, "4k") > 0 then return "4K"
    for each quality in ["1080p", "720p", "480p", "360p"]
        if Instr(1, description, quality) > 0 then return quality
    end for
    return "Auto"
end function

function DSizeGb(stream as object) as dynamic
    size = DNum(DGet(DGet(stream, "behaviorHints", {}), "videoSize"))
    if size > 0 then return size / 1073741824.0
    matches = CreateObject("roRegex", "([0-9]+(?:[.,][0-9]+)?)\s*(gb|gib|mb|mib)\b", "i").Match(DDescription(stream))
    if matches.Count() < 3 then return invalid
    size = Val(matches[1].Replace(",", "."))
    if Left(LCase(matches[2]), 1) = "m" then size = size / 1024.0
    return size
end function

function DStreamScore(stream as object, preferred as string) as integer
    description = DDescription(stream) : quality = DQuality(stream) : score = 0
    if DMatches(description, "cached|⚡|\[[a-z]{2}\+\]") then score += 200
    if DMatches(description, "uncached|download") then score -= 800
    if quality = preferred
        if quality = "4K" then score += 840 else score += 440
    else if quality = "1080p"
        score += 300
    else if quality = "720p"
        score += 230
    else if quality = "480p"
        score += 130
    else if quality = "4K"
        score -= 900
    else
        score += 50
    end if
    if DMatches(description, "x264|h264|h\.264") then score += 90
    if DMatches(description, "x265|hevc") then score -= 70
    if DMatches(description, "hdr|10bit|10 bit") then score -= 170
    if DMatches(description, "dv\||dolby vision|av1|8k") then score -= 600
    if DMatches(description, "english|eng|🇬🇧|🇺🇸") then score += 40
    if Instr(1, description, "aac") > 0 then score += 30
    return score
end function

function DAudioCodec(description as string) as string
    if DMatches(description, "true[ ._-]?hd|\batmos[ ._-]?true") then return "mat"
    if DMatches(description, "\bdts(?:[ ._-]?hd)?\b") then return "dts"
    if DMatches(description, "\be[ ._-]?ac[ ._-]?3\b|\bddp(?:\d|\b)|dd\+|dolby digital plus") then return "eac3"
    if DMatches(description, "\bac[ ._-]?3\b|\bdd[ ._-]?[257]\.1|dolby digital") then return "ac3"
    if DMatches(description, "\baac(?:[ ._-]?\d|\b)") then return "aac"
    if DMatches(description, "\bopus\b") then return "opus"
    if DMatches(description, "\bflac\b") then return "flac"
    if DMatches(description, "\bmp3\b") then return "mp3"
    return ""
end function

function DSelectStreams(streams as object, state as object, capabilities = invalid as dynamic) as object
    out = [] : seen = {}
    for each stream in streams
        url = DText(DGet(stream, "url")) : description = DDescription(stream)
        skip = not DHttps(url) or seen.DoesExist(url)
        audioCodec = DAudioCodec(description)
        if capabilities <> invalid and audioCodec <> ""
            if DGet(capabilities, audioCodec, true) = false then skip = true
        end if
        if DMatches(description, "8k|dolby vision|dv\|") then skip = true
        if DQuality(stream) = "4K" and state.resolution <> "4K" then skip = true
        if not state.hdr and DMatches(description, "hdr|dovi|dolby vision|\bdv\b") then skip = true
        if not skip
            score = DStreamScore(stream, state.resolution) : size = DSizeGb(stream)
            if capabilities <> invalid and audioCodec <> "" then score += 100
            if state.dataSaver
                if size = invalid
                    score -= 10000
                else if size >= 7
                    score -= 20000
                end if
            end if
            headers = {} : rawHeaders = DGet(DGet(DGet(stream, "behaviorHints", {}), "proxyHeaders", {}), "request", {})
            for each key in rawHeaders
                value = DText(rawHeaders[key])
                if DMatches(key, "^[a-z0-9-]+$") and not DMatches(value, "[\r\n]") then headers[key] = value
            end for
            detail = DText(DGet(stream, "title", DGet(stream, "description", DGet(stream, "name", ""))))
            detail = detail.Replace(Chr(10), " · ")
            out.Push({url: url, quality: DQuality(stream), label: DQuality(stream) + " · " + Left(detail, 140), format: DStreamFormat(stream), audioCodec: audioCodec, score: score, headers: headers, sizeGb: size})
            seen[url] = true
        end if
    end for
    return DTake(DSort(out, "score"), 8)
end function

function DAddonLink(input as string) as string
    input = input.Trim()
    markdown = CreateObject("roRegex", "^\[[^\]]*\]\(([^\r\n]+)\)$", "").Match(input)
    if markdown.Count() > 1 then input = markdown[1]
    if Len(input) >= 2
        first = Left(input,1) : last = Right(input,1)
        if (first = "<" and last = ">") or (first = Chr(34) and last = Chr(34)) or (first = Chr(39) and last = Chr(39)) then input = Mid(input,2,Len(input) - 2).Trim()
    end if
    input = input.Replace(Chr(13),"").Replace(Chr(10),"").Replace(Chr(9),"")
    wrapper = CreateObject("roRegex","^https://app\.strem\.io/(?:shell-v[0-9.]+/)?#/addons/[^?#]*\?([^#]+)$","i").Match(input)
    if wrapper.Count() > 1
        encoded = "" : found = 0
        for each param in wrapper[1].Split("&")
            if Left(param,6) = "addon=" then found++ : encoded = Mid(param,7)
        end for
        if found <> 1 or DMatches(encoded,"%(?![0-9a-f]{2})") then return ""
        input = encoded.DecodeUriComponent()
        if DMatches(input,"[\s#]") then return ""
    end if
    if Left(LCase(input),10) = "stremio://" then return "https://" + Mid(input,11)
    return input
end function

function DValidAddonLink(link as string) as boolean
    return DMatches(link,"^https://[^/@?# :]+(?::[0-9]{1,5})?/(?:[^?#\r\n]*/)?manifest\.json(?:\?[^#\r\n]*)?$")
end function

function DAddonResourceLink(manifest as string, resource as string) as string
    query = "" : at = Instr(1,manifest,"?")
    if at > 0 then query = Mid(manifest,at) : manifest = Left(manifest,at - 1)
    return Left(manifest,Len(manifest) - Len("manifest.json")) + resource + query
end function

function DAddonId(link as string, manifest as object) as string
    if not DValidAddonLink(link) then return ""
    if DMatches(link, "^https://addon\.debridio\.com(?::443)?/") then return "debridio"
    if DMatches(link, "^https://torrentio\.strem\.fun(?::443)?/") then return "torrentio"
    identity = DText(DGet(manifest, "id")) + " " + DText(DGet(manifest, "name"))
    if DMatches(identity, "(^|[. /_-])comet($|[. /_-])") then return "comet"
    return ""
end function

function DStreamManifest(manifest as object) as boolean
    for each resource in DList(DGet(manifest, "resources", []))
        if Type(resource) = "roString" or Type(resource) = "String"
            if resource = "stream" then return true
        else if DGet(resource, "name") = "stream"
            return true
        end if
    end for
    return false
end function

function DPlayableEpisodes(meta as object, now = 0 as integer) as object
    if now = 0 then now = DNow()
    videos = []
    for each ep in DList(DGet(meta, "videos", []))
        released = DText(DGet(ep, "released", DGet(ep, "firstAired", ""))) : aired = true
        if released <> ""
            at = CreateObject("roDateTime") : at.FromISO8601String(released)
            aired = at.AsSeconds() <= now
        end if
        if DText(DGet(ep, "id")) <> "" and aired
            ep = DMerge({}, ep)
            ep.order = DNum(DGet(ep, "season")) * 10000 + DNum(DGet(ep, "episode"))
            videos.Push(ep)
        end if
    end for
    return DSort(videos, "order", false)
end function

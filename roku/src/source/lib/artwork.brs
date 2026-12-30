' Keep unknown image services untouched; only resize public providers with known size paths.
function DArtworkUrl(url as string, role = "poster" as string) as string
    size = "w342"
    if role = "episode" then size = "w500"
    if role = "background" then size = "w1280"
    if Instr(1,url,"https://image.tmdb.org/t/p/") = 1
        parts = url.Split("/")
        if parts.Count() >= 7 then parts[5] = size : return parts.Join("/")
    end if
    if role = "episode" and Instr(1,url,"https://episodes.metahub.space/") = 1
        ' This service proxies TMDB's standard widths; 500px covers a 367px tile.
        if Right(url, 9) = "/w780.jpg" then return Left(url, Len(url) - 9) + "/w500.jpg"
    end if
    return url
end function

function DPublicArtwork(url as string) as boolean
    if Instr(1,url,"?") > 0 or Instr(1,url,"@") > 0 then return false
    for each host in ["https://image.tmdb.org/", "https://images.metahub.space/", "https://episodes.metahub.space/"]
        if Left(url,Len(host)) = host then return true
    end for
    return false
end function

function DArtworkPath(url as string) as string
    if not DPublicArtwork(url) then return ""
    bytes = CreateObject("roByteArray") : bytes.FromAsciiString(url)
    hash = CreateObject("roEVPDigest") : hash.Setup("sha256")
    return "cachefs:/dremio-art/" + hash.Process(bytes) + ".jpg"
end function

function DArtworkUri(url as string, role = "poster" as string) as string
    url = DArtworkUrl(url,role) : path = DArtworkPath(url)
    if path <> ""
        ' Render callbacks use an in-memory index; all filesystem work stays in the Task.
        cached = m.global.artworkCache
        if GetInterface(cached,"ifAssociativeArray") <> invalid
            if cached.DoesExist(path)
                m.global.artworkLocalReads = m.global.artworkLocalReads + 1
                return path
            end if
        end if
    end if
    return url
end function

function DArtworkPlan(images as object) as object
    out = [] : seen = {}
    for each image in DList(images)
        url = DArtworkUrl(DText(DGet(image,"url")),DText(DGet(image,"role","poster")))
        if DPublicArtwork(url) and not seen.DoesExist(url)
            seen[url] = true : out.Push(url)
            if out.Count() >= 12 then exit for
        end if
    end for
    return out
end function

function DHasArtwork(meta as object, role = "poster" as string) as boolean
    url = DText(DGet(meta,role))
    if url = "" then return false
    if m.global = invalid then return true
    availability = m.global.artworkAvailability
    if GetInterface(availability,"ifAssociativeArray") <> invalid
        known = DGet(availability,DText(DGet(meta,"id")),{})
        if DGet(known,role) = false then return false
    end if
    missing = m.global.artworkMissingPaths
    if GetInterface(missing,"ifAssociativeArray") <> invalid
        if missing.Count() > 0
            if missing.DoesExist(DArtworkPath(DArtworkUrl(url,role))) then return false
        end if
    end if
    return true
end function

function DFeaturedArtworkReady(meta as object) as boolean
    if not DHasArtwork(meta) or not DHasArtwork(meta,"background") then return false
    cached = m.global.artworkCache
    if GetInterface(cached,"ifAssociativeArray") = invalid then return false
    for each role in ["poster","background"]
        path = DArtworkPath(DArtworkUrl(DText(DGet(meta,role)),role))
        if path = "" or not cached.DoesExist(path) then return false
    end for
    return true
end function

' Mirrors lib/catalog.dart. Context comes from source catalogs, never a shelf position.
function DRecXor(a as double, b as double) as double
    ah = DRFloorDiv(a,65536.0#) : bh = DRFloorDiv(b,65536.0#)
    al = Int(a - ah * 65536.0#) : bl = Int(b - bh * 65536.0#)
    high = (Int(ah) Or Int(bh)) And (65535 - (Int(ah) And Int(bh)))
    low = (al Or bl) And (65535 - (al And bl))
    return high * 65536.0# + low
end function

function DRecMod(value as double, modulo as double) as double
    return value - DRFloorDiv(value,modulo) * modulo
end function

' Dart VM StringHasher/CombineHashes/FinalizeHash; BSD license in data/.
function DDartHash16(value as string) as integer
    hash = 0.0#
    for i = 1 to Len(value)
        hash = DRecMod(hash + Asc(Mid(value,i,1)),4294967296.0#)
        hash = DRecMod(hash * 1025.0#,4294967296.0#)
        hash = DRecXor(hash,DRFloorDiv(hash,64.0#))
    end for
    hash = DRecMod(hash * 9.0#,4294967296.0#)
    hash = DRecXor(hash,DRFloorDiv(hash,2048.0#))
    hash = DRecMod(hash * 32769.0#,1073741824.0#)
    if hash = 0 then return 1
    return Int(DRecMod(hash,65536.0#))
end function

function DRecClock() as object
    date = CreateObject("roDateTime") : date.ToLocalTime() : year = date.GetYear()
    epoch = CreateObject("roDateTime") : epoch.FromISO8601String(DText(year) + "-01-01T00:00:00Z")
    zone = CreateObject("roDeviceInfo").GetTimeZone()
    january = {"US/Pacific":480,"America/Los_Angeles":480,"Canada/Pacific":480,"US/Mountain":420,"America/Denver":420,"US/Central":360,"America/Chicago":360,"US/Eastern":300,"America/New_York":300,"Canada/Eastern":300,"US/Alaska":540,"US/Hawaii":600,"UTC":0,"GMT":0}
    offset = DNum(DGet(january,zone,epoch.GetTimeZoneOffset())) * 60
    now = DNow() : day = year * 1000 + Int(DRFloorDiv(1.0# * now - epoch.AsSeconds() - offset,86400.0#))
    return {year:year,day:day,now:now}
end function

function DRecContext(catalogs as object, clock = invalid as dynamic) as object
    if clock = invalid then clock = DRecClock()
    context = {known:{},popular:{},streaming:{},released:{},year:clock.year,day:clock.day,now:clock.now}
    for each spec in catalogs
        service = false
        for each key in ["/x-nfx","/x-amp","/x-dnp","/x-hbm","/x-atp"]
            if Right(spec,Len(key)) = key then service = true
        end for
        for each meta in catalogs[spec]
            if Instr(1,spec,"/year/") = 0 then context.known[meta.id] = true
            if service then context.streaming[meta.id] = true
            released = DText(DGet(meta,"released"))
            if released <> "" and not context.released.DoesExist(meta.id) then context.released[meta.id] = released
        end for
    end for
    for each kind in ["movie","series"]
        for each suffix in ["/top","/x-trending","/x-week"]
            items = DList(DGet(catalogs,kind + suffix,[]))
            for i = 0 to items.Count() - 1
                key = kind + ":" + items[i].id : score = 1.0# - i / (1.0# * items.Count())
                if score > DNum(DGet(context.popular,key,-1)) then context.popular[key] = score
            end for
        end for
    end for
    return context
end function

function DRecPool(catalogs as object) as object
    keys = catalogs.Keys() : keys.Sort() : out = [] : seen = {}
    for each kind in ["movie","series"]
        for each key in keys
            if Left(key,Len(kind) + 1) = kind + "/"
                for each meta in catalogs[key]
                    if not seen.DoesExist(meta.id) then seen[meta.id] = true : out.Push(meta)
                end for
            end if
        end for
    end for
    return out
end function

function DRecSeed(pool as object) as object
    catalogs = {"movie/top":[],"series/top":[]}
    for each meta in pool
        key = DText(DGet(meta,"type","movie")) + "/top"
        if catalogs.DoesExist(key) then catalogs[key].Push(meta)
    end for
    return catalogs
end function

function DTheatrical(meta as object, state as object, context as object) as boolean
    if DGet(meta,"type") <> "movie" then return false
    noStreams = DNum(DGet(DGet(state,"noStreams",{}),meta.id))
    if noStreams > 0 and context.now - noStreams < 3 * 86400 then return true
    if context.streaming.DoesExist(meta.id) then return false
    released = DText(DGet(context.released,meta.id,DGet(meta,"released")))
    if released <> ""
        date = CreateObject("roDateTime") : date.FromISO8601String(released)
        return DRFloorDiv(1.0# * context.now - date.AsSeconds(),86400.0#) < 45
    end if
    return false
end function

function DRecPopularity(meta as object, context as object) as double
    return 1.0# * DNum(DGet(context.popular,DText(DGet(meta,"type","movie")) + ":" + meta.id))
end function

function DRecJitter(key as string, context as object) as double
    memo = DGet(m,"recommendationJitter")
    if memo = invalid or DGet(memo,"day") <> context.day then memo = {day:context.day,values:{}} : m.recommendationJitter = memo
    if memo.values.DoesExist(key) then return memo.values[key]
    value = DDartHash16(key + DText(context.day)) / 65535.0#
    if memo.values.Count() >= 8192 then memo.values = {}
    memo.values[key] = value
    return value
end function

function DRecWide(items as object, skip as object, count as integer) as object
    out = []
    for each meta in items
        if DHasArtwork(meta) and DHasArtwork(meta,"background") and not skip.DoesExist(meta.id) then out.Push(meta)
        if out.Count() >= count then exit for
    end for
    return out
end function

function DRecommendationHeroes(pool as object, state as object, page as string, context as object) as object
    movies = [] : series = []
    for each meta in pool
        if DGet(meta,"type") = "series" then series.Push(meta) else movies.Push(meta)
    end for
    home = DMix(DRecWide(DRanked(movies,state,"heroHome",7.3,context),{},3),DRecWide(DRanked(series,state,"heroHome",7.3,context),{},2))
    if page = "Home" then return home
    skip = {}
    for each meta in home : skip[meta.id] = true : end for
    if page = "Movies" then return DRecWide(DRanked(movies,state,"heromovie",7.3,context),skip,5)
    return DRecWide(DRanked(series,state,"heroseries",7.3,context),skip,5)
end function

function DRecommendationGenres(kind as string, state as object, context as object, count as integer) as object
    liked = [] : rest = []
    for each name in DGenres(kind)
        affinity = DNum(DGet(state.genres,name))
        if affinity > 0 then liked.Push({name:name,score:affinity}) else rest.Push({name:name,score:DRecJitter(name,context)})
    end for
    out = []
    for each item in DTake(DSort(liked,"score"),2) : out.Push(item.name) : end for
    for each item in DSort(rest,"score",false)
        if out.Count() < count then out.Push(item.name)
    end for
    return out
end function

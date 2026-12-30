function DBundled() as object
    out = []
    for each name in ["movies", "series"]
        raw = ParseJson(ReadAsciiFile("pkg:/data/" + name + ".json"))
        kind = "movie"
        if name = "series" then kind = "series"
        out.Append(DNormalized(DList(DGet(raw, "metas", [])), kind))
    end for
    return out
end function

function DVisible(items as object, state as object) as object
    context = DGet(m,"recommendationContext")
    if context = invalid then context = DRecContext(DRecSeed(items))
    out = []
    for each meta in items
        if DHasArtwork(meta) and not DTheatrical(meta,state,context) then out.Push(meta)
    end for
    return out
end function

function DRanked(items as object, state as object, salt as string, floor = 7.0 as double, context = invalid as dynamic) as object
    if context = invalid then context = DRecContext(DRecSeed(items))
    out = [] : peak = 0
    for each genre in state.genres
        if state.genres[genre] > peak then peak = state.genres[genre]
    end for
    for each meta in items
        rating = DNum(DGet(meta,"imdbRating"))
        if (Left(salt,4) <> "hero" or DFeaturedAudience(meta,context)) and DHasArtwork(meta) and DHasArtwork(meta,"background") and rating >= floor and context.known.DoesExist(meta.id) and not DTheatrical(meta,state,context) and not state.saved.DoesExist(meta.id) and not state.history.DoesExist(meta.id)
            affinity = 0
            for each genre in DList(DGet(meta,"genres",[])) : affinity += DGet(state.genres,genre,0) : end for
            weight = 0.0#
            if peak > 0 then weight = 2.5# * DClamp(affinity / (1.0# * peak),0,1)
            year = Val(Left(DText(DGet(meta,"releaseInfo",DGet(meta,"year"))),4)) : fresh = 0.0#
            if year >= context.year - 1 then fresh = .5#
            scored = DMerge({},meta)
            scored.score = DRatingLift(meta,rating,context) * 1.1# + DRecPopularity(meta,context) * 1.3# + fresh + weight + DRecJitter(meta.id + salt,context) * .6#
            out.Push(scored)
        end if
    end for
    return DSort(out,"score")
end function

function DSimilar(meta as object, pool as object, state = invalid as dynamic, context = invalid as dynamic) as object
    if state = invalid then state = {noStreams:{}}
    if context = invalid then context = DRecContext(DRecSeed(pool))
    out = [] : genres = DList(DGet(meta,"genres",[]))
    if genres.Count() = 0 then return out
    for each candidate in pool
        rating = DNum(DGet(candidate,"imdbRating"))
        if DHasArtwork(candidate) and DHasArtwork(candidate,"background") and rating >= 6.5 and candidate.id <> meta.id and DGet(candidate,"type") = DGet(meta,"type") and not DTheatrical(candidate,state,context)
            shared = 0
            for each genre in DList(DGet(candidate,"genres",[]))
                for each wanted in genres
                    if wanted = genre then shared++ : exit for
                end for
            end for
            if shared > 0
                candidate = DMerge({},candidate)
                candidate.score = shared / (1.0# * genres.Count()) * 3 + DRatingLift(candidate,rating,context) + DRecPopularity(candidate,context) + DRecJitter(candidate.id + meta.id,context) * .4#
                out.Push(candidate)
            end if
        end if
    end for
    return DDistinctPicks(DSort(out,"score"),{})
end function

function DRow(title as string, items as object, limit = 20 as integer) as object
    return {title: title, items: DTake(DUnique(items), limit)}
end function

function DLocalRows(page as string, state as object) as object
    rows = []
    if page = "Orbit" then return []
    if page = "My List"
        items = [] : for each id in state.saved : items.Push(state.saved[id]) : end for
        rows.Push(DRow("My List", items, items.Count())) : return rows
    end if
    items = []
    for each entry in DHistory(state)
        meta = DMerge({}, entry.meta) : meta.resumeVideo = entry.video
        meta.progress = 0
        if entry.duration > 0 then meta.progress = DClamp(entry.position / entry.duration, 0, 1)
        if entry.DoesExist("episode") then meta.episode = entry.episode
        items.Push(meta)
    end for
    if page = "History"
        rows.Push(DRow("Played in Dremio", items, items.Count()))
    else if items.Count() > 0
        rows.Push(DRow("Continue watching", items))
    end if
    return rows
end function

sub DRememberCatalog(spec as string, items as object)
    m.catalogs[spec] = items : m.catalogDeltas[spec] = items
    m.recommendationContext = DRecContext(m.catalogs)
end sub

function DBrowsePageValue(rows as object) as object
    job = m.top.job : context = m.recommendationContext : pool = DRecPool(m.catalogs)
    page = DText(DGet(job,"page","Home"))
    heroes = DRecommendationHeroes(pool,job.state,page,context) : skip = {} : picks = []
    for each meta in heroes : skip[meta.id] = true : end for
    for each meta in DRanked(pool,job.state,"picks" + page,7.0,context)
        if not skip.DoesExist(meta.id) then picks.Push(meta)
    end for
    updated = []
    for each row in rows
        if row.title = "For you" then updated.Push({title:"For you",items:picks}) else updated.Push(row)
    end for
    return {rows:DCombineRows(updated,page,heroes),pool:pool,heroes:heroes,context:context,catalogDelta:m.catalogDeltas}
end function

sub DPublishPage(rows as object, pool as object)
    if not DGet(m,"publishEnabled",false) then return
    value = DBrowsePageValue(rows)
    m.top.result = {token:m.top.job.token,action:m.top.job.action,partial:true,value:value}
    m.catalogDeltas = {}
end sub

function DCivilDay() as integer
    date = CreateObject("roDateTime") : date.ToLocalTime()
    return date.GetYear() * 10000 + date.GetMonth() * 100 + date.GetDayOfMonth()
end function

function DDailyShelf(items as object, day = 0 as integer, limit = 20 as integer) as object
    if day = 0 then day = DCivilDay()
    shuffled = []
    for each item in items : shuffled.Push(item) : end for
    rng = DRSeed(day * 10007.0# + 9601)
    for i = shuffled.Count() - 1 to 1 step -1
        j = DRInt(rng,i + 1) : value = shuffled[i] : shuffled[i] = shuffled[j] : shuffled[j] = value
    end for
    return DTake(shuffled,limit)
end function

function DInitialBrowseRows(page as string, state as object, pool as object, context = invalid as dynamic, rank = true as boolean) as object
    if context = invalid then context = DRecContext(DRecSeed(pool))
    rows = DLocalRows(page,state)
    if rank
        heroes = DRecommendationHeroes(pool,state,page,context) : skip = {} : recommended = []
        for each meta in heroes : skip[meta.id] = true : end for
        for each meta in DRanked(pool,state,"picks" + page,7.0,context)
            if not skip.DoesExist(meta.id) then recommended.Push(meta)
        end for
        rows.Push({title:"For you",items:recommended})
    else
        rows.Push(DRow("For you",[]))
    end if
    for each kind in DBrowseKinds(page)
        top = []
        for each meta in pool
            if meta.type = kind then top.Push(meta)
        end for
        top = DVisible(top, state) : label = DBrowseLabel(kind)
        rows.Push({title:"Popular " + label,items:top})
    end for
    if page = "Movies"
        raw = ParseJson(ReadAsciiFile("pkg:/data/mexican-cinema.json"))
        mexican = DVisible(DNormalized(DList(DGet(raw,"metas",[])),"movie"),state)
        if mexican.Count() > 0 then rows.Push({title:"Mexican Cinema",items:DDailyShelf(mexican,0,mexican.Count())})
    end if
    return rows
end function

function DBrowseKinds(page as string) as object
    if page = "Movies" then return ["movie"]
    if page = "Series" then return ["series"]
    return ["movie", "series"]
end function

function DBrowseLabel(kind as string) as string
    if kind = "series" then return "series"
    return "movies"
end function

function DPage(page as string, state as object, fresh = true as boolean) as object
    rows = DLocalRows(page, state) : pool = DBundled()
    if page = "My List" then return {rows: rows, pool: pool}
    if page = "History" or page = "Orbit" then return DSocialPage(page, state, pool)
    m.catalogs = DMerge(DRecSeed(pool),DGet(m.top.job,"catalogs",{})) : m.catalogDeltas = {}
    m.recommendationContext = DRecContext(m.catalogs)
    kinds = DBrowseKinds(page) : topPool = [] : urls = []
    for each kind in kinds : urls.Push(DCinemeta() + "/catalog/" + kind + "/top.json") : end for
    fetched = {}
    if fresh then fetched = DPublicBatch(urls, 21600)
    for i = 0 to kinds.Count() - 1
        kind = kinds[i] : top = DNormalized(DList(DGet(DGet(fetched, urls[i]),"metas",[])), kind)
        if top.Count() = 0
            for each meta in pool
                if meta.type = kind then top.Push(meta)
            end for
        end if
        DRememberCatalog(kind + "/top",top) : topPool.Append(top)
    end for
    pool.Append(topPool) : rows = DInitialBrowseRows(page,state,topPool,m.recommendationContext)
    ' Publish movies and series together before any optional shelves can delay them.
    DPublishPage(rows, pool)
    if fresh
        year = CreateObject("roDateTime").GetYear()
        for each spec in [["x-trending", "Trending"], ["imdbRating", "Highest rated"], ["year/genre=" + DText(year), "New releases"], ["x-week", "This week"], ["x-fresh", "Fresh picks"]]
            for each kind in kinds
                raw = DCatalog(kind + "/" + spec[0]) : DRememberCatalog(kind + "/" + spec[0],raw)
                items = DVisible(raw,state) : pool.Append(items)
                if items.Count() > 0 then rows.Push({title:spec[1] + " · " + DBrowseLabel(kind), items:items})
            end for
            DPublishPage(rows, pool)
        end for
        for each kind in kinds
            chosen = DRecommendationGenres(kind,state,m.recommendationContext,4)
            if page = "Home" then chosen = DRecommendationGenres("movie",state,m.recommendationContext,2)
            for each genre in DGenres(kind)
                raw = DCatalog(kind + "/top/genre=" + DEncode(genre)) : DRememberCatalog(kind + "/top/genre=" + genre,raw)
                show = false
                for each wanted in chosen
                    if wanted = genre then show = true
                end for
                if show
                    items = DVisible(raw,state) : pool.Append(items)
                    if items.Count() > 0 then rows.Push({title:genre + " · " + DBrowseLabel(kind), items:items})
                end if
            end for
        end for
        for each service in [["nfx", "Netflix"], ["amp", "Prime Video"], ["dnp", "Disney+"], ["hbm", "HBO Max"], ["atp", "Apple TV+"]]
            for each kind in kinds
                raw = DCatalog(kind + "/x-" + service[0]) : DRememberCatalog(kind + "/x-" + service[0],raw)
                items = DVisible(raw,state) : pool.Append(items)
                if items.Count() > 0 then rows.Push({title:service[1] + " · " + DBrowseLabel(kind), items:items})
            end for
            DPublishPage(rows, pool)
        end for
    end if
    return DBrowsePageValue(rows)
end function

function DLookback(start as integer, state = invalid as dynamic) as object
    urls = []
    for year = start to start + 9
        for each skip in [0,20,40]
            url = "https://tmdb.elfhosted.com/catalog/movie/tmdb.year/genre=" + DText(year)
            if skip > 0 then url += "&skip=" + DText(skip)
            urls.Push(url + ".json")
        end for
    end for
    fetched = DPublicBatch(urls, 30 * 86400) : years = [] : seen = {} : ranked = [] : rng = DRDaily(start)
    for year = start to start + 9
        items = []
        for each skip in [0,20,40]
            url = "https://tmdb.elfhosted.com/catalog/movie/tmdb.year/genre=" + DText(year)
            if skip > 0 then url += "&skip=" + DText(skip)
            items.Append(DNormalized(DList(DGet(DGet(fetched,url + ".json",{}),"metas",[])),"movie"))
        end for
        items = DUnique(items) : years.Push({title: DText(year),items: items})
        for i = 0 to items.Count() - 1
            meta = items[i]
            if not seen.DoesExist(meta.id)
                seen[meta.id] = true : scored = DMerge({},meta)
                scored.score = (1.0# - 1.0# * i / items.Count()) * 3 + DNum(DGet(meta,"imdbRating")) - 7 + DRDouble(rng) * 2
                ranked.Push(scored)
            end if
        end for
    end for
    all = DSort(ranked,"score")
    if state <> invalid then all = DVisible(all,state)
    heroes = [] : lead = {}
    for each meta in DLookbackRow(all,{})
        if DText(DGet(meta,"background")) <> "" then heroes.Push(meta) : lead[meta.id] = true
        if heroes.Count() = 5 then exit for
    end for
    if heroes.Count() = 0 and all.Count() > 0 then heroes.Push(all[0]) : lead[all[0].id] = true
    used = {} : reserved = DDistinctPicks(DList(heroes),used) : rows = [] : best = []
    for each meta in all
        if not lead.DoesExist(meta.id) then best.Push(meta)
    end for
    rows.Push(DRow("Best of the " + DText(start) + "s",DLookbackRow(best,used)))
    rng = DRDaily(start + 1) : rated = []
    for each meta in all
        score = DNum(DGet(meta,"imdbRating")) + DRDouble(rng) * .8
        if DNum(DGet(meta,"imdbRating")) >= 7.5 then scored = DMerge({},meta) : scored.score = score : rated.Push(scored)
    end for
    rows.Push(DRow("Highest Rated",DLookbackRow(DSort(rated,"score"),used)))
    if start = 2000 or start = 2010 then rows.Push(DRow("Teen Comedies",DLookbackRow(DPartyComedies(all,start),used)))
    families = [] : counts = {} : genreOrder = []
    for each meta in all
        if DFamily(meta) then families.Push(meta)
        for each genre in DList(DGet(meta,"genres",[]))
            if not counts.DoesExist(genre) then counts[genre] = 0 : genreOrder.Push(genre)
            counts[genre]++
        end for
    end for
    rows.Push(DRow("Family",DLookbackRow(families,used,true)))
    genres = []
    for each genre in genreOrder
        if counts[genre] >= 8 and genre <> "Family" then genres.Push({name:genre,count:counts[genre]})
    end for
    for each genre in DTake(DSort(genres,"count"),6)
        picks = []
        for each meta in all
            for each tag in DList(DGet(meta,"genres",[]))
                if tag = genre.name then picks.Push(meta) : exit for
            end for
        end for
        rows.Push(DRow(genre.name,DLookbackRow(picks,used)))
    end for
    for each year in years
        available = {}
        for each meta in year.items : available[meta.id] = true : end for
        ordered = []
        for each meta in all
            if available.DoesExist(meta.id) then ordered.Push(meta)
        end for
        rows.Push(DRow(year.title,DLookbackRow(ordered,used)))
    end for
    return {rows:rows,pool:all,heroes:heroes}
end function

function DPartyComedies(items as object, decade as integer) as object
    names = ParseJson(ReadAsciiFile("pkg:/data/party-comedies.json")) : party = []
    for each meta in items
        name = LCase(DText(DGet(meta,"name"))).Replace("&"," ")
        name = CreateObject("roRegex","[^a-z0-9 ]","").ReplaceAll(name,"")
        name = CreateObject("roRegex","\s+","").ReplaceAll(name," ").Trim()
        comedy = false
        for each genre in DList(DGet(meta,"genres",[]))
            if LCase(genre) = "comedy" then comedy = true
        end for
        if not DFamily(meta) and (DGet(names,name,false) or (comedy and DMatches(DText(DGet(meta,"description")),"\b(stoners?|potheads?|marijuana|cannabis|fraternity|frat|bachelor party|house party|wild party|spring break|debauchery)\b")))
            pick = DMerge({},meta) : pick.partyKey = pick.id + ":" + DText(DGet(pick,"name")) : party.Push(pick)
        end if
    end for
    party = DSort(party,"partyKey",false) : today = CreateObject("roDateTime") : today.ToLocalTime()
    day = today.GetYear() * 10000 + today.GetMonth() * 100 + today.GetDayOfMonth()
    rng = DRSeed(day * 10007.0# + decade)
    for i = party.Count() - 1 to 1 step -1
        j = DRInt(rng,i + 1) : value = party[i] : party[i] = party[j] : party[j] = value
    end for
    return party
end function

function DFamily(meta as object) as boolean
    for each genre in DList(DGet(meta, "genres", []))
        if DMatches(genre, "^(family|children|kids)$") then return true
    end for
    return false
end function

function DLookbackRow(items as object, used as object, family = false as boolean) as object
    fresh = DDistinctPicks(items,DMerge({},used),items.Count())
    adults = [] : kids = []
    for each meta in fresh
        if DFamily(meta) and not family then kids.Push(meta) else adults.Push(meta)
    end for
    out = []
    for each meta in adults
        if out.Count() >= 20 then exit for
        out.Push(meta)
        if out.Count() Mod 8 = 7 and kids.Count() > 0 and out.Count() < 20 then out.Push(kids.Shift())
    end for
    while out.Count() < 20 and kids.Count() > 0 and out.Count() < adults.Count() + 2
        out.Push(kids.Shift())
    end while
    return DDistinctPicks(out,used)
end function

function DMix(a as object, b as object) as object
    out = [] : count = a.Count()
    if b.Count() > count then count = b.Count()
    for i = 0 to count - 1
        if i < a.Count() then out.Push(a[i])
        if i < b.Count() then out.Push(b[i])
    end for
    return DUnique(out)
end function

function DCombineRows(rows as object, page as string, heroes = invalid as dynamic) as object
    if page <> "Home" and page <> "Movies" and page <> "Series" then return rows
    grouped = {} : order = []
    for each row in rows
        key = row.title.Split(" · ")[0]
        if not grouped.DoesExist(key)
            grouped[key] = row.items : order.Push(key)
        else
            grouped[key] = DMix(grouped[key], row.items)
        end if
    end for
    labels = {"Continue watching": "Continue Watching", "For you": "Recommended for You", "Trending": "Trending Today", "Popular movies": "Popular Movies", "Popular series": "Popular Series", "This week": "This Week", "New releases": "New Releases", "Fresh picks": "Fresh Picks", "Highest rated": "Top Rated", "Netflix": "On Netflix", "Prime Video": "On Prime Video", "Disney+": "On Disney+", "HBO Max": "On HBO Max", "Apple TV+": "On Apple TV+"}
    if page <> "Home" then labels["For you"] = "Recommended"
    wanted = ["Continue watching", "For you", "Trending", "Popular movies", "Popular series", "This week", "New releases", "Fresh picks", "Highest rated", "Mexican Cinema", "Netflix", "Prime Video", "Disney+", "HBO Max", "Apple TV+"]
    used = {} : out = []
    reserved = DDistinctPicks(DList(heroes),used)
    wanted.Append(order)
    for each key in wanted
        if grouped.DoesExist(key)
            picks = DDistinctPicks(grouped[key],used,20,key = "Continue watching")
            if picks.Count() > 0 then out.Push({title:DGet(labels,key,key),items:picks})
            grouped.Delete(key)
        end if
    end for
    return out
end function

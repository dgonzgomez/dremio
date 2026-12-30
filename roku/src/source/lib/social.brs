function DDiary(user as string, xml as string) as object
    entries = []
    for each item in xml.Split("<item>")
        tmdb = DTag(item, "tmdb:movieId") : title = DTag(item, "letterboxd:filmTitle")
        if tmdb <> "" and title <> ""
            ratingText = DTag(item, "letterboxd:memberRating") : rating = invalid
            if ratingText <> "" then rating = Val(ratingText)
            poster = "" : found = CreateObject("roRegex", "<img src=" + Chr(34) + "([^" + Chr(34) + "]+)" + Chr(34), "i").Match(item)
            if found.Count() > 1 then poster = found[1]
            entry = {user: user, tmdb: tmdb, title: title, year: DTag(item, "letterboxd:filmYear"), watched: DTag(item, "letterboxd:watchedDate"), rating: rating, liked: DTag(item, "letterboxd:memberLike") = "Yes", poster: poster}
            entries.Push(entry)
        end if
    end for
    return entries
end function

function DFollowing(user as string, html as string) as object
    out = [] : owner = {username: user, name: user, avatar: ""} : quote = Chr(34)
    pattern = "class=" + quote + "avatar -a(24|40)" + quote + " href=" + quote + "/([^/" + quote + "]+)/" + quote + "\s*>\s*<img src=" + quote + "([^" + quote + "]+)" + quote + " alt=" + quote + "([^" + quote + "]*)" + quote
    found = CreateObject("roRegex", pattern, "is").MatchAll(html) : seen = {}
    for each match in found
        name = LCase(match[2]) : avatar = DPlain(match[3]).Replace("size=48", "size=160")
        member = {username: name, name: DPlain(match[4]), avatar: avatar}
        if name = LCase(user)
            owner = member
        else if match[1] = "40" and not seen.DoesExist(name)
            seen[name] = true : out.Push(member)
        end if
    end for
    return {owner: owner, following: out}
end function

function DLBProfile(input as string) as object
    user = LCase(input.Trim()).Replace("https://letterboxd.com/", "").Replace("http://letterboxd.com/", "").Replace("www.letterboxd.com/", "").Replace("@", "").Split("/")[0]
    if not DMatches(user, "^[a-z0-9_]{2,40}$") then return {error: "Enter a Letterboxd username."}
    rss = DHttp("https://letterboxd.com/" + user + "/rss/")
    if not rss.ok then return {error: "Couldn’t find that public Letterboxd profile."}
    titleMatch = CreateObject("roRegex", "<title>Letterboxd - (.*?)</title>", "s").Match(rss.body)
    member = {username: user, name: user, avatar: ""}
    if titleMatch.Count() > 1 then member.name = DPlain(titleMatch[1])
    following = DHttp("https://letterboxd.com/" + user + "/following/")
    if following.ok
        parsed = DFollowing(user, following.body)
        if parsed.owner.name <> user then member = parsed.owner
    end if
    return {member: member, entries: DDiary(user, rss.body)}
end function

function DLBImport(user as string) as object
    found = [] : seen = {}
    for page = 1 to 6
        url = "https://letterboxd.com/" + user + "/following/"
        if page > 1 then url += "page/" + DText(page) + "/"
        response = DHttp(url)
        if not response.ok
            if found.Count() = 0 then return {error: "Couldn’t import following. Add friends by username instead."}
            exit for
        end if
        parsed = DFollowing(user, response.body)
        for each member in parsed.following
            if not seen.DoesExist(member.username) then found.Push(member) : seen[member.username] = true
        end for
        if parsed.following.Count() < 25 then exit for
        Sleep(1200)
    end for
    return {friends: found}
end function

function DBlend(mine as object, theirs as object, played as object) as object
    own = {} : seen = {} : both = [] : forYou = [] : differences = 0.0 : rated = 0 : shared = 0
    for each entry in DTake(mine, 50) : own[entry.tmdb] = entry : end for
    for each entry in DTake(theirs, 50)
        if not seen.DoesExist(entry.tmdb)
            seen[entry.tmdb] = true
            if own.DoesExist(entry.tmdb)
                other = own[entry.tmdb] : shared++
                if other.rating <> invalid and entry.rating <> invalid then differences += Abs(other.rating - entry.rating) : rated++
                if (other.liked or DNum(other.rating) >= 4) and (entry.liked or DNum(entry.rating) >= 4) then both.Push(entry)
            else if not played.DoesExist(entry.tmdb) and (entry.liked or DNum(entry.rating) >= 4)
                entry = DMerge({}, entry) : entry.score = DNum(entry.rating, 4) : forYou.Push(entry)
            end if
        end if
    end for
    match = invalid
    if rated >= 3 then match = Int(DClamp(100 - differences / rated / 4.5 * 100 + .5, 0, 100))
    return {match: match, shared: shared, forYou: DSort(forYou, "score"), bothLoved: both}
end function

function DStars(rating as dynamic) as string
    if rating = invalid then return ""
    value = ""
    for i = 1 to Int(DNum(rating)) : value += "★" : end for
    if DNum(rating) - Int(DNum(rating)) >= .5 then value += "½"
    return value
end function

function DDiaryMetas(entries as object, pool as object) as object
    out = []
    if not m.DoesExist("lbMetas") then m.lbMetas = {}
    wanted = []
    for each entry in DTake(entries, 50)
        if not m.lbMetas.DoesExist(entry.tmdb) then wanted.Push("https://tmdb.elfhosted.com/meta/movie/tmdb:" + DEncode(entry.tmdb) + ".json")
    end for
    batch = DPublicBatch(wanted, 30 * 86400)
    for each entry in DTake(entries, 50)
        meta = DGet(m.lbMetas, entry.tmdb)
        if meta = invalid
            response = DGet(batch, "https://tmdb.elfhosted.com/meta/movie/tmdb:" + DEncode(entry.tmdb) + ".json", {})
            raw = DGet(response, "meta")
            if raw <> invalid
                id = DImdb(raw)
                if id <> "" then meta = DMeta(raw) : meta.id = id : meta.tmdb = entry.tmdb : m.lbMetas[entry.tmdb] = meta
            end if
            if meta = invalid
                for each candidate in pool
                    if LCase(DText(DGet(candidate, "name"))) = LCase(entry.title) then meta = candidate : exit for
                end for
            end if
        end if
        if meta <> invalid
            meta = DMerge({}, meta) : meta.diary = entry : meta.tmdb = entry.tmdb
            out.Push(meta)
        end if
    end for
    return out
end function

function DNoted(entries as object, pool as object, member = invalid as dynamic, favorites = false as boolean) as object
    out = DDiaryMetas(entries, pool)
    for each meta in out
        entry = meta.diary : note = DStars(entry.rating)
        if entry.liked and (not favorites or note = "") then note += "  ♥"
        if member <> invalid
            note = member.name + "  " + note : meta.noteAvatar = DText(DGet(member, "avatar"))
        else if not favorites
            months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            date = entry.watched.Split("-")
            if date.Count() = 3 then note = months[DClamp(Val(date[1]) - 1, 0, 11)] + " " + DText(Val(date[2])) + "  " + note
        end if
        meta.note = note.Trim()
    end for
    return out
end function

function DSocialPage(page as string, state as object, pool as object) as object
    rows = DLocalRows("History", state) : mine = []
    if state.letterboxd <> ""
        rss = DCachedText("https://letterboxd.com/" + state.letterboxd + "/rss/")
        if rss <> "" then mine = DDiary(state.letterboxd, rss)
    end if
    if page = "History"
        if mine.Count() > 0 then rows.Push({title: "Letterboxd diary", items: DNoted(mine, pool)})
        DPublishPage(rows, pool)
        liked = []
        for each entry in mine
            if entry.liked or DNum(entry.rating) >= 4 then liked.Push(entry)
        end for
        if liked.Count() > 0 then rows.Push({title: "Favorites", items: DNoted(liked, pool, invalid, true)})
        return {rows: rows, pool: pool, diaryCount: mine.Count()}
    end if
    rows = [] : played = {} : feeds = [] : recent = []
    for each id in state.history
        tmdb = DText(DGet(state.history[id].meta, "tmdb"))
        if tmdb <> "" then played[tmdb] = true
    end for
    members = {} : urls = []
    for each member in state.friends : urls.Push("https://letterboxd.com/" + member.username + "/rss/") : end for
    feedBatch = DPublicBatch(urls, 7200, true)
    for each member in state.friends
        rss = DText(DGet(feedBatch, "https://letterboxd.com/" + member.username + "/rss/"))
        members[member.username] = member
        if rss <> ""
            theirs = DDiary(member.username, rss) : feeds.Push({member: member, entries: theirs}) : recent.Append(theirs)
        end if
    end for
    unique = [] : seen = {}
    for each entry in DSort(recent, "watched")
        if not seen.DoesExist(entry.tmdb) then seen[entry.tmdb] = true : unique.Push(entry)
        if unique.Count() = 30 then exit for
    end for
    watched = DDiaryMetas(unique, pool)
    for each meta in watched
        entry = meta.diary : member = members[entry.user]
        meta.note = member.name + "  " + DStars(entry.rating)
        if entry.liked then meta.note += "  ♥"
        meta.noteAvatar = DText(DGet(member, "avatar"))
    end for
    if watched.Count() > 0 then rows.Push(DRow("Friends are watching", watched))
    pool.Append(watched) : heroes = []
    for each meta in watched
        if DText(DGet(meta, "background")) <> "" then heroes.Push(meta)
        if heroes.Count() = 5 then exit for
    end for
    if m.DoesExist("publishEnabled") and m.publishEnabled
        job = m.top.job : m.top.result = {token: job.token, action: "page", partial: true, value: {rows: rows, pool: DUnique(pool), heroes: heroes}}
    end if
    blends = []
    for each feed in feeds
        blend = DBlend(mine, feed.entries, played) : member = feed.member
        picks = []
        for each meta in DNoted(DTake(blend.forYou, 16), pool, member)
            if not state.history.DoesExist(meta.id) then picks.Push(meta)
        end for
        for each meta in DNoted(DTake(blend.bothLoved, 8), pool, member)
            meta.note = "You both loved it" : picks.Push(meta)
        end for
        title = "Blend with " + member.name : score = -1
        if blend.match <> invalid
            title += "  ·  " + DText(blend.match) + "% match" : score = blend.match
        else
            title += "  ·  " + DText(blend.shared) + " in common"
        end if
        if picks.Count() > 0
            blends.Push({title: title, items: picks, score: score})
            preview = [] : preview.Append(rows)
            for each ready in DSort(blends, "score") : preview.Push(DRow(ready.title, ready.items)) : end for
            DPublishPage(preview, pool)
        end if
    end for
    for each blend in DSort(blends, "score") : rows.Push(DRow(blend.title, blend.items)) : pool.Append(blend.items) : end for
    return {rows: rows, pool: DUnique(pool), heroes: heroes}
end function

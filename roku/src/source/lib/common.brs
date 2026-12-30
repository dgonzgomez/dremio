function DText(value as dynamic, fallback = "" as string) as string
    if value = invalid then return fallback
    if GetInterface(value, "ifString") <> invalid then return value
    if GetInterface(value, "ifToStr") <> invalid then return value.ToStr()
    return fallback
end function

function DGet(value as dynamic, key as string, fallback = invalid as dynamic) as dynamic
    if GetInterface(value, "ifAssociativeArray") = invalid then return fallback
    if not value.DoesExist(key) or value[key] = invalid then return fallback
    return value[key]
end function

function DList(value as dynamic) as object
    if GetInterface(value, "ifArray") <> invalid then return value
    return []
end function

function DNum(value as dynamic, fallback = 0 as float) as dynamic
    if value = invalid then return fallback
    kind = Type(value)
    if kind = "Integer" or kind = "roInt" or kind = "Float" or kind = "roFloat" or kind = "Double" or kind = "roDouble" or kind = "LongInteger" or kind = "roLongInteger" then return value
    return Val(DText(value))
end function

function DClamp(value as dynamic, low as dynamic, high as dynamic) as dynamic
    if value < low then return low
    if value > high then return high
    return value
end function

function DMatches(value as string, pattern as string) as boolean
    return CreateObject("roRegex", pattern, "i").IsMatch(value)
end function

function DUnique(items as object) as object
    found = {} : out = []
    for each item in items
        id = DText(DGet(item, "id"))
        if id <> "" and not found.DoesExist(id)
            found[id] = true : out.Push(item)
        end if
    end for
    return out
end function

function DNow() as integer
    return CreateObject("roDateTime").AsSeconds()
end function

function DDay() as integer
    return Int(DNow() / 86400)
end function

function DHash(value as string, salt = 0 as integer) as float
    n = salt Mod 65521
    for i = 1 to Len(value)
        n = (n * 31 + Asc(Mid(value, i, 1))) Mod 65521
    end for
    return n / 65521.0
end function

function DMeta(raw as dynamic, kind = "movie" as string) as object
    out = {id: DText(DGet(raw, "id")), type: DText(DGet(raw, "type", kind))}
    for each key in ["name", "poster", "background", "logo", "description", "releaseInfo", "released", "year", "imdbRating", "runtime"]
        value = DText(DGet(raw, key))
        if value <> "" then out[key] = value
    end for
    for each key in ["imdbVotes","imdb_votes","numVotes","vote_count","votes"]
        if raw.DoesExist(key)
            countText = DText(raw[key]).Replace(",","")
            if DMatches(countText,"^[0-9]+$") then out.imdbVotes = Val(countText) : exit for
        end if
    end for
    out.genres = DList(DGet(raw, "genres", DGet(raw, "genre", [])))
    return out
end function

function DImdb(raw as object) as string
    for each value in [DGet(raw, "id"), DGet(raw, "imdb_id"), FormatJson(DGet(raw, "links", []))]
        match = CreateObject("roRegex", "tt[0-9]+", "i").Match(DText(value))
        if match.Count() > 0 then return match[0]
    end for
    return ""
end function

function DGenres(kind = "movie" as string) as object
    if kind = "series" then return ["Drama", "Comedy", "Crime", "Sci-Fi", "Animation", "Mystery", "Action", "Fantasy", "Thriller", "Documentary", "Reality-TV", "Family"]
    return ["Action", "Comedy", "Thriller", "Sci-Fi", "Horror", "Animation", "Drama", "Romance", "Crime", "Family", "Adventure", "Mystery"]
end function

function DMerge(a as object, b as object) as object
    out = {} : out.Append(a) : out.Append(b) : return out
end function

function DSort(items as object, key as string, descending = true as boolean) as object
    out = [] : out.Append(items)
    if descending then out.SortBy(key, "r") else out.SortBy(key)
    return out
end function

function DTake(items as object, count as integer) as object
    out = []
    for each item in items
        if out.Count() >= count then exit for
        out.Push(item)
    end for
    return out
end function

function DPlain(value as string) as string
    value = CreateObject("roRegex", "<[^>]+>", "s").ReplaceAll(value, "")
    for each pair in [["&amp;", "&"], ["&lt;", "<"], ["&gt;", ">"], ["&quot;", Chr(34)], ["&#39;", "'"], ["&#039;", "'"]]
        value = value.Replace(pair[0], pair[1])
    end for
    return value.Trim()
end function

function DTag(value as string, tag as string) as string
    matches = CreateObject("roRegex", "<" + tag + ">(.*?)</" + tag + ">", "s").Match(value)
    if matches.Count() < 2 then return ""
    text = matches[1].Replace("<![CDATA[", "").Replace("]]>", "")
    return DPlain(text)
end function

function DHttps(value as string) as boolean
    return DMatches(value, "^https://[^/@?# :]+(?::443)?(?:/[^\r\n]*)?$")
end function

function DEncode(value as string) as string
    return CreateObject("roUrlTransfer").Escape(value)
end function

function DTextWidth(value as string, size as float, medium = false as boolean) as float
    if not m.DoesExist("fontMetrics") then m.fontMetrics = ParseJson(ReadAsciiFile("pkg:/data/font-metrics.json"))
    weight = "regular"
    if medium then weight = "medium"
    widths = m.fontMetrics[weight] : total = 0.0
    for i = 1 to Len(value)
        advance = DNum(DGet(widths, DText(Asc(Mid(value, i, 1))), 52))
        if advance <= 0 then advance = 52
        total += advance * size / 100
    end for
    return total
end function

function DWrappedLines(value as string, width as float, size as float) as integer
    lines = 1 : x = 0.0 : space = DTextWidth(" ", size)
    for each word in value.Split(" ")
        nextWidth = DTextWidth(word, size)
        if x > 0 and x + space + nextWidth > width then lines++ : x = 0
        if x > 0 then x += space
        x += nextWidth
    end for
    return lines
end function

function DSearch(query as string) as object
    plan = DSearchPlan(query)
    queries = [query]
    if plan.compact <> "" and plan.compact <> plan.phrase then queries.Push(plan.compact)
    candidates = {}
    for each items in DSearchCatalogs(queries)
        for j = 0 to items.Count() - 1
            meta = items[j] : popularity = Int(85 / (1 + j * .36))
            previous = DGet(candidates, meta.id)
            if previous = invalid or popularity > previous.popularity then candidates[meta.id] = {meta: meta, popularity: popularity}
        end for
    end for
    seedRanks = {movie: 0, series: 0}
    for each meta in DBundled()
        kind = meta.type
        if seedRanks.DoesExist(kind)
            rank = seedRanks[kind] : seedRanks[kind]++
            bonus = 20 + Int(30 / (1 + rank * .05))
            previous = DGet(candidates, meta.id)
            if previous = invalid
                candidates[meta.id] = {meta: meta, popularity: bonus}
            else
                previous.meta = DMerge(meta, previous.meta)
                previous.popularity += bonus
            end if
        end if
    end for
    return DSearchRank(plan, candidates)
end function

function DSearchNormalize(value as string) as string
    return CreateObject("roRegex", "[\x00-\x2f\x3a-\x40\x5b-\x60\x7b-\x7f]+", "i").ReplaceAll(LCase(value), " ").Trim()
end function

function DSearchWords(value as string) as object
    return DSearchNormalize(value).Split(" ")
end function

function DSearchPlan(query as string) as object
    filler = " a an the i me my want find show watch looking for something like about with where please is are was of in on to set and some any that "
    words = [] : kind = ""
    for each word in DSearchWords(query)
        if word = "series" or word = "show" or word = "shows" or word = "tv" then kind = "series"
        if word = "film" or word = "films" or word = "movie" or word = "movies" then kind = "movie"
        if word <> "" and Instr(1, filler, " " + word + " ") = 0 and Instr(1, " tv series shows film films movie movies ", " " + word + " ") = 0
            words.Push(word)
        end if
    end for
    return {phrase: DSearchNormalize(query), compact: words.Join(" "), words: words, kind: kind}
end function

function DSearchTerm(word as string) as string
    if word = "tech" then return "technology"
    if Len(word) > 4 and Right(word, 1) = "s" and Right(word, 2) <> "ss" then return Left(word, Len(word) - 1)
    return word
end function

function DSearchCoverage(words as object, value as string) as integer
    terms = {}
    for each word in DSearchWords(value)
        terms[DSearchTerm(word)] = true
    end for
    seen = {} : count = 0
    for each word in words
        term = DSearchTerm(word)
        if terms.DoesExist(term) and not seen.DoesExist(term)
            count++ : seen[term] = true
        end if
    end for
    return count
end function

function DSearchTitleScore(plan as object, title as string) as integer
    title = DSearchNormalize(title)
    if title = "" or plan.phrase = "" then return 0
    if title = plan.phrase then return 900
    if plan.compact <> "" and title = plan.compact then return 800
    phrase = plan.phrase
    if plan.compact <> "" then phrase = plan.compact
    if Left(title, Len(phrase) + 1) = phrase + " " then return 650
    if Instr(1, " " + title + " ", " " + phrase + " ") > 0 then return 550
    ' Keep short typed title prefixes useful without matching substrings of arbitrary words.
    if Len(phrase) >= 2 and Left(title, Len(phrase)) = phrase then return 450
    if plan.words.Count() > 1 and DSearchCoverage(plan.words, title) = plan.words.Count() then return 400
    return 0
end function

function DSearchRank(plan as object, candidates as object) as object
    ranked = []
    for each id in candidates
        entry = candidates[id] : meta = entry.meta
        titleScore = DSearchTitleScore(plan, DText(DGet(meta, "name")))
        if titleScore > 0 or plan.words.Count() > 0
            score = titleScore
            if score = 0
                context = DText(DGet(meta, "name")) + " " + DList(DGet(meta, "genres")).Join(" ") + " " + DText(DGet(meta, "description"))
                hits = DSearchCoverage(plan.words, context)
                if plan.words.Count() >= 2 and hits >= 2 and hits * 3 >= plan.words.Count() * 2 then score = 160 + hits * 12
            end if
            if score > 0
                ' Catalog position is a useful popularity signal when search omits vote counts.
                score += entry.popularity + DNum(DGet(meta, "imdbRating")) * 2
                if plan.kind <> "" and titleScore < 900
                    if plan.kind = meta.type then score += 42 else score -= 42
                end if
                ranked.Push({score: score, meta: meta})
            end if
        end if
    end for
    out = []
    for each entry in DTake(DSort(ranked, "score"), 60)
        out.Push(entry.meta)
    end for
    return out
end function

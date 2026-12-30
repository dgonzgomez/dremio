sub Main()
    input = ParseJson(ReadAsciiFile("pkg:/test/recommendation-input.json"))
    context = DRecContext(input.catalogs,input.clock) : pool = DRecPool(input.catalogs)
    result = {ranked: RecIds(DRanked(pool,input.state,"picksHome",7.0,context)), home: RecIds(DRecommendationHeroes(pool,input.state,"Home",context)), movies: RecIds(DRecommendationHeroes(pool,input.state,"Movies",context)), series: RecIds(DRecommendationHeroes(pool,input.state,"Series",context)), similar: RecIds(DSimilar(input.target,pool,input.state,context)), movieGenres:DRecommendationGenres("movie",input.state,context,4), seriesGenres:DRecommendationGenres("series",input.state,context,4)}
    print "RESULT:"; FormatJson(result)
    print "HASH:"; FormatJson([DDartHash16("tt123picksHome2026299"),DDartHash16("tt0944947heroHome2026299"),DDartHash16("Drama2026299"),DDartHash16(""),DDartHash16("Sci-Fi2026299")])
end sub

function RecIds(items as object) as object
    ids = []
    for each item in items : ids.Push(item.id) : end for
    return ids
end function

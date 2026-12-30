sub Main()
    input = ParseJson(ReadAsciiFile("pkg:/test/recommendation-input.json"))
    context = DRecContext(input.catalogs,input.clock) : pool = DRecPool(input.catalogs)
    result = {ranked: RecIds(DRanked(pool,input.state,"picksHome",7.0,context)), home: RecIds(DRecommendationHeroes(pool,input.state,"Home",context)), movies: RecIds(DRecommendationHeroes(pool,input.state,"Movies",context)), series: RecIds(DRecommendationHeroes(pool,input.state,"Series",context)), similar: RecIds(DSimilar(input.target,pool,input.state,context)), movieGenres:DRecommendationGenres("movie",input.state,context,4), seriesGenres:DRecommendationGenres("series",input.state,context,4)}
    hero = {id:"hero",name:"Harry Potter and the Goblet of Fire"}
    candidates = [{id:"hero",name:"Localized name"},{id:"alias",name:"Harry Potter and the Goblet of Fire"}]
    for i = 0 to 99 : candidates.Push({id:"id-" + DText(i),name:"Film #" + DText(i)}) : end for
    shelves = []
    for i = 0 to 4 : shelves.Push({title:"Shelf " + DText(i),items:candidates}) : end for
    displayed = []
    for each row in DCombineRows(shelves,"Movies",[hero]) : displayed.Append(RecIds(row.items)) : end for
    tiny = DMeta({id:"tiny",imdbVotes:"37",imdbRating:"10",poster:"poster",background:"art"})
    proven = DMeta({id:"proven",imdbVotes:"50,000",imdbRating:"8",poster:"poster",background:"art"})
    unknown = DMeta({id:"unknown",imdbRating:"10",poster:"poster",background:"art"})
    evidence = DRecContext({"movie/top":[tiny],"movie/imdbRating":[proven,unknown]},input.clock)
    cliff = {id:"tt1",type:"movie",name:"Cliff Booth",year:"2026"}
    comedy = {title:"Comedy · movies",items:[cliff,hero]}
    action = {title:"Action · movies",items:[cliff,{id:"alias",type:"movie",name:" CLIFF  BOOTH ",releaseInfo:"2026"},{id:"remake",type:"movie",name:"Cliff Booth",year:"2040"},{id:"sequel",name:"Harry Potter and the Deathly Hallows: Part 1"}]}
    categories = DCombineRows([comedy,action],"Movies")
    print "DISCOVERY:"; FormatJson({genres:[RecIds(categories[0].items),RecIds(categories[1].items)],displayed:displayed,featured:RecIds(DRanked([tiny,proven,unknown],input.state,"heroHome",7.3,evidence))})
    print "RESULT:"; FormatJson(result)
    print "HASH:"; FormatJson([DDartHash16("tt123picksHome2026299"),DDartHash16("tt0944947heroHome2026299"),DDartHash16("Drama2026299"),DDartHash16(""),DDartHash16("Sci-Fi2026299")])
end sub

function RecIds(items as object) as object
    ids = []
    for each item in items : ids.Push(item.id) : end for
    return ids
end function

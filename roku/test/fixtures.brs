sub Main()
    state = DDefaults()
    streams = [
        {url: "https://media.example/large.mp4", name: "1080p cached x264", title: "12 GB"},
        {url: "https://media.example/small.mp4", name: "1080p cached x264", title: "2 GB", behaviorHints: {proxyHeaders: {request: {Authorization: "test-only", Bad: "bad" + Chr(10) + "header"}}}},
        {url: "https://media.example/4k.mp4", name: "4K cached"},
        {url: "https://media.example/dv.mkv", name: "1080p Dolby Vision"},
        {url: "http://media.example/plain.mp4", name: "1080p"},
        {url: "https://media.example/small.mp4", name: "1080p duplicate"}
    ]
    audioChoices = DSelectStreams([{url: "https://media.example/dts.mkv", name: "1080p DTS-HD MA"}, {url: "https://media.example/aac.mkv", name: "1080p AAC 5.1"}], state, {aac: true, dts: false})
    normal = DSelectStreams(streams, state)
    state.dataSaver = true : saver = DSelectStreams(streams, state)
    state.sources = {comet: "https://comet.example/manifest.json", torrentio: "https://torrentio.strem.fun/manifest.json"} : state.defaultSource = "comet"
    cleanMeta = {id: "tt123", name: "Sample", type: "series", genres: ["Drama"], videos: [{id: "tt123:1:2", name: "Second", season: 1, episode: 2}]}
    DToggleSaved(state, cleanMeta) : savedOnce = state.saved.DoesExist("tt123") : DToggleSaved(state, cleanMeta)
    DRecord(state, cleanMeta, "tt123:1:2", 140, 1200)
    mine = [] : theirs = []
    for i = 1 to 3
        mine.Push({tmdb: DText(i), rating: 4, liked: true})
        theirs.Push({tmdb: DText(i), rating: 4, liked: true})
    end for
    theirs.Push({tmdb: "4", rating: 5, liked: true})
    blend = DBlend(mine, theirs, {})
    xml = "<rss><channel><title>Example</title><item><tmdb:movieId>123</tmdb:movieId><letterboxd:filmTitle><![CDATA[Film &amp; Title]]></letterboxd:filmTitle><letterboxd:filmYear>2024</letterboxd:filmYear><letterboxd:memberRating>4.5</letterboxd:memberRating><letterboxd:memberLike>Yes</letterboxd:memberLike></item></channel></rss>"
    firstProgress = state.progress["tt123:1:2"].position
    DRecord(state, cleanMeta, "tt123:1:3", 10, 1200)
    libraryRows = DLocalRows("My List", state)
    lookbackItems = []
    for i = 1 to 24
        genre = "Drama"
        if i Mod 3 = 0 then genre = "Family"
        lookbackItems.Push({id: "m" + DText(i), genres: [genre]})
    end for
    lookback = DLookbackRow(lookbackItems, {}) : families = 0
    for each item in lookback
    if DFamily(item) then families++
    end for
    combined = DCombineRows([{title: "For you · movies", items: [{id: "a"}, {id: "b"}]}, {title: "For you · series", items: [{id: "c"}, {id: "d"}]}], "Home")
    rng = DRSeed(2000) : randoms = []
    for i = 1 to 5 : randoms.Push(DRDouble(rng)) : end for
    large = DRSeed(20261027.0# * 10007.0# + 2000) : largeRandoms = []
    for i = 1 to 5 : largeRandoms.Push(DRDouble(large)) : end for
    shuffleRng = DRSeed(20261027.0# * 10007.0# + 2000) : shuffleInts = []
    for i = 1 to 10 : shuffleInts.Push(DRInt(shuffleRng,17)) : end for
    artworkCandidates = [{url:"https://image.tmdb.org/t/p/original/a.jpg"},{url:"https://image.tmdb.org/t/p/w342/a.jpg"},{url:"https://image.tmdb.org.evil.example/image.jpg"},{url:"https://image.tmdb.org/t/p/original/private.jpg?token=secret"}]
    for n = 1 to 20 : artworkCandidates.Push({url:"https://image.tmdb.org/t/p/original/" + DText(n) + ".jpg"}) : end for
    m.global = {artworkAvailability: {bad: {poster:false}, noBanner: {background:false}}, artworkMissingPaths:{}}
    artworkEligibility = [DHasArtwork({id:"missing"}),DHasArtwork({id:"bad",poster:"poster"}),DHasArtwork({id:"good",poster:"poster"}),DHasArtwork({id:"noBanner",poster:"poster",background:"banner"},"background")]
    m.global = invalid
    mexicoPool = []
    for n = 0 to 49 : mexicoPool.Push("m" + DText(n)) : end for
    initialPool = [{id:"movie-one",type:"movie",imdbRating:"8",genres:[],poster:"poster",background:"banner"},{id:"show-one",type:"series",imdbRating:"8",genres:[],poster:"poster",background:"banner"}]
    initialHome = []
    for each row in DCombineRows(DInitialBrowseRows("Home",DDefaults(),initialPool,DRecContext(DRecSeed(initialPool),{year:2026,day:2026299,now:1793102400})),"Home")
        cleanRow = {title: row.title, items: []}
        for each item in row.items : cleanRow.items.Push({id: item.id, type: item.type}) : end for
        initialHome.Push(cleanRow)
    end for
    print "RESULT:"; FormatJson({addonInputs: [DAddonLink("https://app.strem.io/shell-v4.4/#/addons/community/all?addon=https%3A%2F%2Faddon.debridio.com%2Ftest%2Bonly%3D%3D%2Fmanifest.json"), DAddonLink("https://app.strem.io/shell-v4.4/#/addons/community/all?addon=%ZZ"), DAddonLink("<stremio://torrentio.strem.fun/test-only/manifest.json>"),DAddonLink(Chr(34) + "https://addon.debridio.com/test-only/manifest.json" + Chr(34)),DAddonLink("[Install](https://torrentio.strem.fun/test-only/manifest.json)")], addonQuery: DAddonResourceLink("https://comet.example/config/manifest.json?token=test-only&option=a%2Fb","stream/series/tt123%3A1%3A2.json"), queryAddonId: DAddonId("https://comet.example/config/manifest.json?token=test-only",{id:"org.comet"}), mexicoDaily: DDailyShelf(mexicoPool,20261027), mexicoNext: DDailyShelf(mexicoPool,20261028), artworkEligibility: artworkEligibility, artworkPlan: DArtworkPlan(artworkCandidates), publicArtwork: [DPublicArtwork("https://image.tmdb.org/t/p/w342/a.jpg"),DPublicArtwork("https://image.tmdb.org.evil.example/a.jpg"),DPublicArtwork("http://image.tmdb.org/a.jpg"),DPublicArtwork("https://image.tmdb.org/a.jpg?token=private"),DPublicArtwork("https://custom.example/a.jpg")], artworkUrls: [DArtworkUrl("https://image.tmdb.org/t/p/original/poster.jpg"),DArtworkUrl("https://image.tmdb.org/t/p/w1920/banner.jpg","background"),DArtworkUrl("https://episodes.metahub.space/tt123/1/1/w780.jpg","episode"),DArtworkUrl("https://custom.example/original/image.jpg"),DArtworkUrl("https://episodes.metahub.space/tt123/1/1/w780.jpg","background")], initialHome: initialHome, needsSummaries: [DNeedsEpisodeSummaries(cleanMeta), DNeedsEpisodeSummaries({type:"movie"}), DNeedsEpisodeSummaries({type:"series", videos:[]}), DNeedsEpisodeSummaries({type:"series", videos:[{overview:"Ready"}]}), DNeedsEpisodeSummaries({type:"series", summariesChecked:true, videos:[{}]})], randoms: randoms, largeRandoms: largeRandoms, shuffleInts: shuffleInts, wrapping: DWrappedLines("The quick brown fox jumps over the lazy dog more words",100,15), stars: DStars(4.5), gridEdge: DGridStep(14,6,5,"right"), gridLeft: DGridStep(14,6,6,"left"), gridDown: DGridStep(14,6,11,"down"), gridUp: DGridStep(14,6,3,"up"), audioChoices: audioChoices, audioNames: [DAudioCodec("ddp5.1"), DAudioCodec("e-ac-3"), DAudioCodec("truehd atmos"), DAudioCodec("x264 aac2.0")], normal: normal, saver: saver, sourceOrder: DSourceOrder(state), known: DAddonId("https://torrentio.strem.fun/a/manifest.json", {}), spoof: DAddonId("https://torrentio.strem.fun.evil.example/a/manifest.json", {}), comet: DAddonId("https://self.example/a/manifest.json", {id: "org.comet"}), invalidComet: DAddonId("https://self.example/a/manifest.json", {id: "org.notcomet"}), streamManifest: DStreamManifest({resources: ["catalog", {name: "stream"}]}), onlyCatalog: DStreamManifest({resources: ["catalog"]}), savedOnce: savedOnce, savedTwice: state.saved.DoesExist("tt123"), history: state.history["tt123"], earlierProgress: firstProgress, retainedProgress: state.progress["tt123:1:2"], families: families, combined: combined, mkv: DStreamFormat({url: "https://media.example/download", behaviorHints: {filename: "Show.mkv"}}), blend: blend, diary: DDiary("user", xml), rightEdge: DRowStep([3,2,6],0,2,"right"), leftEdge: DRowStep([3,2,6],1,0,"left"), down: DRowStep([3,2,6],0,2,"down"), upEdge: DRowStep([3,2,6],0,1,"up"), bottom: DRowStep([3,2,6],2,5,"down"), qr: DQr("https://letterboxd.com/imdb/tt0137523/"), longQr: DQr("https://letterboxd.com/abcdefghijklmnopqrstuvwxyz0123456789abcd/")})
end sub

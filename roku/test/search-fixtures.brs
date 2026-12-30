sub Main()
    exact = DSearch("silicon valley")
    prefix = DSearch("sili")
    partial = DSearch("silicon")
    natural = DSearch("I want to watch the TV show about Silicon Valley")
    plot = DSearch("a show about technology startups")
    print "SEARCH:"; FormatJson({exact: exact, prefix: prefix, partial: partial, natural: natural, plot: plot})
end sub

function DBundled() as object
    return [{id: "tt2575988", name: "Silicon Valley", type: "series", description: "A programmer joins a group of technology startups.", imdbRating: "8.5"}]
end function

function DSearchCatalogs(queries as object) as object
    return [
        [
            {id: "tt1", name: "Pirates of Silicon Valley", type: "movie"},
            {id: "tt2", name: "Silicon Valley", type: "movie"},
            {id: "tt3", name: "An Unrelated Obscure Movie", type: "movie"}
        ],
        [
            {id: "tt2575988", name: "Silicon Valley", type: "series"},
            {id: "tt4", name: "Silicon Valley", type: "series"},
            {id: "tt5", name: "Alpine Valley", type: "series"}
        ]
    ]
end function

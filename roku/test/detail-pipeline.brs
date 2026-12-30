sub Main()
    m.summaryCalls = 0
    m.top = {job: {action: "detail", kind: "series", id: "tt123", token: 7}}
    executeJob()
    detail = m.top.result
    callsBeforeReady = m.summaryCalls
    m.top.job = {action: "episodeSummaries", meta: detail.value.meta, token: 7}
    executeJob()
    print "RESULT:"; FormatJson({ready: detail, callsBeforeReady: callsBeforeReady, enriched: m.top.result, summaryCalls: m.summaryCalls})
end sub
function DFullMeta(kind as string, id as string) as object
    return {id: id, type: kind, videos: [{id: id + ":1:1", season: 1, episode: 1, name: "Pilot"}]}
end function
function DEpisodeSummaries(meta as object) as object
    m.summaryCalls++
    return {id: meta.id, videos: [{id: meta.id + ":1:1", overview: "Background description"}]}
end function

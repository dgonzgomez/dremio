sub init()
    m.top.functionName = "executeJob"
end sub

sub executeJob()
    job = m.top.job : result = {} : m.publishEnabled = true
    if job.action = "page"
        result = DPage(job.page, job.state)
    else if job.action = "lookback"
        result = DLookback(job.decade, job.state)
    else if job.action = "search"
        result = {items: DSearch(job.query)}
    else if job.action = "genre"
        result = {items: DCatalog(job.kind + "/top/genre=" + DEncode(job.genre))}
    else if job.action = "detail" or job.action = "prefetchDetail"
        meta = DFullMeta(job.kind, job.id)
        if meta = invalid then result = {error: "Couldn’t load this title. Press OK to retry."} else result = {meta: meta}
    else if job.action = "episodeSummaries"
        result = {meta: DEpisodeSummaries(job.meta)}
    else if job.action = "streams"
        result = DResolve(job)
    else if job.action = "preflight"
        result = DPreflight(job.choice)
    else if job.action = "addon"
        result = DInspect(job.input)
    else if job.action = "profile" or job.action = "friend"
        result = DLBProfile(job.input)
    else if job.action = "following"
        result = DLBImport(job.user)
    else if job.action = "updates"
        response = DHttp("https://api.github.com/repos/dgonzgomez/dremio/releases/latest")
        if response.ok then result = {release: response.data} else result = {error: "Couldn’t check for updates."}
    end if
    m.top.result = {token: job.token, action: job.action, value: result}
end sub

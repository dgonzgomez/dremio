sub Main(args as dynamic)
    screen = CreateObject("roSGScreen") : port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)
    input = CreateObject("roInput") : input.SetMessagePort(port)
    scene = screen.CreateScene("DremioScene")
    scene.launchArgs = args
    screen.Show()
    while true
        event = Wait(0, port)
        if Type(event) = "roSGScreenEvent" and event.IsScreenClosed() then return
        if Type(event) = "roInputEvent"
            if event.IsInput() then scene.launchArgs = event.GetInfo()
        end if
    end while
end sub

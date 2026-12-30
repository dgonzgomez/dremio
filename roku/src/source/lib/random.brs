function DRFloorDiv(value as double, divisor as double) as double
    quotient = 1.0# * Fix(value / divisor)
    while quotient * divisor > value : quotient-- : end while
    while (quotient + 1.0#) * divisor <= value : quotient++ : end while
    return quotient
end function
' Dart VM Random-compatible 64-bit MWC, using exact 16-bit limbs on Roku.
' Algorithm: Dart SDK math_patch.dart; BSD license in data/dart-random-LICENSE.txt.
function DRAdd(a as object, b as object) as object
    out = [] : carry = 0
    for i = 0 to 3
        value = a[i] + b[i] + carry : out.Push(value Mod 65536) : carry = Int(value / 65536)
    end for
    return out
end function
function DRShift(a as object, bits as integer, left as boolean) as object
    out = [0,0,0,0] : words = Int(bits / 16) : factor = 2 ^ (bits Mod 16)
    for i = 0 to 3
        if left
            source = i - words
            if source >= 0
                value = 1.0# * a[source] * factor
                if source > 0 then value += Int(a[source - 1] / (65536 / factor))
                out[i] = value - DRFloorDiv(value,65536.0#) * 65536.0#
            end if
        else
            source = i + words
            if source <= 3
                value = Int(a[source] / factor)
                if source < 3 then value += (a[source + 1] Mod factor) * (65536 / factor)
                out[i] = value
            end if
        end if
    end for
    return out
end function
function DRXor(a as object, b as object) as object
    out = []
    for i = 0 to 3 : out.Push((a[i] Or b[i]) And (65535 - (a[i] And b[i]))) : end for
    return out
end function
function DRMultiply(a as object, b as object) as object
    out = [] : carry = 0.0#
    for i = 0 to 3
        value = carry
        for j = 0 to i : value += 1.0# * a[j] * b[i-j] : end for
        carry = DRFloorDiv(value,65536.0#) : out.Push(value - carry * 65536.0#)
    end for
    return out
end function
sub DRNext(rng as object)
    low = [rng.state[0],rng.state[1],0,0] : high = [rng.state[2],rng.state[3],0,0]
    rng.state = DRAdd(DRMultiply(low, [55905,65535,0,0]), high)
end sub
function DRSeed(seed as double) as object
    state = []
    for i = 0 to 3
        quotient = DRFloorDiv(seed,65536.0#) : state.Push(seed - quotient * 65536.0#) : seed = quotient
    end for
    inverse = []
    for each limb in state : inverse.Push(65535 - limb) : end for
    state = DRAdd(inverse, DRShift(state,21,true))
    state = DRXor(state,DRShift(state,24,false)) : state = DRMultiply(state,[265,0,0,0])
    state = DRXor(state,DRShift(state,14,false)) : state = DRMultiply(state,[21,0,0,0])
    state = DRXor(state,DRShift(state,28,false)) : state = DRAdd(state,DRShift(state,31,true))
    if state[0] = 0 and state[1] = 0 and state[2] = 0 and state[3] = 0 then state[0] = 23063
    rng = {state: state}
    for i = 1 to 4 : DRNext(rng) : end for
    return rng
end function
function DRInt(rng as object, maximum as integer) as integer
    if maximum = 67108864 or maximum = 134217728
        DRNext(rng)
        return Int(rng.state[0]) + (Int(rng.state[1]) Mod Int(maximum / 65536)) * 65536
    end if
    while true
        DRNext(rng) : value = rng.state[0] + 65536.0# * rng.state[1]
        result = ((Int(rng.state[1]) Mod maximum) * (65536 Mod maximum) + Int(rng.state[0])) Mod maximum
        if value - result + maximum <= 4294967296.0# then return Int(result)
    end while
end function
function DRDouble(rng as object) as double
    first = DRInt(rng,67108864) : second = DRInt(rng,134217728)
    return (first * 134217728.0# + second) / 9007199254740992.0#
end function
function DRDaily(salt as integer) as object
    ' Dart's local Jan 1, 2020 epoch, including the device timezone offset at that date.
    epoch = CreateObject("roDateTime") : epoch.FromISO8601String("2020-01-01T00:00:00Z")
    zone = CreateObject("roDeviceInfo").GetTimeZone()
    january = {"US/Pacific":480,"America/Los_Angeles":480,"Canada/Pacific":480,"US/Mountain":420,"America/Denver":420,"US/Central":360,"America/Chicago":360,"US/Eastern":300,"America/New_York":300,"Canada/Eastern":300,"US/Alaska":540,"US/Hawaii":600,"UTC":0,"GMT":0}
    offset = DNum(DGet(january,zone,epoch.GetTimeZoneOffset())) * 60
    day = DRFloorDiv(1.0# * DNow() - epoch.AsSeconds() - offset,86400.0#)
    return DRSeed(day * 10007.0# + salt)
end function

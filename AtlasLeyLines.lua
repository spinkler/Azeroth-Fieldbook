local _,ns=...
local A,E=ns.Atlas,ns.AtlasEnvironment
local ATTUNED,READ_LEYLINE=1259691,1259705
local SITE_YARDS,SITE_MAP_UNITS=40,100 -- 1% of the map if yards cannot be measured
local FRESH_SECONDS=2
local function readable(value)
    return A.Public(value) and type(value)=="table" and (not canaccesstable or A.Read(canaccesstable,value)==true)
end
local function leyLineName(value)
    if not A.Public(value) or type(value)~="string" or #value>160 then return false end
    local name=value:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):lower():match("^%s*(.-)%s*$")
    return name:match("^ley%s*lines?$") or name:match("^powerful ley%s*line$")
end

-- The client gives us the player's position, not the centre of the rift.
-- Keep the first observation and respect an existing personal pin, even
-- after edits. A received report or a matching icon alone is not evidence.
local function known(journal,position)
    local size=E.Size(position.mapID)
    local world=not size and E.World(position)
    for id,e in pairs(journal.records) do
        if type(e)=="table" and e.mapID==position.mapID and A.Position(e)
            and (e.leyLine or e.category=="leyline" or leyLineName(e.name)) then
            local distance=E.Distance(position,e,world,world and E.World(e),size)
            if (distance and distance<=SITE_YARDS) or (not distance and
                (position.x-e.x)^2+(position.y-e.y)^2<=SITE_MAP_UNITS^2) then
                local entry=journal:Get(id)
                if entry and entry.provenance.kind=="recorded" then return true end
            end
        end
    end
end

-- Leyline Convergence only signals proximity. Neither it nor a tooltip
-- confirms a crossing. Read Leyline works anywhere, so require fresh Attuned.
local function freshAttuned(aura,added,now)
    if not readable(aura) or not A.Public(aura.spellId) or aura.spellId~=ATTUNED then return false end
    local duration,expires=aura.duration,aura.expirationTime
    if not A.Public(duration) or not A.Public(expires) then return false end
    -- An explicit addition is itself evidence when timestamps are omitted.
    -- A lookup of an already active aura always needs both timestamps.
    if added and duration==nil and expires==nil then return true end
    now=now or A.Read(GetTime)
    if not A.Number(now,0,1e12) or not A.Number(duration,1,86400) or not A.Number(expires,now,1e12) then return false end
    local age=now-(expires-duration)
    return age>=-0.5 and age<=FRESH_SECONDS
end

function ns.TrackAtlasLeyLines(journal,onRecorded)
    local frame=CreateFrame("Frame")
    local readAt
    local function paused()
        return ns.InitializationBlocked or journal.readOnly
            or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("atlas")
    end
    local function record()
        readAt=nil
        local p=A.CurrentLocation()
        if not A.Position(p) or known(journal,p) then return end
        p.name,p.category,p.leyLine="Ley Line","leyline",true
        p.provenance={kind="recorded",source="Attuned (approximate player position)"}
        local id=journal:Save(p)
        if id and onRecorded then onRecorded(journal:Get(id)) end
    end
    if ns.RegisterSectionVisibilityListener then
        ns.RegisterSectionVisibilityListener("atlas",function() readAt=nil end)
    end
    frame:RegisterUnitEvent("UNIT_AURA","player")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:SetScript("OnEvent",function(_,event,unit,update,spellID)
        if event=="PLAYER_ENTERING_WORLD" then readAt=nil;return end
        if paused() or not A.Public(unit) or unit~="player" then return end
        if event=="UNIT_SPELLCAST_SUCCEEDED" then
            if not A.Public(spellID) or spellID~=READ_LEYLINE then return end
            local now=A.Read(GetTime)
            readAt=A.Number(now,0,1e12) and now or nil
        elseif event=="UNIT_AURA" and readable(update) and A.Public(update.isFullUpdate) and not update.isFullUpdate then
            local added=update.addedAuras
            if readable(added) then
                for _,aura in ipairs(added) do
                    if freshAttuned(aura,true) then return record() end
                end
            end
        else return end
        -- Refreshes may update an existing aura instance. Check just this
        -- spell around the cast, regardless of which notification came first.
        if readAt then
            local now=A.Read(GetTime)
            if not A.Number(now,readAt,readAt+FRESH_SECONDS) then readAt=nil;return end
            local aura=A.Read(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID,ATTUNED)
            if freshAttuned(aura,false,now) then record() end
        end
    end)
    return frame
end

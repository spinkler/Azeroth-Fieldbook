local _, ns = ...
local A=ns.Atlas

-- Read-only adapters return display references, never source entries. New
-- sections can register the same list/resolve/open contract from Atlas code.
function ns.CreateAtlasReferences(bestiary,getGathering,shell)
    local adapters={}
    local result={adapters=adapters}
    function result:Register(id,adapter) adapters[id]=adapter end
    function result:ObservedLevelRange(mapID,withDistribution)
        local info=A.Read(C_Map and C_Map.GetMapInfo,mapID)
        local zone=type(info)=="table" and info.name
        if not A.Text(zone,160) or not bestiary then return end
        local minimum,maximum
        local chart=withDistribution and {counts={},members={},byID={},mapID=mapID,zone=zone}
        local function addLevel(level,id)
            local ids=chart.members[level] or {}
            ids[#ids+1]=id
            chart.members[level],chart.counts[level]=ids,#ids
        end
        local function extreme(key,level,id,name,replace)
            local item=chart[key]
            if replace then
                chart[key]={level=level,id=id,name=name,count=1}
            elseif item.level==level then
                item.count=item.count+1
                if name and (not item.name or name<item.name or (name==item.name and id<item.id)) then
                    item.id,item.name=id,name
                end
            end
        end
        -- The Bestiary's overall range can span several zones. Both the
        -- header and the chart use only levels observed in this zone.
        for id,entry in pairs(bestiary.entries or {}) do
            if entry.category~="Critter" then
                local low,high=ns.BestiaryZoneLevelRange(entry,zone,chart and addLevel,id)
                if low then
                    if chart then
                        local name=bestiary.GetCreatureName and bestiary:GetCreatureName(id) or entry.name
                        if not A.Text(name,160) then name=nil end
                        chart.byID[id]={id=id,name=name}
                        extreme("lowest",low,id,name,not minimum or low<minimum)
                        extreme("highest",high,id,name,not maximum or high>maximum)
                    end
                    minimum=minimum and math.min(minimum,low) or low
                    maximum=maximum and math.max(maximum,high) or high
                end
            end
        end
        return minimum,maximum,minimum and chart or nil
    end
    function result:OpenLevelCreature(chart,item)
        local entry=bestiary and bestiary.entries[item.id]
        if not entry or not ns.BestiaryZoneLevelRange(entry,chart.zone) or
            bestiary:GetCreatureName(item.id)~=item.name then return false end
        return shell:ShowSection("bestiary",{creatureID=item.id,
            locationMap={mapID=chart.mapID,name=chart.zone}})
    end

    result:Register("bestiary",{title="Bestiary",list=function()
        local rows={}
        if not bestiary then return rows end
        -- This is the section's own visible index, including its locked-name
        -- rules. Do not enumerate spells, rumours or unconfirmed claims.
        for _,r in ipairs(bestiary:List(nil,"")) do
            if A.Text(r.name,160) then rows[#rows+1]={section="bestiary",key=tostring(r.id),name=r.name} end
        end
        return rows
    end,resolve=function(key)
        local id=tonumber(key)
        local name=bestiary and id and bestiary:GetCreatureName(id)
        if A.Text(name,160) then return {section="bestiary",key=key,name=name} end
    end,open=function(key)
        return shell:ShowSection("bestiary",{creatureID=tonumber(key)})
    end})
    result:Register("gathering",{title="Gatherer's Compendium",list=function()
        local rows={};local db=getGathering and getGathering()
        for id,e in pairs(type(db)=="table" and db.entries or {}) do
            if type(e)=="table" and ns.GatheringKinds[e.kind] and A.Text(id,160) and A.Text(e.name,160) then
                rows[#rows+1]={section="gathering",key=id,name=e.name}
            end
        end
        return rows
    end,resolve=function(key)
        local db=getGathering and getGathering();local e=db and db.entries and db.entries[key]
        if type(e)=="table" and ns.GatheringKinds[e.kind] and A.Text(e.name,160) then
            return {section="gathering",key=key,name=e.name}
        end
    end})
    function result:List(query)
        local rows={};query=(query or ""):lower()
        for id,adapter in pairs(adapters) do
            for _,r in ipairs(adapter.list()) do
                if (r.name.." "..adapter.title):lower():find(query,1,true) then
                    r.title=adapter.title;rows[#rows+1]=r
                end
            end
        end
        table.sort(rows,function(a,b) if a.name==b.name then return a.section..a.key<b.section..b.key end;return a.name<b.name end)
        return rows
    end
    function result:Resolve(ref)
        local adapter=adapters[ref.section]
        local current=adapter and adapter.resolve(ref.key)
        return current or {section=ref.section,key=ref.key,name=ref.name,missing=true},adapter and adapter.title or ref.section
    end
    function result:Open(ref)
        local resolved,title=self:Resolve(ref)
        if resolved.missing then return false,title..": "..ref.name.." (unavailable; reference retained)." end
        local adapter=adapters[ref.section]
        if adapter.open then return adapter.open(ref.key) end
        return false,title..": "..resolved.name.."\nThis is an existing discovery in its source journal. Entry navigation is unavailable; the reference remains here."
    end
    return result
end

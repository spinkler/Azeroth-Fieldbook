local _,ns=...

-- AccountSections selects the owner. This optional collection never contributes
-- entries, references, discoveries or history to the personal Compendium.
-- kind -> GM2 ID -> {name, aliases, maps[uiMapID][1+x*10001+y] = pending}
-- Keep false values so neither re-import nor trimming the journal revives a pin.
local databases={herb="Herb Gathering",mineral="Mining"}
local function public(v) return not (issecretvalue and issecretvalue(v)) end
local function integer(v,limit)
    return public(v) and type(v)=="number" and v>=1 and v<=limit and v==math.floor(v)
end
local function plain(t) return public(t) and type(t)=="table" and getmetatable(t)==nil end
local function xy(key)
    return math.floor((key-1)/10001),(key-1)%10001
end
function ns.ValidGatherMate2Data(data)
    if data==nil then return true,0 end
    if not plain(data) or data.version~=1 or type(data.worldMap)~="boolean" or type(data.minimap)~="boolean" then return false end
    local count=0
    for kind in pairs(databases) do
        if not plain(data[kind]) then return false end
        for id,r in pairs(data[kind]) do
            if not integer(id,2147483647) or not plain(r) or not ns.GatheringName(r.name)
                or not plain(r.aliases) or not plain(r.maps) or not r.aliases[r.name:lower()] then return false end
            for alias,value in pairs(r.aliases) do
                if not ns.GatheringName(alias) or value~=true then return false end
            end
            for mapID,points in pairs(r.maps) do
                if not integer(mapID,2147483647) or not plain(points) then return false end
                for key,pending in pairs(points) do
                    if not integer(key,100020001) or type(pending)~="boolean" then return false end
                    if pending then count=count+1 end
                end
            end
        end
    end
    return true,count
end

-- Index the small set of personal samples in strips one match radius wide.
-- A large import then needs just one pass per resource/map. Keep retired pins
-- in the search so repeat attempts don't consume neighbouring locations.
local function confirm(data,entry,mapID,samples,w,h,tick)
    if not next(samples) then return 0 end
    local width=w and math.ceil(ns.GatheringRadius*10000/w) or 1
    local columns,best={},{}
    for _,p in pairs(samples) do
        local column=math.floor(p.x/width)
        for i=column-1,column+1 do
            local bucket=columns[i] or {}
            columns[i]=bucket;bucket[#bucket+1]=p
        end
    end
    local alias=entry.name:lower()
    for _,r in pairs(data[entry.kind]) do
        local points=r.aliases[alias] and r.maps[mapID]
        if points then
            for key in pairs(points) do
                local x,y=xy(key)
                local bucket=columns[math.floor(x/width)]
                if bucket then
                    for _,p in ipairs(bucket) do
                        local d=ns.GatheringDistanceSquared(p,x,y,w,h)
                        local prior=best[p]
                        if d and (not prior or d<prior.distance) then
                            best[p]={points=points,key=key,distance=d}
                        elseif d and d==prior.distance then
                            prior.ambiguous=true
                        end
                        if tick then tick() end
                    end
                end
                if tick then tick() end
            end
        end
    end
    local retired=0
    for _,match in pairs(best) do
        if not match.ambiguous and match.points[match.key] then
            match.points[match.key]=false;retired=retired+1
        end
    end
    return retired
end

local function reconcile(data,entries,mapSize,tick)
    local retired=0
    for _,entry in pairs(entries) do
        for mapID,map in pairs(entry.locations) do
            local w,h=mapSize(mapID)
            retired=retired+confirm(data,entry,mapID,map.points,w,h,tick)
            if tick then tick() end
        end
    end
    return retired
end

-- AccountSections has already copied missing keys. A retirement in either
-- journal wins. Reconcile the merged personal history after normal validation.
function ns.MergeGatherMate2Data(target,source)
    for kind in pairs(databases) do
        for id,r in pairs(source[kind]) do
            for mapID,points in pairs(r.maps) do
                local dest=target[kind][id].maps[mapID]
                for key,pending in pairs(points) do if not pending then dest[key]=false end end
            end
        end
    end
end

local function available()
    local gm=GatherMate2
    if type(gm)=="table" and type(gm.HBD)=="table" and type(gm.HBD.GetAllMapIDs)=="function"
        and type(gm.GetNodesForZone)=="function" and type(gm.DecodeLoc)=="function"
        and type(gm.GetNameForNode)=="function" then return gm end
end
local function coord(gm,packed)
    if not public(packed) or (packed~=0 and not integer(packed,9999999999)) then return end
    local x,y=gm:DecodeLoc(packed)
    if public(x) and public(y) and type(x)=="number" and x>=0 and x<=1 and type(y)=="number" and y>=0 and y<=1 then
        return 1+math.floor(x*10000+0.5)*10001+math.floor(y*10000+0.5)
    end
end
local function resource(gm,db,id,rows)
    if not integer(id,2147483647) then return end
    local name=ns.GatheringName(gm:GetNameForNode(db,id))
    if not name then return end
    -- Older GM2 IDs can have a newer canonical ID for the same resource.
    if type(gm.GetIDForNode)=="function" then
        local current=gm:GetIDForNode(db,name)
        if integer(current,2147483647) then id=current end
    end
    local r=rows[id] or {aliases={},maps={}}
    rows[id]=r;r.name=name;r.aliases[name:lower()]=true
    -- Persist localized variants (e.g. Stunted Silverleaf) for use after the
    -- source addon is disabled. Only the player supplies the actual AFB name.
    for alias,aliasID in pairs(gm.nodeIDs and gm.nodeIDs[db] or {}) do
        if public(aliasID) and aliasID==id then
            local clean=ns.GatheringName(alias)
            if clean then r.aliases[clean:lower()]=true end
        end
    end
    return r
end

local function scan(gm,selected,previous,entries,mapSize)
    local budget=0
    local function tick()
        budget=budget+1
        if budget>=600 then budget=0;coroutine.yield() end
    end
    -- Work only on detached data. A cancelled or failed preview leaves the
    -- live overlay and both addons' saved tables untouched.
    local function copy(t)
        local out={}
        for k,v in pairs(t) do out[k]=type(v)=="table" and copy(v) or v;tick() end
        return out
    end
    local draft=previous and copy(previous) or {version=1,worldMap=true,minimap=true,herb={},mineral={}}
    local result={data=draft,herb=0,mineral=0,known=0,skipped=0}
    local maps=gm.HBD:GetAllMapIDs()
    for kind,db in pairs(databases) do
        if selected[kind] then
            local resources={}
            for _,mapID in pairs(maps) do
                tick()
                if integer(mapID,2147483647) then
                    local checked,valid
                    -- The unfiltered iterator includes hidden types and handles
                    -- maps which GM2 has moved to a separate storage addon.
                    for packed,id in gm:GetNodesForZone(mapID,db,true) do
                        tick()
                        if not checked then
                            local info=C_Map.GetMapInfo(mapID)
                            valid=public(info) and type(info)=="table" and ns.GatheringName(info.name)
                            checked=true
                        end
                        local key=valid and coord(gm,packed)
                        local r
                        if key and integer(id,2147483647) then
                            if resources[id]==nil then resources[id]=resource(gm,db,id,draft[kind]) or false end
                            r=resources[id]
                        end
                        if r then
                            local points=r.maps[mapID] or {}
                            r.maps[mapID]=points
                            if points[key]==nil then
                                points[key]=true;result[kind]=result[kind]+1
                            else result.known=result.known+1 end
                        else result.skipped=result.skipped+1 end
                    end
                end
            end
        end
    end
    result.retired=reconcile(draft,entries,mapSize,tick)
    return result
end

function ns.CreateGatherMate2Import(journal,mapSize)
    local saved=journal.saved
    local valid,count=ns.ValidGatherMate2Data(saved.gatherMate2)
    local data=valid and saved.gatherMate2
    if data then count=count-reconcile(data,journal.entries,mapSize) end
    local self={count=count or 0,selected={herb=true,mineral=true},valid=valid}
    local worker
    function self:Enabled()
        return valid and not journal.readOnly and not ns.InitializationBlocked
            and (not ns.IsFieldbookSectionEnabled or ns.IsFieldbookSectionEnabled("gathering"))
    end
    function self:CanPreview()
        return self:Enabled() and available()~=nil and (self.selected.herb or self.selected.mineral)
    end
    function self:Message()
        if not valid then return "Unsupported GatherMate2 data was preserved. Import is unavailable." end
        if not self:Enabled() then return "Enable the Gatherer's Compendium to manage imports." end
        if self.busy then return "Scanning GatherMate2 locations…" end
        if self.preview then
            local p=self.preview
            return string.format("New locations   •   Herbalism %d   •   Mining %d\n%d already imported, %d skipped, %d recorded in AFB.\n%d unconfirmed after import.",
                p.herb,p.mineral,p.known,p.skipped,p.retired,self.count+p.herb+p.mineral-p.retired)
        end
        if not available() then return "Enable GatherMate2 and reload to import. Saved pins work without it." end
        return self.message or "Choose Herbalism or Mining and preview the locations before importing."
    end
    function self:Refresh()
        if self.onChange then self.onChange() end
    end
    function self:Cancel(message)
        if worker then worker:Hide() end
        self.busy,self.preview,self.message=nil,nil,message
        self:Refresh()
    end
    function self:StartPreview()
        if self.busy or not self:CanPreview() then return end
        local gm=available()
        self.preview=nil
        self.busy=coroutine.create(function() return scan(gm,self.selected,data,journal.entries,mapSize) end)
        if not worker then
            worker=CreateFrame("Frame")
            worker:SetScript("OnUpdate",function()
                if not self:Enabled() or not self.busy then self:Cancel();return end
                local ok,result=coroutine.resume(self.busy)
                if not ok then self:Cancel("Unable to read GatherMate2. Check its version and try again.");return end
                if coroutine.status(self.busy)=="dead" then
                    worker:Hide();self.busy=nil;self.preview=result;self:Refresh()
                end
            end)
        end
        worker:Show();self:Refresh()
    end
    function self:Import()
        local p=self.preview
        if not self:Enabled() or not p or p.herb+p.mineral==0 then return end
        if data then p.data.worldMap,p.data.minimap=data.worldMap,data.minimap end
        data=p.data;saved.gatherMate2=data
        self.count=self.count+p.herb+p.mineral-p.retired
        journal:Changed()
        self:Cancel("Import complete. You can now disable GatherMate2.")
    end
    function self:Clear()
        if not self:Enabled() then return end
        data=nil;saved.gatherMate2=nil;self.count=0
        journal:Changed();self:Cancel("GatherMate2 locations removed. Your journal is unchanged.")
    end
    function self:Confirm(entry,mapID,p,w,h)
        if not self:Enabled() then return end
        if data and self.count>0 and confirm(data,entry,mapID,{p},w,h)>0 then
            self.count=self.count-1;self:Refresh()
        end
        if self.busy or self.preview then self:Cancel("Gathering locations changed. Preview again before importing.") end
    end
    function self:HasData() return valid and data~=nil end
    function self:ShowOn(view)
        return self.count>0 and data[view]==true
    end
    function self:SetShowOn(view,on)
        if not self:Enabled() or not data or (view~="worldMap" and view~="minimap") then return end
        data[view]=on==true;journal:Changed()
    end
    function self:AppendNodes(nodes,mapID)
        if not data then return end
        for kind in pairs(databases) do
            for _,r in pairs(data[kind]) do
                local points=r.maps[mapID]
                if points then
                    local entry={kind=kind,name=r.name,id=kind..":"..r.name:lower()}
                    -- Share spare world-map slots across resource types. No
                    -- timestamps are available to rank these as personal finds.
                    local rank=0
                    for key,pending in pairs(points) do
                        if pending then
                            local x,y=xy(key)
                            rank=rank+1
                            nodes[#nodes+1]={entry=entry,point={x=x,y=y},imported=true,rank=rank}
                        end
                    end
                end
            end
        end
    end
    if ns.RegisterSectionVisibilityListener then
        ns.RegisterSectionVisibilityListener("gathering",function() self:Cancel() end)
    end
    return self
end

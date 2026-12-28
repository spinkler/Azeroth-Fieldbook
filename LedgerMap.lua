local _, ns = ...
local L=ns.Ledger
local serviceNames={merchant="General vendors",repair="Repairs",trainer="Trainers",innkeeper="Innkeepers",
    banker="Bankers",auctioneer="Auctioneers",stable="Stable masters",transport="Flight masters"}
local function included(state,role)
    return type(state.worldMapServices)~="table" or state.worldMapServices[role]==true
end
local function serviceFilters(state,add)
    -- The master switch remembers the subset. Choosing a type with the layer
    -- off starts a fresh selection, so a single service is easy to isolate.
    add("All types",function() return state.showMerchantsOnWorldMap==true and not state.worldMapServices end,function(on)
        state.worldMapServices=nil
        state.showMerchantsOnWorldMap=on
    end)
    for _,role in ipairs(L.roleOrder) do
        add(L.IconLabel(role,serviceNames[role]),function()
            return state.showMerchantsOnWorldMap==true and included(state,role)
        end,function(on)
            local choices={}
            if state.showMerchantsOnWorldMap then
                for _,key in ipairs(L.roleOrder) do if included(state,key) then choices[key]=true end end
            end
            choices[role]=on or nil
            local n=L.Count(choices)
            state.showMerchantsOnWorldMap=n>0
            state.worldMapServices=n>0 and n<#L.roleOrder and choices or nil
        end)
    end
end

-- Positions here are screen-relative UI units. A grid bounds the work even
-- for a crowded city. Rebuild on scale/geometry or evidence changes, not pan.
local function groupRows(rows,width,height,size,selected)
    local groups,cells={},{}
    local spacing=size+4
    local stride=math.ceil(width/spacing)+3
    for i=1,math.min(512,#rows) do
        local row=rows[i]
        local x,y=row.point.x/10000*width,row.point.y/10000*height
        local cell=math.floor(y/spacing)*stride+math.floor(x/spacing)
        local group,nearest
        if not selected then
            for dy=-1,1 do for dx=-1,1 do
                local g=cells[cell+dy*stride+dx]
                if g and math.abs(g.x-x)<spacing and math.abs(g.y-y)<spacing then
                    local distance=(g.x-x)^2+(g.y-y)^2
                    if not nearest or distance<nearest then group,nearest=g,distance end
                end
            end end
        end
        if not group then
            group={x=x,y=y,index=1}
            groups[#groups+1]=group
            cells[cell]=group
        end
        group[#group+1]=row
        -- Prefer a personal icon, then a specialist, over plain vendor coins.
        if row.priority>group[group.index].priority then group.index=#group end
    end
    return groups
end

-- No position is invented for contacts with only a zone name.
function ns.CreateLedgerWorldPins(journal)
    local controller={pins={}}
    local world,revision,mapID,rows,selected,selectedMap
    local groups,layoutWidth,layoutHeight,layoutSize
    local layoutCanvas,layoutScale,layoutLevel
    local function hide(first)
        if not first then
            controller.visibleCount=0
            if not layoutCanvas then return end
            layoutCanvas=nil
        end
        for i=first or 1,#controller.pins do
            local pin=controller.pins[i]
            pin:Hide();pin.row=nil;pin.group=nil
        end
    end
    local function read(fn,...)
        if type(fn)~="function" then return end
        local ok,value=pcall(fn,...)
        if ok and not (issecretvalue and issecretvalue(value)) then return value end
    end
    local function number(n,low,high)
        return not (issecretvalue and issecretvalue(n)) and type(n)=="number" and n>=low and n<=high
    end
    local function canvasScale(canvas)
        return read(world.GetCanvasScale,world) or read(canvas.GetScale,canvas) or 1
    end
    -- Use the same small, zoom-independent pins as the normal map layer.
    -- Selecting a contact exposes all its distinct stops, including services.
    local function collect(entry,id,all,service)
        local seen=all and {}
        local icon
        for _,p in ipairs(journal:Locations(entry)) do
            if p.mapID==id and number(p.x,0,10000) and number(p.y,0,10000) and (p.x~=0 or p.y~=0) then
                local key=p.x*10001+p.y
                if not seen or not seen[key] then
                    if seen then seen[key]=true end
                    icon=icon or L.ContactIcon(journal,entry,service)
                    rows[#rows+1]={entry=entry,point=p,icon=icon,
                        priority=L.mapIcons[entry.mapIcon] and 3 or service=="merchant" and 1 or 2}
                end
                if not all then break end
            end
        end
    end
    local function canOpenContact()
        return controller.onOpenContact and not ns.InitializationBlocked
            and (not ns.IsFieldbookSectionEnabled or ns.IsFieldbookSectionEnabled("merchants"))
    end
    local function tooltip(pin)
        local row,group=pin.row,pin.group
        if not row or not GameTooltip then return end
        local p=row.point
        GameTooltip:SetOwner(pin,"ANCHOR_RIGHT");GameTooltip:SetText(L.Safe(row.entry.name))
        local label=journal:Sublabel(row.entry)
        if label~="" then GameTooltip:AddLine(L.Safe(label),1,0.82,0.14,true) end
        local roles=journal:RoleText(row.entry)
        if roles~="" then GameTooltip:AddLine(L.Safe(roles),1,1,1,true) end
        GameTooltip:AddLine(L.Safe(L.PositionLabel(p)),1,1,1,true)
        GameTooltip:AddLine((p.reported and "Reported by " or "Personally observed by ")..L.Safe(p.origin.source).." • "..L.Date(p.last),0.75,0.8,1,true)
        GameTooltip:AddLine("Remembered location. The NPC may have moved.",1,0.82,0.14,true)
        if #group>1 then
            GameTooltip:AddLine(group.index.." of "..#group.." nearby contacts. Left-click to cycle.",1,0.82,0.14,true)
            for i=1,math.min(4,#group-1) do
                local other=group[(group.index+i-1)%#group+1]
                GameTooltip:AddLine("|T"..other.icon..":14:14|t "..L.Safe(other.entry.name),0.85,0.85,0.85,true)
            end
        end
        if canOpenContact() then
            GameTooltip:AddLine("Right-click to open this contact in the Merchant’s Ledger.",1,0.82,0.14,true)
        end
        GameTooltip:Show()
    end
    local function display(pin,group)
        local row=group[group.index]
        pin.group=group;pin.row=row
        pin.icon:SetTexture(row.icon)
        pin.icon:SetVertexColor(row.point.reported and 0.55 or 1,row.point.reported and 0.7 or 1,1)
        pin.count:SetShown(#group>1)
        -- Include the number in the click area, within the gap between pins.
        local extra=#group>1 and -4 or 0
        pin:SetHitRectInsets(0,extra,0,extra)
        if #group>1 then pin.count:SetText(tostring(#group)) end
        if GameTooltip and GameTooltip:IsOwned(pin) then tooltip(pin) end
    end
    local function leave(pin) if GameTooltip and GameTooltip:IsOwned(pin) then GameTooltip:Hide() end end
    local function newPin(canvas)
        local pin=CreateFrame("Button",nil,canvas)
        pin.icon=pin:CreateTexture(nil,"ARTWORK");pin.icon:SetAllPoints()
        pin.count=pin:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
        local font,size=pin.count:GetFont()
        pin.count:SetFont(font or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",size or 10,"OUTLINE")
        pin.count:SetPoint("CENTER",pin,"BOTTOMRIGHT",-2,2)
        pin:RegisterForClicks("LeftButtonUp","RightButtonUp")
        pin:SetScript("OnEnter",tooltip);pin:SetScript("OnLeave",leave);pin:SetScript("OnHide",leave)
        pin:SetScript("OnClick",function(self,button)
            if button=="RightButton" then
                -- Follow the visible member of a group. A contact may have
                -- been linked or deleted since the last map refresh.
                local entry=self.row and journal:Reference(self.row.entry.reference)
                leave(self)
                if entry and canOpenContact() then controller.onOpenContact(entry.id) end
                return
            end
            local group=self.group
            if group and #group>1 then
                group.index=group.index%#group+1
                display(self,group)
            end
        end)
        return pin
    end
    function controller:SetDrawerSelection(id,zoneID)
        if selected~=id or selectedMap~=zoneID then
            selected,selectedMap,revision=id,zoneID,nil
            if not world then self:Attach() end
        end
        if revision~=journal.revision or not selected then self:Refresh() end
        return self.visibleCount or 0
    end
    function controller:Refresh()
        self.visibleCount=0
        if not world or not world:IsShown() or (not selected and journal.state.showMerchantsOnWorldMap~=true) then hide();return end
        local canvas=read(world.GetCanvas,world);local id=read(world.GetMapID,world)
        if not canvas or not number(id,1,2147483647) or (selected and id~=selectedMap) then hide();return end
        local width,height=canvas:GetWidth(),canvas:GetHeight()
        local scale=canvasScale(canvas)
        if not number(width,1,100000) or not number(height,1,100000) or not number(scale,0.0001,1000) then hide();return end
        if revision~=journal.revision or mapID~=id then
            rows={};groups=nil;revision=journal.revision;mapID=id
            if selected then
                local entry=journal:Get(selected)
                if entry then collect(entry,id,true) end
            else
                for _,entry in pairs(journal.db.contacts) do
                    local role=L.MapService(entry,journal:Roles(entry))
                    if role and included(journal.state,role) then collect(entry,id,false,role) end
                end
            end
            table.sort(rows,function(a,b)
                if a.point.last~=b.point.last then return a.point.last>b.point.last end
                return a.entry.id<b.entry.id
            end)
        end
        -- The highlight layer clears exploration and fog but stays below
        -- Questie and native quest icons, including their mouse targets.
        local manager=read(world.GetPinFrameLevelsManager,world)
        local level=manager and read(manager.GetValidFrameLevel,manager,"PIN_FRAME_LEVEL_MAP_HIGHLIGHT")
        if not number(level,0,65535) then level=canvas:GetFrameLevel()+1 end
        local size=L.WorldPinSize(journal.state)
        local w,h=width*scale,height*scale
        if not groups or layoutWidth~=w or layoutHeight~=h or layoutSize~=size then
            groups=groupRows(rows,w,h,size,selected)
            layoutWidth,layoutHeight,layoutSize=w,h,size
        elseif layoutCanvas==canvas and layoutScale==scale and layoutLevel==level then
            -- Panning moves the canvas. Leave the buttons and current cycle
            -- selection alone until the contents or layout actually change.
            self.visibleCount=#groups
            return
        end
        layoutCanvas,layoutScale,layoutLevel=canvas,scale,level
        local count=#groups
        self.visibleCount=count
        for i=1,count do
            local pin=self.pins[i]
            if not pin then pin=newPin(canvas);self.pins[i]=pin end
            local group=groups[i]
            if pin.group~=group then display(pin,group) end
            if pin:GetParent()~=canvas then pin:SetParent(canvas) end
            pin:SetSize(size,size);pin:SetFrameLevel(level)
            pin:SetScale(1/scale);pin:ClearAllPoints()
            pin:SetPoint("CENTER",canvas,"TOPLEFT",group.x,-group.y)
            pin:Show()
        end
        hide(count+1)
    end
    controller.frame=CreateFrame("Frame");controller.frame:Hide()
    local elapsed=0
    controller.frame:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        -- Follow animated zoom each frame so the icons and their counts
        -- never grow between the slower checks for map and journal changes.
        if elapsed>=0.2 or (layoutCanvas and controller.visibleCount>0 and canvasScale(layoutCanvas)~=layoutScale) then
            elapsed=0;controller:Refresh()
        end
    end)
    function controller:Attach()
        if world or not WorldMapFrame or type(WorldMapFrame.GetCanvas)~="function" then return end
        world=WorldMapFrame
        world:HookScript("OnShow",function() controller.frame:Show();controller:Refresh() end)
        world:HookScript("OnHide",function() controller.frame:Hide();hide() end)
        if world:IsShown() then controller.frame:Show();controller:Refresh() end
        controller.loader:UnregisterEvent("ADDON_LOADED")
    end
    controller.loader=CreateFrame("Frame");controller.loader:RegisterEvent("ADDON_LOADED")
    controller.loader:SetScript("OnEvent",function() controller:Attach() end)
    if ns.RegisterWorldMapLayer then
        ns.RegisterWorldMapLayer("Merchants",function() return journal.state.showMerchantsOnWorldMap==true end,function(on)
            if journal.readOnly then return end
            journal.state.showMerchantsOnWorldMap=on
        end,function() return not journal.readOnly end,function()
            revision=nil
            controller:Attach();controller:Refresh()
        end,nil,function(add) serviceFilters(journal.state,add) end)
    end
    controller:Attach()
    return controller
end
function ns.CreateLedgerMap(parent,journal,getSelection,onSighting)
    local adapter={borderlessPins=true,zoomMarkerGroups=true}
    local function points()
        local id,index=getSelection();local e=journal:Get(id);local rows={}
        if not e then return rows end
        for i,p in ipairs(journal:Locations(e)) do
            local v=L.Copy(p);v.id=tostring(i);v.name=e.name;v.category="other";v.stops={};v.contact=e;rows[#rows+1]=v
        end
        return rows,index
    end
    function adapter:Get(id) for _,p in ipairs(points()) do if p.id==id then return p end end end
    function adapter:List(_,mapID)
        local out={};for _,p in ipairs(points()) do if p.mapID==mapID then out[#out+1]=p end end;return out
    end
    function adapter:Layer() return true end
    function adapter:WeatherText() return "" end
    -- The existing factory supplies exact Atlas geometry, tiles, clipping and
    -- independent pan/zoom/cache state. No Atlas-owned frame or data is borrowed.
    local map=ns.CreateAtlasMap(parent,adapter,function(id) onSighting(tonumber(id)) end,function() end)
    local emptyOverlay=CreateFrame("Frame",nil,map)
    emptyOverlay:SetAllPoints();emptyOverlay:SetFrameLevel(map:GetFrameLevel()+5);emptyOverlay:EnableMouse(false)
    map.emptyShade=emptyOverlay:CreateTexture(nil,"BACKGROUND")
    map.emptyShade:SetAllPoints();map.emptyShade:SetColorTexture(0,0,0,0.48);map.emptyShade:Hide()
    map.empty:SetParent(emptyOverlay);map.empty:ClearAllPoints();map.empty:SetPoint("CENTER",map,"CENTER",0,0)
    local render,zoomBy=map.Render,map.ZoomBy
    function map:ZoomBy(delta)
        local previous=self.zoom
        zoomBy(self,delta)
        if self.zoom~=previous then self:Render() end
    end
    function map:Render()
        local _,index=getSelection();local all=points();local selected=all[index or 1]
        local noMap=not selected or not selected.mapID
        local displayed=selected and selected.mapID
        if noMap then
            local current=ns.Atlas.CurrentLocation()
            displayed=current and current.mapID
        end
        render(self,displayed,selected and selected.id)
        self.emptyShade:SetShown(noMap and self.available)
        self.empty:SetWidth(self:GetWidth()-24)
        if noMap then
            self.empty:SetText("No map was recorded for this contact.\nIts services and notes remain available.")
            self.empty:Show()
        end
        for _,pin in ipairs(self.pins or {}) do if pin.group and pin:IsShown() then
            -- The canvas scales with the terrain. Cancel that scale on the
            -- button and compensate its offsets to keep the sighting anchored.
            local point=pin.group.selected and selected or pin.group[1].point
            pin:SetScale(1/self.zoom);pin:ClearAllPoints()
            pin:SetPoint("CENTER",self.canvas,"TOPLEFT",point.x/10000*self:GetWidth()*self.zoom,-point.y/10000*self:GetHeight()*self.zoom)
            self:SetPinIcon(pin,L.ContactIcon(journal,point.contact))
            pin.icon:SetVertexColor(point.reported and 0.55 or 1,point.reported and 0.7 or 1,1)
            pin:SetScript("OnEnter",function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self,"ANCHOR_LEFT");GameTooltip:SetText("Remembered contact locations")
                local roles=journal:RoleText(point.contact)
                if roles~="" then GameTooltip:AddLine(L.Safe(roles),1,1,1,true) end
                for i,marker in ipairs(self.group) do
                    if i>8 then break end;local p=marker.point
                    GameTooltip:AddLine(L.Safe(p.contact.name),1,0.82,0.14,true)
                    GameTooltip:AddLine(L.Safe(journal:Sublabel(p.contact)),1,1,1,true)
                    GameTooltip:AddLine(L.Safe(L.PositionLabel(p)),1,1,1,true)
                    GameTooltip:AddLine((p.reported and "Reported by " or "Personally observed by ")..L.Safe(p.origin.source).." • "..L.Date(p.last),0.75,0.8,1,true)
                    if p.reported then GameTooltip:AddLine("Received "..L.Date(p.received),1,1,1,true) end
                end
                GameTooltip:AddLine("Observed locations; the NPC may have moved. Click to select a sighting.",1,0.82,0.14,true);GameTooltip:Show()
            end)
        end end
        return selected
    end
    return map
end

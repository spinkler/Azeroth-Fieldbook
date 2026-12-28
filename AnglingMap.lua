local _, ns = ...
local DOT_TEXTURE="Interface\\AddOns\\AzerothFieldbook\\Artwork\\GatheringDot.png"
local A=ns.Angling

function ns.CreateAnglingMap(parent,journal,onSelect,getFilters,onNavigate)
    -- Adapt data into the already exposed renderer. Its closure owns its tiles,
    -- pins, map cache and player updates; it never needs an Atlas saved variable.
    local adapter={borderlessPins=true};local selectedID
    local function marker(e)
        return {id=e.id,name=e.name,mapID=e.mapID,zone=e.zone,x=e.x,y=e.y,precision=e.precision,
            last=e.personalLast or e.last,category="other",stops={},transient=e.transient,itemName=e.itemName}
    end
    local function selectedWater(id)
        local e=journal.db.waters[id];local f=getFilters()
        if not e or e.mapPositionHidden or f.knowledge=="reported" then return end
        local latest,position,stamp,itemName
        if f.focusFact then
            latest=journal.db.aggregates[f.focusFact] or journal.db.reported[f.focusFact]
            if not latest or latest.waterID~=e.id then return end
            local item=f.focusItem and latest.items[f.focusItem]
            position=f.focusItem and item and item.lastPosition or (not f.focusItem and latest.lastPosition)
            stamp=item and item.last or latest.last
            itemName=item and journal:Get(f.focusItem).name
            if not A.Position(position) then return end -- a reported/unknown point stays unknown
        else
            for _,row in ipairs(journal:Facts(e,"personal",f)) do
                local fact=row.fact
                if A.Position(fact.lastPosition) and (not latest or fact.last>latest.last) then latest=fact end
            end
            position=latest and latest.lastPosition;stamp=latest and latest.last
        end
        if latest then
            local p=A.Copy(position);p.id,p.name,p.last,p.transient,p.itemName=e.id,e.name,stamp,true,itemName;return marker(p)
        end
    end
    function adapter:Get(id) local e=journal.db.spots[id];return e and not e.removed and marker(e) or selectedWater(id) end
    function adapter:List(_,mapID)
        if journal.db.items[selectedID] then return {} end
        local filters=A.Copy(getFilters());filters.mapID=mapID;filters.query="";filters.status="all"
        local out={};for _,e in ipairs(journal:List("waters",filters)) do if e.kind=="spot" and e.mapID==mapID then out[#out+1]=marker(e) end end
        local water=selectedWater(selectedID);if water and water.mapID==mapID then out[#out+1]=water end
        return out
    end
    function adapter:Layer() return true end
    function adapter:WeatherText() return "" end
    local map=ns.CreateAtlasMap(parent,adapter,onSelect,function() end,onNavigate)
    map.catchDots={}
    local function showCatch(dot)
        if not GameTooltip or not dot.position then return end
        local p=dot.position
        GameTooltip:SetOwner(dot,"ANCHOR_LEFT");GameTooltip:SetText(A.Safe(dot.itemName))
        GameTooltip:AddLine(A.PositionLabel(p),0.75,0.8,0.8,true)
        GameTooltip:AddLine(p.quantity.." caught at this spot",1,1,1,true)
        local areaLines={}
        for _,water in pairs(p.waters) do
            local missing=water.quantity-water.located
            if missing>0 then
                areaLines[#areaLines+1]=string.format("%d caught in %s (%d without a recorded spot)",
                    water.quantity,A.Safe(water.name),missing)
            end
        end
        table.sort(areaLines)
        for _,line in ipairs(areaLines) do GameTooltip:AddLine(line,0.75,0.8,0.8,true) end
        GameTooltip:AddLine("Last caught here "..ns.AtlasUI.Date(p.last),1,1,1,true)
        GameTooltip:Show()
    end
    local function hideCatch(dot)
        if GameTooltip and GameTooltip:IsOwned(dot) then GameTooltip:Hide() end
    end
    local function drawCatchDots(item,mapID)
        local points=item and map.available and journal:CatchPositions(item,mapID,getFilters()) or {}
        for i,p in ipairs(points) do
            local dot=map.catchDots[i]
            if not dot then
                dot=CreateFrame("Frame",nil,map.canvas)
                dot:SetSize(10,10)
                local outline=dot:CreateTexture(nil,"ARTWORK")
                outline:SetAllPoints();outline:SetTexture(DOT_TEXTURE);outline:SetVertexColor(0,0,0)
                local texture=dot:CreateTexture(nil,"OVERLAY")
                texture:SetPoint("CENTER");texture:SetSize(8,8);texture:SetTexture(DOT_TEXTURE)
                texture:SetVertexColor(1,0.82,0.14)
                dot:SetScript("OnEnter",showCatch);dot:SetScript("OnLeave",hideCatch);dot:SetScript("OnHide",hideCatch)
                dot:SetMouseClickEnabled(false);dot:SetMouseMotionEnabled(true)
                map.catchDots[i]=dot
            end
            p.precision="player"
            dot.position,dot.itemName=p,item.name
            dot:ClearAllPoints();dot:SetPoint("CENTER",map.canvas,"TOPLEFT",p.x/10000*map:GetWidth(),-p.y/10000*map:GetHeight())
            dot:Show()
        end
        for i=#points+1,#map.catchDots do
            local dot=map.catchDots[i];dot:Hide();dot.position,dot.itemName=nil,nil
        end
        if item and #points==0 and (map.available or not mapID) then
            map.empty:SetText(mapID and "No fishing coordinates for this catch in the current view." or "No recorded catch zones match this selection.")
            map.empty:Show()
        end
    end
    local render=map.Render
    map.empty:ClearAllPoints();map.empty:SetPoint("CENTER",map,"CENTER")
    function map:Render(...)
        local mapID,selected=...
        -- The shared map animation refits the current view without a new selection.
        if select("#",...)==0 then mapID,selected=self.displayedMapID,selectedID end
        selectedID=selected
        local caption=render(self,mapID,selected)
        self.empty:SetWidth(self:GetWidth()-24)
        if not self.available then self.empty:SetText("Map artwork unavailable.\nYour fishing records and notes remain in the index.") end
        drawCatchDots(journal.db.items[selected],mapID)
        for _,pin in ipairs(self.pins or {}) do
            if pin.group and pin:IsShown() then
                pin:RegisterForClicks("LeftButtonUp","RightButtonUp")
                pin:SetScript("OnClick",function(self,button)
                    if map:FinishPan() then return end
                    if button=="RightButton" then
                        if not IsControlKeyDown or not IsControlKeyDown() then map:Navigate(button);return end
                        local target=self.group[1]
                        for _,m in ipairs(self.group) do if m.id==self.selected then target=m;break end end
                        if GameTooltip then GameTooltip:Hide() end
                        if target.point.transient then journal:HideWaterPosition(target.id)
                        else journal:SetSightingRemoved(target.id,true) end
                        return
                    end
                    local index=0
                    for n,m in ipairs(self.group) do if m.id==self.selected then index=n;break end end
                    onSelect(self.group[index%#self.group+1].id)
                end)
                self:SetPinIcon(pin,"Interface\\Icons\\Trade_Fishing")
                local e=journal:Get(pin.group[1].id)
                if e and not e.personal then pin.icon:SetVertexColor(0.65,0.75,1) else pin.icon:SetVertexColor(1,1,1) end
                pin:SetScript("OnEnter",function(self)
                    if not GameTooltip then return end
                    GameTooltip:SetOwner(self,"ANCHOR_LEFT");GameTooltip:SetText("Remembered fishing locations")
                    for i,m in ipairs(self.group) do
                        if i>8 then GameTooltip:AddLine("More overlapping spots are available in the index.",1,1,1,true);break end
                        local spot=journal:Get(m.id)
                        GameTooltip:AddLine(A.Safe(spot.name),1,0.82,0.14,true)
                        GameTooltip:AddLine(A.PositionLabel(m.point),0.75,0.8,0.8,true)
                        GameTooltip:AddLine("Last seen "..ns.AtlasUI.Date(m.point.last)..(spot.personal and " • personal" or " • reported"),1,1,1,true)
                        if m.point.transient then GameTooltip:AddLine("Latest recorded fishing position; not a permanent remembered spot.",1,1,1,true) end
                        if m.point.itemName then GameTooltip:AddLine("Latest recorded catch position for "..A.Safe(m.point.itemName),1,1,1,true) end
                    end
                    GameTooltip:AddLine("Remembered observations; current pool availability is unknown.",1,1,1,true)
                    if not journal.readOnly then
                        GameTooltip:AddLine("Ctrl+Right Click: remove the selected spot or position marker. Catch history is retained.",1,0.82,0.14,true)
                    end
                    if #self.group>1 then GameTooltip:AddLine("Click repeatedly to cycle overlapping spots.",1,0.82,0.14,true) end
                    GameTooltip:Show()
                end)
            end
        end
        return caption
    end
    return map
end

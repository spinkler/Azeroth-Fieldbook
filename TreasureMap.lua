local _, ns = ...
local T=ns.Treasure

-- The outside maps always show all known finds in their zone, independent
-- of the open entry, catalogue filters and zoom of the journal map.
function ns.CreateTreasureMapPins(journal,onWorldChange)
    local controller=ns.CreateNodeMapPins("treasure",journal,"Treasure",onWorldChange)
    function controller:LayerEnabled(layer) return journal:ShowNodesOn(layer) end
    local function recentFirst(a,b)
        local left,right=a.encounter.origin.at or 0,b.encounter.origin.at or 0
        if left~=right then return left>right end
        return a.encounter.id<b.encounter.id
    end
    function controller:Nodes(mapID,view)
        for _,cached in pairs(self.cache) do
            if cached.mapID==mapID then self.cache[view]=cached;return cached.nodes end
        end
        local nodes,byPosition={},{}
        for _,v in ipairs(journal:Markers(nil,mapID,true)) do
            local point=v.location
            local key=point.x*10001+point.y
            local node=byPosition[key]
            if not node then
                node={kind="treasure",point=point,encounter=v,count=0}
                byPosition[key]=node
                nodes[#nodes+1]=node
            end
            -- Repeat visits must not stack rings or consume extra pin slots.
            node.count=node.count+1
            if (v.origin.at or 0)>(node.encounter.origin.at or 0) then node.encounter,node.point=v,point end
        end
        table.sort(nodes,recentFirst)
        self.cache[view]={mapID=mapID,nodes=nodes}
        return nodes
    end
    function controller:StyleWorld(p,node,level)
        p:SetFrameLevel(level)
        if not p.texture then
            p:SetSize(14,14)
            p.texture=p:CreateTexture(nil,"ARTWORK")
            p.texture:SetAllPoints()
            p.texture:SetTexCoord(4/64,60/64,4/64,60/64)
        end
        local v=node.encounter
        local icon=T.MapIcon(journal:Get(v.kindID))
        if p.mapIcon==icon and p.reported==v.reported then return end
        p.mapIcon,p.reported=icon,v.reported
        p.texture:SetTexture(icon)
        p.texture:SetVertexColor(v.reported and 0.55 or 1,v.reported and 0.7 or 1,1)
    end
    function controller:Tooltip(node)
        local v=node.encounter
        GameTooltip:SetText(T.Safe(journal:Title(journal:Get(v.kindID))))
        GameTooltip:AddLine(T.Safe(T.LocationText(v.location)),1,1,1,true)
        GameTooltip:AddLine(T.Safe((v.reported and "Reported by " or "Recorded by ")..v.origin.source.." • "..T.Date(v.origin.at)),0.75,0.8,1,true)
        if node.count>1 then GameTooltip:AddLine(node.count.." recorded finds here.",1,1,1) end
        GameTooltip:AddLine("Current availability unknown.",1,0.82,0.45)
    end
    return controller
end

function ns.CreateTreasureMap(parent,journal,state,onEncounter)
    local adapter={};local points={}
    function adapter:Get(id) return points[id] end
    function adapter:List(_,mapID)
        local rows={};for _,p in pairs(points) do if not mapID or p.mapID==mapID then rows[#rows+1]=p end end
        table.sort(rows,function(a,b) return a.id<b.id end);return rows
    end
    function adapter:Layer() return true end
    function adapter:WeatherText() return "" end
    local map=ns.CreateAtlasMap(parent,adapter,onEncounter,function() end)
    local emptyOverlay=CreateFrame("Frame",nil,map)
    emptyOverlay:SetAllPoints();emptyOverlay:SetFrameLevel(map:GetFrameLevel()+5);emptyOverlay:EnableMouse(false)
    map.emptyShade=emptyOverlay:CreateTexture(nil,"BACKGROUND")
    map.emptyShade:SetAllPoints();map.emptyShade:SetColorTexture(0,0,0,0.48);map.emptyShade:Hide()
    map.empty:SetParent(emptyOverlay);map.empty:ClearAllPoints();map.empty:SetPoint("CENTER",map,"CENTER",0,0)
    local render=map.Render
    function map:Render()
        points={}
        for _,v in ipairs(journal:Markers(state.selected,state.mapID,state.allZone)) do
            local p=T.Copy(v.location);local e=journal:Get(v.kindID)
            p.id=v.id;p.name=journal:Title(e);p.category="other";p.stops={};p.encounter=v;points[v.id]=p
        end
        local noHistory=not next(points)
        local displayed=state.mapID
        if noHistory then
            local current=ns.Atlas.CurrentLocation()
            displayed=current and current.mapID or displayed
        end
        local caption=render(self,displayed,state.encounter)
        self.emptyShade:SetShown(noHistory and self.available)
        self.empty:SetWidth(self:GetWidth()-24)
        -- Keep the fallback map and its controls usable without a historical point.
        if noHistory then
            self.empty:SetText("No past finds marked on this map.\n\nOnly world finds and recorded acquisitions have pins.")
            self.empty:Show()
        end
        for _,pin in ipairs(self.pins or {}) do if pin.group and pin:IsShown() then
            local v=(pin.group.selected and points[pin.selected] or pin.group[1].point).encounter
            local kind=journal:Get(v.kindID)
            pin.icon:SetTexture(kind and T.MapIcon(kind) or T.ICON)
            pin.icon:SetVertexColor(v.reported and 0.55 or 1,v.reported and 0.7 or 1,1)
            pin:SetScript("OnEnter",function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self,"ANCHOR_LEFT");GameTooltip:SetText("Past finds — current availability unknown")
                for i,marker in ipairs(self.group) do
                    if i>8 then GameTooltip:AddLine("More overlapping encounters; click repeatedly or use History.",1,1,1,true);break end
                    local p=marker.point;local encounter=p.encounter
                    GameTooltip:AddLine(T.Safe(p.name),1,0.82,0.14,true)
                    GameTooltip:AddLine(T.Safe(T.LocationText(encounter.location)),1,1,1,true)
                    GameTooltip:AddLine(T.Safe((encounter.reported and "Reported by " or "Personal / "..encounter.origin.method..": ")..encounter.origin.source.." • "..T.Date(encounter.origin.at)),0.75,0.8,1,true)
                    GameTooltip:AddLine(T.Safe(T.Outcome(encounter)),1,1,1,true)
                    if encounter.note~="" then GameTooltip:AddLine(T.Safe(encounter.note),1,1,1,true) end
                    if encounter.reported then GameTooltip:AddLine("Received "..T.Date(encounter.received),1,1,1,true) end
                end
                if #self.group>1 then GameTooltip:AddLine("Click repeatedly to select each historical encounter.",1,0.82,0.14,true) end
                GameTooltip:Show()
            end)
        end end
        return caption
    end
    return map
end

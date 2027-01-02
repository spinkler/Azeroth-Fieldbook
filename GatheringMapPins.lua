local _,ns=...

-- These pools display two independently enabled layers. Personal positions
-- have first claim on the display budget. Drawer selections stay personal.
function ns.CreateGatheringMapPins(journal)
    local controller=ns.CreateNodeMapPins("gathering",journal,"Nodes")
    local imports=journal.gatherMate2
    local selectedResources,selectedMap
    local function recentFirst(a,b)
        if a.imported~=b.imported then return not a.imported end
        if a.imported and a.rank~=b.rank then return a.rank<b.rank end
        if a.point.seenAt~=b.point.seenAt then return a.point.seenAt>b.point.seenAt end
        if a.entry.id~=b.entry.id then return a.entry.id<b.entry.id end
        if a.point.x~=b.point.x then return a.point.x<b.point.x end
        return a.point.y<b.point.y
    end
    function controller:LayerEnabled(layer)
        return (layer=="worldMap" and selectedResources) or journal:ShowNodesOn(layer) or (imports and imports:ShowOn(layer))
    end
    function controller:Nodes(mapID,view)
        local cache=self.cache
        local resourceIDs=view=="world" and selectedResources or nil
        if resourceIDs and selectedMap~=mapID then return end
        if view=="world" then
            self.useIcons=ns.UseWorldMapGatheringIcons and ns.UseWorldMapGatheringIcons()
        end
        local layer=view=="world" and "worldMap" or "minimap"
        local personal=resourceIDs~=nil or journal:ShowNodesOn(layer)
        local imported=not resourceIDs and imports and imports:ShowOn(layer)
        local current=cache[view]
        if not current or current.mapID~=mapID or current.resourceIDs~=resourceIDs then
            -- Share the two views' cache only when their selections also match.
            for _,other in pairs(cache) do
                if other.mapID==mapID and other.resourceIDs==resourceIDs
                    and other.personal==personal and other.imported==imported then cache[view]=other;return other.nodes end
            end
            local result={}
            for _,entry in pairs(personal and journal.entries or {}) do
                local location=(not resourceIDs or resourceIDs[entry.id]) and entry.locations[mapID]
                for _,point in pairs(location and location.points or {}) do
                    result[#result+1]={entry=entry,point=point}
                end
            end
            if imported then imports:AppendNodes(result,mapID) end
            table.sort(result,recentFirst)
            if resourceIDs and #result>self.worldLimit then
                -- Show each selected type's newest point before its second,
                -- so a dense group of recent nodes cannot crowd out another type.
                local counts={}
                for _,node in ipairs(result) do
                    local id=node.entry.id
                    counts[id]=(counts[id] or 0)+1
                    node.rank=counts[id]
                end
                table.sort(result,function(a,b)
                    if a.rank~=b.rank then return a.rank<b.rank end
                    return recentFirst(a,b)
                end)
            end
            current={mapID=mapID,resourceIDs=resourceIDs,nodes=result,personal=personal,imported=imported};cache[view]=current
        end
        return current.nodes
    end
    function controller:Tooltip(node)
        GameTooltip:SetText(node.entry.name)
        if node.imported then
            GameTooltip:AddLine(string.format("GatherMate2  •  %.1f, %.1f",node.point.x/100,node.point.y/100),0.65,0.82,1)
            GameTooltip:AddLine("Unconfirmed. Interact with the resource here to record your own position.",1,0.82,0.45,true)
        else
            GameTooltip:AddLine(string.format("Recorded position: %.1f, %.1f",node.point.x/100,node.point.y/100),1,1,1)
            GameTooltip:AddLine("Approximate interaction location; the node may be depleted.",0.75,0.8,0.8,true)
        end
    end
    function controller:StyleWorld(p,node,level)
        if not node.imported and self.cache.world.imported then level=math.min(level+1,65535) end
        p:SetFrameLevel(level)
        local icon
        if self.useIcons then
            -- Resolve each resource once per cached list, even on dense maps.
            local icons=self.cache.world.icons or {}
            self.cache.world.icons=icons
            icon=icons[node.entry] or ns.GatheringResourceIcon(node.entry)
            icons[node.entry]=icon
        end
        ns.StyleGatheringMarker(p,node.entry.kind,icon,node.imported)
    end
    -- A drawer selection is temporary and never filters the minimap or writes
    -- the saved Nodes preference.
    function controller:SetDrawerSelection(resourceIDs,zoneID)
        if selectedResources~=resourceIDs or selectedMap~=zoneID or not self.cache.world or self.revision~=journal.revision then
            selectedResources,selectedMap=resourceIDs,zoneID
            self:RefreshWorld()
        end
        return self.visibleCount or 0
    end
    if imports and ns.RegisterWorldMapLayer then
        ns.RegisterWorldMapLayer("GatherMate2",function() return imports:ShowOn("worldMap") end,
            function(on) imports:SetShowOn("worldMap",on) end,function() return imports:Enabled() end,
            function() controller:RefreshWorld();imports:Refresh() end,function() return imports.count>0 end)
    end
    return controller
end

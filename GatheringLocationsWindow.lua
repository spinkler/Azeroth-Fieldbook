local _, ns = ...
local function textFont(base) return ns.TextSize and ns.TextSize:Font(base) or base end

-- Reuse the same textures when a pooled marker changes resource or display style.
local DOT_TEXTURE="Interface\\AddOns\\AzerothFieldbook\\Artwork\\GatheringDot.png"
-- Each cell contains both colour and alpha. Runtime masks clipped the artwork
-- on the world map. File IDs identify icons shared by several items.
local ICON_TEXTURE="Interface\\AddOns\\AzerothFieldbook\\Artwork\\GatheringIcons.png"
local iconSlots={
    [134190]=0,[133436]=1,[133939]=2,[134187]=3,[134412]=4,[134181]=5,
    [134566]=6,[134579]=7,[134572]=8,[135242]=9,[134571]=10,[134577]=11,
    [133938]=12,[134183]=13,[134413]=14,[134188]=15,[133849]=16,[134193]=17,
    [133940]=18,[134191]=19,[134196]=20,[134576]=21,[134200]=22,[134575]=23,
    [134580]=24,[134198]=25,[134194]=26,[134199]=27,[134195]=28,[134529]=29,
    [134197]=30,[134578]=31,[134204]=32,[134221]=33,[134215]=34,[134219]=35,
    [134212]=36,[134202]=37,[134455]=38,[135241]=39,[3608331]=40,
    [ns.GatheringKinds.herb.icon]=41,[ns.GatheringKinds.mineral.icon]=42,
}
local function setMapIcon(texture,icon)
    local slot=iconSlots[icon]
    if slot and texture:SetTexture(ICON_TEXTURE,"CLAMP","CLAMP","TRILINEAR")~=false then
        -- Skip the four-pixel gutter around each 64px cell.
        local x,y=(slot%8)*64,math.floor(slot/8)*64
        texture:SetTexCoord((x+4)/512,(x+60)/512,(y+4)/512,(y+60)/512)
    else
        -- Keep the native icon visible if the sheet or a matching cell is missing.
        texture:SetTexture(icon)
        texture:SetTexCoord(4/64,60/64,4/64,60/64)
    end
end

function ns.StyleGatheringMarker(pin,kind,icon,imported)
    local style=icon or kind
    if pin.markerStyle==style and pin.imported==imported and pin.markerKind==kind then return end
    if not pin.texture then
        pin:EnableMouse(true)
        pin.border=pin:CreateTexture(nil,"ARTWORK")
        pin.border:SetAllPoints();pin.border:SetVertexColor(0.05,0.05,0.05,1)
        pin.border:SetTexture(DOT_TEXTURE,"CLAMP","CLAMP","TRILINEAR")
        pin.texture=pin:CreateTexture(nil,"OVERLAY")
        pin.texture:SetBlendMode("BLEND")
        pin.texture:SetPoint("TOPLEFT",1,-1);pin.texture:SetPoint("BOTTOMRIGHT",-1,1)
    end
    -- A pooled pin can move between the two sources without changing resource.
    pin.texture:SetDesaturated(imported and icon~=nil or false)
    if icon then
        -- The one-pixel inset leaves a 14px icon and a matching mouse target.
        pin:SetSize(16,16);pin:SetHitRectInsets(1,1,1,1)
        pin.border:Hide()
        setMapIcon(pin.texture,icon)
        if imported then pin.texture:SetVertexColor(0.66,0.81,1,0.85)
        else pin.texture:SetVertexColor(1,1,1,1) end
    else
        pin:SetSize(6,6);pin:SetHitRectInsets(-2,-2,-2,-2)
        pin.border:Show()
        pin.texture:SetTexture(DOT_TEXTURE,"CLAMP","CLAMP","TRILINEAR")
        pin.texture:SetTexCoord(0,1,0,1)
        if imported then
            -- A wider muted ring with a dark centre stays distinct on pale terrain.
            pin:SetSize(9,9)
            if kind=="mineral" then pin.border:SetVertexColor(0.95,0.76,0.42,1)
            else pin.border:SetVertexColor(0.47,0.87,0.64,1) end
            pin.texture:SetVertexColor(0.08,0.09,0.12,1)
        else
            pin.border:SetVertexColor(0.05,0.05,0.05,1)
            if kind=="mineral" then pin.texture:SetVertexColor(1,0.78,0.18,1)
            else pin.texture:SetVertexColor(0.3,1,0.35,1) end
        end
    end
    pin.markerStyle,pin.markerKind,pin.imported=style,kind,imported
end

function ns.CreateGatheringLocationsWindow(journal,getBook)
    -- Keep the Bestiary map presentation, with a single interaction-only layer.
    local controller={}
    local frame,selected,zoneKey,revision,visibleKey,currentZone
    local tiles,exploration,dots={},{},{}
    local displayedMapID
    local WIDTH,HEIGHT=558,372
    local function public(v) return not (issecretvalue and issecretvalue(v)) end
    local function number(v) return public(v) and type(v)=="number" and v>0 and v<=100000 end
    local function read(fn,...)
        if type(fn)~="function" then return end
        local ok,v=pcall(fn,...);if ok and public(v) then return v end
    end
    local function label(parent,text,x,y,w,font)
        local t=parent:CreateFontString(nil,"OVERLAY",textFont(font or "GameFontHighlightSmall"))
        t:SetPoint("TOPLEFT",x,y);t:SetWidth(w);t:SetJustifyH("LEFT");t:SetText(text);return t
    end
    local function key(zone) return zone.mapID and ("map:"..zone.mapID) or ("name:"..zone.name) end
    local function hide(pool) for _,item in ipairs(pool) do item:Hide() end end
    local function tipLeave() if GameTooltip then GameTooltip:Hide() end end
    local function updatePlayer()
        local arrow=frame.playerArrow
        arrow:Hide()
        frame.playerCoordinates:SetText("Player coordinates unavailable")
        if not displayedMapID or not C_Map then return end
        if read(C_Map.GetBestMapForUnit,"player")~=displayedMapID then return end
        local position=read(C_Map.GetPlayerMapPosition,displayedMapID,"player")
        if type(position)~="table" then return end
        local x,y=read(function() return position.x end),read(function() return position.y end)
        local facing=read(GetPlayerFacing)
        local function finite(v,low,high) return type(v)=="number" and v>=low and v<=high end
        if not finite(x,0,1) or not finite(y,0,1) then return end
        frame.playerCoordinates:SetText(string.format("Player: %.2f, %.2f",x*100,y*100))
        if not finite(facing,0,2*math.pi) then return end
        arrow:ClearAllPoints()
        arrow:SetPoint("CENTER",frame.map,"TOPLEFT",x*frame.map:GetWidth(),-y*frame.map:GetHeight())
        arrow:SetRotation(facing);arrow:Show()
    end
    local function applyBrightness()
        local value=journal:GetLocationMapBrightness()
        for _,pool in ipairs({tiles,exploration}) do
            for _,texture in ipairs(pool) do texture:SetVertexColor(value,value,value) end
        end
        frame.brightnessValue:SetText(math.floor(value*100+0.5).."%")
    end
    local function drawExploration(mapID,layer,scale)
        hide(exploration)
        local regions=read(C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures,mapID)
        if type(regions)~="table" then return end
        local index=0
        local function powerOfTwo(value) local size=16;while size<value do size=size*2 end;return size end
        for _,region in ipairs(regions) do
            if public(region) and type(region)=="table" and number(region.textureWidth) and number(region.textureHeight)
                and public(region.offsetX) and type(region.offsetX)=="number" and region.offsetX>=0
                and public(region.offsetY) and type(region.offsetY)=="number" and region.offsetY>=0
                and public(region.fileDataIDs) and type(region.fileDataIDs)=="table"
                and public(region.isShownByMouseOver) and not region.isShownByMouseOver then
                local cols,rows=math.ceil(region.textureWidth/layer.tileWidth),math.ceil(region.textureHeight/layer.tileHeight)
                if cols*rows<=128 then
                    for row=0,rows-1 do for col=0,cols-1 do
                        local id=region.fileDataIDs[row*cols+col+1]
                        local x,y=region.offsetX+col*layer.tileWidth,region.offsetY+row*layer.tileHeight
                        local pw=math.min(layer.tileWidth,region.textureWidth-col*layer.tileWidth)
                        local ph=math.min(layer.tileHeight,region.textureHeight-row*layer.tileHeight)
                        local fw=col==cols-1 and powerOfTwo(pw) or layer.tileWidth
                        local fh=row==rows-1 and powerOfTwo(ph) or layer.tileHeight
                        pw,ph=math.min(pw,layer.layerWidth-x),math.min(ph,layer.layerHeight-y)
                        if public(id) and type(id)=="number" and id>0 and pw>0 and ph>0 then
                            index=index+1;if index>256 then return end
                            local t=exploration[index] or frame.map:CreateTexture(nil,"BORDER")
                            exploration[index]=t
                            t:ClearAllPoints();t:SetPoint("TOPLEFT",frame.map,"TOPLEFT",x*scale,-y*scale)
                            t:SetSize(pw*scale,ph*scale);t:SetTexCoord(0,pw/fw,0,ph/fh)
                            t:SetTexture(id,nil,nil,"TRILINEAR")
                            t:SetDrawLayer("BORDER",public(region.isDrawOnTopLayer) and region.isDrawOnTopLayer and 1 or 0)
                            t:Show()
                        end
                    end end
                end
            end
        end
    end
    local function drawMap(mapID)
        hide(tiles);hide(exploration)
        frame.map:SetSize(WIDTH,HEIGHT)
        if not mapID or not C_Map then return false end
        local layers=read(C_Map.GetMapArtLayers,mapID)
        local layer=type(layers)=="table" and layers[1]
        if not public(layer) or type(layer)~="table" then return false end
        for _,k in ipairs({"layerWidth","layerHeight","tileWidth","tileHeight"}) do
            if not number(layer[k]) then return false end
        end
        local cols,rows=math.ceil(layer.layerWidth/layer.tileWidth),math.ceil(layer.layerHeight/layer.tileHeight)
        if cols*rows>128 then return false end
        local textures=read(C_Map.GetMapArtLayerTextures,mapID,1)
        if type(textures)~="table" then return false end
        for i=1,cols*rows do
            if not public(textures[i]) or type(textures[i])~="number" or textures[i]<=0 then return false end
        end
        local scale=math.min(WIDTH/layer.layerWidth,HEIGHT/layer.layerHeight)
        frame.map:SetSize(layer.layerWidth*scale,layer.layerHeight*scale)
        for row=0,rows-1 do
            for col=0,cols-1 do
                local i=row*cols+col+1
                local tile=tiles[i] or frame.map:CreateTexture(nil,"BACKGROUND")
                tiles[i]=tile
                local w=math.min(layer.tileWidth,layer.layerWidth-col*layer.tileWidth)
                local h=math.min(layer.tileHeight,layer.layerHeight-row*layer.tileHeight)
                tile:ClearAllPoints();tile:SetPoint("TOPLEFT",frame.map,"TOPLEFT",col*layer.tileWidth*scale,-row*layer.tileHeight*scale)
                tile:SetSize(w*scale,h*scale);tile:SetTexture(textures[i],nil,nil,"TRILINEAR")
                tile:SetTexCoord(0,w/layer.tileWidth,0,h/layer.tileHeight);tile:Show()
            end
        end
        drawExploration(mapID,layer,scale)
        return true
    end
    local function drawSamples(map,kind)
        hide(dots)
        -- Resource nodes are discrete interaction samples. Never build the
        -- Bestiary's triangulated coverage areas or connect nearby positions.
        local points={}
        for _,p in pairs(map and map.points or {}) do points[#points+1]=p end
        table.sort(points,function(a,b) if a.x~=b.x then return a.x<b.x end;return a.y<b.y end)
        for i,p in ipairs(points) do
            local dot=dots[i]
            if not dot then
                dot=CreateFrame("Frame",nil,frame.map)
                dot:SetScript("OnMouseUp",function(_,button) frame.map:Navigate(button) end)
                dot:SetScript("OnEnter",function(self)
                    if GameTooltip then
                        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                        GameTooltip:SetText(journal:GetName(selected) or "Gathering interaction")
                        GameTooltip:AddLine(string.format("%.1f, %.1f",self.location.x/100,self.location.y/100),1,1,1)
                        GameTooltip:AddLine("Your position while gathering; approximate node location.",1,1,1,true)
                        GameTooltip:Show()
                    end
                end)
                dot:SetScript("OnLeave",tipLeave);dot:SetScript("OnHide",tipLeave)
                dots[i]=dot
            end
            ns.StyleGatheringMarker(dot,kind)
            dot.location=p;dot:ClearAllPoints()
            dot:SetPoint("CENTER",frame.map,"TOPLEFT",p.x/10000*frame.map:GetWidth(),-p.y/10000*frame.map:GetHeight())
            dot:Show()
        end
        return #points
    end
    local function render(force)
        if not frame or not frame:IsShown() then return end
        local entry=selected and journal.entries[selected]
        if not entry then currentZone=nil end
        local signature=tostring(selected)..":"..tostring(zoneKey)
        if not force and revision==journal.revision and visibleKey==signature then return end
        revision=journal.revision
        local brightness=0.504*journal:GetBackgroundBrightness()*0.34
        frame.paper:SetVertexColor(brightness,brightness,brightness)
        frame.menu.paper:SetVertexColor(brightness,brightness,brightness)
        local zones=journal:GetLocationZones(selected,true)
        local chosen,index
        for i,zone in ipairs(zones) do
            if key(zone)==zoneKey then chosen,index=zone,i;break end
        end
        if not chosen and currentZone and key(currentZone)==zoneKey then chosen=currentZone end
        if not chosen then
            local current=ns.CreatureLocations.CurrentMap()
            for i,zone in ipairs(zones) do
                if current and zone.mapID==current.mapID then chosen,index=zone,i;break end
            end
            if not chosen and zones[1] then chosen,index=zones[1],1 end
        end
        zoneKey=chosen and key(chosen)
        visibleKey=tostring(selected)..":"..tostring(zoneKey)
        frame.creature:SetText(entry and (journal:GetName(selected) or "Resource") or "Select a herb or mineral.")
        frame.zoneName:SetText(chosen and chosen.name or "No zones recorded")
        frame.zoneName:Hide()
        frame.zoneButton:SetEnabled(#zones>0);frame.zoneButton:SetText(chosen and chosen.name or "Select zone")
        -- From an unrecorded map, enter the list at the last or first recorded zone.
        frame.previousZone:SetDestination(index and zones[index-1] or zones[#zones],chosen)
        frame.nextZone:SetDestination(index and zones[index+1] or zones[1],chosen)
        local pageSize=#frame.menu.rows
        frame.menu.offset=math.floor(((index or 1)-1)/pageSize)*pageSize
        frame.menu:Hide();frame.menu:Refresh(zones)
        local available=drawMap(chosen and chosen.mapID)
        displayedMapID=available and chosen.mapID or nil
        frame.map.regionHighlight:Hide()
        updatePlayer()
        hide(dots)
        local count=available and drawSamples(chosen.data,entry and entry.kind or "herb") or 0
        frame.empty:SetShown(not available)
        frame.empty:SetText(chosen and "Zone map unavailable." or "No mapped positions yet.")
        frame.status:SetText(count>0 and (count.." interaction positions • approximate node locations")
            or "No mapped positions. Interact with this herb or mineral to record coordinates.")
        if count>0 then frame.status:SetTextColor(1,1,1) else frame.status:SetTextColor(1,0.2,0.2) end
        frame.legend:SetText((entry and entry.kind=="mineral" and "Gold" or "Green")..
            ": your position while gathering. Each marker comes from an interaction.")
        frame.brightness:Display(journal:GetLocationMapBrightness())
        applyBrightness()
    end
    local function selectZone(zone)
        zoneKey=key(zone)
        render(true)
    end
    local function zoneArrow(direction)
        local arrow=CreateFrame("Button",nil,frame)
        local texture="Interface\\Buttons\\UI-SpellbookIcon-"..direction.."Page-"
        arrow:SetSize(32,32)
        arrow:SetNormalTexture(texture.."Up")
        arrow:SetPushedTexture(texture.."Down")
        arrow:SetDisabledTexture(texture.."Disabled")
        arrow:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight","ADD")
        function arrow:SetDestination(zone,chosen)
            self.zone=zone~=chosen and zone or nil
            self:SetEnabled(self.zone~=nil)
        end
        arrow:SetScript("OnClick",function() if arrow.zone then selectZone(arrow.zone) end end)
        return arrow
    end
    local function build()
        if frame then return end
        local book=getBook()
        frame=CreateFrame("Frame","AzerothFieldbookGatheringLocations",book)
        -- Keep 24px between the panel and either the divider edge (309) or book edge (960).
        frame:SetPoint("TOPLEFT",book,"TOPLEFT",333,-87);frame:SetSize(603,627)
        frame:SetFrameLevel(book:GetFrameLevel()+30);frame:EnableMouse(true)
        label(frame,"Locations",18,-16,520,"GameFontNormalLarge")
        frame.creature=label(frame,"",18,-40,558,"GameFontNormal")
        frame.creature:SetWordWrap(false)
        frame.zoneName=label(frame,"",18,-66,558,"GameFontHighlight")
        frame.zoneButton,frame.menu=ns.FieldbookUI.LocationDropdown(frame,52,-60,348,selectZone)
        frame.previousZone=zoneArrow("Prev")
        frame.previousZone:SetPoint("RIGHT",frame.zoneButton,"LEFT",-4,0)
        frame.nextZone=zoneArrow("Next")
        frame.nextZone:SetPoint("LEFT",frame.zoneButton,"RIGHT",4,0)
        frame.currentZone=ns.FieldbookUI.Button(frame,"Current Zone",444,-60,132,function()
            local current=ns.CreatureLocations.CurrentMap()
            if not current then return end
            currentZone=current;selectZone(current)
        end)
        frame.map=CreateFrame("Frame",nil,frame)
        frame.map:SetPoint("TOP",frame,"TOP",0,-92);frame.map:SetSize(WIDTH,HEIGHT)
        frame.paper=frame.map:CreateTexture(nil,"BACKGROUND",nil,-1)
        frame.paper:SetAllPoints()
        frame.paper:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\ParchmentBook.png")
        frame.paper:SetDesaturated(true)
        ns.CreatureLocations.InstallMapNavigation(frame.map,function() return displayedMapID end,function(id,name)
            currentZone={mapID=id,name=name};selectZone(currentZone)
        end)

        frame.playerCoordinates=label(frame.map,"Player coordinates unavailable",0,0,250)
        frame.playerCoordinates:ClearAllPoints()
        frame.playerCoordinates:SetPoint("BOTTOMLEFT",frame.map,"BOTTOMLEFT",8,29)
        frame.playerCoordinates:SetTextColor(0.55,0.57,0.57)
        local coordinateFont,coordinateSize=frame.playerCoordinates:GetFont()
        frame.playerCoordinates:SetFont(coordinateFont,coordinateSize,"OUTLINE")
        frame.playerCoordinates:SetShadowColor(0,0,0,1);frame.playerCoordinates:SetShadowOffset(1,-1)
        frame.playerArrow=frame.map:CreateTexture(nil,"OVERLAY",nil,7)
        frame.playerArrow:SetSize(27,27)
        frame.playerArrow:SetTexture("Interface\\Minimap\\MinimapArrow")
        frame.playerArrow:Hide()
        frame.empty=label(frame.map,"",0,0,534,"GameFontHighlight")
        frame.empty:ClearAllPoints();frame.empty:SetPoint("CENTER",frame.map,"CENTER",0,0)
        frame.empty:SetJustifyH("CENTER");frame.empty:SetHeight(60)
        frame.status=label(frame,"",18,-476,558);frame.status:SetHeight(36);frame.status:SetWordWrap(true)
        frame.legend=ns.FieldbookUI.Label(frame,"",18,-522,558,"GameFontHighlightSmall")
        frame.legend:SetHeight(36);frame.legend:SetWordWrap(true)
        frame.brightness=ns.MapBrightness:Attach(frame.map,function() return journal:GetLocationMapBrightness() end,
            function(value) journal:SetLocationMapBrightness(value) end,applyBrightness)
        frame.brightnessValue=frame.brightness.valueLabel
        frame:SetScript("OnShow",function() if controller.visibilityCallback then controller.visibilityCallback(true) end end)
        frame:SetScript("OnHide",function()
            frame.menu:Hide();tipLeave()
            if controller.visibilityCallback then controller.visibilityCallback(false) end
        end)
        local elapsed,playerElapsed=0,0
        frame:SetScript("OnUpdate",function(_,dt)
            elapsed=elapsed+dt;playerElapsed=playerElapsed+dt
            if elapsed>=0.5 then elapsed=0;render() end
            if playerElapsed>=0.05 then playerElapsed=0;updatePlayer() end
        end)
        frame:RegisterEvent("MAP_EXPLORATION_UPDATED")
        frame:SetScript("OnEvent",function() render(true) end)
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]="AzerothFieldbookGatheringLocations" end
        book:HookScript("OnHide",function() frame:Hide() end)
        frame:Hide()
    end
    function controller:SetResource(id)
        if selected~=id then zoneKey=nil end
        selected=id;render()
    end
    function controller:Refresh() render() end
    function controller:GetFrame() return frame end
    function controller:Hide() if frame then frame:Hide() end end
    function controller:IsShown() return frame and frame:IsShown() or false end
    function controller:Open(id,mapID)
        build();self:SetResource(id)
        if mapID then zoneKey="map:"..mapID end
        frame:Show();render(true)
        frame:Raise()
    end
    function controller:Toggle(id) if self:IsShown() then self:Hide() else self:Open(id) end end
    function controller:SetVisibilityCallback(callback) self.visibilityCallback=callback;callback(self:IsShown()) end
    return controller
end

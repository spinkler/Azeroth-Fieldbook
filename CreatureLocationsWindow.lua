local _, ns = ...
local function textFont(base) return ns.TextSize and ns.TextSize:Font(base) or base end

function ns.CreateCreatureLocationsWindow(journal,getContainers,onExpand)
    local controller={}
    local frame,selected,zoneKey,revision,visibleKey,browsedZone,playerMapID
    local zones,tiles,exploration={},{},{}
    local samples,canvas
    local displayedMapID
    local area,book,lift
    -- Leave 140 units for the zone list, plus a 12-unit gutter.
    local WIDTH,HEIGHT=441,294
    local LEFT_MARGIN,RIGHT_MARGIN=20,9
    local PLAYER_SIZE=27
    local progress,goal=0,0
    local RESIZE_SECONDS=0.24
    local function mode() return journal:GetLocationTrackingMode() end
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
    local function finite(v,low,high) return type(v)=="number" and v>=low and v<=high end
    -- Store pan in viewport widths/heights so expanding the page preserves the view.
    local function positionCanvas(zoom,x,y)
        local map=frame.map
        local w,h=map:GetWidth(),map:GetHeight()
        canvas.zoom=zoom
        canvas.panX=math.max(0,math.min(zoom-1,x))
        canvas.panY=math.max(0,math.min(zoom-1,y))
        canvas:SetSize(w,h);canvas:SetScale(zoom)
        canvas:ClearAllPoints()
        canvas:SetPoint("TOPLEFT",map,"TOPLEFT",-canvas.panX*w/zoom,canvas.panY*h/zoom)
        local size=PLAYER_SIZE/(map:GetScale()*zoom)
        frame.playerArrow:SetSize(size,size)
    end
    local function zoomMap(_,delta)
        if not displayedMapID or canvas.drag then return end
        local x,y=frame.map:ViewportCursor()
        if not x then return end
        local zoom=math.max(1,math.min(4,canvas.zoom*1.25^delta))
        local ratio=zoom/canvas.zoom
        positionCanvas(zoom,(canvas.panX+x)*ratio-x,(canvas.panY+y)*ratio-y)
        frame.map:UpdateRegionHighlight()
    end
    local function startPan(_,button)
        canvas.drag=nil
        if button~="LeftButton" or canvas.zoom<=1 then return end
        local x,y=frame.map:ViewportCursor()
        if x then canvas.drag={x=x,y=y,panX=canvas.panX,panY=canvas.panY} end
    end
    local function updatePan()
        local drag=canvas.drag
        local x,y=frame.map:ViewportCursor()
        if not x then return end
        local dx,dy=x-drag.x,y-drag.y
        if not drag.moved and (dx*canvas:GetWidth())^2+(dy*canvas:GetHeight())^2<16 then return end
        drag.moved=true
        frame.map.regionHighlight:Hide()
        positionCanvas(canvas.zoom,drag.panX-dx,drag.panY-dy)
    end
    local function releaseMap(button)
        local drag=canvas.drag
        if drag then
            updatePan()
            canvas.drag=nil
            if drag.moved then return end
        end
        frame.map:Navigate(button)
    end
    local function bindGestures(target)
        target:EnableMouseWheel(true)
        target:SetScript("OnMouseWheel",zoomMap)
        target:SetScript("OnMouseDown",startPan)
    end
    local function playerPosition()
        if not displayedMapID or not C_Map then return end
        if read(C_Map.GetBestMapForUnit,"player")~=displayedMapID then return end
        local position=read(C_Map.GetPlayerMapPosition,displayedMapID,"player")
        if type(position)~="table" then return end
        local x,y=read(function() return position.x end),read(function() return position.y end)
        if finite(x,0,1) and finite(y,0,1) then return x,y end
    end
    local function updatePlayer()
        local arrow=frame.playerArrow
        arrow:Hide()
        local x,y=playerPosition()
        frame.playerCoordinates:SetShown(x~=nil)
        if not x then frame.playerCoordinates:SetText("");return end
        frame.playerCoordinates:SetText(string.format("Player: %.2f, %.2f",x*100,y*100))
        local facing=read(GetPlayerFacing)
        if not finite(facing,0,2*math.pi) then return end
        arrow:ClearAllPoints()
        arrow:SetPoint("CENTER",canvas,"TOPLEFT",x*canvas:GetWidth(),-y*canvas:GetHeight())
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
                            local t=exploration[index] or canvas:CreateTexture(nil,"BORDER")
                            exploration[index]=t
                            t:ClearAllPoints();t:SetPoint("TOPLEFT",canvas,"TOPLEFT",x*scale,-y*scale)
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
    local function expandedHeight(width,ratio)
        -- Reserve the vertical zone list and legend even on tall maps.
        return math.min(area:GetHeight()+lift-12-120,math.ceil(width*ratio))
    end
    local function drawMap(mapID)
        hide(tiles);hide(exploration)
        local width=frame.expanded and frame:GetWidth() or WIDTH
        local height=frame.expanded and math.ceil(width*2/3) or HEIGHT
        frame.paper:SetSize(width,height)
        frame.map:SetSize(width,height)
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
        if frame.expanded then
            height=expandedHeight(width,layer.layerHeight/layer.layerWidth)
            frame.paper:SetHeight(height)
        end
        local scale=math.min(width/layer.layerWidth,height/layer.layerHeight)
        frame.map:SetSize(layer.layerWidth*scale,layer.layerHeight*scale)
        for row=0,rows-1 do
            for col=0,cols-1 do
                local i=row*cols+col+1
                local tile=tiles[i] or canvas:CreateTexture(nil,"BACKGROUND")
                tiles[i]=tile
                local w=math.min(layer.tileWidth,layer.layerWidth-col*layer.tileWidth)
                local h=math.min(layer.tileHeight,layer.layerHeight-row*layer.tileHeight)
                tile:ClearAllPoints();tile:SetPoint("TOPLEFT",canvas,"TOPLEFT",col*layer.tileWidth*scale,-row*layer.tileHeight*scale)
                tile:SetSize(w*scale,h*scale);tile:SetTexture(textures[i],nil,nil,"TRILINEAR")
                tile:SetTexCoord(0,w/layer.tileWidth,0,h/layer.tileHeight);tile:Show()
            end
        end
        drawExploration(mapID,layer,scale)
        return true
    end
    -- One portrait follows the current zone through sorting, scrolling and
    -- resizing. The directional arrow is reserved for the actual map.
    local function createPlayerMarker(parent)
        local marker=CreateFrame("Frame",nil,parent)
        marker:SetSize(22,22)
        marker:SetFrameLevel(parent:GetFrameLevel()+2)
        marker:EnableMouse(false)
        marker:Hide()
        local function circle(size,layer)
            local texture=marker:CreateTexture(nil,layer)
            texture:SetPoint("CENTER");texture:SetSize(size,size)
            local mask=marker:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(texture);texture:AddMaskTexture(mask)
            return texture
        end
        circle(22,"BACKGROUND"):SetColorTexture(0.76,0.51,0.22,1)
        circle(20,"BORDER"):SetColorTexture(0.09,0.05,0.02,1)
        marker.portrait=circle(18,"ARTWORK")
        marker.star=marker:CreateTexture(nil,"OVERLAY")
        marker.star:SetSize(14,14);marker.star:SetPoint("CENTER")
        marker.star:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\RewardStar.png")
        marker.star:SetVertexColor(1,0.82,0.14)
        local function refreshPortrait()
            local portrait=marker.portrait
            portrait:SetTexture(nil)
            local ok=type(SetPortraitTexture)=="function" and pcall(SetPortraitTexture,portrait,"player")
            local texture=ok and read(portrait.GetTexture,portrait)
            local ready=type(texture)=="number" and texture>0 or type(texture)=="string" and texture~=""
            portrait:SetShown(ready);marker.star:SetShown(not ready)
        end
        marker:RegisterUnitEvent("UNIT_PORTRAIT_UPDATE","player")
        marker:SetScript("OnEvent",refreshPortrait)
        marker:SetScript("OnShow",function() if marker.star:IsShown() then refreshPortrait() end end)
        refreshPortrait()
        return marker
    end
    local function hideZoneTip(self)
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    local render
    local function zoneButton(index)
        local button=frame.zoneButtons[index]
        if button then return button end
        button=CreateFrame("Button",nil,frame.zoneBody,"BackdropTemplate")
        ns.FieldbookUI.StyleMenuRow(button)
        local fill=button:CreateTexture(nil,"BACKGROUND",nil,-1)
        fill:SetPoint("TOPLEFT",2,-2);fill:SetPoint("BOTTOMRIGHT",-2,2)
        fill:SetColorTexture(0.08,0.05,0.02,0.26)
        button.caption=label(button,"",0,0,160,"GameFontHighlight")
        button.caption:ClearAllPoints();button.caption:SetPoint("LEFT",8,0)
        button.caption:SetWordWrap(true)
        button:SetScript("OnEnter",function(self)
            if frame.currentMarker.button==self and GameTooltip then
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText(self.zone.name)
                GameTooltip:AddLine("Your current zone",1,0.82,0.14)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave",hideZoneTip)
        button:SetScript("OnHide",hideZoneTip)
        button:SetScript("OnClick",function(self)
            if not self.zone or self==frame.activeZone then return end
            zoneKey=key(self.zone)
            render(true)
        end)
        frame.zoneButtons[index]=button
        return button
    end
    local function layoutZones(chosen,playerZone)
        local scroll,body=frame.zoneScroll,frame.zoneBody
        local expanded=frame.expanded
        local x=expanded and 0 or WIDTH+12
        local y=expanded and frame.paper:GetHeight()+12 or 0
        local width=expanded and math.floor((frame:GetWidth()-20)/2) or frame:GetWidth()-x
        local available=frame:GetHeight()-y-4
        frame.status:SetWidth(width);frame.legend:SetWidth(width)
        frame.status:ClearAllPoints()
        if expanded then
            frame.status:SetPoint("TOPLEFT",width+20,-y-2)
        else
            frame.status:SetPoint("TOPLEFT",scroll,"BOTTOMLEFT",0,-12)
            if frame.status:IsShown() then
                available=available-frame.status:GetStringHeight()-frame.legend:GetStringHeight()-20
            end
        end
        local reveal=frame.lastZoneKey~=zoneKey or frame.lastExpanded~=expanded
        frame.lastZoneKey,frame.lastExpanded=zoneKey,expanded
        frame.activeZone=nil
        local marker,current=frame.currentMarker
        for i,zone in ipairs(zones) do
            local button=zoneButton(i)
            local active=zone==chosen
            if active then frame.activeZone=button end
            button.zone=zone
            button:SetSelected(active)
            if zone==playerZone then current=button end
            local duplicate=(zones[i-1] and zones[i-1].name==zone.name) or (zones[i+1] and zones[i+1].name==zone.name)
            button.caption:SetText(duplicate and zone.mapID and (zone.name.." · "..zone.mapID) or zone.name)
            if active then button.caption:SetTextColor(1,0.82,0.14)
            else button.caption:SetTextColor(0.82,0.85,0.85) end
            button:Show()
        end
        for i=#zones+1,#frame.zoneButtons do
            local button=frame.zoneButtons[i]
            button.zone=nil;button:Hide()
        end
        if marker.button~=current then
            if marker.button then hideZoneTip(marker.button) end
            marker.button=current
            marker:ClearAllPoints()
            if current then marker:SetPoint("RIGHT",current,"RIGHT",-5,0) end
            marker:SetShown(current~=nil)
        end
        -- Measure each name again if a scrollbar reduces the available width.
        local function arrange(w)
            local top=0
            for i=1,#zones do
                local button=frame.zoneButtons[i]
                button.caption:SetWidth(w-16-(button==current and marker:GetWidth() or 0))
                local height=math.max(26,math.ceil(button.caption:GetStringHeight())+10)
                button:ClearAllPoints();button:SetPoint("TOPLEFT",0,-top)
                button:SetSize(w,height);button.top=top
                top=top+height+3
            end
            return math.max(1,top-3)
        end
        local content=arrange(width)
        local listWidth=width
        if content>available then
            listWidth=width-24
            content=arrange(listWidth)
        end
        local height=math.min(content,math.max(60,available))
        scroll:ClearAllPoints();scroll:SetPoint("TOPLEFT",x,-y)
        scroll:SetSize(listWidth,height);body:SetSize(listWidth,content)
        scroll:UpdateScrollChildRect();scroll:RefreshScrollBar()
        if reveal and frame.activeZone then
            local button=frame.activeZone
            local offset=scroll:GetVerticalScroll()
            local bottom=button.top+button:GetHeight()
            if button.top<offset then scroll:SetVerticalScroll(button.top)
            elseif bottom>offset+height then scroll:SetVerticalScroll(bottom-height) end
        end
    end
    local function layoutMap()
        local expanded=frame.expanded
        frame:ClearAllPoints()
        if expanded then
            -- Both layouts follow the creature summary and end above the footer.
            frame:SetPoint("TOPLEFT",area,"TOPLEFT",-LEFT_MARGIN,lift)
            frame:SetSize(area:GetWidth()+LEFT_MARGIN+RIGHT_MARGIN,area:GetHeight()+lift)
        else
            frame:SetPoint("TOPLEFT",area or UIParent,"TOPLEFT",0,0)
            frame:SetSize(area and area:GetWidth() or 593,area and area:GetHeight() or 298)
        end
        frame.expandButton.arrow:SetTexCoord(0,1,expanded and 1 or 0,expanded and 0 or 1)
        if book then frame.expandButton:SetSelected(expanded) end
    end
    local function setExpandedLayout(expanded)
        frame.expanded=expanded
        if onExpand then onExpand(expanded) end
        layoutMap()
    end
    local function placeMap()
        -- Move the paper and scale the live terrain as one piece. Markers,
        -- exploration and hit testing all inherit the same map transform.
        local t=progress*progress*(3-2*progress)
        local offset=t-(frame.expanded and 1 or 0)
        local width=area:GetWidth()+LEFT_MARGIN+RIGHT_MARGIN
        local ratio=displayedMapID and frame.map:GetHeight()/frame.map:GetWidth() or HEIGHT/WIDTH
        local height=expandedHeight(width,ratio)
        local small,large=math.min(WIDTH,HEIGHT/ratio),math.min(width,height/ratio)
        local zoom=offset==0 and 1 or (small+(large-small)*t)/frame.map:GetWidth()
        frame.paper:SetPoint("TOPLEFT",-LEFT_MARGIN*offset,lift*offset)
        frame.paper:SetSize(WIDTH+(width-WIDTH)*t,HEIGHT+(height-HEIGHT)*t)
        frame.map:SetScale(zoom)
        frame.expandButton:SetScale(1/zoom)
        frame.trackingMode:SetScale(1/zoom)
        local size=PLAYER_SIZE/(zoom*canvas.zoom)
        frame.playerArrow:SetSize(size,size)

        -- Fade the list out before it moves below the map, then bring it back.
        -- The header, index, footer and resize button remain fully visible.
        local fade=math.max(0,(math.abs(progress*2-1)-0.12)/0.88)
        local alpha=fade*fade*(3-2*fade)
        frame.zoneScroll:SetAlpha(alpha*alpha)
        frame.status:SetAlpha(alpha*alpha);frame.legend:SetAlpha(alpha*alpha)
        frame.playerCoordinates:SetAlpha(alpha)
        frame.empty:SetAlpha(alpha);frame.emptyGuide:SetAlpha(alpha)
        book.detail:SetAlpha(frame.expanded and 1 or alpha)
        book.modelLayer:SetAlpha(frame.expanded and 0 or alpha)
    end
    local observationGuide="Outside instances, mouse over or target a living creature within |cffffd10040 yards|r. Fieldbook also checks nameplates and soft targets for known creatures. While flying, target it directly.\n\n"
        .."WoW must confirm the range and that the creature is |cffffd100out of combat|r. You can be in combat. If Fieldbook has seen it fighting, try another one.\n\n"
        .."Fieldbook marks your position once per individual. All 25 map checks within |cffffd10042 yards|r must agree on one zone. Try moving away from zone borders."
    local function showMapState(available,chosen)
        -- Keep the zone picker usable if a recorded zone's terrain fails to load.
        local hasZone=chosen~=nil
        frame.map:SetShown(hasZone)
        frame.zoneScroll:SetShown(hasZone)
        frame.expandButton:SetShown(book~=nil and hasZone)
        frame.trackingMode:SetShown(hasZone)
        frame.paper:SetShown(available)
        frame.mapBorder:SetShown(available)
        frame.status:SetShown(available)
        frame.legend:SetShown(available)
        frame.brightness.panel:SetShown(available)
        frame.empty:SetShown(not available)
        frame.emptyGuide:SetShown(not available)
        if available then return end
        frame.empty:SetText(chosen and "Zone map unavailable." or "No locations recorded yet.")
        frame.emptyGuide:SetText(not chosen and observationGuide or chosen.mapID and "WoW could not load the map for this zone."
            or "Visit this zone and observe a creature to link its map.")
        local panel=chosen and frame.map or frame
        local width=panel:GetWidth()-48
        frame.empty:SetWidth(width);frame.emptyGuide:SetWidth(width)
        local height=frame.empty:GetStringHeight()+14+frame.emptyGuide:GetStringHeight()
        frame.empty:ClearAllPoints()
        frame.empty:SetPoint("TOP",panel,"TOP",0,-math.max(chosen and 30 or 0,(panel:GetHeight()-height)/2))
    end
    render=function(force)
        if not frame or not frame:IsShown() then return end
        local entry=selected and journal.entries[selected]
        if not entry then browsedZone=nil end
        local currentID=read(C_Map and C_Map.GetBestMapForUnit,"player")
        local signature=tostring(selected)..":"..tostring(zoneKey)..":"..mode()
        if not force and revision==journal.revision and visibleKey==signature and playerMapID==currentID then return end
        revision,playerMapID=journal.revision,currentID
        local brightness=0.504*journal:GetBackgroundBrightness()*0.34
        frame.paper:SetVertexColor(brightness,brightness,brightness)
        zones=ns.CreatureLocations.Zones(entry,mode())
        local chosen
        for _,zone in ipairs(zones) do if key(zone)==zoneKey then chosen=zone;break end end
        if not chosen and browsedZone and key(browsedZone)==zoneKey then
            -- Atlas can supply the map for a name-only record. Replace just
            -- its display row, keeping distinct known map IDs separate.
            chosen=browsedZone
            local named
            for i,zone in ipairs(zones) do
                if not zone.mapID and zone.name==chosen.name then named=i;break end
            end
            if named then zones[named]=chosen
            else table.insert(zones,1,chosen) end
        end
        local playerZone=ns.CreatureLocations.PlayerZone(zones,playerMapID)
        chosen=chosen or playerZone or zones[1]
        -- An empty page has no minimise button. Restore the detail pane even
        -- if the previous map was partway through its resize animation.
        if not chosen and (progress>0 or goal>0) then
            progress,goal=0,0
            if frame.expanded then setExpandedLayout(false) end
            placeMap()
        end
        zoneKey=chosen and key(chosen)
        visibleKey=tostring(selected)..":"..tostring(zoneKey)..":"..mode()
        local available=drawMap(chosen and chosen.mapID)
        if not available or chosen.mapID~=displayedMapID then
            canvas.drag=nil
            positionCanvas(1,0,0)
        else
            positionCanvas(canvas.zoom,canvas.panX,canvas.panY)
        end
        displayedMapID=available and chosen.mapID or nil
        frame.map.regionHighlight:Hide()
        updatePlayer()
        local count,approx,triangles=0,0,0
        if available then count,approx,triangles=samples:Draw(chosen.data,mode()) else samples:Clear() end
        showMapState(available,chosen)
        local observations=mode()=="observations"
        local status=count..(observations and " observation" or " mapped")..(count==1 and " position" or " positions")
        if not observations then status=status.." • "..approx.." approximate" end
        frame.status:SetText(count>0 and (status..(triangles>0 and " • nearby groups shaded" or ""))
            or observations and "No mapped observations." or "No mapped kills.")
        if count>0 then frame.status:SetTextColor(1,1,1) else frame.status:SetTextColor(1,0.82,0.14) end
        if count>=3 and chosen.data and (not chosen.data.width or not chosen.data.height) then
            frame.status:SetText(status.." • map scale unavailable; dots only")
        end
        if observations then
            frame.legend:SetText("Cyan marks where you observed this creature.")
        elseif entry and (entry.kills or 0)>0 and not next(entry.killLocations or {}) then
            frame.legend:SetText("Older kills may lack coordinates. New kills appear in violet when a position is available.")
        else
            frame.legend:SetText("Violet marks credited kills. Approximate positions use your location at the time.")
        end
        frame.trackingMode.sword:SetDesaturated(observations)
        for _,disc in ipairs(frame.trackingMode.halo) do disc:SetShown(not observations) end
        frame.trackingMode.glow:SetShown(not observations)
        layoutZones(chosen,playerZone)
        frame.brightness:Display(journal:GetLocationMapBrightness())
        applyBrightness()
        if progress~=goal then placeMap() end
    end
    local function resize()
        -- Only the midpoint changes the logical layout and redraws the tiles.
        local expanded=progress>=0.5
        if expanded~=frame.expanded then
            setExpandedLayout(expanded)
            render(true)
            if progress~=goal then return end
        end
        placeMap()
    end
    local function build()
        if frame then return end
        if getContainers then area,book,lift=getContainers() end
        frame=CreateFrame("Frame","AzerothFieldbookCreatureLocations",book or area or UIParent)
        if area then frame:SetFrameLevel(area:GetFrameLevel()+1) end
        frame.expanded=false
        frame.paper=frame:CreateTexture(nil,"BACKGROUND")
        frame.paper:SetPoint("TOPLEFT",0,0)
        frame.paper:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\ParchmentBook.png")
        frame.paper:SetDesaturated(true)
        frame.map=CreateFrame("Frame",nil,frame)
        -- Keep the moving terrain above the fading list and its scrollbar.
        frame.map:SetFrameLevel(frame:GetFrameLevel()+6)
        frame.map:SetPoint("TOP",frame.paper,"TOP",0,0);frame.map:SetSize(WIDTH,HEIGHT)
        frame.map:SetClipsChildren(true)
        canvas=CreateFrame("Frame",nil,frame.map)
        canvas.zoom,canvas.panX,canvas.panY=1,0,0
        frame.map.canvas=canvas
        -- Anchor to the actual terrain but keep the bronze edge at book scale.
        frame.mapBorder=CreateFrame("Frame",nil,frame,"BackdropTemplate")
        frame.mapBorder:SetFrameLevel(frame.map:GetFrameLevel()+5)
        frame.mapBorder:SetPoint("TOPLEFT",frame.map,"TOPLEFT",-2,2)
        frame.mapBorder:SetPoint("BOTTOMRIGHT",frame.map,"BOTTOMRIGHT",2,-2)
        ns.FieldbookUI.StylePreviewBorder(frame.mapBorder)
        frame.expandButton=ns.FieldbookUI.Button(frame.map,"",0,0,28,function()
            tipLeave()
            controller:SetExpanded(goal==0,true)
        end)
        frame.expandButton:ClearAllPoints();frame.expandButton:SetPoint("TOPRIGHT",frame.map,"TOPRIGHT",-4,-4)
        frame.expandButton:SetFrameLevel(frame.map:GetFrameLevel()+9)
        local arrow=frame.expandButton:CreateTexture(nil,"OVERLAY")
        -- Spinkler's Spectacular Suite To-Do arrow, bundled with Fieldbook.
        arrow:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\MapExpandArrow.png")
        arrow:SetPoint("CENTER");arrow:SetSize(16,16)
        frame.expandButton.arrow=arrow
        if book then book.StyleSelection(frame.expandButton,nil,true) end
        frame.expandButton:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(goal==1 and "Minimise map" or "Maximise map")
            GameTooltip:Show()
        end)
        frame.expandButton:SetScript("OnLeave",tipLeave)
        local tracking=CreateFrame("Button",nil,frame.map)
        frame.trackingMode=tracking
        tracking:SetSize(28,24)
        tracking:SetPoint("RIGHT",frame.expandButton,"LEFT",-2,0)
        tracking:SetFrameLevel(frame.expandButton:GetFrameLevel())
        tracking:SetScript("OnClick",function()
            tipLeave()
            journal:SetLocationTrackingMode(mode()=="kills" and "observations" or "kills")
            render(true)
        end)
        local swordTexture="Interface\\Cursor\\Attack"
        tracking.sword=tracking:CreateTexture(nil,"ARTWORK")
        tracking.sword:SetTexture(swordTexture)
        tracking.sword:SetPoint("CENTER");tracking.sword:SetSize(22,22)
        -- Start the fade close to the blade and keep the outer discs faint.
        tracking.halo={}
        for i,alpha in ipairs({0.07,0.10,0.12,0.12,0.10,0.07,0.04,0.02}) do
            local disc=tracking:CreateTexture(nil,"BACKGROUND")
            local size=10+3*(i-1)
            disc:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\GatheringDot.png")
            disc:SetPoint("CENTER",tracking.sword,"CENTER",0,0)
            disc:SetSize(size,size)
            -- Stretch along the blade (upper left to lower right) and taper across it.
            local offset=size*0.13
            disc:SetVertexOffset(1,-offset, offset)
            disc:SetVertexOffset(2, offset, offset)
            disc:SetVertexOffset(3,-offset,-offset)
            disc:SetVertexOffset(4, offset,-offset)
            disc:SetBlendMode("ADD")
            disc:SetVertexColor(1,0.68,0.10,alpha)
            disc:Hide()
            tracking.halo[i]=disc
        end
        tracking.glow=tracking:CreateTexture(nil,"OVERLAY")
        tracking.glow:SetTexture(swordTexture)
        tracking.glow:SetAllPoints(tracking.sword)
        tracking.glow:SetBlendMode("ADD")
        tracking.glow:SetVertexColor(1,0.72,0.12,0.55)
        tracking.glow:Hide()
        tracking:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(mode()=="kills" and "Showing kill locations" or "Showing observations")
            GameTooltip:AddLine(mode()=="kills" and "Click to show observations in cyan."
                or "Click to show credited kills in violet.",1,1,1,true)
            GameTooltip:AddLine("Each creature can add one observation while out of combat. Once seen fighting, it stays excluded while remembered, even on its way home.",1,1,1,true)
            GameTooltip:AddLine("Kill locations are saved in either view. Approximate markers use your position at the time of the kill.",1,1,1,true)
            GameTooltip:Show()
        end)
        tracking:SetScript("OnLeave",tipLeave)
        tracking:SetScript("OnHide",tipLeave)
        frame.zoneButtons={}
        frame.zoneScroll=CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
        frame.zoneScroll:SetSize(190,130)
        frame.zoneBody=CreateFrame("Frame",nil,frame.zoneScroll)
        frame.zoneBody:SetSize(190,130);frame.zoneScroll:SetScrollChild(frame.zoneBody)
        frame.currentMarker=createPlayerMarker(frame.zoneBody)
        ns.AutoHideScrollBar(frame.zoneScroll,function() return frame.zoneBody:GetHeight() end)
        samples=ns.CreateCreatureLocationOverlay(canvas,releaseMap,bindGestures)
        ns.CreatureLocations.InstallMapNavigation(frame.map,function() return displayedMapID end,function(id,name)
            browsedZone={mapID=id,name=name};zoneKey=key(browsedZone);render(true)
        end,canvas)
        bindGestures(frame.map)
        frame.map:SetScript("OnMouseUp",function(_,button) releaseMap(button) end)

        frame.playerCoordinates=label(frame.mapBorder,"",0,0,250)
        frame.playerCoordinates:ClearAllPoints()
        frame.playerCoordinates:SetPoint("BOTTOMLEFT",frame.map,"BOTTOMLEFT",8,8)
        frame.playerCoordinates:SetTextColor(0.55,0.57,0.57)
        local coordinateFont,coordinateSize=frame.playerCoordinates:GetFont()
        frame.playerCoordinates:SetFont(coordinateFont,coordinateSize,"OUTLINE")
        frame.playerCoordinates:SetShadowColor(0,0,0,1);frame.playerCoordinates:SetShadowOffset(1,-1)
        frame.playerArrow=canvas:CreateTexture(nil,"OVERLAY",nil,7)
        frame.playerArrow:SetSize(PLAYER_SIZE,PLAYER_SIZE)
        frame.playerArrow:SetTexture("Interface\\Minimap\\MinimapArrow")
        frame.playerArrow:Hide()
        frame.empty=label(frame,"",0,0,WIDTH-48,"GameFontNormalLarge")
        frame.empty:SetJustifyH("CENTER")
        frame.emptyGuide=label(frame,"",0,0,WIDTH-48,"GameFontHighlight")
        frame.emptyGuide:ClearAllPoints();frame.emptyGuide:SetPoint("TOP",frame.empty,"BOTTOM",0,-14)
        frame.emptyGuide:SetJustifyH("CENTER");frame.emptyGuide:SetWordWrap(true)
        frame.status=label(frame,"",0,0,188)
        frame.status:SetWordWrap(true)
        frame.legend=label(frame,"",0,0,188)
        frame.legend:ClearAllPoints();frame.legend:SetPoint("TOPLEFT",frame.status,"BOTTOMLEFT",0,-8)
        frame.legend:SetTextColor(0.75,0.8,0.8);frame.legend:SetWordWrap(true)
        frame.brightness=ns.MapBrightness:Attach(frame,function() return journal:GetLocationMapBrightness() end,
            function(value) journal:SetLocationMapBrightness(value) end,applyBrightness)
        frame.brightnessValue=frame.brightness.valueLabel
        frame.brightness.panel:ClearAllPoints()
        frame.brightness.panel:SetPoint("TOPLEFT",area or frame,"BOTTOMLEFT",0,-4)
        frame:SetScript("OnHide",function() canvas.drag=nil;tipLeave() end)
        local elapsed,playerElapsed=0,0
        frame:SetScript("OnUpdate",function(_,dt)
            if canvas.drag then
                updatePan()
                if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then canvas.drag=nil end
            end
            if progress~=goal then
                progress=math.max(0,math.min(1,progress+(goal==1 and 1 or -1)*dt/RESIZE_SECONDS))
                resize()
            end
            elapsed=elapsed+dt;playerElapsed=playerElapsed+dt
            if elapsed>=0.5 then elapsed=0;render() end
            if playerElapsed>=0.05 then playerElapsed=0;updatePlayer() end
        end)
        frame:RegisterEvent("MAP_EXPLORATION_UPDATED")
        frame:SetScript("OnEvent",function() render(true) end)
        layoutMap()
        frame:Hide()
    end
    function controller:IsExpanded() return frame and frame.expanded or false end
    function controller:SetExpanded(expanded,animate)
        if not frame or not book then return end
        goal=expanded and 1 or 0
        if animate or progress==goal then return end
        -- Navigation and hiding the book must also cancel a partial resize.
        progress=goal
        resize()
    end
    function controller:SetCreature(id)
        if selected~=id then
            zoneKey,browsedZone=nil,nil
            if frame then
                frame.zoneScroll:SetVerticalScroll(0)
                frame.lastZoneKey=nil
            end
        end
        selected=id;render()
    end
    function controller:Refresh() render() end
    function controller:GetFrame() return frame end
    function controller:Hide()
        if frame then frame:Hide();self:SetExpanded(false) end
    end
    function controller:IsShown() return frame and frame:IsShown() or false end
    function controller:Open(id,locationMap)
        build()
        self:SetCreature(id)
        if locationMap then
            -- Keep the Atlas map even if this entry only has a zone name.
            browsedZone=locationMap;zoneKey=key(locationMap)
        end
        frame:Show();render(true)
    end
    function controller:Toggle(id) if self:IsShown() then self:Hide() else self:Open(id) end end
    return controller
end

local _,ns=...

local WIDTH,HEADER,FOOTER,ROW=244,81,58,23
-- The map viewport sits two units inside the header divider and bottom rim.
-- The visible line of the 16-unit dialog border sits four units inside its frame.
local BORDER_INSET=4
local EDGE_EXTENSION=2+BORDER_INSET
local L=ns.CreatureLocations

local function zoneList(source,filters,zone,mapID)
    if source.section=="merchants" then
        filters.zone=zone
        local matches=source.journal:List(filters,mapID)
        for i,match in ipairs(matches) do matches[i]=match.contact end
        return matches
    elseif source.section=="gathering" then
        return source.journal:List(filters.category,nil,nil,nil,mapID)
    end
    return source.journal:List(filters.category,nil,filters.pending,nil,{[zone]=true},filters.ranks,nil,mapID)
end

local function addFilters(root,source,f,apply)
    if source.section=="merchants" then
        ns.Ledger.AddDirectoryFilters(root,f,apply)
    elseif source.section=="gathering" then
        root:CreateRadio("All resources",function() return not f.category end,function() f.category=nil;apply() end)
        root:CreateRadio("Herbs",function() return f.category=="herb" end,function() f.category="herb";apply() end)
        root:CreateRadio("Minerals",function() return f.category=="mineral" end,function() f.category="mineral";apply() end)
    else
        local types=root:CreateButton("Creature type")
        types:CreateRadio("All creatures",function() return not f.category end,function() f.category=nil;apply() end)
        for _,name in ipairs(ns.BestiaryFilterTypes) do
            types:CreateRadio(name,function() return f.category==name end,function() f.category=name;apply() end)
        end
        local ranks=root:CreateButton("Ranks")
        for _,name in ipairs(ns.BestiaryFilterRanks) do
            ranks:CreateCheckbox(name,function() return f.ranks[name]==true end,function()
                f.ranks[name]=not f.ranks[name] or nil;apply()
            end)
        end
        root:CreateCheckbox("Pending",function() return f.pending end,function() f.pending=not f.pending;apply() end)
    end
end

function ns.CreateWorldMapJournalDrawer(map,journal,shortcutInset,openEntry)
    local ui,viewport=ns.FieldbookUI,map.ScrollContainer
    local view=CreateFrame("Frame","AzerothFieldbookWorldMapJournalDrawer",map)
    view:SetClampedToScreen(true)
    view:SetClampRectInsets(0,0,0,BORDER_INSET)
    view:SetClipsChildren(true)
    view:Hide()
    local panel=CreateFrame("Frame",nil,view,"BackdropTemplate")
    panel:EnableMouse(true)
    panel:SetBackdrop({edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=16})
    panel:SetBackdropBorderColor(0.86,0.72,0.48)
    local paper=panel:CreateTexture(nil,"BACKGROUND")
    paper:SetPoint("TOPLEFT",BORDER_INSET,-BORDER_INSET);paper:SetPoint("BOTTOMRIGHT",-BORDER_INSET,BORDER_INSET)
    paper:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\ParchmentBook.png")
    local parchment={texture=paper,red=0.504,green=0.504,blue=0.48888}
    local brightness,darkMode
    local function refreshPaper()
        local value,dark=journal:GetBackgroundBrightness(),journal:GetDarkMode()
        if value==brightness and dark==darkMode then return end
        brightness,darkMode=value,dark
        ui.ApplyBackgroundLayer(parchment,brightness,darkMode)
    end
    local header=panel:CreateTexture(nil,"BORDER")
    header:SetPoint("TOPLEFT",5,-5);header:SetPoint("TOPRIGHT",-5,-5);header:SetHeight(HEADER-10)
    header:SetColorTexture(0.04,0.025,0.01,0.55)
    local rule=panel:CreateTexture(nil,"ARTWORK")
    rule:SetPoint("TOPLEFT",header,"BOTTOMLEFT");rule:SetPoint("TOPRIGHT",header,"BOTTOMRIGHT");rule:SetHeight(1)
    rule:SetColorTexture(0.68,0.49,0.23)
    local title=ui.Label(panel,"",13,-9,WIDTH-26,"GameFontNormal")
    title:SetWordWrap(false)
    title:SetTextColor(1,0.82,0.35)
    local zoneLabel=ui.Label(panel,"",13,-27,180,"GameFontHighlightSmall")
    zoneLabel:SetWordWrap(false);zoneLabel:SetTextColor(1,0.92,0.75)
    local search=ui.Search(panel,18,-46,WIDTH-60,100)
    function view:ClearSearchFocus() search:ClearFocus() end
    local function ink(label)
        label:SetTextColor(0.95,0.95,0.9)
        label:SetShadowColor(0,0,0,1);label:SetShadowOffset(1,-1)
    end
    local empty=ui.Label(panel,"",14,-HEADER-5,210)
    empty:SetJustifyH("CENTER");ink(empty)
    local smallFont=ns.TextSize and ns.TextSize:Font("GameFontHighlightSmall") or "GameFontHighlightSmall"
    local status=panel:CreateFontString(nil,"OVERLAY",smallFont)
    ink(status)

    -- A selection is one creature/contact ID, or a set of resource IDs.
    -- Replace the set on changes so the pin cache can compare it by identity.
    local zone,mapID,selected,mode,manualMode,revision,playerLevel
    local source,filters,activePins
    local function updateResources(toggleID)
        local ids={}
        for id in pairs(selected or {}) do
            if source.journal:HasPositionsOnMap(id,mapID) then ids[id]=true end
        end
        if toggleID and source.journal:HasPositionsOnMap(toggleID,mapID) then ids[toggleID]=not ids[toggleID] or nil end
        selected=next(ids) and ids or nil
    end
    local function filtered()
        return filters.category or filters.pending or next(filters.ranks) or next(filters.roles)
            or filters.knowledge or filters.favourites or filters.recipes or filters.duplicates
    end
    local zoneRows,query={},""
    local list,rows,offset,pageSize={},{},0,0
    local progress=0
    local insideInset,width,height
    local canvasParent,layer,samples,drawnData,drawnMode,drawnRevision,drawnWidth,drawnHeight
    local modeButton,clearAll
    local function hideOverlay()
        if activePins then activePins:SetDrawerSelection(nil);activePins=nil end
        if drawnData then samples:Clear() end
        if layer then layer:Hide() end
        drawnData=nil
    end
    local function drawOverlay()
        if not selected then
            hideOverlay()
            local hint=source.section=="gathering" and "Select one or more resources."
                or "Left-click for locations.\nRight-click to open the entry."
            status:SetText(#list>0 and hint or "")
            return
        end
        if source.pins then
            activePins=source.pins
            local count=activePins:SetDrawerSelection(selected,mapID)
            if source.section=="gathering" then
                local total=0
                for _ in pairs(selected) do total=total+1 end
                status:SetText(total.." selected • "..count..(count==1 and " position" or " positions"))
            else
                status:SetText(count>0 and (count..(count==1 and " recorded position" or " recorded positions"))
                    or "No positions on this map.")
            end
            return
        end
        local entry=journal.entries[selected]
        if not entry then hideOverlay();return end
        local tracking=manualMode or L.DefaultTrackingMode(entry,mapID,journal:GetLocationTrackingMode())
        if tracking~=mode then
            mode=tracking
            modeButton:SetText(mode=="observations" and "Tracking: Observations" or "Tracking: Kills")
        end
        local data,sampleRevision=L.MapData(entry,mapID,mode)
        if not data or not data.points or not next(data.points) then
            hideOverlay()
            local other=L.MapData(entry,mapID,mode=="kills" and "observations" or "kills")
            if other and other.points and next(other.points) then
                status:SetText(mode=="kills" and "No kills on this map." or "No observations on this map.")
            else
                status:SetText("No positions on this map.")
            end
            return
        end
        local canvas=map:GetCanvas()
        if not canvas then hideOverlay();status:SetText("Map unavailable.");return end
        if not layer then
            layer=CreateFrame("Frame",nil,canvas)
            layer:EnableMouse(false)
            samples=ns.CreateCreatureLocationOverlay(layer)
            layer:SetScript("OnSizeChanged",function()
                if view.open and layer:IsShown() then drawOverlay() end
            end)
        end
        if canvasParent~=canvas then
            layer:Hide()
            canvasParent,drawnData=canvas,nil
            layer:SetParent(canvas);layer:ClearAllPoints();layer:SetAllPoints(canvas)
        end
        local w,h=layer:GetWidth(),layer:GetHeight()
        if w<=0 or h<=0 then hideOverlay();status:SetText("Map unavailable.");return end
        if data~=drawnData or mode~=drawnMode or sampleRevision~=drawnRevision or w~=drawnWidth or h~=drawnHeight then
            local manager=map.GetPinFrameLevelsManager and map:GetPinFrameLevelsManager()
            local level=manager and manager:GetValidFrameLevel("PIN_FRAME_LEVEL_QUEST_BLOB")
            layer:SetFrameLevel(level or canvas:GetFrameLevel()+1)
            local count=samples:Draw(data,mode)
            drawnData,drawnMode,drawnRevision,drawnWidth,drawnHeight=data,mode,sampleRevision,w,h
            status:SetText(count..(count==1 and " position" or " positions"))
        end
        layer:Show()
    end
    local function markRow(row)
        local gathering=source.section=="gathering"
        local active=selected~=nil and (row.id==selected or (gathering and selected[row.id]==true))
        row:SetSelected(active)
        row.check:SetShown(gathering and active)
        if active then row.text:SetTextColor(1,0.82,0.14) else ink(row.text) end
    end
    local function updateSelection()
        local tracking=selected~=nil and source.section=="bestiary"
        local gathering=source.section=="gathering"
        local bottom=(tracking or gathering) and 36 or 12
        if selected then ink(status) else status:SetTextColor(0.6,0.6,0.6) end
        status:ClearAllPoints()
        status:SetPoint("BOTTOMLEFT",8,bottom);status:SetPoint("BOTTOMRIGHT",-8,bottom)
        modeButton:SetShown(tracking)
        clearAll:SetShown(gathering)
        clearAll:SetEnabled(gathering and selected~=nil)
        for _,row in ipairs(rows) do markRow(row) end
        drawOverlay()
    end
    modeButton=ui.Button(panel,"",0,0,190,function()
        if not view.open or not selected then return end
        search:ClearFocus()
        manualMode=mode=="observations" and "kills" or "observations"
        updateSelection()
    end)
    modeButton:ClearAllPoints();modeButton:SetPoint("BOTTOM",0,8)
    clearAll=ui.Button(panel,"Clear All",0,0,190,function()
        if not view.open or source.section~="gathering" or not selected then return end
        search:ClearFocus()
        selected=nil
        updateSelection()
    end)
    clearAll:ClearAllPoints();clearAll:SetPoint("BOTTOM",0,8)
    local function hideTip(owner)
        if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    end
    modeButton:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText("Location tracking")
        GameTooltip:AddLine("Cyan shows where you observed the creature. Violet shows recorded kills. Click to switch.",1,1,1,true)
        GameTooltip:Show()
    end)
    modeButton:SetScript("OnLeave",hideTip);modeButton:SetScript("OnHide",hideTip)

    local bar=CreateFrame("Slider",nil,panel,"UIPanelScrollBarTemplate")
    bar:SetPoint("TOPRIGHT",-11,-HEADER-16);bar:SetPoint("BOTTOMRIGHT",-11,FOOTER+16)
    bar:SetWidth(14);bar:SetValueStep(1);bar:SetObeyStepOnDrag(true)
    ns.StyleScrollBarTrack(bar,0.4)
    local syncingBar=false
    local function rowInset(row,item)
        local creature=source.section=="bestiary"
        if source.section=="gathering" then row.selected:SetColorTexture(0.43,0.24,0.025,0.91)
        else row.selected:SetColorTexture(0.15,0.08,0.025,0.86) end
        row.levels:SetShown(creature);row.icon:SetShown(not creature)
        local critter=creature and item.category=="Critter"
        row.critterIcon:SetShown(critter)
        if creature then
            local known=item.levelMin or item.skull
            row.levels:SetText(known and ns.BestiaryLevelRangeText(item) or "?")
            local levelWidth=item.levelMin and math.ceil(row.levels:GetStringWidth()) or 18
            local inset=row:LayoutCreatureIcons(item.id,5+levelWidth+6)
            if critter then
                row.critterIcon:SetPoint("RIGHT",row,"RIGHT",-inset,0)
                inset=inset+19
            end
            return inset
        end
        row.rankIcon:Hide();row.factionIcon:Hide()
        if source.section=="merchants" then
            row.icon:SetTexture(ns.Ledger.ContactIcon(source.journal,item))
        else
            row.icon:SetTexture(ns.GatheringResourceIcon(item))
            return 45
        end
        return 26
    end
    local function showRows()
        local limit=math.max(0,#list-pageSize)
        offset=math.max(0,math.min(offset,limit))
        syncingBar=true
        bar:SetMinMaxValues(0,limit);bar:SetValue(offset);bar:SetShown(limit>0)
        syncingBar=false
        for i,row in ipairs(rows) do
            local item=i<=pageSize and list[offset+i]
            if row.id~=(item and item.id or nil) then hideTip(row) end
            row.id=item and item.id or nil
            row:SetShown(row.id~=nil)
            if item then
                row.text:SetText(source.section=="merchants" and ns.Ledger.Safe(item.name) or item.name)
                local rowWidth=width-(limit>0 and 40 or 20)
                row:SetWidth(rowWidth)
                row.text:SetWidth(math.max(1,rowWidth-7-rowInset(row,item)))
                markRow(row)
            end
        end
        empty:SetShown(#list==0)
        if #list==0 then
            local prefix="No "..source.plural
            if #zoneRows>0 then empty:SetText(prefix.." match this search.")
            elseif filtered() then empty:SetText(prefix.." match these filters.")
            elseif source.section=="gathering" then empty:SetText("No gathering positions recorded on this map.")
            else empty:SetText(prefix.." recorded in "..zone..".") end
        end
    end
    bar:SetScript("OnValueChanged",function(_,value)
        local nextOffset=math.floor(value+0.5)
        if view.open and not syncingBar and nextOffset~=offset then offset=nextOffset;showRows() end
    end)
    local function wheel(_,delta)
        if view.open then offset=offset-delta*3;showRows() end
    end
    panel:EnableMouseWheel(true);panel:SetScript("OnMouseWheel",wheel)
    local function addRow(i)
        local row=CreateFrame("Button",nil,panel,"BackdropTemplate")
        row:SetPoint("TOPLEFT",10,-HEADER-(i-1)*ROW);row:SetHeight(ROW-1)
        ui.StyleMenuRow(row)
        ns.AddBestiaryRowIcons(row,journal)
        row.critterIcon=row:CreateTexture(nil,"OVERLAY")
        row.critterIcon:SetSize(16,16)
        row.critterIcon:SetTexture("Interface\\PetBattles\\PetIcon-Critter")
        -- The Pet Journal uses this mirrored subregion of the family texture.
        row.critterIcon:SetTexCoord(0.796875,0.4921875,0.50390625,0.65625)
        row.icon=row:CreateTexture(nil,"OVERLAY")
        row.icon:SetSize(16,16);row.icon:SetPoint("RIGHT",-5,0)
        row.check=row:CreateTexture(nil,"OVERLAY")
        row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        row.check:SetSize(19,19);row.check:SetPoint("RIGHT",row.icon,"LEFT",-2,0)
        row.text=row:CreateFontString(nil,"OVERLAY",smallFont)
        row.text:SetPoint("LEFT",7,0)
        row.text:SetJustifyH("LEFT");row.text:SetWordWrap(false);ink(row.text)
        row.levels=row:CreateFontString(nil,"OVERLAY",smallFont)
        row.levels:SetPoint("RIGHT",-5,0)
        row.levels:SetJustifyH("RIGHT");row.levels:SetWordWrap(false);ink(row.levels)
        row:EnableMouseWheel(true);row:SetScript("OnMouseWheel",wheel)
        row:RegisterForClicks("LeftButtonUp","RightButtonUp")
        row:SetScript("OnClick",function(self,button)
            if not view.open or not self.id then return end
            search:ClearFocus()
            if button=="RightButton" then
                hideTip(self)
                openEntry(source,self.id)
                return
            end
            if source.section=="gathering" then updateResources(self.id)
            else selected=self.id~=selected and self.id or nil end
            manualMode=nil
            updateSelection()
        end)
        row:SetScript("OnEnter",function(self)
            local contact=source.section=="merchants" and source.journal:Get(self.id)
            if contact or self.text:IsTruncated() then
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(self.text:GetText())
                if contact then
                    local roles=source.journal:RoleText(contact)
                    if roles~="" then GameTooltip:AddLine(ns.Ledger.Safe(roles),1,1,1,true) end
                end
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave",hideTip);row:SetScript("OnHide",hideTip)
        rows[i]=row
    end
    -- Only search the current list by name. The full journals also search
    -- locations, loot and offerings and would rescan every zone on each key.
    local function searchNames()
        list=zoneRows
        if query~="" then
            list={}
            for _,item in ipairs(zoneRows) do
                if item.name:lower():find(query,1,true) then list[#list+1]=item end
            end
        end
        -- Gathering filters narrow the list without dropping other tracked nodes.
        if selected and source.section~="gathering" then
            local found=false
            for _,item in ipairs(list) do if item.id==selected then found=true;break end end
            if not found then selected,manualMode=nil,nil end
        end
        showRows();updateSelection()
    end
    local function rebuild()
        zoneRows=zoneList(source,filters,zone,mapID)
        if selected and source.section=="gathering" and revision~=source.journal.revision then updateResources() end
        revision=source.journal.revision
        searchNames()
    end
    search:HookScript("OnTextChanged",function(self)
        local text=self:GetText():lower():match("^%s*(.-)%s*$")
        if text==query then return end
        query,offset=text,0
        if not view.open then return end
        if revision~=source.journal.revision then rebuild() else searchNames() end
    end)
    local filter
    local function applyFilters()
        offset=0
        if filtered() then filter:LockHighlight() else filter:UnlockHighlight() end
        if view.open then rebuild() end
    end
    filter=ui.FilterButton(panel,0,0,function(owner)
        if not view.open then return end
        search:ClearFocus()
        MenuUtil.CreateContextMenu(owner,function(_,root)
            addFilters(root,source,filters,applyFilters)
            root:CreateDivider()
            root:CreateButton("Reset filters",filter.ResetFilters)
        end)
    end)
    filter:ClearAllPoints();filter:SetPoint("TOPRIGHT",-12,-46)
    filter.ResetFilters=function()
        for key in pairs(filters) do filters[key]=nil end
        filters.ranks,filters.roles,query={},{},""
        search:ClearFocus();search:SetText("")
        applyFilters()
    end
    filter:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Filter "..source.plural)
        GameTooltip:AddLine("Right-click to reset filters.",1,1,1);GameTooltip:Show()
    end)
    filter:SetScript("OnLeave",hideTip);filter:SetScript("OnHide",hideTip)

    local function slide()
        local eased=progress*progress*(3-2*progress)
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT",view,"TOPLEFT",(insideInset and -1 or 1)*width*(1-eased),0)
    end
    local function layout()
        local ratio=viewport:GetEffectiveScale()/map:GetEffectiveScale()
        -- Keep the map shortcuts accessible when the left screen margin is
        -- too narrow to fit the drawer, including on a maximized map.
        local left=map:GetLeft() or 0
        local inset=left<200 and shortcutInset*ratio or nil
        local available=inset and math.max(144,math.floor(viewport:GetWidth()*ratio*0.52)) or math.floor(left)
        local w=math.min(WIDTH,available)
        local h=math.max(HEADER+FOOTER+ROW,viewport:GetHeight()*ratio+2*EDGE_EXTENSION)
        if inset==insideInset and w==width and h==height then return end
        insideInset,width,height=inset,w,h
        view:ClearAllPoints()
        if insideInset then
            -- Inside the viewport the list has to clear the map's geographic pins.
            local manager=map.GetPinFrameLevelsManager and map:GetPinFrameLevelsManager()
            local top=manager and manager:GetValidFrameLevel("PIN_FRAME_LEVEL_TOPMOST")
            view:SetFrameStrata(viewport:GetFrameStrata() or "MEDIUM")
            view:SetFrameLevel((top or viewport:GetFrameLevel())+1)
            view:SetPoint("TOPLEFT",viewport,"TOPLEFT",insideInset,EDGE_EXTENSION)
        else
            -- Slide behind the map and its portrait, above the fullscreen blackout.
            view:SetFrameStrata("LOW")
            view:SetFrameLevel((map.BlackoutFrame or map):GetFrameLevel()+1)
            view:SetPoint("TOPRIGHT",viewport,"TOPLEFT",0,EDGE_EXTENSION)
        end
        view:SetSize(w,h);panel:SetSize(w,h)
        search:SetWidth(w-60);search.placeholder:SetWidth(w-82)
        title:SetWidth(w-26);zoneLabel:SetWidth(w-26);empty:SetWidth(w-28)
        modeButton:SetWidth(w-24);clearAll:SetWidth(w-24)
        pageSize=math.max(1,math.floor((h-HEADER-FOOTER)/ROW))
        for i=#rows+1,pageSize do addRow(i) end
        slide()
        return true
    end
    function view:Refresh(id,name)
        if not self.open then return end
        refreshPaper()
        local resized=layout()
        local currentLevel=source.section=="bestiary" and ns.BestiaryPlayerLevel()
        local levelChanged=currentLevel~=playerLevel
        playerLevel=currentLevel
        if id~=mapID or name~=zone then
            hideOverlay()
            mapID,zone,selected,manualMode,offset=id,name,nil,nil,0
            zoneLabel:SetText(zone)
            rebuild()
        elseif revision~=source.journal.revision then rebuild()
        else
            if resized or levelChanged then showRows() end
            if selected then drawOverlay() end
        end
    end
    function view:Open(shortcut,id,name)
        if self.open or self.suspended then progress=1 end
        if source~=shortcut then
            -- One frame and row pool, with independent search and filters per journal.
            self.open=false
            hideOverlay()
            if source then source.search=search:GetText() end
            source,self.shortcut=shortcut,shortcut
            source.filters=source.filters or {roles={},ranks={}}
            filters=source.filters
            mapID,zone,selected,manualMode=nil,nil,nil,nil
            title:SetText(source.title)
            search:ClearFocus();search:SetText(source.search or "")
            applyFilters()
        end
        self.open,self.suspended=true,false
        self:Refresh(id,name)
        slide()
        self:Show()
    end
    -- Hiding the map releases its visuals and keyboard focus. Refresh checks
    -- the zone and journal again before restoring the selection on return.
    function view:Suspend()
        if self.open then
            self.open,self.suspended=false,true
            search:ClearFocus()
            hideOverlay()
        end
        progress=0
        self:Hide()
    end
    function view:Close(immediate)
        self.open,self.suspended=false,false
        search:ClearFocus()
        selected,manualMode,mapID,zone=nil,nil,nil,nil
        hideOverlay()
        modeButton:Hide();clearAll:Hide();status:SetText("")
        for _,row in ipairs(rows) do markRow(row) end
        if immediate then progress=0;self:Hide() end
    end
    view:SetScript("OnUpdate",function(self,elapsed)
        local target=self.open and 1 or 0
        if progress~=target then
            progress=math.max(0,math.min(1,progress+(self.open and 1 or -1)*elapsed/0.18))
            slide()
        end
        if not self.open and progress==0 then self:Hide() end
    end)
    return view
end

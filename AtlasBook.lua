local _, ns = ...
local function textFont(base) return ns.TextSize and ns.TextSize:Font(base) or base end
local A,U=ns.Atlas,ns.AtlasUI
local ROW_HEIGHT,LIST_HEIGHT=38,462
local VISIBLE_ROWS=math.ceil(LIST_HEIGHT/ROW_HEIGHT)+1
local TABS={
    {"notes","Field notes",100},{"access","Access & interior",138},{"route","Route stops",100},
    {"connections","Connections",109},{"linked","Linked notes",104},
}
local function formatPointCount(value)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(value) or tostring(value)
end
local function categoryInfo(id) return A.category[id] or ns.AtlasEntrances.Category(id) end
local function announce(shell,events,name,position,zone,details)
    name=name:gsub("[\r\n]+"," ")
    zone=A.Text(zone,160) and zone or ("Map "..position.mapID)
    zone=A.Safe(zone):gsub("[\r\n]+"," ")
    local message="|cffffd100[Recorded]|r |cff80d0ff"..shell.sections.atlas.definition.title..":|r |cffffffff"..A.AutomaticLabel(name,true).."|r |cff999999("..zone..
        string.format(" • %.1f, %.1f)|r",position.x/100,position.y/100)
    if events and events.RecordEvent then
        details.kind,details.mapID,details.automatic="atlas-recorded",position.mapID,true
        events:RecordEvent(message,details)
    end
    if DEFAULT_CHAT_FRAME and (details.entranceID or not events or not events.GetCreatureAnnouncement or events:GetCreatureAnnouncement()) then
        DEFAULT_CHAT_FRAME:AddMessage("|cff80d0ffAFB:|r "..message)
    end
end
function ns.CreateAtlasBook(journal,shell,adapters,eventJournal)
    local c={journal=journal,shell=shell,adapters=adapters,pages={}}
    local storageElapsed=30
    local entries=ns.AtlasEntrances and ns.AtlasEntrances.View(journal) or journal
    entries.borderlessPins=true -- The icon artwork retains its own bevel.
    c.entries=entries
    ns.AtlasOptions={
        GetLegacy=function() return journal.state.subzoneFillMethod=='convex' end,
        Writable=function() return not journal.readOnly end,
        GetLoginCleanup=function() return journal.state.checkPointsOnLogin~=false end,
        SetLoginCleanup=function(on)
            if not journal.readOnly then journal.state.checkPointsOnLogin=on end
        end,
        SetLegacy=function(on)
            if journal.readOnly then return end
            journal.state.subzoneFillMethod=on and 'convex' or 'traced'
            if c.main then c:Refresh() end
            c.worldSubzones:Refresh()
        end,
    }
    c.worldSubzones=ns.AtlasSubzones.CreateWorldOverlay(journal)
    c.subzoneObserver=ns.AtlasSubzones.Track(journal,function()
        if c.main and c.main.map:IsVisible() then c.main.map:RenderSubzones() end
        c.worldSubzones:Refresh()
    end)
    -- Observe the player's zone even while browsing a different map.
    local function showWeatherRange(hover)
        if not GameTooltip then return end
        GameTooltip:SetOwner(hover,"ANCHOR_CURSOR")
        GameTooltip:SetText("Observed weather intensity")
        local found=false
        for kind=1,3 do
            local low,high=journal:WeatherRange(c.main.map.displayedMapID,kind)
            if low then
                GameTooltip:AddLine(string.format("|cffffd100%s|r    Min %d%%    Max %d%%",A.weatherTypes[kind],low,high),1,1,1)
                found=true
            end
        end
        if not found then GameTooltip:AddLine("No intensity readings for this zone yet.",1,1,1) end
        GameTooltip:Show()
    end
    local function hideWeatherRange(hover)
        if GameTooltip and GameTooltip:IsOwned(hover) then GameTooltip:Hide() end
    end
    c.weatherObserver=CreateFrame("Frame")
    c.weatherObserver:SetScript("OnEvent",function(_,event,initialLogin)
        journal:ObserveWeather()
        if c.main then c.main.map:UpdateWeather() end
        local hover=c.main and c.main.weatherHover
        if hover and GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(hover) then
            showWeatherRange(hover)
        end
        if event=="PLAYER_ENTERING_WORLD" and initialLogin==true then c:CheckPointsOnLogin() end
    end)
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","ZONE_CHANGED","WEATHER_CHANGED"}) do
        pcall(c.weatherObserver.RegisterEvent,c.weatherObserver,event)
    end
    journal:ObserveWeather()
    local state=journal.state
    local function mapName(id)
        local info=A.Read(C_Map and C_Map.GetMapInfo,id)
        local name=type(info)=="table" and info.name
        if not A.Text(name,160) then name=state.mapID==id and state.zone end
        if not A.Text(name,160) then name="Map "..id end
        return A.Safe(name)
    end
    local function milestoneText(id)
        return mapName(id).." has reached 1,024 interior survey points. Recording continues. Consider running Clean Redundant Points."
    end
    local function showMilestone(id)
        local m=c.main
        local notices=journal.saved.interiorPointNotices
        if journal.readOnly or not id or not m or not m.milestoneNotice or not m.mapArea:IsVisible()
            or state.mapID~=id or type(notices)~="table" or notices[id]~="pending" then return end
        m.milestoneNotice:SetText(milestoneText(id));m.milestoneNotice:Show()
        c:SizeMapInfo()
        m.milestoneMap=id
        notices[id]="shown"
    end
    journal.subzones.onInteriorMilestone=function(id)
        showMilestone(id)
        if eventJournal and eventJournal:GetCreatureAnnouncement() and DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cff80d0ffAFB: Traveller's Atlas:|r "..milestoneText(id))
        end
    end
    local function cleanupChat(text)
        if DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cff80d0ffAFB:|r |cff80d0ff"..shell.sections.atlas.definition.title..":|r "..text)
        end
    end
    -- A nil map ID selects all saved zones. Login cleanup can run before the
    -- player has opened the Atlas, or while they open it partway through a run.
    local function startCleanup(id)
        if ns.InitializationBlocked or journal.readOnly or journal.subzones.cleaning then return end
        local results={}
        local function progress(message,panelOnly)
            if not id and message:find('Removed %d+ of %d+ interior points') then results[#results+1]=message end
            if c.main then c:Message(message) end
            if not panelOnly then cleanupChat(message) end
        end
        local function done(count,message,_,incomplete,increases)
            local summary=message
            if increases and #increases>0 then
                local lines={message}
                for _,zone in ipairs(increases) do
                    lines[#lines+1]=string.format("%s — cleanup threshold raised from %s to %s because %s automatic survey points remained.",
                        mapName(zone.mapID),formatPointCount(zone.previous),formatPointCount(zone.threshold),formatPointCount(zone.retained))
                end
                summary=table.concat(lines,"\n")
            end
            c.lastCleanup=summary
            if #results>0 then c.lastCleanup=summary..'\n\n'..table.concat(results,'\n\n') end
            storageElapsed=30
            local status="|cff55ff88[Cleanup complete]|r "
            if count==nil or incomplete then status="|cffffb347[Cleanup incomplete]|r " end
            cleanupChat(status..(id and mapName(id).." — " or "")..summary)
            if c.main then
                c.main.cleanPoints:SetEnabled(not journal.readOnly)
                if c.main:IsVisible() then c:Refresh() end
                c:Message(message)
            end
        end
        local started
        if id then started=ns.AtlasSubzones.CleanInterior(journal,id,done,progress)
        else started=ns.AtlasSubzones.CleanAllInterior(journal,done,progress) end
        if started and c.main then
            c.main.cleanPoints:SetEnabled(false)
            c.main.milestoneNotice:Hide();c.main.milestoneMap=nil
        end
    end
    local function cleanupAvailable()
        return not ns.InitializationBlocked and not journal.readOnly
            and shell:IsSectionEnabled("atlas") and not journal.subzones.cleaning
    end
    local function loginCheckEnabled()
        return cleanupAvailable() and ns.AtlasOptions.GetLoginCleanup()
    end
    local checkedLogin=false
    function c:CheckPointsOnLogin()
        if checkedLogin or not loginCheckEnabled() or not StaticPopupDialogs or not StaticPopup_Show then return end
        checkedLogin=true
        ns.AtlasSubzones.FindLoginCleanupZone(journal,function(id,threshold,count)
            if not loginCheckEnabled() then return end
            local choice="AZEROTHFIELDBOOK_ATLAS_CLEANUP_CHOICE"
            local confirm="AZEROTHFIELDBOOK_ATLAS_CLEANUP_CONFIRM"
            local heading="|cffffd100Azeroth Fieldbook|r\n\n"
            local function confirmScope(mapID)
                if cleanupAvailable() then
                    StaticPopup_Show(confirm,mapID and mapName(mapID) or "all saved zones",nil,mapID)
                end
            end
            StaticPopupDialogs[choice]={
                text=heading.."%s has %s. Cleaning redundant points can reduce map processing while preserving surveyed borders.\n\nTurn reminders back on in Options > Journals > Traveller’s Atlas > Check zone points on login.",
                button1="This zone",button2=CANCEL or "Cancel",button3="All zones",
                OnAccept=function() confirmScope(id) end,
                OnAlt=function() confirmScope(nil) end,
                timeout=0,whileDead=true,hideOnEscape=true,
            }
            StaticPopupDialogs[confirm]={
                text=heading.."Clean redundant points in %s? Please stay still until Traveller’s Atlas reports completion in chat.",
                button1="Start cleanup",button2=CANCEL or "Cancel",
                OnAccept=function(_,mapID) if cleanupAvailable() then startCleanup(mapID) end end,
                timeout=0,whileDead=true,hideOnEscape=true,
            }
            local counts=formatPointCount(count).." automatic survey points (cleanup threshold "..formatPointCount(threshold)..")"
            local reminderRow=CreateFrame("Frame",nil,UIParent)
            reminderRow:Hide();reminderRow:SetSize(180,24)
            local optOut=U.Check(reminderRow,"Do not notify me again",0,0,154,function(checked)
                if ns.InitializationBlocked or journal.readOnly then return end
                ns.AtlasOptions.SetLoginCleanup(not checked)
                if shell.options then shell.options:Refresh("atlasLoginCleanup") end
            end)
            optOut:SetChecked(false)
            optOut:SetHitRectInsets(0,-156,0,0)
            StaticPopup_Show(choice,mapName(id),counts,nil,reminderRow)
        end)
    end
    function c:ListRows()
        local rows={}
        for _,entry in ipairs(entries:List(state.query,state.mapID,state.all)) do
            if (not state.listCategory or entry.category==state.listCategory)
                and (not state.listOrigin or (state.listOrigin=="automatic" and A.IsAutomatic(entry))
                    or (state.listOrigin=="deliberate" and not A.IsAutomatic(entry))) then rows[#rows+1]=entry end
        end
        local sort=state.listSort or "name"
        table.sort(rows,function(a,b)
            if sort=="newest" or sort=="oldest" then
                local av,bv=a.created or 0,b.created or 0
                if av~=bv then if sort=="newest" then return av>bv else return av<bv end end
            elseif sort=="zone" and a.zone~=b.zone then return a.zone:lower()<b.zone:lower() end
            if a.name:lower()~=b.name:lower() then return a.name:lower()<b.name:lower() end
            return a.id<b.id
        end)
        return rows
    end
    function c:SetListFilter(category,origin)
        state.listCategory=category;state.listOrigin=origin;state.indexScroll=0;self:Refresh()
    end
    function c:SetListSort(sort)
        state.listSort=sort;state.indexScroll=0;self:Refresh()
    end
    state.query=type(state.query)=="string" and state.query or ""
    state.offset=A.Integer(state.offset,0,5000) and state.offset or 0
    state.indexScroll=A.Number(state.indexScroll,0,1000000) and state.indexScroll or state.offset*ROW_HEIGHT
    state.all=state.all~=false
    function c:Show(page)
        for _,v in pairs(self.pages) do v:Hide() end
        self.activePage=page or self.main;self.activePage:Show()
        if ns.WindowFocus then ns.WindowFocus:Register(shell:GetFrame()) end
        if GameTooltip then GameTooltip:Hide() end
    end
    function c:Message(text) self.main.message:SetText(A.Safe(text or "")) end
    function c:SetZone(mapID,zone)
        state.mapID,state.zone=mapID,zone or "Unknown zone";state.offset=0;state.indexScroll=0
        if self.main then self.main.map:Invalidate() end
        self:Refresh()
    end
    function c:Select(id)
        local e=entries:Get(id);if not e then return end
        state.selected=id
        local target=e
        if e.category=="route" then
            for _,s in ipairs(e.stops) do local p=journal:ResolveStop(s);if p.mapID then target=p;break end end
            if journal:InZone(e,state.mapID) then target={mapID=state.mapID,zone=state.zone} end
        end
        if target.mapID and target.mapID~=state.mapID then
            state.mapID,state.zone,state.continent=target.mapID,target.zone,nil
        end
        if not target.mapID and not journal:InZone(e,state.mapID) then
            state.all=true;self:Message("Showing all recorded zones for this unpositioned discovery.")
        end
        -- Pins may select entries outside the current search. Make that clear
        -- and clear only the index query so selection can be seen in both views.
        local rows=self:ListRows();local found
        for i,r in ipairs(rows) do if r.id==id then found=i;break end end
        if not found then
            if state.query~="" then self:Message("Index search cleared to show the selected discovery.") end
            state.query="";self.main.search:SetText("")
            rows=entries:List("",state.mapID,state.all)
            for i,r in ipairs(rows) do if r.id==id then found=i;break end end
        end
        if found then
            local top=(found-1)*ROW_HEIGHT;local scroll=state.indexScroll
            if top<scroll then state.indexScroll=top
            elseif top+ROW_HEIGHT>scroll+LIST_HEIGHT then state.indexScroll=top+ROW_HEIGHT-LIST_HEIGHT end
        end
        self.main.details:SetVerticalScroll(0);self:Refresh()
        self.main.map:CenterOnEntry(id)
    end
    function c:Picker(config)
        local p=self.pages.picker
        if not p then
            p=U.Panel(self.frame,shell,"",function() p.config.back() end);self.pages.picker=p
            p.search=U.Search(p,27,-75,620,200);p.rows={}
            p.extra=U.Button(p,"",674,-74,183,function() if p.config.extra then p.config.extra() end end)
            for i=1,10 do
                local row=U.Button(p,"",24,-115-(i-1)*43,705,function(self)
                    if self.data then p.config.pick(self.data);p:Render() end
                end)
                row:SetHeight(38);row:SetNormalFontObject(textFont("GameFontHighlightSmall"))
                row.typeCheck=row:CreateTexture(nil,"OVERLAY")
                row.typeCheck:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
                row.typeCheck:SetSize(18,18);row.typeCheck:SetPoint("LEFT",12,0);row.typeCheck:Hide()
                row.secondary=U.Button(p,"Open",738,-121-(i-1)*43,112,function()
                    if row.data and p.config.secondary then p.config.secondary(row.data) end
                end)
                p.rows[i]=row
            end
            p.previous=U.Button(p,"Previous",24,-556,110,function() p.offset=math.max(0,p.offset-10);p:Render() end)
            p.next=U.Button(p,"Next",144,-556,110,function() p.offset=p.offset+10;p:Render() end)
            p.count=U.Label(p,"",275,-562,570,"GameFontHighlightSmall")
            function p:Render()
                local rows=self.config.rows(self.search:GetText());self.data=rows
                self.offset=math.max(0,math.min(self.offset,math.floor(math.max(0,#rows-1)/10)*10))
                for i,row in ipairs(self.rows) do
                    local data=rows[self.offset+i];row.data=data;row:SetShown(data~=nil)
                    row.typeCheck:SetShown(data~=nil and data.typeSelected==true)
                    row.secondary:SetShown(data~=nil and self.config.secondary~=nil)
                    if data then
                        row:SetText(A.Safe((data.checked and "[Linked] " or "")..data.name..(data.detail and "\n"..data.detail or "")))
                        row:SetWidth(self.config.secondary and 705 or 826)
                        row.secondary:SetText(self.config.secondaryLabel or "Open")
                        if data.typeSelected then U.TypeCheck(row.typeCheck,data.typeKind) end
                    end
                end
                self.previous:SetEnabled(self.offset>0);self.next:SetEnabled(self.offset+10<#rows)
                self.count:SetText(#rows==0 and (self.config.empty or "No matching entries.") or (self.offset+1).."–"..math.min(self.offset+10,#rows).." of "..#rows)
            end
            p.search:HookScript("OnTextChanged",function() if p.config then p.offset=0;p:Render() end end)
        end
        p.config=config;p.offset=0;p.title:SetText(config.title);p.search:SetText("")
        p.extra:SetText(config.extraLabel or "");p.extra:SetShown(config.extra~=nil)
        p.message:SetText(config.hint or "");p:Render();self:Show(p)
        return p
    end
    function c:PickZone(callback,back,continent)
        local maps=A.MapCatalog(entries)
        self:Picker({title="Choose a zone",back=back,rows=function(query)
            local rows={}
            for _,z in ipairs(maps) do
                if (not continent or z.continent==continent) and (z.zone.." "..z.continent):lower():find(query:lower(),1,true) then
                    rows[#rows+1]={name=z.zone,detail=z.continent.." • Map "..z.mapID,zone=z}
                end
            end
            return rows
        end,pick=function(r) callback(r.zone) end,empty="No maps available. Use Current Zone or enter a map ID in a record."})
    end
    function c:Refresh()
        if not self.main then return end
        local m=self.main
        local rows=self:ListRows()
        local scroll=math.max(0,math.min(state.indexScroll,math.max(0,#rows*ROW_HEIGHT-LIST_HEIGHT)))
        state.indexScroll=scroll
        m.updatingList=true;m.listBody:SetHeight(math.max(LIST_HEIGHT,#rows*ROW_HEIGHT))
        m.list:SetVerticalScroll(scroll);m.list:UpdateScrollChildRect();m.list:RefreshScrollBar();m.updatingList=nil
        local first=math.floor(scroll/ROW_HEIGHT)
        if m.automaticMapping then m.automaticMapping:SetChecked(state.automaticMapping~=false) end
        if m.autoEntrances then
            m.autoEntrances:SetChecked(state.autoEntrances==true)
        end
        m.scope:SetSelected(not state.all)
        if m.listFilter then m.listFilter:SetSelected(state.listCategory~=nil or state.listOrigin~=nil) end
        if m.milestoneMap and m.milestoneMap~=state.mapID then
            m.milestoneNotice:Hide();m.milestoneMap=nil
        end
        showMilestone(state.mapID)
        if state.mapID and m:IsVisible() and journal.subzones.store[state.mapID] and not journal.subzones.index[state.mapID] then
            journal.subzones:Index(state.mapID,true)
        end
        m.zone:SetText(state.zone and state.zone~="" and state.zone or "Choose zone")
        for i,row in ipairs(m.rows) do
            local data=rows[first+i];row:SetShown(data~=nil)
            row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(first+i-1)*ROW_HEIGHT)
            if data then
                row:SetEntryTitle(data.id,A.AutomaticLabel(data.name,A.IsAutomatic(data)))
                local zone=data.zone~="" and data.zone or "Unpositioned / unknown zone"
                if data.leyLine and A.Position(data) then zone=string.format("%.1f, %.1f • %s",data.x/100,data.y/100,zone) end
                row.zone:SetText(A.Safe(zone))
                row.icon:SetTexture(A.MapIcon(data.mapIcon) or categoryInfo(data.category).icon)
                row:SetSelected(data.id==state.selected)
            else row:SetEntryTitle(nil,"") end
        end
        m.empty:SetShown(#rows==0)
        m.empty:SetText((next(journal.records) or (journal.entrances and next(journal.entrances.records))) and "No matching discoveries.\nTry all zones or clear your search." or "Your atlas starts empty.\n\nChoose Add Discovery to record a place at your current position, or enable entrance discovery as you explore.")
        m.count:SetCounts(#entries:List("",nil,true),#rows)
        m.subzones:SetChecked(state.showSubzones==true)
        m.subzoneLabels:SetChecked(state.showSubzoneLabels==true)
        m.subzonePoints:SetChecked(state.showSubzonePoints==true)
        c.worldSubzones:Refresh()
        m.hideZoneAreas:SetChecked(state.hideZoneNameSubzones==true)
        m.labelSize:Display(A.Integer(state.subzoneLabelSize,2,24) and state.subzoneLabelSize or ns.AtlasSubzones.DEFAULT_LABEL_SIZE)
        local e=self:RenderMap()
        m.reveal:SetShown(e~=nil and not entries:Layer(e.category))
        m.edit:SetEnabled(e~=nil)
        m.deleteButton:SetEnabled(e~=nil and not journal.readOnly and not (e.entrance and journal.entrances.readOnly))
        self:UpdatePositionButton()
    end
    function c:RenderMap()
        local m=self.main
        m.mapCaption=m.map:Render(state.mapID,state.selected)
        m.map.empty:SetWidth(m.map:GetWidth()-24)
        local e=entries:Get(state.selected)
        self:RefreshDetails(e)
        return e
    end
    function c:SelectTab(key)
        local tab=self.main.detailButtons[key]
        if tab and tab:IsEnabled() then self:RefreshDetails(entries:Get(state.selected),key) end
    end
    function c:RefreshDetails(e,requested)
        local m=self.main
        local tabs=m.detailButtons
        local deliberate=e~=nil and not e.entrance
        tabs.access:SetEnabled(e~=nil)
        tabs.route:SetEnabled(deliberate and e.category=="route")
        tabs.connections:SetEnabled(deliberate)
        tabs.linked:SetEnabled(deliberate)

        local id=e and e.id
        if id~=m.readerID then
            m.readerID,m.detailTab,m.tabScroll=id,nil,{}
        elseif m.detailTab then
            m.tabScroll[m.detailTab]=m.details:GetVerticalScroll()
        end
        local tab=requested or m.detailTab or "notes"
        if not tabs[tab]:IsEnabled() then tab="notes" end
        m.detailTab=tab
        for key,button in pairs(tabs) do button:SetSelected(key==tab) end
        for key,button in pairs(m.detailActions) do
            button:SetEnabled(tabs[key]:IsEnabled());button:SetShown(key==tab)
        end

        local lines={}
        local function line(text,colour)
            lines[#lines+1]=U.DetailPaint(text,colour or "c5cdcf")
        end
        local function field(label,value)
            lines[#lines+1]=U.DetailPaint(label..": ","74c7d5")..U.DetailPaint(value,"c5cdcf")
        end
        if m.mapCaption~="" and (tab=="notes" or tab=="route") then line(m.mapCaption,"cfad64") end
        if not e then
            line("Select a discovery to read your field notes.")
            line("Record entrances deliberately. An interior position is not an outdoor entrance.")
        elseif tab=="notes" then
            line(e.name.." — "..categoryInfo(e.category).label,"ffd100")
            line((e.zone~="" and e.zone or "Unknown zone")..(e.subzone~="" and " / "..e.subzone or "")..
                (A.Position(e) and string.format(" • %.1f, %.1f",e.x/100,e.y/100) or " • Unpositioned"),"9ba7ad")
            field("Knowledge",e.provenance.kind.." ("..e.provenance.source..") • "..(e.explored and "Explored — your assertion" or "Not marked explored"))
            line("Created "..U.Date(e.created).." • Updated "..U.Date(e.updated),"9ba7ad")
            if e.notes~="" then field("Notes",e.notes) end
        elseif tab=="access" then
            if e.access~="" then field("Access",e.access) end
            if e.interior~="" then field("Interior label",e.interior) end
            if e.interiorMapID then field("Interior map",tostring(e.interiorMapID)) end
            if e.entrance then
                local evidence=e.evidence
                line(evidence.entries.." entries / "..evidence.exits.." exits • "..evidence.evidence.." • Type: "..e.classification.kind)
                line("Exterior map "..evidence.exterior.mapID.." • Interior best map "..evidence.interior.bestMapID..
                    (evidence.interior.microMapID and " • Micro map "..evidence.interior.microMapID or ""))
                if e.classification.kind=="inferred" then
                    field("Suggested by "..(e.classification.field or "name").." keyword",e.classification.keyword or "")
                end
            end
            if #lines==0 then line("Use Edit to record access instructions or an interior.") end
        elseif tab=="route" then
            if #e.stops==0 then line("Use Edit stops to add a place or waypoint.")
            else
                line("From "..journal:ResolveStop(e.stops[1]).name.." to "..journal:ResolveStop(e.stops[#e.stops]).name,"ffd100")
                for i,s in ipairs(e.stops) do
                    local p=journal:ResolveStop(s)
                    line(i..". "..p.name.." — "..(p.zone or "Unknown zone")..(p.mapID~=state.mapID and " (another map / unresolved)" or ""))
                end
            end
        elseif tab=="connections" then
            for _,key in ipairs(e.related) do
                local r=journal:Get(key);field("Related",r and r.name or key.." (missing)")
            end
            for _,r in ipairs(e.references) do
                local target,title=adapters:Resolve(r)
                field(title,target.name..(target.missing and " (unavailable)" or ""))
            end
            if #lines==0 then line("Use Manage links to connect this discovery to another Fieldbook entry.") end
        elseif tab=="linked" then
            for _,n in ipairs(journal:Associated(e.id)) do field("Expedition",n.name) end
            if #lines==0 then line("Use Link notes to attach a new or existing expedition.") end
        end
        -- Reserve a column for management actions so they stay in reach while scrolling.
        m.details.text:SetWidth(m.detailActions[tab] and 415 or 555)
        m.details.text:SetText(table.concat(lines,"\n"))
        self:SizeDetails(m.tabScroll[tab] or 0)
    end
    function c:UpdatePositionButton()
        local button=self.main.position
        local placing=self.main.map.placing==true
        button:SetText(placing and "Cancel" or "Map position")
        button:SetSelected(placing)
        button:SetEnabled(placing or entries:Get(state.selected)~=nil)
    end
    function c:CancelPlacement()
        self.main.map.placing=false;self.placeCallback=nil;self.placeReturn=nil
        self:Message("");self:UpdatePositionButton()
        self:Show();self:Refresh()
    end
    function c:SizeDetails(offset)
        local m=self.main
        m.detailBody:SetHeight(math.max(m.details:GetHeight(),m.details.text:GetStringHeight()+12))
        m.details:UpdateScrollChildRect();m.details:RefreshScrollBar()
        m.details:SetVerticalScroll(math.min(offset or m.details:GetVerticalScroll(),m.detailBody:GetHeight()-m.details:GetHeight()))
    end
    local function openLevelCreature(chart,item)
        if not adapters:OpenLevelCreature(chart,item) then c:Message("Bestiary entry unavailable.") end
    end
    function c:SizeMapInfo()
        local m=self.main
        if m.map.expanded or not m.map.inlineLevels then return end
        local scroll,body=m.infoScroll,m.infoBody
        scroll:SetHeight(m.side:GetHeight()-m.map.levelsText:GetStringHeight()-10)
        local height=m.map.inlineLevels:GetHeight()+10+m.map.observationText:GetStringHeight()
        if m.milestoneNotice:IsShown() then height=height+4+m.milestoneNotice:GetStringHeight() end
        body:SetHeight(math.max(height+2,scroll:GetHeight()))
        scroll:UpdateScrollChildRect();scroll:RefreshScrollBar()
    end
    function c:LayoutMapControls(expanded)
        local m=self.main
        local levels,weather,hover=m.map.levelsText,m.map.observationText,m.map.levelHover
        levels:ClearAllPoints();weather:ClearAllPoints()
        levels:SetWordWrap(not expanded)
        hover:SetShown(expanded)
        if expanded then
            if m.map.inlineLevels then m.map.inlineLevels:ShowLevels(nil) end
            levels:SetWidth(0);levels:SetPoint("TOPRIGHT",m.map.expandButton,"TOPLEFT",-8,-9)
            weather:SetWidth(0)
            weather:SetPoint("TOPLEFT",m.layerMenu,"TOPRIGHT",8,-5)
            weather:SetPoint("TOPRIGHT",levels,"TOPLEFT",-8,0)
        else
            if hover.chart then hover.chart:Hide() end
            levels:SetWidth(m.side:GetWidth());levels:SetPoint("TOPLEFT",m.side,"TOPLEFT",0,-4)
            if not m.infoScroll then
                m.infoScroll,m.infoBody=U.Scroll(m.side,0,0,m.side:GetWidth()-22,210)
                m.infoScroll:ClearAllPoints();m.infoScroll:SetPoint("TOPLEFT",levels,"BOTTOMLEFT",0,-6)
                m.map.inlineLevels=U.InlineLevels(m.infoScroll,m.infoBody,openLevelCreature,function() c:SizeMapInfo() end)
            end
            weather:SetWidth(m.infoBody:GetWidth())
            weather:SetPoint("TOPLEFT",m.map.inlineLevels,"BOTTOMLEFT",0,-10)
        end
        local parent=expanded and m.mapControls or m.infoBody
        weather:SetParent(parent);m.weatherHover:SetParent(parent);m.milestoneNotice:SetParent(parent)
    end
    local function build(content)
        c.frame=content
        local compass=content:CreateTexture(nil,"BACKGROUND",nil,0)
        compass:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\AtlasCompassSketch.png")
        compass:SetSize(296,296)
        compass:SetTexCoord(24/320,1,0,296/320)
        compass:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",6,21)
        compass:SetAlpha(0.23)
        shell:AddBackgroundLayer(compass,1,1,1,true)
        c.compassIllustration=compass
        local fades={}
        local function fadeStrip(x,y,width,height,alpha)
            local strip=content:CreateTexture(nil,"BACKGROUND",nil,4)
            strip:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",x,y)
            strip:SetSize(width,height)
            strip:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\ParchmentBook.png")
            strip:SetAlpha(alpha)
            shell:AddBackgroundLayer(strip,0.504,0.504,0.48888)
            fades[#fades+1]={texture=strip,x=x,y=y,width=width,height=height}
        end
        for i=1,28 do
            local alpha=1-(i-1)/27
            fadeStrip(5+i,21,1,296,alpha)
            fadeStrip(6,20+i,296,1,alpha)
        end
        local function updateMillFade()
            local width,height=content:GetWidth()-8,content:GetHeight()-15
            if width<=0 or height<=0 then return end
            for _,fade in ipairs(fades) do
                local x,y=fade.x-6,fade.y-6
                fade.texture:SetTexCoord(x/width,(x+fade.width)/width,
                    1-(y+fade.height)/height,1-y/height)
            end
        end
        content:HookScript("OnSizeChanged",updateMillFade)
        updateMillFade()
        c.compassCornerFade=ns.FieldbookUI.IllustrationCornerFade(content,shell,21)
        local m=CreateFrame("Frame",nil,content);m:SetAllPoints();c.main=m;c.pages.main=m
        local spine=ns.FieldbookUI.PageDivider(m)
        m.pageTitle=ns.FieldbookUI.SectionTitle(m,"Traveller’s Atlas")
        m.search=U.Search(m,70,-110,168,200);m.search:SetText(state.query)
        m.search:HookScript("OnTextChanged",function() state.query=m.search:GetText();state.offset=0;state.indexScroll=0;c:Refresh() end)
        m.listFilter=ns.FieldbookUI.FilterButton(m,244,-110,function(owner)
            if not MenuUtil then return end
            m.search:ClearFocus()
            MenuUtil.CreateContextMenu(owner,function(_,root)
                local categories=root:CreateButton("Category")
                categories:CreateRadio("All categories",function() return not state.listCategory end,function() c:SetListFilter(nil,state.listOrigin) end)
                local choices={};for _,category in ipairs(A.categories) do choices[#choices+1]=category end
                if journal.entrances then choices[#choices+1]=categoryInfo("entrance") end
                for _,category in ipairs(choices) do
                    local id=category.id
                    categories:CreateRadio(category.label,function() return state.listCategory==id end,function() c:SetListFilter(id,state.listOrigin) end)
                end
                local origin=root:CreateButton("Record source")
                for _,choice in ipairs({{"All records",false},{"Automatic discoveries","automatic"},{"Deliberate records","deliberate"}}) do
                    local value=choice[2] or nil
                    origin:CreateRadio(choice[1],function() return state.listOrigin==value end,function() c:SetListFilter(state.listCategory,value) end)
                end
                root:CreateButton("Clear list filters",function() c:SetListFilter(nil,nil) end)
            end)
        end)
        m.listFilter.ResetFilters=function() c:SetListFilter(nil,nil) end
        U.StyleSelection(m.listFilter);U.Tip(m.listFilter,"Filter discoveries by category or record source. Right-click to clear list filters.")
        m.listSort=U.Button(m,"",270,-110,22,function(owner)
            if not MenuUtil then return end
            m.search:ClearFocus()
            MenuUtil.CreateContextMenu(owner,function(_,root)
                for _,choice in ipairs({{"Name","name"},{"Zone","zone"},{"Newest first","newest"},{"Oldest first","oldest"}}) do
                    local value=choice[2]
                    root:CreateRadio(choice[1],function() return (state.listSort or "name")==value end,function() c:SetListSort(value) end)
                end
            end)
        end)
        m.listSort:SetSize(22,22)
        for row=0,4 do
            local stroke=m.listSort:CreateTexture(nil,"OVERLAY")
            stroke:SetSize(9-row*2,1);stroke:SetPoint("CENTER",0,2-row);stroke:SetColorTexture(1,0.82,0.14,1)
        end
        U.Tip(m.listSort,"Sort discoveries by name, zone or first recorded time.")
        m.scope=U.Button(m,"Current map",42,-140,250,function() state.all=not state.all;state.offset=0;state.indexScroll=0;c:Refresh() end)
        U.StyleSelection(m.scope)
        m.count=ns.FieldbookUI.EntryCount(m)
        m.rows={}
        m.list,m.listBody=U.Scroll(m,42,-170,228,LIST_HEIGHT)
        U.ContactListFades(m.list,shell,m,42,-170)
        m.list:HookScript("OnVerticalScroll",function(self,value)
            if not m.updatingList then state.indexScroll=value or self:GetVerticalScroll();c:Refresh() end
        end)
        local function scrollList(_,delta)
            m.list:SetVerticalScroll(math.max(0,math.min(m.listBody:GetHeight()-LIST_HEIGHT,m.list:GetVerticalScroll()-delta*ROW_HEIGHT)))
        end
        m.list:EnableMouseWheel(true);m.list:SetScript("OnMouseWheel",scrollList)
        for i=1,VISIBLE_ROWS do
            local row=CreateFrame("Button",nil,m.listBody,"BackdropTemplate");row:SetPoint("TOPLEFT",0,-(i-1)*ROW_HEIGHT);row:SetSize(228,ROW_HEIGHT-1)
            row:EnableMouseWheel(true);row:SetScript("OnMouseWheel",scrollList)
            ns.FieldbookUI.StyleMenuRow(row)
            row.divider=ns.FieldbookUI.EntryDivider(row,1,228)
            for _,line in ipairs(row.divider) do line:SetShown(i>1) end
            row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetPoint("TOPLEFT",3,-6);row.icon:SetSize(20,20)
            row.zone=U.Label(row,"",32,-21,189,"GameFontHighlightSmall");row.zone:SetWordWrap(false)
            row.zone:SetTextColor(1,1,1)
            row:SetScript("OnClick",function(self) if self.id then c:Select(self.id) end end)
            U.AddEntryTitle(row,32,189,21,2,function(self)
                local e=entries:Get(self.id)
                if e and GameTooltip then
                    GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(A.AutomaticLabel(e.name,A.IsAutomatic(e)))
                    GameTooltip:AddLine(A.Safe(e.zone).." • "..categoryInfo(e.category).label,1,1,1)
                    GameTooltip:Show()
                end
            end)
            m.rows[i]=row
        end
        m.empty=U.Label(m,"",50,-194,233,"GameFontHighlight");m.empty:SetWordWrap(true);m.empty:SetSpacing(4)
        -- Center the 580-pixel control rows between the divider and inner right edge.
        U.Button(m,"Add Discovery",342,-60,140,function() c:OpenEditor(nil,false,A.CurrentLocation()) end)
        m.expeditions=U.Button(m,"Expeditions",618,-60,116,function() c:Expeditions() end)
        m.expeditions:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText("Expeditions")
            GameTooltip:AddLine("Keep longer journals for your journeys, exploration plans and field notes. Link an expedition to Atlas discoveries to bring related places and notes together.",1,1,1,true)
            GameTooltip:Show()
        end)
        local function hideExpeditionTooltip() if GameTooltip then GameTooltip:Hide() end end
        m.expeditions:SetScript("OnLeave",hideExpeditionTooltip)
        m.expeditions:HookScript("OnHide",hideExpeditionTooltip)
        m.shareButton=U.ShareButton(m,function() c:Report() end)
        m.capacity=U.Label(m,"Archive: calculating…",42,-701,250,"GameFontDisableSmall")
        m.capacity:SetWordWrap(false)
        local storageJob,storageDetail
        local function storageTooltip()
            if GameTooltip then
                GameTooltip:SetOwner(m.capacityHover,'ANCHOR_RIGHT');GameTooltip:SetText(m.capacity:GetText())
                GameTooltip:AddLine(storageDetail or 'Calculating estimated saved-data size…',1,1,1,true);GameTooltip:Show()
            end
        end
        local function refreshStorage()
            if storageJob and storageJob.thread then return end
            storageJob=ns.AtlasSubzones.Queue(function(checkpoint)
                local title,detail=journal:StorageStatus(checkpoint)
                return {title=title,detail=detail}
            end,function(ok,result)
                storageJob=nil
                if ok then m.capacity:SetText(result.title);storageDetail=result.detail
                else m.capacity:SetText('Archive: usage unavailable');storageDetail='Could not estimate saved data.' end
                if GameTooltip and GameTooltip:IsOwned(m.capacityHover) then storageTooltip() end
            end,m)
        end
        m.capacityHover=CreateFrame('Frame',nil,m);m.capacityHover:SetPoint('TOPLEFT',42,-699);m.capacityHover:SetSize(250,20)
        m.capacityHover:EnableMouse(true)
        m.capacityHover:SetScript('OnEnter',function() storageTooltip();refreshStorage() end)
        m.capacityHover:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
        m:HookScript('OnShow',function() storageElapsed=30 end)
        m:HookScript('OnHide',function() ns.AtlasSubzones.Cancel(storageJob);storageJob=nil end)
        local zoneLevelRevision=eventJournal and eventJournal.zoneLevelRevision
        m:HookScript('OnUpdate',function(_,dt)
            if eventJournal and zoneLevelRevision~=eventJournal.zoneLevelRevision then
                zoneLevelRevision=eventJournal.zoneLevelRevision
                m.map:UpdateWeather()
            end
            storageElapsed=(storageElapsed or 0)+dt
            if storageElapsed>=30 then storageElapsed=0;refreshStorage() end
        end)
        m.deleteButton=U.Button(m,"Delete",174,-672,118,function()
            local id=state.selected;local e=entries:Get(id)
            if c.activePage~=m or not e or journal.readOnly then return end
            local records=e.entrance and journal.entrances.records or journal.records
            local recordID=e.entrance or id;local record=records[recordID]
            m.deleteForm=m.deleteForm or ns.FieldbookUI.DeletePanel(m,shell,"Delete Atlas entry")
            m.deleteForm:Open("Delete "..A.Safe(e.name).."?\n\nThis cannot be undone. Related entries and source-section records are preserved.\n\nLinks in routes, expeditions and report drafts remain unresolved.",function()
                if state.selected~=id or records[recordID]~=record then return nil,"Selection changed; nothing deleted." end
                local ok=entries:Delete(id)
                if ok then state.selected=nil;c:Refresh() end
                return ok,"Could not delete this entry."
            end)
        end)
        local layout=U.AtlasLayout
        m.zone=U.ZoneMenu(m,342,-layout.zoneTop,306,function()
            local ids={state.mapID};for _,row in ipairs(A.MapCatalog(entries)) do ids[#ids+1]=row.mapID end;return ids
        end,function(id,name) c:SetZone(id,name) end,function()
            local location=A.CurrentLocation();c:SetZone(location.mapID,location.zone);c:Message(location.mapID and "Showing your current zone." or "Current map unavailable; you can still record notes.")
        end)
        local function mapMenuPanel(button)
            local panel=CreateFrame("Frame",nil,m,"BackdropTemplate")
            panel:SetPoint("TOPLEFT",button,"BOTTOMLEFT",0,-2)
            panel:SetFrameLevel(m:GetFrameLevel()+50);panel:EnableMouse(true)
            panel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=2,right=2,top=2,bottom=2}})
            panel:SetBackdropColor(0.055,0.04,0.022,1)
            ns.FieldbookUI.DismissOnOutsideClick(panel,button)
            panel:Hide()
            return panel
        end
        m.layerMenu=ns.FieldbookUI.FilterButton(m,0,0,function()
            m.subzoneControls:Hide()
            m.layerPanel:SetShown(not m.layerPanel:IsShown())
        end)
        m.layerPanel=mapMenuPanel(m.layerMenu)
        local layers=m.layerPanel
        layers.checks={}
        local y=-10
        local function addLayer(id,label)
            local check=U.Check(layers,label,10,y,174,function(on) entries:SetLayer(id,on);c:Refresh() end)
            check.icon=check:CreateTexture(nil,"ARTWORK")
            check.icon:SetPoint("LEFT",check,"RIGHT",2,0);check.icon:SetSize(20,20)
            local info=categoryInfo(id)
            check.icon:SetTexture(info.icon)
            check.label:ClearAllPoints();check.label:SetPoint("TOPLEFT",check, "TOPLEFT",50,-5)
            check.layerID=id;layers.checks[#layers.checks+1]=check;y=y-26
        end
        for _,category in ipairs(A.categories) do addLayer(category.id,category.label) end
        if journal.entrances then addLayer("entrance",categoryInfo("entrance").label) end
        local function all(visible)
            for _,check in ipairs(layers.checks) do entries:SetLayer(check.layerID,visible);check:SetChecked(visible) end
            c:Refresh()
        end
        m.layerMenu.ResetFilters=function() all(true);layers:Hide() end
        U.Button(layers,"Show all",12,y,106,function() all(true) end)
        U.Button(layers,"Hide all",124,y,106,function() all(false) end)
        y=y-34
        m.iconSize=U.SmallSlider(layers,"Icon size",12,y,76,6,40,1,function(v) return tostring(v) end,function(value)
            if not journal.readOnly then state.iconSize=value end
            c:Refresh()
        end)
        m.iconSize:SetEnabled(not journal.readOnly)
        layers:SetSize(244,-y+30)
        layers:SetScript("OnShow",function()
            for _,check in ipairs(layers.checks) do
                check:SetChecked(entries:Layer(check.layerID))
                -- Resolve the shared definition again so icon revisions carry through.
                local info=categoryInfo(check.layerID)
                check.icon:SetTexture(info.icon)
            end
            m.iconSize:Display(A.Number(state.iconSize,6,40) and state.iconSize or 20)
        end)
        U.Tip(m.layerMenu,"Right-click to reset filters. Choose which discovery markers appear on the map. Check several layers or use Show all / Hide all. The discovery index and sub-zone controls are unchanged.")
        if journal.entrances then
            m.autoEntrances=U.Check(m,"Auto-discover entrances",342,-101,280,function(on) c.entranceObserver:SetEnabled(on) end)
            m.autoEntrances:SetEnabled(not journal.entrances.readOnly)
            U.Tip(m.autoEntrances,"Learn exterior entrances from indoor / outdoor crossings. Starts off. This controls recording only; Map Layers controls visibility. Sub-zone mapping is independent.")
        end
        m.automaticMapping=U.Check(m,"Toggle Automatic Mapping",660,-101,236,function(on)
            if not journal.readOnly then state.automaticMapping=on;journal.subzones:Reset() end
        end)
        m.automaticMapping:SetChecked(state.automaticMapping~=false)
        m.automaticMapping:SetEnabled(not journal.readOnly)
        U.Tip(m.automaticMapping,"Automatically record sub-zone crossings and interior survey points. Pauses in The Great Sea, on flight paths, while flying, and while dead or a ghost. City mapping is enabled. Loading screens, map changes and large coordinate jumps wait for stable readings; new area labels settle before interior sampling. Manual survey-point keybindings remain available when this is off.")
        m.cleanPoints=U.Button(m,"Clean Redundant Points",754,-60,168,function()
            if A.Read(IsControlKeyDown)==true then startCleanup()
            elseif state.mapID then startCleanup(state.mapID) end
        end)
        m.cleanPoints:SetEnabled(not journal.readOnly and not journal.subzones.cleaning)
        U.Tip(m.cleanPoints,"Simplify automatic survey points, including edge points, within a 5-yard outline tolerance on this map; Ctrl+Click for all maps. Protects narrow passages, shared borders, crossings and manual points. Compact coverage remembers removed positions, including edges, without blocking new observations beyond the simplified boundary or in another area. Recording stays at 25 yards. The last cleanup breakdown appears below after a run.")
        m.cleanPoints:HookScript('OnEnter',function(self)
            if GameTooltip and c.lastCleanup then
                GameTooltip:AddLine('Last cleanup',1,0.82,0.14)
                GameTooltip:AddLine(c.lastCleanup,1,1,1,true);GameTooltip:Show()
            end
        end)
        m.subzoneMenu=U.MenuButton(m,"Sub-zones",660,-layout.zoneTop,262,function()
            layers:Hide()
            m.subzoneControls:SetShown(not m.subzoneControls:IsShown())
        end)
        local group=mapMenuPanel(m.subzoneMenu);m.subzoneControls=group
        group:SetSize(m.subzoneMenu:GetWidth(),144)
        local function closeMapMenus() layers:Hide();group:Hide() end
        m:HookScript("OnHide",closeMapMenus)
        m.labelSize=U.SmallSlider(group,"Label size",12,-116,84,2,24,1,function(v) return tostring(v) end,function(value)
            if not journal.readOnly then state.subzoneLabelSize=value end
            c:Refresh()
        end)
        m.labelSize:SetWidth(120);m.labelSize:SetEnabled(not journal.readOnly)
        m.labelSize.valueLabel:ClearAllPoints();m.labelSize.valueLabel:SetPoint("LEFT",m.labelSize,"RIGHT",5,0)
        U.Tip(m.labelSize,"Sub-zone label text size (2–24, default 4). Applies immediately; map zoom also scales labels.")
        m.subzones=U.Check(group,"Shading",10,-8,218,function(on)
            if not journal.readOnly then state.showSubzones=on end;c:Refresh()
        end)
        U.Tip(m.subzones,"Shade self-discovered sub-zones after three non-collinear observations. Crossings and interior samples with more than 25 yards of clearance collect while playing, even with these layers hidden. Points and Labels are independent display options. Hover for evidence details. Separated groups shade independently; isolated dots cannot stretch a distant region. Traced fill bends inward through supporting samples; sparse evidence can still span unknown space. Legacy fill restores the original outline.")
        m.subzonePoints=U.Check(group,"Points",10,-34,218,function(on)
            if not journal.readOnly then state.showSubzonePoints=on end;c:Refresh()
        end)
        U.Tip(m.subzonePoints,"Checked: show every recorded crossing and interior sample, including points incorporated into shading. Ctrl+Alt+Right Click an observation to delete it. Alt-right-click an observation in the Atlas to exclude or restore it; excluded points appear grey with Points on. Unchecked: retain automatic isolated dots with shading and hide incorporated or excluded samples. All dots stay small when zooming.")
        m.subzoneLabels=U.Check(group,"Labels",10,-60,218,function(on)
            if not journal.readOnly then state.showSubzoneLabels=on end;c:Refresh()
        end)
        U.Tip(m.subzoneLabels,"Show discovered sub-zone names independently of boundary shading. Names try two lines before hiding for lack of space. Adjust their text size with the Label size slider below.")
        m.hideZoneAreas=U.Check(group,"Hide zone-name areas",10,-86,218,function(on)
            if not journal.readOnly then state.hideZoneNameSubzones=on end;c:Refresh()
        end)
        U.Tip(m.hideZoneAreas,"Hide shading and labels for areas whose name matches the displayed zone (for example Loch Modan in Loch Modan). Sample points, recording and other sub-zones are unchanged.")
        for _,check in ipairs({m.subzones,m.subzonePoints,m.subzoneLabels,m.hideZoneAreas}) do
            check:SetHitRectInsets(0,-check.label:GetWidth(),0,0)
            check:SetEnabled(not journal.readOnly)
        end
        -- The Atlas keeps its zone and survey controls above both map sizes.
        U.InstallMapReader(c,shell,TABS,function(parent)
            return ns.CreateAtlasMap(parent,entries,function(id) c:Select(id) end,function(x,y)
                if c.placeCallback then
                    local callback=c.placeCallback;c.placeCallback=nil;m.map.placing=false;c:UpdatePositionButton();c:Message("")
                    callback(x,y,state.mapID,state.zone)
                end
            end,function(id,name) c:SetZone(id,name) end)
        end,{startExpanded=true,readerTop=442,mapReaderTop=layout.tabsTop,tabInset=33,
            fullReaderTop=layout.mapTop,
            renderMap=c.RenderMap,sizeDetails=c.SizeDetails})
        m.map.preserveZoomOnMapChange=true
        m.map.empty:ClearAllPoints();m.map.empty:SetPoint("CENTER",m.map,"CENTER")
        m.brightness=m.map.brightness
        m.mapArea:HookScript("OnHide",function() layers:Hide() end)
        m.layerMenu:SetParent(m.map);m.layerMenu:ClearAllPoints()
        m.layerMenu:SetPoint("TOPLEFT",m.map,"TOPLEFT",8,-8)
        m.layerMenu:SetFrameLevel(m.map:GetFrameLevel()+25)
        m.map.observedLevelRange=function(mapID,details) return adapters:ObservedLevelRange(mapID,details) end
        m.mapControls:SetFrameLevel(m.map:GetFrameLevel()+25)
        local function observationLabel()
            local label=U.Label(m.mapControls,"",0,0,0,"GameFontHighlightSmall")
            label:ClearAllPoints()
            label:SetShadowColor(0,0,0,0.85);label:SetShadowOffset(1,-1)
            local font,size,flags=label:GetFont()
            if font and size then label:SetFont(font,size+2,flags) end
            return label
        end
        local levelsText=observationLabel()
        m.map.levelsText=levelsText
        m.map.levelHover=U.LevelHover(m.mapControls,levelsText,m.map,openLevelCreature)
        local observationText=observationLabel()
        m.map.observationText=observationText
        observationText:SetWordWrap(true)
        m.weatherHover=CreateFrame("Frame",nil,m.mapControls)
        m.weatherHover:SetAllPoints(observationText)
        m.weatherHover:SetScript("OnEnter",showWeatherRange)
        m.weatherHover:SetScript("OnLeave",hideWeatherRange)
        m.weatherHover:SetScript("OnHide",hideWeatherRange)
        m.weatherHover:SetMouseClickEnabled(false)
        m.weatherHover:SetMouseMotionEnabled(true)

        m.milestoneNotice=U.Label(m.mapControls,"",0,0,0,"GameFontNormalSmall")
        m.milestoneNotice:ClearAllPoints()
        m.milestoneNotice:SetPoint("TOPLEFT",observationText,"BOTTOMLEFT",0,-4)
        m.milestoneNotice:SetPoint("TOPRIGHT",observationText,"BOTTOMRIGHT",0,-4)
        m.milestoneNotice:SetWordWrap(true)
        m.milestoneNotice:SetShadowColor(0,0,0,1);m.milestoneNotice:SetShadowOffset(1,-1)
        m.milestoneNotice:Hide()
        m.mapArea:HookScript("OnShow",function() showMilestone(state.mapID) end)
        m:HookScript("OnShow",function()
            journal:ObserveWeather()
            m.map:UpdateWeather()
            showMilestone(state.mapID)
        end)
        m:HookScript("OnHide",function() m.milestoneNotice:Hide();m.milestoneMap=nil end)
        m.details,m.detailBody=c:CreateReaderScroll(m.notesOverlay)
        m.details.text=U.Label(m.detailBody,"",0,0,555,"GameFontHighlightSmall")
        m.details.text:SetWordWrap(true);m.details.text:SetSpacing(3)
        m.details.text:SetShadowColor(0,0,0,0.85);m.details.text:SetShadowOffset(1,-1)
        c:LayoutMap(m.mapTime,true)
        m.reveal=U.Button(m,"Reveal layer",788,-513,114,function()
            local e=entries:Get(state.selected);if e then entries:SetLayer(e.category,true);c:Refresh() end
        end)
        -- Leave a separate line for the hidden-layer affordance, never cover text.
        m.reveal:ClearAllPoints();m.reveal:SetPoint("TOPLEFT",174,-638)
        m.edit=U.Button(m,"Edit",42,-638,120,function() c:OpenEditor(state.selected) end)
        m.detailActions={
            connections=U.Button(m.notesOverlay,"Manage links",427,-33,128,function() c:Connections(state.selected,false) end),
            route=U.Button(m.notesOverlay,"Edit stops",427,-33,128,function() c:Stops(state.selected) end),
            linked=U.Button(m.notesOverlay,"Link notes",427,-33,128,function() c:Expeditions(state.selected) end),
        }
        for _,button in pairs(m.detailActions) do button:SetFrameLevel(m.details:GetFrameLevel()+11) end
        local position=U.Button(m,"Map position",488,-60,124,function()
            if m.map.placing then c:CancelPlacement()
            else c:OpenEditor(state.selected);c:ChoosePosition() end
        end)
        m.position=position;U.StyleSelection(position)
        position:SetMotionScriptsWhileDisabled(true)
        position:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText(m.map.placing and "Cancel placement" or "Map position")
            local explanation=m.map.placing and "Cancel choosing a position and return to the Atlas map. The saved position stays unchanged."
                or (not entries:Get(state.selected) and "Select a discovery first to choose its position on the displayed map."
                or "Choose a position for the selected discovery by clicking the displayed map. Review the chosen coordinates in the editor, then Save to keep them.")
            GameTooltip:AddLine(explanation,1,1,1,true);GameTooltip:Show()
        end)
        local function hidePositionTooltip() if GameTooltip then GameTooltip:Hide() end end
        position:SetScript("OnLeave",hidePositionTooltip);position:HookScript("OnHide",hidePositionTooltip)
        for _,button in pairs(m.detailButtons) do
            button:SetMotionScriptsWhileDisabled(true)
            button:SetScript("OnEnter",function(self)
                if self:IsEnabled() or not GameTooltip then return end
                local e=entries:Get(state.selected)
                local reason
                if not e then reason="Select a discovery first."
                elseif e.entrance then reason="Automatically discovered entrances do not support this action. Record a deliberate Atlas discovery to use it."
                else reason="Route stops are available only for Route / Passage discoveries." end
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(self:GetText())
                GameTooltip:AddLine(reason,1,1,1,true);GameTooltip:Show()
            end)
            button:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
            button:HookScript("OnHide",function() if GameTooltip then GameTooltip:Hide() end end)
        end
        m.message=U.Label(m,"",342,-712,580,"GameFontHighlightSmall")
        ns.InstallAtlasEditors(c);ns.InstallAtlasReportUI(c)
        content:SetScript("OnHide",function()
            closeMapMenus()
            c:SuspendMapReader()
            if GameTooltip then GameTooltip:Hide() end
            m.search:ClearFocus()
            if c.ClearFocus then c:ClearFocus() end
        end)
        local initial=A.CurrentLocation()
        if initial.mapID then
            state.mapID,state.zone,state.continent=initial.mapID,initial.zone,nil;state.offset=0;state.indexScroll=0
        end
        c:Show();c:Refresh()
        if journal.readOnly then c:Message("Newer Atlas schema: this journal is read-only; saved data is untouched.") end
    end
    shell:RegisterSection("atlas",{title="Traveller’s Atlas",icon="Interface\\Icons\\INV_Misc_Map03",
        help="|cffffd1001. Record a discovery|r\nClick Add Discovery, enter a name and category, then Save. Use my current position captures your location. Choose on displayed map lets you place a point yourself. Coordinates may be left blank. For a cave, record its entrance.\n\nIn Add Discovery or Edit, choose Map icon to change the index and pin artwork. Automatic follows the category. Your choice stays private and leaves map layers unchanged.\n\n"..
            "|cffffd100Ley Lines|r\nThe Atlas records your approximate position only when you gain or refresh Attuned. Hovering, sensing a nearby Ley Line or casting Read Leyline without becoming Attuned adds no pin. Repeat uses within 40 yards on the same map keep your existing pin and notes. Use Map Layers > Ley Line to show or hide these pins.\n\n"..
            "|cffffd1002. Browse maps|r\nChoose a map or select Current Zone at the top of the zone menu. Search the current map or all recorded zones, then select an index entry or map pin. Your zoom level is retained when changing maps. Selected map icons glow gold. Repeated clicks cycle overlapping pins. Map Layers shows or hides discovery categories. Reveal layer shows a selected entry's hidden category.\n\nThe Atlas opens with a large map. Use its top-right arrow to make more room for the tabs or restore the map. With the smaller map, the Bestiary level chart appears on the right. With the larger map, hover over Observed levels to see it. Hover over a bar to list creatures and click a gold name to open Bestiary Locations. The arrow beside the tabs expands the reader over the map and returns you to the previous map size. Hover over a shortened discovery name to read it in full.\n\n"..
            "|cffffd1003. Edit and explore|r\nOpen Field notes for the location, source, dates and your notes. Access & interior includes entrance evidence and directions. Edit changes names, notes, access details and explored status. Map position lets you place the selected discovery. Only you can mark a discovery Explored. Saving a position leaves this choice unchanged. Recorded and Reported identify the source of the information.\n\n"..
            "|cffffd1004. Routes and passages|r\nChoose the Route / Passage category, then Save & route stops. To change an existing itinerary, open Route stops and choose Edit stops. Add recorded places or named waypoints. Use Up, Down and Remove to arrange them. Stops can span zones. Map lines show recorded connections and do not guarantee safe passage.\n\n"..
            "|cffffd1005. Expeditions and connections|r\nUse Expeditions for longer journals. Choose Linked notes > Link notes to attach an expedition to a discovery. Choose Connections > Manage links to link known Atlas discoveries or records in other supported Fieldbook sections. Removing a link leaves the source record intact.\n\n"..
            "|cffffd1006. Field reports|r\nShare saves a field-report draft for a zone or selected discoveries. Choose what to include, add private notes or expedition excerpts only if wanted, then use Preview report. This page provides drafts and previews only; it cannot send or import reports.\n\n"..
            "|cffffd1007. Self-discovered sub-zones|r\nAutomatic mapping starts on and records area crossings and survey points as you travel, even with the Atlas closed. Toggle Automatic Mapping pauses it. Automatic recording pauses in The Great Sea, on flight paths, while flying, and while dead or a ghost. Loading screens, map changes and large coordinate jumps wait for stable readings; interior samples also wait for new area labels to settle.\n\nBind Record Atlas survey point in the game's keybinding settings to add a point where you stand, including with automatic mapping off. You must be alive, with a readable position and enough distance from existing samples. Clean Redundant Points simplifies automatic survey points, including edge points, within a 5-yard outline tolerance while recording stays at 25 yards. It protects narrow passages, shared borders, crossings and manual points. Compact coverage prevents repeat sampling at cleaned locations; new observations beyond the simplified boundary or in another area remain eligible. Repeated cleanup uses the original remembered positions so its tolerance does not accumulate. Cleanup checks each separated group independently. Interior points and crossings can continue accumulating as you explore. Legacy Fill in Options defaults off; it uses less CPU at the expense of outline detail. Survey points no longer store timestamps.\n\nOpen Sub-zones beside the zone selector to toggle Shading, Points, Labels and Hide zone-name areas or adjust Label size. The menu stays open while you make changes. Click outside it to close. Use the world map Filters dropdown to enable Points, Labels and Zones independently on the main map, alongside Merchants and Nodes. Shading estimates an area from your samples; it is not an exact border survey. Separated observation groups shade independently, keeping distant portal dots from stretching an area across the map. Hover the map to inspect the evidence. Ctrl+Alt+Right Click an observation in the Atlas to delete it. Automatic mapping can record new observations there later. Alt-right-click an observation in the Atlas to exclude it from mapping without deleting it. Enable Points to see excluded observations in grey, and use the same gesture to restore them. Sub-zone samples do not add discovery entries or enter field reports.\n\n"..
            "|cffffd1008. Entrance discovery|r\nAuto-discover entrances starts off and learns from physical indoor / outdoor crossings. Generic Entrances starts hidden in Map Layers; recording and visibility are independent. Grey category ticks are suggestions; explicitly choose a category and Save for a gold player-confirmed tick. Entrance evidence stays separate from deliberate records and field reports.\n\n"..
            "|cffffd1009. Your journal|r\nAtlas records and browsing settings follow Account-wide tracking in Options. It starts on; turn it off to use this character's separate journal after /reload. Bestiary resets, backups and sharing do not include Atlas records.",
        frameName="AzerothFieldbookAtlasSection",build=build,onOpen=function()
            if c.main then c.main.map:Invalidate() end;c:Refresh()
        end})
    if ns.AtlasEntranceTracking then
        c.entranceObserver=ns.AtlasEntranceTracking.Track(journal,function(id)
            if c.main and id and c.main:IsVisible() then c:Refresh() end
        end)
    end
    if ns.TrackAtlasLeyLines then
        c.leyLineObserver=ns.TrackAtlasLeyLines(journal,function(entry)
            announce(shell,eventJournal,entry.name,entry,entry.zone,{recordID=entry.id})
            if c.main and c.main:IsVisible() then c:Refresh() end
        end)
    end
    return c
end
function ns.InitializeAtlas(shell,bestiary)
    if type(AzerothFieldbookAtlasDB)~="table" then AzerothFieldbookAtlasDB={} end
    local storage=ns.SelectSectionStorage and ns.SelectSectionStorage("atlas",AzerothFieldbookAtlasDB) or AzerothFieldbookAtlasDB
    local journal=ns.CreateAtlasJournal(storage)
    if journal.entrances then journal.entrances.onRecorded=function(entry)
        announce(shell,bestiary,entry.name,entry.exterior,entry.interior.zone,{entranceID=entry.id})
    end end
    function AzerothFieldbookRecordAtlasPoint()
        local added,message=journal.subzones:RecordPoint()
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff80d0ffAFB:|r |cff80d0ff"..shell.sections.atlas.definition.title..":|r "..message) end
        return added
    end
    local adapters=ns.CreateAtlasReferences(bestiary,function() return ns.ActiveSectionStores and ns.ActiveSectionStores.gathering or AzerothFieldbookGatheringDB end,shell)
    return ns.CreateAtlasBook(journal,shell,adapters,bestiary)
end

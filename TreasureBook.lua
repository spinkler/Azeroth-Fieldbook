local _, ns = ...
local T,U=ns.Treasure,ns.AtlasUI
local ROW_HEIGHT,LIST_TOP,LIST_HEIGHT=44,140,440
local VISIBLE_ROWS=math.ceil(LIST_HEIGHT/ROW_HEIGHT)+1
local HISTORY_PAGE=8
local TABS={
    {"contents","Observed contents",148},{"summary","Summary / access",140},
    {"history","Encounter history",142},{"notes","Personal notes",122},
}
local categories={world="World finds",portable="Portable",salvage="Salvage"}
local knowledge={personal="Personal",reported="Reported only",missing="No contents",contents="Has contents"}
local function icon(item)
    if item and (item.form=="world" or ns.Atlas.MapIcon(item.mapIcon)) then return T.MapIcon(item) end
    local value=item and item.itemID and T.Read(C_Item and C_Item.GetItemIconByID or GetItemIcon,item.itemID)
    return T.Integer(value,1,2147483647) and value or T.ICON
end
local function itemTooltip(owner,item,journal)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner,"ANCHOR_LEFT")
    local native=false
    if item.itemID and type(GameTooltip.SetHyperlink)=="function" then native=pcall(GameTooltip.SetHyperlink,GameTooltip,"item:"..item.itemID) end
    if not native then GameTooltip:SetText(T.Safe(journal:ItemName(item))) end
    GameTooltip:Show()
end
local function addCatalogueTitle(row,journal)
    U.AddEntryTitle(row,29,192,27,4,function(owner)
        local e=journal:Get(owner.id)
        if not e or not GameTooltip then return end
        GameTooltip:SetOwner(owner,"ANCHOR_LEFT");GameTooltip:SetText(T.Safe(journal:Title(e)))
        GameTooltip:AddLine(journal:Summary(e).knowledge,1,1,1,true)
        GameTooltip:Show()
    end)
end
function ns.CreateTreasureBook(journal,tracking,shell)
    local state=journal.state
    state.query=T.Text(state.query,200,true) and state.query or ""
    state.offset=T.Integer(state.offset,0,T.MAX_KINDS) and state.offset or 0
    state.indexScroll=T.Number(state.indexScroll,0,1000000) and state.indexScroll or state.offset*ROW_HEIGHT
    -- Previously the contents list covered the catalogue and the saved scroll
    -- position belonged to a different reader below the map.
    if state.showContents==true then state.detail="contents";state.detailScroll=0 end
    state.showContents=nil
    state.detail=({contents=true,summary=true,history=true,notes=true})[state.detail] and state.detail or "contents"
    state.detailScroll=T.Number(state.detailScroll,0,1000000) and state.detailScroll or 0
    state.historyOffset=T.Integer(state.historyOffset,0,T.MAX_ENCOUNTERS) and state.historyOffset or 0
    state.bookmarks=state.bookmarks==true;state.allZone=state.allZone==true
    state.mapID=T.Integer(state.mapID,1,2147483647) and state.mapID or nil
    if not categories[state.category] then state.category=nil end
    if not knowledge[state.knowledge] then state.knowledge=nil end
    if not T.Text(state.zone,160) then state.zone=nil end
    local c={journal=journal,tracking=tracking,shell=shell,state=state,panels={}}
    function c:RefreshMapOptions()
        if not self.main then return end
        for key,check in pairs(self.main.mapOptions) do
            check:SetChecked(journal:ShowNodesOn(key))
            check:SetEnabled(not journal.readOnly)
        end
    end
    c.mapPins=ns.CreateTreasureMapPins(journal,function() c:RefreshMapOptions() end)
    function c:Message(message) if self.main then self.main.message:SetText(T.Safe(message or "")) end end
    function c:Menu(button,build)
        if MenuUtil and type(MenuUtil.CreateContextMenu)=="function" then MenuUtil.CreateContextMenu(button,build) end
    end
    function c:Filter() state.offset=0;state.indexScroll=0;self:Refresh() end
    function c:ResetFilters()
        state.category=nil;state.zone=nil;state.knowledge=nil;state.bookmarks=false;state.query="";state.sort=nil
        self.main.search:SetText("");self:Filter()
    end
    function c:ResetReader()
        self.main.tabScroll={}
        state.detailScroll=0
        self.main.details:SetVerticalScroll(0)
    end
    function c:RestoreScroll(offset)
        local scroll=self.main.details
        scroll:SetVerticalScroll(offset)
        scroll:RefreshScrollBar()
        state.detailScroll=scroll:GetVerticalScroll()
    end
    function c:Select(id)
        local e=journal:Get(id);if not e then return end
        if state.selected~=id then
            state.selected=id;state.historyOffset=0;self:ResetReader()
            local history=journal:History(id);local chosen=history[1]
            for _,v in ipairs(history) do if (v.context=="world" or v.context=="acquired") and v.location.mapID then chosen=v;break end end
            state.encounter=chosen and chosen.id;state.mapID=chosen and chosen.location.mapID
        end
        self:Refresh()
    end
    function c:Encounter(id)
        local v=journal.encounters[id];if not v then return end
        -- All-zone pins may focus another kind's encounter without changing the catalogue selection.
        local m=self.main
        if state.historyOffset>0 then m.tabScroll={}
        elseif state.detail~="history" then m.tabScroll[state.detail]=m.details:GetVerticalScroll() end
        state.encounter=id;state.detail="history";state.historyOffset=0
        if v.location.mapID then state.mapID=v.location.mapID end
        self:RestoreScroll(0);self:Refresh()
    end
    function c:TurnPage(direction)
        state.historyOffset=math.max(0,state.historyOffset+direction*HISTORY_PAGE)
        self:ResetReader();self:RefreshDetails()
    end
    function c:SelectTab(key)
        if key==state.detail then return end
        local m=self.main
        m.tabScroll[state.detail]=m.details:GetVerticalScroll()
        state.detail=key
        self:RefreshDetails()
        self:RestoreScroll(m.tabScroll[key] or 0)
    end
    function c:DetailRows(detail)
        detail=detail or state.detail
        local e=journal:Get(state.selected);local rows={}
        local function add(text,item,encounter,style,title) rows[#rows+1]={text=text,item=item,encounter=encounter,style=style,title=title} end
        if not e then
            add(next(journal.kinds) and "Choose a find from the catalogue to read its entry." or
                "Use Record a find for world containers and salvage. Openable items observed in your bags also appear here.",nil,nil,"guidance")
            return rows
        end
        local all=journal:History(e.id);local history={};local summary=journal:Summary(e)
        state.historyOffset=math.min(state.historyOffset,math.max(0,math.floor((#all-1)/HISTORY_PAGE)*HISTORY_PAGE))
        for i=state.historyOffset+1,math.min(#all,state.historyOffset+HISTORY_PAGE) do history[#history+1]=all[i] end
        if #all>HISTORY_PAGE then add("Encounters "..(state.historyOffset+1).."–"..math.min(#all,state.historyOffset+HISTORY_PAGE).." of "..#all,nil,nil,"guidance") end
        if detail=="summary" then
            add((e.form=="world" and "World find" or "Portable container").." • "..e.category.."\n"..
                (e.itemID and "Item identity: "..e.itemID or "Provisional kind: "..e.id..". Matching names do not prove matching kinds."))
            add(summary.knowledge.." • "..summary.personal.." personal recorded encounters • "..summary.reported.." reported encounters\n"..
                summary.inspections.." personal inspections • "..summary.recoveries.." items explicitly recorded as recovered",nil,nil,"body","Recorded encounters")
            add(summary.contents==0 and "Contents not recorded. This does not mean the container was empty." or "Contents observations retain their own encounter, location and source. Missing items in partial captures are not confirmed absences.",nil,nil,"guidance","Contents evidence")
            for _,v in ipairs(history) do if v.access~="" then
                add("Access ("..(v.reported and "reported / " or "")..v.accessMethod.."): "..v.access.."\n"..T.Date(v.origin.at).." • "..T.LocationText(v.location),nil,v.id)
            end end
            add("Automatic capture records observed contents from matched world and portable containers. Use Record a find for acquisition context, access requirements and personally recovered quantities.",nil,nil,"guidance","Recording finds")
        elseif detail=="notes" then
            add("General notes (private):\n"..(e.note~="" and e.note or "No notes yet. Use Edit."),nil,nil,"notes")
            add("Look for again: "..(e.bookmark and "Bookmarked" or "Not bookmarked").."\n"..(e.bookmarkNote~="" and e.bookmarkNote or "No reason recorded."),nil,nil,"notes")
            add("Bookmarks describe your intention to look again. They make no claim that a particular container remains available.",nil,nil,"guidance")
            for _,v in ipairs(history) do if v.reportNote and v.reportNote~="" then add("Reported kind note — "..v.origin.source..": "..v.reportNote,nil,v.id) end end
        elseif detail=="contents" then
            local any=false
            for _,v in ipairs(history) do if v.facts.inspected or #v.items>0 then
                add(T.Date(v.origin.at).." • "..(v.reported and "Reported by " or "Personal / "..v.origin.method..": ")..v.origin.source..
                    "\n"..T.LocationText(v.location).."\n"..T.captures[v.capture],nil,v.id,"inspection")
                rows[#rows].divider=any;any=true
                for _,item in ipairs(v.items) do
                    local receipt=item.recovered and "\n"..(v.reported and "Source reports recovering " or "Personally recovered (manual): ")..item.recovered or ""
                    add(journal:ItemName(item).." × "..item.quantity.." observed"..receipt,item,v.id)
                end
                if #v.items==0 then add(v.capture=="full" and "No items listed in this full manual capture." or "No item rows captured; contents are unknown.",nil,v.id) end
            end end
            if not any then add(summary.contents>0 and "No inspections on this page. Use Newer or Older to browse other encounters." or
                "Contents not recorded. A sighting alone tells you nothing about the contents.",nil,nil,"guidance") end
        else
            local focus=journal.encounters[state.encounter]
            local list={};if focus and state.historyOffset==0 then list[#list+1]=focus end
            for _,v in ipairs(history) do if v~=focus or state.historyOffset>0 then list[#list+1]=v end end
            if #list==0 then add("No encounters remain for this kind. Its personal notes and bookmark are retained.") end
            for _,v in ipairs(list) do
                local text=(v.id==state.encounter and "Selected • " or "")..journal:Title(journal:Get(v.kindID)).." • "..T.Date(v.origin.at)..
                    "\n"..(v.reported and "Reported by " or "Personal / "..v.origin.method..": ")..v.origin.source.." • "..T.Outcome(v)..
                    "\n"..T.LocationText(v.location).."\n"..T.captures[v.capture]
                if v.reported then text=text.." • received "..T.Date(v.received) end
                if v.access~="" then text=text.."\nAccess ("..v.accessMethod.."): "..v.access end
                if v.note~="" then text=text.."\nEncounter note: "..v.note end
                add(text,nil,v.id,"encounter")
            end
        end
        return rows
    end
    function c:RefreshDetails()
        local m=self.main
        local scroll,body,pool,width=m.details,m.detailBody,m.detailRows,550
        local y=0;local rows=self:DetailRows()
        for key,button in pairs(m.detailButtons) do button:SetSelected(state.detail==key) end
        local count=journal:Get(state.selected) and #journal:History(state.selected) or 0
        m.newer:SetEnabled(state.historyOffset>0);m.older:SetEnabled(state.historyOffset+HISTORY_PAGE<count)
        m.newer:SetShown(count>HISTORY_PAGE);m.older:SetShown(count>HISTORY_PAGE)
        m.focus:SetWidth(count>HISTORY_PAGE and 332 or 490)
        for i,data in ipairs(rows) do
            local row=pool[i]
            if not row then
                row=CreateFrame("Button",nil,body);row:SetWidth(width);row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
                row.text=U.Label(row,"",0,0,width,"GameFontHighlightSmall");row.text:SetWordWrap(true);row.text:SetSpacing(3)
                row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetPoint("TOPLEFT",0,-1);row.icon:SetSize(24,24)
                row:SetScript("OnEnter",function(self) if self.data and self.data.item then itemTooltip(self,self.data.item,journal) end end)
                row:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
                row:SetScript("OnClick",function(self)
                    if not self.data then return end
                    local item=self.data.item
                    if item and item.itemID and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
                        local name=journal:ItemName(item);ChatEdit_InsertLink("|Hitem:"..item.itemID.."|h["..T.Safe(name).."]|h")
                    elseif self.data.encounter then c:Encounter(self.data.encounter) end
                end)
                pool[i]=row
            end
            -- Item rows belong together. Separate inspections, and separate
            -- every entry on the other three tabs, using the full reader width.
            local divider=data.divider or (state.detail~="contents" and i>1)
            if divider and not row.divider then row.divider=U.DetailDivider(row,8,width) end
            if row.divider then for _,line in ipairs(row.divider) do line:SetShown(divider==true) end end
            if divider then y=y+14 end
            row.data=data;row.text:ClearAllPoints();row.text:SetPoint("TOPLEFT",data.item and 31 or 0,0)
            row.text:SetWidth(width-(data.item and 31 or 0));row.text:SetText(T.Safe(data.text));row.text:SetTextColor(0.75,0.8,0.8)
            if state.detail~="contents" or data.style then
                local formatted={}
                for line in (data.text.."\n"):gmatch("(.-)\n") do
                    local label,value=line:match("^([^:]+:)(.*)$")
                    if data.style=="guidance" then formatted[#formatted+1]=U.DetailPaint(line,"9ba7ad")
                    elseif data.title or (data.style=="notes" and #formatted>0) then formatted[#formatted+1]=U.DetailPaint(line,"c5cdcf")
                    elseif #formatted==0 then
                        local name,stamp
                        if data.style=="encounter" then name,stamp=line:match("^(.*) • ([^•]+)$") end
                        formatted[#formatted+1]=name and (U.DetailPaint(name,"ffd100").."\n"..U.DetailPaint(stamp,"9ba7ad")) or U.DetailPaint(line,"ffd100")
                    elseif label then formatted[#formatted+1]=U.DetailPaint(label,"74c7d5")..U.DetailPaint(value,"c5cdcf")
                    elseif line==T.captures.partial or line==T.captures.failed then formatted[#formatted+1]=U.DetailPaint(line,"cfad64")
                    else formatted[#formatted+1]=U.DetailPaint(line,"9ba7ad") end
                end
                row.text:SetText((data.title and U.DetailPaint(data.title,"ffd100").."\n\n" or "")..table.concat(formatted,"\n"))
            end
            if data.item and data.item.itemID then
                local quality=T.Read(C_Item and C_Item.GetItemQualityByID,data.item.itemID)
                local color=T.Integer(quality,0,8) and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
                if type(color)=="table" and T.Number(color.r,0,1) and T.Number(color.g,0,1) and T.Number(color.b,0,1) then row.text:SetTextColor(color.r,color.g,color.b) end
            end
            local height=math.ceil(math.max(data.item and 28 or 18,row.text:GetStringHeight()+8))
            row:SetHeight(height);row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-y);row.icon:SetShown(data.item~=nil)
            if data.item then row.icon:SetTexture(icon(data.item)) end
            row:Show();y=y+height+6
        end
        for i=#rows+1,#pool do pool[i]:Hide();pool[i].data=nil end
        body:SetHeight(math.max(1,y));scroll:UpdateScrollChildRect();scroll:RefreshScrollBar()
    end
    function c:LayoutMapControls(expanded)
        local m=self.main
        m.mapZone:ClearAllPoints();m.scope:ClearAllPoints()
        m.summary:SetWidth(expanded and 304 or 532);m.availability:SetShown(expanded)
        if expanded then
            m.mapZone:SetPoint("TOPLEFT",m.wide,"TOPLEFT",0,-3);m.mapZone:SetWidth(202)
            m.scope:SetPoint("LEFT",m.mapZone,"RIGHT",6,0);m.scope:SetWidth(146)
        else
            m.mapZone:SetPoint("TOPLEFT",m.side,"TOPLEFT",0,-56);m.mapZone:SetWidth(190)
            m.scope:SetPoint("TOPLEFT",m.mapZone,"BOTTOMLEFT",0,-6);m.scope:SetWidth(190)
        end
    end
    -- Scrolling the catalogue should never rebuild the open inspection or map.
    function c:DrawCatalogue(scroll)
        local m,rows=self.main,self.rows
        state.indexScroll=scroll
        local first=math.floor(scroll/ROW_HEIGHT)
        for i,row in ipairs(m.rows) do
            local found=rows[first+i];row:SetShown(found~=nil)
            row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(first+i-1)*ROW_HEIGHT)
            if found then
                local e,s=found.entry,found.summary
                row:SetEntryTitle(e.id,(e.bookmark and U.SavedIcon(true) or "")..T.Safe(found.title))
                row.icon:SetTexture(icon(e))
                local source=s.personal==0 and s.reported>0 and "[R] " or ""
                row.kind:SetText(T.Safe(source..(e.form=="world" and "World" or "Portable").." / "..e.category.." • "..found.zone))
                row:SetSelected(e.id==state.selected)
            else row:SetEntryTitle(nil,"") end
        end
    end
    function c:Refresh(preserveTop)
        if not self.main then return end
        local m=self.main;local top=preserveTop and self.rows and self.rows[math.floor(state.indexScroll/ROW_HEIGHT)+1]
        local rows,total=journal:List(state);self.rows=rows
        if top then for i,row in ipairs(rows) do if row.entry.id==top.entry.id then state.indexScroll=(i-1)*ROW_HEIGHT+state.indexScroll%ROW_HEIGHT;break end end end
        local scroll=math.max(0,math.min(state.indexScroll,math.max(0,#rows*ROW_HEIGHT-LIST_HEIGHT)))
        m.updatingList=true;m.listBody:SetHeight(math.max(LIST_HEIGHT,#rows*ROW_HEIGHT))
        m.list:SetVerticalScroll(scroll);m.list:UpdateScrollChildRect();m.list:RefreshScrollBar();m.updatingList=nil
        self:DrawCatalogue(scroll)
        m.count:SetCounts(total,#rows)
        m.empty:SetShown(#rows==0);m.empty:SetText(total==0 and "Your Treasure Journal begins empty.\n\nRecord a find, or carry an openable container. All locations describe past encounters." or "No entries match these filters.\nUse Filters > Clear to browse all known finds.")
        m.filters:SetSelected(state.category~=nil or state.zone~=nil or state.knowledge~=nil or state.bookmarks==true)
        local e=journal:Get(state.selected);local s=e and journal:Summary(e)
        m.icon:SetTexture(icon(e))
        m.name:SetText(e and T.Safe(journal:Title(e)) or "Treasure Journal")
        m.summary:SetText(e and ((e.form=="world" and "World find" or "Portable container").." • "..e.category.." • "..s.knowledge) or "A personal guide to temporary discoveries")
        local counts=s and (s.personal.." personal • "..s.reported.." reported") or "No find selected"
        local latest=s and s.last>0 and T.Date(s.last) or "Unknown"
        m.counts:SetText(counts);m.latest:SetText(latest)
        m.wideCounts:SetText(counts.."\nLatest: "..latest)
        local v=journal.encounters[state.encounter]
        m.focus:SetText(v and T.Safe(T.Outcome(v).." • "..T.Date(v.origin.at)) or "No encounter selected")
        m.bookmark:SetEnabled(e~=nil);m.bookmark:SetSaved(e and e.bookmark,e~=nil);m.bookmark:SetText("Look for again")
        m.edit:SetEnabled(v~=nil and not v.reported);m.remove:SetEnabled(v~=nil and e~=nil and v.kindID==e.id and not journal.readOnly);m.notes:SetEnabled(e~=nil)
        local zoneName;for _,p in ipairs(journal:Zones()) do if p.mapID==state.mapID then zoneName=p.zone;break end end
        m.mapZone:SetText(zoneName or "Known maps");m.scope:SetText(state.allZone and "All finds in zone" or "Selected kind")
        m.map:Render();self:RefreshDetails()
        if journal.readOnly then self:Message("Saved schema is read-only; original data is preserved.")
        elseif journal.invalid>0 then self:Message(journal.invalid.." malformed saved records preserved but omitted from this view.") end
    end
    T.InstallEditors(c)
    local function build(content)
        c.frame=content;local m=CreateFrame("Frame",nil,content);m:SetAllPoints();c.main=m
        local chest=content:CreateTexture(nil,"BACKGROUND",nil,0)
        chest:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\TreasureChestSketch.png")
        chest:SetSize(296,296)
        -- Reverse horizontal sampling so the chest side faces left.
        chest:SetTexCoord(296/320,0,0,296/320)
        chest:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",6,41)
        chest:SetAlpha(0.23)
        shell:AddBackgroundLayer(chest,1,1,1,true)
        c.chestIllustration=chest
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
            fadeStrip(5+i,41,1,296,alpha)
            fadeStrip(6,40+i,296,1,alpha)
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
        c.chestCornerFade=ns.FieldbookUI.IllustrationCornerFade(content,shell,41)
        local spine=ns.FieldbookUI.PageDivider(m)
        m.pageTitle=ns.FieldbookUI.SectionTitle(m,"Treasure Journal")
        m.directory=CreateFrame("Frame",nil,m);m.directory:SetAllPoints();local d=m.directory
        m.search=U.Search(d,70,-110,168,200);m.search:SetText(state.query)
        m.search:HookScript("OnTextChanged",function() state.query=m.search:GetText();c:Filter() end)
        m.filters=ns.FieldbookUI.FilterButton(d,244,-110,function(button)
            m.search:ClearFocus()
            c:Menu(button,function(_,root)
                local function checkbox(parent,label,key,value)
                    local item=parent:CreateCheckbox(label,function() return state[key]==value end,function()
                        state[key]=value;c:Filter()
                    end)
                    item:SetResponse(MenuResponse.Refresh)
                end
                local category=root:CreateButton("Categories")
                checkbox(category,"All categories","category",nil)
                for _,id in ipairs({"world","portable","salvage"}) do checkbox(category,categories[id],"category",id) end
                root:CreateDivider();root:CreateTitle("Filters")
                local zones=root:CreateButton("Zone / location");zones:SetScrollMode(400)
                checkbox(zones,"All locations","zone",nil)
                checkbox(zones,"Current zone","zone","@current")
                local seen={};for _,p in ipairs(journal:Zones()) do local name=p.zone
                    if name~="" and not seen[name] then seen[name]=true;checkbox(zones,T.Safe(name),"zone",name) end
                end
                local sources=root:CreateButton("Source / knowledge")
                checkbox(sources,"All sources / knowledge","knowledge",nil)
                for _,id in ipairs({"personal","reported","missing","contents"}) do checkbox(sources,knowledge[id],"knowledge",id) end
                local bookmarks=root:CreateCheckbox("Look for again",function() return state.bookmarks==true end,function()
                    state.bookmarks=not state.bookmarks;c:Filter()
                end)
                bookmarks:SetResponse(MenuResponse.Refresh)
                root:CreateDivider()
                local clear=root:CreateButton("Clear",function() c:ResetFilters() end)
                clear:SetResponse(MenuResponse.Refresh)
            end)
        end)
        m.filters.ResetFilters=function() c:ResetFilters() end
        U.StyleSelection(m.filters)
        m.sort=U.Button(d,"",270,-110,22,function(button)
            m.search:ClearFocus()
            c:Menu(button,function(_,root)
                root:CreateTitle("Sort by")
                for _,choice in ipairs({{"name","Name"},{"location","Location"},{"recent","Most recent"}}) do
                    root:CreateButton((state.sort or "name")==choice[1] and choice[2].." (selected)" or choice[2],function() state.sort=choice[1]~="" and choice[1] or nil;c:Filter() end)
                end
            end)
        end)
        m.sort:SetSize(22,22)
        for row=0,4 do
            local stroke=m.sort:CreateTexture(nil,"OVERLAY")
            stroke:SetSize(9-row*2,1);stroke:SetPoint("CENTER",0,2-row);stroke:SetColorTexture(1,0.82,0.14,1)
        end
        for _,item in ipairs({{m.filters,"Filter finds\nRight-click to reset filters."},{m.sort,"Sort"}}) do
            item[1]:SetScript("OnEnter",function(self)
                if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(item[2]);GameTooltip:Show() end
            end)
            item[1]:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        end
        m.count=ns.FieldbookUI.EntryCount(d);m.rows={}
        m.list,m.listBody=U.Scroll(d,42,-LIST_TOP,228,LIST_HEIGHT)
        U.ContactListFades(m.list,shell,d,42,-LIST_TOP)
        m.list:HookScript("OnVerticalScroll",function(self,value)
            if c.rows and not m.updatingList then c:DrawCatalogue(value or self:GetVerticalScroll()) end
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
            row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetPoint("TOPLEFT",6,-6);row.icon:SetSize(19,19)
            addCatalogueTitle(row,journal)
            row.kind=U.Label(row,"",7,-27,214,"GameFontHighlightSmall")
            row.kind:SetTextColor(1,1,1);row.kind:SetWordWrap(false)
            row:SetScript("OnClick",function(self) c:Select(self.id) end)
            m.rows[i]=row
        end
        m.empty=U.Label(d,"",49,-166,235,"GameFontHighlight");m.empty:SetWordWrap(true);m.empty:SetSpacing(5)
        m.mapOptions={}
        local function mapOption(key,label,y)
            local check=U.Check(d,label,42,y,224,function(enabled)
                journal:SetShowNodesOn(key,enabled)
                c:RefreshMapOptions()
                c.mapPins:Refresh()
            end)
            check:SetHitRectInsets(0,-224,0,0)
            local tip="Mark past world finds and recorded acquisitions with coordinates. Current availability is unknown."
            if key=="minimap" then tip=tip.." Hold Shift and hover a violet ring for details." end
            U.Tip(check,tip)
            m.mapOptions[key]=check
        end
        mapOption("worldMap","Show treasure on world map",-584)
        mapOption("minimap","Show treasure on minimap",-609)
        c:RefreshMapOptions()
        m.manual=U.Button(d,"Record a find",42,-638,250,function() c:Manual() end)
        m.icon=m:CreateTexture(nil,"ARTWORK");m.icon:SetPoint("TOPLEFT",342,-60);m.icon:SetSize(38,38)
        m.name=U.Label(m,"",390,-60,382,"GameFontNormalLarge");m.name:SetWordWrap(false)
        m.name:SetShadowColor(0,0,0,0.85);m.name:SetShadowOffset(1,-1)
        m.bookmark=U.SavedButton(m,"Look for again",782,-60,140,function() journal:Bookmark(state.selected) end)
        m.summary=U.Label(m,"",390,-86,532,"GameFontHighlightSmall");m.summary:SetWordWrap(false)
        m.availability=U.Label(m,"Current availability unknown.",702,-86,220,"GameFontNormalSmall")
        m.availability:SetJustifyH("RIGHT");m.availability:SetWordWrap(false)
        m.focus=U.Label(m,"",342,-116,490,"GameFontHighlightSmall");m.focus:SetWordWrap(false)
        m.nameHover=U.RevealClippedText(m,m.name)
        U.RevealClippedText(m,m.summary)
        m.focusHover=U.RevealClippedText(m,m.focus)
        m.newer=U.Button(m,"Newer",680,-110,73,function() c:TurnPage(-1) end)
        m.older=U.Button(m,"Older",759,-110,73,function() c:TurnPage(1) end)
        m.edit=U.Button(m,"Correct",838,-110,84,function() c:Manual(state.encounter) end)
        m.notes=U.Button(d,"Edit",42,-672,120,function() c:Notes() end)
        m.remove=U.Button(d,"Delete",174,-672,118,function() c:RemoveEncounter() end)

        U.InstallMapReader(c,shell,TABS,function(parent)
            return ns.CreateTreasureMap(parent,journal,state,function(id) c:Encounter(id) end)
        end)
        U.Label(m.side,"Past finds",0,-1,190,"GameFontNormal")
        U.Label(m.side,"Current availability unknown.",0,-22,190,"GameFontHighlightSmall")
        U.DetailDivider(m.side,-126,190)
        U.Label(m.side,"Recorded encounters",0,-143,190,"GameFontNormal")
        m.counts=U.Label(m.side,"",0,-164,190,"GameFontHighlightSmall")
        U.Label(m.side,"Latest observation",0,-199,190,"GameFontNormal")
        m.latest=U.Label(m.side,"",0,-220,190,"GameFontHighlightSmall")
        m.wideCounts=U.Label(m.wide,"",362,0,218,"GameFontHighlightSmall")
        m.wideCounts:SetWordWrap(false);U.RevealClippedText(m.wide,m.wideCounts)
        m.mapZone=U.MenuButton(m.mapControls,"Known maps",0,0,190,function(self)
            c:Menu(self,function(_,root)
                root:SetScrollMode(420)
                local selected;if not state.allZone then selected=state.selected end
                for _,p in ipairs(journal:Zones(selected)) do if p.mapID then
                    local id=p.mapID;root:CreateButton(T.Safe(p.zone).." • map "..id,function() state.mapID=id;c:Refresh() end)
                end end
            end)
        end)
        m.scope=U.Button(m.mapControls,"Selected kind",0,0,190,function() state.allZone=not state.allZone;c:Refresh() end)
        m.details,m.detailBody=c:CreateReaderScroll(m.notesOverlay);m.detailRows={}
        c:LayoutMap(0,true)
        c:LayoutMap(0,true)
        m.message=U.Label(m,"",342,-712,580,"GameFontHighlightSmall");m.message:SetWordWrap(false)
        m.messageHover=CreateFrame("Frame",nil,m)
        m.messageHover:SetPoint("TOPLEFT",m,"TOPLEFT",342,-706);m.messageHover:SetSize(580,24)
        m.messageHover:EnableMouse(true)
        m.messageHover:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_TOP");GameTooltip:SetText("Treasure capture status")
            GameTooltip:AddLine(m.message:GetText() or "",1,1,1,true);GameTooltip:Show()
        end)
        m.messageHover:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        content:SetScript("OnHide",function()
            c:SuspendMapReader()
            state.detailScroll=m.details:GetVerticalScroll();m.search:ClearFocus()
            for _,p in pairs(c.panels) do for _,input in ipairs(p.inputs or {}) do input:ClearFocus() end end
            if GameTooltip then GameTooltip:Hide() end
        end)
        c:Message(tracking.status);c:Refresh();c:RestoreScroll(state.detailScroll)
    end
    shell:RegisterSection("treasure",{title="Treasure Journal",icon=T.ICON,frameName="AzerothFieldbookTreasureSection",build=build,
        help=T.VISION.."\n\n|cffffd100Reading an entry|r\nSearch names, locations, items and notes in the catalogue on the left. Choose a find to browse Observed contents, Summary / access, Encounter history and Personal notes on the right. The arrow beside the tabs expands the reader over the map. Click again to restore it.\n\nUse Newer and Older to page through long histories. Click an item to see its encounter. You can also use your chat link shortcut on identified items. Matching names do not automatically combine different kinds.\n\n"..
            "|cffffd100Record and correct|r\nUse Record a find to choose an existing kind or create one, then record what happened. Leave the location unknown if unsure. Use player position supplies approximate coordinates for review. Enter contents only if inspected, and distinguish what you saw from what you personally recovered.\n\nChoose Map icon for a new provisional kind, or use Edit for an existing kind. Save applies your choice to all finds of that kind in the catalogue and on maps. Automatic restores the default. The choice stays private.\n\nSelect an encounter in Encounter history or on the map, then use Correct or Delete. Automatic encounters allow corrections to location, access details and notes while retaining their original contents evidence. Edit changes the kind's label, category and notes. Look for again bookmarks it.\n\n"..
            "|cffffd100Past finds|r\nUse the arrow in the top right of the map to maximise or minimise it. Zoom with the mouse wheel and drag to pan. Known maps lists recorded maps. Click Selected kind to show All finds in zone. Click a marker to open Encounter history, or click again to cycle overlapping finds.\n\nPins mark past world finds and recorded acquisitions. Current availability is unknown. Seeing or opening a container in your bags does not establish where you acquired it.\n\n"..
            "|cffffd100World map and minimap|r\nAbove Record a find, choose Show treasure on world map or Show treasure on minimap. Both start off and show all recorded finds with coordinates, regardless of the selected entry. Hover a world map marker or hold Shift and hover a violet minimap ring for details. Adjust Minimap node opacity under Options > General > Appearance.\n\n"..
            "|cffffd100Automatic capture|r\nThe journal records recognised openable bag items and world containers. Loot from a Windstone or Raw Windstone can identify the container even when autoloot dismisses its tooltip. A Windstone from a creature or quest adds no pin.\n\nFor chests, crates, coffers, strongboxes, footlockers, lockboxes, caches, barrels and sacks, the journal matches a recent object tooltip or opening interaction to a single world-object loot source. Locations are approximate player positions. Contents are partial observations and do not confirm that you recovered the items. The page status explains why a recognised container could not be captured.\n\nUse Record a find for other world finds, acquisition details, access methods and recovered quantities. Seeing an item in the journal does not establish that you still own it.\n\n"..
            "|cffffd100Reports|r\nTreasure currently has no player-facing report sending, import or export. Bestiary Share does not send Treasure records.\n\n"..
            "|cffffd100Your journal|r\nTreasure follows Account-wide tracking in Options. It starts on; turn it off to use this character's separate journal after /reload. Existing character history imports once; later changes in the two scopes stay separate.",
        onOpen=function() if c.main then c:Message(tracking.status);c:RefreshMapOptions();c:Refresh();c:RestoreScroll(state.detailScroll) end end})
    journal.onChange=function()
        if not c.main or shell.active~="treasure" or not shell:GetFrame():IsShown() or c.refreshQueued then return end
        c.refreshQueued=true
        local function refresh() c.refreshQueued=false;if shell.active=="treasure" and shell:GetFrame():IsShown() then c:Refresh(true) end end
        if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(0.1,refresh) else refresh() end
    end
    tracking.onStatus=function(message)
        if c.main and shell.active=="treasure" and shell:GetFrame():IsShown() then c:Message(message) end
    end
    return c
end
function ns.InitializeTreasure(shell,eventJournal)
    if ns.InitializationBlocked then return end
    if AzerothFieldbookTreasureDB==nil then AzerothFieldbookTreasureDB={} end
    local store=AzerothFieldbookTreasureDB
    if ns.SelectSectionStorage then store=ns.SelectSectionStorage("treasure",store) end
    local journal=ns.CreateTreasureJournal(store)
    local tracking=ns.CreateTreasureTracking(journal)
    tracking.onContentsRecorded=function(entry)
        if eventJournal and eventJournal:GetCreatureAnnouncement() and DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage("|cff80d0ffAFB:|r |cffffd100[Contents recorded]|r |cff80d0ffTreasure Journal:|r |cffffffff"..T.Safe(entry.name).."|r")
        end
    end
    return ns.CreateTreasureBook(journal,tracking,shell)
end

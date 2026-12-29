local _, ns = ...
local function textFont(base) return ns.TextSize and ns.TextSize:Font(base) or base end
local L,U=ns.Lore,ns.AtlasUI
local ROW_HEIGHT,LIST_HEIGHT=50,430
local VISIBLE_ROWS=math.ceil(LIST_HEIGHT/ROW_HEIGHT)+1
local TABS={
    {"sources","Sources",104},{"overview","Entry & notes",139},{"locations","Location",112},
    {"related","Related",97},{"reports","Reports",99},
}
local function sourceTab(row)
    if row.overview then return "overview" end
    return row.report and "reports" or "sources"
end
local icons={writing="Interface\\Icons\\INV_Misc_Book_09",landmark="Interface\\Icons\\INV_Misc_Map_01",person="Interface\\Icons\\INV_Misc_GroupLooking",mystery="Interface\\Icons\\INV_Misc_QuestionMark"}
local statusNames={unread="Unread",partial="Partial archive",complete="Complete archive",interrupted="Capture interrupted",failed="Partial archive",unsupported="Automatic full-book capture unavailable"}
local mysteryNames={open="Open",investigating="Investigating",resolved="Resolved by me"}
local natureNames={source="Preserved source text",translation="Player translation",observation="Direct observation",account="Reported account",interpretation="Personal interpretation",annotation="Annotation",paraphrase="Paraphrase",rumour="Rumour",theory="Working theory"}
local function dateText(at) return at and U.Date(at) or "Time unknown" end
local function sourceMethod(p)
    -- A later visit does not change how the page was first captured.
    if p.method=="automatic" then return "Retrieved" end
    if p.origin=="captured" and p.personallyViewed then return "Opened" end
    return "Recorded"
end
local function sourceTime(p)
    if not p.at then return "Time unknown" end
    return sourceMethod(p).." "..dateText(p.at)
end
local function sourceDate(row)
    return row.page and sourceTime(row.page) or ("Translation recorded "..dateText(row.translationAt))
end
local function nonempty(value,fallback) return type(value)=="string" and value~="" and value or fallback end
local function latestReceipt(report)
    local r=report.latestReceipt;if not r then return nil end
    return "Latest delivery — received: "..dateText(r.received).."\n"..
        (r.receivedFrom and "Received from (your record): "..r.receivedFrom or "Actual sender not recorded.")..
        "\nSender claim: "..nonempty(r.sender,"unknown").." (not authenticated)\nExported: "..dateText(r.created)
end
local function provenance(p,report,mail)
    local lines={natureNames[p.nature] or "Preserved passage"}
    if report then
        lines[#lines+1]="Origin: Received report"
        lines[#lines+1]=report.receivedFrom and "Received from (your record): "..report.receivedFrom or "Actual sender not recorded."
        lines[#lines+1]="Sender claim: "..nonempty(report.sender,"unknown").." (not authenticated)"
        lines[#lines+1]="Claimed original observer: "..nonempty(report.originalSource,"unknown")
        lines[#lines+1]="Reported source: "..nonempty(p.source,nonempty(p.sourceTitle,nonempty(report.sourceTitle,report.title or "Unknown")))
        lines[#lines+1]="Not personally encountered. Original capture claims are unverified."
        lines[#lines+1]=latestReceipt(report)
    elseif p.origin=="captured" then
        lines[#lines+1]="Origin: Captured during your encounter"
        lines[#lines+1]=p.personallyViewed and "Presented in the original reader; no claim that you read it." or "Automatically retrieved; not personally opened in the original reader."
    elseif p.origin=="reported" then
        lines[#lines+1]="Origin: Received from "..nonempty(p.sender,"unknown sender").." • not personally encountered"
    else lines[#lines+1]="Origin: Manually recorded by you" end
    if mail and not report and p.origin=="captured" and p.sender and p.sender~="" then
        lines[#lines+1]="From: "..p.sender
    elseif not report and p.source and p.source~="" then lines[#lines+1]="Source: "..p.source end
    if p.sourceTitle and p.sourceTitle~="" then lines[#lines+1]="Source title: "..p.sourceTitle end
    if p.private then lines[#lines+1]=report and "Private passage explicitly included by the sender." or "Private passage; excluded from export unless selected explicitly." end
    if p.speaker and p.speaker~="" then lines[#lines+1]="Speaker: "..p.speaker end
    if p.translation then
        lines[#lines+1]=L.TranslationLabel(p.translation)
        lines[#lines+1]='Player contribution; language and translator attribution are claims. Original text remains separately available.'
    end
    lines[#lines+1]="Method: "..(p.method=="manual" and "manual transcription / record" or p.method or "unknown").." • "..(report and dateText(p.at) or sourceTime(p))
    return table.concat(lines,"\n")
end
local TAB_INSET,MAP_SPACE,READER_HEIGHT=36,260,517
local function sourceReader(c,shell)
    local m=c.main
    local reader,body=U.Scroll(m.notesOverlay,0,-TAB_INSET,555,READER_HEIGHT)
    U.FooterFades(reader,shell,TAB_INSET+4)
    local width=550
    local function picker(tab,buttonWidth)
        return U.MenuButton(body,"",0,0,buttonWidth,function(button)
            local e=c.journal:Get(c.state.selected)
            if not e or not m.detailButtons[tab].afbSelected then return end
            c:Menu(button,function(_,root)
                root:SetScrollMode(420)
                for _,row in ipairs(c:Sources(e)) do
                    if sourceTab(row)==tab then
                        root:CreateButton(L.Safe(row.label),function() c:Page(0,row.id) end)
                    end
                end
            end)
        end)
    end
    m.sourceMenu=picker("sources",432)
    m.pagePrevious=U.Button(body,"<",440,0,51,function() c:Page(-1) end)
    m.pageNext=U.Button(body,">",499,0,51,function() c:Page(1) end)
    m.reportMenu=picker("reports",width)
    local toggle=ns.FieldbookUI.CollapseButton(body,width,160)
    toggle:SetPoint("TOPRIGHT",body,"TOPRIGHT",-5,-28)
    toggle:SetScript("OnClick",function()
        if not m.position or not m.detailButtons.sources.afbSelected then return end
        m.position.showDetails=not m.position.showDetails
        m.readerKey=nil
        c:RefreshReader(c.journal:Get(c.state.selected),"sources")
    end)
    local stamp=U.Label(body,"",0,-31,300,"GameFontDisableSmall")
    stamp:SetWordWrap(false)
    reader.sourceToggle,reader.sourceTime=toggle,stamp
    local header=U.Label(body,"",0,0,width,"GameFontHighlight")
    header:SetWordWrap(true);header:SetSpacing(3);header:SetTextColor(0.65,0.65,0.65)
    local text=U.Label(body,"",0,0,width,"GameFontHighlight")
    text:SetWordWrap(true);text:SetSpacing(4)
    local path,size,flags=text:GetFont()
    local function setBody(label,value,source,missing)
        if path and type(size)=="number" then label:SetFont(path,size+(source and 4 or 0),flags) end
        if missing then label:SetTextColor(0.94,0.65,0.43)
        elseif source then label:SetTextColor(1,1,1)
        else label:SetTextColor(0.75,0.8,0.8) end
        label:SetText(L.Safe(value or ""))
    end

    -- One measured label per page keeps long works scrollable without joining
    -- their text or losing the individual targets for narration and translation.
    reader.sourceRows={}
    local detailWidth=110
    local gold=CreateColor and CreateColor(0.86,0.72,0.47,1)
    local clear=CreateColor and CreateColor(0.86,0.72,0.47,0)
    local function refreshDetails(row)
        local visible=row.details:IsShown() and (row.meta:IsShown() or row.hoverOwner~=nil)
        row.details.caption:SetShown(visible)
        local length=width-row.title:GetWidth()-10-(visible and detailWidth+10 or 0)
        row.rule:SetShown(length>=16)
        if length>=16 then row.rule:SetSize(length,1) end
    end
    local function createSourceRow()
        local row=CreateFrame("Button",nil,body)
        row:SetWidth(width)
        row.title=U.Label(row,"",0,-2,width-detailWidth,"GameFontHighlightSmall")
        row.title:SetTextColor(0.80,0.72,0.56);row.title:SetWordWrap(true)
        row.rule=row:CreateTexture(nil,"ARTWORK")
        row.rule:SetPoint("LEFT",row.title,"RIGHT",10,0)
        if gold and row.rule.SetGradient then
            row.rule:SetTexture("Interface\\Buttons\\WHITE8X8")
            row.rule:SetGradient("HORIZONTAL",gold,clear)
        else row.rule:SetColorTexture(0.86,0.72,0.47,0.55) end
        row.details=CreateFrame("Button",nil,row)
        row.details:SetPoint("TOPRIGHT");row.details:SetSize(detailWidth,20)
        row.details.caption=U.Label(row.details,"",0,-2,detailWidth,"GameFontHighlightSmall")
        row.details.caption:SetJustifyH("RIGHT");row.details.caption:SetTextColor(0.82,0.73,0.54)
        row.details:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.meta=U.Label(row,"",0,0,width,"GameFontHighlight")
        row.meta:SetWordWrap(true);row.meta:SetSpacing(3);row.meta:SetTextColor(0.65,0.65,0.65)
        row.text=U.Label(row,"",0,0,width,"GameFontHighlight")
        row.text:SetWordWrap(true);row.text:SetSpacing(4)
        -- Keep the hit area stable as the pointer crosses from text to link.
        local function enter(self)
            row.hoverOwner=self
            refreshDetails(row)
        end
        local function leave(self)
            if row.hoverOwner==self or not row:IsVisible() then
                row.hoverOwner=nil
                refreshDetails(row)
            end
        end
        for _,target in ipairs({row,row.details}) do
            target:SetScript("OnEnter",enter)
            target:SetScript("OnLeave",leave)
            target:SetScript("OnHide",leave)
        end
        row:SetScript("OnClick",function()
            m.position.source=row.id
            c:RefreshReader(c.journal:Get(c.state.selected),"sources")
        end)
        row.details:SetScript("OnClick",function()
            local p=m.position
            if type(p.expanded)~="table" then p.expanded={} end
            p.expanded[row.id]=not p.expanded[row.id] or nil
            m.readerKey=nil
            c:RefreshReader(c.journal:Get(c.state.selected),"sources")
        end)
        return row
    end
    local function layoutSources(sources,position)
        local count,top=0,0
        local lastDate,lastMethod
        local e=sources and c.journal:Get(c.state.selected)
        for _,source in ipairs(sources or {}) do
            if source.tab=="sources" then
                count=count+1
                local row=reader.sourceRows[count]
                if not row then row=createSourceRow();reader.sourceRows[count]=row end
                row.id,row.top=source.id,top
                row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-top)
                local content,meta,lore=c:SourceText(e,source)
                local expanded=meta~=nil and type(position.expanded)=="table" and position.expanded[source.id]==true
                -- Group consecutive numbered pages by the displayed minute.
                -- Preserve a change of capture method even within the same minute.
                local page=source.number and source.page
                local date=page and page.at and dateText(page.at)
                local method=page and sourceMethod(page)
                local when
                if date and date==lastDate then
                    if method~=lastMethod then when=method end
                elseif meta then when=sourceDate(source) end
                lastDate,lastMethod=date,method
                row.title:SetText(L.Safe(source.label)..(when and ("    "..U.DetailPaint(when,"939590")) or ""))
                local space=width-(meta and detailWidth or 0)
                local span=math.ceil(row.title:GetUnboundedStringWidth() or row.title:GetStringWidth())+2
                row.title:SetWidth(math.min(space,span))
                row.details:SetShown(meta~=nil)
                row.details.caption:SetText(expanded and "Hide details" or "Show details")
                row.meta:SetShown(expanded)
                refreshDetails(row)
                local y=math.max(24,row.title:GetStringHeight()+10)
                if expanded then
                    row.meta:ClearAllPoints();row.meta:SetPoint("TOPLEFT",0,-y)
                    row.meta:SetText(L.Safe(meta));y=y+row.meta:GetStringHeight()+12
                end
                row.text:ClearAllPoints();row.text:SetPoint("TOPLEFT",0,-y)
                setBody(row.text,lore or content,meta~=nil,source.missing)
                row:SetHeight(math.ceil(y+row.text:GetStringHeight()));row:Show()
                top=top+row:GetHeight()+24
            end
        end
        for i=count+1,#reader.sourceRows do reader.sourceRows[i]:Hide() end
        return math.max(0,top-12)
    end
    function reader:MarkSource(id)
        local top
        for _,row in ipairs(self.sourceRows) do
            if not row:IsShown() then break end
            row.rule:SetAlpha(row.id==id and 0.68 or 0.40)
            if row.id==id then top=row.top end
        end
        return top
    end
    reader.overviewRows={}
    local function createRow()
        local row=CreateFrame("Button",nil,body)
        row:SetWidth(width)
        row.label=U.Label(row,"",0,0,width,"GameFontHighlight")
        row.label:SetWordWrap(true);row.label:SetSpacing(4)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.selected=row:CreateTexture(nil,"BACKGROUND");row.selected:SetAllPoints()
        row.selected:SetColorTexture(0.18,0.10,0.02,0.50)
        row:SetScript("OnClick",function(self)
            if self.location then c:SelectLocation(self.location)
            elseif self.reference then
                local ok,err=c.references:Open(self.reference)
                if not ok then c:Message(err) end
            end
        end)
        return row
    end
    function reader:SetText(content,metadata,lore,blocks,selected,position,allSources)
        local hasSource=metadata~=nil
        local localSource=selected and selected.tab=="sources"
        local report=selected and selected.tab=="reports"
        local top=(localSource or report) and 30 or 0
        local collapsible=localSource and hasSource
        local expanded=collapsible and position.showDetails==true
        toggle:SetShown(collapsible==true)
        stamp:SetShown(collapsible and not expanded or false)
        if collapsible then
            stamp:SetText(sourceDate(selected))
            toggle:SetWidth(expanded and width or width-math.min(stamp:GetStringWidth(),stamp:GetWidth())-10)
            toggle.caption:SetText(expanded and "Hide source details" or "Show source details")
            top=54
        end
        -- Keep report attribution visible and give missing pages no invented metadata.
        header:SetText(L.Safe(metadata or ""));header:SetShown(hasSource and (not collapsible or expanded))
        header:ClearAllPoints();header:SetPoint("TOPLEFT",0,-top)
        if header:IsShown() then top=top+header:GetStringHeight()+20 end
        text:ClearAllPoints();text:SetPoint("TOPLEFT",0,-top)
        setBody(text,hasSource and lore or content,hasSource,selected and selected.missing)
        text:SetShown(not blocks and not allSources)
        local contentHeight=layoutSources(allSources,position)
        if text:IsShown() then contentHeight=top+text:GetStringHeight()+12 end
        for i,block in ipairs(blocks or {}) do
            local row=self.overviewRows[i]
            if not row then row=createRow();self.overviewRows[i]=row end
            local label,style=row.label,block.style
            row.location,row.reference=block.location,block.reference
            local link=row.location~=nil or row.reference~=nil
            row:EnableMouse(link);row.selected:SetShown(row.location==c.state.location)
            local divider=i>1 and (link or style=="heading")
            if divider and not row.divider then row.divider=U.DetailDivider(row,9,width) end
            if row.divider then for _,line in ipairs(row.divider) do line:SetShown(divider) end end
            if divider then contentHeight=contentHeight+18 end
            local font=style=="title" and "GameFontNormalLarge" or style=="heading" and "GameFontNormal" or "GameFontHighlight"
            label:SetFontObject(textFont(font))
            if style=="title" then label:SetTextColor(1,0.82,0.14)
            elseif style=="heading" then label:SetTextColor(0.33,0.87,0.93)
            elseif style=="metadata" then label:SetTextColor(0.6,0.63,0.63)
            else label:SetTextColor(0.85,0.85,0.8) end
            label:SetText(link and (U.DetailPaint(block.title,"ffd100").."\n"..L.Safe(block.text)) or L.Safe(block.text))
            row.top=contentHeight
            row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-row.top)
            row:SetHeight(math.ceil(label:GetStringHeight())+(link and 6 or 0));row:Show()
            contentHeight=contentHeight+row:GetHeight()+(style=="heading" and 6 or 10)
        end
        for i=(blocks and #blocks or 0)+1,#self.overviewRows do
            local row=self.overviewRows[i];row:Hide();row.location=nil;row.reference=nil
        end
        body:SetHeight(math.max(1,contentHeight))
        self:UpdateScrollChildRect();self:RefreshScrollBar()
    end
    function reader:ShowLocation(index)
        local row=self.overviewRows[index]
        if not row or row.location~=index then return end
        local offset=self:GetVerticalScroll()
        if row.top<offset or row.top+row:GetHeight()>offset+self:GetHeight() then
            self:SetVerticalScroll(row.top);self:RefreshScrollBar()
        end
    end
    reader.text=text;reader.header=header
    return reader
end
function ns.CreateLoreBook(journal,tracking,shell,references)
    local state=journal.state
    state.query=type(state.query)=="string" and state.query or ""
    state.offset=L.Integer(state.offset,0,L.MAX_ENTRIES) and state.offset or 0
    state.indexScroll=L.Integer(state.indexScroll,0,1000000) and state.indexScroll or state.offset*ROW_HEIGHT
    state.view="entry"
    state.reading=type(state.reading)=="table" and state.reading or {}
    state.location=L.Integer(state.location,1,L.MAX_LOCATIONS) and state.location or 1
    local c={journal=journal,tracking=tracking,shell=shell,state=state,panels={},references=references or ns.CreateLoreReferences(journal,shell)}
    function c:Message(message) if self.main then self.main.message:SetText(L.Safe(message or "")) end end
    function c:Menu(button,build)
        if MenuUtil and type(MenuUtil.CreateContextMenu)=="function" then MenuUtil.CreateContextMenu(button,build)
        else self:Message("This client does not expose the supported menu control.") end
    end
    function c:Remember()
        local m=self.main
        if not m or not m.position then return end
        m.position.scroll=m.reader:GetVerticalScroll()
        if m.position.source then m.reading.scroll=m.position.scroll end
    end
    function c:Filter() state.offset=0;state.indexScroll=0;self:Refresh() end
    function c:ResetFilters()
        state.kind=nil;state.zone=nil;state.origin=nil;state.revisit=nil;state.status=nil;state.completeness=nil;state.sort=nil
        state.query="";self.main.search:SetText("");self:Filter()
    end
    function c:Select(id)
        local e=journal:Get(id);if not e then return end
        id=e.id
        if state.selected~=id then
            state.selected=id;state.location=1;local locations=L.VisibleLocations(e);state.mapID=locations[1] and locations[1].mapID
            self.main.map.placing=false
        end
        self:Refresh()
    end
    function c:SelectTab(key)
        local tab=self.main.detailButtons[key]
        if not tab or not tab:IsEnabled() or tab.afbSelected then return end
        self:RefreshReader(journal:Get(state.selected),key)
    end
    function c:SetView(view)
        -- Existing callers can still move between a location and the last page.
        if view=="location" then self:SelectTab("locations")
        else
            local r=self.main.reading
            if r then self:Page(0,r.source) end
        end
    end
    function c:SelectLocation(index)
        local e=journal:Get(state.selected)
        local p=self.locations[index];if not e or not p then return end
        state.location=index;state.mapID=p.mapID
        self.main.map.placing=false
        self:RefreshMap(e)
        self:RefreshReader(e,"locations")
        self.main.reader:ShowLocation(index)
    end
    function c:Sources(e)
        local rows={{id="overview",label="Entry & notes",overview=true}}
        local keys={};for key in pairs(e.pages or {}) do keys[#keys+1]=key end
        for _,number in ipairs(journal:WritingSummary(e).missing) do keys[#keys+1]=number end
        table.sort(keys,function(a,b) if type(a)==type(b) then return a<b end;return type(a)=="number" end)
        for _,key in ipairs(keys) do
            rows[#rows+1]={id="page:"..key,label=type(key)=="number" and ("Page "..key..(not e.pages[key] and " — missing" or "")) or "Page order unknown",page=e.pages[key],missing=not e.pages[key],number=type(key)=="number" and key}
        end
        local function passage(p,id,label,report)
            rows[#rows+1]={id=id,label=p.translation and L.TranslationLabel(p.translation) or label,page=p,report=report}
            if p.translation then rows[#rows+1]={id=id..':original',label='Original for '..L.TranslationLabel(p.translation),translationOriginal=p.translation,translationAt=p.at,report=report} end
        end
        for i,p in ipairs(e.passages or {}) do passage(p,"passage:"..(p.id or i),"Passage "..i.." • "..(natureNames[p.nature] or "Source")) end
        for index,report in ipairs(e.reports or {}) do
            rows[#rows+1]={id="report:"..index,label="Received report "..index.." • source & selected annotations",report=report}
            for i,p in ipairs(report.pages or {}) do rows[#rows+1]={id="report:"..index..":page:"..i,label="Report "..index.." • "..(p.number and "page "..p.number or "page order unknown"),page=p,report=report} end
            for i,p in ipairs(report.passages or {}) do passage(p,"report:"..index..":passage:"..i,"Report "..index.." • passage "..i,report) end
        end
        return rows
    end
    function c:Overview(e)
        local lines={L.kinds[e.kind]..(e.subtype~="" and " • "..e.subtype or ""),"Created "..dateText(e.created).." • Updated "..dateText(e.updated)}
        if e.firstEncounter then lines[#lines+1]="First encounter "..dateText(e.firstEncounter).." • Last encounter "..dateText(e.lastEncounter) end
        if e.sourceTitle and e.sourceTitle~="" then lines[#lines+1]="Observed source title: "..e.sourceTitle end
        if e.kind=="writing" then
            local s=journal:WritingSummary(e)
            if L.InventoryItemID(e) then lines[#lines+1]="Inventory item. The pin shows your first recorded reading position." end
            lines[#lines+1]=(statusNames[s.status] or "Partial archive").." • Pages captured: "..s.captured..(s.last and s.first==1 and " / "..s.last or " • total unknown")
            if #s.missing>0 then lines[#lines+1]="Missing pages: "..table.concat(s.missing,", ") end
            if s.reason and s.reason~="" then lines[#lines+1]="Capture detail: "..s.reason end
            if e.variantOf then lines[#lines+1]="Content variant of "..e.variantOf..". Conflicting text is preserved separately." end
            if s.status=="unread" then
                lines[#lines+1]="Open the item to archive its pages."
            else
                lines[#lines+1]="The archive preserves the original text. Its claims remain unverified."
            end
        elseif e.kind=="mystery" then lines[#lines+1]="Status: "..(mysteryNames[e.status] or "Open").." • your investigation" end
        if e.description and e.description~="" then lines[#lines+1]="Your description / observations (private)\n"..e.description end
        if e.theory and e.theory~="" then lines[#lines+1]="Your working theory (private)\n"..e.theory end
        if e.nextStep and e.nextStep~="" then lines[#lines+1]="Next step (private)\n"..e.nextStep end
        if e.notes and e.notes~="" then lines[#lines+1]="Your personal notes (private)\n"..e.notes end
        if #e.tags>0 then lines[#lines+1]="Tags: "..table.concat(e.tags,", ") end
        if e.revisit then lines[#lines+1]="Revisit / follow up flagged" end
        if #e.passages>0 then lines[#lines+1]="Passages and observations in Sources: "..#e.passages end
        if #(e.reports or {})>0 then lines[#lines+1]="Received reports: "..#e.reports..". Open Reports to inspect source claims and shared annotations." end
        local blocks={}
        local headings={
            ["Your description / observations (private)"]=true,["Your working theory (private)"]=true,
            ["Next step (private)"]=true,["Your personal notes (private)"]=true,
        }
        for i,value in ipairs(lines) do
            local heading,body=value:match("^([^\n]+)\n(.*)$")
            if heading and headings[heading] then
                blocks[#blocks+1]={text=heading,style="heading"}
                blocks[#blocks+1]={text=body,style="body"}
            else blocks[#blocks+1]={text=value,style=i==1 and "title" or "metadata"} end
        end
        return table.concat(lines,"\n\n"),nil,nil,blocks
    end
    function c:SourceText(e,row)
        if row.overview then return self:Overview(e) end
        if row.missing then return "This page has not been preserved." end
        if row.translationOriginal then
            local t=row.translationOriginal
            local metadata='Original supplied with translation\n'..t.sourceTitle..'\n'..L.TranslationLabel(t)..
                (row.report and '\nReceived with a player report; not personally encountered or independently verified.' or '\nExact source text selected when this translation was recorded.')
            if not row.report then metadata=metadata..'\nTranslation recorded '..dateText(row.translationAt) end
            local text=L.Plain(t.sourceRaw);return metadata..'\n\n'..text,metadata,text
        end
        if row.page then
            local p=row.page
            local source=row.report or e
            local metadata=provenance(p,row.report,L.IsMail(source))
            if source.subtype and source.subtype~="" then metadata=metadata.."\nSource type: "..source.subtype end
            if not row.report then
                local itemID=L.InventoryItemID(e)
                if itemID then metadata=metadata.."\nSource item ID: "..itemID.." (inventory item)" end
            end
            local lore=p.raw=="" and "[This source page was empty.]" or L.Plain(p.raw or "")
            return metadata.."\n\n"..lore,metadata,lore
        end
        local r=row.report;local lines={row.label,r.receivedFrom and "Received from (your record): "..r.receivedFrom or "Actual sender not recorded.",
            "Sender claim: "..nonempty(r.sender,"unknown").." (not authenticated)","Claimed original observer: "..nonempty(r.originalSource,"unknown"),"Received: "..dateText(r.received),
            "Reported source: "..nonempty(r.sourceTitle,nonempty(r.title,"Unknown")),"Not personally encountered. Sender and original observer claims are not independently verified."}
        lines[#lines+1]=latestReceipt(r)
        for _,key in ipairs({"description","notes","theory","nextStep"}) do
            local value=r.annotations and r.annotations[key]
            if value and value~="" then lines[#lines+1]="Reported "..key.." (sender explicitly included)\n"..value end
        end
        for _,p in ipairs(r.locations or {}) do lines[#lines+1]="Reported: "..L.LocationLabel(p) end
        for _,ref in ipairs(r.references or {}) do lines[#lines+1]="Reference only: "..(ref.label or ref.name or "Unknown") end
        return table.concat(lines,"\n\n")
    end
    function c:LocationRows()
        local blocks,lines={},{}
        for i,p in ipairs(self.locations) do
            local title=L.LocationLabel(p)
            local details={}
            if not p.reported and L.IsInventoryRead(nil,p) then
                local label=L.Position(p) and p.source=="" and "Player position when opened" or "Opened"
                details[#details+1]=label.." "..dateText(p.at)
            end
            if p.sender then details[#details+1]="Received from: "..p.sender end
            if p.senderClaim then details[#details+1]="Sender claim (not authenticated): "..p.senderClaim end
            if p.source and p.source~="" then details[#details+1]="Source: "..p.source end
            if p.note and p.note~="" then details[#details+1]=p.note end
            if #details==0 then details[1]=p.mapID and "Map "..p.mapID or "No map recorded." end
            local text=table.concat(details,"\n")
            blocks[i]={location=i,title=title,text=text}
            lines[i]=title.."\n"..text
        end
        if #blocks==0 then
            if L.InventoryItemID(journal:Get(state.selected)) then
                return "Inventory item. Open it from your bags to record your reading position."
            end
            return "Add an observation or deliberately place a landmark. A mentioned place does not create a discovered location."
        end
        return table.concat(lines,"\n\n"),nil,nil,blocks
    end
    function c:RelatedRows(e)
        local blocks,lines={},{}
        for i,ref in ipairs(e.links) do
            local current,section=self.references:Resolve(ref)
            local title=(ref.label or ref.name or current.name or "Reference")..(current.missing and " [unavailable]" or "")
            local text=section..(ref.explanation and ref.explanation~="" and "\n"..ref.explanation or "")
            blocks[i]={reference=ref,title=title,text=text}
            lines[i]=title.."\n"..text
        end
        if #blocks==0 then return "Use Manage links to connect this entry to evidence in the Fieldbook." end
        return table.concat(lines,"\n\n"),nil,nil,blocks
    end
    function c:Page(delta,id)
        local e=journal:Get(state.selected);if not e then return end
        local sources=self:Sources(e)
        local selected=id or (self.main.reading and self.main.reading.source)
        for i,row in ipairs(sources) do
            if row.id==selected then
                local target=sources[i+(delta or 0)]
                if target and sourceTab(target)==sourceTab(row) then self:RefreshReader(e,sourceTab(target),target.id,sources) end
                return
            end
        end
    end
    function c:UpdateSpokenButton()
        local m=self.main;if not m or not m.spoken then return end
        local available,playing=false,false
        if ns.LoreSpoken then available,playing=ns.LoreSpoken:Status(self.spokenTarget) end
        m.spoken:SetShown(available)
        m.spoken.play:SetShown(not playing);m.spoken.stop:SetShown(playing)
        local width=available and 482-m.spoken:GetWidth()-8 or 482
        m.name:SetWidth(available and math.min(m.name:GetUnboundedStringWidth() or m.name:GetStringWidth(),width) or width)
    end
    function c:RefreshSpoken(e,row,sources)
        self.spokenTarget=nil
        if ns.LoreSpoken and e then
            if row and row.overview then
                for _,source in ipairs(sources) do
                    self.spokenTarget=ns.LoreSpoken:Resolve(e,source)
                    if self.spokenTarget then break end
                end
            else self.spokenTarget=ns.LoreSpoken:Resolve(e,row) end
        end
        self:UpdateSpokenButton()
    end
    -- Keep the old source ID and offset for existing saves and the translation
    -- editor. Each tab also remembers its own position for this particular entry.
    function c:RefreshReader(e,requested,sourceID,sources)
        self:Remember()
        local m=self.main
        sources=sources or (e and self:Sources(e) or {})
        local byID,first={},{}
        for index,row in ipairs(sources) do
            row.index=index;row.tab=sourceTab(row)
            byID[row.id]=row
            first[row.tab]=first[row.tab] or row
        end
        local tabs=m.detailButtons
        tabs.overview:SetEnabled(e~=nil)
        tabs.sources:SetEnabled(first.sources~=nil)
        tabs.reports:SetEnabled(first.reports~=nil)
        tabs.locations:SetEnabled(e~=nil)
        tabs.related:SetEnabled(e~=nil)
        local r,tab,position,selected,key,content,metadata,lore,blocks,allSources
        if e then
            r=state.reading[e.id]
            if type(r)~="table" then r={};state.reading[e.id]=r end
            if type(r.tabs)~="table" then
                r.tabs={}
                local saved=byID[r.source]
                if saved then
                    r.tab=saved.tab
                    r.tabs[r.tab]={source=saved.id,scroll=r.scroll}
                end
            end
            tab=requested or r.tab
            if not tabs[tab] or not tabs[tab]:IsEnabled() then
                tab=e.kind=="writing" and sources[2] and sources[2].tab or "overview"
            end
            r.tab=tab
            if tab=="sources" and ns.LoreSettings and ns.LoreSettings.Get("loreSinglePage") then allSources=sources end
            -- Page offsets and whole-work offsets use different coordinates.
            local bookmark=allSources and "singlePage" or tab
            position=r.tabs[bookmark]
            if type(position)~="table" then position={};r.tabs[bookmark]=position end
            if not L.Number(position.scroll,0,10000000) then position.scroll=0 end
            if first[tab] then
                selected=byID[sourceID or position.source]
                if not selected or selected.tab~=tab then selected=first[tab] end
                if position.source~=selected.id then position.scroll=0;position.source=selected.id end
                r.source,r.scroll=position.source,position.scroll
                if not allSources then content,metadata,lore,blocks=self:SourceText(e,selected) end
            elseif tab=="locations" then content,metadata,lore,blocks=self:LocationRows()
            else content,metadata,lore,blocks=self:RelatedRows(e) end
            -- Any page can change when a gap is filled, even if selection stays put.
            local part=allSources and ("singlePage:"..journal.revision) or selected and selected.id or tab
            key=e.id..":"..part
        else
            content="The Atlas remembers where something is. Lorekeeper's Chronicle remembers what you found out about it—and what you still don't understand.\n\nEncounter a source, preserve its words, add your thoughts, connect your evidence and leave yourself a reason to return.\n\nAutomatic book capture works in the background. It never opens this window or changes your selected entry."
        end
        for name,button in pairs(tabs) do button:SetSelected(tab==name) end
        state.view=tab=="locations" and "location" or "entry"
        local paging=tab=="sources" and not allSources
        m.sourceMenu:SetShown(paging);m.pagePrevious:SetShown(paging);m.pageNext:SetShown(paging)
        m.reportMenu:SetShown(tab=="reports")
        if paging then m.sourceMenu:SetText(L.Safe(selected.label))
        elseif tab=="reports" then m.reportMenu:SetText(L.Safe(selected.label)) end
        m.pagePrevious:SetEnabled(paging and selected~=first.sources)
        m.pageNext:SetEnabled(paging and selected.index<#sources and sources[selected.index+1].tab=="sources")
        m.position=nil
        local location=tab=="locations"
        if m.mapArea:IsShown()~=location then
            if not location then
                m.map:CancelPan()
                m.map.placing=false
                m.place:SetText("Place landmark on map")
            end
            m.mapArea:SetShown(location)
            local inset=location and MAP_SPACE or 0
            m.reader:ClearAllPoints()
            m.reader:SetPoint("TOPLEFT",0,-TAB_INSET-inset)
            m.reader:SetHeight(READER_HEIGHT-inset)
        end
        local redraw=m.readerContent~=content or m.readerKey~=key or tab=="locations" or tab=="related"
        if redraw then
            m.reader:SetText(content,metadata,lore,blocks,selected,position,allSources)
            m.readerContent=content;m.readerKey=key
        end
        local top=allSources and m.reader:MarkSource(selected.id)
        -- Jump to explicit targets (such as a newly saved translation). Clicking
        -- a visible page just selects it without moving the reader.
        local jump=sourceID and top
        if redraw or jump then
            m.reader:SetVerticalScroll(jump or (position and position.scroll) or 0)
            m.reader:RefreshScrollBar()
        end
        m.reading,m.position=r,position
        if jump then self:Remember() end
        self:RefreshSpoken(e,selected,sources)
    end
    function c:DrawIndex(scroll)
        local m,rows=self.main,self.rows
        state.indexScroll=scroll
        local first=math.floor(scroll/ROW_HEIGHT)
        for i,row in ipairs(m.rows) do
            local e=rows[first+i];row:SetShown(e~=nil)
            row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(first+i-1)*ROW_HEIGHT)
            if e then
                local mail=L.IsMail(e)
                row.icon:SetTexture(mail and L.MAIL_ICON or icons[e.kind]);row:SetSelected(e.id==state.selected)
                local text=mail and "Mail" or L.kinds[e.kind]
                if mail then
                    local page=e.pages and e.pages[1]
                    text=text.." • "..nonempty(page and page.sender,"Unknown sender")
                elseif e.kind=="writing" then
                    local summary=journal:WritingSummary(e)
                    text=text.." • "..(summary.status=="unread" and "Unread" or summary.complete and "complete" or "partial")
                end
                if e.kind=="mystery" then text=text.." • "..(mysteryNames[e.status] or "Open") end
                if e.revisit then text=text.." • revisit" end
                if #(e.reports or {})>0 then text=text.." • reports" end
                row.context:SetText((L.IsAutomatic(e) and "|cff80d0ff[A]|r " or "")..L.Safe(text))
                -- Changing a hovered title refreshes its tooltip immediately.
                row:SetEntryTitle(e.id,L.Safe(journal:Title(e)))
            else row:SetEntryTitle(nil,"") end
        end
    end
    function c:RefreshMap(e)
        local m=self.main
        local p=self.locations[state.location]
        if not p then state.location=1;p=self.locations[1] end
        -- A first captured location can arrive while its entry is already open.
        if p and not state.mapID then state.mapID=p.mapID end
        m.locationMenu:SetText(p and L.Safe(L.LocationLabel(p)) or "No recorded location")
        m.locationMenu:SetEnabled(p~=nil)
        local position=p and (p.x and p.y and string.format("%.2f, %.2f",p.x/100,p.y/100) or "Coordinates unknown")
        if p and not p.reported and L.IsInventoryRead(e,p) then position="Inventory item\n"..position end
        m.locationDescription:SetText(p and (position..(p.note and p.note~="" and "\n"..p.note or ""))
            or "Add a location or keep this entry as text.",m.locationKey~=(p and p.id))
        m.locationKey=p and p.id
        m.mapZone:SetText(state.mapID and "Map "..state.mapID or "Choose map")
        if not e then m.map.placing=false end
        m.map:Render()
        m.place:SetText(m.map.placing and "Cancel placement" or "Place landmark on map")
    end
    function c:Refresh()
        if not self.main then return end
        local m=self.main
        local rows=journal:List(state);self.rows=rows
        local scroll=math.max(0,math.min(state.indexScroll,math.max(0,#rows*ROW_HEIGHT-LIST_HEIGHT)))
        m.updatingList=true;m.listBody:SetHeight(math.max(LIST_HEIGHT,#rows*ROW_HEIGHT))
        m.list:SetVerticalScroll(scroll);m.list:UpdateScrollChildRect();m.list:RefreshScrollBar();m.updatingList=nil
        self:DrawIndex(scroll)
        m.empty:SetShown(#rows==0);m.empty:SetText(next(journal.entries) and "No matching entries.\nTry clearing the filters." or
            "Your archive begins empty.\n\nOpen supported readable lore to preserve it, or record a writing, landmark, person or mystery.")
        local usage=journal:StorageStatus();m.capacity:SetText(usage)
        m.count:SetCounts(#journal:List(),#rows)
        local filters=0;for _,key in ipairs({"kind","zone","origin","revisit","status","completeness"}) do if state[key] then filters=filters+1 end end
        m.filters:SetSelected(filters>0)
        local e=journal:Get(state.selected);m.name:SetText(e and L.AutomaticLabel(journal:Title(e),L.IsAutomatic(e)) or "Your personal archive")
        for _,control in ipairs({m.deleteButton,m.edit,m.revisit,m.more,m.addLocation,m.place}) do
            control:SetEnabled(e~=nil and not journal.readOnly)
        end
        m.related:SetEnabled(e~=nil)
        m.revisit:SetText(e and e.revisit and "Revisit: Yes" or "Revisit: No")
        local previous=self.locations and self.locations[state.location]
        self.locations=L.VisibleLocations(e)
        -- Personal captures are listed before reports. Keep the selected report
        -- even if a new observation has shifted its row in the list.
        if previous and previous.reported and e and m.locationEntry==e.id and m.locationKey==previous.id then
            for i,p in ipairs(self.locations) do if p.id==previous.id then state.location=i;break end end
        end
        m.locationEntry=e and e.id
        self:RefreshMap(e)
        self:RefreshReader(e)
        if journal.readOnly then self:Message("Unsupported Lore save: read-only view. Original saved data is untouched.")
        elseif journal.invalid>0 then self:Message(journal.invalid.." malformed saved entries are preserved but excluded from this view.") end
    end
    L.InstallEditors(c)
    local function build(content)
        c.frame=content
        -- Original-facing inscription book in the lower-left paper corner.
        local loreBook=content:CreateTexture(nil,"BACKGROUND",nil,0)
        loreBook:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\LoreInscriptionBookSketch.png")
        loreBook:SetSize(296,296)
        loreBook:SetTexCoord(24/320,1,0,296/320)
        loreBook:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",6,61)
        loreBook:SetAlpha(0.23)
        shell:AddBackgroundLayer(loreBook,1,1,1,true)
        c.loreBookIllustration=loreBook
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
            fadeStrip(5+i,61,1,296,alpha)
            fadeStrip(6,60+i,296,1,alpha)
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
        c.loreBookCornerFade=ns.FieldbookUI.IllustrationCornerFade(content,shell,61)
        -- Taller loose-paper sketch disappears into the lower-right window edge.
        local papers=content:CreateTexture(nil,"BACKGROUND",nil,0)
        papers:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\LorePaperStackSketch.png")
        papers:SetSize(380,420)
        papers:SetPoint("BOTTOMRIGHT",content,"BOTTOMRIGHT",-6,6)
        papers:SetAlpha(0.23)
        shell:AddBackgroundLayer(papers,1,1,1,true)
        c.paperStackIllustration=papers
        local paperFades={}
        local function rightFade(offset,y,width,height,alpha)
            local strip=content:CreateTexture(nil,"BACKGROUND",nil,4)
            strip:SetPoint("BOTTOMRIGHT",content,"BOTTOMRIGHT",-6-offset,y)
            strip:SetSize(width,height)
            strip:SetTexture("Interface\\AddOns\\AzerothFieldbook\\Artwork\\ParchmentBook.png")
            strip:SetAlpha(alpha)
            shell:AddBackgroundLayer(strip,0.504,0.504,0.48888)
            paperFades[#paperFades+1]={texture=strip,offset=offset,y=y,width=width,height=height}
        end
        for i=0,79 do
            local t=i/79
            local alpha=1-t*t*t*(t*(6*t-15)+10)
            rightFade(i,6,1,420,alpha)
            rightFade(0,6+i,380,1,alpha)
        end
        local function updatePaperFade()
            local width,height=content:GetWidth()-8,content:GetHeight()-15
            if width<=0 or height<=0 then return end
            for _,fade in ipairs(paperFades) do
                local x=content:GetWidth()-12-fade.offset-fade.width
                local y=fade.y-6
                fade.texture:SetTexCoord(x/width,(x+fade.width)/width,
                    1-(y+fade.height)/height,1-y/height)
            end
        end
        content:HookScript("OnSizeChanged",updatePaperFade)
        updatePaperFade()
        c.paperStackEdgeFades=paperFades
        local m=CreateFrame("Frame",nil,content);m:SetAllPoints();c.main=m
        local spine=ns.FieldbookUI.PageDivider(m)
        m.pageTitle=ns.FieldbookUI.SectionTitle(m,"Lorekeeper's Chronicle")
        m.search=U.Search(m,70,-110,168,200);m.search:SetText(state.query)
        m.search:HookScript("OnTextChanged",function() state.query=m.search:GetText();c:Filter() end)
        m.filters=ns.FieldbookUI.FilterButton(m,244,-110,function(button)
            m.search:ClearFocus()
            c:Menu(button,function(_,root)
                -- Each submenu owns one state key; other groups retain their selection.
                local function checkbox(parent,label,key,value)
                    local item=parent:CreateCheckbox(label,function() return state[key]==value end,function()
                        state[key]=value;c:Filter()
                    end)
                    item:SetResponse(MenuResponse.Refresh)
                    return item
                end
                local kinds=root:CreateButton("Entry Kinds")
                checkbox(kinds,"All entry kinds","kind",nil)
                for _,kind in ipairs({"writing","landmark","person","mystery"}) do checkbox(kinds,L.kinds[kind],"kind",kind) end
                root:CreateDivider();root:CreateTitle("Filters")
                local zones=root:CreateButton("Zone / location");zones:SetScrollMode(420)
                checkbox(zones,"All recorded zones","zone",nil)
                local all={};for _,e in pairs(journal.entries) do
                    for _,p in ipairs(L.LocalLocations(e)) do if p.zone~="" then all[p.zone]=true end end
                    for _,r in ipairs(e.reports or {}) do for _,p in ipairs(r.locations or {}) do if p.zone and p.zone~="" then all[p.zone]=true end end end
                end
                local names={};for name in pairs(all) do names[#names+1]=name end;table.sort(names)
                for _,name in ipairs(names) do checkbox(zones,L.Safe(name),"zone",name) end
                local origin=root:CreateButton("Origin")
                for _,row in ipairs({{"","Any origin"},{"captured","Captured in your interaction"},{"manual","Manually recorded"},{"reported","Received reports"}}) do
                    checkbox(origin,row[2],"origin",row[1]~="" and row[1] or nil)
                end
                local revisit=root:CreateCheckbox("Only revisit / follow up",function() return state.revisit==true end,function() state.revisit=not state.revisit or nil;c:Filter() end)
                revisit:SetResponse(MenuResponse.Refresh)
                local complete=root:CreateButton("Writing completeness")
                checkbox(complete,"Any","completeness",nil)
                for _,key in ipairs({"unread","complete","partial","interrupted","unsupported"}) do checkbox(complete,statusNames[key],"completeness",key) end
                local status=root:CreateButton("Mystery status")
                checkbox(status,"Any","status",nil)
                for _,key in ipairs({"open","investigating","resolved"}) do checkbox(status,mysteryNames[key],"status",key) end
                root:CreateDivider()
                local clear=root:CreateButton("Clear",function() c:ResetFilters() end)
                clear:SetResponse(MenuResponse.Refresh)
            end)
        end)
        m.filters.ResetFilters=function() c:ResetFilters() end
        U.StyleSelection(m.filters)
        m.sort=U.Button(m,"",270,-110,22,function(button)
            m.search:ClearFocus()
            c:Menu(button,function(_,root)
                root:CreateTitle("Sort by")
                for _,choice in ipairs({{"","Title"},{"newest","Recently added"},{"updated","Recently updated"}}) do
                    root:CreateButton((state.sort or "")==choice[1] and choice[2].." (selected)" or choice[2],function() state.sort=choice[1]~="" and choice[1] or nil;c:Filter() end)
                end
            end)
        end)
        m.sort:SetSize(22,22)
        for row=0,4 do
            local stroke=m.sort:CreateTexture(nil,"OVERLAY")
            stroke:SetSize(9-row*2,1);stroke:SetPoint("CENTER",0,2-row);stroke:SetColorTexture(1,0.82,0.14,1)
        end
        for _,item in ipairs({{m.filters,"Filter entries\nRight-click to reset filters."},{m.sort,"Sort"}}) do
            item[1]:SetScript("OnEnter",function(self)
                if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(item[2]);GameTooltip:Show() end
            end)
            item[1]:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        end
        m.rows={}
        m.list,m.listBody=U.Scroll(m,42,-173,228,LIST_HEIGHT)
        U.ContactListFades(m.list,shell,m,42,-173)
        m.list:HookScript("OnVerticalScroll",function(self,value)
            if c.rows and not m.updatingList then c:DrawIndex(value or self:GetVerticalScroll()) end
        end)
        local function scrollList(_,delta)
            m.list:SetVerticalScroll(math.max(0,math.min(m.listBody:GetHeight()-LIST_HEIGHT,m.list:GetVerticalScroll()-delta*ROW_HEIGHT)))
        end
        m.list:EnableMouseWheel(true);m.list:SetScript("OnMouseWheel",scrollList)
        for i=1,VISIBLE_ROWS do
            local row=CreateFrame("Button",nil,m.listBody,"BackdropTemplate");row:SetPoint("TOPLEFT",0,-(i-1)*ROW_HEIGHT);row:SetSize(228,49)
            row:EnableMouseWheel(true);row:SetScript("OnMouseWheel",scrollList)
            ns.FieldbookUI.StyleMenuRow(row)
            row.divider=ns.FieldbookUI.EntryDivider(row,1,228)
            for _,line in ipairs(row.divider) do line:SetShown(i>1) end
            row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetPoint("TOPLEFT",7,-9);row.icon:SetSize(20,20)
            row.context=U.Label(row,"",33,-28,188,"GameFontHighlightSmall");row.context:SetWordWrap(false)
            row.context:SetTextColor(1,1,1)
            U.AddEntryTitle(row,33,188,27,2,function(owner)
                if not GameTooltip then return end
                GameTooltip:SetOwner(owner,"ANCHOR_RIGHT");GameTooltip:SetText(owner.name:GetText())
                GameTooltip:AddLine(owner.context:GetText(),1,1,1,true);GameTooltip:Show()
            end)
            row:SetScript("OnClick",function(self) if self.id then c:Select(self.id) end end);m.rows[i]=row
        end
        m.empty=U.Label(m,"",46,-184,242,"GameFontHighlight");m.empty:SetWordWrap(true)
        m.capacity=U.Label(m,"",42,-701,250,"GameFontDisableSmall")
        m.capacity:SetWordWrap(false)
        m.capacityHover=CreateFrame('Frame',nil,m);m.capacityHover:SetPoint('TOPLEFT',42,-699);m.capacityHover:SetSize(250,20)
        m.capacityHover:EnableMouse(true)
        m.capacityHover:SetScript('OnEnter',function(self)
            if GameTooltip then
                local title,detail=journal:StorageStatus()
                GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText(title);GameTooltip:AddLine(detail,1,1,1,true);GameTooltip:Show()
            end
        end)
        m.capacityHover:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
        m.count=ns.FieldbookUI.EntryCount(m)
        m.new=U.MenuButton(m,"Record…",42,-638,120,function(button)
            c:Menu(button,function(_,root)
                for _,row in ipairs({{"writing","Transcribe writing"},{"landmark","Record Landmark"},{"person","Manual person"},{"mystery","Create Mystery"}}) do root:CreateButton(row[2],function() c:Edit(row[1]) end) end
                root:CreateDivider();root:CreateButton("Record current Person",function()
                    local e,err=tracking:RecordPerson();if e then c:Select(e.id) else c:Message(err or "No supported NPC. Use Manual person.") end
                end)
                root:CreateButton("Capture / retry current text",function()
                    local ok,err=tracking:CaptureCurrent();c:Message(err or (ok and "Capture requested. Keep the source interaction open." or "No supported readable interaction is active."));c:Refresh()
                end)
            end)
        end)
        m.savePassage=U.Button(m,"Save Passage",173,-638,119,function()
            local e,err=tracking:SavePassage();if e then c:Select(e.id) else c:Message(err or "No supported displayed dialogue. Use manual transcription.") end
        end)
        m.shareButton=U.ShareButton(m,function()
            c:Menu(m.shareButton,function(_,root)
                root:CreateButton("Export report",function() if c.reportUI then c.reportUI:OpenExport() end end)
                root:CreateButton("Import report",function() if c.reportUI then c.reportUI:OpenImport() end end)
            end)
        end)
        m.name=U.Label(m,"",342,-58,482,"GameFontNormalLarge");m.name:SetWordWrap(false)
        m.name:SetShadowColor(0,0,0,0.85);m.name:SetShadowOffset(1,-1)
        local titlePath,titleSize,titleFlags=m.name:GetFont()
        if titlePath and titleSize then m.name:SetFont(titlePath,titleSize+2,titleFlags) end
        U.RevealClippedText(m,m.name)
        m.spoken=U.Button(m,"",0,0,24,function()
            local ok,err
            if ns.LoreSpoken then ok,err=ns.LoreSpoken:Toggle(c.spokenTarget) end
            if not ok then c:Message(err) end
            c:UpdateSpokenButton()
        end)
        m.spoken:ClearAllPoints();m.spoken:SetPoint("LEFT",m.name,"RIGHT",8,0)
        m.spoken.play=m.spoken:CreateTexture(nil,"OVERLAY")
        m.spoken.play:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
        m.spoken.play:SetSize(14,16);m.spoken.play:SetPoint("CENTER",1,0)
        m.spoken.stop=m.spoken:CreateTexture(nil,"OVERLAY")
        m.spoken.stop:SetColorTexture(1,0.82,0.14,1)
        m.spoken.stop:SetSize(10,10);m.spoken.stop:SetPoint("CENTER")
        m.spoken:SetScript("OnEnter",function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(self.stop:IsShown() and "Stop Spoken narration" or "Play Spoken narration")
                GameTooltip:AddLine("Play or stop this writing's recording from the selected page. Spoken's whole-book setting may continue through later pages. Archive playback does not mark the original book found or read.",1,1,1,true)
                GameTooltip:Show()
            end
        end)
        m.spoken:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        -- Poll only this small control while the page is visible. Matching archived
        -- text happens on refresh, never on every frame or against ItemText globals.
        local spokenElapsed=0
        m:SetScript("OnUpdate",function(_,elapsed)
            spokenElapsed=spokenElapsed+elapsed
            if spokenElapsed>=0.5 then spokenElapsed=0;c:UpdateSpokenButton() end
        end)
        m:HookScript("OnSizeChanged",function() c:UpdateSpokenButton() end)
        m:RegisterEvent("ADDON_LOADED")
        m:SetScript("OnEvent",function(_,_,addon)
            if type(addon)=="string" and addon:find("^Spoken") and m:IsVisible() then c:Refresh() end
        end)
        m.edit=U.Button(m,"Edit",832,-57,90,function() c:Edit(nil,state.selected) end)
        m.revisit=U.Button(m,"Revisit: No",552,-86,153,function() local e=journal:Get(state.selected);if e then journal:Update(e.id,{revisit=not e.revisit});c:Refresh() end end)
        m.related=U.Button(m,"Manage links",713,-86,209,function() c:Relationships() end)
        m.more=U.MenuButton(m,"Sources / manage",342,-86,202,function(button)
            c:Menu(button,function(_,root)
                root:CreateButton("Add passage / transcription",function() c:Passage() end)
                root:CreateButton("Add translation of selected text",function() c:Translation() end)
                root:CreateButton("Remove manual annotation",function() c:RemovePassage() end)
                root:CreateButton("Add location",function() c:Location() end)
            end)
        end)
        m.deleteButton=U.Button(m,"Delete",174,-672,118,function()
            local e=journal:Get(state.selected);if not m:IsVisible() or not e or journal.readOnly then return end
            local id=e.id
            m.deleteForm=m.deleteForm or ns.FieldbookUI.DeletePanel(m,shell,"Delete archive entry")
            m.deleteForm:Open("Delete “"..journal:Title(e).."” and its preserved text, personal notes and reports?\n\nOther entries and linked evidence remain. This cannot be undone. You can archive this source again later.",function()
                if state.selected~=id or journal:Get(id)~=e then return nil,"Selection changed; nothing deleted." end
                local ok,err=journal:Delete(id)
                if ok then c:Refresh() end
                return ok,err
            end)
        end)
        U.InstallReaderTabs(c,shell,TABS)
        m.notesOverlay:SetPoint("TOPLEFT",342,-148)
        m.notesOverlay:SetHeight(TAB_INSET+READER_HEIGHT)
        m.mapArea=CreateFrame("Frame",nil,m.notesOverlay)
        m.mapArea:SetPoint("TOPLEFT",0,-TAB_INSET)
        m.mapArea:SetSize(580,MAP_SPACE)
        m.mapArea:Hide()
        m.side=CreateFrame("Frame",nil,m.mapArea)
        m.side:SetPoint("TOPRIGHT");m.side:SetSize(190,243)
        m.map=ns.CreateLoreMap(m.mapArea,journal,function() return state.selected,state.location,state.mapID end,
                function(index) c:SelectLocation(index) end,function(x,y)
                m.map.placing=false
                local loc={meaning="landmark",zone="",mapID=state.mapID,x=x,y=y,precision="manual",origin="manual"}
                local info=L.Read(C_Map and C_Map.GetMapInfo,state.mapID);loc.zone=type(info)=="table" and info.name or ""
                c:Location(nil,loc)
            end)
        m.map:SetFitScale(0.65)
        m.map:SetPoint("TOP",m.mapArea,"TOPLEFT",186,0)
        U.Label(m.side,"Map zone",0,0,190,"GameFontNormal")
        U.DetailDivider(m.side,-57,190)
        U.Label(m.side,"Recorded location",0,-70,190,"GameFontNormal")
        m.locationDescription=U.ReadArea(m.side,0,-120,168,49)
        m.locationMenu=U.MenuButton(m.side,"Recorded location",0,-90,190,function(button)
            c:Menu(button,function(_,root)
                root:SetScrollMode(420)
                for i,p in ipairs(c.locations) do
                    root:CreateButton(L.Safe(L.LocationLabel(p)),function() c:SelectLocation(i) end)
                end
            end)
        end)
        m.locationMenu:SetScript("OnEnter",function(self)
            local p=c.locations[state.location]
            if not GameTooltip or not p then return end
            GameTooltip:SetOwner(self,"ANCHOR_LEFT");GameTooltip:SetText(L.Safe(L.LocationLabel(p)))
            if p.note and p.note~="" then GameTooltip:AddLine(L.Safe(p.note),1,1,1,true) end
            GameTooltip:Show()
        end)
        m.locationMenu:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        m.mapZone=U.ZoneMenu(m.side,0,-21,190,function()
            local ids={};for _,e in pairs(journal.entries) do for _,p in ipairs(L.VisibleLocations(e)) do if p.mapID then ids[#ids+1]=p.mapID end end end;return ids
        end,function(id) state.mapID=id;c:RefreshMap(journal:Get(state.selected)) end)
        m.addLocation=U.MenuButton(m.side,"Locations…",0,-181,190,function(button)
            c:Menu(button,function(_,root)
                root:CreateButton("Add observation / location",function() c:Location() end)
                if c.locations[state.location] then
                    root:CreateButton("Inspect / remove selected",function() c:Location(state.location) end)
                end
            end)
        end)
        m.place=U.Button(m.side,"Place landmark on map",0,-211,190,function()
            if not state.mapID or not m.map.available then c:Message("Choose an available map first.");return end
            m.map.placing=not m.map.placing;c:RefreshMap(journal:Get(state.selected));c:Message(m.map.placing and "Click a deliberate landmark position on the map; review it before saving." or "Placement cancelled.")
        end)
        m.reader=sourceReader(c,shell);m.details=m.reader
        m.reader:HookScript("OnVerticalScroll",function() c:Remember() end)
        m.message=U.Label(m,"",342,-712,580,"GameFontHighlightSmall");m.message:SetWordWrap(false)
        U.RevealClippedText(m,m.message)
        if ns.CreateLoreReportUI then c.reportUI=ns.CreateLoreReportUI(content,journal,function() return state.selected end,function(id)
            if id then c:Select(type(id)=="table" and id.id or id) else c:Refresh() end
        end,shell) end
        content:SetScript("OnHide",function()
            c:Remember();m.search:ClearFocus();m.map.placing=false;m.map:CancelPan();m.map:SuspendPlayer()
            for _,p in pairs(c.panels) do for _,input in ipairs(p.inputs or {}) do input:ClearFocus() end end
            if GameTooltip then GameTooltip:Hide() end
        end)
        c:Refresh()
    end
    shell:RegisterSection("lore",{title="Lorekeeper's Chronicle",icon=icons.writing,frameName="AzerothFieldbookLoreSection",build=build,sharedEventLog=true,
        help=L.HELP or "Lorekeeper's Chronicle preserves writings, significant places, people and personal investigations. Use search and Filters to find known entries by kind, location or source.\n\nOpen a supported readable source to archive its text. Automatically archive readable lore and Only archive pages I open both start on in Options. Turn off the second option to request the whole accessible book where supported; keep the reader open while pages are retrieved. An interrupted capture can leave a partial archive. Automatically retrieved pages are labelled separately from pages presented to you; neither proves you read or understood them.\n\nUse Record… > Capture / retry current text for an open supported source, or Record… > Transcribe writing for a manual entry. After saving, Sources / manage > Add passage / transcription lets you enter source text. Edit keeps your description and private notes separate from that text.\n\nFor People, use Record… > Record current Person with a supported NPC selected or in conversation. Save Passage preserves the currently displayed supported gossip or quest text. Manual person and Add passage / transcription let you record other sources yourself.\n\nSources shows pages, passages and translations in one scrollable view by default. For a page selector and arrows, turn off Display Lore items on a single page in Options > Journals. Select a page heading for narration or translation. Amber notices mark known gaps. Matching times appear once per run of pages. Hover over a page to reveal Show details. In paged mode, select Show source details for the full record. Entry & notes holds your observations. Reports has its own selector for material sent to you. Open Location to browse the map and manage recorded positions. Archived text remains available away from its source and after reload. A partial archive contains only the pages actually preserved.\n\nUse Record… > Record Landmark to create a place entry. Select a pin or a row in Location to inspect a position. Use Place landmark on map to mark one deliberately. Inventory item read here marks the first recorded position where you opened an item from your bags. Rereading it leaves the pin in place. Its original location remains unknown. Approximate observation positions are distinct from landmark positions.\n\nCreate Mystery records a question, working theory, next step and status. Open evidence in Related. Use Manage links to add or remove connections. Resolved by me is your conclusion and can be reopened. Removing a link does not delete its evidence.\n\nFor a copyable report, select Share > Export report, choose the pages, passages and locations, then Prepare exact preview. Private notes and interpretations start excluded. To receive one, use Share > Import report, paste the text, Preview pasted report, then Accept reported material. Received material retains source attribution and stays separate from your own encounters; accepting it does not verify its claims.\n\nFor a player translation, share the original page with another player. They select it in their reader and use Sources / manage > Add translation of selected text. They can enter readable text or choose their own readable capture, then export Local sources with Passages / translations included. Select your original entry when importing the reply and check Attach to selected entry. Both the translation and its original snapshot remain in the reader, with language labels and translator credit. Translations are player contributions, not automatic decoding.\n\nAccount-wide tracking in Options applies to Lore too. It starts on; turn it off to use this character's separate archive after /reload. Existing character entries import once; later changes in the two scopes stay separate.",
        onOpen=function(context)
            c.main.map:Invalidate()
            if context and context.entryID and journal:Get(context.entryID) then
                if c.panel then c:ClosePanel() end
                c:Select(context.entryID)
            else c:Refresh() end
        end})
    if ns.LoreSettings then
        ns.LoreSettings.refreshReader=function()
            if c.main and c.main.detailButtons.sources.afbSelected then
                c:RefreshReader(journal:Get(state.selected),"sources")
            end
        end
    end
    local previous=journal.onChange
    journal.onChange=function(...)
        if previous then previous(...) end
        if c.main and shell.active=="lore" and shell:GetFrame():IsShown() and not c.refreshQueued then
            c.refreshQueued=true
            local function refresh() c.refreshQueued=false;if shell.active=="lore" and shell:GetFrame():IsShown() then c:Refresh() end end
            if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(0.1,refresh) else refresh() end
        end
    end
    return c
end

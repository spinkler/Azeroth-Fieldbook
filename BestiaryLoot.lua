local _, ns = ...
local function paused()
    return ns.InitializationBlocked or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("bestiary")
end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,value,second=pcall(fn,...)
    if ok and not (issecretvalue and (issecretvalue(value) or issecretvalue(second))) then return value end
end
local function readSources(slot)
    if type(GetLootSourceInfo)~="function" then return end
    local sources={pcall(GetLootSourceInfo,slot)}
    if not sources[1] then return end
    if issecretvalue then
        for i=2,#sources do if issecretvalue(sources[i]) then return end end
    end
    return sources
end
local sourceUnits={"target","mouseover","softenemy"}
local function public(v) return not (issecretvalue and issecretvalue(v)) end
local function publicTable(v) return public(v) and type(v)=="table" and not (issecrettable and issecrettable(v)) end
local function positive(v) return public(v) and type(v)=="number" and v>0 and v<=2147483647 and v==math.floor(v) end
-- Pending attempts are private to the selected store. Whole-save restores
-- must validate them before login can merge, prune or use any of the counts.
function ns.ValidQuestLootTallies(bestiary)
    local owners=bestiary.questLootTallies
    local function plain(t) return publicTable(t) and not getmetatable(t) end
    if not plain(owners) then return false end
    local totals={}
    for owner,groups in pairs(owners) do
        if (owner~=0 and not positive(owner)) or not plain(groups) then return false end
        local size=0
        for index,group in pairs(groups) do
            size=size+1
            if not positive(index) or index>#groups or not plain(group) or not plain(group.active)
                or not next(group.active) or not plain(group.creatures) then return false end
            for q,open in pairs(group.active) do
                if not positive(q) or not plain(open) then return false end
                for i,flag in pairs(open) do
                    if not positive(i) or i>64 or flag~=true then return false end
                end
            end
            for id,creature in pairs(group.creatures) do
                local entry=bestiary.entries and bestiary.entries[id]
                if not positive(id) or not plain(creature) or not plain(entry) then return false end
                for field,row in pairs(creature) do
                    if field~="loot" and field~="skinningLoot" and field~="pickpocketLoot" then return false end
                    local source=entry[field]
                    if not plain(source) or not positive(source.samples) or not plain(row) or not positive(row.samples) then return false end
                    totals[source]=(totals[source] or 0)+row.samples
                    if totals[source]>source.samples then return false end
                    for item,n in pairs(row) do
                        if item~="samples" and (not positive(item) or not positive(n) or n>row.samples) then return false end
                    end
                end
            end
        end
        if size~=#groups then return false end
    end
    return true
end
local function creatureID(guid)
    if type(guid)=="string" then return tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-%w+$")) end
end
local skinningName
local function skinningSpell(id)
    if not positive(id) then return false end
    if id==8613 or id==8617 or id==8618 or id==10768 then return true end
    local name=C_Spell and C_Spell.GetSpellName or GetSpellInfo
    skinningName=skinningName or read(name,8613)
    return type(skinningName)=="string" and skinningName~="" and read(name,id)==skinningName
end
local function recentSource(loot,key)
    if loot and loot.recent then
        for _,record in ipairs(loot.recent) do if record.guid==key then return record end end
    end
end

-- Forever's item objectives can have only localized text and counters. Match
-- the whole name, never a substring of another item or a monster objective.
local function objectiveItem(row)
    if positive(row.itemID) then return row.itemID end
    local text=row.text
    if not public(text) or type(text)~="string" or text=="" then return end
    return tonumber(text:match("|Hitem:(%d+)")) or text:match("^(.-)%s*:%s*%d+%s*/%s*%d+%s*$")
        or text:match("^(.-)%s*：%s*%d+%s*/%s*%d+%s*$") or text:match("^%d+%s*/%s*%d+%s+(.+)$") or text
end
local function readObjectives(log,id,indexItems)
    local open={}
    log.active[id]=open
    local rows=read(C_QuestLog and C_QuestLog.GetQuestObjectives,id)
    if not publicTable(rows) then return end
    for i,row in ipairs(rows) do
        if i>64 then break end
        if publicTable(row) and public(row.type) and row.type=="item" and public(row.finished) then
            if row.finished==false then open[i]=true end
            local key=indexItems and objectiveItem(row)
            if key then
                local matches=log.items[key] or {}
                matches[id]=i
                log.items[key]=matches
            end
        end
    end
end
local function questComplete(id)
    return read(C_QuestLog and C_QuestLog.IsComplete,id)==true
end
local function onQuest(id,slotActive)
    if C_QuestLog and C_QuestLog.IsOnQuest then return read(C_QuestLog.IsOnQuest,id) end
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        return positive(read(C_QuestLog.GetLogIndexForQuestID,id))
    end
    return slotActive
end
local function questLog()
    local log={active={},items={}}
    local count=read(C_QuestLog and C_QuestLog.GetNumQuestLogEntries)
    -- The first query after login may return an empty log before it loads.
    -- Explicit quest removal/turn-in events still retire the last quest.
    log.full=positive(count) and count<=256
    if not positive(count) then return log end
    for i=1,math.min(count,256) do
        local info=read(C_QuestLog.GetInfo,i)
        if not publicTable(info) or not public(info.isHeader) then log.full=false
        elseif info.isHeader then
            if not public(info.isCollapsed) or info.isCollapsed then log.full=false end
        elseif positive(info.questID) then
            readObjectives(log,info.questID,true)
            if questComplete(info.questID) or (public(info.isComplete) and info.isComplete==true) then
                log.active[info.questID]=false
            end
        else
            log.full=false
        end
    end
    return log
end
local function activeQuest(log,id,slotActive)
    -- A collapsed quest-log header can hide a row from GetInfo.
    if log.active[id]~=nil then return log.active[id] end
    if onQuest(id,slotActive)==true and not questComplete(id) then readObjectives(log,id,false)
    else log.active[id]=false end
    return log.active[id]
end
-- A quest flag without a readable match can still use an earlier verified
-- association for the same item. A contradictory quest ID cannot.
local unknownQuest={}
local function slotQuestInfo(slot)
    if type(GetLootSlotInfo)~="function" then return end
    local ok,_,name,_,_,_,_,flag,id,active=pcall(GetLootSlotInfo,slot)
    if ok then return name,flag,id,active end
end
local function slotQuests(slot,itemID,link,log)
    if not GetLootSlotInfo and not next(log.items) then return end
    local name,flag,id,active=slotQuestInfo(slot)
    if not public(flag) or not public(id) or not public(active) then return false end
    if positive(id) and not active and not flag then return end -- Starts a quest.
    if not public(name) or type(name)~="string" or name=="" then name=link:match("%[(.-)%]") end
    local matches=log.items[itemID] or log.items[name]
    if positive(id) then
        if not activeQuest(log,id,active) then return false end
        return {[id]=matches and matches[id] or 0}
    end
    if flag and not matches then return unknownQuest end
    -- Ordinary trade goods can also appear on a shopping list. A name match
    -- alone is not evidence of a quest-only drop.
    if matches and not flag then
        local instant=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if type(instant)~="function" then return end
        local valid,_,_,_,_,_,class=pcall(instant,itemID)
        if not valid or not public(class) or class~=12 then return end
    end
    if matches then
        for q in pairs(matches) do activeQuest(log,q) end
        return matches
    end
end
local function eligible(active,quests)
    if not quests then return true end
    for id,i in pairs(quests) do
        local open=active[id]
        if open and (i==0 or open[i]) then return true end
    end
    return false
end
local function countSource(record,id,rate,active)
    if record.items[id]==nil and eligible(active,rate.quests) then
        -- Zero is an eligible miss. A later snapshot may supply its item link.
        record.items[id]=0
        rate.samples=rate.samples+1
        return true
    end
end
-- Sources observed with the same unfinished objectives share a set of
-- counters. Keeping overlapping quests together lets an item match either
-- quest without ever adding the same corpse twice. No objective text, GUIDs
-- or log snapshots are saved here.
local function sameKeys(a,b)
    for k in pairs(a) do if not b[k] then return false end end
    for k in pairs(b) do if not a[k] then return false end end
    return true
end
local function groupFor(groups,active)
    for _,group in ipairs(groups) do
        local matches=sameKeys(group.active,active)
        if matches then
            for id,open in pairs(active) do
                if not sameKeys(group.active[id],open) then matches=false;break end
            end
        end
        if matches then return group end
    end
end
local function addCounts(into,from)
    for id,creature in pairs(from.creatures) do
        local target=into.creatures[id] or {}
        into.creatures[id]=target
        for field,tally in pairs(creature) do
            local row=target[field] or {}
            target[field]=row
            for k,n in pairs(tally) do row[k]=(row[k] or 0)+n end
        end
    end
end
local function pruneQuests(groups,ended,history)
    local kept,moved={},{}
    for _,group in ipairs(groups) do
        for id in pairs(ended) do group.active[id]=nil end
        if next(group.active) and next(group.creatures) then
            local existing=groupFor(kept,group.active)
            if existing then addCounts(existing,group);moved[group]=existing
            else kept[#kept+1]=group end
        else
            moved[group]=false
        end
    end
    -- A late link must update the surviving counters, never a detached group
    -- which could still refer to a previous attempt at the same quest.
    if next(moved) then
        for record,group in pairs(history) do
            if moved[group]~=nil then history[record]=moved[group] or nil end
        end
    end
    if #kept>0 then return kept end
end
local function tallySource(owners,owner,sample,log,record,loot)
    local active={}
    for id,open in pairs(log.active) do if open then active[id]=open end end
    if not next(active) then return end
    local groups=owners[owner] or {}
    owners[owner]=groups
    local group=groupFor(groups,active)
    if not group then
        group={active=active,creatures={}}
        groups[#groups+1]=group
    end
    local creature=group.creatures[sample.id] or {}
    group.creatures[sample.id]=creature
    local row=creature[sample.field] or {samples=0}
    creature[sample.field]=row
    row.samples=row.samples+1
    -- Item counters are the part already accounted for or excluded. A
    -- second quest for the same item can later cover some of these sources.
    for id in pairs(record.items) do
        if loot.rates[id].quests then row[id]=(row[id] or 0)+1 end
    end
    return group
end
local function learnQuest(loot,id,quests,history,owners,sample,record)
    loot.rates=loot.rates or {}
    local rate=loot.rates[id]
    local old=loot.items[id]
    local known=rate and rate.quests
    local scoped=known and rate or {samples=0,quests={},priorQuantity=old and old.quantity,priorDrops=old and old.drops}
    local learned=false
    for q,index in pairs(quests) do
        if not scoped.quests[q] then learned=true end
        if index>0 or not scoped.quests[q] then scoped.quests[q]=index end
    end
    if not learned then return end
    -- Includes this observation, even if its link arrived on LOOT_OPENED.
    -- Deduct prior eligible samples, unverified drops and manual resets.
    for _,groups in pairs(owners) do
        for _,group in ipairs(groups) do
            local creature=group.creatures[sample.id]
            local row=creature and creature[sample.field]
            if row and eligible(group.active,scoped.quests) then
                scoped.samples=scoped.samples+row.samples-(row[id] or 0)
                row[id]=row.samples
            end
        end
    end
    if known then
        if eligible(history[record].active,scoped.quests) then record.items[id]=0 end
        return
    end
    -- The recent-source list only protects late item links and reopens.
    for _,record in ipairs(loot.recent) do
        if not rate or record.items[id]~=nil then
            local group=history[record]
            local hadDrop=(record.items[id] or 0)>0
            record.items[id]=nil
            if group and not hadDrop and eligible(group.active,quests) then record.items[id]=0 end
        end
    end
    loot.rates[id]=scoped
    loot.items[id]=nil
end
-- Opt-in runtime trace; no saved data, chat spam or restricted-value inspection.
local diagnostics={enabled=false,rows={}}
ns.PickpocketDiagnostics=diagnostics
function diagnostics:Log(event,...)
    if not self.enabled then return end
    local parts={string.format("%.3f",read(GetTime) or 0),event}
    for i=1,select("#",...) do
        local v=select(i,...)
        if issecretvalue and issecretvalue(v) then v="<restricted>"
        elseif v==nil then v="<nil>"
        elseif type(v)=="string" then v=v:gsub("|",""):gsub("[%c]"," "):sub(1,120)
        elseif type(v)~="number" and type(v)~="boolean" then v="<"..type(v)..">" end
        parts[#parts+1]=tostring(v)
    end
    self.rows[#self.rows+1]=table.concat(parts," | ")
    if #self.rows>200 then table.remove(self.rows,1) end
end
function diagnostics:Report()
    return "Pickpocket cash trace v1 (runtime only)\n"..table.concat(self.rows,"\n")
end
function ns.StartBestiaryLoot(journal)
    if journal.lootObserver then return journal.lootObserver end
    local frame=CreateFrame("Frame")
    journal.lootObserver=frame
    local pending, buffered, moneyContext, skin, currentLog
    -- Weak keys follow the journal's existing recent-source lifetime. These
    -- references are only needed when a second snapshot supplies a late link.
    local history=setmetatable({},{__mode="k"})
    local function tallies(create)
        if journal.GetQuestLootTallies then return journal:GetQuestLootTallies(create) end
    end
    local function retire(id)
        local owners,owner=tallies()
        local groups=owners and owners[owner]
        if groups and positive(id) then owners[owner]=pruneQuests(groups,{[id]=true},history) end
    end
    local function reconcile(log)
        local owners,owner=tallies()
        local groups=owners and owners[owner]
        if not groups then return end
        local ended,checked={},{}
        for _,group in ipairs(groups) do
            for id in pairs(group.active) do
                if not checked[id] then
                    checked[id]=true
                    if not log then
                        -- QUEST_LOG_UPDATE is frequent. Only check completion
                        -- here and defer reading objective text until looting.
                        if questComplete(id) then ended[id]=true end
                    elseif log.active[id]==nil then
                        -- A collapsed header or unreadable row cannot prove removal.
                        if onQuest(id)==true then
                            if questComplete(id) then ended[id]=true;log.active[id]=false
                            else readObjectives(log,id,true) end
                        elseif log.full then ended[id]=true end
                    elseif not log.active[id] then ended[id]=true end
                end
            end
        end
        if next(ended) then owners[owner]=pruneQuests(groups,ended,history) end
    end
    local function logSnapshot()
        if not currentLog then currentLog=questLog();reconcile(currentLog) end
        -- Direct slot checks are local to this window.
        local active={}
        for id,open in pairs(currentLog.active) do active[id]=open end
        return {items=currentLog.items,active=active}
    end
    if ns.RegisterSectionVisibilityListener then
        ns.RegisterSectionVisibilityListener("bestiary",function()
            if moneyContext then moneyContext.invalid=true end
            pending,buffered,moneyContext,skin,currentLog=nil,nil,nil,nil,nil
        end)
    end
    -- Runtime-only evidence: Cash Flow still owns amounts and balance changes.
    local function clock() return read(GetTime) or 0 end
    local function discardMoney()
        diagnostics:Log("context discarded",moneyContext and moneyContext.cast,moneyContext and moneyContext.confirmed)
        if moneyContext and not (moneyContext.taken and moneyContext.confirmed) then moneyContext.invalid=true end
        moneyContext=nil
    end
    local function confirmMoney()
        if pending and pending.succeeded and moneyContext and moneyContext.cast==pending.cast
            and not moneyContext.invalid and clock()-pending.at<=3 then
            moneyContext.confirmed=true
            moneyContext.windowEvidence=pending.moneyWindow==true
            if pending.windowEvidence then moneyContext.expires=nil else moneyContext.expires=pending.at+3 end
        end
    end
    -- The next loot event must see the current target and its current death state.
    local function liveState(guid,units)
        for index,token in ipairs(sourceUnits) do
            local unit=units[index]
            if not unit then
                unit={guid=read(UnitGUID,token)}
                units[index]=unit
            end
            if unit.guid==guid then
                if not unit.checked then
                    unit.dead=read(UnitIsDead,token)
                    unit.checked=true
                end
                return unit.dead
            end
        end
    end
    ns.TakePickpocketMoneyContext=function()
        local context=moneyContext
        local available=context and not context.taken and not context.invalid
            and (not context.expires or clock()<=context.expires)
        if not available and not diagnostics.enabled then return end
        local state=context and liveState(context.guid,{})
        diagnostics:Log("cash context requested: cast/confirmed/taken/invalid/expires/alive",
            context and context.cast,context and context.confirmed,context and context.taken,
            context and context.invalid,context and context.expires,state)
        if available and state==false then
            diagnostics:Log("cash context accepted",context.cast)
            context.taken=true
            return context
        end
    end
    local function recordSample(sample)
        local entry,field,key=sample.entry,sample.field,sample.key
        if journal.entries[sample.id]~=entry then return end
        local log=sample.log or logSnapshot()
        if field~="pickpocketLoot" and (moneyContext or diagnostics.enabled) then discardMoney() end
        entry[field]=entry[field] or {samples=0,items={},recent={}}
        local loot=entry[field]
        local previous=recentSource(loot,key)
        local fresh=not previous
        local changed,newItems=false,nil
        if not previous then
            previous={guid=key,items={}}
            loot.recent[#loot.recent+1]=previous
            if #loot.recent>128 then table.remove(loot.recent,1) end
            loot.samples=loot.samples+1;changed=true
            for id,rate in pairs(loot.rates or {}) do
                if rate.quests then
                    for q in pairs(rate.quests) do activeQuest(log,q) end
                end
                countSource(previous,id,rate,log.active)
            end
            if next(log.active) then
                local owners,owner=tallies(true)
                if owners and owner then history[previous]=tallySource(owners,owner,sample,log,previous,loot) end
            end
        end
        local group=history[previous]
        -- Preserve the maximum snapshot across autoloot and repeated opens.
        for id,quantity in pairs(sample.items) do
            local quests=sample.quests and sample.quests[id]
            local rate=loot.rates and loot.rates[id]
            if quests==unknownQuest then quests=rate and rate.quests or false end
            if quests then
                if not group or not eligible(group.active,quests) then
                    quests=false
                elseif fresh or (not rate and not previous.items[id]) or previous.items[id]==0 then
                    learnQuest(loot,id,quests,history,tallies(),sample,previous)
                    rate=loot.rates[id]
                end
            end
            local old=previous.items[id]
            if quests~=false and (not rate or old~=nil) and quantity>(old or 0) then
                local item=loot.items[id]
                if not item then
                    item={quantity=0,drops=0}
                    loot.items[id]=item
                    if journal.IndexLootItem then journal:IndexLootItem(sample.id,id) end
                    if journal.onLootChanged then
                        newItems=newItems or {}
                        newItems[#newItems+1]=id
                    end
                end
                item.quantity=item.quantity+quantity-(old or 0)
                if not old or old==0 then
                    item.drops=item.drops+1
                    if group and not (rate and rate.quests) then
                        local row=group.creatures[sample.id][field]
                        row[id]=(row[id] or 0)+1
                    end
                end
                previous.items[id]=quantity;changed=true
            end
        end
        -- Loot does not change creature sorting, knowledge or combat history.
        if changed and journal.onLootChanged then journal.onLootChanged(sample.id,field,newItems) end
    end
    local function sourceSample(corpses,units,guid)
        if type(guid)~="string" or (pending and (pending.guid~=guid or pending.failed)) then return end
        if corpses[guid] then return corpses[guid] end
        local id=creatureID(guid)
        local entry=id and journal.entries[id]
        if not entry or not entry.personalEncountered then return end
        local pocket=pending~=nil
        local living=liveState(guid,units)==false
        if pocket~=living then return end
        local field=pocket and "pickpocketLoot" or "loot"
        if skin then
            if skin.name and not skin.targets and entry.name and skin.name~=entry.name then skin.conflict=true;return end
            field="skinningLoot"
        elseif not pocket and recentSource(entry.skinningLoot,guid) then
            -- Reopening an already skinned corpse is still the same skin.
            field="skinningLoot"
        end
        units.log=units.log or logSnapshot()
        local sample={id=id,entry=entry,items={},field=field,key=pending and pending.cast or guid,log=units.log}
        corpses[guid]=sample
        return sample
    end
    local function snapshot(replay)
        if pending and clock()-pending.at>3 then
            pending=nil;buffered=nil;discardMoney()
            if replay then return end -- Expired cast evidence is not a current corpse window.
        end
        if skin and clock()>skin.expires then skin=nil end
        if not replay and read(IsFishingLoot)==true then skin=nil;discardMoney();return end
        local count=replay and 0 or read(GetNumLootItems)
        diagnostics:Log("snapshot: replay/count",replay~=nil,count)
        if type(count)~="number" then
            if not replay then discardMoney() end
            return
        end
        local corpses=replay or {}
        local units={}
        local expected=pending and pending.guid or moneyContext and moneyContext.guid
        local matchingSource,moneySlot,conflictingSource=false,false,false
        for slot=1,replay and 0 or count do
            local sources=readSources(slot)
            if (pending or diagnostics.enabled) and not moneySlot and read(GetLootSlotType,slot)==2 then moneySlot=true end
            local itemID,quests
            for i=2,sources and #sources or 0,2 do
                local guid,quantity=sources[i],sources[i+1]
                if skin then
                    if not creatureID(guid) or (skin.guid and guid~=skin.guid) or (skin.targets and not skin.targets[guid]) then
                        skin.conflict=true;return
                    end
                    skin.guid=guid
                end
                if expected then
                    if guid==expected then matchingSource=true else conflictingSource=true end
                end
                local sample=sourceSample(corpses,units,guid)
                if sample and type(quantity)=="number" and quantity>0 then
                    if itemID==nil then
                        local link=read(GetLootSlotLink,slot)
                        itemID=type(link)=="string" and tonumber(link:match("item:(%d+)")) or false
                        if itemID then quests=slotQuests(slot,itemID,link,sample.log) end
                    end
                    if itemID then
                        sample.items[itemID]=(sample.items[itemID] or 0)+quantity
                        if quests~=nil then
                            sample.quests=sample.quests or {}
                            sample.quests[itemID]=quests
                        end
                    end
                end
            end
        end
        if not replay and pending and pending.guid then
            if conflictingSource or liveState(pending.guid,units)~=false then
                discardMoney()
            elseif matchingSource or moneySlot then
                -- Some coin slots have no source GUID. A successful matched cast,
                -- living unit and money window still identify this interaction.
                pending.windowEvidence=true
                pending.moneyWindow=pending.moneyWindow or moneySlot
                confirmMoney()
            end
        end
        if not replay and not pending and moneyContext then
            -- Native autoloot can close and reopen the same living coin source.
            -- Keep only the already-confirmed window, inside its close grace.
            if not moneyContext.confirmed or not moneyContext.windowEvidence
                or moneyContext.invalid or not moneyContext.expires or clock()>moneyContext.expires
                or not matchingSource or conflictingSource or liveState(moneyContext.guid,units)~=false then
                discardMoney()
            end
        end
        diagnostics:Log("snapshot: matchingSource/moneySlot/conflict",matchingSource,moneySlot,conflictingSource)
        if pending and not pending.succeeded then
            if next(corpses) then buffered=corpses end
            return
        end
        if skin and skin.conflict then return end
        for _,sample in pairs(corpses) do
            if skin and not skin.succeeded then
                -- Autoloot may empty or close the window before cast success.
                local saved=skin.sample or sample
                for id,n in pairs(sample.items) do saved.items[id]=math.max(n,saved.items[id] or 0) end
                if sample.quests then
                    saved.quests=saved.quests or {}
                    for id,q in pairs(sample.quests) do saved.quests[id]=q end
                end
                skin.sample=saved
            else recordSample(sample) end
        end
    end
    local function skinningEvent(event,target,cast,spell)
        local sent=event=="UNIT_SPELLCAST_SENT"
        local start=event=="UNIT_SPELLCAST_START"
        local success=event=="UNIT_SPELLCAST_SUCCEEDED"
        if not (sent or start or success) then
            if skin and cast==skin.cast then
                -- Never reinterpret the other half of a buffered window as corpse loot.
                if skin.sample and not skin.closed then skin.conflict=true;skin.expires=clock()+1
                else skin=nil end
            end
            return false
        end
        if skin and (sent or start) and cast~=skin.cast then skin=nil end
        if spell==921 or not skinningSpell(spell) or type(cast)~="string" or cast=="" then return false end
        if skin and skin.cast~=cast then return true end
        if not skin then
            pending,buffered=nil,nil
            discardMoney()
            skin={cast=cast,expires=clock()+12}
        end
        if clock()>skin.expires then skin=nil;return true end
        if sent and type(target)=="string" and target~="" then
            skin.name=target
            for _,token in ipairs(sourceUnits) do
                local guid=read(UnitGUID,token)
                if creatureID(guid) and read(UnitName,token)==target and read(UnitIsDead,token)==true then
                    skin.targets=skin.targets or {}
                    skin.targets[guid]=true
                end
            end
        elseif success then
            skin.succeeded=true
            skin.expires=clock()+3
            if skin.sample and not skin.conflict then recordSample(skin.sample) end
            skin.sample=nil
            if skin.closed then skin=nil end
        end
        return true
    end
    frame:RegisterEvent("LOOT_READY");frame:RegisterEvent("LOOT_OPENED")
    frame:RegisterEvent("LOOT_CLOSED");frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("QUEST_LOG_UPDATE")
    frame:RegisterEvent("QUEST_ACCEPTED");frame:RegisterEvent("QUEST_REMOVED");frame:RegisterEvent("QUEST_TURNED_IN")
    for _,event in ipairs({"UNIT_SPELLCAST_SENT","UNIT_SPELLCAST_START","UNIT_SPELLCAST_SUCCEEDED",
        "UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_FAILED_QUIET","UNIT_SPELLCAST_INTERRUPTED"}) do
        frame:RegisterUnitEvent(event,"player")
    end
    frame:SetScript("OnEvent",function(_,event,unit,a,b,c)
        if ns.InitializationBlocked then return end
        if event=="QUEST_REMOVED" or event=="QUEST_TURNED_IN" or event=="QUEST_ACCEPTED" then
            currentLog=nil
            -- Some clients send the log index before the quest ID on acceptance.
            if event=="QUEST_ACCEPTED" and (not public(a) or a~=nil) then retire(a) else retire(unit) end
            return
        end
        if paused() then return end
        if event=="QUEST_LOG_UPDATE" then currentLog=nil;reconcile();return end
        if diagnostics.enabled then
            diagnostics:Log(event,unit,a,b,c)
            diagnostics:Log("state: pending/succeeded/guid/context",pending and pending.cast,
                pending and pending.succeeded,pending and pending.guid,moneyContext and moneyContext.cast)
        end
        if issecretvalue and (issecretvalue(unit) or issecretvalue(a) or issecretvalue(b) or issecretvalue(c)) then return end
        if event=="PLAYER_ENTERING_WORLD" then pending,buffered,skin,currentLog=nil,nil,nil,nil;discardMoney();return end
        if event=="LOOT_CLOSED" then
            if moneyContext then moneyContext.expires=clock()+1 end
            if skin then
                if skin.sample and not skin.succeeded and not skin.conflict then skin.closed=true;skin.expires=clock()+1
                else skin=nil end
            end
            pending=nil;buffered=nil;return
        end
        if unit=="player" and event:find("^UNIT_SPELLCAST_") then
            local sent=event=="UNIT_SPELLCAST_SENT"
            if skinningEvent(event,a,sent and b or a,sent and c or b) or event=="UNIT_SPELLCAST_START" then return end
        end
        if event=="UNIT_SPELLCAST_SENT" then
            if unit~="player" or c~=921 then return end
            pending={at=clock(),cast=b};buffered=nil
            if type(a)~="string" or type(b)~="string" then discardMoney();return end
            for _,token in ipairs(sourceUnits) do
                local guid=read(UnitGUID,token)
                if type(guid)=="string" and read(UnitName,token)==a and read(UnitIsDead,token)==false then
                    if pending.guid and pending.guid~=guid then pending.guid=nil;discardMoney();return end
                    pending.guid=guid
                end
            end
            diagnostics:Log("cast target matched",pending.guid)
            -- A repeat press while the same coin window is closing must not
            -- replace its proven source before PLAYER_MONEY arrives. Do not
            -- carry cast-only evidence, a different source, or consumed cash.
            local carry=moneyContext and moneyContext.confirmed and moneyContext.windowEvidence
                and not moneyContext.taken and not moneyContext.invalid and moneyContext.guid==pending.guid
                and (not moneyContext.expires or clock()<=moneyContext.expires)
            if carry then
                diagnostics:Log("coin window retained across repeat cast",moneyContext.cast,b)
            else
                discardMoney()
                if pending.guid then
                    moneyContext={name=a,guid=pending.guid,cast=b,expires=clock()+3,confirmed=false}
                end
            end
            return
        elseif event:find("^UNIT_SPELLCAST_") then
            if unit=="player" and pending and a==pending.cast and b==921 then
                pending.succeeded=event=="UNIT_SPELLCAST_SUCCEEDED"
                pending.failed=not pending.succeeded
                if pending.failed then
                    pending=nil;buffered=nil
                    if moneyContext and moneyContext.cast==a then discardMoney() end
                    return
                else confirmMoney() end
                if pending.succeeded then
                    local samples=buffered
                    local id=creatureID(pending.guid)
                    local entry=id and journal.entries[id]
                    if not samples and entry and entry.personalEncountered then
                        samples={[pending.guid]={id=id,entry=entry,items={},field="pickpocketLoot",key=pending.cast}}
                    end
                    if samples then snapshot(samples) end
                    buffered=nil
                end
            end
            return
        end
        snapshot()
    end)
    return frame
end

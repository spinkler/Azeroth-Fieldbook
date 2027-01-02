local _,ns=...
local L=ns.Ledger

-- The same allowlist supplies the map, drawer and picker. Saved contacts hold
-- a key only. No texture paths, roles or NPC lists are imported from addons.
local tracking="Interface\\Minimap\\Tracking\\"
local item="Interface\\Icons\\"
local services={
    {"merchant","Coins",item.."INV_Misc_Coin_01"},
    {"innkeeper","Innkeeper",tracking.."Innkeeper"},
    {"repair","Repairs",tracking.."Repair"},
    {"banker","Banker",tracking.."Banker"},
    {"auctioneer","Auctioneer",tracking.."Auctioneer"},
    {"stable","Stable master",tracking.."StableMaster"},
    {"transport","Flight master",tracking.."FlightMaster"},
    {"class","Class trainer",tracking.."Class"},
    {"trainer","Trainer",tracking.."Profession"},
}
local trades={
    {"alchemy","Alchemy",item.."Trade_Alchemy"},
    -- Both Blizzard's tracking repair icon and Trade_BlackSmithing are anvils.
    {"blacksmithing","Blacksmithing",item.."INV_Hammer_20"},
    {"cooking","Cooking",item.."INV_Misc_Food_15"},
    {"enchanting","Enchanting",item.."Trade_Engraving"},
    {"engineering","Engineering",item.."Trade_Engineering"},
    {"firstaid","First Aid",item.."Spell_Holy_SealOfSacrifice"},
    {"fishing","Fishing",item.."Trade_Fishing"},
    {"herbalism","Herbalism",item.."Trade_Herbalism"},
    {"leatherworking","Leatherworking",item.."Trade_Leatherworking"},
    {"mining","Mining",item.."Trade_Mining"},
    {"riding","Riding",item.."Spell_Nature_Swiftness"},
    {"skinning","Skinning",item.."INV_Misc_Pelt_Wolf_01"},
    {"tailoring","Tailoring",item.."Trade_Tailoring"},
}
local goods={
    {"ammo","Ammunition",tracking.."Ammunition"},
    {"bag","Bag",item.."INV_Misc_Bag_07"},
    {"book","Book",item.."INV_Misc_Book_09"},
    {"bread","Bread",item.."INV_Misc_Food_11"},
    {"gear","Gear",item.."INV_Misc_Gear_01"},
    {"poisons","Poisons",tracking.."Poisons"},
    {"potion","Potion",item.."INV_Potion_50"},
    {"reagents","Reagents",tracking.."Reagents"},
    {"anvil","Smithing anvil",item.."Trade_BlackSmithing"},
}
L.mapIcons={}
L.mapIconGroups={{"Services",services},{"Trades",trades},{"Goods and supplies",goods}}
for _,group in ipairs(L.mapIconGroups) do
    for _,icon in ipairs(group[2]) do L.mapIcons[icon[1]]=icon end
end
local skills,titles={},{}
for _,trade in ipairs(trades) do
    skills[trade[2]]=trade[1]
    titles[trade[2].." Trainer"]=trade[1]
    titles["Junior "..trade[2].." Trainer"]=trade[1]
end
local flightTitles={["flight master"]=true,["gryphon master"]=true,["wyvern master"]=true,
    ["hippogryph master"]=true,["bat handler"]=true,["wind rider master"]=true,["dragonhawk master"]=true}
local function title(e)
    local text=e.sublabel or ""
    return text:match("^%s*<(.-)>%s*$") or text
end

-- One service bucket per contact, even if the contact also sells goods.
-- Neither an icon override nor the chosen style changes filter membership.
local serviceOrder={"transport","innkeeper","banker","auctioneer","stable","trainer","repair","merchant"}
function L.MapService(e,roles)
    if flightTitles[title(e):lower()] then return "transport" end
    for _,role in ipairs(serviceOrder) do
        if roles[role] then return role end
    end
end

-- A lesson category such as "Camping" can occur in several trades. Only
-- count exact skill requirements on distinct lessons, never goods or names.
local function trainerKey(e,source)
    local text=title(e)
    if L.classTrainerTitles[text] then return "class" end
    local candidate=titles[text]
    local count,seen=0,{}
    local function inspect(lessons)
        for key,lesson in pairs(lessons or {}) do
            for _,requirement in ipairs(lesson.requirements or {}) do
                local skill=type(requirement)=="string" and (skills[requirement] or skills[requirement:match("^(.-) %(%d+%)$")])
                if skill then
                    if candidate and candidate~=skill then return false end
                    candidate=skill
                    local id=lesson.key or key
                    if not seen[id] then seen[id]=true;count=count+1 end
                end
            end
        end
        return true
    end
    if not inspect(e.lessons) then return "trainer" end
    if source=="reported" then
        for _,report in ipairs(e.reports) do
            if not inspect(report.lessons) then return "trainer" end
        end
    end
    return (titles[text] or count>=2) and candidate or "trainer"
end

local styleNames={trades="Services + trades",services="Services",coins="Classic coins"}
local worldSizes={14,16,20,24}
function L.IconStyle(state)
    return styleNames[state.mapIconStyle] and state.mapIconStyle or "trades"
end
function L.WorldPinSize(state)
    for _,size in ipairs(worldSizes) do if state.worldPinSize==size then return size end end
    return 14
end
local function automatic(journal,e,service)
    local roles
    if not service then roles=journal:Roles(e);service=L.MapService(e,roles) end
    if service=="transport" then return service end
    local style=L.IconStyle(journal.state)
    if style=="coins" then return "merchant" end
    if service~="trainer" then return service or "merchant" end
    if style=="services" then return L.classTrainerTitles[title(e)] and "class" or "trainer" end
    -- Reused for multiple sightings and scrolling drawer rows, invalidated
    -- alongside the contact's search index whenever its evidence changes.
    local cache=journal.tradeIcons
    if not cache[e.id] then cache[e.id]=trainerKey(e,(roles or journal:Roles(e)).trainer) end
    return cache[e.id]
end
function L.ContactIcon(journal,e,service)
    local icon=L.mapIcons[e.mapIcon] or L.mapIcons[automatic(journal,e,service)]
    return icon[3]
end
function L.IconLabel(key,label)
    local icon=L.mapIcons[key]
    return "|T"..icon[3]..":16:16|t "..(label or icon[2])
end
function L.ContactIconMenu(root,journal,entry,selected,set)
    local function choice(parent,key,label)
        parent:CreateRadio(label,function() return selected()==key end,function() set(key) end)
    end
    choice(root,"auto",L.IconLabel(automatic(journal,entry),"Automatic"))
    for _,group in ipairs(L.mapIconGroups) do
        local menu=root:CreateButton(group[1])
        for _,icon in ipairs(group[2]) do choice(menu,icon[1],L.IconLabel(icon[1])) end
    end
end
function L.StyleLabel(state,short)
    return (short and "" or "Map icons: ")..styleNames[L.IconStyle(state)]
end
function L.MapOptionsMenu(root,journal)
    local state=journal.state
    local function choose(field,value)
        if journal.readOnly or state[field]==value then return end
        state[field]=value
        journal:Changed()
    end
    root:CreateTitle("Automatic contact icons")
    for _,key in ipairs({"trades","services","coins"}) do
        root:CreateRadio(styleNames[key],function() return L.IconStyle(state)==key end,function() choose("mapIconStyle",key) end)
    end
    root:CreateDivider()
    root:CreateTitle("World map pin size")
    for _,size in ipairs(worldSizes) do
        root:CreateRadio(size.." px",function() return L.WorldPinSize(state)==size end,function() choose("worldPinSize",size) end)
    end
end

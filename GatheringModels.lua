local _, ns = ...

-- Presentation assets only: this catalog never creates journal entries or locations.
-- Object/display associations: AzerothCore gameobject_template; file IDs verified
-- against Forever 1.60.1.70009 GameObjectDisplayInfo and installed CASC assets.
-- Numeric file IDs are necessary: the client no longer resolves these model paths.
-- Kind, node name, model file, object IDs, and primary item ID for the drawer icon.
local models={
    {"mineral","Hakkari Thorium Vein",219550,{180215},10620},
    {"mineral","Small Obsidian Chunk",219544,{181068},22202},
    {"mineral","Large Obsidian Chunk",219544,{181069},22203},
    {"herb","Arthas' Tears",219436,{142141,176642},8836},
    {"herb","Black Lotus",219437,{176589},13468},
    {"herb","Blindweed",219438,{142143},8839},
    {"herb","Briarthorn",219502,{1621,3729},2450},
    {"herb","Bruiseweed",219440,{1622,3730},2453},
    {"mineral","Copper Vein",219514,{1731,2055,3763,103713},2770},
    -- Wowhead Forever object 562111; retain the existing Copper Vein presentation.
    {"mineral","Poor Copper Vein",219514,{562111},2770},
    {"mineral","Dark Iron Deposit",189103,{165658},11370},
    {"herb","Demonsage",219473,{566786},248821},
    {"herb","Dreamfoil",219444,{176584,176639},13463},
    {"herb","Earthroot",219489,{1619,3726},2449},
    {"herb","Fadeleaf",219449,{2042},3818},
    {"herb","Firebloom",219452,{2866},4625},
    {"herb","Ghost Mushroom",219474,{142144},8845},
    {"mineral","Gold Vein",219524,{1734,150080},2776},
    {"herb","Golden Sansam",219486,{176583,176638},13464},
    {"herb","Goldthorn",219462,{2046},3821},
    {"herb","Grave Moss",219463,{1628},3369},
    {"herb","Gromsblood",219464,{142145,176637},8846},
    -- Forever's Heavy and Rich Thorium veins share a model but yield different ores.
    {"mineral","Heavy Thorium Vein",219550,{566779},248815},
    {"herb","Icecap",219465,{176588},13467},
    {"mineral","Incendicite Mineral Vein",219531,{1610,1667},3340},
    {"mineral","Indurium Mineral Vein",219531,{19903},5833},
    {"mineral","Iron Deposit",219532,{1735},2772},
    {"herb","Khadgar's Whisker",219468,{2043},3358},
    {"herb","Kingsblood",219443,{1624},3356},
    {"mineral","Lesser Bloodstone Deposit",197038,{2653},4278},
    {"herb","Liferoot",219469,{2041},3357},
    {"herb","Mageroyal",219470,{1620,3727},785},
    {"mineral","Mithril Deposit",219541,{2040,150079,176645},3858},
    {"herb","Mountain Silversage",219473,{176586,176640},13465},
    {"mineral","Ooze Covered Gold Vein",219553,{73941},2776},
    {"mineral","Ooze Covered Iron Deposit",219553,{73939},2772},
    {"mineral","Ooze Covered Mithril Deposit",219553,{123310},3858},
    {"mineral","Ooze Covered Rich Thorium Vein",219553,{177388},10620},
    {"mineral","Ooze Covered Silver Vein",219553,{73940},2775},
    {"mineral","Ooze Covered Thorium Vein",219553,{123848},10620},
    {"mineral","Ooze Covered Truesilver Deposit",219553,{123309},7911},
    {"herb","Peacebloom",219481,{1618,3724},2447},
    -- Wowhead object 657454 uses display 269; Forever 1.60.1.70205 maps it to 219481.
    {"herb","Wilted Peacebloom",219481,{657454},2447},
    {"herb","Plaguebloom",219482,{176587,176641},13466},
    {"herb","Purple Lotus",219483,{142140},8831},
    {"mineral","Rich Thorium Vein",219550,{175404},10620},
    {"mineral","Silver Vein",219569,{1733,105569},2775},
    {"herb","Silverleaf",219487,{1617,3725},765},
    {"herb","Stunted Silverleaf",219487,{657455},765},
    {"mineral","Small Thorium Vein",219566,{324,150082,176643},10620},
    {"mineral","Spectral Iron Deposit",219532,{613761,613764},259226},
    {"herb","Stranglekelp",219495,{2045},3820},
    {"herb","Sungrass",219496,{142142,176636},8838},
    {"mineral","Tin Vein",219568,{1732,2054,3764,103711},2771},
    {"mineral","Truesilver Deposit",219569,{2047,150081},7911},
    {"herb","Wild Steelbloom",219494,{1623},3355},
    {"herb","Wintersbite",219507,{2044},3819},
}
local names,objects,modelItems={},{},{}
for _,row in ipairs(models) do
    local kind,name,fileID,ids,itemID=unpack(row)
    names[kind..":"..string.lower(name)]=row
    local key=kind..":"..fileID
    modelItems[key]=modelItems[key] or {}
    modelItems[key][itemID]=true
    for _,id in ipairs(ids) do objects[kind..":"..id]=fileID end
end
function ns.GatheringModelAllowed(kind,fileID)
    return not (issecretvalue and issecretvalue(fileID)) and type(fileID)=="number"
        and fileID>0 and fileID<2147483647 and fileID==math.floor(fileID)
        and modelItems[kind..":"..fileID]~=nil
end
function ns.GatheringModel(kind,name,objectID)
    if kind~="herb" and kind~="mineral" then return end
    if not (issecretvalue and issecretvalue(objectID)) and type(objectID)=="number"
        and objectID>0 and objectID<2147483647 and objectID==math.floor(objectID) then
        local model=objects[kind..":"..objectID]
        if model then return model end
    end
    name=ns.GatheringName(name)
    local row=name and names[kind..":"..string.lower(name)]
    return row and row[3]
end

local function resourceItem(entry)
    local row=names[entry.id]
    if row then return row[5] end
    -- Localized names can still be identified by the observed model. Several
    -- ores share artwork, so disambiguate those using recorded drops.
    local items=entry.modelFileID and modelItems[entry.kind..":"..entry.modelFileID]
    if not items then return end
    local first=next(items)
    if not next(items,first) then return first end
    for id in pairs(items) do
        if entry.loot and entry.loot[id] then return id end
    end
end

function ns.GatheringResourceIcon(entry)
    local itemID=resourceItem(entry)
    local getIcon=C_Item and C_Item.GetItemIconByID or GetItemIcon
    if itemID and getIcon then
        local icon=getIcon(itemID)
        if not (issecretvalue and issecretvalue(icon)) and icon and icon~=0 then return icon end
    end
    return ns.GatheringKinds[entry.kind].icon
end

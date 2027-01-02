"""Bestiary loot sorting, quality filtering and observed drop searches."""
from test_locations import LocationsWindowTests, ROOT
lua = LocationsWindowTests().client(book=True)
for module in ['SharingReport.lua', 'RumoursWindow.lua']:
    lua.execute((ROOT / module).read_text(encoding='utf-8'), 'AzerothFieldbook', lua.globals().ns)
lua.execute(r"""
    ns.InstallSharingRecords(j)
    e.abilities.Hamstring={state='pending',origin='Automatic observation'}
    e.loot={samples=10,items={[100]={quantity=3,drops=2},[101]={quantity=1,drops=1},[102]={quantity=2,drops=2}}}
    local qualities={[100]=0,[101]=3}
    function GetItemInfo(id) return 'Item '..id,nil,qualities[id] end
    book=ns.CreateBestiaryBook(j);book:OpenAtUnit('target')
    local b=AzerothFieldbookBestiarySection
    eq(b.spine.point[2],306)
    eq(b.rows[1].point[2],42);eq(b.rows[1]:GetWidth(),236)
    eq(b.creatureScrollBar.point[2],282)
    assert(b.letterButtons[1].point[2]+b.letterButtons[1]:GetWidth()<b.rows[1].point[2])
    for _,control in pairs(b.typeButtons) do assert(control.parent==b.listFilterMenu) end
    assert(b.review.parent==b.listFilterMenu and b.locationsButton.parent==b.listFilterMenu and b.ranksButton.parent==b.listFilterMenu)
    eq(b.summaryArea.point[2],406);eq(b.summaryArea:GetWidth(),530)
    eq(b.modelBorder.point[2]+b.modelBorder:GetWidth(),571)
    eq(b.model.point[2]+b.model:GetWidth(),569)
    eq(b.lootBorder.point[2],579);eq(b.lootBorder:GetWidth(),346)
    eq(b.modelBorder:GetHeight(),b.lootBorder:GetHeight())
    for _,panel in ipairs({b.offensePicker,b.defensePicker,b.behaviourPicker,b.damagePanel,b.beastLore}) do
        eq(panel.parent,b.dataArea);eq(panel:GetWidth(),593);eq(panel:GetHeight(),b.dataArea:GetHeight())
    end
    eq(b.abilityScroll.point[2]+b.abilityScroll:GetWidth(),911)
    eq(b.manualNote.point[2]+b.manualNote:GetWidth(),935)
    local qualityCount=0
    for _,o in ipairs(objects) do
        if o.parent==b.lootFilterMenu and o.kind=='CheckButton' then qualityCount=qualityCount+1 end
    end
    eq(qualityCount,7)
    for _,row in ipairs(b.abilities) do
        eq(row.accept.strata,'MEDIUM');eq(row.reject.strata,'MEDIUM')
        assert(row.accept:GetFrameLevel()<b.lootFilterMenu:GetFrameLevel())
    end
    b.listFilterButton.scripts.OnClick();assert(b.listFilterMenu:IsShown())
    local all=b.filterControls['All creatures'].control
    local humanoid=b.filterControls.Humanoid.control
    assert(all.afbSelected and humanoid:IsEnabled())
    humanoid.scripts.OnClick();assert(humanoid.afbSelected and b.typeButtons.Humanoid.afbSelected)
    b.typeButtons['All creatures'].scripts.OnClick();assert(all.afbSelected and not humanoid.afbSelected)
    local pending=b.filterControls.Pending.control
    pending.scripts.OnClick();assert(pending.afbSelected and b.review.afbSelected)
    b.review.scripts.OnClick();assert(not pending.afbSelected)
    local locations=b.filterSubmenus.Locations
    local ranks=b.filterSubmenus.Ranks
    b.filterControls.Locations.control.scripts.OnEnter()
    assert(locations:IsShown() and b.listFilterMenu:IsShown() and b.locationFrame==locations)
    assert(locations.parent==b.listFilterMenu and locations.point[2]==b.filterControls.Locations.control)
    local location=locations.rows[1]
    location:SetChecked(true);location.scripts.OnClick(location)
    assert(b.filterControls.Locations.control.afbSelected and b.locationsButton:GetText()=='Locations (1)')
    locations.clear.scripts.OnClick();assert(not b.filterControls.Locations.control.afbSelected)
    for i=1,20 do e.locations['Extra zone '..i]=true end
    locations:Refresh();assert(locations.scroll:GetHeight()==208)
    local allocated=#objects;locations:Refresh();eq(#objects,allocated)
    b.filterControls.Ranks.control.scripts.OnEnter()
    assert(ranks:IsShown() and not locations:IsShown() and b.rankFrame==ranks)
    ranks.rows[1]:SetChecked(true);ranks.rows[1].scripts.OnClick(ranks.rows[1])
    assert(b.filterControls.Ranks.control.afbSelected)
    ranks.clear.scripts.OnClick();assert(not b.filterControls.Ranks.control.afbSelected)
    b.filterControls.Ranks.control.scripts.OnClick();assert(ranks:IsShown())
    b.filterControls.Locations.control.scripts.OnEnter()
    b.listFilterMenu:Hide();assert(not locations:IsShown() and not ranks:IsShown())
    b.listFilterButton.scripts.OnClick();assert(b.listFilterMenu:IsShown())
    b.listFilterButton.scripts.OnClick();assert(not b.listFilterMenu:IsShown())
    eq(b.listFilterMenu.point[1],'TOPLEFT');eq(b.listFilterMenu.point[2],b.listFilterButton)
    eq(b.listFilterMenu.point[3],'BOTTOMLEFT');eq(b.listFilterMenu.point[4],0);eq(b.listFilterMenu.point[5],0)
    local function outsideClick(menu,control,submenu)
        local hover
        function menu:IsMouseOver() return hover==self end
        function control:IsMouseOver() return hover==self end
        if submenu then function submenu:IsMouseOver() return hover==self end end
        menu:Show()
        for _,inside in ipairs({menu,control,submenu}) do
            if inside then
                hover=inside;if submenu then submenu:Show() end
                menu.scripts.OnEvent(menu,'GLOBAL_MOUSE_DOWN','LeftButton')
                assert(menu:IsShown(),'Menu, trigger and submenu clicks remain interactive')
            end
        end
        hover=nil;menu.scripts.OnEvent(menu,'GLOBAL_MOUSE_DOWN','RightButton')
        assert(not menu:IsShown(),'Outside clicks dismiss the popup')
        if submenu then assert(not submenu:IsShown(),'Slide-outs close with their parent') end
        control.scripts.OnClick();assert(menu:IsShown(),'Button reopens dismissed menu')
        hover=control;menu.scripts.OnEvent(menu,'GLOBAL_MOUSE_DOWN','LeftButton')
        control.scripts.OnClick();assert(not menu:IsShown(),'Button still toggles open menu closed')
    end
    outsideClick(b.listFilterMenu,b.listFilterButton,locations)
    outsideClick(b.lootFilterMenu,b.lootFilter)
    outsideClick(b.lootSortMenu,b.lootSortButton)
    b.lootFilter.scripts.OnClick();b.lootSortButton.scripts.OnClick()
    assert(b.lootSortMenu:IsShown() and not b.lootFilterMenu:IsShown())
    b.lootFilter.scripts.OnClick()
    assert(b.lootFilterMenu:IsShown() and not b.lootSortMenu:IsShown())
    b.lootFilter.scripts.OnClick()
    local function checkHeader(inset)
        local sort,filter=b.lootSortButton,b.lootFilter
        assert(sort:IsVisible() and sort:GetWidth()==filter:GetWidth() and sort:GetWidth()==sort:GetHeight())
        eq(sort.point[2],b.lootBorder);eq(sort.point[4],-inset)
        assert(filter.point[2]==sort and filter.point[3]=='LEFT' and filter.point[4]<0)
        local filterLeft=b.lootBorder:GetWidth()-inset-sort:GetWidth()+filter.point[4]-filter:GetWidth()
        assert(b.lootHeading.point[2]+b.lootHeading:GetWidth()<filterLeft,'heading leaves room for both controls')
    end
    local function shown()
        local n=0;for _,row in ipairs(b.lootRows) do if row:IsShown() then n=n+1 end end;return n
    end
    eq(shown(),3)
    assert(not b.lootScrollBar:IsShown(),'three drops fit without scrolling')
    for i=103,104 do e.loot.items[i]={quantity=1,drops=1} end
    book:Refresh()
    eq(shown(),5)
    local last=b.lootRows[5]
    assert(-last.point[3]+last:GetHeight()<=b.lootScroll:GetHeight(),'five complete standard drops fit')
    assert(not b.lootScrollBar:IsShown())
    e.loot.items[105]={quantity=1,drops=1}
    book:Refresh()
    assert(b.lootScrollBar:IsShown() and b.lootScroll.mouseWheel)
    checkHeader(26)
    b.lootScroll:SetVerticalScroll(30)
    b.dataTabs.damage.scripts.OnClick()
    assert(b.damageButton:IsVisible() and b.lootFilter:IsVisible() and b.lootRows[1]:IsVisible())
    eq(b.lootScroll:GetVerticalScroll(),30,'the damage page preserves the loot scroll position')
    b.dataTabs.abilities.scripts.OnClick()
    for i=103,105 do e.loot.items[i]=nil end
    book:Refresh();eq(b.lootScroll:GetVerticalScroll(),0)

    b.lootFilter.scripts.OnClick();assert(b.lootFilterMenu:IsShown())
    b.lootFilter.scripts.OnClick();assert(not b.lootFilterMenu:IsShown())
    local function toggle(text)
        for _,o in ipairs(objects) do
            if o.parent==b.lootFilterMenu and o.label and type(o.label)=='table' and o.label.text==text then
                o:SetChecked(false);o.scripts.OnClick(o);return
            end
        end
        error('missing quality '..text)
    end
    toggle('Poor');eq(shown(),2)
    toggle('Unknown');eq(shown(),1)
    qualities[102]=3
    b.scripts.OnEvent(b,'GET_ITEM_INFO_RECEIVED',103,true)
    b.scripts.OnUpdate(b,0.5);eq(shown(),1,'unrelated item info leaves the loot panel alone')
    b.scripts.OnEvent(b,'GET_ITEM_INFO_RECEIVED',102,true)
    eq(shown(),1,'item events defer the loot panel refresh')
    b.scripts.OnUpdate(b,0.5);eq(shown(),2)
    toggle('Rare');eq(shown(),0);eq(b.noLoot.text,'No drops match the quality filter.')
    assert(not b.lootScrollBar:IsShown())
    checkHeader(6)

    assert(b.lootFilter:IsShown(),'Recorded drops keep the filter available even when all qualities are hidden')
    b.lootFilter.scripts.OnClick(b.lootFilter,'RightButton');eq(shown(),3)
    b.listFilterButton.scripts.OnClick(b.listFilterButton,'RightButton')
    eq(e.loot.samples,10);eq(e.loot.items[100].quantity,3);eq(e.loot.items[102].drops,2)
    b.dataTabs.damage.scripts.OnClick()
    assert(b.lootFilter:IsVisible() and b.damageButton:IsVisible())
    b.lootFilter.scripts.OnClick();assert(b.lootFilterMenu:IsShown())
    e.loot={samples=10,items={}}
    b.review.scripts.OnClick()
    assert(not b.lootFilter:IsShown() and not b.lootFilterMenu:IsShown(),'Empty observed corpses have no loot to filter')
    assert(not b.lootSortButton:IsShown() and not b.lootSortMenu:IsShown())
    assert(not b.rumoursButton:IsShown())
    e.rumours={{kind='offense',value='Fire',sender='Erna Lionguard'}}
    j:Touch();book:Refresh()
    assert(b.rumoursButton:IsVisible())
    b.rumoursButton.scripts.OnClick()
    local rumours=AzerothFieldbookRumours
    rumours.scripts.OnShow(rumours) -- Dispatch the native visibility event in this harness.
    assert(rumours:IsShown() and rumours.parent==b.lootBorder)
    eq(rumours:GetWidth(),b.lootBorder:GetWidth());eq(rumours:GetHeight(),b.lootBorder:GetHeight())
    assert(rumours.title:IsShown() and not rumours.closeButton:IsShown())
    assert(not rumours.paper:IsShown() and not b.lootHeading:IsShown() and not b.lootScroll:IsShown())
    assert(not b.lootSortButton:IsVisible() and not b.lootSortMenu:IsShown())
    for _,tab in pairs(b.dataTabs) do assert(tab:IsVisible()) end
    assert(b.damageButton:IsVisible())
    assert(-rumours.area.point[3]+rumours.area:GetHeight()<=rumours:GetHeight())
    b.dataTabs.behaviour.scripts.OnClick()
    assert(rumours:IsShown() and not b.damageButton:IsShown(),'Rumours and data tabs are independent')
    b.rumoursButton.scripts.OnClick();assert(not rumours:IsShown())
    assert(b.lootHeading:IsShown() and b.lootScroll:IsShown() and b.behaviourPicker:IsVisible())
    e.loot=nil;b.review.scripts.OnClick();assert(not b.lootFilter:IsShown())
    e.loot={samples=1,items={[103]={quantity=1,drops=1}}}
    b.review.scripts.OnClick();assert(b.lootFilter:IsShown(),'First recorded item enables filtering')
    b.rumoursButton.scripts.OnClick();rumours.scripts.OnShow(rumours)
    assert(not b.lootFilter:IsShown())
    assert(j:SetOffense(42,'Fire',true));book:Refresh()
    assert(not rumours:IsShown() and not b.rumoursButton:IsShown())
    assert(b.lootScroll:IsVisible() and b.lootFilter:IsVisible() and b.behaviourPicker:IsVisible(),
        'manual confirmation of the last rumour restores loot and preserves the tab')

""")
print('PASS: loot quality filtering, unknown cache refresh, toggling and record preservation')

lua = LocationsWindowTests().client(book=True)
lua.execute(r"""
    local names={'Zebra','apple','Berry',[5]='Wolf Hide',[6]='Cat Hide'}
    local qualities={2,4,3,[5]=3,[6]=1}
    local classes={}
    local reads=0
    function GetItemInfo(id)
        reads=reads+1
        if names[id] then
            return names[id],'|Hitem:'..id..'|h['..names[id]..']|h',qualities[id],nil,nil,nil,nil,nil,nil,nil,nil,classes[id]
        end
    end
    function GetItemInfoInstant(id) return id,nil,nil,nil,nil,id>=5 and 7 or 4,6 end
    local function drop(quantity,drops) return {quantity=quantity,drops=drops} end
    e.loot={samples=10,items={drop(11,1),drop(4,4),drop(9,2),drop(5,2),drop(2,1),drop(3,3)}}
    e.pickpocketLoot={samples=4,items={[2]=drop(4,4),[5]=drop(1,1)}}
    j:SetCombinedLoot(false) -- Test the separate views with a shared sort preference.
    local book=ns.CreateBestiaryBook(j);book:OpenAtUnit('target')
    local b=AzerothFieldbookBestiarySection
    b.scripts.OnShow(b);b.scripts.OnUpdate(b,0.5)
    local function order(expected)
        local actual={}
        for _,row in ipairs(b.lootRows) do if row:IsShown() then actual[#actual+1]=row.itemID end end
        eq(table.concat(actual,','),expected)
    end
    local function choose(title)
        for _,choice in ipairs(b.lootSortChoices) do
            if choice.control:GetText()==title then
                choice.control.scripts.OnClick()
                assert(choice.control.afbSelected and b.lootSortMenu:IsShown())
                return
            end
        end
        error('Missing loot sort choice '..title)
    end
    order('1,2,3,4,5,6')
    local revision,initialReads=j.revision,reads
    b.lootScroll:SetVerticalScroll(30)
    b.lootSortButton.scripts.OnClick()
    for _,test in ipairs({
        {'Rarity','6,1,3,5,2,4','2,3,5,1,6,4'},
        {'Name','2,3,6,5,1,4','1,5,6,3,2,4'},
        {'Count','5,6,2,4,3,1','1,3,4,2,6,5'},
        {'Drop chance','1,5,3,4,6,2','2,6,3,4,1,5'},
        {'Item ID','1,2,3,4,5,6','6,5,4,3,2,1'},
    }) do
        choose(test[1]);choose('Ascending');order(test[2])
        choose('Descending');order(test[3])
    end
    eq(b.lootScroll:GetVerticalScroll(),0)
    eq(j.revision,revision);eq(j:GetListSort(),'name')
    eq(reads,initialReads,'sorting reuses cached metadata')
    assert(not b.skinningButton:IsShown(),'item categories alone never imply skinning')
    choose('Name');choose('Ascending')
    names[4]='Aardvark';qualities[4]=0
    b.scripts.OnEvent(b,'GET_ITEM_INFO_RECEIVED',4,true);b.scripts.OnUpdate(b,0.5)
    order('4,2,3,6,5,1')
    eq(reads,initialReads+1)
    b.lootQualityHidden[3]=true
    choose('Rarity');order('4,6,1,2')
    b.lootFilter.ResetFilters();order('4,6,1,3,5,2')
    choose('Count')
    e.loot.items[2].quantity=21
    j.onLootChanged(42,'loot');b.scripts.OnUpdate(b,0.5)
    order('5,6,4,3,1,2')
    choose('Drop chance')
    e.loot.items[1].drops=5
    j.onLootChanged(42,'loot');b.scripts.OnUpdate(b,0.5)
    order('5,3,4,6,2,1')
    e.loot.rates={[5]={samples=1,quests={[123]=1}},[4]={samples=3}}
    j.onLootChanged(42,'loot');b.scripts.OnUpdate(b,0.5)
    order('3,6,2,1,4,5')
    eq(b.lootRows[5].stats.text,'5 items · 2/3 corpses · 66.7%')
    eq(b.lootRows[6].stats.text,'2 items · 1/1 on quest · 100.0%')
    local quests=b.lootHeaders.questItems
    assert(quests:IsVisible() and quests.caption:GetText()=='Quest items')
    eq(-quests.point[3],-b.lootRows[5].point[3]+b.lootRows[5]:GetHeight()+2)
    choose('Descending');order('4,1,2,6,3,5')
    local tips={}
    GameTooltip={SetOwner=function() end,SetHyperlink=function() end,Show=function() end,
        AddLine=function(_,line) tips[#tips+1]=line end}
    b.lootRows[6].scripts.OnEnter(b.lootRows[6])
    assert(table.concat(tips,' '):find('related quest'))
    assert(table.concat(tips,' '):find('Ctrl+right-click',1,true))
    GameTooltip=nil
    eq(reads,initialReads+1)
    -- Once cached, an older Quest-class item joins the section but keeps its original rate.
    classes[2]=12
    b.scripts.OnEvent(b,'GET_ITEM_INFO_RECEIVED',2,true);b.scripts.OnUpdate(b,0.5)
    order('4,1,6,3,5,2')
    eq(b.lootRows[6].stats.text,'21 items · 4/10 corpses · 40.0%')
    assert(not e.loot.rates[2])
    choose('Ascending');order('3,6,1,4,2,5')
    b.lootSortButton.scripts.OnClick()
    b.pickpocketButton.scripts.OnClick()
    assert(not quests:IsShown())
    order('5,2');assert(not b.skinningButton:IsVisible())
    b.lootSortButton.scripts.OnClick();choose('Descending');order('2,5')
    local reload=ns.CreateBestiaryJournal(db,function() return nil end)
    local field,descending=reload:GetLootSort()
    assert(field=='chance' and descending)
    b.dataTabs.locations.scripts.OnClick()
    local map=AzerothFieldbookCreatureLocations
    map.expandButton.scripts.OnClick();map.scripts.OnUpdate(map,0.3)
    assert(not b.lootSortMenu:IsShown() and not b.lootSortButton:IsVisible())
""")
print('PASS: loot sort directions, metadata, live counts, Skinning, pickpocket loot and saved order')

lua = LocationsWindowTests().client(book=True)
lua.execute(r"""
    local function drops(id)
        return {samples=1,items={[id]={quantity=1,drops=1}}}
    end
    local boar=j:Ensure(43,false,'Bristleback Boar');boar.category='Beast';boar.loot=drops(2318)
    local bear=j:Ensure(44,false,'Young Bear');bear.category='Beast';bear.loot=drops(2318)
    local bandit=j:Ensure(45,false,'Bandit');bandit.category='Humanoid';bandit.pickpocketLoot=drops(2318)
    local wolf=j:Ensure(46,false,'Wolf');wolf.category='Beast';wolf.skinningLoot=drops(2934)
    local names={[2318]='Light Leather'}
    local reads={}
    C_Item={GetItemInfo=function(id)
        reads[id]=(reads[id] or 0)+1
        return names[id]
    end}
    book=ns.CreateBestiaryBook(j);book:OpenAtUnit('target')
    local b=AzerothFieldbookBestiarySection
    assert(not b.lootFilter:IsShown(),'the selected creature has no drops')
    b.search:SetText('LiGhT LeA')
    b.scripts.OnUpdate(b,0.1)
    eq(b.rows[1].id,45);eq(b.rows[2].id,43);eq(b.rows[3].id,44);eq(b.rows[4].id,nil)
    eq(reads[2318],1,'shared drop IDs are looked up once per search')
    b.typeButtons.Humanoid.scripts.OnClick();eq(b.rows[1].id,45);eq(b.rows[2].id,nil)
    b.typeButtons['All creatures'].scripts.OnClick()
    b.search:SetText('light.leather');eq(b.rows[1].id,nil,'item matching is literal')
    b.search:SetText('light hide');eq(b.rows[1].id,nil)
    names[2934]='Light Hide'
    b.scripts.OnEvent(b,'GET_ITEM_INFO_RECEIVED',2934,true)
    b.scripts.OnUpdate(b,0.1)
    eq(b.rows[1].id,46);eq(b.rows[2].id,nil)
    b.search:SetText('Bristleback');eq(b.rows[1].id,43);eq(b.rows[2].id,nil)
    b.search:SetText('Beast');eq(b.rows[1].id,43);eq(b.rows[2].id,46);eq(b.rows[3].id,44)
""")
print('PASS: observed drop search combines with index filters and refreshes when item names load')

lua = LocationsWindowTests().client(book=True)
lua.execute((ROOT / 'BestiaryLoot.lua').read_text(encoding='utf-8'), 'AzerothFieldbook', lua.globals().ns)
lua.execute(r"""
    StaticPopupDialogs={}
    local control,popup=false,nil
    function IsControlKeyDown() return control end
    function StaticPopup_Show(key,text,_,data)
        popup={dialog=assert(StaticPopupDialogs[key]),text=text,data=data}
    end
    function GetItemInfo(id) return id==100 and 'Hide' or 'Tooth',nil,1 end
    e.loot={samples=20,items={[100]={quantity=3,drops=2}},recent={}}
    e.pickpocketLoot={samples=2,items={[100]={quantity=4,drops=1}},recent={}}
    j:SetCombinedLoot(false)
    local book=ns.CreateBestiaryBook(j);book:OpenAtUnit('target')
    local b=AzerothFieldbookBestiarySection
    b.scripts.OnShow(b)
    local guid='Creature-0-1-2-3-42-667'
    function UnitGUID(unit) if unit=='target' then return guid end end
    function UnitIsDead() return true end
    function GetNumLootItems() return 1 end
    function GetLootSourceInfo() return guid,2 end
    function GetLootSlotLink() return 'item:100' end
    local f=ns.StartBestiaryLoot(j)
    local function event(...) f.scripts.OnEvent(f,...) end
    local function update() b.scripts.OnUpdate(b,0.5) end
    update();assert(not b.skinningButton:IsShown())
    event('UNIT_SPELLCAST_SUCCEEDED','player','cast1',8613)
    event('LOOT_READY');event('LOOT_CLOSED');update()
    assert(b.skinningButton:IsVisible() and not b.skinningMode)
    b.pickpocketButton.scripts.OnClick()
    b.skinningButton.scripts.OnClick()
    assert(b.skinningMode and b.skinningButton.afbSelected and not b.pickpocketMode and not b.pickpocketButton.afbSelected)
    eq(b.lootHeading.text,'Skinning · 1 observed skin')
    local row=b.lootRows[1]
    eq(row.stats.text,'2 items · 1/1 skin · 100.0%')
    local function click() row.scripts.OnClick(row,'RightButton') end
    click();assert(not popup)
    control=true;row.scripts.OnClick(row,'LeftButton');assert(not popup)
    click()
    assert(popup.text:find('Hide') and popup.text:find('Skinning') and popup.text:find(j:GetCreatureName(42),1,true))
    assert(popup.dialog.hideOnEscape and e.skinningLoot.items[100],'prompt alone changes nothing')
    b.pickpocketButton.scripts.OnClick();popup.dialog.OnAccept(nil,popup.data)
    assert(e.skinningLoot.items[100] and e.pickpocketLoot.items[100],'a stale prompt cannot follow a reused row')
    b.skinningButton.scripts.OnClick();click()
    local current={quantity=8,drops=1}
    e.skinningLoot.items[100]=current
    popup.dialog.OnAccept(nil,popup.data)
    assert(e.skinningLoot.items[100]==current,'a replacement record invalidates the old confirmation')
    book:Refresh();click();popup.dialog.OnAccept(nil,popup.data)
    assert(not b.skinningButton:IsShown() and not b.skinningMode and not e.skinningLoot.items[100])
    assert(b.lootFilter:IsShown() and b.lootSortButton:IsShown() and b.pickpocketButton:IsShown())
    eq(row.stats.text,'3 items · 2/20 corpses · 10.0%','empty skinning view returns to the main list')
    eq(e.loot.items[100].drops,2);eq(e.pickpocketLoot.items[100].quantity,4)
    eq(e.skinningLoot.samples,1);eq(e.skinningLoot.rates[100].samples,0)
    event('LOOT_READY');update();assert(not b.skinningButton:IsShown())
    guid='Creature-0-1-2-3-42-668'
    event('UNIT_SPELLCAST_SUCCEEDED','player','cast2',8613)
    event('LOOT_READY');event('LOOT_CLOSED');update()
    assert(b.skinningButton:IsVisible() and not b.skinningMode)
    b.skinningButton.scripts.OnClick()
    eq(row.stats.text,'2 items · 1/1 skin · 100.0%')
    b.skinningButton.scripts.OnClick()
    assert(not b.skinningMode and not b.pickpocketMode)
    eq(row.stats.text,'3 items · 2/20 corpses · 10.0%')
    b.search:SetText('Hide');update();eq(b.rows[1].id,42)
    click();popup.dialog.OnAccept(nil,popup.data);update()
    eq(b.rows[1].id,42,'skinning still contains this item')
    b.skinningButton.scripts.OnClick();click();popup.dialog.OnAccept(nil,popup.data);update()
    eq(b.rows[1].id,nil,'removing the last searchable drop updates the open index')
    assert(e.pickpocketLoot.items[100])
""")
print('PASS: Skinning controls, exact reset gesture, stale confirmations, per-source reset and live search')

lua = LocationsWindowTests().client(book=True)
lua.execute((ROOT / 'BestiaryLoot.lua').read_text(encoding='utf-8'), 'AzerothFieldbook', lua.globals().ns)
lua.execute(r"""
    StaticPopupDialogs={}
    function IsControlKeyDown() return true end
    function StaticPopup_Show(key,text,_,data)
        assert(text:find('after this reset'))
        StaticPopupDialogs[key].OnAccept(nil,data)
    end
    local n,itemID
    function UnitIsDead() return true end
    function GetItemInfo(id) return 'Item '..id,nil,1 end
    function GetNumLootItems() return 1 end
    function GetLootSourceInfo() return 'Creature-0-1-2-3-42-'..n,1 end
    function GetLootSlotLink() return itemID and 'item:'..itemID end
    local observer=ns.StartBestiaryLoot(j)
    local function loot(number,id)
        n,itemID=number,id
        for _,event in ipairs({'LOOT_READY','LOOT_OPENED','LOOT_CLOSED'}) do
            observer.scripts.OnEvent(observer,event)
        end
    end
    e.personalEncountered=true;e.kills=72
    j:SetCombinedLoot(false)
    loot(1,100);loot(2,200);loot(3,100);loot(4,200)
    local book=ns.CreateBestiaryBook(j);book:OpenAtUnit('target')
    local b=AzerothFieldbookBestiarySection
    b.scripts.OnShow(b)
    local function row(id)
        for _,r in ipairs(b.lootRows) do if r:IsShown() and r.itemID==id then return r end end
    end
    row(200).scripts.OnClick(row(200),'RightButton')
    assert(not row(200))
    loot(4,200);loot(5);loot(6,200);loot(7,200);loot(8,200)
    b.scripts.OnUpdate(b,0.5)
    eq(b.lootHeading.text,'Loot · 8 observed corpses')
    eq(row(100).stats.text,'2 items · 2/8 corpses · 25.0%')
    eq(row(200).stats.text,'3 items · 3/4 corpses · 75.0%')
    eq(e.kills,72)
    local tips={}
    GameTooltip={SetOwner=function() end,SetHyperlink=function() end,Show=function() end,
        AddLine=function(_,line) tips[#tips+1]=line end}
    row(200).scripts.OnEnter(row(200))
    assert(table.concat(tips,' '):find('since this item was reset'))
""")
print('PASS: reset item shows 3/4 corpses alongside untouched 2/8 and preserves kills')

lua = LocationsWindowTests().client(book=True)
lua.execute(r"""
    StaticPopupDialogs={}
    local popup
    function IsControlKeyDown() return true end
    function StaticPopup_Show(key,text,_,data)
        popup={accept=StaticPopupDialogs[key].OnAccept,text=text,data=data}
    end
    local names={[100]='Hide',[102]='Coin purse'}
    local reads={}
    function GetItemInfo(id)
        reads[id]=(reads[id] or 0)+1
        return names[id],nil,id==100 and 1 or 3
    end
    C_Spell={GetSpellTexture=function(id) return ({[921]=133644,[8613]=134366})[id] end}
    local function drop(n) return {quantity=n,drops=n} end
    e.loot={samples=8,items={[100]=drop(2)},recent={}}
    e.skinningLoot={samples=5,items={[100]=drop(3)},rates={[100]={samples=4}},recent={}}
    e.pickpocketLoot={samples=10,items={[100]=drop(1),[102]=drop(2)},recent={}}
    local book=ns.CreateBestiaryBook(j);book:OpenAtUnit('target')
    local b=AzerothFieldbookBestiarySection
    b.scripts.OnShow(b)
    local function tick() b.scripts.OnUpdate(b,0.5) end
    tick()
    local skin,pick,all=b.skinningButton,b.pickpocketButton,b.combinedLootCheck
    local function activate(control) control.scripts.OnClick(control) end
    local function setCombined(state)
        if not b.lootSortMenu:IsShown() then activate(b.lootSortButton) end
        all:SetChecked(state);activate(all)
    end
    local function rows(expected)
        local result={}
        for _,r in ipairs(b.lootRows) do
            if r:IsShown() then result[#result+1]=r.field..r.itemID end
        end
        eq(table.concat(result,','),expected)
    end
    local function header(inset)
        eq(b.lootSortButton.point[4],-inset)
        local left=b.lootBorder:GetWidth()-inset-b.lootSortButton:GetWidth()
        local anchor=b.lootSortButton
        for _,c in ipairs({b.lootFilter,pick,skin}) do
            if c:IsShown() then
                eq(c.point[2],anchor);eq(c.point[3],'LEFT');eq(c.point[5],0)
                left=left+c.point[4]-c:GetWidth();anchor=c
            end
        end
        assert(b.lootHeading.point[2]+b.lootHeading:GetWidth()<left)
    end
    assert(all:GetChecked() and all.parent==b.lootSortMenu and j:GetCombinedLoot())
    rows('loot100,skinningLoot100,pickpocketLoot100,pickpocketLoot102')
    setCombined(false)
    assert(not ns.CreateBestiaryJournal(db,function() end):GetCombinedLoot(),'explicit opt-out survives reload')
    header(6);rows('loot100')
    for _,c in ipairs({skin,pick}) do
        eq(c.parent,b.lootBorder);assert(c:IsVisible() and not c.template and c:GetText()=='')
        eq(c:GetHeight(),b.lootSortButton:GetHeight());eq(c:GetWidth(),b.lootFilter:GetHeight())
        assert(c.icon.desaturated and not c.glow:IsShown() and #c.halo==8)
        eq(c.glow.blendMode,'ADD');eq(c.glow.tint[2],0.72);eq(c.halo[1].tint[2],0.68)
    end
    eq(skin.icon:GetTexture(),134366);eq(pick.icon:GetTexture(),133644)
    local tips={}
    GameTooltip={SetOwner=function(self,o) self.owner=o end,IsOwned=function(self,o) return self.owner==o end,
        SetText=function(_,s) tips={s} end,AddLine=function(_,s) tips[#tips+1]=s end,
        SetHyperlink=function() tips={} end,Show=function() end,Hide=function(self) self.owner=nil end}
    skin.scripts.OnEnter(skin);assert(tips[2]:find('skinning this creature'))
    activate(skin);assert(skin.glow:IsShown() and skin.halo[1]:IsShown() and not skin.icon.desaturated)
    skin.scripts.OnEnter(skin);assert(tips[2]:find('corpse loot'))
    local priorReads=reads[100]
    setCombined(true);assert(not skin.glow:IsShown() and not b.skinningMode)
    assert(ns.CreateBestiaryJournal(db,function() end):GetCombinedLoot())
    assert(ns.CreateBestiaryJournal({},function() end):GetCombinedLoot(),'another character defaults to all sources')
    rows('loot100,skinningLoot100,pickpocketLoot100,pickpocketLoot102')
    local skins,pockets=b.lootHeaders.skinningLoot,b.lootHeaders.pickpocketLoot
    local function checkSection(section,title,previous,first)
        assert(section:IsVisible() and section.parent==b.lootChild)
        eq(section.caption:GetText(),title)
        local tint=section.caption.textColor
        assert(tint[1]==tint[2] and tint[2]==tint[3] and tint[1]<1,'grey section caption')
        local top=previous and -previous.point[3]+previous:GetHeight()+2 or 0
        eq(-section.point[3],top)
        eq(-first.point[3],top+section:GetHeight())
    end
    checkSection(skins,'Skinning',b.lootRows[1],b.lootRows[2])
    checkSection(pockets,'Pickpocketing',b.lootRows[2],b.lootRows[3])
    assert(b.lootScrollBar:IsShown(),'headers count towards the scroll range')
    header(26)
    eq(reads[100],priorReads,'one cached item serves all three rows')
    eq(b.lootHeading:GetText(),'Loot · All sources')
    eq(b.lootRows[1].stats.text,'2 items · 2/8 corpses · 25.0%')
    eq(b.lootRows[2].stats.text,'3 items · 3/4 skins · 75.0%')
    eq(b.lootRows[3].stats.text,'1 item · 1/10 picks · 10.0%')
    b.lootRows[2].scripts.OnEnter(b.lootRows[2]);assert(tips[1]:find('skinned corpses'))
    for _,choice in ipairs(b.lootSortChoices) do if choice.field=='chance' then activate(choice.control) end end
    rows('loot100,skinningLoot100,pickpocketLoot100,pickpocketLoot102')
    activate(b.lootSortChoices[7].control)
    rows('loot100,skinningLoot100,pickpocketLoot102,pickpocketLoot100')
    activate(b.lootSortChoices[6].control)
    e.loot.items[90]=drop(1)
    e.loot.rates={[90]={samples=2,quests={[7]=1}}}
    j.onLootChanged(42,'loot',{90});tick()
    local quests=b.lootHeaders.questItems
    rows('loot100,loot90,skinningLoot100,pickpocketLoot100,pickpocketLoot102')
    checkSection(quests,'Quest items',b.lootRows[1],b.lootRows[2])
    checkSection(skins,'Skinning',b.lootRows[2],b.lootRows[3])
    checkSection(pockets,'Pickpocketing',b.lootRows[3],b.lootRows[4])
    eq(b.lootRows[2].stats.text,'1 item · 1/2 corpses on quest · 50.0%')
    setCombined(false);rows('loot100,loot90')
    checkSection(quests,'Quest items',b.lootRows[1],b.lootRows[2])
    assert(not skins:IsShown() and not pockets:IsShown())
    b.lootQualityHidden[3]=true;activate(b.lootSortChoices[5].control);rows('loot100')
    assert(not quests:IsShown())
    b.lootFilter.ResetFilters();setCombined(true)
    checkSection(quests,'Quest items',b.lootRows[1],b.lootRows[2])
    b.lootRows[2].scripts.OnClick(b.lootRows[2],'RightButton')
    eq(popup.data.field,'loot');popup.accept(nil,popup.data)
    assert(not quests:IsShown() and e.loot.rates[90].samples==0)
    checkSection(skins,'Skinning',b.lootRows[1],b.lootRows[2])
    b.lootQualityHidden[1]=true;activate(b.lootSortChoices[2].control);rows('pickpocketLoot102')
    assert(not skins:IsShown() and not b.lootScrollBar:IsShown())
    checkSection(pockets,'Pickpocketing',nil,b.lootRows[1])
    b.lootQualityHidden[3]=true;activate(b.lootSortChoices[2].control);rows('')
    assert(not skins:IsShown() and not pockets:IsShown() and b.noLoot:IsVisible())
    assert(pick:IsVisible() and skin:IsVisible(),'filters leave source icons available')
    b.lootFilter.ResetFilters()
    activate(pick);rows('pickpocketLoot100,pickpocketLoot102')
    assert(not pockets:IsShown() and not skins:IsShown())
    pick.scripts.OnEnter(pick);assert(tips[2]:find('all loot sources'))
    activate(pick)
    local row=b.lootRows[2];row.scripts.OnClick(row,'RightButton')
    assert(popup.text:find('Skinning'));setCombined(false);popup.accept(nil,popup.data)
    assert(not pockets:IsShown() and not skins:IsShown())
    assert(e.skinningLoot.items[100],'a previous view cannot reset a row')
    setCombined(true);row.scripts.OnClick(row,'RightButton');popup.accept(nil,popup.data)
    assert(not skin:IsShown() and pick:IsVisible());header(6)
    rows('loot100,pickpocketLoot100,pickpocketLoot102')
    assert(not skins:IsShown())
    checkSection(pockets,'Pickpocketing',b.lootRows[1],b.lootRows[2])
    eq(e.loot.items[100].drops,2);eq(e.pickpocketLoot.items[100].drops,1)
    eq(e.skinningLoot.rates[100].samples,0)
    e.skinningLoot.items[104]=drop(2)
    e.skinningLoot.rates[104]={samples=3,quests={[7]=1}}
    j.onLootChanged(42,'skinningLoot',{104});tick()
    assert(skin:IsVisible());eq(b.lootRows[2].stats.text,'2 items · 2/3 skins on quest · 66.7%')
    assert(skins==b.lootHeaders.skinningLoot and pockets==b.lootHeaders.pickpocketLoot)
    checkSection(quests,'Quest items',b.lootRows[1],b.lootRows[2])
    assert(not skins:IsShown())
    activate(skin);rows('skinningLoot104');assert(not quests:IsShown() and not skins:IsShown())
    activate(skin)
    names[104]='Tough Hide';b.scripts.OnEvent(b,'GET_ITEM_INFO_RECEIVED',104,true);tick()
    eq(b.lootRows[2].name.text,'Tough Hide')
    for i=105,108 do e.pickpocketLoot.items[i]=drop(5) end
    j.onLootChanged(42,'pickpocketLoot',{105,106,107,108});tick()
    assert(b.lootScrollBar:IsShown());header(26)
    b.search:SetText('Coin purse');tick();eq(b.rows[1].id,42)
    setCombined(false);tick();eq(b.rows[1].id,nil)
    rows('loot100')
    e.loot=nil;e.pickpocketLoot=nil;book:Refresh()
    assert(not pick:IsShown() and skin:IsVisible() and b.lootSortButton:IsVisible())
    assert(not b.lootFilter:IsShown());header(6)
    setCombined(true);rows('skinningLoot104');header(6)
    checkSection(quests,'Quest items',nil,b.lootRows[1]);assert(not skins:IsShown() and not pockets:IsShown())
    e.skinningLoot.items={};book:Refresh()
    assert(not skin:IsShown() and not pick:IsShown() and not b.lootSortButton:IsShown())
    assert(not quests:IsShown() and not skins:IsShown() and not pockets:IsShown())
""")
print('PASS: loot icons, map glow, grey sections, source ordering, live sorting, filtering, search, per-source reset and preference')

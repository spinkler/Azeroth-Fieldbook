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
    local reads=0
    function GetItemInfo(id)
        reads=reads+1
        if names[id] then return names[id],'|Hitem:'..id..'|h['..names[id]..']|h',qualities[id] end
    end
    function GetItemInfoInstant(id) return id,nil,nil,nil,nil,id>=5 and 7 or 4,6 end
    local function drop(quantity,drops) return {quantity=quantity,drops=drops} end
    e.loot={samples=10,items={drop(11,1),drop(4,4),drop(9,2),drop(5,2),drop(2,1),drop(3,3)}}
    e.pickpocketLoot={samples=4,items={[2]=drop(4,4),[5]=drop(1,1)}}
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
        {'Rarity','1,3,2,4,6,5','2,3,1,4,5,6'},
        {'Name','2,3,1,4,6,5','1,3,2,4,5,6'},
        {'Count','2,4,3,1,5,6','1,3,4,2,6,5'},
        {'Drop chance','1,3,4,2,5,6','2,3,4,1,6,5'},
        {'Item ID','1,2,3,4,5,6','4,3,2,1,6,5'},
    }) do
        choose(test[1]);choose('Ascending');order(test[2])
        choose('Descending');order(test[3])
    end
    eq(b.lootScroll:GetVerticalScroll(),0)
    eq(j.revision,revision);eq(j:GetListSort(),'name')
    eq(reads,initialReads,'sorting reuses cached metadata')
    assert(b.skinningHeading:IsVisible())
    choose('Name');choose('Ascending')
    names[4]='Aardvark';qualities[4]=0
    b.scripts.OnEvent(b,'GET_ITEM_INFO_RECEIVED',4,true);b.scripts.OnUpdate(b,0.5)
    order('4,2,3,1,6,5')
    eq(reads,initialReads+1)
    b.lootQualityHidden[3]=true
    choose('Rarity');order('4,1,2,6')
    b.lootFilter.ResetFilters();order('4,1,3,2,6,5')
    choose('Count')
    e.loot.items[2].quantity=21
    j.onLootChanged(42,false);b.scripts.OnUpdate(b,0.5)
    order('4,3,1,2,5,6')
    choose('Drop chance')
    e.loot.items[1].drops=5
    j.onLootChanged(42,false);b.scripts.OnUpdate(b,0.5)
    order('3,4,2,1,5,6')
    eq(reads,initialReads+1)
    b.lootSortButton.scripts.OnClick()
    b.pickpocketButton.scripts.OnClick()
    order('5,2');assert(not b.skinningHeading:IsVisible())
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
    local wolf=j:Ensure(46,false,'Wolf');wolf.category='Beast';wolf.loot=drops(2934)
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
    eq(b.rows[1].id,43);eq(b.rows[2].id,44);eq(b.rows[3].id,nil)
    eq(reads[2318],1,'shared drop IDs are looked up once per search')
    b.typeButtons.Humanoid.scripts.OnClick();eq(b.rows[1].id,nil)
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

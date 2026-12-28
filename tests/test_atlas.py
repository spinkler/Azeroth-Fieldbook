"""Atlas-only storage, navigation, maps, adapters and untrusted report boundary."""
import unittest
from atlas_test_harness import new_atlas
from ui_test_harness import ROOT


class AtlasDataTests(unittest.TestCase):
    def setUp(self):
        self.lua = new_atlas()

    def test_sparse_arrays_cannot_silently_discard_route_stops(self):
        self.lua.execute('''
            -- Lua 5.1 can report #t == 4 for keys 1,2,4,6. Comparing the
            -- length with the key count therefore does not prove contiguity.
            for mask=0,1023 do
                local values,count={},0
                for i=1,10 do
                    if math.floor(mask/2^(i-1))%2==1 then values[i]='x';count=count+1 end
                end
                local contiguous=0;for _ in ipairs(values) do contiguous=contiguous+1 end
                assert(A.Array(values,10)==(contiguous==count),'Sparse list passed validation')
            end
            local route=fixture('Route','route');local id=assert(j:Save(route))
            route.stops={}
            for _,i in ipairs({1,2,4,6}) do route.stops[i]={name='Waypoint '..i} end
            assert(not j:Save(route,id),'Invalid edit must be rejected, not truncated')
            assert(#j:Get(id).stops==0,'Rejected edit must preserve saved data')
            local report=assert(R.Build(j,{title='Test report',region={kind='selection',name='Test region'},
                records={[id]=true}},'Test author'))
            report.records[1].stops=route.stops
            assert(not R.Validate(report) and not R.Encode(report),'Reports must reject sparse lists too')
        ''')

    def test_crud_stable_ids_reload_and_non_destructive_migration(self):
        self.lua.execute('''
            local other={bestiary={private='keep'},gathering={private='keep'}}
            local before=snapshot(other)
            saved.unknown={keep=true};saved.schema=0
            j=ns.CreateAtlasJournal(saved)
            local id=assert(j:Save(fixture()))
            local e=j:Get(id);assert(e.created==now and not e.explored)
            e.name='Edited synthetic cave';now=now+5;assert(j:Save(e,id)==id)
            local value=snapshot(saved);j=ns.CreateAtlasJournal(saved)
            assert(value==snapshot(saved) and saved.schema==1 and saved.unknown.keep)
            assert(j:Get(id).name=='Edited synthetic cave' and j:Get(id).updated==now)
            e=j:Get(id);e.notes='Detached copy';assert(j:Get(id).notes~='Detached copy')
            assert(j:Delete(id) and not j:Get(id))
            assert(j:Save(fixture())~=id and before==snapshot(other))
            local future={schema=999,records={untouched={anything=true}}}
            local raw=snapshot(future);local newer=ns.CreateAtlasJournal(future)
            assert(newer.readOnly and not newer:Save(fixture()))
            newer:SetLayer('cave',false);assert(snapshot(future)==raw)
        ''')

    def test_positions_unpositioned_and_explicit_exploration(self):
        self.lua.execute('''
            for _,bad in ipairs({-1,10001,0/0,math.huge,'5'}) do
                local e=fixture();e.x=bad;assert(not j:Save(e))
            end
            local e=fixture();e.x=nil;assert(not j:Save(e))
            e.y=nil;e.mapID=nil;local id=assert(j:Save(e));assert(not A.Position(j:Get(id)))
            local updated=j:Get(id);updated.mapID=101;updated.x=0;updated.y=0
            assert(j:Save(updated,id) and A.Position(j:Get(id)) and not j:Get(id).explored)
            updated.explored=true;j:Save(updated,id);assert(j:Get(id).explored)
            local x,y,err=A.Coordinates('1.25','99.99');assert(x==125 and y==9999 and not err)
            x,y,err=A.Coordinates('','');assert(not x and not y and not err)
            x,y,err=A.Coordinates('101','');assert(err)
            px,py=0,0;assert(not A.Position(A.CurrentLocation()))
            px,py=0.3,nil;assert(not A.Position(A.CurrentLocation()))
            C_Map=nil;assert(not A.CurrentLocation().mapID)
        ''')

    def test_search_and_layers_are_independent(self):
        self.lua.execute('''
            local id=j:Save(fixture())
            j:Save(fixture('Synthetic camp','camp',102))
            for _,word in ipairs({'entrance','cave','coast','hollow','lantern','ford','chamber'}) do
                assert(#j:List(word,101,false)==1,word)
            end
            assert(#j:List('',101,false)==1 and #j:List('',101,true)==2)
            for _,category in ipairs(A.categories) do
                j:SetLayer(category.id,false);assert(not j:Layer(category.id))
                assert(#j:List('',101,true)==2)
            end
            j:SetLayer('cave',true);assert(j:Layer('cave') and not j:Layer('camp'))
            local reload=ns.CreateAtlasJournal(saved);assert(reload:Layer('cave') and not reload:Layer('camp'))
        ''')

    def test_routes_order_segments_hidden_categories_and_deleted_stops(self):
        self.lua.execute('''
            local a=j:Save(fixture('First','cave',101,1000,1000))
            local b=j:Save(fixture('Second','crossing',101,2000,2000))
            local route=fixture('Synthetic itinerary','route');route.stops={
                {recordID=a,name='First'},{recordID=b,name='Second'},
                {name='Far waypoint',mapID=102,zone='Synthetic hills',x=100,y=200},
                {name='Return waypoint',mapID=101,zone='Synthetic coast',x=4000,y=5000}}
            local id=j:Save(route);route=j:Get(id)
            local pins,segments=j:RouteMap(route,101);assert(#pins==3 and #segments==1 and pins[3].number==4)
            pins,segments=j:RouteMap(route,102);assert(#pins==1 and #segments==0 and pins[1].number==3)
            j:SetLayer('crossing',false);pins,segments=j:RouteMap(route,101);assert(#pins==2 and #segments==0)
            j:SetLayer('route',false);pins,segments=j:RouteMap(route,101);assert(#pins==0 and #segments==0)
            assert(j:MoveStop(route,4,1) and route.stops[1].name=='Return waypoint')
            assert(not j:MoveStop(route,1,0))
            j:Save(route,id);j:Delete(a);route=j:Get(id)
            assert(#route.stops==4 and j:ResolveStop(route.stops[2]).missing)
            assert(j:InZone(route,102));assert(#j:List('itinerary',102,false)==1)
        ''')

    def test_expeditions_associations_and_missing_references(self):
        self.lua.execute(r'''
            local a=j:Save(fixture());local route=j:Save(fixture('Route','route'))
            local note={name='Synthetic expedition',notes='Long journal',related={a,route},
                zones={{mapID=101,zone='Synthetic coast'},{mapID=102,zone='Synthetic hills'}},
                references={{section='gathering',key='herb:synthetic herb',name='Synthetic herb'}}}
            local id=j:Save(note,nil,true);assert(#j:Associated(a)==1)
            note=j:Get(id,true);note.notes=string.rep('notes\n',800);assert(j:Save(note,id,true))
            local reload=ns.CreateAtlasJournal(saved);assert(#reload:Get(id,true).zones==2)
            j:Delete(a);assert(#j:Get(id,true).related==2 and #j:Associated(a)==1)
            source.entries={};local resolved=refs:Resolve(note.references[1]);assert(resolved.missing)
            assert(j:Delete(id,true) and #j:Associated(a)==0)
        ''')

    def test_plain_text_limits_and_provenance_preservation(self):
        self.lua.execute(r'''
            for _,text in ipairs({'|Hitem:1|hClick|h','|Tfake|t','\0bad',string.rep('x',8001)}) do
                local e=fixture();e.notes=text;assert(not j:Save(e))
            end
            local e=fixture();e.provenance={kind='reported',source='Unverified correspondent'}
            local id=j:Save(e);e=j:Get(id);e.provenance={kind='recorded',source='Me'};j:Save(e,id)
            assert(j:Get(id).provenance.kind=='reported' and not j:Get(id).explored)
            assert(A.Safe('|Hfoo|h')=='¦Hfoo¦h')
        ''')

    def test_adapters_read_only_known_targets_and_existing_navigation(self):
        for name in ['SharingReport.lua', 'BestiaryJournal.lua']:
            self.lua.execute((ROOT/name).read_text(encoding='utf-8'), 'AzerothFieldbook', self.lua.globals().ns)
        self.lua.execute('''
            local best=ns.CreateBestiaryJournal({},function() return 42 end)
            local known=best:Ensure(42,true,'Known synthetic creature');known.category='Beast'
            known.abilities.Hidden={state='pending',note='private hidden claim'}
            best:Ensure(99,true,nil)
            local shell={ShowSection=function(_,section,context) opened=section;openedID=context.creatureID;return true end}
            local adapters=ns.CreateAtlasReferences(best,function() return source end,shell)
            local before=snapshot(best.entries)..snapshot(source)
            local list=adapters:List('');assert(#list==2)
            assert(#adapters:List('Hidden')==0 and #adapters:List('private')==0)
            for _,ref in ipairs(list) do assert(not ref.note and not ref.abilities) end
            local ref={section='bestiary',key='42',name='old name'}
            assert(adapters:Resolve(ref).name=='Known synthetic creature')
            assert(adapters:Open(ref) and opened=='bestiary' and openedID==42)
            local ok,summary=adapters:Open({section='gathering',key='herb:synthetic herb',name='Synthetic herb'})
            assert(not ok and summary:find('Synthetic herb',1,true))
            assert(snapshot(best.entries)..snapshot(source)==before)
            best.entries[42]=nil;assert(adapters:Resolve(ref).missing)
            assert(not adapters:Open({section='future',key='unknown',name='Retained reference'}))
        ''')


class AtlasReportTests(unittest.TestCase):
    def setUp(self):
        self.lua = new_atlas()
        self.lua.execute('''
            a=j:Save(fixture());b=j:Save(fixture('Second synthetic place','crossing',102))
            local route=fixture('Synthetic route','route');route.stops={{recordID=a,name='Entrance'},{recordID=b,name='Crossing'}}
            r=j:Save(route)
            n=j:Save({name='Synthetic expedition',notes='Private expedition journal',related={a,b,r},
                zones={{mapID=101,zone='Synthetic coast'}}},nil,true)
            draft={title='Synthetic report',region={kind='selection',name='Synthetic region'},records={[a]=true,[r]=true},notes={},expeditions={}}
        ''')

    def test_selection_local_ids_privacy_explicit_excerpts_and_round_trip(self):
        self.lua.execute('''
            local e=j:Get(a);e.related={b,r};e.references={{section='gathering',key='herb:synthetic herb',name='Synthetic herb'}};j:Save(e,a)
            local p=assert(R.Build(j,draft,'Synthetic author'))
            assert(#p.records==2 and #p.expeditions==0)
            assert(not p.records[1].notes and not p.records[1].access and #p.records[1].references==0)
            assert(p.records[1].id=='r1' and not p.records[1].recordID)
            assert(#p.records[1].related==1 and p.records[1].related[1]=='r2')
            assert(p.records[2].stops[1].ref=='r1' and not p.records[2].stops[2].ref)
            assert(p.records[2].stops[2].name=='Second synthetic place')
            local preview=R.Preview(p);assert(not preview:find('Private lantern',1,true))
            draft.notes[a]=true;draft.expeditions[n]='Only this excerpt';draft.includeReferences=true
            p=assert(R.Build(j,draft,'Synthetic author'))
            assert(p.records[1].notes=='Private lantern note' and #p.records[1].references==1)
            assert(p.expeditions[1].notes=='Only this excerpt' and #p.expeditions[1].related==2)
            local encoded=assert(R.Encode(p));local decoded=assert(R.Decode(encoded))
            assert(R.Encode(decoded)==encoded and snapshot(decoded)==snapshot(p))
            preview=R.Preview(p);assert(preview:find('Only this excerpt',1,true) and not preview:find('Private expedition journal',1,true))
        ''')

    def test_untrusted_input_schema_types_counts_positions_links_and_bytes(self):
        self.lua.execute(r'''
            local good=assert(R.Build(j,draft,'Synthetic author'))
            local function rejects(change) local p=A.Copy(good);change(p);assert(not R.Validate(p)) end
            rejects(function(p) p.version=2 end)
            rejects(function(p) p.evil='unexpected' end)
            rejects(function(p) p.records[1].name='|Hfoo|h' end)
            rejects(function(p) p.records[1].x=10001 end)
            rejects(function(p) p.records[1].y=nil end)
            rejects(function(p) p.records[1].mapID=0 end)
            rejects(function(p) p.records[1].knowledge.kind='confirmed' end)
            rejects(function(p) p.records[1].related={'sender-local-id'} end)
            rejects(function(p) p.records[2].stops[1].ref='r999' end)
            rejects(function(p) p.records[1].explored=true end)
            rejects(function(p) p.records[2].id=p.records[1].id end)
            rejects(function(p) p.records[3]=p.records[1];p.records[2]=nil end)
            rejects(function(p) p.records[1].notes=string.rep('x',8001) end)
            rejects(function(p) p.region={kind='zone',name='Zone'} end)
            rejects(function(p) p.created=math.huge end)
            rejects(function(p) p.records=setmetatable({}, {}) end)
            for _,bad in ipairs({'return function() end','AFBA2:t0:','AFBA1:t99999999:',
                'AFBA1:s9999999:x','AFBA1:s3:a','AFBA1:n3:nan','AFBA1:b2','AFBA1:t2:s1:as1:bs1:as1:c',
                string.rep('x',131073),R.Encode(good)..'trailing'}) do assert(not R.Decode(bad),bad:sub(1,30)) end
            local deep='s1:a';for i=1,14 do deep='t1:s1:a'..deep end;assert(not R.Decode('AFBA1:'..deep))
            local p=A.Copy(good);p.records={}
            for i=1,201 do local e=A.Copy(good.records[1]);e.id='r'..i;p.records[i]=e end
            assert(not R.Validate(p))
            local large=A.Copy(good);large.records={}
            for i=1,20 do local e=A.Copy(good.records[1]);e.id='r'..i;e.notes=string.rep('x',8000);e.related={};large.records[i]=e end
            assert(not R.Validate(large) and not R.Encode(large) and not R.StageReported(large))
        ''')

    def test_missing_selections_and_recipient_staging_never_writes(self):
        self.lua.execute('''
            local e=j:Get(a);e.provenance={kind='reported',source='Prior source'};e.explored=true;j.records[a]=e
            local p=assert(R.Build(j,draft,'Synthetic claimed sender'));local before=snapshot(saved)
            local staged=assert(R.StageReported(p))
            assert(snapshot(saved)==before and staged.records[1].explored==false)
            assert(staged.records[1].provenance.kind=='reported' and staged.records[1].provenance.source=='Synthetic claimed sender')
            assert(staged.records[1].originalKnowledge.kind=='reported' and not staged.records[1].id)
            j:Delete(a);local value,err=R.Build(j,draft,'Synthetic author');assert(not value and err:find('missing'))
            draft.records[a]=nil;value=assert(R.Build(j,draft,'Synthetic author'));assert(value.records[1].stops[1].missing)
            draft.expeditions[n]='Excerpt';j:Delete(n,true);assert(not R.Build(j,draft,'Synthetic author'))
        ''')


class AtlasUITests(unittest.TestCase):
    def setUp(self):
        self.lua = new_atlas(ui=True)

    def test_native_border_corners_and_fixed_sides_on_all_journal_maps(self):
        for name in ['AnglingJournal.lua', 'AnglingMap.lua', 'AnnalsJournal.lua', 'AnnalsMap.lua',
                     'LedgerJournal.lua', 'LedgerIcons.lua', 'LedgerMap.lua', 'LoreJournal.lua',
                     'LoreMap.lua', 'TreasureJournal.lua', 'TreasureMap.lua']:
            self.lua.execute((ROOT / name).read_text(encoding='utf-8'), 'AzerothFieldbook', self.lua.globals().ns)
        self.lua.execute('''
            C_Texture={GetAtlasInfo=function() return {} end}
            local function check(map)
                local left,right,top,bottom
                for _,o in ipairs(objects) do
                    if o.parent and o.parent.parent==map and o.kind=='Texture' then
                        if o.atlas=='!UI-Frame-LeftTile' then left=o end
                        if o.atlas=='!UI-Frame-RightTile' then right=o end
                        if o.atlas=='_UI-Frame-Bot' then
                            if o.points[1][1]=='TOPLEFT' then top=o else bottom=o end
                        end
                    end
                end
                local tl,tr=top.points[1][2],top.points[2][2]
                local bl,br=bottom.points[1][2],bottom.points[2][2]
                -- At 2x the top corners move 4 and 3 pixels, the bottom pair 0 and -1.
                eq(tl.point[2],2);eq(tr.point[2],1.5)
                eq(bl.point[2] or 0,0);eq(br.point[2],-.5)
                assert(left.points[1][2]==tl and left.points[2][2]==bl)
                assert(right.points[1][2]==tr and right.points[2][2]==br)
                for _,side in ipairs({left,right}) do
                    for _,anchor in ipairs(side.points) do
                        eq((anchor[2].point[2] or 0)+(anchor[4] or 0),0,'fixed side edge')
                    end
                end
            end
            local function noop() end
            check(ns.CreateAtlasMap(m,j,noop,noop))
            check(ns.CreateAnglingMap(m,ns.CreateAnglingJournal({}),noop,function() return {} end))
            check(ns.CreateAnnalsMap(m,ns.CreateAnnalsJournal({}),noop,noop))
            check(ns.CreateLedgerMap(m,ns.CreateLedgerJournal({}),noop,noop))
            check(ns.CreateLoreMap(m,ns.CreateLoreJournal({}),function() return nil,nil,101 end,noop,noop))
            local map=ns.CreateTreasureMap(m,ns.CreateTreasureJournal({}),{mapID=101},noop)
            for _,fit in ipairs({.65,1}) do
                map:SetFitScale(fit);map:Render();check(map)
            end
        ''')

    def test_scrollable_index_and_current_map_toggle(self):
        self.lua.execute('''
            assert(j.state.all and not m.scope.afbSelected and m.scope:GetText()=='Current map')
            assert(not m.previous and not m.next)
            for i=1,30 do j:Save(fixture(string.format('Discovery %02d',i),'cave',i<=15 and 101 or 102)) end
            c:Refresh()
            local stride=m.rows[1]:GetHeight()+1
            assert(m.listBody:GetHeight()==30*stride and m.list:GetVerticalScroll()==0)
            m.rows[1].scripts.OnMouseWheel(m.rows[1],-3)
            m.list.scripts.OnVerticalScroll(m.list,m.list:GetVerticalScroll())
            assert(j.state.indexScroll==3*stride and m.rows[1].name:GetText()=='Discovery 04')
            local bottom=m.listBody:GetHeight()-m.list:GetHeight()
            m.list:SetVerticalScroll(bottom);m.list.scripts.OnVerticalScroll(m.list,bottom)
            assert(m.rows[30-math.floor(bottom/stride)].name:GetText()=='Discovery 30')
            local first=c.entries:List('',101,true)[1].id
            c:Select(first);assert(m.list:GetVerticalScroll()==0 and m.rows[1].id==first)
            click(m.scope)
            assert(not j.state.all and m.scope.afbSelected and m.scope:GetText()=='Current map')
            assert(m.listBody:GetHeight()==15*stride and j.state.indexScroll==0)
            m.list:SetVerticalScroll(60)
            m.search:SetText('Discovery 01')
            assert(m.list:GetVerticalScroll()==0 and m.listBody:GetHeight()==462)
            assert(m.rows[1].name:GetText()=='Discovery 01' and not m.rows[2]:IsShown())
            click(m.scope);assert(j.state.all and not m.scope.afbSelected)
        ''')

    def test_discovery_hover_and_safe_text_return_only_one_value(self):
        self.lua.execute(r'''
            assert(select('#',A.Safe('Plain name'))==1,'Safe text leaked gsub replacement count')
            assert(select('#',A.Safe('|Htest|h\1'))==1)
            assert(A.Safe('|Htest|h\1')=='¦Htest¦h')
            assert(select('#',A.Safe(nil))==1)
            for _,category in ipairs(A.categories) do
                local id=j:Save(fixture('Synthetic '..category.label,category.id))
                c:Select(id)
                local selected
                for _,row in ipairs(m.rows) do if row.id==id then selected=row;break end end
                assert(selected)
                selected.scripts.OnEnter(selected)
                assert(GameTooltip:IsShown() and GameTooltip:IsOwned(selected))
                assert(GameTooltip:GetText()=='Synthetic '..category.label)
                assert(GameTooltip.lines[1].text=='Synthetic coast • '..category.label)
                selected.scripts.OnLeave(selected);assert(not GameTooltip:IsShown())
            end
        ''')

    def test_layer_hover_tooltips_use_valid_native_arguments(self):
        self.lua.execute('''
            local control=m.layerMenu
            control.scripts.OnEnter(control)
            assert(GameTooltip:IsShown() and GameTooltip:IsOwned(control))
            assert(GameTooltip:GetText()=='Map layer' and GameTooltip.lines[1].wrap==true)
            control.scripts.OnLeave(control);assert(not GameTooltip:IsShown())
            control.scripts.OnEnter(control)
            shell:ShowSection('test');assert(not GameTooltip:IsShown())
        ''')

    def test_layer_menu_checkboxes_preserve_independent_filters_and_records(self):
        self.lua.execute('''
            local id=j:Save(fixture());c:Select(id)
            local before=snapshot(j.records)
            j.state.showSubzones=true;j.state.showSubzonePoints=true
            click(m.layerMenu);assert(m.layerPanel:IsShown())
            m.layerPanel.scripts.OnShow()
            local checks={};for _,check in ipairs(m.layerPanel.checks) do checks[check.layerID]=check end
            assert(#m.layerPanel.checks==#A.categories+1 and not checks.entrance:GetChecked())
            for _,category in ipairs(A.categories) do
                assert(checks[category.id].icon.texture==category.icon)
            end
            assert(checks.entrance.icon.texture==ns.AtlasEntrances.generic.icon)
            local originalIcon=A.category.cave.icon
            A.category.cave.icon='Interface\\\\Icons\\\\INV_Misc_QuestionMark'
            m.layerPanel.scripts.OnShow()
            assert(checks.cave.icon.texture==A.category.cave.icon)
            A.category.cave.icon=originalIcon
            m.layerPanel.scripts.OnShow()
            checks.cave:SetChecked(false);click(checks.cave)
            assert(not j:Layer('cave') and j:Layer('route') and m.reveal:IsShown())
            assert(snapshot(j.records)==before)
            click(m.layerMenu);assert(not m.layerPanel:IsShown(),'Second click closes the menu')
            click(m.layerMenu);m.layerPanel.scripts.OnShow();assert(not checks.cave:GetChecked())
            m.iconSize.scripts.OnValueChanged(m.iconSize,32)
            assert(j.state.iconSize==32 and snapshot(j.records)==before)
            click(m.reveal);assert(j:Layer('cave'))
            assert(m.map.pins[1]:GetWidth()==36,'Selected pins preserve their size emphasis')
            local reload=ns.CreateAtlasJournal(saved)
            assert(reload.state.iconSize==32 and reload:Layer('cave'))
            assert(j.state.showSubzones and j.state.showSubzonePoints)
            m.iconSize.scripts.OnValueChanged(m.iconSize,6)
            assert(j.state.iconSize==6 and m.map.pins[1]:GetWidth()==10)
            assert(c.entries.borderlessPins and m.map.pins[1].icon.texture==A.category.cave.icon)
            assert(m.layerMenu.parent==m.map and m.layerMenu.point[1]=="TOPLEFT" and m.layerMenu.point[4]==8 and m.layerMenu.point[5]==-8)
            assert(m.cleanPoints.point[2]==754 and m.cleanPoints.point[3]==-60 and m.current==nil)
            m.layerPanel.IsMouseOver=function() return true end
            m.layerPanel.scripts.OnEvent(m.layerPanel,'GLOBAL_MOUSE_DOWN')
            assert(m.layerPanel:IsShown(),'Clicks inside must keep layer choices open')
            m.layerPanel.IsMouseOver=function() return false end
            m.layerMenu.IsMouseOver=function() return true end
            m.layerPanel.scripts.OnEvent(m.layerPanel,'GLOBAL_MOUSE_DOWN')
            assert(m.layerPanel:IsShown(),'The toggle button handles its own click')
            m.layerMenu.IsMouseOver=function() return false end
            m.layerPanel.scripts.OnEvent(m.layerPanel,'GLOBAL_MOUSE_DOWN')
            assert(not m.layerPanel:IsShown(),'Outside clicks dismiss the layer menu')

        ''')

    def test_subzone_dropdown_keeps_choices_open_and_closes_on_navigation(self):
        self.lua.execute('''
            local button,panel=m.subzoneMenu,m.subzoneControls
            assert(button:GetText()=='Sub-zones' and button.arrow and not panel:IsShown())
            assert(button.point[3]==m.zone.point[3] and m.zone.point[2]+m.zone:GetWidth()<button.point[2])
            assert(button.point[2]+button:GetWidth()==922 and panel:GetWidth()==button:GetWidth())
            assert(m.autoEntrances.point[3]==m.automaticMapping.point[3])
            assert(m.autoEntrances.point[2]==m.zone.point[2] and m.automaticMapping.point[2]==button.point[2])
            assert(m.automaticMapping.point[3]-m.automaticMapping:GetHeight()>button.point[3])
            click(button)
            assert(panel:IsVisible() and panel:IsMouseEnabled() and panel:GetFrameLevel()>m.notesOverlay:GetFrameLevel())
            assert(panel.point[2]==button and panel.point[3]=='BOTTOMLEFT')
            local bottom=0
            for _,control in ipairs({m.subzones,m.subzonePoints,m.subzoneLabels,m.hideZoneAreas,m.labelSize}) do
                assert(control.parent==panel and control:IsVisible() and -control.point[3]>bottom)
                bottom=-control.point[3]+control:GetHeight()
                assert(bottom<panel:GetHeight())
            end
            local shading,labels=j.state.showSubzones,j.state.showSubzoneLabels
            m.subzoneLabels:SetChecked(not labels);click(m.subzoneLabels)
            m.labelSize.scripts.OnValueChanged(m.labelSize,12)
            assert(panel:IsShown() and j.state.showSubzoneLabels~=labels and j.state.subzoneLabelSize==12)
            assert(j.state.showSubzones==shading and not j.state.showSubzonePoints)
            panel.IsMouseOver=function() return true end
            panel.scripts.OnEvent(panel,'GLOBAL_MOUSE_DOWN');assert(panel:IsShown())
            panel.IsMouseOver=function() return false end
            panel.scripts.OnEvent(panel,'GLOBAL_MOUSE_DOWN');assert(not panel:IsShown())
            click(button);assert(m.subzoneLabels:GetChecked()~=labels and m.labelSize:GetValue()==12)
            click(button);assert(not panel:IsShown())
            click(m.layerMenu);click(button);assert(panel:IsShown() and not m.layerPanel:IsShown())
            click(m.layerMenu);assert(m.layerPanel:IsShown() and not panel:IsShown())
            click(button);shell:ShowSection('test');shell:ShowSection('atlas')
            assert(button:IsVisible() and not panel:IsShown())
        ''')

    def test_native_shell_size_state_and_page_owned_lifetime(self):
        self.lua.execute('''
            local root=shell:GetFrame();assert(root:GetWidth()==960 and root:GetHeight()==740)
            local entry=fixture();entry.notes=string.rep('Long synthetic note ',180)
            local id=j:Save(entry);c:Select(id)
            m.search:SetText('Synthetic');j.state.all=true;m.details:SetVerticalScroll(22)
            c:OpenEditor(id);c.editor.notes:SetText('Unfinished journal edit')
            c.editor.scroll:SetVerticalScroll(150)
            local active=c.activePage;GameTooltip:Show();shell:ShowSection('test')
            assert(not c.frame:IsShown() and not GameTooltip:IsShown())
            shell:ShowSection('atlas');assert(c.activePage==active and c.editor.notes:GetText()=='Unfinished journal edit')
            assert(j.state.selected==id and j.state.query=='Synthetic' and j.state.all)
            assert(c.editor.scroll:GetVerticalScroll()==150)
            c:Show();assert(m.details:GetVerticalScroll()==22)
            local objectsBefore=#objects
            for i=1,10 do c:OpenEditor(id);c:Show();c:Refresh() end
            assert(#objects==objectsBefore,'editors and map controls are reused')
        ''')

    def test_map_assets_pin_list_zone_sync_layer_reveal_and_overlap(self):
        self.lua.execute('''
            local a=j:Save(fixture('A entrance'));local b=j:Save(fixture('B entrance'))
            local far=j:Save(fixture('Far camp','camp',102));c:Select(a)
            assert(m.map.available and #m.map.pins==1 and #m.map.pins[1].group==2)
            click(m.map.pins[1]);assert(j.state.selected==b)
            click(m.map.pins[1]);assert(j.state.selected==a)
            j:SetLayer('cave',false);c:Refresh();assert(not m.map.pins[1]:IsShown())
            c:Select(b);assert(not j:Layer('cave') and m.reveal:IsShown())
            click(m.reveal);assert(j:Layer('cave') and m.map.pins[1]:IsShown())
            j.state.all=true;c:Refresh();c:Select(far);assert(j.state.mapID==102 and j.state.selected==far)
            mapID=101;shell:ShowSection('test');shell:ShowSection('atlas');assert(j.state.mapID==102)
            C_Map.GetMapArtLayers=nil;c:SetZone(101,'Unavailable');assert(not m.map.available)
            assert(not m.map.pins[1]:IsShown() and m.map.empty:IsShown())
        ''')

    def test_editor_position_picker_crud_and_long_text(self):
        self.lua.execute(r'''
            c:OpenEditor(nil,false,A.CurrentLocation());local p=c.editor
            p.name:SetText('Synthetic new place');p.draft.category='cave';p.notes:SetText(string.rep('Long journal\n',300))
            local id=assert(p:Save());assert(j:Get(id).x==2500 and not j:Get(id).explored)
            p.location.x:SetText('invalid');assert(not p:Save())
            p.location.x:SetText('25');c:ChoosePosition();assert(m.map.placing and c.activePage==m)
            assert(m.position:GetText()=='Cancel' and m.position.afbSelected and m.position.enabled)
            click(m.position)
            assert(not m.map.placing and not c.placeCallback and not c.placeReturn and c.activePage==m)
            assert(not p:IsShown() and j:Get(id).x==2500)
            assert(m.position:GetText()=='Map position' and not m.position.afbSelected)
            c:ChoosePosition()
            m.map.left,m.map.top=100,700;cursorX=100+m.map:GetWidth()/2;cursorY=700-m.map:GetHeight()/2
            m.map.scripts.OnMouseUp(m.map,'LeftButton')
            assert(not m.map.placing and c.activePage==p and p.location.x:GetText()=='50.00')
            assert(m.position:GetText()=='Map position' and not m.position.afbSelected)
            assert(p:Save()==id and j:Get(id).x==5000)
            assert(not p.delete:IsShown());c:Show(m);c:Select(id)
            click(m.deleteButton);click(m.deleteForm.confirm);assert(not j:Get(id))
            local loose=j:Save({name='Unpositioned synthetic note',category='other',notes='Find it later'})
            c:Select(loose);assert(j.state.all and m.rows[1].id==loose)
        ''')

    def test_route_and_expedition_controls_and_connections(self):
        self.lua.execute('''
            local a=j:Save(fixture());local r=fixture('Synthetic route','route');r.stops={{recordID=a,name='Entrance'}}
            local route=j:Save(r);c:Stops(route);assert(c.pages.stops.rows[1]:IsShown())
            c:Waypoint(route);local w=c.pages.waypoint;w.name:SetText('Synthetic waypoint')
            -- Use the real save button found in this bounded panel.
            for _,o in ipairs(objects) do if o.parent==w and o.text=='Save waypoint' then click(o);break end end
            assert(#j:Get(route).stops==2);click(c.pages.stops.rows[2].up);assert(j:Get(route).stops[1].name=='Synthetic waypoint')
            click(c.pages.stops.rows[1].remove);assert(#j:Get(route).stops==1)
            c:Expeditions(a);click(c.pages.picker.extra);c.editor.name:SetText('Synthetic expedition');c.editor.notes:SetText('Field notes')
            local note=assert(c.editor:Save());assert(#j:Associated(a)==1)
            c:Connections(note,true);click(c.pages.picker.rows[2]);assert(#j:Get(note,true).related==2)
            c:Connections(a,false,true);click(c.pages.picker.rows[1]);assert(#j:Get(a).references==1)
            click(c.pages.picker.rows[1].secondary);assert(c.pages.picker.message:GetText():find('Synthetic herb'))
            click(c.pages.picker.rows[1]);assert(#j:Get(a).references==0 and source.entries['herb:synthetic herb'])
            c:OpenEditor(note,true);local editor=c.editor;click(editor.delete)
            click(editor.deleteForm.cancel);assert(j:Get(note,true))
            click(editor.delete);click(editor.deleteForm.confirm);assert(not j:Get(note,true) and j:Get(a))
        ''')

    def test_report_selection_excerpt_preview_and_persisted_draft(self):
        self.lua.execute('''
            local id=j:Save(fixture());local note=j:Save({name='Synthetic journal',notes='SECRET journal'},nil,true)
            c:Report();local p=c.pages.report;p.titleEdit:SetText('Synthetic report')
            click(p.rows[1]);assert(p.draft.records[id] and not p.draft.notes[id])
            local payload=assert(R.Build(j,p.draft,'Tester'));c:ReportPreview(payload)
            assert(not c.pages.preview.preview.text:GetText():find('Private lantern',1,true))
            c:Report();click(p.rows[1].note);click(p.modeButton);click(p.rows[1]);click(p.rows[1].note)
            assert(c.pages.excerpt.text:GetText()=='')
            c.pages.excerpt.text:SetText('Explicit excerpt')
            for _,o in ipairs(objects) do if o.parent==c.pages.excerpt and o.text=='Include this excerpt' then click(o);break end end
            payload=assert(R.Build(j,p.draft,'Tester'));c:ReportPreview(payload)
            local preview=c.pages.preview.preview.text:GetText()
            assert(preview:find('Private lantern',1,true) and preview:find('Explicit excerpt',1,true))
            assert(not preview:find('SECRET journal',1,true))
            assert(R.Decode(c.pages.preview.serialized) and saved.reportDraft.title=='Synthetic report')
        ''')

    def test_map_pool_bound_and_route_line_fallback(self):
        self.lua.execute('''
            for i=1,500 do j:Save(fixture('Synthetic '..i,'other',101,(i*73)%10000,(i*157)%10000)) end
            c:Refresh();assert(#m.map.pins<=192)
            local count=#objects;for i=1,5 do c:Refresh() end;assert(#objects==count)
            local route=fixture('Route','route');route.stops={{name='One',mapID=101,x=1000,y=1000},{name='Two',mapID=101,x=3000,y=3000}}
            local id=j:Save(route);c:Select(id);assert(m.details.text:GetText():find('line rendering is unavailable',1,true))
            function m.map.canvas:CreateLine() return CreateFrame('Texture',nil,self) end
            c:Refresh();assert(m.map.lines[1]:IsShown())
            j:SetLayer('route',false);c:Refresh();assert(not m.map.lines[1]:IsShown())
        ''')

    def test_route_without_stops_uses_its_recorded_map_position(self):
        self.lua.execute('''
            local id=j:Save(fixture('Synthetic passage','route',101,2500,7500))
            local function marker()
                for _,pin in ipairs(m.map.pins or {}) do
                    if pin:IsShown() then
                        for _,entry in ipairs(pin.group) do if entry.id==id then return pin,entry end end
                    end
                end
            end
            c:Refresh()
            local pin,entry=marker();assert(pin,'Unselected positioned passage must have a marker')
            assert(entry.point.x==2500 and entry.point.y==7500 and not entry.number)
            assert(pin.icon.texture==A.category.route.icon)
            click(pin);assert(j.state.selected==id and marker())
            assert(m.details.text:GetText():find('no itinerary stops',1,true))
            assert(#j:Get(id).stops==0,'Rendering must not invent route stops')
            j:SetLayer('route',false);c:Refresh();assert(not marker())
            j:SetLayer('route',true);c:SetZone(102,'Synthetic hills');assert(not marker())
            c:SetZone(101,'Synthetic coast');assert(marker())
            local route=j:Get(id);route.x=nil;route.y=nil;j:Save(route,id);c:Refresh();assert(not marker())
            route.x,route.y=2500,7500
            route.stops={{name='Actual stop',mapID=101,zone='Synthetic coast',x=5000,y=2000}}
            j:Save(route,id);c:Refresh();pin,entry=marker()
            assert(pin and entry.number==1 and entry.point.x==5000)
        ''')

    def test_camp_markers_and_index_use_an_available_icon(self):
        self.lua.execute(r'''
            local unavailable='Interface\\Icons\\INV_Misc_Campfire'
            local function simulateAssets(texture)
                local original=texture.SetTexture
                function texture:SetTexture(path,...)
                    if path==unavailable then self.texture=nil;return false end
                    return original(self,path,...)
                end
            end
            for _,object in ipairs(objects) do if object.kind=='Texture' then simulateAssets(object) end end
            local create=CreateFrame
            function CreateFrame(...)
                local frame=create(...)
                if frame.kind=='Texture' then simulateAssets(frame) end
                return frame
            end
            local id=j:Save(fixture('Synthetic camp','camp'));c:Select(id)
            assert(m.rows[1].icon.texture,'Camp index icon must load')
            local pin=m.map.pins[1]
            assert(pin:IsShown() and pin.icon.texture,'Camp marker must show an icon, not only a border')
            assert(pin.icon.texture==m.rows[1].icon.texture)
            j:SetLayer('camp',false);c:Refresh();assert(not pin:IsShown())
        ''')

    def test_player_arrow_same_map_motion_facing_and_lifetime(self):
        self.lua.execute('''
            local facing=1.2;local reads=0
            function GetPlayerFacing() reads=reads+1;return facing end
            local arrow=m.map.playerArrow
            function arrow:SetRotation(value) self.rotation=value end
            local before=snapshot(saved);c:Refresh()
            assert(arrow:IsShown() and arrow.rotation==1.2)
            assert(arrow.point[4]==px*m.map:GetWidth() and arrow.point[5]==-py*m.map:GetHeight())
            px,py,facing=0.8,0.4,2.4
            local count=reads;m.map.scripts.OnUpdate(m.map,0.05);assert(reads==count)
            m.map.scripts.OnUpdate(m.map,0.05)
            assert(arrow.point[4]==0.8*m.map:GetWidth() and arrow.rotation==2.4)
            assert(snapshot(saved)==before,'Player arrow must not record movement')
            c:SetZone(102,'Synthetic hills');assert(not arrow:IsShown())
            mapID=102;m.map.scripts.OnUpdate(m.map,0.1);assert(arrow:IsShown())
            px=nil;m.map.scripts.OnUpdate(m.map,0.1);assert(not arrow:IsShown())
            px=0.8;facing=nil;m.map.scripts.OnUpdate(m.map,0.1);assert(not arrow:IsShown())
            facing=1;c:Refresh();assert(arrow:IsShown())
            shell:ShowSection('test');assert(not arrow:IsShown() and not m.map.scripts.OnUpdate)
            shell:ShowSection('atlas');assert(arrow:IsShown() and m.map.scripts.OnUpdate)
            C_Map.GetMapArtLayers=nil;c:SetZone(101,'Synthetic coast')
            assert(not arrow:IsShown() and m.map.scripts.OnUpdate,'Coordinates remain live without map art')
        ''')

    def test_larger_maps_live_coordinates_and_clean_selection(self):
        self.lua.execute('''
            local oldScale=math.min(578/1000,302/668)
            assert(math.abs(m.map:GetWidth()-1000*oldScale*1.25*0.99)<0.001)
            assert(math.abs(m.map:GetHeight()-668*oldScale*1.25*0.99)<0.001)
            assert(m.map:GetWidth()<=578 and -m.map.point[5]+m.map:GetHeight()+8<-m.notesOverlay.point[3])
            assert(shell:GetFrame():GetWidth()==960 and shell:GetFrame():GetHeight()==740)
            local id=j:Save(fixture());c:Select(id)
            local pin=m.map.pins[1];assert(pin:IsShown() and not pin.selectedMark and pin:GetWidth()==24)
            assert(m.map.playerCoordinates:GetText()=='Player: 25.00, 75.00')
            px,py=0.1234,0.5678;m.map.scripts.OnUpdate(m.map,0.1)
            assert(m.map.playerCoordinates:GetText()=='Player: 12.34, 56.78')
            c:SetZone(102,'Synthetic hills')
            assert(m.map.playerCoordinates:GetText()=='Player: 12.34, 56.78 (other map)')
            px=nil;m.map.scripts.OnUpdate(m.map,0.1)
            assert(m.map.playerCoordinates:GetText()=='Player coordinates unavailable')
        ''')


    def test_single_click_switches_maps_without_resetting_zoom(self):
        self.lua.execute('''
            local near=j:Save(fixture('Near'))
            local far=j:Save(fixture('Far','camp',102,7500,2500))
            c:Select(near);m.map:ZoomBy(4)
            local zoom=m.map.zoom
            for _,id in ipairs({far,near,far}) do
                local row
                for _,candidate in ipairs(m.rows) do if candidate.id==id then row=candidate;break end end
                assert(row and row.scripts.OnDoubleClick==nil)
                click(row)
                assert(j.state.selected==id and m.map.displayedMapID==j:Get(id).mapID)
                assert(m.map.zoom==zoom and m.map.canvas:GetScale()==zoom)
                local entry=j:Get(id);local w,h=m.map:GetWidth(),m.map:GetHeight()
                assert(math.abs(entry.x/10000*w*zoom-m.map.panX-w/2)<.00001)
                assert(math.abs(entry.y/10000*h*zoom-m.map.panY-h/2)<.00001)
                assert(m.map.pins[1].selectionGlow:IsShown())
            end
            shell:ShowSection('test');shell:ShowSection('atlas')
            assert(m.map.zoom==zoom)
            C_Map.GetMapArtLayers=nil;c:SetZone(101,'Unavailable')
            assert(not m.map.available and m.map.zoom==zoom)
        ''')

    def test_selection_centres_same_map_routes_and_clamps_without_refresh_snapback(self):
        self.lua.execute('''
            local id=j:Save(fixture('Edge','cave',101,0,10000))
            m.map:ZoomBy(100);c:Select(id)
            local map=m.map;local w,h=map:GetWidth(),map:GetHeight()
            assert(map.zoom==4 and map.panX==0 and map.panY==h*3)
            local route=fixture('Route','route')
            route.stops={{name='A',mapID=101,x=4000,y=3000},{name='B',mapID=101,x=8000,y=6000}}
            c:Select(j:Save(route))
            assert(math.abs(w*.6*4-map.panX-w/2)<.00001)
            assert(math.abs(h*.45*4-map.panY-h/2)<.00001)
            map.panX,map.panY=20,30;c:Refresh()
            assert(map.panX==20 and map.panY==30,'Ordinary refresh must not undo manual panning')
            local unknown=fixture('Unknown');unknown.x=nil;unknown.y=nil
            c:Select(j:Save(unknown))
            assert(map.panX==20 and map.panY==30,'Missing coordinates must not invent a centre')
            C_Map.GetMapArtLayers=nil;map:Invalidate();c:Select(id)
            assert(not map.available and map.zoom==4)
        ''')

    def test_selected_pin_glow_tracks_overlap_routes_and_reused_frames(self):
        self.lua.execute('''
            local a=j:Save(fixture('A'));local b=j:Save(fixture('B'))
            local other=j:Save(fixture('Other','camp',101,8000,2000));c:Select(a)
            local function assertGlow()
                local count=0
                for _,pin in ipairs(m.map.pins) do
                    local selected=false
                    if pin:IsShown() then
                        for _,marker in ipairs(pin.group) do
                            if marker.id==j.state.selected then selected=true end
                        end
                    end
                    assert(pin.selectionGlow:IsShown()==selected,'Only selected marker groups glow')
                    if selected then count=count+1 end
                end
                return count
            end
            assert(assertGlow()==1 and #m.map.pins[1].group==2)
            click(m.map.pins[1]);assert(j.state.selected==b and assertGlow()==1)
            c:Select(other);assert(assertGlow()==1)
            j:SetLayer('camp',false);c:Refresh();assert(assertGlow()==0)
            local route=fixture('Route','route');route.stops={{recordID=a},{name='Second',mapID=101,x=6000,y=4000}}
            local id=j:Save(route);c:Select(id);assert(assertGlow()==2)
            local objectsBefore=#objects
            for i=1,5 do c:Select(a);c:Select(id) end
            assert(#objects==objectsBefore,'Glows are reused with their marker frames')
            c:SetZone(102,'Synthetic hills');assert(assertGlow()==0)
            c:SetZone(101,'Synthetic coast');assert(assertGlow()==2)
        ''')

    def test_cursor_zoom_bounds_placement_and_section_independence(self):
        self.lua.execute('''
            local map=m.map;local w,h=map:GetWidth(),map:GetHeight()
            map.left,map.top=0,h
            cursorX,cursorY=w*0.25,h*0.25
            map.scripts.OnMouseWheel(map,1)
            assert(map.zoom==1.25 and map:GetWidth()==w and map:GetHeight()==h)
            assert(math.abs((map.panX+w*0.25)/(w*map.zoom)-0.25)<0.00001)
            assert(math.abs((map.panY+h*0.75)/(h*map.zoom)-0.75)<0.00001)
            local x,y
            local independent=ns.CreateAtlasMap(m,j,function() end,function(a,b) x,y=a,b end)
            independent:Render(101);independent.left,independent.top=0,h
            independent:ZoomBy(1);independent.placing=true
            independent.scripts.OnMouseUp(independent,'LeftButton')
            assert(x==2500 and y==7500,'Placement must undo cursor-centred zoom')
            map:ZoomBy(100);assert(map.zoom==4 and independent.zoom==1.25)
            c:Refresh();assert(map.zoom==4,'Same-map refresh must retain zoom')
            map:ZoomBy(-100);assert(map.zoom==1 and map.panX==0 and map.panY==0)
            local id=j:Save(fixture());c:Select(id)
            map.pins[1].scripts.OnMouseWheel(map.pins[1],1);assert(map.zoom==1.25)
            c:SetZone(102,'Other');assert(map.zoom==1.25 and map.panX==0 and map.panY==0)
            map.available=false;map:ZoomBy(1);assert(map.zoom==1.25)
        ''')

    def test_native_region_highlight_tracks_cursor_zoom_and_lifetime(self):
        self.lua.execute('''
            local map=m.map;local w,h=map:GetWidth(),map:GetHeight()
            map.left,map.top=0,h;cursorX,cursorY=w*.25,h*.25
            map.IsMouseOver=function() return true end
            local calls=0
            C_Map.GetMapHighlightInfoAtPosition=function(id,x,y)
                calls=calls+1
                assert(math.abs(x-.25)<.00001 and math.abs(y-.75)<.00001)
                return 12345,nil,.8,.9,.2,.3,.1,.4
            end
            map:UpdateRegionHighlight()
            local glow=map.regionHighlight
            assert(glow:IsShown() and glow.texture==12345)
            assert(math.abs(glow:GetWidth()-w*.2)<.001 and math.abs(glow.point[5]+h*.4)<.001)
            assert(glow.texCoord[2]==.8 and glow.texCoord[4]==.9)
            map:ZoomBy(1);assert(glow:IsShown(),'Highlight uses the same zoom transform as clicks')
            map.placing=true;map:UpdateRegionHighlight();assert(not glow:IsShown())
            map.placing=false
            ns.IsMapClickNavigationEnabled=function() return false end
            map:UpdateRegionHighlight();assert(not glow:IsShown())
            ns.IsMapClickNavigationEnabled=function() return true end
            map:UpdateRegionHighlight();assert(glow:IsShown())
            map.scripts.OnLeave(map);assert(not glow:IsShown())
            map.IsMouseOver=function() return false end
            local before=calls;map:UpdateRegionHighlight();assert(calls==before)
            map.IsMouseOver=function() return true end
            C_Map.GetMapHighlightInfoAtPosition=function() return nil end
            map:UpdateRegionHighlight();assert(not glow:IsShown())
            C_Map.GetMapHighlightInfoAtPosition=function() error('unavailable') end
            map:UpdateRegionHighlight();assert(not glow:IsShown())
            C_Map.GetMapHighlightInfoAtPosition=nil;map:UpdateRegionHighlight()
            map.scripts.OnHide(map);assert(not glow:IsShown())
        ''')

    def test_highlight_zone_tooltip_tracks_region_and_clears(self):
        self.lua.execute("""
            local map=m.map;local w,h=map:GetWidth(),map:GetHeight()
            map.left,map.top=0,h;cursorX,cursorY=w*.25,h*.25
            map.IsMouseOver=function() return true end
            GameTooltip:Hide()
            C_Map.GetMapHighlightInfoAtPosition=function() return 12345,nil,.8,.9,.2,.3,.1,.4 end
            local target={mapID=102,name='Synthetic hills'}
            C_Map.GetMapInfoAtPosition=function(id,x,y)
                assert(math.abs(x-.25)<.00001 and math.abs(y-.75)<.00001)
                return target
            end
            map:UpdateRegionHighlight()
            assert(GameTooltip:IsShown() and GameTooltip:GetText()=='Synthetic hills')
            assert(GameTooltip:IsOwned(map.regionTooltipOwner))
            map.subzoneHover=true;map.subzoneModel=map.subzoneModel or {}
            GameTooltip:SetOwner(map,'ANCHOR_LEFT');GameTooltip:SetText('Sub-zone observations');GameTooltip:Show()
            map:UpdateRegionHighlight();map:SubzoneHover()
            assert(GameTooltip:GetText()=='Synthetic hills' and GameTooltip:IsOwned(map.regionTooltipOwner))
            target={mapID=103,name='Another zone'};map:UpdateRegionHighlight()
            assert(GameTooltip:GetText()=='Another zone')
            target=nil;map:UpdateRegionHighlight();assert(not GameTooltip:IsShown())
            target={mapID=102,name='Synthetic hills'};map:UpdateRegionHighlight()
            map.scripts.OnLeave(map);assert(not GameTooltip:IsShown())
            map:UpdateRegionHighlight();map.placing=true;map:UpdateRegionHighlight()
            assert(not GameTooltip:IsShown())
            map.placing=false
            local pin=CreateFrame('Frame');GameTooltip:SetOwner(pin,'ANCHOR_LEFT')
            GameTooltip:SetText('Discovery');GameTooltip:Show();map:UpdateRegionHighlight()
            assert(GameTooltip:IsOwned(pin) and GameTooltip:GetText()=='Discovery')
            GameTooltip:Hide();map:UpdateRegionHighlight();map:SuspendPlayer()
            assert(not GameTooltip:IsShown())
        """)

    def test_world_map_click_navigation_and_toggle(self):
        self.lua.execute('''
            local map=m.map;local w,h=map:GetWidth(),map:GetHeight()
            map.left,map.top=0,h;cursorX,cursorY=w*.25,h*.25
            C_Map.GetMapInfo=function(id) return {mapID=id,name='Map '..id,parentMapID=id==101 and 100 or 0} end
            C_Map.GetMapInfoAtPosition=function(id,x,y)
                assert(id==100 and math.abs(x-.25)<.00001 and math.abs(y-.75)<.00001)
                return {mapID=101,name='Child zone'}
            end
            map.scripts.OnMouseUp(map,'RightButton');assert(j.state.mapID==100)
            map:ZoomBy(1);map.scripts.OnMouseUp(map,'LeftButton')
            assert(j.state.mapID==101 and map.zoom==1.25)
            ns.IsMapClickNavigationEnabled=function() return false end
            map.scripts.OnMouseUp(map,'RightButton');assert(j.state.mapID==101)
            ns.IsMapClickNavigationEnabled=function() return true end
            map.placing=true;map.scripts.OnMouseUp(map,'RightButton');assert(j.state.mapID==101)
            map.placing=false;map.scripts.OnMouseUp(map,'RightButton')
            map.scripts.OnMouseUp(map,'RightButton');assert(j.state.mapID==100,'root stays put')
            C_Map.GetMapInfoAtPosition=function() error('unavailable') end
            map.scripts.OnMouseUp(map,'LeftButton');assert(j.state.mapID==100)
        ''')

    def test_zoomed_drag_panning_clamps_and_suppresses_click_navigation(self):
        self.lua.execute('''
            local map=m.map;local w,h=map:GetWidth(),map:GetHeight()
            map.left,map.top=0,h;cursorX,cursorY=w/2,h/2
            local navigation=0
            C_Map.GetMapInfoAtPosition=function() navigation=navigation+1;return nil end
            map:ZoomBy(2);local px,py=map.panX,map.panY
            map.scripts.OnMouseDown(map,'LeftButton')
            cursorX,cursorY=cursorX-20,cursorY+30;map:UpdatePan()
            assert(math.abs(map.panX-px-20)<.001 and math.abs(map.panY-py-30)<.001)
            map.scripts.OnMouseUp(map,'LeftButton');assert(navigation==0)
            map.scripts.OnMouseDown(map,'LeftButton');cursorX=cursorX+1
            map.scripts.OnMouseUp(map,'LeftButton');assert(navigation==1,'tiny movement remains a click')
            map:StartPan('LeftButton');cursorX,cursorY=100000,-100000;map:UpdatePan()
            assert(map.panX==0 and map.panY==0);map:FinishPan()
            map:StartPan('LeftButton');cursorX,cursorY=-100000,100000;map:UpdatePan()
            assert(map.panX==w*(map.zoom-1) and map.panY==h*(map.zoom-1))
            map.scripts.OnHide(map);local x=map.panX;cursorX=0;map:UpdatePan();assert(map.panX==x)
            map:ZoomBy(-100);map:StartPan('LeftButton');cursorX=100;map:UpdatePan()
            assert(map.panX==0 and not map:FinishPan(),'unzoomed maps do not pan')
        ''')

    def test_single_zone_menu_selects_map_without_creating_records(self):
        self.lua.execute('''
            local chosen
            local function description()
                local d={}
                function d:SetScrollMode() end
                function d:CreateDivider() end
                function d:CreateTitle() end
                function d:CreateButton(text,action)
                    if text=='Synthetic hills' then chosen=action end
                    return description()
                end
                return d
            end
            MenuUtil={CreateContextMenu=function(owner,generate)
                assert(owner==m.zone);generate(owner,description())
            end}
            local before=#j:List('',nil,true)
            assert(m.continent==nil and m.zone:GetWidth()==306 and m.layerMenu:GetWidth()==m.layerMenu:GetHeight())
            m.zone.scripts.OnClick(m.zone);assert(chosen);chosen()
            assert(j.state.mapID==102 and #j:List('',nil,true)==before)
        ''')

    def test_details_tabs_preserve_scroll_links_and_itinerary_actions(self):
        self.lua.execute('''
            local tabs,actions=m.detailButtons,m.detailActions
            local function has(value) return m.details.text:GetText():find(value,1,true) end
            assert(tabs.notes.afbSelected and has('Select a discovery'))
            assert(not tabs.access.enabled and not tabs.route.enabled and not tabs.connections.enabled and not tabs.linked.enabled)
            local place=assert(j:Save(fixture('Ford')))
            local r=fixture('Coastal trail','route')
            r.provenance={kind='reported',source='A traveller'};r.explored=true
            r.notes=string.rep('A long route note ',100);r.access=string.rep('Approach by water ',80);r.interiorMapID=201
            r.related={place};r.references={{section='gathering',key='herb:synthetic herb',name='Synthetic herb'}}
            r.stops={{recordID=place,name='Ford'},{name='Hill',mapID=102,zone='Synthetic hills',x=300,y=400}}
            local id=assert(j:Save(r))
            assert(j:Save({name='Coastal expedition',related={id}},nil,true))
            c:Select(id)
            assert(has('Coastal trail') and has('Route / Passage') and has('Synthetic coast / Synthetic hollow'))
            assert(has('25.0, 75.0') and has('reported (A traveller)') and has('Explored') and has('Created') and has('Updated'))
            assert(has('A long route note') and not has('Approach by water'))
            m.details:SetVerticalScroll(100);click(tabs.access)
            assert(tabs.access.afbSelected and not tabs.notes.afbSelected and m.details:GetVerticalScroll()==0)
            assert(has('Approach by water') and has('Synthetic chamber') and has('201') and not has('A long route note'))
            m.details:SetVerticalScroll(55);click(tabs.notes);assert(m.details:GetVerticalScroll()==100)
            click(tabs.access);assert(m.details:GetVerticalScroll()==55)
            click(tabs.route)
            assert(has('From Ford to Hill') and has('1. Ford') and has('2. Hill') and has('another map / unresolved'))
            assert(actions.route:IsVisible() and not actions.linked:IsVisible() and not actions.connections:IsVisible())
            click(actions.route);assert(c.activePage==c.pages.stops and c.pages.stops.id==id)
            click(c.pages.stops.back);assert(tabs.route.afbSelected)
            click(tabs.connections);assert(has('Ford') and has('Synthetic herb') and not has('Coastal expedition'))
            click(actions.connections);assert(c.activePage==c.pages.picker and c.pages.picker.config.title:find('Atlas connections'))
            click(c.pages.picker.back);assert(tabs.connections.afbSelected)
            click(tabs.linked);assert(has('Coastal expedition') and not has('Synthetic herb'))
            click(actions.linked);assert(c.pages.picker.rows[1].data.checked)
            click(c.pages.picker.rows[1].secondary);click(c.pages.picker.back)
            assert(tabs.linked.afbSelected and not has('Coastal expedition') and #j:Associated(id)==0)
            source.entries={};j:Delete(place)
            click(tabs.connections);assert(has('(missing)') and has('Synthetic herb (unavailable)'))
            click(tabs.route);assert(has('Ford (missing)'))
            c:Select(assert(j:Save({name='New camp',category='camp'})))
            assert(tabs.notes.afbSelected and has('Unpositioned') and m.details:GetVerticalScroll()==0)
            assert(not tabs.route.enabled and not actions.route:IsShown())
            tabs.route.scripts.OnClick(tabs.route);assert(tabs.notes.afbSelected)
            tabs.route.scripts.OnEnter(tabs.route);assert(GameTooltip.lines[1].text:find('Route / Passage'))
        ''')

    def test_map_first_geometry_reversal_zoom_and_placement_from_full_reader(self):
        self.lua.execute('''
            local map,button=m.map,m.map.expandButton
            local function tick(dt) m.mapArea.scripts.OnUpdate(m.mapArea,dt) end
            local function reader() click(m.expand);m.notesOverlay.scripts.OnUpdate(m.notesOverlay,.18) end
            local function near(a,b) assert(math.abs(a-b)<.001) end
            local w,h=map:GetWidth(),map:GetHeight()
            local function full()
                assert(button.afbSelected and map.expanded and map:GetScale()==1)
                assert(map.point[4]==632 and map.point[5]==-185 and map:GetWidth()==w and map:GetHeight()==h)
                assert(m.notesOverlay.point[2]==342 and m.notesOverlay.point[3]==-572)
                assert(m.notesOverlay:GetWidth()==580 and m.notesOverlay:GetHeight()==129)
                assert(m.details:GetWidth()==555 and m.details:GetHeight()==96 and m.details.point[3]==-33)
                assert(map.levelsText.point[2]==button and map.observationText.points[2][2]==map.levelsText)
            end
            full()
            button.scripts.OnEnter(button);assert(GameTooltip:GetText()=='Minimise map')
            local id=assert(j:Save(fixture('Marker')));c:Select(id);click(m.detailButtons.access)
            map:ZoomBy(2);local zoom,x,y=map.zoom,map.panX,map.panY
            click(button);tick(.08)
            assert(map:GetScale()<1 and map:GetScale()>.65 and m.details:GetHeight()>96 and m.details:GetHeight()<226)
            near(map.point[5]*map:GetScale(),-185)
            assert((map:GetHeight()+4-map.point[5])*map:GetScale()<-m.notesOverlay.point[3]-4)
            near(map:GetScale()*button:GetScale(),1)
            click(button);tick(.24);full()
            click(button);tick(.24)
            assert(not button.afbSelected and not map.expanded and not m.mapArea.scripts.OnUpdate)
            near(map:GetWidth(),w*.65);near(map:GetHeight(),h*.65);near(map.panX,x*.65);near(map.panY,y*.65)
            assert(map.zoom==zoom and map.displayedMapID==101 and map.pins[1].selected)
            assert(map.point[5]==-185 and m.side.point[3]==map.point[5] and map.levelsText.point[2]==m.side and m.side:IsVisible())
            assert(m.zone.point[3]==-143 and m.subzoneMenu:IsVisible() and m.layerMenu:IsVisible())
            assert(m.notesOverlay.point[3]==-442 and m.details:GetHeight()==226 and m.detailButtons.access.afbSelected)
            reader();assert(m.details:GetHeight()==483 and not m.mapArea:IsShown() and m.zone:IsVisible())
            click(m.subzoneMenu);assert(m.subzoneControls:IsVisible());click(m.subzoneMenu)
            reader();assert(m.details:GetHeight()==226 and m.mapArea:IsShown())
            click(button);tick(.24);full();near(map.panX,x);near(map.panY,y)
            assert(map.zoom==zoom and m.detailButtons.access.afbSelected)
            reader();click(m.position);m.notesOverlay.scripts.OnUpdate(m.notesOverlay,.18)
            assert(map.placing and map:IsVisible() and not m.notesExpanded and m.details:GetHeight()==96)
            click(m.position);assert(not map.placing and j:Get(id).x==2500)
            click(button);tick(.04);shell:ShowSection('test')
            assert(not m.mapArea.scripts.OnUpdate and not m.notesOverlay.scripts.OnUpdate)
            shell:ShowSection('atlas')
            near(map:GetWidth(),w*.65);assert(map.displayedMapID==101 and map.zoom==zoom)
            C_Map.GetMapArtLayers=function() end;map:Invalidate();c:Refresh()
            assert(map.empty:IsShown() and map.empty:GetWidth()<=map:GetWidth())
            click(m.detailButtons.notes);assert(m.details.text:GetText():find('Map unavailable',1,true))
        ''')

    def test_long_index_titles_scroll_and_reset_without_losing_the_tooltip(self):
        self.lua.execute('''
            local name=string.rep('Long discovery ',6)
            c:Select(assert(j:Save(fixture(name))))
            local row=m.rows[1];local view=row.nameViewport
            assert(row.name.textColor[2]==.82 and row.zone.textColor[2]==1 and row.highlightTexture and row.divider)
            row.scripts.OnEnter(row);view.scripts.OnUpdate(view,1.2)
            assert(view:GetHorizontalScroll()>0 and GameTooltip:GetText()==name)
            row.scripts.OnLeave(row)
            assert(view:GetHorizontalScroll()==0 and not view.scripts.OnUpdate and not GameTooltip:IsShown())
        ''')

    def test_footer_expansion_reversal_and_scroll_clamping(self):
        self.lua.execute("""
            m.details.text:SetText(string.rep('Long field note\\n',100))
            c:SizeDetails()
            local contentHeight=m.detailBody:GetHeight()
            m.details:SetVerticalScroll(math.max(0,contentHeight-m.details:GetHeight()))
            c:Expand();m.notesOverlay.scripts.OnUpdate(m.notesOverlay,0.09)
            assert(m.details:GetHeight()>96 and m.details:GetHeight()<483)
            c:Expand();m.notesOverlay.scripts.OnUpdate(m.notesOverlay,0.18)
            assert(not m.notesExpanded and m.details:GetHeight()==96)
            c:Expand();m.notesOverlay.scripts.OnUpdate(m.notesOverlay,0.18)
            assert(m.notesExpanded and m.details:GetHeight()==483)
            assert(m.details:GetVerticalScroll()<=math.max(0,m.detailBody:GetHeight()-483))
            m.details.text:SetText('Short note');c:SizeDetails()
            assert(m.details:GetVerticalScroll()==0)
            c:Expand();m.notesOverlay.scripts.OnUpdate(m.notesOverlay,0.18)
            assert(m.details:GetHeight()==96 and m.details:GetVerticalScroll()==0)
        """)

    def test_selected_zone_range_excludes_critters_and_unobserved_levels(self):
        self.lua.execute("""
            local best={entries={
                [1]={personalEncountered=true,category='Beast',levelMin=10,levelMax=14,locations={['Synthetic coast']=true}},
                [2]={personalEncountered=true,category='Humanoid',levelMin=20,levelMax=20,locations={['Synthetic coast']=true}},
                [3]={personalEncountered=true,category='Critter',levelMin=1,levelMax=1,locations={['Synthetic coast']=true}},
                [4]={personalEncountered=false,category='Beast',levelMin=80,levelMax=80,locations={['Synthetic coast']=true}},
                [5]={personalEncountered=true,category='Beast',levelMin=-1,levelMax=-1,locations={['Synthetic coast']=true}},
                [6]={personalEncountered=true,category='Beast',levelMin=30,levelMax=32,locations={['Synthetic hills']=true}},
            }}
            local adapter=ns.CreateAtlasReferences(best,nil,shell)
            assert(adapter:ObservedLevelRange(101)==nil,'Global level ranges cannot establish a zone level')
            for _,e in pairs(best.entries) do
                e.levelsByZone={[next(e.locations)]={[e.levelMin]=true,[e.levelMax]=true}}
            end
            local before=snapshot(best)
            assert(select(1,adapter:ObservedLevelRange(101))==10 and select(2,adapter:ObservedLevelRange(101))==20)
            assert(select(1,adapter:ObservedLevelRange(102))==30 and select(2,adapter:ObservedLevelRange(102))==32)
            assert(adapter:ObservedLevelRange(100)==nil)
            assert(adapter:ObservedLevelRange(999)==nil)
            assert(snapshot(best)==before,'Atlas ranges never mutate Bestiary records')
            m.map.observedLevelRange=function(id) return adapter:ObservedLevelRange(id) end
            c:SetZone(101,'Synthetic coast')
            local prefix='|cffffd100Observed levels:|r '
            assert(m.map.levelsText:GetText()==prefix..'10–20')
            c:SetZone(102,'Synthetic hills')
            assert(m.map.levelsText:GetText()==prefix..'30–32')
            best.entries[6]=nil;c:Refresh()
            assert(m.map.levelsText:GetText()==prefix..'Unknown')
            best.entries[1].levelsByZone['Synthetic coast'][24]=true;c:SetZone(101,'Synthetic coast')
            assert(m.map.levelsText:GetText()==prefix..'10–24')
            best.entries[1]=nil;best.entries[2].levelMin=20;c:Refresh()
            assert(m.map.levelsText:GetText()==prefix..'20')
        """)

    def test_minimised_map_shows_level_distribution_and_links_in_right_panel(self):
        self.lua.execute("""
            local map=m.map
            local best={entries={}}
            function best:GetCreatureName(id) return self.entries[id].name end
            local function add(id,name,level,zone)
                zone=zone or 'Synthetic coast'
                best.entries[id]={name=name,personalEncountered=true,category='Beast',locations={[zone]=true},
                    levelsByZone={[zone]={[level]=true}}}
            end
            add(1,'Stonelash Scorpid',54)
            add(2,'Twilight Overlord',61);add(3,'Twilight Scout',61)
            for level=55,60 do
                for i=1,level==57 and 11 or 3 do add(level*100+i,'Pack '..i,level) end
            end
            add(4,'Hawk',33,'Synthetic hills')
            local adapter=ns.CreateAtlasReferences(best,nil,shell)
            map.observedLevelRange=function(...) return adapter:ObservedLevelRange(...) end
            local opened
            function refs:OpenLevelCreature(chart,item) opened={chart.mapID,item.id};return true end
            local function resize()
                click(map.expandButton);m.mapArea.scripts.OnUpdate(m.mapArea,.24)
            end
            local hover=map.levelHover
            assert(map.expanded and not map.inlineLevels)
            hover.scripts.OnEnter(hover);local popup=hover.chart
            assert(popup:IsVisible())
            resize()
            local panel,scroll=map.inlineLevels,m.infoScroll
            assert(not hover:IsShown() and not popup:IsShown() and not popup.data)
            hover.scripts.OnEnter(hover);assert(not popup:IsShown())
            assert(scroll.parent==m.side and panel.parent==m.infoBody and panel:IsVisible() and not panel.clamped)
            assert(scroll:GetWidth()+scroll.ScrollBar:GetWidth()<=m.side:GetWidth())
            assert(scroll:GetHeight()+map.levelsText:GetStringHeight()+10<=m.side:GetHeight())
            assert(m.detailButtons.notes.afbSelected and m.details:GetHeight()==226)
            assert(map.levelsText:GetText():find('54–61',1,true) and panel.title:GetText()=='Bestiary entries by level')
            local plot=panel.plot
            assert(plot:IsVisible() and plot.peak:GetText()=='11' and #plot.bars==8)
            for i=1,8 do
                assert(plot.ticks[i]:IsVisible() and plot.ticks[i]:GetText()==tostring(53+i))
                local bar=plot.bars[i]
                assert(bar.point[4]+bar:GetWidth()/2<=panel:GetWidth() and bar:GetHeight()<=plot:GetHeight())
            end
            assert(panel:GetHeight()<=scroll:GetHeight(),'The eight-level summary should fit before scrolling')
            assert(panel.low:GetText():find('Stonelash Scorpid',1,true))
            assert(panel.high:GetText():find('Twilight Overlord|h|r (+1 more)',1,true))
            assert(map.observationText.parent==m.infoBody and map.observationText.point[2]==panel)
            assert(m.weatherHover.parent==m.infoBody and m.milestoneNotice.parent==m.infoBody)
            panel.scripts.OnHyperlinkClick(panel,'afblevel:1',nil,'LeftButton')
            assert(opened[1]==101 and opened[2]==1 and panel:IsShown())
            local bar=plot.bars[4]
            bar.scripts.OnEnter(bar);bar.scripts.OnUpdate(bar,.04);bar.scripts.OnLeave(bar)
            assert(not panel.list:IsShown() and not bar.scripts.OnUpdate)
            bar.scripts.OnEnter(bar);bar.scripts.OnUpdate(bar,.12)
            assert(panel.selected==bar and panel.list:IsVisible() and panel.list.names:GetText():find('Pack 11',1,true))
            assert(scroll.ScrollBar:IsShown() and m.infoBody:GetHeight()>=panel:GetHeight()+map.observationText:GetStringHeight())
            panel.list.scripts.OnHyperlinkEnter(panel.list,'afblevel:5701')
            assert(GameTooltip:IsOwned(panel) and GameTooltip:IsShown())
            scroll.scripts.OnMouseWheel(scroll,-1)
            assert(scroll:GetVerticalScroll()>0 and not GameTooltip:IsShown())
            panel.list.scripts.OnHyperlinkClick(panel.list,'afblevel:5701',nil,'LeftButton')
            assert(opened[1]==101 and opened[2]==5701)
            m.side.IsMouseOver=function() return true end;panel.scripts.OnUpdate(panel,.3)
            assert(panel.list:IsShown())
            add(5,'Another encounter',57);eventJournal.zoneLevelRevision=1;m.scripts.OnUpdate(m,.01)
            assert(plot.peak:GetText()=='12' and panel.list.names:GetText():find('Another encounter'))
            assert(scroll:GetVerticalScroll()>0)
            m.side.IsMouseOver=function() return false end;panel.scripts.OnUpdate(panel,.2)
            assert(not panel.list:IsShown() and panel:IsVisible() and not panel.scripts.OnUpdate)
            assert(scroll:GetVerticalScroll()==0 and plot:IsVisible() and panel.high:IsVisible())
            c:SetZone(102,'Synthetic hills')
            assert(panel.low:GetText():find('Hawk') and plot.ticks[1]:GetText()=='33' and not plot.bars[2]:IsShown())
            c:SetZone(100,'Synthetic continent')
            assert(not plot:IsShown() and not panel.low:IsShown() and panel.title:GetText():find('No creature'))
            assert(not panel.data and not panel.selected and not panel.list:IsShown())
            c:SetZone(101,'Synthetic coast')
            resize()
            assert(hover:IsVisible() and not popup:IsShown() and not panel:IsVisible() and not panel.data)
            assert(map.observationText.parent==m.mapControls and m.weatherHover.parent==m.mapControls)
            hover.scripts.OnEnter(hover);assert(hover.chart==popup and popup:IsVisible() and popup.plot.peak:GetText()=='12')
            resize();assert(panel==map.inlineLevels and panel:IsVisible() and not popup:IsShown())
        """)

    def test_minimised_level_chart_groups_wide_ranges_and_keeps_weather_accessible(self):
        self.lua.execute("""
            local map=m.map
            local data={mapID=101,zone='Synthetic coast',counts={},members={},byID={}}
            for _,level in ipairs({1,2,3,1000}) do
                data.counts[level]=1;data.members[level]={level}
                data.byID[level]={name='Creature '..level,id=level,level=level,count=1}
            end
            data.lowest=data.byID[1];data.highest=data.byID[1000]
            map.observedLevelRange=function(_,details) return 1,1000,details and data or nil end
            function j:WeatherText() return string.rep('Heavy rain, light snow, moderate sandstorm. ',12) end
            click(map.expandButton);m.mapArea.scripts.OnUpdate(m.mapArea,.24)
            local panel=map.inlineLevels;local bars=panel.plot.bars
            assert(#bars<=33 and bars[1]:GetWidth()>=2 and bars[#bars]:IsVisible())
            assert(panel.plot.ticks[#bars]:GetText()=='1000')
            assert(map.observationText:GetText():find('moderate sandstorm') and m.infoScroll.ScrollBar:IsShown())
            m.weatherHover.scripts.OnEnter(m.weatherHover)
            assert(GameTooltip:IsOwned(m.weatherHover) and GameTooltip:IsShown())
            m.weatherHover.scripts.OnLeave(m.weatherHover)
            bars[1].scripts.OnEnter(bars[1]);bars[1].scripts.OnUpdate(bars[1],.12)
            for level=1,3 do assert(panel.list.names:GetText():find(level..'|r   ',1,true)) end
            assert(not map.levelHover.chart)
            click(map.expandButton);m.mapArea.scripts.OnUpdate(m.mapArea,.24)
            assert(not panel.scripts.OnUpdate and not panel.list:IsShown())
        """)

    def test_level_hover_distributions_and_extremes(self):
        for name in ['SharingReport.lua', 'BestiaryJournal.lua']:
            self.lua.execute((ROOT/name).read_text(encoding='utf-8'), 'AzerothFieldbook', self.lua.globals().ns)
        self.lua.execute("""
            local db={}
            local best=ns.CreateBestiaryJournal(db,function() return 42 end)
            local function creature(id,name,low,high,zone)
                local entry=best:Ensure(id,false,name)
                entry.locations={[zone or 'Synthetic coast']=true}
                entry.levelsByZone={[zone or 'Synthetic coast']={[low]=true,[high]=true}}
                entry.levelMin,entry.levelMax=low,high
                return entry
            end
            local wolf=creature(42,'Wolf',10,14)
            wolf.levelsByZone['Synthetic coast'][12]=true
            wolf.locations['Synthetic hills']=true
            wolf.levelsByZone['Synthetic hills']={[33]=true}
            wolf.levelMax=33
            db.bestiary.points.credits[42].levels={[8]=true,[10]=true,[12]=true,[14]=true,[20]=true}
            creature(43,'Bear',10,10)
            creature(44,'Fox',12,12)
            creature(45,'Rat',1,1).category='Critter'
            creature(46,'Rumour',60,60).personalEncountered=false
            creature(47,'Hawk',33,33,'Synthetic hills')
            local adapter=ns.CreateAtlasReferences(best,nil,shell)
            local before=snapshot(db)
            local lo,hi,chart=adapter:ObservedLevelRange(101,true)
            assert(lo==10 and hi==14 and chart.lowest.name=='Bear' and chart.highest.name=='Wolf')
            assert(chart.counts[10]==2 and chart.counts[12]==2 and chart.counts[14]==1)
            assert(not chart.counts[11] and not chart.counts[13] and not chart.counts[8] and not chart.counts[20])
            m.map.observedLevelRange=function(...) return adapter:ObservedLevelRange(...) end
            c:SetZone(101,'Synthetic coast')
            local hover=m.map.levelHover
            assert(not hover.chart and hover~=m.weatherHover and not hover:IsMouseClickEnabled() and hover:IsMouseMotionEnabled())
            hover.scripts.OnEnter(hover)
            local panel=hover.chart
            assert(panel:IsShown() and panel.clamped and panel:IsMouseEnabled())
            assert(panel.low:GetText():find('|Hafblevel:43|hBear|h|r (+1 more)',1,true))
            assert(panel.data.lowest.id==43 and panel.data.highest.id==42)
            assert(panel.high:GetText():find('Wolf'))
            hover.scripts.OnLeave(hover);panel.scripts.OnUpdate(panel,.05)
            assert(panel:IsShown(),'Allow the cursor to cross from header to graph')
            panel.scripts.OnEnter(panel)
            assert(panel:IsShown() and not panel.scripts.OnUpdate)
            panel.scripts.OnLeave(panel);hover.scripts.OnEnter(hover)
            assert(panel:IsShown() and not panel.scripts.OnUpdate)
            local plot=panel.plot
            assert(plot.peak:GetText()=='2' and plot.bars[1]:GetHeight()==2*plot.bars[5]:GetHeight())
            assert(not plot.bars[2]:IsShown() and plot.ticks[5]:GetText()=='14')
            local function hint(frame,id,name)
                frame.scripts.OnHyperlinkEnter(frame,'afblevel:'..id)
                assert(GameTooltip:IsShown() and GameTooltip:IsOwned(panel) and GameTooltip:GetText()==name)
                assert(GameTooltip.lines[1].text:find('Click to open Bestiary Locations for Synthetic coast',1,true))
                frame.scripts.OnHyperlinkLeave(frame)
                assert(not GameTooltip:IsShown())
            end
            hint(panel,43,'Bear');hint(panel,42,'Wolf')
            local list=panel.list
            assert(not list:IsShown())
            local function inspect(i)
                local bar=plot.bars[i]
                assert(bar:IsShown() and bar:IsMouseMotionEnabled())
                bar.scripts.OnEnter(bar)
                if bar.scripts.OnUpdate then bar.scripts.OnUpdate(bar,.12) end
                assert(panel.selected==bar and list:IsShown() and bar.fill.colorTexture[1]==1)
                return list.names:GetText()
            end
            local names=inspect(3)
            assert(list.heading:GetText():find('Level 12   •   2 entries',1,true))
            assert(names:find('|Hafblevel:44|hFox|h',1,true)<names:find('|Hafblevel:42|hWolf|h',1,true))
            assert(not names:find('Bear') and not names:find('Hawk'))
            hint(list.body,44,'Fox')
            local crossed=plot.bars[5]
            crossed.scripts.OnEnter(crossed);crossed.scripts.OnUpdate(crossed,.04)
            crossed.scripts.OnLeave(crossed)
            assert(not crossed.scripts.OnUpdate and list.names:GetText()==names)
            panel.scripts.OnLeave(panel)
            panel.IsMouseOver=function() return true end
            panel.scripts.OnUpdate(panel,.25)
            assert(panel:IsShown() and list:IsShown(),'Keep links accessible while a child has focus')
            panel.IsMouseOver=nil
            assert(inspect(1):find('Bear') and plot.bars[3].fill.colorTexture[1]<1)
            wolf.levelsByZone['Synthetic coast'][16]=true
            eventJournal.zoneLevelRevision=1
            m.scripts.OnUpdate(m,.01)
            assert(m.map.levelsText:GetText():find('10–16',1,true) and plot.bars[7]:IsShown())
            assert(list:IsShown() and list.names:GetText():find('Bear'))
            wolf.levelsByZone['Synthetic coast'][16]=nil
            c:SetZone(102,'Synthetic hills')
            assert(not list:IsShown() and not panel.selected)
            assert(panel.low:GetText():find('Hawk') and panel.high:GetText():find('Hawk'))
            assert(plot.ticks[1]:GetText()=='33' and not plot.bars[3]:IsShown())
            c:SetZone(100,'Synthetic continent')
            assert(not plot:IsShown() and not panel.low:IsShown() and panel.title:GetText():find('No creature'))
            panel.scripts.OnLeave(panel);panel.scripts.OnUpdate(panel,.25)
            assert(not panel:IsShown() and not panel.scripts.OnUpdate)
            assert(snapshot(db)==before,'Hover must not edit Bestiary discoveries')
            best.entries[42].levelMax=1000
            best.entries[42].levelsByZone['Synthetic coast'][1000]=true
            c:SetZone(101,'Synthetic coast');hover.scripts.OnEnter(hover)
            assert(hover.chart==panel and #plot.bars<=60 and plot:IsShown())
            local grouped=inspect(1)
            assert(grouped:find('10|r') and grouped:find('12|r') and grouped:find('14|r'))
            assert(not grouped:find('11|r') and not grouped:find('13|r'))
            assert(select(2,grouped:gsub('|Hafblevel:42|h',''))==3)
            for i=100,139 do creature(i,'Pack '..i,12,12) end
            hover.scripts.OnEnter(hover)
            assert(list.scroll.ScrollBar:IsShown() and list.names:GetText():find('Pack 139'))
            list.body.scripts.OnMouseWheel(list.body,-1)
            assert(list.scroll:GetVerticalScroll()>0)
            inspect(#plot.bars)
            assert(list.scroll:GetVerticalScroll()==0 and not list.scroll.ScrollBar:IsShown())
            list.body.scripts.OnHyperlinkEnter(list.body,'afblevel:42')
            hover.scripts.OnHide(hover)
            assert(not panel:IsShown() and not GameTooltip:IsShown() and not list:IsShown())
        """)

    def test_account_healing_ward_keeps_unlocated_57_out_of_all_three_zones(self):
        self.lua.execute((ROOT/'Tracking.lua').read_text(encoding='utf-8'), 'AzerothFieldbook', self.lua.globals().ns)
        self.lua.execute("""
            local account={importedCharacters={[1]=true,[2]=true},nextCharacter=2}
            AzerothFieldbookAccountDB=account
            local source=ns.CreateBestiaryJournal(account,function() end)
            local ward=source:Ensure(3560,false,'Healing Ward')
            ward.locations={Darkshore=true,['Arathi Highlands']=true,Badlands=true}
            ward.levelMin,ward.levelMax=17,57
            local function event(title,level,location)
                return {details={creatureID=3560,title=title,level=level,location=location}}
            end
            local function login(key,events)
                local db={accountTrackingKey=key,accountWideTracking=true,eventLog={entries=events}}
                return ns.CreateBestiaryJournal(db,function() end,ns.InitializeTracking(db))
            end
            local best=login(1,{event('New discovery!',33,'Arathi Highlands'),
                event('New Location Observed',40,'Badlands'),event('First kill!')})
            local zones={'Darkshore','Arathi Highlands','Badlands'}
            C_Map.GetMapInfo=function(id) return {name=zones[id]} end
            assert(not ns.CreateAtlasReferences(best,nil,shell):ObservedLevelRange(1))
            best=login(2,{event('New Location Observed',17,'Darkshore')})
            local adapter=ns.CreateAtlasReferences(best,nil,shell)
            for id,level in ipairs({17,33,40}) do
                local low,high,chart=adapter:ObservedLevelRange(id,true)
                assert(low==level and high==level and chart.counts[level]==1 and not chart.counts[57])
                assert(chart.highest.name=='Healing Ward' and chart.lowest.name=='Healing Ward')
            end
            assert(ward.levelMax==57)
        """)

    def test_recover_only_paired_discoveries_once_for_existing_entries(self):
        for name in ['SharingReport.lua', 'BestiaryJournal.lua']:
            self.lua.execute((ROOT/name).read_text(encoding='utf-8'), 'AzerothFieldbook', self.lua.globals().ns)
        self.lua.execute("""
            local db={}
            local best=ns.CreateBestiaryJournal(db,function() return 42 end)
            local ward=best:Ensure(42,false,'Healing Ward')
            ward.locations={['Synthetic coast']=true,['Synthetic hills']=true}
            ward.levelMin,ward.levelMax=17,57
            local function log(id,title,level,zone)
                best:RecordEvent('test',{creatureID=id,title=title,level=level,location=zone})
            end
            log(42,'New discovery!',17,'Synthetic coast')
            log(42,'New Location Observed',57,'Synthetic hills')
            log(42,'New Location Observed',-1,'Synthetic coast')
            log(42,'New Location Observed',55,nil)
            log(42,'New Location Observed',nil,'Synthetic coast')
            log(42,'New Location Observed',27,'Unknown zone')
            log(42,'Shared report',48,'Synthetic coast')
            log(99,'New discovery!',17,'Synthetic coast')
            db.zoneLevelHistoryApplied=nil
            local points=snapshot(db.bestiary.points)
            best=ns.CreateBestiaryJournal(db,function() return 42 end)
            local adapter=ns.CreateAtlasReferences(best,nil,shell)
            local lo,hi,chart=adapter:ObservedLevelRange(101,true)
            assert(lo==17 and hi==17 and chart.lowest.name=='Healing Ward' and chart.counts[17]==1)
            lo,hi=adapter:ObservedLevelRange(102)
            assert(lo==57 and hi==57 and ward.levelMin==17 and ward.levelMax==57)
            assert(not ward.levelsByZone['Unknown zone'] and not best.entries[99])
            assert(snapshot(db.bestiary.points)==points)
            assert(best:DeleteEntry(42))
            UnitExists=function() return false end
            local fresh=best:Ensure(42,false,'Healing Ward',{level=19})
            fresh.locations={['Synthetic coast']=true}
            best=ns.CreateBestiaryJournal(db,function() return 42 end)
            assert(not best.entries[42].levelsByZone,'Retained events must not revive deleted observations')
        """)

    def test_weather_intensity_history_and_current_reading(self):
        self.lua.execute("""
            saved.weather[101]={[0]=12,[1]=13}
            assert(j:WeatherText(101)=='Clear, Rain')
            local info={type=1}
            C_Weather={GetCurrentWeather=function() return info end}
            local function rain(value,expected)
                info.intensity=value
                c.weatherObserver.scripts.OnEvent(c.weatherObserver,'WEATHER_CHANGED')
                assert(j:WeatherText(101)=='Clear, '..expected,j:WeatherText(101))
                assert(m.map.observationText:GetText():find(expected,1,true))
                assert(saved.weather[101][1]==13)
            end
            rain(.91,'|cff80d0ffRainstorm (91%)|r')
            rain(.85,'|cff80d0ffRainstorm (85%)|r')
            local before=snapshot(saved.weather)
            rain(.89,'|cff80d0ffRainstorm (89%)|r')
            assert(snapshot(saved.weather)==before)
            rain(.32,'|cff80d0ffLight rain (32%)|r, Rainstorm')
            rain(.67,'Light rain, |cff80d0ffHeavy rain (67%)|r, Rainstorm')
            rain(.33,'Light rain, |cff80d0ffModerate rain (33%)|r, Heavy rain, Rainstorm')
            rain(1,'Light rain, Moderate rain, Heavy rain, |cff80d0ffRainstorm (100%)|r')
            local restored=ns.CreateAtlasJournal(saved)
            assert(restored:WeatherText(101)=='Clear, Light rain, Moderate rain, Heavy rain, Rainstorm')
            local low,high=restored:WeatherRange(101,1)
            assert(low==32 and high==100)
            info={type=2,intensity=.9};j:ObserveWeather()
            info={type=3,intensity=.4};j:ObserveWeather()
            assert(j:WeatherText(101):find('Heavy snow, |cff80d0ffModerate sandstorm (40%)|r',1,true))
        """)

    def test_weather_hover_shows_selected_zone_extremes(self):
        self.lua.execute("""
            local hover=m.weatherHover
            assert(hover:IsMouseMotionEnabled() and not hover:IsMouseClickEnabled())
            saved.weather[101]={[1]=10,bands={[1]={[3]=true}}}
            hover.scripts.OnEnter(hover)
            assert(GameTooltip:IsOwned(hover) and GameTooltip:IsShown())
            assert(GameTooltip.lines[1].text=='No intensity readings for this zone yet.')
            local info={type=1,intensity=.79}
            C_Weather={GetCurrentWeather=function() return info end}
            local function update(kind,value)
                info.type,info.intensity=kind,value
                c.weatherObserver.scripts.OnEvent(c.weatherObserver,'WEATHER_CHANGED')
            end
            update(1,.79)
            assert(GameTooltip.lines[1].text=='|cffffd100Rain|r    Min 79%    Max 79%')
            update(1,.73);update(1,.82);update(1,.80)
            assert(GameTooltip.lines[1].text=='|cffffd100Rain|r    Min 73%    Max 82%')
            assert(m.map.observationText:GetText():find('|cff80d0ffHeavy rain (80%)|r',1,true))
            update(2,.26);update(2,.4)
            assert(GameTooltip.lines[2].text=='|cffffd100Snow|r    Min 26%    Max 40%')
            hover.scripts.OnLeave(hover);assert(not GameTooltip:IsShown())
            mapID=102;update(3,.61)
            assert(not GameTooltip:IsShown())
            hover.scripts.OnEnter(hover);assert(#GameTooltip.lines==2)
            c:SetZone(102,'Synthetic hills')
            hover.scripts.OnEnter(hover)
            assert(#GameTooltip.lines==1 and GameTooltip.lines[1].text=='|cffffd100Sandstorm|r    Min 61%    Max 61%')
            hover.scripts.OnHide(hover);assert(not GameTooltip:IsShown())
            GameTooltip:SetOwner(m.map,'ANCHOR_LEFT');GameTooltip:SetText('Other');GameTooltip:Show()
            update(3,.3);hover.scripts.OnLeave(hover)
            assert(GameTooltip:IsShown() and GameTooltip:GetText()=='Other')
        """)

    def test_weather_unreadable_intensity_keeps_type_only(self):
        self.lua.execute("""
            local info={type=1}
            C_Weather={GetCurrentWeather=function() return info end}
            issecretvalue=function(v) return v==.98 end
            for _,v in ipairs({0,-1,1.01,0/0,'high',.98}) do
                info.intensity=v;j:ObserveWeather()
                assert(j:WeatherText(101)=='|cff80d0ffRain|r' and not saved.weather[101].bands and not j:WeatherRange(101,1))
            end
            info.intensity=.95;j:ObserveWeather()
            info=setmetatable({type=1},{__index=function() error('unavailable') end})
            j:ObserveWeather()
            assert(j:WeatherText(101)=='Rainstorm, |cff80d0ffRain|r')
            info={type=0,intensity=1};j:ObserveWeather()
            assert(j:WeatherText(101)=='|cff80d0ffClear|r, Rainstorm')
        """)

    def test_weather_history_selected_zone(self):
        self.lua.execute("""
            local info={type=1,intensity=0.65}
            C_Weather={GetCurrentWeather=function() return info end}
            c.weatherObserver.scripts.OnEvent()
            assert(j:WeatherText(101)=='|cff80d0ffModerate rain (65%)|r')
            c:SetZone(102,'Different viewed zone')
            local header=m.map.observationText
            assert(m.map.levelsText:GetText()=='|cffffd100Observed levels:|r Unknown')
            assert(header:GetText()=='|cffffd100Observed Weather:|r No weather observed yet.')
            info={type=0};c.weatherObserver.scripts.OnEvent()
            assert(j:WeatherText(101)=='|cff80d0ffClear|r, Moderate rain')
            shell:ShowSection('test')
            mapID=102;info={type=2};c.weatherObserver.scripts.OnEvent()
            shell:ShowSection('atlas')
            assert(header:GetText()=='|cffffd100Observed Weather:|r |cff80d0ffSnow|r')
            c:SetZone(101,'Synthetic coast')
            assert(header:GetText()=='|cffffd100Observed Weather:|r Clear, Moderate rain')
            mapID=101
            for kind=2,4 do
                info={type=kind};c.weatherObserver.scripts.OnEvent()
            end
            assert(header.wordWrap and not header.height and header.points[2][2]==m.map.levelsText)
            local allWeather='Clear, Moderate rain, Snow, Sandstorm, Other weather'
            assert(header:GetText()=='|cffffd100Observed Weather:|r Clear, Moderate rain, Snow, Sandstorm, |cff80d0ffOther weather|r')
            local before=snapshot(saved.weather)
            C_Weather.GetCurrentWeather=function() error('unavailable') end
            c.weatherObserver.scripts.OnEvent()
            assert(header:GetText()=='|cffffd100Observed Weather:|r '..allWeather)
            C_Weather=nil;c.weatherObserver.scripts.OnEvent()
            assert(snapshot(saved.weather)==before,'Unavailable weather must not record clear skies')
            local restored=ns.CreateAtlasJournal(saved)
            assert(restored:WeatherText(101)==allWeather and restored:WeatherText(102)=='Snow')
            local future={schema=999};ns.CreateAtlasJournal(future):ObserveWeather()
            assert(not future.weather)
            C_Map.GetMapArtLayers=nil;m.map:Invalidate();c:Refresh()
        """)


class InitialZoneTests(unittest.TestCase):
    def test_first_open_uses_current_zone_and_later_choices_survive(self):
        lua=new_atlas()
        lua.execute("""
            j.state.mapID=102;j.state.zone='Old zone'
            shell:ShowSection('atlas');assert(j.state.mapID==mapID)
            c:SetZone(102,'Chosen zone');shell:ShowSection('test');shell:ShowSection('atlas')
            assert(j.state.mapID==102)
        """)

if __name__ == '__main__':
    unittest.main()

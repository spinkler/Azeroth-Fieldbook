"""Border preservation, compact coverage, reload and changed-evidence contracts."""
import unittest
from atlas_test_harness import new_atlas
from test_account_sections import account
from test_player_names_preservation import full_client


class AtlasCleanupTests(unittest.TestCase):
    def test_account_merge_preserves_exclusions_on_duplicate_observations(self):
        account(self.lua)
        self.lua.execute('''
            local first={schema=1,subzones={[101]={{kind='interior',mapID=101,name='Village',x=2362,y=5554}}}}
            local second={schema=1,subzones={[101]={{kind='interior',mapID=101,name='Village',x=2362,y=5554,excluded=true}}}}
            local original=snapshot(first.subzones)
            local shared=ns.SelectSectionStorage('atlas',first)
            scope(2);shared=ns.SelectSectionStorage('atlas',second)
            assert(#shared.subzones[101]==1 and shared.subzones[101][1].excluded==true)
            assert(snapshot(first.subzones)==original and second.subzones[101][1].excluded)
        ''')

    def test_account_merge_continues_beyond_old_map_limit(self):
        account(self.lua)
        self.lua.execute("""
            local rows={}
            for i=1,4096 do
                rows[i]={kind='interior',mapID=101,name='River',x=i,y=100}
            end
            local shared=ns.SelectSectionStorage('atlas',{schema=1,subzones={[101]=rows}})
            scope(2)
            shared=ns.SelectSectionStorage('atlas',{schema=1,subzones={[101]={
                rows[4096],{kind='interior',manual=true,mapID=101,name='River',x=5000,y=100}}}})
            assert(#shared.subzones[101]==4097 and shared.subzones[101][4097].manual)
            assert(#rows==4096)
        """)

    def setUp(self):
        self.lua = new_atlas(ui=True)
        self.lua.execute('''
            S=ns.AtlasSubzones;s=j.subzones
            C_Map.GetMapWorldSize=function() return 4000,4000 end
            function settle()
                for i=1,30000 do if not S.worker or not S.worker:IsShown() then return end;S.Step() end
                error('worker did not settle')
            end
            function seed()
                s.store[101]={}
                for x=2000,8000,1000 do for y=2000,8000,1000 do
                    s.store[101][#s.store[101]+1]={kind='interior',mapID=101,name='Lake',x=x,y=y,at=100}
                end end
                s.index={};s:Changed(101)
            end
            function clean()
                assert(S.CleanInterior(j,101,function(n) removed=n end));settle()
            end
            name='Lake';function GetSubZoneText() return name end
            seed()
        ''')

    def test_cleanup_preserves_both_shapes_and_cumulative_ownership(self):
        self.lua.execute('''
            local before={traced=S.Build(s:Samples(101)),convex=S.Build(s:Samples(101),nil,nil,nil,'convex')}
            clean();assert(removed==45 and #s.store[101]==4)
            for method,model in pairs(before) do
                local after=S.Build(s:Samples(101),nil,nil,nil,method)
                for x=1000,9000,100 do for y=1000,9000,100 do
                    local a,b=model:At(x,y),after:At(x,y)
                    assert((a and a.name)==(b and b.name))
                end end
            end
            assert(#j.saved.subzoneCoverage.maps[101].Lake==360)
            local before=snapshot(j.saved);clean();assert(removed==0 and snapshot(j.saved)==before)
        ''')

    def test_coverage_survives_reload_and_does_not_block_manual_or_crossings(self):
        self.lua.execute('''
            clean();local data=j.saved
            j=ns.CreateAtlasJournal(data);s=j.subzones
            px=.5;py=.5
            assert(not s:Observe(true));settle()
            assert(not s:Observe(true));settle()
            assert(not s:Observe(true) and #s.store[101]==4,'No repeat point after reload')
            assert(s:RecordPoint(),'Manual survey bypasses compact coverage');assert(#s.store[101]==5)
            px=.3;py=.3;s:Reset();s:Observe(true);settle();s:Observe(true)
            name='New area';px=.301
            assert(s:Observe(true),'Changed name still records its crossing')
            assert(#s:Crossings(101)==1)
        ''')

    def test_changed_name_and_changed_edges_reopen_sampling(self):
        self.lua.execute('''
            clean();px=.5;py=.5;s:Reset();name='Different area'
            assert(s:Observe(),'Coverage for Lake cannot block a different name')
            seed();j.saved.subzoneCoverage=nil;clean()
            -- Simulate later geometry moving the boundary beside a covered point.
            local kept={}
            for _,p in ipairs(s.store[101]) do if p.x>=5500 then kept[#kept+1]=p end end
            kept[#kept+1]={kind='interior',mapID=101,name='Lake',x=5500,y=2000}
            kept[#kept+1]={kind='interior',mapID=101,name='Lake',x=5500,y=8000}
            s.store[101]=kept;s.index={};s:Changed(101);s:Reset();name='Lake'
            s:Observe(true);settle();s:Observe(true);settle()
            assert(s:Observe(true),'Old coverage near the current edge cannot suppress evidence')
        ''')

    def test_old_timestamps_removed_without_losing_dense_or_manual_evidence(self):
        self.lua.execute('''
            table.insert(s.store[101],{kind='interior',manual=true,mapID=101,name='Lake',x=5001,y=5001,at=99})
            local n=#s.store[101];s:Index(101)
            assert(#s.store[101]==n,'Indexing cannot proximity-prune interior evidence')
            for _,p in ipairs(s.store[101]) do assert(p.at==nil) end
            local future={schema=999,subzones={[101]={{kind='interior',mapID=101,name='Lake',x=5000,y=5000,at=99}}}}
            local before=snapshot(future);ns.CreateAtlasJournal(future).subzones:Index(101)
            assert(snapshot(future)==before)
        ''')

    def test_unsupported_coverage_is_preserved_and_large_coverage_accepts_new_points(self):
        self.lua.execute('''
            j.saved.subzoneCoverage={version=999,maps={}}
            local before=snapshot(j.saved.subzoneCoverage);clean()
            assert(removed==0 and snapshot(j.saved.subzoneCoverage)==before)
            j.saved.subzoneCoverage={version=1,maps={[101]={Lake='invalid'}}}
            before=snapshot(j.saved.subzoneCoverage);clean()
            assert(removed==0 and snapshot(j.saved.subzoneCoverage)==before)
            j.saved.subzoneCoverage={version=1,maps={[101]={Other=string.rep('00000000',4096)}}}
            clean();assert(removed==45 and #j.saved.subzoneCoverage.maps[101].Other==8*4096)
        ''')

    def test_account_merge_unions_coverage_without_mutating_character_stores(self):
        account(self.lua)
        self.lua.execute('''
            local a={schema=1,subzoneCoverage={version=1,maps={[101]={Lake='13881388'}}}}
            local b={schema=1,subzoneCoverage={version=1,maps={[101]={Lake='1388138817701770'}}}}
            local beforeA,beforeB=snapshot(a.subzoneCoverage),snapshot(b.subzoneCoverage)
            local shared=ns.SelectSectionStorage('atlas',a)
            scope(2);shared=ns.SelectSectionStorage('atlas',b)
            assert(#shared.subzoneCoverage.maps[101].Lake==16)
            assert(snapshot(a.subzoneCoverage)==beforeA and snapshot(b.subzoneCoverage)==beforeB)
            scope(2);assert(#ns.SelectSectionStorage('atlas',b).subzoneCoverage.maps[101].Lake==16)
        ''')

    def test_real_options_control_defaults_off_and_updates_atlas_preference(self):
        lua=full_client()
        lua.execute('''
            AzerothFieldbookToggleBestiary()
            local options=AzerothFieldbookOptions
            options.scripts.OnShow(options)
            assert(options.legacySubzones and not options.legacySubzones:GetChecked())
            options.legacySubzones:SetChecked(true)
            options.legacySubzones.scripts.OnClick(options.legacySubzones)
            assert(ns.AtlasOptions.GetLegacy())
            options.scripts.OnShow(options);assert(options.legacySubzones:GetChecked())
            options.legacySubzones:SetChecked(false)
            options.legacySubzones.scripts.OnClick(options.legacySubzones)
            assert(not ns.AtlasOptions.GetLegacy())
            local check=options.atlasLoginCleanup
            assert(check:GetChecked())
            check:SetChecked(false);check.scripts.OnClick(check)
            options.scripts.OnShow(options)
            assert(not check:GetChecked() and not ns.AtlasOptions.GetLoginCleanup())
        ''')

    def test_login_choice_targets_named_zone_or_all_without_opening_atlas(self):
        for all_zones in (False, True):
            with self.subTest(all_zones=all_zones):
                lua=new_atlas()
                lua.globals().allZones=all_zones
                lua.execute('''
                    local S=ns.AtlasSubzones
                    local function drain()
                        while S.worker and S.worker:IsShown() do S.Step() end
                    end
                    C_Map.GetMapWorldSize=function() return 4000,4000 end
                    local rows={}
                    for i=1,1024 do rows[i]={kind='interior',mapID=102,name='Hill',x=i,y=100} end
                    j.subzones.store[102]=rows
                    local grid={}
                    for x=2,8 do for y=2,8 do
                        grid[#grid+1]={kind='interior',mapID=101,name='Lake',x=x*1000,y=y*1000}
                    end end
                    j.subzones.store[101]=grid
                    local chat={}
                    DEFAULT_CHAT_FRAME={AddMessage=function(_,msg) chat[#chat+1]=msg end}
                    StaticPopupDialogs={}
                    local dialog,argument,data,optOut
                    StaticPopup_Show=function(key,arg,_,payload,inserted)
                        dialog,argument,data=StaticPopupDialogs[key],arg,payload
                        optOut=inserted and inserted:GetChildren()
                    end
                    local function enter(initial,reload)
                        c.weatherObserver.scripts.OnEvent(c.weatherObserver,'PLAYER_ENTERING_WORLD',initial,reload)
                        drain()
                    end
                    enter(false,true);enter(false,false);assert(not dialog)
                    local before=snapshot(rows)
                    enter(true,false)
                    assert(dialog and argument=='Synthetic hills' and not c.main and not j.subzones.index[102])
                    assert(before==snapshot(rows) and not j.subzones.cleaning)
                    assert(dialog.button2=='Cancel' and not dialog.OnCancel)
                    assert(optOut.label:GetText()=='Do not notify me again' and not optOut:GetChecked())
                    optOut:SetChecked(true);click(optOut)
                    assert(not ns.AtlasOptions.GetLoginCleanup())
                    if allZones then dialog.OnAlt() else dialog.OnAccept() end
                    assert(dialog.text:find('stay still',1,true) and not dialog.OnCancel)
                    assert(argument==(allZones and 'all saved zones' or 'Synthetic hills'))
                    assert(not j.subzones.cleaning)
                    dialog.OnAccept(nil,data);assert(j.subzones.cleaning);drain()
                    assert(not c.main and not j.subzones.cleaning)
                    assert(chat[#chat]:find('|cff55ff88[Cleanup complete]|r',1,true))
                    assert(chat[#chat]:find('Synthetic hills',1,true))
                    assert(chat[#chat]:find('Synthetic hills — cleanup threshold raised from 1024 to 1152 because 1024 automatic survey points remained.',1,true))
                    assert(#j.subzones.store[101]==(allZones and 4 or 49))
                    assert(j.saved.cleanupPointCounts[102].threshold==1152)
                    local found
                    S.FindLoginCleanupZone(j,function(id) found=id end);drain()
                    assert(not found,'Protected points should not trigger another login prompt')
                    for i=1025,1152 do rows[i]={kind='interior',mapID=102,name='Hill',x=i,y=100} end
                    S.FindLoginCleanupZone(j,function(id) found=id end);drain()
                    assert(found==102,'Suggest cleanup at the next 128-point step')
                    dialog=nil;enter(true,false);assert(not dialog)
                ''')

    def test_login_popup_count_title_and_cancel_across_logins(self):
        lua=new_atlas()
        lua.execute('''
            local S=ns.AtlasSubzones
            local rows={}
            for i=1,1200 do rows[i]={kind='interior',mapID=102,name='Hill',x=i,y=100} end
            rows[1201]={kind='interior',mapID=102,name='Hill',x=1,y=200,manual=true}
            rows[1202]={kind='interior',mapID=102,name='Hill',x=2,y=200,excluded=true}
            rows[1203]={mapID=102,from='Hill',to='Lake',fromX=10,fromY=10,x=20,y=20}
            j.subzones.store[102]=rows
            j.saved.cleanupPointCounts={[102]={threshold=1152,retained=1024}}
            local dialog,message,optOut
            StaticPopupDialogs={}
            StaticPopup_Show=function(key,a,b,_,inserted)
                dialog=StaticPopupDialogs[key]
                message=string.format(dialog.text,a,b)
                optOut=inserted and inserted:GetChildren()
            end
            BreakUpLargeNumbers=function(n) return tostring(n):gsub('^(%d)(%d%d%d)$','%1,%2') end
            local function enter(initial)
                c.weatherObserver.scripts.OnEvent(c.weatherObserver,'PLAYER_ENTERING_WORLD',initial,false)
            end
            local function drain()
                while S.worker and S.worker:IsShown() do S.Step() end
            end
            local function nextLogin()
                shell=ns.CreateFieldbookShell()
                j=ns.CreateAtlasJournal(j.saved)
                c=ns.CreateAtlasBook(j,shell,refs,eventJournal)
                enter(true);drain()
            end
            local function cancel(enabled)
                assert(dialog.button2=='Cancel')
                if dialog.OnCancel then dialog.OnCancel(nil,nil,'clicked') end
                dialog=nil
                enter(false);c:CheckPointsOnLogin();drain()
                assert(not dialog and not j.subzones.cleaning and ns.AtlasOptions.GetLoginCleanup()==(enabled~=false))
            end
            enter(true);S.Step()
            assert(not dialog,'Large zones should count across frames')
            rows[1204]={kind='interior',mapID=102,name='Hill',x=1204,y=100}
            j.subzones:Changed(102);drain()
            local heading='|cffffd100Azeroth Fieldbook|r'
            assert(message:find(heading,1,true)==1)
            assert(message:find('Synthetic hills has 1,201 automatic survey points (cleanup threshold 1,152)',1,true))
            assert(message:find('Options → Journals → Traveller’s Atlas → Check zone points on login',1,true))
            optOut:SetChecked(true);click(optOut)
            optOut:SetChecked(false);click(optOut)
            cancel();nextLogin()
            assert(dialog.button1=='This zone')
            dialog.OnAccept()
            assert(dialog.button1=='Start cleanup' and message:find(heading,1,true)==1)
            cancel();nextLogin()
            assert(dialog.button1=='This zone')
            optOut:SetChecked(true);click(optOut)
            cancel(false);nextLogin()
            assert(not dialog and not ns.AtlasOptions.GetLoginCleanup())
            ns.AtlasOptions.SetLoginCleanup(true);nextLogin()
            assert(dialog.button1=='This zone' and not optOut:GetChecked())
        ''')

    def test_zone_threshold_steps_after_cleanup_and_stops_at_cap(self):
        self.lua.execute('''
            local rows={};s.store[102]=rows
            j.saved.cleanupPointCounts={[102]=1024} -- Retained count from the older rule.
            local function grow(id,points,n)
                for i=#points+1,n do points[i]={kind='interior',mapID=id,name='Hill',x=i,y=100} end
            end
            local function suggestion()
                local found,limit
                S.FindLoginCleanupZone(j,function(id,threshold) found,limit=id,threshold end);settle()
                return found,limit
            end
            local function cleanZone()
                s.index[102]=nil;s:Changed(102)
                assert(S.CleanInterior(j,102));settle()
            end
            for threshold=1152,2048,128 do
                grow(102,rows,threshold-1);assert(not suggestion())
                grow(102,rows,threshold)
                local id,limit=suggestion();assert(id==102 and limit==threshold)
                cleanZone()
                assert(j.saved.cleanupPointCounts[102].threshold==math.min(2048,threshold+128))
            end
            assert(not suggestion(),'The last cleanup already checked these points')
            j=ns.CreateAtlasJournal(j.saved);s=j.subzones
            grow(102,rows,2049)
            local id,limit=suggestion();assert(id==102 and limit==2048)
            cleanZone();assert(not suggestion())
            rows={};s.store[102]=rows;grow(102,rows,1500);cleanZone()
            assert(j.saved.cleanupPointCounts[102].threshold==2048,'A below-threshold cleanup keeps the zone’s limit')
            s.store[101]={};grow(101,s.store[101],1024)
            id,limit=suggestion();assert(id==101 and limit==1024,'Each zone advances independently')
        ''')

    def test_login_check_ignores_protected_points_and_disabled_settings(self):
        self.lua.execute('''
            local rows={}
            for i=1,1023 do rows[i]={kind='interior',mapID=102,name='Hill',x=i,y=100} end
            rows[1024]={kind='interior',mapID=102,name='Hill',x=500,y=500,manual=true}
            rows[1025]={kind='interior',mapID=102,name='Hill',x=600,y=500,excluded=true}
            rows[1026]={mapID=102,from='Hill',to='Lake',fromX=10,fromY=10,x=20,y=20}
            s.store[102]=rows
            S.FindLoginCleanupZone(j,function() error('Counted protected points') end);settle()
            StaticPopupDialogs={};StaticPopup_Show=function() error('Unexpected prompt') end
            rows[1024].manual=nil
            local find=S.FindLoginCleanupZone
            S.FindLoginCleanupZone=function() error('Queued a disabled login check') end
            ns.AtlasOptions.SetLoginCleanup(false);c:CheckPointsOnLogin()
            assert(ns.CreateAtlasJournal(j.saved).state.checkPointsOnLogin==false)
            ns.AtlasOptions.SetLoginCleanup(true);j.readOnly=true;c:CheckPointsOnLogin()
            j.readOnly=false;ns.InitializationBlocked=true;c:CheckPointsOnLogin()
            ns.InitializationBlocked=false;ns.IsFieldbookSectionEnabled=function() return false end
            c:CheckPointsOnLogin();ns.IsFieldbookSectionEnabled=nil
            S.FindLoginCleanupZone=find
            c:CheckPointsOnLogin();ns.AtlasOptions.SetLoginCleanup(false);settle()
        ''')

    def test_skipped_zones_announce_incomplete_cleanup_in_chat(self):
        self.lua.execute('''
            local chat={}
            DEFAULT_CHAT_FRAME={AddMessage=function(_,msg) chat[#chat+1]=msg end}
            j.saved.subzoneCoverage={version=999}
            for _,all in ipairs({false,true}) do
                IsControlKeyDown=function() return all end
                click(m.cleanPoints);settle()
                local last=chat[#chat]
                assert(last:find('|cffffb347[Cleanup incomplete]|r',1,true))
                assert(last:find(all and '1 map could not be cleaned' or 'cleanup skipped',1,true))
                assert(not last:find('threshold raised',1,true))
                assert(not j.saved.cleanupPointCounts and m.cleanPoints.enabled)
            end
        ''')

    def test_batch_completion_lists_only_thresholds_that_rose_in_this_run(self):
        self.lua.execute('''
            local function seedLine(id,count)
                local rows={}
                for i=1,count do rows[i]={kind='interior',mapID=id,name='Hill',x=i,y=100} end
                s.store[id]=rows;s.index[id]=nil;s:Changed(id)
            end
            seedLine(101,1024);seedLine(102,1152);seedLine(103,2048);seedLine(104,1024)
            local rows=s.store[101]
            for x=2,8 do for y=2,8 do
                rows[#rows+1]={kind='interior',mapID=101,name='Lake',x=x*1000,y=y*1000}
            end end
            rows[#rows+1]={kind='interior',mapID=101,name='Camp',x=9700,y=9700,manual=true}
            j.saved.cleanupPointCounts={[102]={threshold=1152,retained=1024},[103]={threshold=2048,retained=2047}}
            j.saved.subzoneCoverage={version=1,maps={[104]='unsupported'}}
            local chat={}
            DEFAULT_CHAT_FRAME={AddMessage=function(_,msg) chat[#chat+1]=msg end}
            IsControlKeyDown=function() return true end
            BreakUpLargeNumbers=function(n) return tostring(n):gsub('^(%d)(%d%d%d)$','%1,%2') end
            click(m.cleanPoints);settle()
            local last=chat[#chat]
            assert(last:find('[Cleanup incomplete]',1,true))
            assert(last:find('Synthetic coast — cleanup threshold raised from 1,024 to 1,152 because 1,028 automatic survey points remained.',1,true))
            assert(last:find('Synthetic hills — cleanup threshold raised from 1,152 to 1,280 because 1,152 automatic survey points remained.',1,true))
            local _,count=last:gsub('cleanup threshold raised','')
            assert(count==2,'Capped and skipped zones must not appear among the increases')
            click(m.cleanPoints);settle()
            assert(not chat[#chat]:find('threshold raised',1,true),'Only report changes from this run')
        ''')

    def test_overlapping_rectangles_do_not_veto_disjoint_polygons(self):
        self.lua.execute('''
            -- Lake's box intersects Triangle's box, but their polygons are disjoint.
            seed()
            for _,p in ipairs(s.store[101]) do p.x=p.x-1000;p.y=p.y-1000 end
            for _,p in ipairs({{6500,8000},{8000,6500},{8000,8000}}) do
                table.insert(s.store[101],{kind='interior',mapID=101,name='Triangle',x=p[1],y=p[2]})
            end
            s:Changed(101);local before=S.Build(s:Samples(101))
            clean();assert(removed==45,'A remote rectangle overlap must not protect the whole area')
            local after=S.Build(s:Samples(101))
            for x=1000,9000,100 do for y=1000,9000,100 do
                local a,b=before:At(x,y),after:At(x,y)
                assert((a and a.name)==(b and b.name))
            end end
        ''')

    def test_real_overlap_can_clean_remote_points_without_moving_borders(self):
        self.lua.execute('''
            seed()
            for _,p in ipairs({{6000,3000},{9000,3000},{9000,7000},{6000,7000}}) do
                table.insert(s.store[101],{kind='interior',mapID=101,name='Neighbour',x=p[1],y=p[2]})
            end
            s:Changed(101)
            local before={traced=S.Build(s:Samples(101)),convex=S.Build(s:Samples(101),nil,nil,nil,'convex')}
            local stats,message
            assert(S.CleanInterior(j,101,function(n,msg,t) removed=n;message=msg;stats=t end));settle()
            assert(removed>0,'Real overlap must not veto safe remote points')
            assert(stats.interior==53 and stats.outline+stats.ownership>0)
            local retained=stats.edge+stats.nearby+stats.outline+stats.ownership+stats.manual
            assert(retained+removed==stats.interior,'Every interior point has a counted outcome')
            for method,model in pairs(before) do
                local after=S.Build(s:Samples(101),nil,nil,nil,method)
                for x=1000,9500,50 do for y=1000,9000,50 do
                    local a,b=model:At(x,y),after:At(x,y)
                    assert((a and a.name)==(b and b.name),'Nearest-anchor ownership must stay unchanged')
                end end
            end
            assert(message:find('5%-yard limit') and message:find('protecting overlap borders'))
        ''')

    def test_long_validation_shows_activity_and_reports_completion_once(self):
        self.lua.execute("""
            local seconds=0
            GetTime=function() return seconds end
            local chat={}
            DEFAULT_CHAT_FRAME={AddMessage=function(_,text) chat[#chat+1]=text end}
            local progress={}
            local setText=m.message.SetText
            function m.message:SetText(text)
                setText(self,text)
                if text:find('checked,') then progress[#progress+1]=text end
            end
            click(m.cleanPoints)
            for step=1,30000 do
                if not s.cleaning then break end
                seconds=seconds+1
                S.Step()
            end
            assert(not s.cleaning and #progress>2)
            local previous,stillChecking
            for _,text in ipairs(progress) do
                local state=text:match('pass .+')
                if state==previous then stillChecking=true end
                previous=state
            end
            assert(stillChecking,'Elapsed time must keep updating within one candidate check')
            local completions,live=0,0
            for _,text in ipairs(chat) do
                if text:find('Removed 45 of 49') then completions=completions+1 end
                if text:find('checked,') then live=live+1 end
            end
            assert(completions==1 and live>0 and live<#progress)
            assert(m.message:GetText():find('Removed 45 of 49'))
        """)

    def test_cleanup_result_stays_in_button_tooltip(self):
        self.lua.execute('''
            click(m.cleanPoints);settle()
            m.cleanPoints.scripts.OnEnter(m.cleanPoints)
            local text=''
            for _,line in ipairs(GameTooltip.lines) do text=text..line.text end
            assert(text:find('Last cleanup') and text:find('Removed 45 of 49 interior points'))
            assert(text:find('4 protecting shape') and text:find('0 protecting overlap borders'))
        ''')

    def test_overlap_guard_rejects_a_removed_anchor_that_would_lose_territory(self):
        self.lua.execute('''
            local function up(fn,key)
                for i=1,50 do local name,value=debug.getupvalue(fn,i)
                    if name==key then return value end;if not name then break end
                end
            end
            local safe=assert(up(up(S.CleanInterior,'cleanInterior'),'ownershipSafe'))
            local a={convex={{x=0,y=0},{x=10000,y=0},{x=10000,y=10000},{x=0,y=10000}},minX=0,minY=0,maxX=10000,maxY=10000}
            local b={convex={{x=6000,y=2000},{x=10000,y=2000},{x=10000,y=8000},{x=6000,y=8000}},minX=6000,minY=2000,maxX=10000,maxY=8000,anchors={{x=9000,y=5000}}}
            local removed={{x=5000,y=5000}}
            -- At (6500,5000), the removed own anchor beats the rival, but none
            -- of the retained corner anchors does. This cannot be simplified.
            assert(not safe({A=a,B=b},a,a.convex,removed,1,1,function() end))
        ''')

    def test_outline_tolerance_uses_yards_preserves_necks_and_shared_edges(self):
        self.lua.execute('''
            local original={{x=0,y=0},{x=100,y=0},{x=100,y=100},{x=50,y=104},{x=0,y=100}}
            local simpler={{x=0,y=0},{x=100,y=0},{x=100,y=100},{x=0,y=100}}
            assert(S.OutlineWithinTolerance(original,simpler,10000,10000))
            assert(not S.OutlineWithinTolerance(original,simpler,10000,20000),'Use vertical world dimensions')
            original[4].y=106
            assert(not S.OutlineWithinTolerance(original,simpler,10000,10000),'Six yards exceeds tolerance')
            original[4].y=104
            local neighbour={convex={{x=40,y=102},{x=60,y=102},{x=60,y=110},{x=40,y=110}}}
            assert(not S.OutlineWithinTolerance(original,simpler,10000,10000,nil,{Neighbour=neighbour},'Own'),'Do not alter shared strips')
            original[3].y=8;original[4].y=12;original[5].y=8
            simpler[3].y=8;simpler[4].y=8
            assert(not S.OutlineWithinTolerance(original,simpler,10000,10000),'Protect thin passages even within tolerance')
        ''')

    def test_tolerance_cannot_accumulate_across_repeated_shortcuts(self):
        self.lua.execute('''
            local baseline={{x=0,y=0},{x=100,y=0},{x=100,y=100},{x=75,y=106},{x=50,y=104},{x=0,y=100}}
            local first={{x=0,y=0},{x=100,y=0},{x=100,y=100},{x=50,y=104},{x=0,y=100}}
            local second={{x=0,y=0},{x=100,y=0},{x=100,y=100},{x=0,y=100}}
            assert(S.OutlineWithinTolerance(baseline,first,10000,10000))
            assert(S.OutlineWithinTolerance(first,second,10000,10000))
            assert(not S.OutlineWithinTolerance(baseline,second,10000,10000),'Two acceptable steps may exceed the original error budget')
        ''')

    def test_curved_edge_cleanup_reloads_without_redropping_and_keeps_original_budget(self):
        self.lua.execute('''
            C_Map.GetMapWorldSize=function() return 10000,10000 end
            s.store[101]={};s.index={}
            for i=0,31 do
                local angle=i*math.pi/16
                s.store[101][#s.store[101]+1]={kind='interior',mapID=101,name='Lake',
                    x=5000+math.floor(100*math.cos(angle)+0.5),y=5000+math.floor(100*math.sin(angle)+0.5)}
            end
            s:Changed(101)
            local original=S.Build(s:Samples(101)).areas.Lake.hull
            clean();assert(removed>10 and #s.store[101]>=3)
            local source=j.saved
            for run=1,3 do
                j=ns.CreateAtlasJournal(source);s=j.subzones
                clean()
                local shape=S.Build(s:Samples(101)).areas.Lake.hull
                assert(S.OutlineWithinTolerance(original,shape,10000,10000),'Reconstruct original coverage after reload')
            end
            local packed=j.saved.subzoneCoverage.maps[101].Lake
            local x,y=tonumber(packed:sub(1,4),16),tonumber(packed:sub(5,8),16)
            px=x/10000;py=y/10000;name='Lake';s:Reset()
            local count=#s.store[101]
            s:Observe(true);settle();s:Observe(true);settle();s:Observe(true)
            assert(#s.store[101]==count,'Do not redrop a removed edge sample')
            -- New evidence farther outside the shape, but still in the old
            -- sample exclusion disk, must remain eligible.
            local dx,dy=x-5000,y-5000;local length=math.sqrt(dx*dx+dy*dy)
            px=(x+20*dx/length)/10000;py=(y+20*dy/length)/10000
            assert(s:Observe(),'Accept evidence beyond the simplified boundary')
        ''')


if __name__ == '__main__':
    unittest.main()

"""Per-source Bestiary loot, quest eligibility and single-item resets in Lua 5.1."""
import unittest

from kill_test_harness import new_client
from ui_test_harness import ROOT, new_ui_client


def client():
    lua = new_ui_client(['BestiaryJournal.lua', 'BestiaryLoot.lua', 'Tracking.lua'])
    lua.execute(r'''
        db={}
        function start(settings,store)
            j=ns.CreateBestiaryJournal(settings,function() return 42 end,store)
            e=j:Ensure(42,false,'Boar',{level=10})
            e.personalEncountered=true
            local observer=ns.StartBestiaryLoot(j)
            function event(...) observer.scripts.OnEvent(observer,...) end
        end
        start(db)
        function GetTime() return now end
        function corpse(n) return 'Creature-0-1-2-3-42-'..n end
        function UnitGUID(token) if token=='mouseover' then return hovered end end
        function UnitName() return 'Boar' end
        function UnitIsDead() return true end
        function GetNumLootItems() return #slots end
        function GetLootSourceInfo(i) return unpack(slots[i].sources or {source,slots[i].quantity or 1}) end
        function GetLootSlotLink(i) return slots[i].id and 'item:'..slots[i].id end
        function GetLootSlotInfo(i)
            local s=slots[i]
            return nil,s.name,s.quantity,nil,nil,false,s.quest,s.questID,s.active
        end
        function open(n,...)
            source,slots=corpse(n),{...}
            event('LOOT_READY');event('LOOT_OPENED')
        end
        function loot(n,...)
            open(n,...);event('LOOT_CLOSED')
        end
        function sent(n,cast,spell)
            hovered=corpse(n)
            event('UNIT_SPELLCAST_SENT','player','Boar',cast,spell or 8613)
        end
        function success(cast,spell) event('UNIT_SPELLCAST_SUCCEEDED','player',cast,spell or 8613) end
        log={}
        C_QuestLog={
            GetNumQuestLogEntries=function() return #log end,
            GetInfo=function(i) return log[i] end,
            GetQuestObjectives=function(q)
                for _,info in ipairs(log) do if info.questID==q then return info.objectives end end
            end,
        }
        function quests(...)
            log={...}
            event('QUEST_LOG_UPDATE')
        end
        function objective(q,name,done)
            return {questID=q,objectives={{type='monster',text='Boar: 0/3',finished=false},
                {type='item',text=name..': '..(done and '3' or '0')..'/3',finished=done or false}}}
        end
        hoof={id=100,name='Boar Hoof',quest=true,quantity=2}
        money={quantity=0}
        normal={id=200,name='Boar Meat'}
    ''')
    return lua


class BestiaryLootSources(unittest.TestCase):
    def test_deer_skin_does_not_add_to_an_older_scraps_record_in_corpse_loot(self):
        client().execute(r'''
            function corpse(n) return 'Creature-0-1-2-3-883-'..n end
            function UnitName() return 'Deer' end
            local deer=j:Ensure(883,false,'Deer',{level=5})
            deer.category='Critter';deer.personalEncountered=true;deer.kills=3
            deer.loot={samples=1,items={[2934]={quantity=1,drops=1}},
                recent={{guid=corpse(1),items={[2934]=1}}}}
            local scraps={id=2934,name='Ruined Leather Scraps'}
            hovered=corpse(2)
            event('UNIT_SPELLCAST_SENT','player','Deer','deer-skin',8613)
            event('UNIT_SPELLCAST_START','player','deer-skin',8613)
            success('deer-skin');loot(2,scraps);loot(2,scraps)
            eq(deer.loot.samples,1);eq(deer.loot.items[2934].drops,1)
            eq(deer.loot.recent[1].guid,corpse(1))
            eq(deer.skinningLoot.samples,1);eq(deer.skinningLoot.items[2934].drops,1)
            eq(deer.skinningLoot.recent[1].guid,corpse(2))
            assert(j:ResetLootItem(883,'loot',2934,deer.loot.items[2934]))
            start(db);loot(2,scraps)
            assert(not deer.loot.items[2934]);eq(deer.loot.rates[2934].samples,0)
            eq(deer.skinningLoot.items[2934].quantity,1);eq(deer.kills,3)
        ''')

    def test_foreign_corpse_cannot_supply_kill_credit_or_a_normal_loot_sample(self):
        lua = new_client(initialize=False)
        lua.execute((ROOT / 'BestiaryLoot.lua').read_text(encoding='utf-8'), 'AzerothFieldbook', lua.globals().ns)
        lua.execute(r'''
            fire('ADDON_LOADED','AzerothFieldbook')
            units.mouseover=spawn('foreign',true)
            fire('UPDATE_MOUSEOVER_UNIT');tick()
            function GetNumLootItems() return 1 end
            function GetLootSourceInfo() return units.mouseover.guid,2 end
            function GetLootSlotLink() return 'item:2318' end
            fire('UNIT_SPELLCAST_SENT','player','Test creature','Cast-1',8613)
            fire('UNIT_SPELLCAST_START','player','Cast-1',8613)
            tick();fire('UNIT_SPELLCAST_SUCCEEDED','player','Cast-1',8613)
            fire('LOOT_READY');fire('LOOT_OPENED');fire('LOOT_CLOSED')
            fire('UNIT_HEALTH','mouseover');tick()
            local e=AzerothFieldbookDB.bestiary.entries[42]
            assert(kills()==0 and points()==0 and not e.loot)
            assert(e.skinningLoot.samples==1 and e.skinningLoot.items[2318].quantity==2)
        ''')

    def test_each_skin_has_its_own_sample_even_after_corpse_loot_and_autoloot(self):
        client().execute(r'''
            loot(1,normal);loot(2,money)
            sent(1,'A',8617);now=now+4
            open(1,{id=200,quantity=2},{id=300,quantity=1})
            assert(not e.skinningLoot and not e.loot.items[300])
            open(1,{id=200,quantity=1})
            event('LOOT_CLOSED');success('A',8617)
            local skins=e.skinningLoot
            eq(skins.samples,1);eq(skins.items[200].quantity,2);eq(skins.items[300].drops,1)
            loot(1,{id=200,quantity=3})
            eq(skins.samples,1);eq(skins.items[200].quantity,3);eq(skins.items[200].drops,1)
            event('UNIT_SPELLCAST_START','player','B',10768)
            success('B',10768);open(3,{id=300,quantity=3});event('LOOT_CLOSED')
            eq(skins.samples,2);eq(skins.items[300].drops,2);eq(skins.items[300].quantity,4)
            C_Spell={GetSpellName=function(id) if id==8613 or id==999 then return 'Dépeçage' end end}
            success('C',999);loot(4,normal)
            eq(skins.samples,3);eq(skins.items[200].drops,2)
            eq(e.loot.samples,2);eq(e.loot.items[200].quantity,1);assert(not e.loot.items[300])
            assert(not e.pickpocketLoot and not ns.TakePickpocketMoneyContext())
        ''')

    def test_failed_expired_ambiguous_or_mismatched_skinning(self):
        client().execute(r'''
            for i,failure in ipairs({'UNIT_SPELLCAST_FAILED','UNIT_SPELLCAST_INTERRUPTED','UNIT_SPELLCAST_FAILED_QUIET'}) do
                sent(i,'cast'..i);open(i,normal);event(failure,'player','cast'..i,8613)
                event('LOOT_OPENED');event('LOOT_CLOSED')
            end
            sent(4,'D');success('D');loot(5,normal)
            sent(6,'E');success('E');loot(6,{id=100,sources={corpse(6),1,corpse(7),1}})
            event('UNIT_SPELLCAST_START','player','F',8613);open(8,normal)
            success('unrelated');event('PLAYER_ENTERING_WORLD')
            sent(9,'G');success('G');loot(9,{id=300,sources={secret,2}})
            assert(not e.loot and not e.skinningLoot)
            sent(10,'H');success('H');now=now+4;loot(11,normal)
            sent(12,'I');event('UNIT_SPELLCAST_INTERRUPTED','player','I',8613);loot(13,normal)
            eq(e.loot.samples,2);assert(not e.skinningLoot)
        ''')

    def test_one_readable_loot_source_disambiguates_same_name_corpses(self):
        client().execute(r'''
            function UnitGUID(unit)
                if unit=='target' then return corpse(1) elseif unit=='mouseover' then return corpse(2) end
            end
            sent(2,'A');success('A');loot(2,normal)
            eq(e.skinningLoot.recent[1].guid,corpse(2))
            sent(2,'B');success('B');loot(1,{id=202,sources={corpse(1),1,corpse(2),1}})
            eq(e.skinningLoot.samples,1);assert(not e.skinningLoot.items[202] and not e.loot)
        ''')

    def test_only_the_right_unfinished_objective_counts_including_earlier_misses(self):
        client().execute(r'''
            loot(1,normal);loot(2,money)
            quests(objective(8,'Large Boar Hoof'));loot(3,normal)
            quests(objective(9,'Boar Hoof'));loot(4,normal);loot(5,money)
            open(6,hoof,normal)
            local l=e.loot
            local rate=l.rates[100]
            eq(rate.quests[9],2);eq(rate.samples,3);eq(l.items[100].drops,1);eq(l.items[100].quantity,2)
            quests(objective(9,'Boar Hoof',true));event('LOOT_OPENED');event('LOOT_CLOSED')
            loot(7,normal);loot(8,hoof);quests();loot(9,normal);loot(10,hoof)
            eq(rate.samples,3);eq(l.items[100].drops,1);eq(l.items[100].quantity,2)
            eq(l.samples,10);eq(l.items[200].drops,6)
            quests(objective(9,'Boar Hoof'),objective(10,'Boar Hoof'))
            loot(11,hoof);eq(rate.samples,4);eq(rate.quests[10],2)
            quests(objective(10,'Boar Hoof'));loot(12,normal)
            eq(rate.samples,5);eq(l.items[100].drops,2)
            start(db)
            loot(12,normal);loot(13,normal);eq(rate.samples,6)
            quests();loot(14,money);eq(rate.samples,6)
        ''')

    def test_first_drop_after_hundreds_of_misses_reloads_and_unrelated_loot(self):
        client().execute(r'''
            loot(1,normal)
            quests(objective(9,'Boar Hoof'))
            for n=2,251 do loot(n,normal) end
            local other=j:Ensure(43,false,'Bear');other.personalEncountered=true
            for n=1,150 do loot(0,{sources={'Creature-0-1-2-3-43-'..n,1}}) end
            local groups=db.bestiary.questLootTallies[0]
            eq(#groups,1);eq(groups[1].creatures[42].loot.samples,250)
            eq(groups[1].creatures[43].loot.samples,150)
            eq(#e.loot.recent,128)
            start(db);event('PLAYER_ENTERING_WORLD')
            loot(251,normal) -- previously looted before reload
            loot(252,money);start(db)
            loot(253,hoof)
            eq(e.loot.samples,253);eq(e.loot.items[100].drops,1)
            eq(e.loot.rates[100].samples,252)
            event('QUEST_TURNED_IN',9,100,25)
            assert(not db.bestiary.questLootTallies[0])
            quests();start(db);loot(254,normal)
            eq(e.loot.rates[100].samples,252);eq(e.loot.rates[100].quests[9],2)
        ''')

    def test_abandon_repeat_completion_and_unreadable_quest_logs(self):
        client().execute(r'''
            local q=objective(9,'Boar Hoof')
            quests(q);loot(1,money);loot(2,money)
            event('QUEST_REMOVED',9,false);assert(not db.bestiary.questLootTallies[0])
            start(db);event('QUEST_ACCEPTED',3,9);quests(q)
            loot(3,normal)
            C_QuestLog.IsComplete=function(id) return id==9 end
            event('QUEST_LOG_UPDATE')
            assert(not db.bestiary.questLootTallies[0])
            loot(4,hoof);assert(not e.loot.items[100])
            C_QuestLog.IsComplete=nil;quests(q);loot(5,money)
            start(db);event('PLAYER_ENTERING_WORLD')
            quests();loot(99,money) -- log still loading after login
            quests({isHeader=true,isCollapsed=true});loot(6,money)
            quests({questID=secret});loot(7,money)
            quests(q);loot(8,hoof)
            eq(e.loot.items[100].drops,1);eq(e.loot.rates[100].samples,2)
        ''')

    def test_overlapping_quests_objective_changes_and_retiring_one_attempt(self):
        client().execute(r'''
            local a,b,c=objective(9,'Boar Hoof'),objective(10,'Boar Hoof'),objective(11,'Tooth')
            quests(a);loot(1,money)
            quests(a,c);loot(2,money)
            event('QUEST_REMOVED',11)
            eq(#db.bestiary.questLootTallies[0],1)
            quests(a,b);loot(3,money)
            quests(objective(9,'Boar Hoof',true),objective(10,'Boar Hoof',true));loot(4,money)
            quests(objective(9,'Boar Hoof',true),b);loot(5,money)
            start(db);quests(a,b);loot(6,hoof)
            eq(e.loot.rates[100].samples,5)
            eq(e.loot.rates[100].quests[9],2);eq(e.loot.rates[100].quests[10],2)
            event('QUEST_REMOVED',9);event('QUEST_TURNED_IN',10)
            assert(not db.bestiary.questLootTallies[0])
        ''')

    def test_reset_cuts_off_backfill_for_only_that_item_across_reload(self):
        client().execute(r'''
            local q=objective(9,'Boar Hoof')
            table.insert(q.objectives,{type='item',text='Tooth: 0/3',finished=false})
            quests(q)
            loot(1,{id=100});loot(2,money)
            assert(j:ResetLootItem(42,'loot',100,e.loot.items[100]))
            loot(2,hoof);assert(not e.loot.items[100])
            loot(3,money);start(db);loot(4,hoof,{id=101,name='Tooth',quest=true})
            eq(e.loot.rates[100].samples,2);eq(e.loot.rates[101].samples,4)
            assert(j:ResetLootItem(42,'loot',100,e.loot.items[100]))
            loot(5,money);start(db);loot(6,hoof)
            eq(e.loot.rates[100].samples,2);eq(e.loot.items[100].drops,1)
            eq(e.loot.rates[101].samples,6)
        ''')

    def test_another_quest_for_a_known_item_only_adds_unaccounted_sources(self):
        client().execute(r'''
            local a,b,c=objective(9,'Boar Hoof'),objective(10,'Boar Hoof'),objective(11,'Boar Hoof')
            quests(a);loot(1,hoof)
            quests(a,b);loot(2,money)
            event('QUEST_REMOVED',9);quests(b);loot(3,money)
            start(db);loot(4,hoof)
            eq(e.loot.rates[100].samples,4);eq(e.loot.items[100].drops,2)
            quests(b,c);loot(5,normal)
            assert(j:ResetLootItem(42,'loot',100,e.loot.items[100]))
            event('QUEST_REMOVED',10);quests(c);loot(6,money)
            start(db);loot(7,hoof)
            eq(e.loot.rates[100].samples,2);eq(e.loot.items[100].drops,1)
            assert(ns.ValidQuestLootTallies(db.bestiary))
        ''')

    def test_late_links_follow_merged_counters_and_never_revive_old_attempts(self):
        client().execute(r'''
            local a,b=objective(9,'Boar Hoof'),objective(10,'Tooth')
            quests(a);loot(1,money)
            quests(a,b);open(2,money)
            event('QUEST_REMOVED',10);quests(a)
            slots={{id=100}};event('LOOT_OPENED');event('LOOT_CLOSED')
            loot(3,hoof)
            eq(e.loot.rates[100].samples,2);eq(e.loot.rates[100].priorDrops,1)
            event('QUEST_REMOVED',9);quests(a)
            loot(1,hoof);eq(e.loot.items[100].drops,1)
            eq(e.loot.rates[100].samples,2)
        ''')

    def test_account_import_character_cleanup_deletion_and_wipe(self):
        client().execute(r'''
            local a,b={accountWideTracking=true},{accountWideTracking=true}
            local q=objective(9,'Boar Hoof')
            start(a);quests(q);loot(1,money)
            local store=ns.InitializeTracking(a)
            start(a,store);loot(2,money)
            start(b,ns.InitializeTracking(b));quests(q);loot(3,money)
            event('QUEST_REMOVED',9)
            local owners=store.bestiary.questLootTallies
            assert(owners[a.accountTrackingKey] and not owners[b.accountTrackingKey])
            start(a,store);quests(q);loot(4,hoof)
            eq(e.loot.rates[100].samples,3)
            eq(a.bestiary.questLootTallies[0][1].creatures[42].loot.samples,1)
            assert(j:DeleteEntry(42))
            start(a,store);loot(5,hoof);eq(e.loot.rates[100].samples,1)
            j:Reset();assert(not store.bestiary.questLootTallies)
            start(a,store);loot(6,hoof);eq(e.loot.rates[100].samples,1)
        ''')

    def test_direct_quest_ids_restricted_fields_starters_and_category_fallback(self):
        client().execute(r'''
            local active=false
            C_QuestLog={IsOnQuest=function(id) return id==52 and active end}
            local drop={id=101,quest=true,questID=52,active=true}
            loot(1,normal);loot(2,drop);assert(not e.loot.items[101])
            active=true;loot(3,drop);loot(4,normal)
            local r=e.loot.rates[101]
            eq(r.samples,2);eq(e.loot.items[101].drops,1)
            active=false;loot(5,money);loot(6,drop)
            active=secret;loot(7,money);loot(8,drop)
            eq(r.samples,2);eq(e.loot.items[101].drops,1)
            loot(9,{id=102,questID=81,active=false},{id=103,quest=secret},{id=104,quest=true,questID=secret})
            assert(e.loot.items[102] and not e.loot.rates[102])
            assert(not e.loot.items[103] and not e.loot.items[104])
        ''')
        client().execute(r'''
            quests(objective(9,'Boar Hoof'),objective(10,'Boar Meat'))
            function GetItemInfoInstant(id) return id,nil,nil,nil,nil,id==100 and 12 or 7 end
            loot(1,{id=100,name='Boar Hoof'},normal)
            GetLootSlotInfo=nil
            function GetLootSlotLink(i) return '|Hitem:'..slots[i].id..'|h[Boar Hoof]|h' end
            loot(2,{id=100})
            quests();loot(3,normal)
            eq(e.loot.rates[100].samples,2);eq(e.loot.items[100].drops,2)
            assert(not e.loot.rates[200]);eq(e.loot.items[200].drops,2)
        ''')

    def test_new_quest_evidence_preserves_old_totals_and_reset_restarts_one_row(self):
        client().execute(r'''
            e.loot={samples=50,items={[100]={quantity=8,drops=5}},recent={}}
            quests(objective(9,'Boar Hoof'));loot(1,normal);loot(2,hoof,normal)
            local l=e.loot
            eq(l.rates[100].samples,2);eq(l.rates[100].priorQuantity,8);eq(l.rates[100].priorDrops,5)
            eq(l.items[100].quantity,2);eq(l.items[100].drops,1)
            assert(j:ResetLootItem(42,'loot',100,l.items[100]))
            assert(not l.items[100] and not l.rates[100].priorQuantity)
            loot(2,hoof);assert(not l.items[100]);eq(l.rates[100].samples,0)
            quests();loot(3,normal);quests(objective(9,'Boar Hoof'));loot(4,money);loot(5,hoof)
            eq(l.rates[100].samples,2);eq(l.items[100].drops,1)
            eq(l.samples,55);eq(l.items[200].drops,3)
            assert(j:ResetLootItem(42,'loot',200,l.items[200]))
            loot(3,{id=200,quantity=10});assert(not l.items[200])
            loot(6,money);loot(7,normal);eq(l.rates[200].samples,2);eq(l.items[200].quantity,1)
            eq(l.rates[100].samples,4);eq(l.items[100].drops,1)
            eq(l.samples,57)
        ''')

    def test_multi_source_late_links_and_quest_drops_from_skins(self):
        client().execute(r'''
            quests(objective(9,'Boar Hoof'))
            local sources={corpse(1),1,corpse(2),2}
            open(1,{sources=sources})
            slots={{id=100,name='Boar Hoof',quest=true,sources=sources}}
            event('LOOT_OPENED');event('LOOT_CLOSED')
            eq(e.loot.rates[100].samples,2);eq(e.loot.items[100].quantity,3)
            sent(1,'A');success('A');loot(1,normal)
            sent(2,'B');success('B');loot(2,hoof)
            quests();sent(3,'C');success('C');loot(3,normal)
            eq(e.skinningLoot.samples,3);eq(e.skinningLoot.rates[100].samples,2)
            eq(e.skinningLoot.items[100].drops,1);eq(e.loot.samples,2)
            quests(objective(9,'Boar Hoof'))
            loot(4,{id=100,quest=true})
            eq(e.loot.rates[100].samples,3);eq(e.loot.items[100].drops,3)
            eq(e.skinningLoot.rates[100].samples,2)
        ''')


if __name__ == '__main__':
    unittest.main()

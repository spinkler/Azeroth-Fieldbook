"""Exercise real item tooltip registrations and the active Bestiary in Lua 5.1."""
import unittest

from test_player_names_preservation import full_client


def client(legacy=False, saved="{version=1}"):
    lua = full_client(saved, initialize=False)
    lua.globals().legacy = legacy
    lua.execute(r'''
        Enum.TooltipDataType={Item=0,Unit=2,Object=4}
        local callbacks={}
        if not legacy then
            TooltipDataProcessor={AddTooltipPostCall=function(kind,fn)
                if kind==0 then table.insert(callbacks,fn) end
            end}
        end
        function IsControlKeyDown() return ctrl end
        function makeTip(name)
            local tip={lines={},hooks={}}
            function tip:GetName() return name end
            function tip:HasScript() return true end
            function tip:HookScript(key,fn)
                self.hooks[key]=self.hooks[key] or {}
                table.insert(self.hooks[key],fn)
            end
            function tip:IsShown() return #self.lines>0 end
            function tip:IsForbidden() return self.forbidden end
            function tip:GetProcessingTooltipInfo() return self.info end
            function tip:GetItem() return 'Cloth',self.link end
            function tip:NumLines() return #self.lines end
            function tip:AddLine(text)
                table.insert(self.lines,text)
                _G[name..'TextLeft'..#self.lines]={GetText=function() return text end}
            end
            function tip:AddDoubleLine(left,right) self:AddLine(left..' '..right) end
            function tip:post()
                for _,fn in ipairs(legacy and self.hooks.OnTooltipSetItem or callbacks) do fn(self,self.data) end
            end
            function tip:hover(data)
                self.lines={};self.data=data
                self:AddLine('Cloth');self:post()
                return self.lines
            end
            function tip:RefreshDataNextUpdate() self:hover(self.data) end
            return tip
        end
        GameTooltip=makeTip('GameTooltip');ItemRefTooltip=makeTip('ItemRefTooltip')
        mainEvent(main,'ADDON_LOADED','AzerothFieldbook')
        local _,book=debug.getupvalue(AzerothFieldbookNextEntry,1)
        shell=book:GetShell()
        j=shell.options.journal
        function creature(id,name)
            local entry=j:Ensure(id,false,name)
            entry.personalEncountered=true
            return entry
        end
        function drop(n,total)
            return {samples=total,items={[100]={quantity=n,drops=n}},recent={}}
        end
        item={id=100,type=0}
    ''')
    return lua


class ItemSourceTooltips(unittest.TestCase):
    def test_active_store_separate_methods_and_eligible_rates_ignore_book_filters(self):
        client().execute(r'''
            assert(j.entries==AzerothFieldbookAccountDB.bestiary.entries)
            local boar=creature(42,'Boar')
            boar.loot=drop(2,80);boar.loot.items[100].quantity=19
            boar.loot.rates={[100]={samples=4,quests={[111]=1},priorDrops=3,priorQuantity=5}}
            boar.skinningLoot=drop(3,75);boar.skinningLoot.rates={[100]={samples=4}}
            boar.pickpocketLoot=drop(1,10)
            creature(43,'Wolf').loot=drop(6,10)
            j:SetCombinedLoot(false);j:SetLootSort('chance',false)
            local before=capture()
            local lines=GameTooltip:hover(item)
            eq(#lines,6);eq(lines[2],'[AFB] Observed drop rates')
            eq(lines[3],'Boar (Skinning) 75.0% (3/4)')
            eq(lines[4],'Wolf (Corpse) 60.0% (6/10)')
            eq(lines[5],'Boar (Corpse, on quest) 50.0% (2/4)')
            eq(lines[6],'Boar (Pickpocketing) 10.0% (1/10)')
            GameTooltip:post();eq(#lines,6)
            eq(ItemRefTooltip:hover(item)[3],lines[3])
            eq(GameTooltip:hover(item)[3],lines[3])
            unchanged(before,'reading item sources')
        ''')

    def test_unrounded_chance_then_sample_size_and_name_with_live_ctrl_expansion(self):
        client().execute(r'''
            creature(1,'Zebra').loot=drop(500,1000)
            creature(2,'Yak').loot=drop(1001,2001)
            creature(3,'Bear').loot=drop(1,2)
            creature(4,'Ape').loot=drop(1,2)
            creature(5,'Crab').loot=drop(1,3)
            creature(6,'Deer').loot=drop(1,4)
            local lines=GameTooltip:hover(item)
            eq(lines[3],'Yak (Corpse) 50.0% (1001/2001)')
            eq(lines[4],'Zebra (Corpse) 50.0% (500/1000)')
            eq(lines[5],'Ape (Corpse) 50.0% (1/2)')
            eq(lines[6],'Bear (Corpse) 50.0% (1/2)')
            eq(lines[8],'Hold Ctrl to see all 6 sources')
            ctrl=true;mainEvent(main,'MODIFIER_STATE_CHANGED','LCTRL',1)
            eq(GameTooltip.lines[8],'Deer (Corpse) 25.0% (1/4)')
            ctrl=false;mainEvent(main,'MODIFIER_STATE_CHANGED','LCTRL',0)
            eq(GameTooltip.lines[8],'Hold Ctrl to see all 6 sources')
        ''')

    def test_ctrl_keeps_the_loot_rows_own_instructions(self):
        client().execute(r'''
            for id=1,6 do creature(id,'Creature '..id).loot=drop(1,id) end
            local tip=GameTooltip
            function tip:SetOwner(owner) self.owner=owner end
            function tip:IsOwned(owner) return self.owner==owner end
            function tip:SetHyperlink(link) eq(link,'item:100');self:hover(item) end
            function tip:Show() end
            function tip:Hide() self.lines={};self.owner=nil end
            shell:ShowSection('bestiary',{creatureID=1})
            local row=AzerothFieldbookBestiarySection.lootRows[1]
            row.scripts.OnEnter(row)
            eq(tip.lines[8],'Hold Ctrl to see all 6 sources')
            ctrl=true;mainEvent(main,'MODIFIER_STATE_CHANGED','RCTRL',1)
            eq(tip.lines[8],'Creature 6 (Corpse) 16.7% (1/6)')
            assert(tip.lines[9]:find('observed corpses'))
            eq(tip.lines[10],'Ctrl+right-click to reset this item.')
        ''')

    def test_new_drops_misses_reset_delete_wipe_and_restore_with_book_closed(self):
        client(saved="{version=1,accountWideTracking=false}").execute(r'''
            assert(j.entries==AzerothFieldbookDB.bestiary.entries and not j.onLootChanged)
            local e=creature(42,'Wolf')
            eq(#GameTooltip:hover(item),1)
            local guid,link
            function GetNumLootItems() return 1 end
            function GetLootSourceInfo() return guid,1 end
            function GetLootSlotLink() return link end
            function UnitIsDead() return true end
            local function loot(n,id)
                guid,link='Creature-0-1-2-3-42-'..n,'item:'..id
                local f=j.lootObserver
                f.scripts.OnEvent(f,'LOOT_READY');f.scripts.OnEvent(f,'LOOT_CLOSED')
            end
            loot(1,100);eq(GameTooltip:hover(item)[3],'Wolf (Corpse) 100.0% (1/1)')
            loot(2,101);eq(GameTooltip:hover(item)[3],'Wolf (Corpse) 50.0% (1/2)')
            local backup=assert(j:CreateBackup())
            assert(j:ResetLootItem(42,'loot',100,e.loot.items[100]))
            eq(#GameTooltip:hover(item),1)
            loot(3,101);loot(4,101);loot(5,100)
            eq(GameTooltip:hover(item)[3],'Wolf (Corpse) 33.3% (1/3)')
            assert(j:DeleteEntry(42));eq(#GameTooltip:hover(item),1)
            assert(j:RestoreBackup(backup))
            eq(GameTooltip:hover(item)[3],'Wolf (Corpse) 50.0% (1/2)')
            j:Reset();eq(#GameTooltip:hover(item),1)
        ''')

    def test_restricted_or_unidentified_items_and_disabled_display(self):
        client().execute(r'''
            creature(42,'Wolf').loot=drop(1,3)
            creature(43,'Guard').loot=drop(1,1);j.entries[43].factionAffiliation='Alliance'
            creature(44,'No sample').loot=drop(1,0)
            creature(45,'Old record').loot=drop(1,1);j.entries[45].name=nil
            creature(46,'Broken').loot={items='invalid'}
            creature(47,'Invalid counts').loot={items={[100]={drops=4}},samples=2}
            creature(48,'Missing rate').loot={items={[100]={drops=4}},samples=8,rates={[100]={}}}
            local t=GameTooltip
            eq(#t:hover({id=999}),1);eq(#t:hover({id=secret}),1)
            eq(#t:hover(secret),1);eq(#t:hover({id=100,type=2}),1)
            t.forbidden=true;eq(#t:hover(item),1);t.forbidden=false
            t.info={append=true};eq(#t:hover(item),1);t.info=nil
            eq(#makeTip('Scanner'):hover(item),1)
            j:SetTooltips(false);eq(#t:hover(item),1);j:SetTooltips(true)
            j:SetItemSourceTooltips(false);eq(#t:hover(item),1);j:SetItemSourceTooltips(true)
            AzerothFieldbookDB.sectionVisibility={bestiary=false};eq(#t:hover(item),1)
            AzerothFieldbookDB.sectionVisibility.bestiary=true;eq(#t:hover(item),3)
            ns.InitializationBlocked=true;eq(#t:hover(item),1)
        ''')

    def test_legacy_tooltip_reads_exact_item_link(self):
        client(legacy=True).execute(r'''
            creature(42,'Wolf').loot=drop(1,4)
            for _,tip in ipairs({GameTooltip,ItemRefTooltip}) do
                tip.link=secret;eq(#tip:hover(),1)
                tip.link='|Hspell:100|h[Cloth]|h';eq(#tip:hover(),1)
                tip.link='|cffaaaaaa|Hitem:100:0:0|h[Cloth]|h|r'
                eq(tip:hover()[3],'Wolf (Corpse) 25.0% (1/4)')
            end
        ''')


if __name__ == '__main__':
    unittest.main()

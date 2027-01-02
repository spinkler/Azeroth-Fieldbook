"""Bestiary data tabs, variable-height lists and lock indicators in the Lua 5.1 widget host."""
import unittest

import test_locations
from test_player_names_preservation import full_client
from test_zone_colours import client


class BestiaryDataTabTests(unittest.TestCase):
    def test_automatic_and_manual_locks_with_pending_abilities(self):
        lua = client()
        lua.execute("""
            e.name='Addled Leper'
            j:Offer(42,'Hamstring','Automatic observation',123)
            j:Offer(42,'Heroic Strike','Automatic observation',124)
            j:Offer(42,'Shoot','Automatic observation',125)
            for i=1,j:GetAutoLockKills() do killHere() end
            book:Refresh()
            local star=section.rows[1].reviewMark
            assert(e.confirmed and j:IsEntryAutoLocked(42) and section.confirm.locked)
            eq(section.confirm.lockIcon.vertexColor[1],128/255,'automatic lock is cyan')
            eq(star:GetText(),'','a pending ability cannot mark an auto-locked entry unlocked')
            section.review.scripts.OnClick()
            eq(section.rows[1].id,42,'pending abilities remain searchable on a locked entry')
            eq(e.abilities.Hamstring.state,'pending')
            eq(star:GetText(),'')
            section.confirm.scripts.OnClick()
            assert(not section.confirm.locked);eq(star:GetText(),'*')
            section.confirm.scripts.OnClick()
            assert(section.confirm.locked and not j:IsEntryAutoLocked(42))
            eq(star:GetText(),'','a manual lock also clears the asterisk')
            section.confirm.scripts.OnClick()
            for name in pairs(e.abilities) do j:SetAbility(42,name,'confirmed') end
            book:Refresh();eq(star:GetText(),'*','an unlocked entry with no pending casts stays marked')
            section.confirm.scripts.OnClick()
            eq(section.rows[1].id,nil,'a locked, fully reviewed creature leaves the Pending filter')
        """)

    def test_tabs_are_exclusive_and_do_not_reset_the_portrait_loot_or_draft(self):
        lua = test_locations.LocationsWindowTests().client(book=True)
        lua.execute("""
            e.loot={samples=10,items={}}
            for i=1,10 do e.loot.items[i]={quantity=i,drops=1} end
            e.pickpocketLoot={samples=1,items={[77]={quantity=4,drops=1}}}
            book=ns.CreateBestiaryBook(j);book:OpenAtUnit('target')
            local b=AzerothFieldbookBestiarySection
            local model=b.modelGeneration
            local order={'locations','abilities','offenses','defenses','behaviour','damage'}
            local labels={'Locations','Recorded Abilities','Offenses','Defenses','Behaviour','Damage'}
            local x,y=b.dataArea.point[2],-b.dataTabs.locations.point[3]
            assert(y>-b.lootBorder.point[3]+b.lootBorder:GetHeight())
            assert(b.dataTabs.abilities.afbSelected and not b.damageButton:IsShown())
            b.manualName:SetText('Unfinished spell');b.manualNote:SetText('Keep this draft')
            b.manualName:SetFocus();b.effectPicker:Show();b.lootScroll:SetVerticalScroll(42)
            for i,key in ipairs(order) do
                local tab=b.dataTabs[key]
                eq(tab:GetText(),labels[i])
                eq(-tab.point[3],y);eq(tab.point[2],x)
                x=x+tab:GetWidth()+1
                assert(y+tab:GetHeight()<-b.dataArea.point[3])
                tab.scripts.OnClick()
                tab.scripts.OnClick()
                local edge=tab.selected
                assert(edge:IsShown() and edge:GetHeight()==2)
                local left,right=unpack(edge.points)
                assert(left[1]=='BOTTOMLEFT' and left[2]==0 and left[3]==0)
                assert(right[1]=='BOTTOMRIGHT' and right[2]==0 and right[3]==0)
                if key~='abilities' then assert(not b.manualName.focus and not b.effectPicker:IsShown()) end
                for name,other in pairs(b.dataTabs) do eq(other.afbSelected,name==key) end
                for k,panel in ipairs({AzerothFieldbookCreatureLocations,b.abilityPanel,b.offensePicker,b.defensePicker,b.behaviourPicker,b.damagePanel}) do
                    eq(panel:IsVisible(),i==k,order[k])
                end
                eq(b.damageButton:IsVisible(),key=='damage')
                eq(b.modelGeneration,model)
                eq(b.lootScroll:GetVerticalScroll(),42)
                assert(b.lootScroll:IsVisible() and b.modelBorder:IsVisible() and b.lootFilter:IsVisible())
            end
            eq(x-1,b.dataArea.point[2]+b.dataArea:GetWidth())
            b.dataTabs.locations.scripts.OnClick()
            local map=AzerothFieldbookCreatureLocations
            map.expandButton.scripts.OnClick()
            map.scripts.OnUpdate(map,0.3)
            assert(map.expanded and not b.pickpocketButton:IsVisible() and not b.lootSortButton:IsVisible())
            map.expandButton.scripts.OnClick()
            map.scripts.OnUpdate(map,0.3)
            assert(b.pickpocketButton:IsVisible())
            b.pickpocketButton.scripts.OnClick()
            assert(not map.expanded and b.lootScroll:IsVisible() and b.dataTabs.locations.afbSelected and map:IsVisible())
            eq(b.lootRows[1].itemID,77)
            b.dataTabs.abilities.scripts.OnClick()
            eq(b.manualName:GetText(),'Unfinished spell');eq(b.manualNote:GetText(),'Keep this draft')
            assert(not AzerothFieldbookCreatureLocations:IsShown() and b.pickpocketMode)
        """)

    def test_expanded_header_opens_rumours_in_the_restored_loot_panel(self):
        lua = full_client(initialize=False)
        lua.execute("""
            local journal
            local create=ns.CreateBestiaryJournal
            ns.CreateBestiaryJournal=function(...) journal=create(...);return journal end
            mainEvent(main,'ADDON_LOADED','AzerothFieldbook')
            local _,book=debug.getupvalue(AzerothFieldbookNextEntry,1)
            local e=journal:Ensure(42,false,'Creature')
            e.locations.Elwynn=true
            e.rumours={{kind='offense',value='Fire',sender='Erna Lionguard'}}
            book:GetShell():ShowSection('bestiary',{creatureID=42})
            local b=AzerothFieldbookBestiarySection
            b.dataTabs.locations.scripts.OnClick()
            local map=AzerothFieldbookCreatureLocations
            for i=1,2 do
                map.expandButton.scripts.OnClick()
                map.scripts.OnUpdate(map,0.3)
                assert(map.expanded and b.rumoursButton:IsVisible() and b.rumoursButton:IsEnabled())
                b.rumoursButton.scripts.OnClick()
                assert(not map.expanded and map:IsVisible() and b.lootBorder:IsVisible())
                assert(AzerothFieldbookRumours:IsVisible())
            end
        """)

    def test_remembered_tab_is_character_local_and_survives_a_reload(self):
        lua = test_locations.LocationsWindowTests().client(book=True)
        lua.execute("""
            local shared={}
            db.bestiaryDataTab='obsolete'
            j=ns.CreateBestiaryJournal(db,function() return 42 end,shared)
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            local b=AzerothFieldbookBestiarySection
            assert(b.dataTabs.abilities.afbSelected and b.abilityPanel:IsVisible())
            b.dataTabs.locations.scripts.OnClick()
            eq(j:GetBestiaryDataTab(),'locations')
            local other=ns.CreateBestiaryJournal({},function() return 42 end,shared)
            assert(j.entries==other.entries)
            eq(other:GetBestiaryDataTab(),'abilities','characters sharing entries keep separate tab choices')
            local otherEntry=j:Ensure(43,false,'Other creature')
            otherEntry.locations['Test zone']=true
            book:GetShell():ShowSection('bestiary',{creatureID=43})
            assert(b.dataTabs.locations.afbSelected and AzerothFieldbookCreatureLocations:IsVisible())
            book:GetShell():Hide()
        """)
        reloaded = test_locations.LocationsWindowTests().client(book=True)
        reloaded.globals().db.bestiaryDataTab = lua.globals().db.bestiaryDataTab
        reloaded.execute("""
            j=ns.CreateBestiaryJournal(db,function() return 42 end)
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            local b=AzerothFieldbookBestiarySection
            assert(b.dataTabs.locations.afbSelected and AzerothFieldbookCreatureLocations:IsVisible())
            b.dataTabs.abilities.scripts.OnClick()
            book:GetShell():Hide();book:Toggle()
            assert(b.dataTabs.abilities.afbSelected and b.abilityPanel:IsVisible())
            eq(j:GetBestiaryDataTab(),'abilities')
        """)

    def test_spell_id_window_pinned_and_ctrl_click_open_the_captured_creatures_editor(self):
        lua = full_client("{version=1,bestiaryDataTab='damage',abilityEditorCollapsed=true}", initialize=False)
        lua.execute("""
            function UnitExists(unit) return unit=='target' end
            function UnitIsVisible() return true end
            function UnitIsEnemy() return true end
            function UnitCanAttack() return true end
            function date() return '2026-12-23 09:30:00' end
            function UnitCastingInfo() return 'Frostbolt',nil,nil,nil,nil,nil,nil,nil,123,1 end
            function IsShiftKeyDown() return false end
            local ctrl=false
            function IsControlKeyDown() return ctrl end
            mainEvent(main,'ADDON_LOADED','AzerothFieldbook')
            local row
            for _,o in ipairs(objects) do
                if o.parent==AzerothFieldbookSpellIDWindow and o.scripts.OnMouseUp and o:IsVisible() then row=o;break end
            end
            assert(row,'live cast is visible')
            local function clickCast() row.scripts.OnMouseUp(row,'LeftButton') end
            clickCast()
            local _,book=debug.getupvalue(AzerothFieldbookNextEntry,1)
            assert(not book:GetShell():IsSectionShown('bestiary'),'first click still pins')
            npcID=43
            local link='|cff71d5ff|Hspell:123|h[Frostbolt]|h|r'
            C_Spell={GetSpellName=function(id) if id==123 then return 'Frostbolt' end end,
                GetSpellLink=function(id) if id==123 then return link end end}
            clickCast()
            local b=AzerothFieldbookBestiarySection
            assert(b.dataTabs.abilities.afbSelected and b.abilityEditor:IsVisible())
            eq(b.titleHover.id,42,'retargeting must not redirect the shortcut')
            eq(b.spellLink:GetText(),link,'resolve the spell ID captured with the pinned cast')
            assert(not b.spellLink.focus and b.manualName:GetText()=='Frostbolt')
            assert(b.message:GetText():find('Click Confirm',1,true))
            eq(AzerothFieldbookDB.bestiaryDataTab,'damage')
            assert(not next(AzerothFieldbookAccountDB.bestiary.entries[42].abilities))
            b.manualNote:SetText('Unfinished note')
            b.spellLink:SetText('')
            b.abilityEditorToggle.scripts.OnClick()
            book:GetShell():Hide();book:Toggle()
            assert(b.dataTabs.damage.afbSelected and not b.abilityEditor:IsVisible())
            ctrl=true;clickCast()
            assert(b.abilityEditor:IsVisible() and b.dataTabs.abilities.afbSelected)
            eq(b.manualNote:GetText(),'Unfinished note')
            eq(b.spellLink:GetText(),link)
            assert(not next(AzerothFieldbookAccountDB.bestiary.entries[42].abilities))
            b.confirmAbilityButton.scripts.OnClick()
            local saved=AzerothFieldbookAccountDB.bestiary.entries[42].abilities.Frostbolt
            assert(saved.spellID==123 and saved.state=='confirmed' and saved.note=='Unfinished note')
            b.spellLink:SetText('456');clickCast()
            eq(b.spellLink:GetText(),'456','keep a manually entered spell reference')
            assert(b.message:GetText():find('123',1,true))
            eq(AzerothFieldbookDB.bestiaryDataTab,'damage')

            -- Only native display text may receive a restricted value. Keep
            -- the host's strict checks on edit boxes and all other controls.
            local displayed=false
            for _,o in ipairs(objects) do
                if o.parent==row and o.kind=='FontString' then
                    local setText=o.SetText
                    function o:SetText(value)
                        if issecretvalue(value) then displayed=true;return end
                        setText(self,value)
                    end
                end
            end
            function UnitCastingInfo() return 'Frostbolt',nil,nil,nil,nil,nil,nil,nil,secret,2 end
            ns.SpellIDWindow:Initialize(AzerothFieldbookDB)
            assert(displayed and row:IsVisible())
            b.dataTabs.damage.scripts.OnClick()
            clickCast()
            eq(b.titleHover.id,43)
            assert(b.abilityEditor:IsVisible() and b.spellLink.focus)
            eq(b.spellLink:GetText(),'','no guess from the public spell name')
            assert(not next(AzerothFieldbookAccountDB.bestiary.entries[43].abilities))
        """)

    def test_shortcut_resolves_only_readable_ids_out_of_combat_without_stale_names(self):
        lua = test_locations.LocationsWindowTests().client(book=True)
        lua.execute("""
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            local b=AzerothFieldbookBestiarySection
            local lookups=0
            local names={[123]='Frostbolt',[12544]='Frost Armor'}
            C_Spell={GetSpellName=function(id) lookups=lookups+1;return names[id] end,
                GetSpellLink=function(id) return '|Hspell:'..id..'|h['..names[id]..']|h' end}
            local function shortcut(id)
                book:GetShell():ShowSection('bestiary',{creatureID=42,abilityEditor=true,observedSpellID=id})
                assert(not next(e.abilities),'a shortcut never confirms a spell')
            end
            shortcut(123)
            eq(b.manualName:GetText(),'Frostbolt')
            shortcut(12544)
            eq(b.manualName:GetText(),'Frost Armor')
            eq(b.spellLink:GetText(),'|Hspell:12544|h[Frost Armor]|h')
            shortcut(nil)
            assert(b.spellLink.focus and b.spellLink:GetText()=='' and b.manualName:GetText()=='')
            eq(lookups,2)
            for _,state in ipairs({true,secret}) do
                combat=state
                shortcut(123)
                eq(b.spellLink:GetText(),'123')
                eq(b.manualName:GetText(),'')
                eq(lookups,2,'no spell lookup unless combat is known to be over')
            end
            combat=false
            shortcut(123)
            eq(b.manualName:GetText(),'Frostbolt')
            shortcut(999)
            eq(b.spellLink:GetText(),'999','uncached spell ID stays available')
            eq(b.manualName:GetText(),'','a failed lookup leaves no stale spell name')
            assert(b.message:GetText():find('not readable/cached',1,true))
            names[999]='Late spell'
            shortcut(999)
            eq(b.manualName:GetText(),'Late spell')
            b.spellLink:SetText('123')
            b.resolveButton.scripts.OnClick()
            local manual=b.spellLink:GetText()
            shortcut(12544)
            eq(b.spellLink:GetText(),manual,'manual resolution protects a draft from later shortcuts')
        """)

    def test_editor_shortcut_exits_maximised_map_and_respects_entry_locks(self):
        lua = test_locations.LocationsWindowTests().client(book=True)
        lua.execute("""
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            local b=AzerothFieldbookBestiarySection
            b.dataTabs.locations.scripts.OnClick()
            local map=AzerothFieldbookCreatureLocations
            map.expandButton.scripts.OnClick()
            map.scripts.OnUpdate(map,0.3)
            assert(map.expanded)
            local function shortcut(id,spellID)
                book:GetShell():ShowSection('bestiary',{creatureID=id,abilityEditor=true,observedSpellID=spellID})
                book:Refresh()
                assert(b.dataTabs.abilities.afbSelected and not map:IsShown() and not map.expanded)
                eq(j:GetBestiaryDataTab(),'locations')
            end
            j:SetAbilityEditorCollapsed(true)
            combat=true
            shortcut(42,12544)
            assert(b.abilityEditor:IsVisible() and b.manualName.enabled and not b.spellLink.focus)
            eq(b.spellLink:GetText(),'12544')
            shortcut(42,123)
            eq(b.spellLink:GetText(),'123','replace an earlier suggestion')
            shortcut(42)
            eq(b.spellLink:GetText(),'','a restricted observation clears a previous suggestion')
            assert(b.spellLink.focus and not next(e.abilities))
            b.spellLink:SetText('789')
            shortcut(42)
            assert(b.spellLink.focus and b.spellLink:GetText()=='789','preserve manual input for correction')
            combat=false
            book:GetShell():Hide();book:Toggle()
            assert(map:IsVisible() and b.dataTabs.locations.afbSelected)
            j:Ensure(43,false,'Locked creature')
            j:SetEntryConfirmed(43,true)
            shortcut(43,123)
            assert(not b.spellLink.focus and b.spellLink:GetText()=='')
            shortcut(43)
            assert(not b.spellLink.focus)
            assert(b.abilityPanel:IsVisible() and not b.abilityEditor:IsVisible())
            assert(j.entries[43].confirmed and not b.manualName.enabled and b.message:GetText():find('Unlock'))
        """)

    def test_empty_locations_fall_back_without_changing_the_remembered_tab(self):
        lua = test_locations.LocationsWindowTests().client(book=True)
        lua.execute((test_locations.ROOT / "SharingReport.lua").read_text(encoding="utf-8"),
                    "AzerothFieldbook", lua.globals().ns)
        lua.execute("""
            local missing=j:Ensure(43,false,'No recorded location')
            missing.category='Beast'
            local book=ns.CreateBestiaryBook(j)
            book:OpenAtUnit('target')
            local b=AzerothFieldbookBestiarySection
            local function click(button) button.scripts.OnClick(button) end
            local function selectCreature(id)
                for _,row in ipairs(b.rows) do if row.id==id then click(row);return end end
                error('Missing index row')
            end
            assert(j:GetDefaultAbilitiesWithoutLocations())
            click(b.dataTabs.locations)
            local map=AzerothFieldbookCreatureLocations
            click(map.expandButton)
            map.scripts.OnUpdate(map,0.16)
            assert(map.expanded and map.map:GetScale()~=1)
            selectCreature(43)
            assert(b.dataTabs.abilities.afbSelected and b.abilityPanel:IsVisible() and b.lootScroll:IsVisible())
            assert(not map.expanded and not map:IsShown())
            eq(map.map:GetScale(),1)
            eq(b.detail.alpha,1)
            eq(j:GetBestiaryDataTab(),'locations','automatic fallback keeps the saved tab')
            assert(not b.beastLoreButton:IsShown() and not b.beastLore:IsVisible())
            missing.beastLore={level=9,observed=time(),rows={{left='Diet:',right='Meat'}}}
            j:Touch();book:Refresh()
            assert(b.beastLoreButton:IsVisible())
            click(b.beastLoreButton);assert(b.beastLore:IsVisible())
            click(b.beastLoreButton);assert(b.abilityPanel:IsVisible())
            eq(j:GetBestiaryDataTab(),'locations')
            selectCreature(42);assert(map:IsVisible() and b.dataTabs.locations.afbSelected)
            selectCreature(43)
            click(b.dataTabs.locations);j:Touch();book:Refresh()
            assert(map:IsVisible() and map.empty:IsVisible(),'a manual tab choice survives refresh')
            book:GetShell():Hide();book:Toggle()
            assert(b.abilityPanel:IsVisible(),'opening the empty entry again applies the default')
            click(b.dataTabs.abilities)
            eq(j:GetBestiaryDataTab(),'abilities','clicking the fallback saves it explicitly')
            selectCreature(42);assert(b.abilityPanel:IsVisible())
            click(b.dataTabs.locations)
            j:SetDefaultAbilitiesWithoutLocations(false)
            selectCreature(43)
            assert(map:IsVisible() and map.empty:IsVisible(),'opting out keeps Locations')
            j:SetDefaultAbilitiesWithoutLocations(true)
            for _,key in ipairs({'damage','defenses','offenses','behaviour','abilities'}) do
                selectCreature(42);click(b.dataTabs[key]);selectCreature(43)
                assert(b.dataTabs[key].afbSelected,key..' stays selected even on an unmapped creature')
            end
        """)

    def test_location_defaults_include_names_and_both_map_layers(self):
        lua = test_locations.LocationsWindowTests().client(book=True)
        lua.execute("""
            local named=j:Ensure(43,true,'Shared creature')
            named.locations['Zone without coordinates']=true
            local past=j:Ensure(44,false,'Historical kills')
            local observed=j:Ensure(45,false,'Observed creature')
            local absent=j:Ensure(46,false,'Empty')
            absent.killLocations={};absent.observationLocations={}
            ns.CreatureLocations.RememberMap(past,{mapID=38,name='Old zone'},'kills')
            ns.CreatureLocations.RememberMap(observed,{mapID=39,name='Seen zone'},'observations')
            j:SetBestiaryDataTab('locations')
            local book=ns.CreateBestiaryBook(j)
            local shell=book:GetShell()
            local function open(id) shell:ShowSection('bestiary',{creatureID=id}) end
            open(46)
            local b=AzerothFieldbookBestiarySection
            assert(b.abilityPanel:IsVisible())
            for _,id in ipairs({43,44,45}) do
                open(id);assert(b.dataTabs.locations.afbSelected)
                open(46);assert(b.abilityPanel:IsVisible())
            end
            shell:ShowSection('bestiary',{creatureID=46,locationMap={mapID=40,name='Atlas zone'}})
            book:Refresh()
            assert(b.dataTabs.locations.afbSelected and AzerothFieldbookCreatureLocations:IsVisible())
            eq(AzerothFieldbookCreatureLocations.activeZone.zone.mapID,40)
            open(46)
            b.manualName:SetText('Unfinished note')
            absent.locations['A new zone']=true;j:Touch();book:Refresh()
            assert(b.abilityPanel:IsVisible(),'new observations do not interrupt the editor')
            eq(b.manualName:GetText(),'Unfinished note')
            open(46);assert(b.dataTabs.locations.afbSelected)
        """)

    def test_infer_offenses_from_confirmed_readable_damage_only(self):
        lua = client()
        lua.execute("""
            local b=section
            local descriptions={
                [1]='Hurls a fiery ball that causes 20 to 30 |cffff0000Fire|r damage.',
                [2]='Blasts the target for 52 Shadow damage.',
                [3]='Absorbs 50 Frost damage.',
                [4]='Deals Nature damage.',
                [5]='Inflicts 10 Holy damage and 20 Arcane damage.',
                [6]='Increases Arcane damage dealt by 15%.',
                [7]='Deals 45 Frost damage.',
                [8]='Inflicts 100 Holy damage.',
                [9]='Deals 12 Arcane damage.',
            }
            local secret=descriptions[9]
            issecretvalue=function(value) return rawequal(value,secret) end
            C_Spell=C_Spell or {}
            C_Spell.GetSpellDescription=function(id)
                if id==10 then error('unavailable') end
                return descriptions[id]
            end
            for id=1,11 do
                e.abilities['Spell '..id]={state='confirmed',spellID=id}
            end
            e.abilities['Spell 7'].state='pending';e.abilities['Spell 8'].state='rejected'
            e.abilities['Frostbolt']={state='confirmed'}
            b.dataTabs.offenses.scripts.OnClick()
            local picker=b.offensePicker
            local arcane,fire,frost,holy,nature,shadow=unpack(picker.schoolButtons)
            assert(not fire.afbSelected and not shadow.afbSelected)
            j:SetInferSpellOffenses(true);book:Refresh()
            assert(fire.afbSelected and fire.mark:IsVisible() and shadow.afbSelected and nature.afbSelected)
            assert(not arcane.afbSelected and not frost.afbSelected and not holy.afbSelected)
            assert(not e.offenses.Fire and not e.offenses.Shadow)
            descriptions[11]='Deals 3-5 Holy damage.';picker.scripts.OnEvent(picker,'SPELL_TEXT_UPDATE')
            assert(holy.afbSelected)
            fire.scripts.OnClick();book:Refresh()
            assert(not fire.afbSelected and e.ignoredInferredOffenses.Fire)
            fire.scripts.OnClick()
            assert(e.offenses.Fire and not e.ignoredInferredOffenses.Fire)
            j:SetAbility(42,'Spell 2','rejected');book:Refresh()
            assert(not shadow.afbSelected)
            j:SetAbility(42,'Spell 2','confirmed');book:Refresh()
            assert(shadow.afbSelected)
            j:SetInferSpellOffenses(false);book:Refresh()
            assert(fire.afbSelected and not shadow.afbSelected and not nature.afbSelected)
        """)

    def test_interrupts_is_a_manual_trait_in_the_summary_and_tooltip(self):
        lua = client()
        lua.execute("""
            section.dataTabs.behaviour.scripts.OnClick()
            local traits={}
            for _,control in ipairs(section.behaviourPicker.controls) do
                traits[control.behaviourName]=control
            end
            local mark=assert(traits.Interrupts)
            assert(mark:IsVisible() and mark:IsEnabled() and not mark:GetChecked())
            eq(mark.point[3],traits.Stealths.point[3])
            assert(mark.point[2]>traits.Stealths.point[2])
            mark:SetChecked(true);mark.scripts.OnClick(mark)
            assert(e.behaviours.Interrupts and not e.behaviourSources.Interrupts)
            eq(j:TooltipBehaviours(42)[1],'Interrupts')
            assert(section.summaryCombatRows[1]:GetText():find('Interrupts',1,true))
            j:SetEntryConfirmed(42,true);book:Refresh()
            assert(mark:GetChecked() and not mark:IsEnabled())
            j:SetEntryConfirmed(42,false);book:Refresh()
            mark:SetChecked(false);mark.scripts.OnClick(mark)
            assert(not e.behaviours.Interrupts and #j:TooltipBehaviours(42)==0)
        """)

    def test_locked_tabs_show_existing_observations_and_recheck_editability(self):
        lua = client()
        lua.execute("""
            assert(j:SetOffense(42,'Fire',true) and j:SetResistance(42,'Arcane',true))
            assert(j:SetBehaviour(42,'Melee',true) and j:AddDamage(42,9,10,22,9))
            j:SetEntryConfirmed(42,true);book:Refresh()
            local b=section
            b.dataTabs.offenses.scripts.OnClick()
            local fire=b.offensePicker.schoolButtons[2]
            assert(fire.afbSelected and fire.mark:IsVisible() and not fire:IsEnabled())
            local disabledMark={SetDesaturated=function(self,value) self.grey=value end}
            b.defensePicker.rows[1].resistant.GetDisabledCheckedTexture=function() return disabledMark end
            b.dataTabs.defenses.scripts.OnClick()
            local arcane=b.defensePicker.rows[1].resistant
            assert(arcane:GetChecked() and not arcane:IsEnabled() and disabledMark.grey)
            assert(arcane.alpha<1 and b.defensePicker.rows[1].immune.alpha<1 and b.defensePicker.effectRows[1].control.alpha<1)
            b.dataTabs.behaviour.scripts.OnClick()
            local melee=b.behaviourPicker.controls[1]
            assert(melee:GetChecked() and not melee:IsEnabled())
            assert(melee.alpha<1)
            b.dataTabs.damage.scripts.OnClick()
            assert(b.damageButton:IsVisible() and not b.damageButton:IsEnabled())
            b.damageRows[1].scripts.OnClick(b.damageRows[1])
            assert(b.notesForm:IsVisible() and not b.notesForm.rows[1].remove:IsEnabled())
            b.confirm.scripts.OnClick()
            assert(b.notesForm.rows[1].remove:IsEnabled() and b.damageButton:IsEnabled())
            b.damageButton.scripts.OnClick()
            assert(b.damageForm:IsVisible() and not b.notesForm:IsShown())
            b.confirm.scripts.OnClick()
            assert(not b.damageForm:IsShown() and b.damageScroll:IsVisible())
            b.confirm.scripts.OnClick()
            b.dataTabs.defenses.scripts.OnClick();assert(arcane.alpha==1 and b.defensePicker.effectRows[1].control.alpha==1 and not disabledMark.grey)
            b.dataTabs.behaviour.scripts.OnClick();assert(melee.alpha==1)
            b.dataTabs.offenses.scripts.OnClick()
            assert(fire:IsEnabled());fire.scripts.OnClick()
            assert(not fire.afbSelected and not fire.mark:IsVisible() and not e.offenses.Fire)
        """)

    def test_damage_recording_cancel_and_switching_creatures(self):
        lua = client()
        lua.execute("""
            local b=section
            local function click(button) button.scripts.OnClick(button) end
            local fields,actions={},{}
            for _,o in ipairs(objects) do
                if o.parent==b.damageForm then
                    if o.kind=='EditBox' then fields[#fields+1]=o end
                    if o.kind=='Button' then actions[o:GetText()]=o end
                end
            end
            click(b.dataTabs.damage)
            local guide=b.noDamage.guide
            assert(guide:IsVisible() and guide:GetText():find('individual hits',1,true))
            assert(guide:GetText():find('smallest and largest hits',1,true))
            assert(b.noDamage:GetHeight()<=b.damageScroll:GetHeight())
            click(b.confirm)
            assert(guide:GetText():find('Unlock',1,true) and not b.damageButton:IsEnabled())
            click(b.confirm)
            assert(guide:GetText():find('Record damage taken',1,true))
            click(b.damageButton)
            assert(b.damageForm:IsVisible() and not b.damageScroll:IsVisible())
            assert(not guide:IsVisible())
            eq(fields[1]:GetText(),'9')
            fields[2]:SetText('25');fields[3]:SetText('40')
            click(actions.Cancel)
            assert(b.damageScroll:IsVisible() and b.noDamage:IsVisible() and not next(e.damage))
            click(b.damageButton);eq(fields[2]:GetText(),'');eq(fields[3]:GetText(),'')
            fields[1]:SetText('8');fields[2]:SetText('11');fields[3]:SetText('19')
            click(actions['Confirm observation'])
            eq(j:DamageNotes(42,9)[1].playerLevel,8)
            assert(b.damageScroll:IsVisible() and b.damageRows[1].text:GetText():find('11%-19'))
            assert(not guide:IsVisible())
            click(b.damageRows[1]);assert(b.notesForm:IsVisible())
            local shared=j:Ensure(43,true,'Second creature')
            assert(not shared.personalEncountered)
            book:Refresh()
            for _,row in ipairs(b.rows) do if row.id==43 then click(row) end end
            eq(b.titleHover.id,43)
            assert(b.dataTabs.damage.afbSelected and not b.notesForm:IsShown())
            assert(b.noDamage:IsVisible() and not b.damageButton:IsEnabled())
            assert(guide:GetText():find('Encounter this creature',1,true))
            for _,row in ipairs(b.rows) do if row.id==42 then click(row) end end
            assert(b.damageButton:IsEnabled() and b.damageRows[1]:IsVisible())
            eq(#j:DamageNotes(42,9),1)
        """)

    def test_long_records_scroll_inside_their_panels(self):
        lua = client()
        lua.execute("""
            C_Spell={GetSpellDescription=function() return string.rep('Long description ',60) end}
            e.abilities.Frost={state='confirmed',spellID=123,note=string.rep('A note ',35)}
            e.loot={samples=1,items={[101]={quantity=1,drops=1},[102]={quantity=1,drops=1}}}
            function GetItemInfo(id) return id==101 and string.rep('Long item ',8) or 'Short item' end
            book:Refresh()
            local b=section
            assert(b.abilityScroll.mouseWheel and b.abilityScrollBar:IsShown())
            assert(b.abilityBody:GetHeight()>b.abilityScroll:GetHeight())
            eq(-b.abilityScroll.point[3]+b.abilityScroll:GetHeight(),-b.abilityEditorToggle.point[3])
            assert(-b.abilities[1].point[3]+b.abilities[1]:GetHeight()<=b.abilityBody:GetHeight())
            local row=b.lootRows[1]
            assert(-row.stats.point[3]>=row.name:GetStringHeight())
            assert(-b.lootRows[2].point[3]>=-row.stats.point[3]+row.stats:GetStringHeight())
        """)


if __name__ == '__main__':
    unittest.main()

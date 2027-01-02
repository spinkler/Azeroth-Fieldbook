"""Exercise both settings surfaces against the same full-TOC Lua client."""
import unittest

from test_player_names_preservation import full_client


def settings_client(saved="{version=1}"):
    lua = full_client(saved, initialize=False)
    lua.execute("""
        Settings={}; panels={}; registrations=0
        function Settings.RegisterCanvasLayoutCategory(panel,name)
            assert(not root);root={name=name,children={}}
            function root:SetExpanded(value) self.expanded=value end
            panels[name]=panel
            return root
        end
        function Settings.RegisterCanvasLayoutSubcategory(parent,panel,name)
            assert(parent==root and not panels[name])
            table.insert(root.children,name);panels[name]=panel
            return {name=name}
        end
        function Settings.RegisterAddOnCategory(category)
            assert(category==root);registrations=registrations+1
        end
        function openPage(name)
            if activeCanvas then activeCanvas:Hide() end
            activeCanvas=assert(panels[name])
            function activeCanvas:GetFrameStrata() return 'HIGH' end
            activeCanvas:Show();activeCanvas.scripts.OnShow(activeCanvas)
            return activeCanvas
        end
        function openBookOptions()
            shell:ShowSection('bestiary')
            local page=shell.sections.bestiary.pages.options
            page:Show();page.scripts.OnShow(page)
            return page
        end
        function click(check,value)
            check:SetChecked(value);check.scripts.OnClick(check)
        end
        -- Native sliders dispatch OnValueChanged for programmatic SetValue too.
        local create=CreateFrame
        function CreateFrame(kind,name,parent,template)
            local frame=create(kind,name,parent,template)
            if template=='OptionsSliderTemplate' then
                function frame:SetValue(value)
                    if self.value==value then return end
                    self.value=value
                    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self,value) end
                end
            end
            return frame
        end
        StaticPopupDialogs={};YES='Yes';NO='No'
        mainEvent(main,'ADDON_LOADED','AzerothFieldbook')
        local _,book=debug.getupvalue(AzerothFieldbookNextEntry,1)
        shell=book:GetShell()
    """)
    return lua


class AddonSettingsTests(unittest.TestCase):
    def test_item_source_tooltips_default_on_and_sync_independently_of_master(self):
        settings_client().execute("""
            local book=openBookOptions()
            local native=openPage('General')
            assert(book.itemSourceTooltips:GetChecked() and native.itemSourceTooltips:GetChecked())
            click(native.itemSourceTooltips,false)
            assert(not book.itemSourceTooltips:GetChecked() and AzerothFieldbookDB.showItemSourceTooltips==false)
            click(book.tooltips,false);click(native.tooltips,true)
            assert(not native.itemSourceTooltips:GetChecked() and book.tooltips:GetChecked())
            click(book.itemSourceTooltips,true)
            assert(native.itemSourceTooltips:GetChecked() and AzerothFieldbookDB.showItemSourceTooltips)
        """)
        settings_client("{version=1,showItemSourceTooltips=false}").execute("""
            assert(not openPage('General').itemSourceTooltips:GetChecked())
            assert(not openBookOptions().itemSourceTooltips:GetChecked())
        """)

    def test_dark_mode_defaults_only_for_new_character_settings(self):
        for saved, dark in (("nil", True), ("{version=1}", False),
                            ("{version=1,darkMode=false}", False), ("{version=1,darkMode=true}", True)):
            with self.subTest(saved=saved):
                lua = settings_client(saved)
                lua.globals().dark = dark
                lua.execute("""
                    local general=openPage('General')
                    assert(general.darkMode:GetChecked()==dark and not shell:GetFrame())
                    local book=openBookOptions()
                    assert(book.darkMode:GetChecked()==dark and ns.FieldbookDarkMode==dark)
                    local changed=not dark
                    click(book.darkMode,changed)
                    assert(AzerothFieldbookDB.darkMode==changed and general.darkMode:GetChecked()==changed)
                    assert(ns.FieldbookDarkMode==changed)
                """)

    def test_options_wheel_step_is_one_row_across_both_settings_surfaces(self):
        lua = settings_client()
        lua.execute("""
            local book=openBookOptions()
            for _,name in ipairs({root.name,'General','Journals','Data'}) do
                local canvas=openPage(name)
                eq(canvas.scroll.ScrollBar.scrollStep,32)
                if book.tabs[name] then
                    book.scroll:SetVerticalScroll(64)
                    book.tabs[name].scripts.OnClick()
                    eq(book.scroll:GetVerticalScroll(),0)
                    eq(book.scroll.ScrollBar.scrollStep,32)
                end
            end
            local help=shell.sections.bestiary.pages.help
            assert(not help.scroll.ScrollBar.scrollStep,'Help keeps its own scrolling behaviour')
        """)

    def test_nameplate_discoveries_default_off_and_sync_in_both_options_views(self):
        lua = settings_client()
        lua.execute("""
            local book=openBookOptions().nameplateDiscoveries
            local native=openPage('Journals').nameplateDiscoveries
            assert(not book:GetChecked() and not native:GetChecked())
            click(native,true)
            assert(book:GetChecked() and AzerothFieldbookDB.nameplateDiscoveries)
            click(book,false)
            assert(not native:GetChecked() and AzerothFieldbookDB.nameplateDiscoveries==false)
        """)
        lua = settings_client("{version=1,nameplateDiscoveries=true}")
        lua.execute("assert(openPage('Journals').nameplateDiscoveries:GetChecked())")

    def test_highlighting_defaults_on_and_offense_inference_is_opt_in(self):
        lua = settings_client()
        lua.execute("""
            local book=openBookOptions()
            local general=openPage('General')
            assert(general.highlightRestrictedData:GetChecked() and book.highlightRestrictedData:GetChecked())
            click(general.highlightRestrictedData,false)
            assert(not book.highlightRestrictedData:GetChecked() and AzerothFieldbookDB.highlightRestrictedData==false)
            local journals=openPage('Journals')
            assert(not journals.inferSpellOffenses:GetChecked() and not book.inferSpellOffenses:GetChecked())
            click(book.inferSpellOffenses,true)
            assert(journals.inferSpellOffenses:GetChecked() and AzerothFieldbookDB.inferSpellOffenses)
        """)
        lua = settings_client("{version=1,highlightRestrictedData=false,inferSpellOffenses=true}")
        lua.execute("""
            local book=openBookOptions()
            assert(not book.highlightRestrictedData:GetChecked() and book.inferSpellOffenses:GetChecked())
        """)

    def test_random_bestiary_entry_syncs_with_intro_and_both_menus(self):
        lua = settings_client()
        lua.execute("""
            shell.options.journal:Ensure(43,false,'Crab')
            local native=openPage('General').randomBestiaryEntryOnOpen
            local check=openBookOptions().randomBestiaryEntryOnOpen
            local b=AzerothFieldbookBestiarySection
            local intro=b.randomBestiaryEntryOnOpen
            assert(b.empty:IsShown() and intro:IsVisible() and not intro:GetChecked())
            assert(not check:GetChecked() and not native:GetChecked())
            click(intro,true)
            assert(check:GetChecked() and native:GetChecked() and AzerothFieldbookDB.randomBestiaryEntryOnOpen)
            click(native,false)
            assert(not intro:GetChecked() and not check:GetChecked())
            click(check,true)
            assert(intro:GetChecked() and native:GetChecked())
            shell:ShowSection('bestiary',{creatureID=43})
            assert(not intro:IsShown())
            StaticPopupDialogs.AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM.OnAccept()
            assert(intro:IsShown() and not intro:GetChecked() and not check:GetChecked() and not native:GetChecked())
        """)

    def test_hiding_notes_reclaims_header_space_and_preserves_slash_access(self):
        lua = settings_client()
        lua.execute("""
            local j=shell.options.journal
            local entry=j:Ensure(43,false,'Crab')
            j:SetCreatureNotes(43,'Keep my notes')
            assert(j:AddNoteSpell(43,'6268'))
            local check=openBookOptions().hideBestiaryNotesButton
            local native=openPage('General').hideBestiaryNotesButton
            local b=AzerothFieldbookBestiarySection
            assert(not check:GetChecked() and not native:GetChecked() and b.creatureNotesButton:IsShown())
            click(native,true)
            assert(check:GetChecked() and AzerothFieldbookDB.hideBestiaryNotesButton)
            assert(not b.creatureNotesButton:IsShown())
            eq(b.title.point[2],b,'intro uses the full header')
            shell:ShowSection('bestiary',{creatureID=43})
            eq(b.killCount.point[2],b,'no header buttons')
            eq(b.title.point[2],b.killStar)
            SlashCmdList.AZEROTHFIELDBOOK('notes')
            local notes=AzerothFieldbookCreatureNotes
            assert(notes:IsShown() and notes.notes:GetText()=='Keep my notes')
            eq(j:GetIDNotes(43).spells[1],6268)
            entry.rumours={{kind='offense',value='Fire',sender='Erna Lionguard'}}
            shell:ShowSection('bestiary')
            assert(not b.creatureNotesButton:IsShown() and b.rumoursButton:IsShown())
            eq(b.killCount.point[2],b.rumoursButton)
            click(check,false)
            assert(not native:GetChecked() and b.creatureNotesButton:IsShown() and notes:IsShown())
            eq(b.killCount.point[2],b.creatureNotesButton)
            eq(j:GetIDNotes(43).text,'Keep my notes')
        """)
        lua = settings_client("{version=1,hideBestiaryNotesButton=true}")
        lua.execute("""
            local check=openBookOptions().hideBestiaryNotesButton
            local button=AzerothFieldbookBestiarySection.creatureNotesButton
            assert(check:GetChecked() and not button:IsShown())
            StaticPopupDialogs.AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM.OnAccept()
            assert(not check:GetChecked() and button:IsShown())
        """)

    def test_hide_bestiary_index_is_opt_in_and_leaves_the_list_available(self):
        lua = settings_client()
        lua.execute("""
            local native=openPage('General').hideBestiaryIndex
            local check=openBookOptions().hideBestiaryIndex
            eq(check.label:GetText(),'Hide index from the Bestiary')
            assert(not check:GetChecked() and not native:GetChecked())
            local b=AzerothFieldbookBestiarySection
            shell.options.journal:Ensure(43,false,'Crab')
            b.search:SetText('Crab')
            assert(b.indexButton:IsShown())
            b.indexButton.scripts.OnClick()
            assert(b.letterButtons[3]:IsShown())
            b.letterButtons[3].scripts.OnClick()
            click(native,true)
            b.scripts.OnUpdate(b,0.5)
            assert(check:GetChecked() and AzerothFieldbookDB.hideBestiaryIndex)
            assert(not b.indexButton:IsShown())
            for _,letter in ipairs(b.letterButtons) do assert(not letter:IsShown()) end
            assert(b.search:IsShown() and b.sortButton:IsShown() and b.listFilterButton:IsShown())
            eq(b.search:GetText(),'Crab')
            eq(b.rows[1].id,43)
            click(check,false)
            b.scripts.OnUpdate(b,0.5)
            assert(not native:GetChecked() and b.indexButton:IsShown())
            assert(not b.indexButton.afbSelected and not b.letterButtons[3]:IsShown())
        """)
        lua = settings_client("{version=1,hideBestiaryIndex=true}")
        lua.execute("""
            local check=openBookOptions().hideBestiaryIndex
            local b=AzerothFieldbookBestiarySection
            assert(check:GetChecked() and not b.indexButton:IsShown())
            StaticPopupDialogs.AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM.OnAccept()
            assert(not check:GetChecked() and b.indexButton:IsShown())
        """)

    def test_default_abilities_without_locations_in_both_journals_menus(self):
        lua = settings_client()
        lua.execute("""
            local journals=openPage('Journals')
            local book=openBookOptions()
            assert(not book.defaultAbilitiesWithoutLocations:IsShown())
            book.tabs.Journals.scripts.OnClick()
            local check=book.defaultAbilitiesWithoutLocations
            local native=journals.defaultAbilitiesWithoutLocations
            assert(check:IsShown() and check:GetChecked() and native:GetChecked())
            click(native,false)
            assert(not check:GetChecked() and AzerothFieldbookDB.defaultAbilitiesWithoutLocations==false)
            click(check,true)
            assert(native:GetChecked() and AzerothFieldbookDB.defaultAbilitiesWithoutLocations==true)
            book.tabs.Data.scripts.OnClick()
            assert(not check:IsShown())
        """)
        lua = settings_client("{version=1,defaultAbilitiesWithoutLocations=false}")
        lua.execute("""
            local check=openPage('Journals').defaultAbilitiesWithoutLocations
            assert(not check:GetChecked())
            StaticPopupDialogs.AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM.OnAccept()
            assert(check:GetChecked())
        """)

    def test_world_map_gathering_icons_are_opt_in_and_shared_by_both_menus(self):
        lua = settings_client()
        lua.execute("""
            local general=openPage('General')
            local book=openBookOptions()
            assert(not general.worldMapGatheringIcons:GetChecked() and not book.worldMapGatheringIcons:GetChecked())
            click(book.worldMapGatheringIcons,true)
            assert(AzerothFieldbookDB.worldMapGatheringIcons==true and general.worldMapGatheringIcons:GetChecked())
        """)
        lua = settings_client("{version=1,worldMapGatheringIcons=true}")
        lua.execute("""
            local general=openPage('General')
            local book=openBookOptions()
            assert(general.worldMapGatheringIcons:GetChecked() and book.worldMapGatheringIcons:GetChecked())
            click(general.worldMapGatheringIcons,false)
            assert(AzerothFieldbookDB.worldMapGatheringIcons==false and not book.worldMapGatheringIcons:GetChecked())
        """)

    def test_minimap_node_opacity_syncs_across_menus_and_survives_reload(self):
        settings_client().execute("""
            local general=openPage('General')
            local book=openBookOptions()
            book.tabs.General.scripts.OnClick()
            local slider=book.minimapNodeOpacity
            assert(slider:IsShown() and general.minimapNodeOpacity:IsShown())
            eq(slider:GetValue(),0.65);eq(ns.GetMinimapNodeOpacity(),0.65)
            slider:SetValue(0.35)
            eq(general.minimapNodeOpacity:GetValue(),0.35)
            eq(AzerothFieldbookDB.minimapNodeOpacity,0.35)
            general.minimapNodeOpacity:SetValue(0)
            eq(slider:GetValue(),0);eq(ns.GetMinimapNodeOpacity(),0)
            StaticPopupDialogs.AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM.OnAccept()
            eq(slider:GetValue(),0.65);eq(general.minimapNodeOpacity:GetValue(),0.65)
        """)
        for saved, expected in (('0.35', 0.35), ('0', 0), ('2', 1), ('-1', 0), ('{}', 0.65)):
            with self.subTest(saved=saved):
                lua = settings_client("{version=1,minimapNodeOpacity=" + saved + "}")
                self.assertEqual(lua.eval("openPage('General').minimapNodeOpacity:GetValue()"), expected)

    def test_ignore_dazed_is_on_by_default_and_shared_by_both_menus(self):
        lua = settings_client()
        lua.execute("""
            local general=openPage('General')
            local book=openBookOptions()
            book.tabs.General.scripts.OnClick()
            assert(general.ignoreDazed:GetChecked() and book.ignoreDazed:GetChecked())
            click(book.ignoreDazed,false)
            assert(AzerothFieldbookDB.ignoreDazed==false and not general.ignoreDazed:GetChecked())
            click(general.ignoreDazed,true)
            assert(book.ignoreDazed:GetChecked() and AzerothFieldbookDB.ignoreDazed)
        """)
        lua = settings_client("{version=1,ignoreDazed=false}")
        lua.execute("""
            local general=openPage('General')
            assert(not general.ignoreDazed:GetChecked())
            StaticPopupDialogs.AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM.OnAccept()
            assert(general.ignoreDazed:GetChecked())
        """)

    def test_registration_and_control_parity_before_first_book_open(self):
        lua = settings_client("{version=1,darkMode=true,autoLockKills=17,"
                              "sectionVisibility={lore=false},accountTrackingSections={atlas=false}}")
        lua.execute("""
            assert(root.name=='Azeroth Fieldbook' and root.expanded)
            assert(table.concat(root.children,',')=='General,Journals,Data')
            ns.RegisterFieldbookSettings(shell.options);assert(registrations==1)
            for _,panel in pairs(panels) do assert(not panel.scroll) end

            local before=capture()
            local tabs=openPage(root.name)
            for _,id in ipairs(shell.order) do assert(tabs.sectionVisibility[id]:GetChecked()==(id~='lore')) end
            assert(#shell.order==8 and not tabs.darkMode)
            for _,name in ipairs(root.children) do openPage(name) end
            assert(panels.General.darkMode:GetChecked() and panels.Journals.autoLockKills:GetText()=='17')
            assert(not panels.Data.trackingSections.atlas:GetChecked())
            assert(not panels.Journals.sectionVisibility and not panels.Data.sectionVisibility)
            assert(not shell:GetFrame(),'browsing addon settings built the book')
            unchanged(before,'reading all settings')

            local book=openBookOptions()
            local kinds={CheckButton=true,EditBox=true,Slider=true,Button=true}
            for _,name in ipairs(root.children) do
                book.tabs[name].scripts.OnClick()
                for key,control in pairs(book) do
                    if type(control)=='table' and kinds[control.kind] and control.parent
                        and control.parent.parent==book.scroll then
                        local copy=panels[name][key]
                        assert(control:IsShown()==(copy~=nil),name..' / '..key)
                        if copy then assert(copy~=control and copy:IsShown(),key) end
                    end
                end
                for _,id in ipairs(shell.order) do
                    assert(book.sectionVisibility[id]:IsShown()==(name=='Journals'),id)
                end
            end
            local count=#objects
            for _,name in ipairs(root.children) do openPage(name) end
            assert(#objects==count,'reopening categories duplicated controls')
        """)

    def test_edits_propagate_without_reopening_or_replaying_setters(self):
        lua = settings_client()
        lua.execute("""
            local general=openPage('General')
            general.backgroundBrightness:SetValue(0.75)
            assert(AzerothFieldbookDB.backgroundBrightness==0.75 and not shell:GetFrame())

            local book=openBookOptions()
            assert(book.backgroundBrightness:GetValue()==0.75)
            local journal=shell.options.journal
            local setBrightness=journal.SetBackgroundBrightness
            local writes=0
            function journal:SetBackgroundBrightness(value)
                writes=writes+1;setBrightness(self,value)
            end
            book.backgroundBrightness:SetValue(1.25)
            assert(general.backgroundBrightness:GetValue()==1.25 and writes==1)
            general.backgroundBrightness:SetValue(0.9)
            assert(book.backgroundBrightness:GetValue()==0.9 and writes==2)
            click(general.darkMode,true);assert(book.darkMode:GetChecked() and journal:GetDarkMode())
            click(book.darkMode,false);assert(not general.darkMode:GetChecked() and not journal:GetDarkMode())

            general.uiScale:SetValue(0.8)
            assert(book.uiScale:GetValue()==1 and journal:GetUIScale()==1)
            general.uiScale.scripts.OnMouseUp()
            assert(book.uiScale:GetValue()==0.8 and journal:GetUIScale()==0.8)
            book.uiScaleReset.scripts.OnClick();assert(general.uiScale:GetValue()==1)
            general.textSize:SetValue(2)
            assert(book.textSize:GetValue()==2 and book.textSizeReload.enabled and general.textSizeReload.enabled)
            book.textSizeReset.scripts.OnClick()
            assert(general.textSize:GetValue()==0 and not general.textSizeReload.enabled)

            local journals=openPage('Journals')
            book.tabs.Journals.scripts.OnClick()
            local edit=book.autoLockKills
            edit:SetText('23')
            assert(journals.loreSinglePage:GetChecked() and book.loreSinglePage:GetChecked())
            click(journals.loreSinglePage,false)
            assert(not book.loreSinglePage:GetChecked() and AzerothFieldbookDB.loreSinglePage==false)
            click(book.loreSinglePage,true)
            assert(journals.loreSinglePage:GetChecked() and AzerothFieldbookDB.loreSinglePage)
            click(journals.autoArchiveLore,false)
            assert(not book.autoArchiveLore:GetChecked() and edit:GetText()=='23')
            edit.scripts.OnEditFocusLost(edit)
            assert(journals.autoLockKills:GetText()=='23' and journal:GetAutoLockKills()==23)
            click(journals.autoLockEnabled,false)
            assert(not book.autoLockKills.enabled and not journals.autoLockKills.enabled)
            book.annalsReloadReminder.scripts.OnClick()
            assert(journals.annalsReloadReminder:GetText()=='Reload reminder: 90 minutes')

            local data=openPage('Data')
            book.tabs.Data.scripts.OnClick()
            click(data.trackingSections.atlas,false)
            assert(not book.trackingSections.atlas:GetChecked())
            assert(book.trackingSections.atlas.status:GetText()=='Pending reload')
            assert(book.trackingReload:GetText()==data.trackingReload:GetText())
            click(book.trackingSections.atlas,true)
            assert(data.trackingSections.atlas:GetChecked() and data.trackingSections.atlas.status:GetText()=='Account-wide')
            assert(writes==2,'refreshing other settings replayed the brightness setter')
        """)

    def test_all_hidden_tabs_are_recoverable_from_either_menu(self):
        lua = settings_client()
        lua.execute("""
            local rootPanel=openPage(root.name)
            for _,id in ipairs(shell.order) do click(rootPanel.sectionVisibility[id],false) end
            assert(#shell:GetVisibleSections()==0 and not shell:GetFrame())
            shell:Toggle();shell:TogglePage('options')
            local book=shell.sections.bestiary.pages.options
            book.scripts.OnShow(book);book.tabs.Journals.scripts.OnClick()
            for _,id in ipairs(shell.order) do assert(not book.sectionVisibility[id]:GetChecked()) end
            click(book.sectionVisibility.bestiary,true)
            assert(rootPanel.sectionVisibility.bestiary:GetChecked() and shell:IsSectionShown('bestiary'))
            click(rootPanel.sectionVisibility.annals,true)
            assert(book.sectionVisibility.annals:GetChecked() and #shell:GetVisibleSections()==2)
        """)

    def test_data_actions_share_backups_and_reset_confirmations(self):
        lua = settings_client()
        lua.execute("""
            local general=openPage('General')
            click(general.darkMode,true)
            local data=openPage('Data')
            data.backupButton.scripts.OnClick()
            assert(AzerothFieldbookBackups:IsShown() and AzerothFieldbookBackups.strata=='HIGH')
            local book=openBookOptions()
            local archive=shell.options.journal:GetBackups()
            assert(#archive.saved==1)
            local window=AzerothFieldbookBackups
            window:Hide();book.tabs.Data.scripts.OnClick();book.restoreButton.scripts.OnClick()
            assert(window==AzerothFieldbookBackups and window:IsShown() and window.strata=='MEDIUM' and #archive.saved==1)
            window:Hide();data.fieldbookBackups.scripts.OnClick()
            assert(AzerothFieldbookWholeBackups:IsShown() and AzerothFieldbookWholeBackups.strata=='HIGH')
            AzerothFieldbookWholeBackups:Hide()

            local shown
            function StaticPopup_Show(key) shown=key end
            data.resetBestiary.scripts.OnClick()
            assert(shown=='AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM' and book.darkMode:GetChecked())
            StaticPopupDialogs[shown].OnAccept()
            assert(not book.darkMode:GetChecked() and not general.darkMode:GetChecked())
            local resets=0
            ns.FieldbookBackups.StageFullReset=function() resets=resets+1 end
            data.fullReset.scripts.OnClick()
            assert(shown=='AZEROTHFIELDBOOK_FULL_RESET_REVIEW' and resets==0)
            StaticPopupDialogs[shown].OnAccept()
            assert(shown=='AZEROTHFIELDBOOK_FULL_RESET_CONFIRM' and resets==0)
            StaticPopupDialogs[shown].OnAccept();assert(resets==1)
        """)


if __name__ == '__main__':
    unittest.main()

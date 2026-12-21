local ADDON_NAME, MiniCompanion = ...

-- ===========================================================================
-- Auswahl des permanenten Pets aus dem Pet-Journal-UI
-- ===========================================================================
--
-- Zwei Pfade:
--   1) Rematch installiert  -> Eintrag im nativen Rematch-Rechtsklick-Menü
--      (öffentliche API Rematch.menus:GetDefinition).
--   2) Sonst Blizzard-Pet-Journal -> Marker-Overlay + Alt+Klick-Geste.
-- Die Kern-Logik in Core.lua ist von beidem unabhängig.

local MARKER_TEXTURE = "Interface\\RaidFrame\\ReadyCheck-Ready"

-- nur besessene Pets haben eine BattlePet-GUID und sind beschwörbar
local function IsOwnedPetID(petID)
    return type(petID) == "string" and petID:match("^BattlePet%-") ~= nil
end

-- ---------------------------------------------------------------------------
-- Pfad 1: Rematch
-- ---------------------------------------------------------------------------

-- aktualisiert die Rematch-Pet-Liste, damit Marker sofort neu gezeichnet werden
function MiniCompanion.RefreshRematchList()
    if Rematch and Rematch.frame and Rematch.frame.Update and Rematch.frame:IsVisible() then
        Rematch.frame:Update()
    end
end

-- hängt ein Marker-Overlay an einen Rematch-List-Button-Mixin
local function HookListMarker(mixin)
    if not mixin or not mixin.Fill or mixin.mcMarkerHooked then return end
    mixin.mcMarkerHooked = true
    hooksecurefunc(mixin, "Fill", function(self, petID)
        if not self.mcMark then
            local mark = self:CreateTexture(nil, "OVERLAY", nil, 7)
            mark:SetTexture(MARKER_TEXTURE)
            mark:SetSize(14, 14)
            -- unten links, damit der Favoriten-Stern (oben links) frei bleibt
            mark:SetPoint("BOTTOMLEFT", self.Icon, "BOTTOMLEFT", 1, 1)
            self.mcMark = mark
        end
        self.mcMark:SetShown(MiniCompanion.IsPermanentPet(petID))
    end)
end

-- unser Eintrag im Rematch-Pet-Menü; mcEntry macht ihn in der Menüdefinition
-- wiederfindbar, damit er nicht doppelt eingefügt wird
local MENU_ITEM = {
    mcEntry = true,
    text = function(info, petID)
        return MiniCompanion.IsPermanentPet(petID)
            and "Don't Keep Out Permanently"
            or "Keep Out Permanently"
    end,
    hidden = function(info, petID)
        return not IsOwnedPetID(petID)
    end,
    func = function(info, petID)
        MiniCompanion.TogglePermanentPet(petID)
    end,
}

local MENU_SPACER = { mcEntry = true, spacer = true }

-- Rematch registriert "PetMenu" erst in seinem PLAYER_LOGIN-Handler, und sein
-- Event-Dispatcher läuft ohne pcall: ein Fehler in einem früher registrierten
-- Handler verhindert die Registrierung. Ein einmaliger Versuch beim Login kann
-- deshalb ins Leere laufen -- der Eintrag wird stattdessen bei Bedarf nachgezogen.
local function EnsurePetMenuEntry()
    if not Rematch or not Rematch.menus or not Rematch.menus.GetDefinition then
        return false
    end
    local ok, def = pcall(Rematch.menus.GetDefinition, Rematch.menus, "PetMenu")
    if not ok or type(def) ~= "table" then return false end

    for _, info in ipairs(def) do
        if type(info) == "table" and info.mcEntry then
            return true -- schon vorhanden
        end
    end

    -- direkt in die Definition einfügen (AddToMenu erlaubt keinen Spacer),
    -- damit unter dem Eintrag etwas Abstand entsteht
    local index = (def[1] and def[1].title) and 2 or 1
    table.insert(def, index, MENU_ITEM)
    table.insert(def, index + 1, MENU_SPACER)
    return true
end

-- Letzte Absicherung: unmittelbar bevor Rematch ein Menü öffnet, prüfen, ob der
-- Eintrag (noch) in der Definition steht. hooksecurefunc würde erst nach dem
-- Aufbau des Menüs laufen, deshalb wird Show hier umschlossen.
local function HookMenuShow()
    if MiniCompanion._rematchShowHooked then return end
    if not Rematch or not Rematch.menus or type(Rematch.menus.Show) ~= "function" then
        return
    end
    MiniCompanion._rematchShowHooked = true
    local originalShow = Rematch.menus.Show
    Rematch.menus.Show = function(menus, menuName, ...)
        if menuName == "PetMenu" then
            EnsurePetMenuEntry()
        end
        return originalShow(menus, menuName, ...)
    end
end

local function SetupRematch()
    if not Rematch or not Rematch.menus then return end
    HookMenuShow()
    MiniCompanion._rematchMenuAdded = EnsurePetMenuEntry()
    HookListMarker(RematchNormalPetListButtonMixin)
    HookListMarker(RematchCompactPetListButtonMixin)
end

-- ---------------------------------------------------------------------------
-- Pfad 2: Blizzard-Pet-Journal (Marker + Alt+Klick)
-- ---------------------------------------------------------------------------

local function EnsureMarker(button)
    if button.mcMark then return button.mcMark end
    local mark = button:CreateTexture(nil, "OVERLAY", nil, 7)
    mark:SetTexture(MARKER_TEXTURE)
    mark:SetSize(16, 16)
    mark:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
    mark:Hide()
    button.mcMark = mark
    return mark
end

local function HookButtonOnce(button)
    if button.mcHooked then return end
    button.mcHooked = true
    button:HookScript("OnClick", function(self)
        if IsAltKeyDown() and self.petID then
            MiniCompanion.TogglePermanentPet(self.petID)
        end
    end)
end

function MiniCompanion.RefreshMarkers()
    if not PetJournal or not PetJournal.ScrollBox then return end
    local permanent = MiniCompanion.GetPermanentPet()
    for _, button in ipairs(PetJournal.ScrollBox:GetFrames()) do
        if button.petID then
            HookButtonOnce(button)
            local mark = EnsureMarker(button)
            if button.petID == permanent then
                mark:Show()
            else
                mark:Hide()
            end
        elseif button.mcMark then
            button.mcMark:Hide()
        end
    end
end

-- Blizzard benennt ScrollBox-Events um: ScrollBoxListMixin.Event.OnUpdate gibt
-- es im aktuellen Client nicht mehr, und RegisterCallback wirft bei nil einen
-- Fehler. Deshalb nur registrieren, was der Client tatsächlich kennt.
local SCROLLBOX_EVENTS = { "OnUpdate", "OnDataRangeChanged", "OnAcquiredFrame", "OnInitializedFrame" }

local function RegisterScrollBoxCallbacks(scrollBox)
    local events = ScrollBoxListMixin and ScrollBoxListMixin.Event
    if type(events) ~= "table" then return end
    local seen = {}
    for _, name in ipairs(SCROLLBOX_EVENTS) do
        local event = events[name]
        if type(event) == "string" and not seen[event] then
            seen[event] = true
            pcall(scrollBox.RegisterCallback, scrollBox, event, function()
                MiniCompanion.RefreshMarkers()
            end, MiniCompanion)
        end
    end
end

local function SetupBlizzard()
    if not PetJournal or not PetJournal.ScrollBox then return end
    RegisterScrollBoxCallbacks(PetJournal.ScrollBox)
    PetJournal:HookScript("OnShow", function()
        MiniCompanion.RefreshMarkers()
    end)
    if type(PetJournal_UpdatePetList) == "function" then
        hooksecurefunc("PetJournal_UpdatePetList", function()
            MiniCompanion.RefreshMarkers()
        end)
    end
    MiniCompanion.RefreshMarkers()
end

-- ---------------------------------------------------------------------------
-- Initialisierung
-- ---------------------------------------------------------------------------

EventUtil.ContinueOnAddOnLoaded("Blizzard_Collections", SetupBlizzard)

local loginFrame = CreateFrame("Frame")
loginFrame:RegisterEvent("PLAYER_LOGIN")
loginFrame:SetScript("OnEvent", function()
    -- 0-Delay stellt sicher, dass Rematchs eigener PLAYER_LOGIN-Handler
    -- (der PetMenu registriert) bereits gelaufen ist.
    C_Timer.After(0, SetupRematch)
end)

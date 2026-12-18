-- SpellRankUp: hält die Aktionsleisten auf dem höchsten Rang.
--  * Neuer Rang gelernt: jeder Platz mit einem niedrigeren Rang desselben
--    Zaubers bekommt den neuen Rang (die Anordnung bleibt gleich).
--  * Ganz neuer Zauber gelernt, der noch nirgends liegt: er kommt auf den
--    ersten freien Platz (Hauptleiste zuerst). Passive Fähigkeiten nicht.
--  * Beim Einloggen werden alte Ränge auf allen Leisten einmal angehoben.
-- Aktionsleisten dürfen nur außerhalb des Kampfes verändert werden; im Kampf
-- wartet das Addon bis zum Kampfende.

local ADDON = ...

local db
local neuGelernt = {}   -- spellIDs, die auf einen freien Platz sollen
local nachKampf = false
local geplant = false

-- Reihenfolge, in der freie Plätze gesucht werden
local LEISTEN = {
	{ von = 1, bis = 12, name = "Hauptleiste" },
	{ von = 61, bis = 72, name = "Leiste unten links" },
	{ von = 49, bis = 60, name = "Leiste unten rechts" },
	{ von = 25, bis = 36, name = "rechte Leiste" },
	{ von = 37, bis = 48, name = "zweite rechte Leiste" },
}
-- Alle Plätze, auf denen ein alter Rang liegen kann. Die neueren Leisten 6 bis 8
-- liegen auf 145 bis 180 (121 bis 144 sind Sonderleisten, z. B. beim Reiten).
local ALLE_PLAETZE = 180
-- Nur für die Anzeige im Chat; neue Zauber kommen trotzdem nur auf die Leisten oben
local WEITERE_LEISTEN = {
	{ von = 13, bis = 24, name = "Hauptleiste Seite 2" },
	{ von = 145, bis = 156, name = "Leiste 6" },
	{ von = 157, bis = 168, name = "Leiste 7" },
	{ von = 169, bis = 180, name = "Leiste 8" },
}

local function Print(m)
	DEFAULT_CHAT_FRAME:AddMessage("|cff7fd4ffSpellRankUp:|r " .. m)
end

local function Geheim(v)
	return issecretvalue and issecretvalue(v) or false
end

-- Haltungs- und Gestaltleisten: Krieger (Haltungen), Druide (Gestalten),
-- Schurke (Verstohlenheit) sehen in dieser Haltung statt 1 bis 12 eine eigene Hauptleiste.
local HALTUNGS_LEISTEN = {
	{ von = 73, bis = 84, name = "Hauptleiste (Haltung/Gestalt 1)" },
	{ von = 85, bis = 96, name = "Hauptleiste (Haltung/Gestalt 2)" },
	{ von = 97, bis = 108, name = "Hauptleiste (Haltung/Gestalt 3)" },
	{ von = 109, bis = 120, name = "Hauptleiste (Haltung/Gestalt 4)" },
}

-- Welche Plätze zeigt die Hauptleiste gerade? (1 bis 12, oder die Haltungsleiste)
local function SichtbareHauptleiste()
	local seite = GetActionBarPage and GetActionBarPage() or 1
	local bonus = GetBonusBarOffset and GetBonusBarOffset() or 0
	if seite == 1 and bonus and bonus > 0 and HALTUNGS_LEISTEN[bonus] then
		return HALTUNGS_LEISTEN[bonus].von, HALTUNGS_LEISTEN[bonus].bis
	end
	if seite and seite > 1 then
		return (seite - 1) * 12 + 1, seite * 12
	end
	return 1, 12
end

local function PlatzName(slot)
	for _, l in ipairs(LEISTEN) do
		if slot >= l.von and slot <= l.bis then return l.name .. ", Platz " .. (slot - l.von + 1) end
	end
	for _, l in ipairs(WEITERE_LEISTEN) do
		if slot >= l.von and slot <= l.bis then return l.name .. ", Platz " .. (slot - l.von + 1) end
	end
	for _, l in ipairs(HALTUNGS_LEISTEN) do
		if slot >= l.von and slot <= l.bis then return l.name .. ", Platz " .. (slot - l.von + 1) end
	end
	return "Platz " .. slot
end

local function SpellName(id)
	local n
	if C_Spell and C_Spell.GetSpellName then n = C_Spell.GetSpellName(id)
	elseif GetSpellInfo then n = GetSpellInfo(id) end
	if Geheim(n) then return nil end
	return n
end

-- Ein Zauber, zwei Namen: im deutschen Client heißt Rang 1 von "Göttliche Pein" (Smite)
-- "Heilige Pein". Über den Namen allein wären das zwei Zauber. Hier stehen alle Ränge
-- solcher Zauber; weitere einfach als neue Zeile ergänzen.
local GLEICHE = {
	{ 585, 591, 598, 984, 1004, 6060, 10933, 10934 }, -- Heilige Pein / Göttliche Pein
}
local gruppe = {}
for i, ids in ipairs(GLEICHE) do
	for _, id in ipairs(ids) do gruppe[id] = "gruppe" .. i end
end
-- woran Ränge desselben Zaubers erkannt werden: die Gruppe oben, sonst der Name
local function Schluessel(id)
	return gruppe[id] or SpellName(id)
end

-- Rangnummer aus "Rang 3" / "Rank 3", 0 wenn der Zauber keine Ränge hat
local function Rang(id)
	local sub
	if C_Spell and C_Spell.GetSpellSubtext then sub = C_Spell.GetSpellSubtext(id)
	elseif GetSpellSubtext then sub = GetSpellSubtext(id) end
	if type(sub) ~= "string" or Geheim(sub) then return 0 end
	return tonumber(sub:match("(%d+)")) or 0
end

local function Passiv(id)
	if C_Spell and C_Spell.IsSpellPassive then return C_Spell.IsSpellPassive(id) end
	if IsPassiveSpell then return IsPassiveSpell(id) end
	return false
end

-- bester bekannter Rang je Zauber (siehe Schluessel), aus dem Zauberbuch
local function Zauberbuch()
	local buch = {}
	local function Nehmen(id)
		if not id or Geheim(id) then return end
		local name = Schluessel(id)
		if not name then return end
		local r = Rang(id)
		local alt = buch[name]
		if not alt or r > alt.rang or (r == alt.rang and id > alt.id) then
			buch[name] = { id = id, rang = r }
		end
	end
	if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and Enum and Enum.SpellBookSpellBank then
		for l = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local info = C_SpellBook.GetSpellBookSkillLineInfo(l)
			if info and not info.offSpecID then
				for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
					local ok, it = pcall(C_SpellBook.GetSpellBookItemInfo, i, Enum.SpellBookSpellBank.Player)
					if ok and it and it.spellID and not it.isPassive then Nehmen(it.spellID) end
				end
			end
		end
	elseif GetNumSpellTabs then
		for t = 1, GetNumSpellTabs() do
			local _, _, off, num = GetSpellTabInfo(t)
			for i = off + 1, off + num do
				local _, id = GetSpellBookItemInfo(i, "spell")
				if id and not (IsPassiveSpell and IsPassiveSpell(i, "spell")) then Nehmen(id) end
			end
		end
	end
	return buch
end

local function SlotZauber(slot)
	local ok, typ, id = pcall(GetActionInfo, slot)
	if ok and typ == "spell" and id and not Geheim(id) then return id end
end

local function Setzen(slot, id)
	ClearCursor()
	if C_Spell and C_Spell.PickupSpell then C_Spell.PickupSpell(id) else PickupSpell(id) end
	PlaceAction(slot)
	ClearCursor() -- was vorher auf dem Platz lag, landet am Mauszeiger: weg damit
end

local function FreierPlatz()
	-- zuerst die Hauptleiste, die du gerade siehst (beim Krieger die der aktuellen Haltung)
	local von, bis = SichtbareHauptleiste()
	for slot = von, bis do
		if not HasAction(slot) then return slot end
	end
	for _, l in ipairs(LEISTEN) do
		if l.von ~= 1 then
			for slot = l.von, l.bis do
				if not HasAction(slot) then return slot end
			end
		end
	end
end

local function LiegtSchon(schluessel)
	for slot = 1, ALLE_PLAETZE do
		local id = SlotZauber(slot)
		if id and Schluessel(id) == schluessel then return slot end
	end
end

---------------------------------------------------------------------------
-- die eigentliche Arbeit
---------------------------------------------------------------------------
local function Aufwerten(buch)
	for slot = 1, ALLE_PLAETZE do
		local id = SlotZauber(slot)
		if id then
			local name = SpellName(id)
			local best = name and buch[Schluessel(id)]
			local r = Rang(id)
			-- nur Zauber mit Rängen, und nur nach oben
			if best and best.id ~= id and best.rang > 0 and best.rang > r then
				Setzen(slot, best.id)
				Print(("%s: Rang %d statt Rang %d (%s)"):format(SpellName(best.id) or name, best.rang, r, PlatzName(slot)))
			end
		end
	end
end

local function NeueEinsetzen(buch)
	local liste = neuGelernt
	neuGelernt = {}
	for _, id in ipairs(liste) do
		local name = SpellName(id)
		if name and not Passiv(id) and not LiegtSchon(Schluessel(id)) then
			local slot = FreierPlatz()
			if slot then
				local best = buch[Schluessel(id)]
				Setzen(slot, best and best.id or id)
				Print(("%s neu auf %s gelegt."):format(name, PlatzName(slot)))
			else
				Print(name .. ": kein freier Platz in den Aktionsleisten.")
			end
		end
	end
end

local function Lauf()
	geplant = false
	if not db then return end
	if InCombatLockdown() then nachKampf = true return end
	nachKampf = false
	local ok, fehler = pcall(function()
		local buch = Zauberbuch()
		if db.aufwerten then Aufwerten(buch) end
		if db.neue then NeueEinsetzen(buch) else neuGelernt = {} end
	end)
	if not ok then Print("Fehler: " .. tostring(fehler)) end
end

-- kurz warten, bis das Zauberbuch nach dem Lernen fertig aktualisiert ist
local function Planen()
	if geplant then return end
	geplant = true
	C_Timer.After(1, Lauf)
end

---------------------------------------------------------------------------
-- Ereignisse und Befehle
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, a1)
	if event == "PLAYER_LOGIN" then
		SpellRankUpDB = SpellRankUpDB or {}
		db = SpellRankUpDB
		if db.aufwerten == nil then db.aufwerten = true end
		if db.neue == nil then db.neue = true end
		self:RegisterEvent("SPELLS_CHANGED")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		pcall(self.RegisterEvent, self, "LEARNED_SPELL_IN_TAB")
		pcall(self.RegisterEvent, self, "LEARNED_SPELL_IN_SKILL_LINE")
		C_Timer.After(5, Lauf)
	elseif event == "LEARNED_SPELL_IN_TAB" or event == "LEARNED_SPELL_IN_SKILL_LINE" then
		if a1 and not Geheim(a1) then neuGelernt[#neuGelernt + 1] = a1 end
		Planen()
	elseif event == "SPELLS_CHANGED" then
		Planen()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if nachKampf then Planen() end
	end
end)

SLASH_SPELLRANKUP1 = "/sru"
SLASH_SPELLRANKUP2 = "/spellrankup"
SlashCmdList.SPELLRANKUP = function(msg)
	if not db then return end
	local befehl = ((msg or ""):match("^%s*(%S*)") or ""):lower()
	if befehl == "jetzt" then
		Lauf()
		Print("Leisten geprüft.")
	elseif befehl == "umziehen" then
		-- Zauber von der versteckten Hauptleiste (1 bis 12) auf die sichtbare holen,
		-- z. B. beim Krieger in Kampfhaltung
		if InCombatLockdown() then Print("Nicht im Kampf.") return end
		local von, bis = SichtbareHauptleiste()
		if von == 1 then Print("Deine Hauptleiste zeigt schon die Plätze 1 bis 12, nichts zu tun.") return end
		local n = 0
		for slot = 1, 12 do
			local id = SlotZauber(slot)
			if id then
				local name = Schluessel(id)
				local schon = false
				for s2 = von, bis do
					local id2 = SlotZauber(s2)
					if id2 and Schluessel(id2) == name then schon = true break end
				end
				if not schon then
					local frei
					for s2 = von, bis do
						if not HasAction(s2) then frei = s2 break end
					end
					if not frei then Print("Die sichtbare Hauptleiste ist voll.") break end
					Setzen(frei, id)
					n = n + 1
				end
			end
		end
		Print(n .. " Zauber auf die sichtbare Hauptleiste geholt.")
	elseif befehl == "wo" then
		-- Test: wo liegt ein Zauber? /sru wo Heiliges Licht
		local suche = (msg or ""):match("^%s*%S+%s+(.-)%s*$")
		if not suche or suche == "" then Print("So geht's: /sru wo <Zaubername>") return end
		suche = suche:lower()
		local n = 0
		for slot = 1, ALLE_PLAETZE do
			local typ, id = GetActionInfo(slot)
			if typ then
				local name = typ == "spell" and id and SpellName(id) or nil
				if name and name:lower():find(suche, 1, true) then
					n = n + 1
					Print(("%s Rang %d: %s (Platz %d)"):format(name, Rang(id), PlatzName(slot), slot))
				end
			end
		end
		if n == 0 then Print("Nicht gefunden. Liegt er vielleicht in einem Makro?") end
	elseif befehl == "neue" then
		db.neue = not db.neue
		Print("Neue Zauber auf freie Plätze legen: " .. (db.neue and "an" or "aus"))
	elseif befehl == "raenge" or befehl == "ränge" then
		db.aufwerten = not db.aufwerten
		Print("Alte Ränge ersetzen: " .. (db.aufwerten and "an" or "aus"))
	else
		Print("Befehle:")
		print("  /sru jetzt   Leisten sofort prüfen")
		print("  /sru wo <Zaubername>   zeigt, wo ein Zauber in den Leisten liegt")
		print("  /sru umziehen   holt Zauber von der versteckten Hauptleiste auf die sichtbare (Krieger, Druide)")
		print("  /sru raenge   alte Ränge ersetzen an/aus (jetzt: " .. (db.aufwerten and "an" or "aus") .. ")")
		print("  /sru neue   neue Zauber auf freie Plätze an/aus (jetzt: " .. (db.neue and "an" or "aus") .. ")")
	end
end

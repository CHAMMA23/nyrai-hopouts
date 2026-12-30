-- Preserve magazine contents across hotbar/native weapon switches. Reloads are
-- still performed by GTA; holstering must never act as an instant reload.
local function readMagazine(state, ped, weapon)
    local ok, clip = GetAmmoInClip(ped, weapon)
    if ok then
        state.magazines[weapon] = clip
    end
end

local function restoreMagazine(state, ped, weapon)
    local clip = state.magazines[weapon]
    if clip ~= nil then
        local total = GetAmmoInPedWeapon(ped, weapon)
        SetAmmoInClip(ped, weapon, math.min(clip, total))
        SetPedAmmo(ped, weapon, total)
    end
end

function MaintainMatchAmmo(state)
    local ped, weapon = cache.ped, GetSelectedPedWeapon(cache.ped)
    if state.magazinePed ~= ped then
        state.magazinePed, state.magazineWeapon, state.magazines = ped, nil, {}
        state.pendingMagazine = nil
    end
    if state.magazineWeapon ~= weapon then
        restoreMagazine(state, ped, weapon)
        state.magazineWeapon = weapon
    end
    if state.pendingMagazine and state.pendingMagazine.weapon == weapon then
        local ok, clip = GetAmmoInClip(ped, weapon)
        if ok then
            -- Weapon draw can finish on the next frame. Reject its automatic
            -- refill without putting back a shot fired during that frame.
            local total = GetAmmoInPedWeapon(ped, weapon)
            SetAmmoInClip(ped, weapon, math.min(clip, state.pendingMagazine.clip, total))
            SetPedAmmo(ped, weapon, total)
            state.pendingMagazine = nil
        end
    end
    readMagazine(state, ped, weapon)
end

function SelectMatchWeapon(state, weapon)
    MaintainMatchAmmo(state)
    local clip = state.magazines[weapon]
    state.pendingMagazine = clip ~= nil and { weapon = weapon, clip = clip } or nil
    SetCurrentPedWeapon(cache.ped, weapon, true)
    restoreMagazine(state, cache.ped, weapon)
    state.magazineWeapon = weapon
end

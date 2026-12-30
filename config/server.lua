local config = {
    roundsToWin = 5,
    rankedWinCoins = 100, -- Each winning player in public Hopouts and Facechecks.
    randomWarWinCoins = 100, -- Each winning player; normal wars award ELO only.
    switchAfterRound = 5,
    countdownMsec = 5000,
    roundMsec = 300000,
    reconnectGraceMsec = 90000,
    abandonCooldownSeconds = 600,
    abandonExtraEloLoss = 25,
    surrenderVoteMsec = 30000,
    surrenderCooldownMsec = 120000,
    schedulerMsec = 100,
    journalMsec = 10000,
    maxTeamSize = 5,
    maxMatches = 100,
    vehicleModels = { 'issi7', 'kuruma', 'issi7' },
    availableMaps = {
        ['Little Seoul'] = true,
        ['Morningwood'] = true,
        ['Mirror Park'] = true,
        ['Sandy Shores'] = true,
        ['Southside'] = true,
        ['Paleto Bay'] = true,
        ['La Puerta'] = true,
        ['Industrial'] = true,
        ['Barrios'] = true,
        ['NVM X WALLS'] = true,
        ['NVM WALLS'] = true,
        ['Ice Stables'] = true,
        ['Rooftop'] = true,
    },
}

for name in pairs(require '@core.data.custom-arenas') do
    config.availableMaps[name] = true
end
return config

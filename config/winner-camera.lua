-- Readable Lumia configuration; interpreted by the NYRA-I camera adapter.
return {
    winnerPreviewOffsets = {0.0, 1.0, -1.0, 2.0, -2.0},
    winnerPreviewCamera = {
        shake = 0.15,
        dofStrength = 1.0,
        nearDofScale = 0.5,
        farDofPadding = 2.5,
        fitHalfWidth = 1.0,
        fitDistance = 1.4,
    },
    winnerPreviewCards = {
        worldWidth = 0.7,
        maxScreenHeight = 0.175,
    },
    winnerPreviewShots = {
        transitionMsec = 500,
        players = {
            {
                from = { angle = -24.0, distance = 2.6, height = 1.3, lookHeight = 1.1, pan = 0.15, cardHeight = 0.5, fov = 36.0 },
                to = { angle = -19.0, distance = 2.4, height = 1.3, lookHeight = 1.1, pan = 0.1, cardHeight = 0.5, fov = 36.0 },
            },
            {
                from = { angle = -8.0, distance = 2.55, height = 1.3, lookHeight = 1.1, pan = 0.1, cardHeight = 0.5, fov = 36.0 },
                to = { angle = -3.0, distance = 2.35, height = 1.3, lookHeight = 1.1, pan = 0.05, cardHeight = 0.5, fov = 36.0 },
            },
            {
                from = { angle = 5.0, distance = 2.6, height = 1.3, lookHeight = 1.1, pan = 0.0, cardHeight = 0.5, fov = 36.0 },
                to = { angle = 2.0, distance = 2.35, height = 1.3, lookHeight = 1.1, pan = 0.0, cardHeight = 0.5, fov = 36.0 },
            },
            {
                from = { angle = 19.0, distance = 2.55, height = 1.3, lookHeight = 1.1, pan = -0.1, cardHeight = 0.5, fov = 36.0 },
                to = { angle = 24.0, distance = 2.4, height = 1.3, lookHeight = 1.1, pan = -0.05, cardHeight = 0.5, fov = 36.0 },
            },
            {
                from = { angle = 14.0, distance = 3.0, height = 2.3, lookHeight = 1.0, pan = 0.0, cardHeight = 0.3, fov = 38.0 },
                to = { angle = 6.0, distance = 2.8, height = 2.1, lookHeight = 1.0, pan = 0.0, cardHeight = 0.3, fov = 38.0 },
            },
        },
        wide = {
            pullBackMsec = 800,
            from = { angle = 0.0, distance = 3.15, height = 1.15, lookHeight = 1.0, pan = 0.0, cardHeight = 0.2, fov = 40.0, fitRow = true },
            to = { angle = 0.0, distance = 3.0, height = 1.15, lookHeight = 1.0, pan = 0.0, cardHeight = 0.2, fov = 40.0, fitRow = true },
        },
    },
}

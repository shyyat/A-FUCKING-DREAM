-- ==========================================
-- BLIND MIRROR
-- ROYAL COURT + BLOODFANG FOREST
-- ==========================================

-- BLOODFANG ENEMY MODULES
local Bandit = require("src.bandit")
local Duelist = require("src.duelist")

-- SETTINGS
local screenWidth = 960
local screenHeight = 540
local gravity = 1400

local groundY = 495
local forestGroundY = 457

-- Bloodfang Forest traversal obstacles. Both are solid platforms
-- with side contact for the existing wall-jump / extra-air-jump system.
local forestWall = {
    x = 400,
    y = 335,
    width = 54,
    height = 122
}

-- A second, taller wall appears in the expanded half of the forest.
local secondForestWall = {
    x = 0, -- positioned from world width when the forest loads
    y = 290,
    width = 66,
    height = 167
}

local forestWalls = {
    forestWall,
    secondForestWall
}

local wallTexture = nil
local wallTouchSide = nil
local wallJumpHintShown = false

local currentScene = "royal_court"

-- CAMERA
local camera = {
    x = 0,
    smoothness = 8,

    shakeX = 0,
    shakeY = 0,
    shakeTimer = 0,
    shakeDuration = 0,
    shakeStrength = 0
}

-- HIT STOP
local hitstopTimer = 0

-- PLAYER
local player = {
    x = 100,
    y = 375,
    width = 30,
    height = 45,
    speed = 280,
    jumpForce = -520,
    velocityY = 0,
    grounded = false,
    facing = 1,

    wallJumpPush = 0,
    wallJumpPushTimer = 0,
    extraAirJumpAvailable = false
}

-- BACKGROUNDS
local background
local backgroundScaleX
local backgroundScaleY

local forestBackground
local forestBackgroundEnd
local forestScale
local forestTileWidth
local forestEndTileWidth
local forestWorldWidth

-- Bloodfang is one continuous world made from two matching image sections.
-- Bloodfang1 is the first section; Bloodfang2 contains the cave at its end.
local forestBackgroundPath = "assets/background/Bloodfang1.png"
local forestBackgroundEndPath = "assets/background/Bloodfang2.jpg"

-- The cave is painted into Bloodfang2.jpg, so no separate cave sprite is needed.
-- Ratios are relative to the second image and keep the trigger aligned if
-- the source image dimensions change while retaining the same composition.
local CAVE_TRIGGER_START_RATIO = 0.915
local CAVE_TRIGGER_END_RATIO = 0.995
local CAVE_TRIGGER_HEIGHT = 170

local caveTrigger = {
    enabled = false,
    x = 0,
    y = 0,
    width = 0,
    height = CAVE_TRIGGER_HEIGHT
}
-- FIRST HILL DUNGEON: two connected visual areas.
local dungeonBackgroundPaths = {
    "assets/background/Hill dungeon 1.png",
    "assets/background/Hill dungeon 2.png",
    "assets/background/Hill dungeon 3.png"
}
local dungeonBackgrounds = {}
local currentDungeonArea = 1
local hillDungeonGroundY = 412

-- First Hill Dungeon exploration: one chest in each connected area.
-- Coordinates are screen-world coordinates for each 960px dungeon room.
-- Adjust only the x values if the background composition places them badly.
local dungeonChests = {
    {
        id = "entrance_hall_chest",
        area = 1,
        x = 690,
        groundY = hillDungeonGroundY,
        width = 108,
        height = 70,
        opened = false,
        reward = { material = "Ancient Shard", amount = 2 }
    },
    {
        id = "lower_passage_chest",
        area = 2,
        x = 610,
        groundY = hillDungeonGroundY,
        width = 108,
        height = 70,
        opened = false,
        reward = { material = "Iron Fragment", amount = 2 }
    }
}
local nearbyDungeonChest = nil

-- HILL DUNGEON SKELETONS: ordinary enemies only for this pass.
-- Each room gets two 50-HP sword skeletons. The stationary giant is planned later.
local function makeDungeonSkeleton(area, x)
    return {
        area = area,
        x = x,
        groundY = hillDungeonGroundY,
        hp = 50,
        maxHp = 50,
        width = 50,
        height = 72,
        walkSpeed = 43,
        runSpeed = 76,
        attackRange = 62,
        attackCooldown = 0.55,
        attackHit = false,
        attackTimer = 0,
        hurtTimer = 0,
        alive = true,
        facing = -1,
        state = "idle",
        stateTimer = 0,
        animFrame = 1,
        animTimer = 0
    }
end

local dungeonSkeletons = {
    makeDungeonSkeleton(1, 360),
    makeDungeonSkeleton(1, 520),
    makeDungeonSkeleton(2, 330),
    makeDungeonSkeleton(2, 690)
}

local dungeonSkeletonAnimations = {
    idle = {},
    walk = {},
    run = {},
    attack = {},
    hurt = {},
    death = {}
}
local skeletonAnimationSpeeds = {
    idle = 0.45,
    walk = 0.15,
    run = 0.085,
    attack = 0.105,
    hurt = 0.13,
    death = 0.24
}

-- SKELETON GIANT: a stationary boss partly buried in the floor of Area 3.
-- It reuses the skeleton art at a larger scale; no extra sprite sheet is needed.
local dungeonBoss = {
    area = 3,
    x = 720,
    groundY = hillDungeonGroundY,
    width = 142,
    height = 190,
    hp = 150,
    maxHp = 150,
    alive = true,
    isDungeonBoss = true,
    facing = -1,
    state = "idle",
    stateTimer = 0,
    animFrame = 1,
    animTimer = 0,
    hurtTimer = 0,
    cooldown = 2.0,
    attackKind = nil,
    attackPhase = nil,
    attackResolved = false,
    shockwaves = {}
}
local DUNGEON_BOSS_THRUST_DAMAGE = 14
local DUNGEON_BOSS_SHOCKWAVE_DAMAGE = 9
local chestDialogue = {
    active = false,
    phase = "choice",
    chest = nil,
    selectedChoice = 1,
    timer = 0,
    message = "",
    visibleCharacters = 0,
    typeAccumulator = 0
}
local DUNGEON_CHEST_INTERACTION_RANGE = 92
local dungeonAreaNames = {
    [1] = "ENTRANCE HALL",
    [2] = "LOWER PASSAGE",
    [3] = "GIANT'S CHAMBER"
}

-- Non-blocking fade used when entering the cave and moving between areas.
local sceneFade = {
    active = false,
    phase = "out",
    alpha = 0,
    target = nil,
    targetArea = nil,
    sourceArea = nil,
    speed = 2.2
}

-- FOREST ENEMIES
local bandits = {}
local duelist = nil
local resetForestEnemies

-- Existing Bloodfang bandit art is reused for all ordinary enemies.
local banditSpritePath =
    "Assets/enemy/bandit/bandit_spritesheet.png"

-- The separate, stronger end-of-level opponent keeps its own spritesheet.
local duelistSpritePath =
    "Assets/enemy/duelist/duelist_spritesheet.png"

local wallTexturePath =
    "Assets/environment/bloodfang/stone_wall.png"

-- Three weak encounters spread across the two background tiles.
local banditSpawnLayout = {
    { spawn = 0.37, min = 0.32, max = 0.43 },
    { spawn = 0.54, min = 0.48, max = 0.59 },
    { spawn = 0.72, min = 0.68, max = 0.75 }
}

-- PLAYER COMBAT
local playerMaxHealth = 100
local playerHealth = playerMaxHealth
local playerInvulnerabilityTimer = 0
local playerDead = false

-- HEALING FLASK
-- Keep flask state and helpers on one table. This avoids adding many more
-- top-level locals to main.lua, which would exceed Lua's 200-local chunk limit.
local healingFlask = {
    charges = 0,
    maxCharges = 3,
    healAmount = 45,
    drop = nil,
    dropCreated = false,
    unlocked = false,
    pickupRange = 68
}

-- STAMINA: only attacks and jumps consume it. Walking/running are free.
local playerMaxStamina = 100
local playerStamina = playerMaxStamina
local staminaRegenRate = 38
local staminaRegenDelay = 0.65
local staminaRegenTimer = 0
local staminaWarningCooldown = 0
local jumpStaminaCost = 12

local attackStaminaCosts = {
    base_combo = 18,
    heavy_thrust = 28,
    plunging_attack = 24
}

-- KING
local king = {
    x = 825,
    interactionRange = 95
}

local kingPortrait
local playerDialoguePortrait

-- DOOR
local door = {
    x = 130,
    interactionRange = 65
}

-- DESTINATIONS
local destinations = {
    "Bloodfang Forest"
}

local selectedDestination = 1
local destinationSelectionOpen = false

-- UI
local interactionIcon

-- INTERACTION
local canInteract = false
local canInteractDoor = false
local kingDialogueOpen = false
local dialogueIndex = 1

-- PLAYER NAME
local playerName = ""
local nameInputActive = false
local nameInputText = ""

-- INVENTORY
local inventory = {
    items = {},
    materials = {}
}

-- Inventory UI. Opening it pauses normal gameplay until it is closed.
local inventoryOpen = false
local inventoryCategories = {
    "Equipment",
    "Items",
    "Materials",
    "Key Items"
}
local selectedInventoryCategory = 2
local selectedInventoryItem = 1

-- HUD / inventory artwork.
local hudHealthStaminaArt
local inventoryPanelArt
local chestClosedIllustration
local chestOpenIllustration
local chestWorldClosed
local chestWorldOpen

-- NOTIFICATIONS
local itemNotification = ""
local notificationHeading = "NOTICE"
local notificationTimer = 0
local notificationDuration = 3

-- DIALOGUE
local speakerName = "THE KING"

local kingDialogue = {
    "Oh... the messenger of Yoirith... forgive me.. what was your name again?"
}

-- DIALOGUE TEXT ANIMATION
-- Pressing E/SPACE while a line is revealing completes it; pressing
-- again advances to the next line.
local dialogueVisibleCharacters = 0
local dialogueTypeAccumulator = 0
local dialogueLineIntro = 0
local DIALOGUE_CHARACTERS_PER_SECOND = 48

local function countDialogueCharacters(value)
    local count = 0
    for index = 1, #value do
        local byte = value:byte(index)
        if byte < 128 or byte >= 192 then
            count = count + 1
        end
    end
    return count
end

local function dialoguePrefix(value, characterCount)
    if characterCount <= 0 then
        return ""
    end

    local count = 0
    local lastByte = 0

    for index = 1, #value do
        local byte = value:byte(index)
        if byte < 128 or byte >= 192 then
            count = count + 1
            if count > characterCount then
                break
            end
        end
        lastByte = index
    end

    return value:sub(1, lastByte)
end

local function resetDialogueTextAnimation()
    dialogueVisibleCharacters = 0
    dialogueTypeAccumulator = 0
    dialogueLineIntro = 0
end

local function updateDialogueTextAnimation(dt)
    if not kingDialogueOpen or nameInputActive then
        return
    end

    local line = kingDialogue[dialogueIndex] or ""
    local totalCharacters = countDialogueCharacters(line)

    dialogueLineIntro = math.min(1, dialogueLineIntro + dt * 8)

    if dialogueVisibleCharacters < totalCharacters then
        dialogueTypeAccumulator = dialogueTypeAccumulator
            + dt * DIALOGUE_CHARACTERS_PER_SECOND
        dialogueVisibleCharacters = math.min(
            totalCharacters,
            math.floor(dialogueTypeAccumulator)
        )
    end
end

-- FONTS
local dialogueFont
local speakerFont
local promptFont
local notificationTitleFont
local notificationTextFont
local hudValueFont
local hudHintFont

-- ==========================================
-- NORMAL ANIMATIONS
-- ==========================================

local animations = {
    idle = {},
    run = {},
    jump = {}
}

-- Visible (non-transparent) bounds for each normal animation frame.
local normalFrameBounds = {
    idle = {},
    run = {},
    jump = {}
}

local animationSpeed = {
    idle = 0.13,
    run = 0.065,
    jump = 0.075
}

local currentAnimation = "idle"
local frame = 1
local animationTimer = 0

-- ==========================================
-- ATTACK SPRITESHEETS
-- ==========================================

-- All three attack sheets are horizontal strips.
-- The loader divides each sheet into its configured number of frames.

local attackAnimations = {
    base_combo = {
        image = nil,
        quads = {},
        frameCount = 9,
        frameWidth = 2047 / 9,
        frameHeight = 96,
        frameSpeed = 0.055
    },

    heavy_thrust = {
        image = nil,
        quads = {},
        frameCount = 8,
        frameWidth = 256,
        frameHeight = 108,
        frameSpeed = 0.075
    },

    plunging_attack = {
        image = nil,
        quads = {},
        frameCount = 8,
        frameWidth = 256,
        frameHeight = 108,
        frameSpeed = 0.04
    }
}

local attackState = {
    name = nil,
    frame = 1,
    timer = 0,
    facing = 1,

    hasHit = false,
    hitbox = nil,

    impactTriggered = false,
    recoveryTimer = 0
}

-- Attack hitbox definitions.
-- Enemy collision can use these later.
local attackDefinitions = {
    base_combo = {
        damage = 12,
        activeFirst = 3,
        activeLast = 8,
        reach = 58,
        height = 42
    },

    heavy_thrust = {
        damage = 25,
        activeFirst = 5,
        activeLast = 6,
        reach = 105,
        height = 34
    },

    plunging_attack = {
        damage = 22,
        activeFirst = 5,
        activeLast = 6,
        reach = 62,
        height = 48
    }
}

-- ==========================================
-- CAMERA SHAKE
-- ==========================================

local function triggerCameraShake(strength, duration)
    camera.shakeStrength = strength
    camera.shakeDuration = duration
    camera.shakeTimer = duration
end

local function updateCameraShake(dt)
    if camera.shakeTimer > 0 then
        camera.shakeTimer = math.max(0, camera.shakeTimer - dt)

        local fade = camera.shakeTimer /
            math.max(camera.shakeDuration, 0.001)

        local strength = camera.shakeStrength * fade

        camera.shakeX =
            love.math.random(-100, 100) / 100 * strength

        camera.shakeY =
            love.math.random(-100, 100) / 100 * strength
    else
        camera.shakeX = 0
        camera.shakeY = 0
    end
end

local function triggerAttackImpact(attackName)
    if attackName == "base_combo" then
        triggerCameraShake(3, 0.10)
        hitstopTimer = 0.025
    elseif attackName == "heavy_thrust" then
        triggerCameraShake(7, 0.15)
        hitstopTimer = 0.045
    elseif attackName == "plunging_attack" then
        triggerCameraShake(6, 0.14)
        hitstopTimer = 0.04
    end
end

-- ==========================================
-- NOTIFICATION SYSTEM
-- ==========================================

local function showNotification(heading, message, duration)
    notificationHeading = heading
    itemNotification = message

    notificationDuration = duration or 3
    notificationTimer = notificationDuration
end

-- ==========================================
-- HEALING FLASK
-- ==========================================

function healingFlask.createDrop(enemy)
    if healingFlask.dropCreated or not enemy then
        return false
    end

    healingFlask.dropCreated = true
    healingFlask.drop = {
        x = (tonumber(enemy.x) or 0) + (tonumber(enemy.width) or 0) / 2,
        groundY = tonumber(enemy.groundY) or forestGroundY,
        bobTimer = 0
    }

    showNotification("ITEM DROPPED", "Healing Flask", 3)
    return true
end

function healingFlask.isPlayerNearDrop()
    if currentScene ~= "bloodfang_forest"
    or not healingFlask.drop
    or not player.grounded then
        return false
    end

    local playerCenter = player.x + player.width / 2
    local playerFeet = player.y + player.height
    local horizontalDistance = math.abs(playerCenter - healingFlask.drop.x)
    local verticalDistance = math.abs(playerFeet - healingFlask.drop.groundY)

    return horizontalDistance <= healingFlask.pickupRange
        and verticalDistance <= 30
end

function healingFlask.tryPickup()
    if not healingFlask.isPlayerNearDrop() then
        return false
    end

    if healingFlask.charges >= healingFlask.maxCharges then
        showNotification("FLASKS FULL", "You cannot carry more", 1.6)
        return true
    end

    healingFlask.charges = math.min(
        healingFlask.maxCharges,
        healingFlask.charges + 1
    )
    healingFlask.unlocked = true
    healingFlask.drop = nil

    showNotification(
        "ITEM ACQUIRED",
        "Healing Flask  x" .. tostring(healingFlask.charges),
        2.5
    )
    return true
end

function healingFlask.use()
    if not healingFlask.unlocked or healingFlask.charges <= 0 then
        return false
    end

    if playerHealth >= playerMaxHealth then
        showNotification("HEALING FLASK", "Your health is already full", 1.5)
        return false
    end

    local restored = math.min(
        healingFlask.healAmount,
        playerMaxHealth - playerHealth
    )

    playerHealth = math.min(playerMaxHealth, playerHealth + healingFlask.healAmount)
    healingFlask.charges = math.max(0, healingFlask.charges - 1)

    showNotification(
        "HEALING FLASK",
        "Restored " .. tostring(restored) .. " HP",
        2
    )
    return true
end

function healingFlask.updateDrop(dt)
    if healingFlask.drop then
        healingFlask.drop.bobTimer = healingFlask.drop.bobTimer + dt
    end
end

function healingFlask.drawDrop()
    if currentScene ~= "bloodfang_forest" or not healingFlask.drop then
        return
    end

    local drop = healingFlask.drop
    local bob = math.sin(drop.bobTimer * 3.2) * 3
    local x = drop.x
    local y = drop.groundY - 25 + bob

    -- A small pool of muted light gives the dropped item a readable silhouette.
    love.graphics.setColor(0.68, 0.56, 0.34, 0.13)
    love.graphics.ellipse("fill", x, drop.groundY - 3, 20, 5)
    love.graphics.setColor(0.72, 0.61, 0.40, 0.18)
    love.graphics.ellipse("fill", x, y - 3, 15, 20)

    -- Bottle body, neck and cork are drawn procedurally so no extra asset is needed.
    love.graphics.setColor(0.12, 0.17, 0.17, 1)
    love.graphics.polygon("fill",
        x - 4, y - 15,
        x + 4, y - 15,
        x + 4, y - 10,
        x + 8, y - 6,
        x + 8, y + 7,
        x + 5, y + 11,
        x - 5, y + 11,
        x - 8, y + 7,
        x - 8, y - 6,
        x - 4, y - 10
    )
    love.graphics.setColor(0.68, 0.55, 0.31, 1)
    love.graphics.rectangle("fill", x - 3, y - 21, 6, 7, 1, 1)
    love.graphics.setColor(0.43, 0.31, 0.20, 1)
    love.graphics.rectangle("fill", x - 4, y - 24, 8, 4, 1, 1)

    love.graphics.setColor(0.69, 0.56, 0.31, 0.95)
    love.graphics.polygon("fill",
        x - 6, y + 2,
        x + 6, y + 2,
        x + 6, y + 7,
        x + 4, y + 9,
        x - 4, y + 9,
        x - 6, y + 7
    )
    love.graphics.setColor(0.78, 0.76, 0.66, 0.95)
    love.graphics.setLineWidth(1.5)
    love.graphics.polygon("line",
        x - 4, y - 15,
        x + 4, y - 15,
        x + 4, y - 10,
        x + 8, y - 6,
        x + 8, y + 7,
        x + 5, y + 11,
        x - 5, y + 11,
        x - 8, y + 7,
        x - 8, y - 6,
        x - 4, y - 10
    )
    love.graphics.setLineWidth(1)

    if healingFlask.isPlayerNearDrop() then
        local prompt = healingFlask.charges >= healingFlask.maxCharges
            and "FLASKS FULL"
            or "E  PICK UP FLASK"
        love.graphics.setFont(promptFont)
        local promptWidth = promptFont:getWidth(prompt) + 18
        love.graphics.setColor(0.025, 0.029, 0.033, 0.88)
        love.graphics.rectangle(
            "fill",
            x - promptWidth / 2,
            y - 54,
            promptWidth,
            22,
            3,
            3
        )
        love.graphics.setColor(0.86, 0.79, 0.64, 1)
        love.graphics.printf(prompt, x - promptWidth / 2, y - 51, promptWidth, "center")
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function healingFlask.drawIcon(x, y)
    love.graphics.setColor(0.13, 0.18, 0.18, 1)
    love.graphics.rectangle("fill", x + 5, y + 9, 13, 16, 4, 4)
    love.graphics.rectangle("fill", x + 8, y + 3, 7, 8, 1, 1)
    love.graphics.setColor(0.68, 0.55, 0.31, 1)
    love.graphics.rectangle("fill", x + 7, y, 9, 4, 1, 1)
    love.graphics.rectangle("fill", x + 7, y + 17, 9, 6, 2, 2)
    love.graphics.setColor(0.78, 0.76, 0.66, 0.95)
    love.graphics.rectangle("line", x + 5, y + 9, 13, 16, 4, 4)
    love.graphics.setColor(1, 1, 1, 1)
end

function healingFlask.drawHUD()
    if not healingFlask.unlocked then
        return
    end

    local x = 16
    local y = hudHealthStaminaArt and 110 or 153
    local width = 150
    local height = 34

    love.graphics.setColor(0.025, 0.032, 0.041, 0.90)
    love.graphics.rectangle("fill", x, y, width, height, 3, 3)
    love.graphics.setColor(0.31, 0.34, 0.37, 0.95)
    love.graphics.rectangle("line", x, y, width, height, 3, 3)

    healingFlask.drawIcon(x + 7, y + 4)

    love.graphics.setFont(hudHintFont)
    love.graphics.setColor(0.81, 0.80, 0.75, 1)
    love.graphics.print("HEALING FLASK", x + 31, y + 5)
    love.graphics.setColor(0.88, 0.78, 0.55, 1)
    love.graphics.printf(
        "x" .. tostring(healingFlask.charges),
        x + 108,
        y + 5,
        32,
        "right"
    )
    love.graphics.setFont(promptFont)
    love.graphics.setColor(0.58, 0.61, 0.61, 1)
    love.graphics.print("F  USE", x + 32, y + 18)
    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- INVENTORY
-- ==========================================

local function addItem(itemName)
    table.insert(inventory.items, itemName)

    showNotification(
        "ITEM ACQUIRED",
        itemName,
        3
    )
end

local function hasItem(itemName)
    for _, item in ipairs(inventory.items) do
        if item == itemName then
            return true
        end
    end

    return false
end

local function addMaterial(materialName, amount)
    amount = math.max(0, math.floor(tonumber(amount) or 0))
    if amount <= 0 then
        return
    end

    inventory.materials[materialName] =
        (tonumber(inventory.materials[materialName]) or 0) + amount
end


-- Inventory descriptions are kept separate from the stored item names so
-- existing quest and chest reward code can continue using addItem/addMaterial.
local inventoryItemInfo = {
    ["Letter"] = {
        category = "Key Items",
        description = "A letter entrusted to you by the King. Deliver it to the neighbouring King."
    },
    ["Healing Flask"] = {
        category = "Items",
        description = "A flask dropped by the Bloodfang Duelist. Restores up to 45 HP when used."
    }
}

local inventoryMaterialInfo = {
    ["Ancient Shard"] = "A fragment recovered from the depths of Hill Dungeon. Kept for future upgrades.",
    ["Iron Fragment"] = "A piece of old iron found in the lower passage. Kept for future upgrades."
}

local function getInventoryEntries()
    local category = inventoryCategories[selectedInventoryCategory]
    local entries = {}

    if category == "Materials" then
        local materialNames = {}
        for name, amount in pairs(inventory.materials) do
            if (tonumber(amount) or 0) > 0 then
                materialNames[#materialNames + 1] = tostring(name)
            end
        end
        table.sort(materialNames)

        for _, name in ipairs(materialNames) do
            entries[#entries + 1] = {
                name = name,
                amount = tonumber(inventory.materials[name]) or 0,
                kind = "MATERIAL",
                description = inventoryMaterialInfo[name]
                    or "A material collected during your journey."
            }
        end

    elseif category == "Items" or category == "Key Items" then
        for _, itemName in ipairs(inventory.items) do
            local info = inventoryItemInfo[itemName]
            local itemCategory = info and info.category or "Items"

            if itemCategory == category then
                entries[#entries + 1] = {
                    name = tostring(itemName),
                    kind = category == "Key Items" and "KEY ITEM" or "ITEM",
                    description = info and info.description
                        or "An item carried on your journey."
                }
            end
        end

        -- Healing Flasks form a stack rather than separate inventory entries.
        if category == "Items" and healingFlask.unlocked then
            entries[#entries + 1] = {
                name = "Healing Flask",
                amount = healingFlask.charges,
                kind = "CONSUMABLE",
                description = inventoryItemInfo["Healing Flask"].description
            }
        end
    end

    -- Equipment currently has no item data. Keep the category in place for
    -- the future equipment system rather than inventing equipped gear.
    return entries
end

local function moveInventorySelection(amount)
    local entries = getInventoryEntries()
    if #entries == 0 then
        selectedInventoryItem = 1
        return
    end

    selectedInventoryItem = math.max(
        1,
        math.min(#entries, selectedInventoryItem + amount)
    )
end

local function changeInventoryCategory(direction)
    selectedInventoryCategory = selectedInventoryCategory + direction

    if selectedInventoryCategory < 1 then
        selectedInventoryCategory = #inventoryCategories
    elseif selectedInventoryCategory > #inventoryCategories then
        selectedInventoryCategory = 1
    end

    selectedInventoryItem = 1
end

local function findNearbyDungeonChest()
    if currentScene ~= "hill_dungeon" or not player.grounded then
        return nil
    end

    local playerCenter = player.x + player.width / 2
    local nearest = nil
    local nearestDistance = DUNGEON_CHEST_INTERACTION_RANGE + 1

    for _, chest in ipairs(dungeonChests) do
        if chest.area == currentDungeonArea and not chest.opened then
            local distance = math.abs(playerCenter - chest.x)
            if distance <= DUNGEON_CHEST_INTERACTION_RANGE
            and distance < nearestDistance then
                nearest = chest
                nearestDistance = distance
            end
        end
    end

    return nearest
end

local function setChestDialoguePhase(phase, message)
    chestDialogue.phase = phase
    chestDialogue.message = message or ""
    chestDialogue.visibleCharacters = 0
    chestDialogue.typeAccumulator = 0
    chestDialogue.timer = 0
end

local function startChestDialogue(chest)
    if not chest or chest.opened then
        return
    end

    chestDialogue.active = true
    chestDialogue.chest = chest
    chestDialogue.selectedChoice = 1
    nearbyDungeonChest = nil
    player.facing = chest.x >= player.x + player.width / 2 and 1 or -1

    setChestDialoguePhase(
        "choice",
        "You approach a chest...\nIt seems strange."
    )
end

local function revealDungeonChestReward()
    local chest = chestDialogue.chest
    if not chest or chest.opened then
        return
    end

    chest.opened = true
    chest.rewardClaimed = true
    addMaterial(chest.reward.material, chest.reward.amount)

    local rewardText = chest.reward.material
    if chest.reward.amount and chest.reward.amount > 1 then
        rewardText = rewardText .. " ×" .. tostring(chest.reward.amount)
    end

    setChestDialoguePhase("found", "*You found " .. rewardText .. "*")
end

local function updateChestDialogue(dt)
    if not chestDialogue.active then
        return
    end

    if chestDialogue.phase == "opening" then
        chestDialogue.timer = chestDialogue.timer + dt
        if chestDialogue.timer >= 1.25 then
            revealDungeonChestReward()
        end
    end

    local totalCharacters = countDialogueCharacters(chestDialogue.message)
    if chestDialogue.visibleCharacters < totalCharacters then
        chestDialogue.typeAccumulator = chestDialogue.typeAccumulator + dt * 48
        chestDialogue.visibleCharacters = math.min(
            totalCharacters,
            math.floor(chestDialogue.typeAccumulator)
        )
    end
end

local function closeChestDialogue()
    chestDialogue.active = false
    chestDialogue.chest = nil
    chestDialogue.phase = "choice"
    chestDialogue.message = ""
    chestDialogue.visibleCharacters = 0
    chestDialogue.typeAccumulator = 0
    chestDialogue.timer = 0
end

local function handleChestDialogueInput(key)
    if not chestDialogue.active then
        return
    end

    if chestDialogue.phase == "choice" then
        if key == "up" or key == "w" then
            chestDialogue.selectedChoice = 1
        elseif key == "down" or key == "s" then
            chestDialogue.selectedChoice = 2
        elseif key == "e" or key == "return" or key == "kpenter" or key == "space" then
            if chestDialogue.selectedChoice == 1 then
                setChestDialoguePhase(
                    "opening",
                    "You slowly open a chest in search of something..."
                )
            else
                setChestDialoguePhase(
                    "leave",
                    "You decide to leave it alone."
                )
            end
        elseif key == "escape" then
            setChestDialoguePhase("leave", "You decide to leave it alone.")
        end
        return
    end

    -- The opening moment plays uninterrupted; the player cannot skip the reveal.
    if chestDialogue.phase == "opening" then
        return
    end

    if key == "e" or key == "return" or key == "kpenter" or key == "space" then
        local totalCharacters = countDialogueCharacters(chestDialogue.message)
        if chestDialogue.visibleCharacters < totalCharacters then
            chestDialogue.visibleCharacters = totalCharacters
            chestDialogue.typeAccumulator = totalCharacters
        else
            closeChestDialogue()
        end
    elseif key == "escape" then
        closeChestDialogue()
    end
end

-- ==========================================
-- NORMAL ANIMATIONS
-- ==========================================

local function getVisibleBounds(imageData, x, y, width, height)
    local minX = width
    local minY = height
    local maxX = -1
    local maxY = -1

    for py = y, y + height - 1 do
        for px = x, x + width - 1 do
            local _, _, _, alpha = imageData:getPixel(px, py)

            if alpha > 0.05 then
                local localX = px - x
                local localY = py - y

                minX = math.min(minX, localX)
                minY = math.min(minY, localY)
                maxX = math.max(maxX, localX)
                maxY = math.max(maxY, localY)
            end
        end
    end

    if maxX < minX or maxY < minY then
        return {
            x = 0,
            y = 0,
            width = width,
            height = height
        }
    end

    return {
        x = minX,
        y = minY,
        width = maxX - minX + 1,
        height = maxY - minY + 1
    }
end

local function loadFrames(folder, prefix, count, destination, boundsDestination)
    for i = 1, count do
        local path = string.format(
            "%s/%s_%02d.png",
            folder,
            prefix,
            i
        )

        destination[i] = love.graphics.newImage(path)
        destination[i]:setFilter("nearest", "nearest")

        local imageData = love.image.newImageData(path)

        boundsDestination[i] = getVisibleBounds(
            imageData,
            0,
            0,
            imageData:getWidth(),
            imageData:getHeight()
        )

    end
end

local function setAnimation(name)
    if currentAnimation ~= name then
        currentAnimation = name
        frame = 1
        animationTimer = 0
    end
end

-- ==========================================
-- ATTACK SPRITESHEET LOADER
-- ==========================================

local function loadAttackStrip(path, destination)
    destination.image = love.graphics.newImage(path)
    destination.image:setFilter("nearest", "nearest")

    local imageWidth = destination.image:getWidth()
    local imageHeight = destination.image:getHeight()

    local frameWidth = destination.frameWidth or 256
    local frameHeight = imageHeight

    destination.frameHeight = frameHeight
    destination.quads = {}
    destination.bounds = {}

    local imageData = love.image.newImageData(path)

    destination.frameCount = math.ceil(imageWidth / frameWidth)

    for i = 1, destination.frameCount do
        local frameX = math.floor((i - 1) * frameWidth)
        local frameEnd = math.floor(i * frameWidth)

        local actualFrameWidth = math.min(
            frameEnd - frameX,
            imageWidth - frameX
        )

        if actualFrameWidth > 0 then
            destination.quads[i] = love.graphics.newQuad(
                frameX,
                0,
                actualFrameWidth,
                frameHeight,
                imageWidth,
                imageHeight
            )

            destination.bounds[i] = getVisibleBounds(
                imageData,
                frameX,
                0,
                actualFrameWidth,
                frameHeight
            )
        end
    end

    destination.frameCount = #destination.quads
end

-- ==========================================
-- STAMINA
-- ==========================================

local function spendStamina(amount)
    amount = math.max(0, tonumber(amount) or 0)

    if playerStamina < amount then
        if staminaWarningCooldown <= 0 then
            showNotification("STAMINA", "Not enough stamina", 1.1)
            staminaWarningCooldown = 0.8
        end
        return false
    end

    playerStamina = math.max(0, playerStamina - amount)
    staminaRegenTimer = staminaRegenDelay
    return true
end

local function updateStamina(dt)
    staminaWarningCooldown = math.max(0, staminaWarningCooldown - dt)

    if staminaRegenTimer > 0 then
        staminaRegenTimer = math.max(0, staminaRegenTimer - dt)
    else
        playerStamina = math.min(
            playerMaxStamina,
            playerStamina + staminaRegenRate * dt
        )
    end
end

-- ==========================================
-- START ATTACK
-- ==========================================

local function startAttack(name)
    if attackState.name or attackState.recoveryTimer > 0 then
        return false
    end

    local definition = attackDefinitions[name]
    local animation = attackAnimations[name]

    if not definition
    or not animation
    or #animation.quads == 0 then
        return false
    end

    local staminaCost = attackStaminaCosts[name] or 0
    if not spendStamina(staminaCost) then
        return false
    end

    attackState.name = name
    attackState.frame = 1
    attackState.timer = 0
    attackState.facing = player.facing

    attackState.hasHit = false
    attackState.hitbox = nil
    attackState.impactTriggered = false

    return true
end

-- ==========================================
-- ATTACK HITBOX
-- ==========================================

local function updateAttackHitbox()
    attackState.hitbox = nil

    if not attackState.name then
        return
    end

    local definition = attackDefinitions[attackState.name]
    local activeFrame = attackState.frame

    -- IMPACT FRAME
    if activeFrame >= definition.activeFirst
    and activeFrame <= definition.activeLast
    and not attackState.impactTriggered then
        triggerAttackImpact(attackState.name)
        attackState.impactTriggered = true
    end

    -- ACTIVE HITBOX
    if activeFrame >= definition.activeFirst
    and activeFrame <= definition.activeLast
    and not attackState.hasHit then
        local hitboxX

        if attackState.facing == 1 then
            hitboxX = player.x + player.width
        else
            hitboxX = player.x - definition.reach
        end

        attackState.hitbox = {
            x = hitboxX,
            y = player.y +
                (player.height - definition.height) / 2,
            width = definition.reach,
            height = definition.height,
            damage = definition.damage,
            facing = attackState.facing,
            attack = attackState.name
        }
    end
end

-- ==========================================
-- PLAYER DAMAGE / ENEMY COMBAT
-- ==========================================

local function damagePlayer(amount)
    if playerDead or playerInvulnerabilityTimer > 0 then
        return
    end

    playerHealth = math.max(0, playerHealth - amount)
    playerInvulnerabilityTimer = 0.7

    triggerCameraShake(5, 0.14)

    if playerHealth <= 0 then
        playerDead = true
        attackState.name = nil
        attackState.frame = 1
        attackState.timer = 0
        attackState.hitbox = nil
        attackState.hasHit = false
        attackState.impactTriggered = false
        attackState.recoveryTimer = 0
    else
        showNotification("NOTICE", "You were hit", 1.2)
    end
end

local function boxesOverlap(a, b)
    return a.x < b.x + b.width
        and a.x + a.width > b.x
        and a.y < b.y + b.height
        and a.y + a.height > b.y
end

local function setDungeonSkeletonState(skeleton, state)
    if skeleton.state ~= state then
        skeleton.state = state
        skeleton.stateTimer = 0
        skeleton.animTimer = 0
        skeleton.animFrame = 1
        if state == "attack" then
            skeleton.attackHit = false
        end
    end
end

local function updateDungeonSkeletonAnimation(skeleton, dt)
    local frames = dungeonSkeletonAnimations[skeleton.state]
        or dungeonSkeletonAnimations.idle
    if not frames or #frames <= 1 then
        return
    end

    local frameDelay = skeletonAnimationSpeeds[skeleton.state] or 0.15
    skeleton.animTimer = skeleton.animTimer + dt

    while skeleton.animTimer >= frameDelay do
        skeleton.animTimer = skeleton.animTimer - frameDelay
        if skeleton.animFrame < #frames then
            skeleton.animFrame = skeleton.animFrame + 1
        elseif skeleton.state == "walk" or skeleton.state == "run" then
            skeleton.animFrame = 1
        else
            -- Attack, hurt and death are one-shot animations. Hold their last pose.
            skeleton.animFrame = #frames
            skeleton.animTimer = 0
            break
        end
    end
end

local function applyAttackToEnemy(enemy)
    local hitbox = attackState.hitbox

    if not enemy or not enemy.alive or not hitbox then
        return false
    end

    local enemyBox = {
        x = enemy.x + 3,
        y = enemy.groundY - enemy.height,
        width = math.max(1, enemy.width - 6),
        height = enemy.height
    }

    if not boxesOverlap(hitbox, enemyBox) then
        return false
    end

    local defeated
    if enemy.takeDamage then
        -- The dedicated final duelist supports damage and stagger.
        defeated = enemy:takeDamage(hitbox.damage, hitbox.facing)
    elseif enemy.takeHit then
        -- Existing ordinary Bandits are one-hit enemies.
        defeated = enemy:takeHit(hitbox.damage)
    elseif enemy.maxHp then
        enemy.hp = math.max(0, enemy.hp - hitbox.damage)
        if enemy.hp <= 0 then
            enemy.alive = false
            enemy.hurtTimer = 0
            setDungeonSkeletonState(enemy, "death")
        else
            enemy.hurtTimer = 0.24
            setDungeonSkeletonState(enemy, "hurt")
        end
        defeated = not enemy.alive
    else
        return false
    end

    attackState.hasHit = true
    attackState.hitbox = nil

    -- Only the main Bloodfang Duelist drops the first Healing Flask.
    -- Ordinary bandits and any minions never reach this condition.
    if defeated and enemy == duelist and not enemy.isMinion then
        healingFlask.createDrop(enemy)
    end

    triggerCameraShake(defeated and 6 or 4, defeated and 0.13 or 0.09)
    hitstopTimer = math.max(
        hitstopTimer,
        defeated and 0.045 or 0.03
    )

    if defeated and enemy.isMinion then
        showNotification("ENEMY DEFEATED", "Shadow minion", 1.1)
    elseif defeated and enemy.isDungeonBoss then
        showNotification("BOSS DEFEATED", "Skeleton Giant", 3)
    end

    return true
end

local function resolvePlayerAttackHits()
    if not attackState.hitbox or attackState.hasHit then
        return
    end

    -- The first enemy touched by an attack receives its damage.
    for _, enemy in ipairs(bandits) do
        if applyAttackToEnemy(enemy) then
            return
        end
    end

    if duelist and applyAttackToEnemy(duelist) then
        return
    end

    if currentScene == "hill_dungeon" then
        for _, skeleton in ipairs(dungeonSkeletons) do
            if skeleton.area == currentDungeonArea and skeleton.alive
            and applyAttackToEnemy(skeleton) then
                return
            end
        end

        if dungeonBoss.area == currentDungeonArea and dungeonBoss.alive then
            applyAttackToEnemy(dungeonBoss)
        end
    end
end

-- ==========================================
-- SKELETON GIANT BOSS
-- ==========================================

local function spawnBossShockwaves()
    local bossCenter = dungeonBoss.x + dungeonBoss.width / 2
    for _, direction in ipairs({ -1, 1 }) do
        dungeonBoss.shockwaves[#dungeonBoss.shockwaves + 1] = {
            x = bossCenter + direction * 58,
            y = dungeonBoss.groundY - 14,
            direction = direction,
            speed = 245,
            width = 42,
            height = 14,
            life = 4.0,
            hit = false
        }
    end
end

local function updateDungeonBoss(dt)
    if currentScene ~= "hill_dungeon" or currentDungeonArea ~= dungeonBoss.area then
        return
    end

    local boss = dungeonBoss
    local playerCenter = player.x + player.width / 2
    local bossCenter = boss.x + boss.width / 2

    if boss.alive then
        if boss.state == "hurt" then
            boss.hurtTimer = math.max(0, boss.hurtTimer - dt)
            boss.attackKind = nil
            boss.attackPhase = nil
            boss.cooldown = math.max(boss.cooldown, 1.0)
            if boss.hurtTimer <= 0 then
                setDungeonSkeletonState(boss, "idle")
            end
        elseif boss.attackKind then
            boss.stateTimer = boss.stateTimer + dt
            if boss.attackPhase == "windup" then
                if boss.attackKind == "thrust"
                and boss.stateTimer >= 1.0
                and not boss.attackResolved then
                    local reach = 205
                    local hitX = boss.facing == 1 and bossCenter
                        or (bossCenter - reach)
                    local thrustBox = {
                        x = hitX,
                        y = boss.groundY - 106,
                        width = reach,
                        height = 94
                    }
                    local playerBox = {
                        x = player.x,
                        y = player.y,
                        width = player.width,
                        height = player.height
                    }
                    if boxesOverlap(thrustBox, playerBox) then
                        damagePlayer(DUNGEON_BOSS_THRUST_DAMAGE)
                    end
                    boss.attackResolved = true
                elseif boss.attackKind == "slam"
                and boss.stateTimer >= 1.25
                and not boss.attackResolved then
                    spawnBossShockwaves()
                    boss.attackResolved = true
                end

                if boss.stateTimer >= 1.45 then
                    boss.attackPhase = "recovery"
                    boss.stateTimer = 0
                end
            elseif boss.attackPhase == "recovery" and boss.stateTimer >= 0.8 then
                boss.attackKind = nil
                boss.attackPhase = nil
                boss.cooldown = 1.65
                setDungeonSkeletonState(boss, "idle")
            end
        else
            boss.cooldown = math.max(0, boss.cooldown - dt)
            local distance = playerCenter - bossCenter
            boss.facing = distance >= 0 and 1 or -1
            if math.abs(distance) <= 360 and boss.cooldown <= 0 then
                -- A close player gets a slow thrust; farther away gets a floor slam.
                boss.attackKind = math.abs(distance) <= 190 and "thrust" or "slam"
                boss.attackPhase = "windup"
                boss.attackResolved = false
                setDungeonSkeletonState(boss, "attack")
            end
        end
    else
        if boss.state == "death" then
            boss.stateTimer = boss.stateTimer + dt
        end
    end

    updateDungeonSkeletonAnimation(boss, dt)

    -- Shockwaves travel along the floor. Jumping over them avoids the hit.
    for index = #boss.shockwaves, 1, -1 do
        local wave = boss.shockwaves[index]
        wave.x = wave.x + wave.direction * wave.speed * dt
        wave.life = wave.life - dt
        local waveBox = {
            x = wave.x - wave.width / 2,
            y = wave.y,
            width = wave.width,
            height = wave.height
        }
        local playerBox = {
            x = player.x,
            y = player.y,
            width = player.width,
            height = player.height
        }
        local playerLowEnough = player.y + player.height >= boss.groundY - 27
        if not wave.hit and playerLowEnough and boxesOverlap(waveBox, playerBox) then
            damagePlayer(DUNGEON_BOSS_SHOCKWAVE_DAMAGE)
            wave.hit = true
        end
        if wave.life <= 0 or wave.x < -60 or wave.x > screenWidth + 60 then
            table.remove(boss.shockwaves, index)
        end
    end
end

local function drawDungeonBoss()
    local boss = dungeonBoss
    if boss.area ~= currentDungeonArea then
        return
    end

    -- Floor cracks make the giant look like it is emerging from the stone.
    love.graphics.setColor(0.015, 0.018, 0.024, 0.9)
    love.graphics.ellipse("fill", boss.x + boss.width / 2, boss.groundY - 2, 82, 9)
    love.graphics.setColor(0.22, 0.21, 0.20, 0.9)
    love.graphics.line(boss.x + 25, boss.groundY - 3, boss.x + 5, boss.groundY - 12)
    love.graphics.line(boss.x + boss.width - 25, boss.groundY - 3,
        boss.x + boss.width - 5, boss.groundY - 11)

    -- Draw the huge skeleton clipped at the floor so its lower body is buried.
    local frames = dungeonSkeletonAnimations[boss.state]
        or dungeonSkeletonAnimations.idle
    local sprite = frames and (frames[boss.animFrame] or frames[1])
    if sprite then
        local drawW, drawH = 238, 238
        love.graphics.setScissor(0, 0, screenWidth, boss.groundY + 1)
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(
            sprite,
            boss.x + boss.width / 2,
            boss.groundY + 94,
            0,
            (drawW / sprite:getWidth()) * boss.facing,
            drawH / sprite:getHeight(),
            sprite:getWidth() / 2,
            sprite:getHeight() - 3
        )
        love.graphics.setScissor()
    end

    -- Clear wind-up tells the player when the slow slam is coming.
    if boss.alive and boss.attackKind == "slam" and boss.attackPhase == "windup" then
        local pulse = 0.5 + 0.5 * math.sin(boss.stateTimer * 5)
        love.graphics.setColor(0.72, 0.58, 0.35, 0.25 + pulse * 0.35)
        love.graphics.ellipse("line", boss.x + boss.width / 2,
            boss.groundY - 5, 64 + pulse * 15, 7)
    end

    -- Draw travelling floor shockwaves.
    for _, wave in ipairs(boss.shockwaves) do
        love.graphics.setColor(0.60, 0.58, 0.52, 0.85)
        love.graphics.ellipse("fill", wave.x, wave.y + 5, wave.width / 2, 5)
        love.graphics.setColor(0.78, 0.72, 0.58, 0.7)
        love.graphics.arc("line", wave.x, wave.y + 4,
            wave.width / 2, math.pi, math.pi * 2)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

local function drawDungeonBossHUD()
    local boss = dungeonBoss
    if currentDungeonArea ~= boss.area or not boss.alive then
        return
    end

    local x, y, width, height = 570, 66, 340, 10
    love.graphics.setFont(speakerFont)
    love.graphics.setColor(0.88, 0.86, 0.82, 1)
    love.graphics.printf("SKELETON GIANT", x, y - 22, width, "center")
    love.graphics.setColor(0.035, 0.03, 0.03, 0.95)
    love.graphics.rectangle("fill", x, y, width, height, 3, 3)
    love.graphics.setColor(0.58, 0.13, 0.12, 1)
    love.graphics.rectangle("fill", x, y,
        width * (boss.hp / boss.maxHp), height, 3, 3)
    love.graphics.setColor(0.86, 0.84, 0.80, 1)
    love.graphics.setFont(hudHintFont)
    love.graphics.printf(tostring(boss.hp) .. " / " .. tostring(boss.maxHp),
        x, y + 12, width, "center")
    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- BLOODFANG WALL COLLISION
-- ==========================================

local function playerOverlapsWallVertically(wall)
    return player.y < wall.y + wall.height
        and player.y + player.height > wall.y
end

local function playerOverlapsWallHorizontally(wall)
    return player.x < wall.x + wall.width
        and player.x + player.width > wall.x
end

local function updateWallContact()
    wallTouchSide = nil
    local closestGap = math.huge

    if currentScene ~= "bloodfang_forest" then
        return
    end

    for _, wall in ipairs(forestWalls) do
        if playerOverlapsWallVertically(wall) then
            local leftGap = math.abs(
                (player.x + player.width) - wall.x
            )
            local rightGap = math.abs(
                player.x - (wall.x + wall.width)
            )

            if leftGap <= 2 and leftGap < closestGap then
                closestGap = leftGap
                wallTouchSide = "left"
            end

            if rightGap <= 2 and rightGap < closestGap then
                closestGap = rightGap
                wallTouchSide = "right"
            end
        end
    end

    if wallTouchSide and not wallJumpHintShown then
        wallJumpHintShown = true
        showNotification(
            "WALL JUMP",
            "Press SPACE again to kick off",
            4
        )
    end
end

local function movePlayerHorizontally(dx, dt, worldWidth)
    local movement = dx * player.speed * dt

    -- Brief horizontal kick away from the wall after a wall-jump.
    if player.wallJumpPushTimer > 0 then
        local pushDirection = player.wallJumpPush >= 0 and 1 or -1

        -- Do not let held input immediately cancel the wall kick.
        if dx == -pushDirection then
            movement = 0
        end

        movement = movement + player.wallJumpPush * dt
        player.wallJumpPushTimer = math.max(
            0,
            player.wallJumpPushTimer - dt
        )

        if player.wallJumpPushTimer == 0 then
            player.wallJumpPush = 0
        end
    end

    local oldX = player.x
    local nextX = oldX + movement

    if currentScene == "bloodfang_forest" and movement ~= 0 then
        for _, wall in ipairs(forestWalls) do
            if playerOverlapsWallVertically(wall) then
                if movement > 0
                and oldX + player.width <= wall.x
                and nextX + player.width > wall.x then
                    nextX = wall.x - player.width

                elseif movement < 0
                and oldX >= wall.x + wall.width
                and nextX < wall.x + wall.width then
                    nextX = wall.x + wall.width
                end
            end
        end
    end

    player.x = math.max(
        0,
        math.min(worldWidth - player.width, nextX)
    )
end

local function resolveForestVerticalCollision(previousBottom, activeGroundY)
    player.grounded = false

    -- Both wall tops act as platforms when the player is falling.
    if currentScene == "bloodfang_forest" and player.velocityY >= 0 then
        for _, wall in ipairs(forestWalls) do
            if previousBottom <= wall.y
            and player.y + player.height >= wall.y
            and playerOverlapsWallHorizontally(wall) then
                player.y = wall.y - player.height
                player.velocityY = 0
                player.grounded = true
                player.extraAirJumpAvailable = false
                player.wallJumpPush = 0
                player.wallJumpPushTimer = 0
                break
            end
        end
    end

    -- Main ground collision.
    if player.y + player.height >= activeGroundY then
        player.y = activeGroundY - player.height
        player.velocityY = 0
        player.grounded = true
        player.extraAirJumpAvailable = false
        player.wallJumpPush = 0
        player.wallJumpPushTimer = 0
    end
end

local function performJump()
    if player.grounded then
        if not spendStamina(jumpStaminaCost) then
            return
        end

        player.velocityY = player.jumpForce
        player.grounded = false
        player.extraAirJumpAvailable = false
        setAnimation("jump")
        return
    end

    -- First press against a vertical wall launches the player away from it.
    if currentScene == "bloodfang_forest" and wallTouchSide then
        if not spendStamina(jumpStaminaCost) then
            return
        end

        local awayDirection = wallTouchSide == "left" and -1 or 1

        player.velocityY = -620
        player.wallJumpPush = awayDirection * 260
        player.wallJumpPushTimer = 0.17
        player.facing = awayDirection
        player.extraAirJumpAvailable = true

        wallTouchSide = nil
        showNotification(
            "DOUBLE JUMP",
            "Press SPACE once more in air",
            3
        )
        setAnimation("jump")
        return
    end

    -- One follow-up air jump is granted after a successful wall-jump.
    if currentScene == "bloodfang_forest"
    and player.extraAirJumpAvailable then
        if not spendStamina(jumpStaminaCost) then
            return
        end

        player.velocityY = -500
        player.extraAirJumpAvailable = false
        player.wallJumpPush = 0
        player.wallJumpPushTimer = 0
        setAnimation("jump")
    end
end

local function restartForestEncounter()
    playerDead = false
    playerHealth = playerMaxHealth
    playerInvulnerabilityTimer = 0
    playerStamina = playerMaxStamina
    staminaRegenTimer = 0
    staminaWarningCooldown = 0

    player.x = 100
    player.y = forestGroundY - player.height
    player.velocityY = 0
    player.grounded = true
    player.facing = 1
    player.wallJumpPush = 0
    player.wallJumpPushTimer = 0
    player.extraAirJumpAvailable = false
    wallTouchSide = nil
    wallJumpHintShown = false

    attackState.name = nil
    attackState.frame = 1
    attackState.timer = 0
    attackState.facing = player.facing
    attackState.hitbox = nil
    attackState.hasHit = false
    attackState.impactTriggered = false
    attackState.recoveryTimer = 0

    if forestBackground then
        resetForestEnemies()
    end

    camera.x = 0
    camera.shakeX = 0
    camera.shakeY = 0
    camera.shakeTimer = 0
    hitstopTimer = 0

    setAnimation("idle")
    showNotification("NOTICE", "Try again", 1.5)
end

-- ==========================================
-- SAVE PLAYER NAME
-- ==========================================

local function savePlayerName()
    love.filesystem.write(
        "player_name.txt",
        playerName
    )
end

-- ==========================================
-- NAME INPUT
-- ==========================================

local function finishNameInput()
    if nameInputText:match("^%s*$") then
        return
    end

    playerName = nameInputText:match("^%s*(.-)%s*$")

    savePlayerName()

    nameInputActive = false
    love.keyboard.setTextInput(false)

    kingDialogue = {
        "Ah, " .. playerName .. ". My apologies.",
        "I have a task that requires your attention.",
        "Take this letter to the neighbouring King.",
        "Deliver it to him personally. Do not lose it."
    }

    dialogueIndex = 1
    resetDialogueTextAnimation()
end

-- ==========================================
-- LOAD FOREST
-- ==========================================

local function loadForest()
    -- Load the original forest section (PNG).
    if not love.filesystem.getInfo(forestBackgroundPath) then
        print("[BLIND MIRROR] Missing background: " .. forestBackgroundPath)
        showNotification("NOTICE", "Bloodfang1.png was not found!", 4)
        return false
    end

    -- Load the cave-end section (JPG).
    if not love.filesystem.getInfo(forestBackgroundEndPath) then
        print("[BLIND MIRROR] Missing background: " .. forestBackgroundEndPath)
        showNotification("NOTICE", "Bloodfang2.jpg was not found!", 4)
        return false
    end

    local firstLoaded, firstResult = pcall(
        love.graphics.newImage,
        forestBackgroundPath
    )

    if not firstLoaded then
        print("[BLIND MIRROR] Bloodfang1 load error: " .. tostring(firstResult))
        showNotification("NOTICE", "Could not load Bloodfang1.png!", 4)
        return false
    end

    local endLoaded, endResult = pcall(
        love.graphics.newImage,
        forestBackgroundEndPath
    )

    if not endLoaded then
        print("[BLIND MIRROR] Bloodfang2 load error: " .. tostring(endResult))
        showNotification("NOTICE", "Could not load Bloodfang2.jpg!", 4)
        return false
    end

    -- Both sections must share a source height so their ground lines align.
    if firstResult:getHeight() ~= endResult:getHeight() then
        print(
            "[BLIND MIRROR] Background height mismatch: Bloodfang1="
            .. firstResult:getHeight()
            .. ", Bloodfang2="
            .. endResult:getHeight()
        )
        showNotification(
            "NOTICE",
            "Bloodfang backgrounds must have matching heights!",
            4
        )
        return false
    end

    forestBackground = firstResult
    forestBackgroundEnd = endResult
    forestBackground:setFilter("linear", "linear")
    forestBackgroundEnd:setFilter("linear", "linear")

    -- Scale both source images to the same on-screen height.
    forestScale = screenHeight / forestBackground:getHeight()
    forestTileWidth = forestBackground:getWidth() * forestScale
    forestEndTileWidth = forestBackgroundEnd:getWidth() * forestScale
    forestWorldWidth = forestTileWidth + forestEndTileWidth

    -- Place the automatic entrance trigger over the cave painted into
    -- the far-right portion of Bloodfang2.jpg.
    caveTrigger.x = forestTileWidth
        + forestEndTileWidth * CAVE_TRIGGER_START_RATIO
    caveTrigger.width = forestEndTileWidth
        * (CAVE_TRIGGER_END_RATIO - CAVE_TRIGGER_START_RATIO)
    caveTrigger.y = forestGroundY - CAVE_TRIGGER_HEIGHT
    caveTrigger.height = CAVE_TRIGGER_HEIGHT
    caveTrigger.enabled = true

    secondForestWall.x = math.floor(forestWorldWidth * 0.64)

    print("[BLIND MIRROR] Bloodfang backgrounds loaded.")
    print("[BLIND MIRROR] Bloodfang1 width: " .. tostring(forestTileWidth))
    print("[BLIND MIRROR] Bloodfang2 width: " .. tostring(forestEndTileWidth))
    print("[BLIND MIRROR] Total forest world width: " .. tostring(forestWorldWidth))
    print(
        "[BLIND MIRROR] Cave trigger: x=" .. tostring(caveTrigger.x)
        .. ", y=" .. tostring(caveTrigger.y)
        .. ", width=" .. tostring(caveTrigger.width)
        .. ", height=" .. tostring(caveTrigger.height)
    )

    camera.x = 0
    return true
end
-- ==========================================
-- RESET / PLACE BLOODFANG ENCOUNTERS
-- ==========================================

resetForestEnemies = function()
    if not forestWorldWidth then
        return
    end

    for i, enemy in ipairs(bandits) do
        local layout = banditSpawnLayout[i]

        -- Existing Bandit:reset expects (groundY, worldWidth).
        enemy:reset(forestGroundY, forestWorldWidth)

        local zoneMin = math.floor(forestWorldWidth * layout.min)
        local zoneMax = math.floor(forestWorldWidth * layout.max)

        enemy.patrolMin = math.max(0, zoneMin)
        enemy.patrolMax = math.min(
            forestWorldWidth - enemy.width,
            math.max(zoneMax, zoneMin + 70)
        )

        enemy.patrolDirection = (i % 2 == 0) and -1 or 1
        enemy.x = math.max(
            enemy.patrolMin,
            math.min(math.floor(forestWorldWidth * layout.spawn), enemy.patrolMax)
        )

        -- These are ordinary versions of the original Bandit, not mini Duelists.
        enemy.isMinion = true
        enemy.maxHealth = 1
        enemy.health = 1
        enemy.damage = 25
        enemy.alive = true
    end

   if duelist then
    duelist:reset(forestWorldWidth, forestGroundY)
  end

end
-- ==========================================
-- TELEPORT TO BLOODFANG FOREST
-- ==========================================

local function teleportToForest()
    if not loadForest() then
        return
    end

    currentScene = "bloodfang_forest"
    sceneFade.active = false
    sceneFade.alpha = 0
    sceneFade.target = nil
    sceneFade.targetArea = nil

    player.x = 100
    player.y = forestGroundY - player.height

    player.velocityY = 0
    player.grounded = true
    player.facing = 1
    player.wallJumpPush = 0
    player.wallJumpPushTimer = 0
    player.extraAirJumpAvailable = false
    wallTouchSide = nil
    wallJumpHintShown = false

    playerHealth = playerMaxHealth
    playerInvulnerabilityTimer = 0
    playerDead = false
    playerStamina = playerMaxStamina
    staminaRegenTimer = 0
    staminaWarningCooldown = 0

    resetForestEnemies()

    camera.x = 0

    camera.shakeX = 0
    camera.shakeY = 0
    camera.shakeTimer = 0

    hitstopTimer = 0

    setAnimation("idle")

    attackState.name = nil
    attackState.frame = 1
    attackState.timer = 0
    attackState.facing = player.facing
    attackState.hitbox = nil
    attackState.hasHit = false
    attackState.impactTriggered = false
    attackState.recoveryTimer = 0

    destinationSelectionOpen = false
    kingDialogueOpen = false
    inventoryOpen = false

    canInteract = false
    canInteractDoor = false

    showNotification(
        "LOCATION",
        "Bloodfang Forest",
        3
    )
end

-- ==========================================
-- CAVE / DUNGEON TRANSITIONS
-- ==========================================

local function clearPlayerActionState()
    player.velocityY = 0
    player.grounded = true
    player.wallJumpPush = 0
    player.wallJumpPushTimer = 0
    player.extraAirJumpAvailable = false
    wallTouchSide = nil

    attackState.name = nil
    attackState.frame = 1
    attackState.timer = 0
    attackState.facing = player.facing
    attackState.hitbox = nil
    attackState.hasHit = false
    attackState.impactTriggered = false
    attackState.recoveryTimer = 0

    setAnimation("idle")
end

local function beginSceneFade(target, targetArea)
    if sceneFade.active then
        return
    end

    sceneFade.active = true
    sceneFade.phase = "out"
    sceneFade.alpha = 0
    sceneFade.target = target
    sceneFade.targetArea = targetArea
    sceneFade.sourceArea = currentScene == "hill_dungeon" and currentDungeonArea or nil
end

local function applySceneFadeDestination()
    if sceneFade.target == "hill_dungeon" then
        currentScene = "hill_dungeon"
        currentDungeonArea = 1

        player.x = 42
        player.y = hillDungeonGroundY - player.height
        player.facing = 1
        clearPlayerActionState()

        camera.x = 0
        inventoryOpen = false
        kingDialogueOpen = false
        destinationSelectionOpen = false
        nearbyDungeonChest = nil

        showNotification("LOCATION", "Hill Dungeon", 2.5)

    elseif sceneFade.target == "bloodfang_return" then
        currentScene = "bloodfang_forest"
        local returnX = math.max(
            0,
            (caveTrigger.x or (forestWorldWidth - 220)) - player.width - 45
        )
        player.x = returnX
        player.y = forestGroundY - player.height
        player.facing = -1
        clearPlayerActionState()

        camera.x = math.max(
            0,
            math.min(returnX - screenWidth * 0.55, forestWorldWidth - screenWidth)
        )
        inventoryOpen = false
        kingDialogueOpen = false
        destinationSelectionOpen = false
        nearbyDungeonChest = nil
        showNotification("LOCATION", "Bloodfang Forest", 2.5)

    elseif sceneFade.target == "dungeon_area" then
        currentScene = "hill_dungeon"
        local previousArea = sceneFade.sourceArea or currentDungeonArea
        currentDungeonArea = sceneFade.targetArea or 1

        if currentDungeonArea > previousArea then
            -- Enter the next room from its left edge.
            player.x = 38
            player.facing = 1
        else
            -- Return to the previous room from its right edge.
            player.x = screenWidth - player.width - 38
            player.facing = -1
        end

        player.y = hillDungeonGroundY - player.height
        clearPlayerActionState()
        camera.x = 0
        nearbyDungeonChest = nil
        local areaName = dungeonAreaNames[currentDungeonArea] or "UNKNOWN AREA"
        showNotification("LOCATION", "Hill Dungeon - " .. areaName, 2)
    end

    sceneFade.phase = "in"
end

local function updateSceneFade(dt)
    if not sceneFade.active then
        return
    end

    if sceneFade.phase == "out" then
        sceneFade.alpha = math.min(
            1,
            sceneFade.alpha + sceneFade.speed * dt
        )

        if sceneFade.alpha >= 1 then
            applySceneFadeDestination()
        end
    else
        sceneFade.alpha = math.max(
            0,
            sceneFade.alpha - sceneFade.speed * dt
        )

        if sceneFade.alpha <= 0 then
            sceneFade.active = false
            sceneFade.phase = "out"
            sceneFade.target = nil
            sceneFade.targetArea = nil
            sceneFade.sourceArea = nil
        end
    end
end

local function drawSceneFade()
    if not sceneFade.active or sceneFade.alpha <= 0 then
        return
    end

    love.graphics.setColor(0, 0, 0, sceneFade.alpha)
    love.graphics.rectangle("fill", 0, 0, screenWidth, screenHeight)
    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- CAMERA UPDATE
-- ==========================================

local function updateCamera(dt)
    if currentScene ~= "bloodfang_forest"
    or not forestBackground then
        return
    end

    local worldWidth =
        forestWorldWidth

    local maxCameraX =
        math.max(0, worldWidth - screenWidth)

    player.x = math.max(
        0,
        math.min(
            worldWidth - player.width,
            player.x
        )
    )

    local targetX =
        player.x + player.width / 2 - screenWidth / 2

    targetX = math.max(
        0,
        math.min(targetX, maxCameraX)
    )

    camera.x = camera.x +
        (targetX - camera.x) *
        math.min(1, dt * camera.smoothness)

    camera.x = math.max(
        0,
        math.min(camera.x, maxCameraX)
    )
end

-- ==========================================
-- UI ASSET LOADER
-- ==========================================

local function loadOptionalUIAsset(path, label)
    local success, result = pcall(love.graphics.newImage, path)

    if success then
        result:setFilter("linear", "linear")
        return result
    end

    print("[BLIND MIRROR] UI asset failed to load (" ..
        tostring(label) .. "): " .. tostring(result))
    return nil
end

-- ==========================================
-- LOAD GAME
-- ==========================================

function love.load()
    love.window.setMode(
        screenWidth,
        screenHeight
    )

    love.window.setTitle("BLIND MIRROR")

    love.graphics.setDefaultFilter(
        "nearest",
        "nearest"
    )

    love.math.setRandomSeed(os.time())

    -- ROYAL COURT BACKGROUND
    background = love.graphics.newImage(
        "assets/background/Throne court.png"
    )

    background:setFilter("linear", "linear")

    backgroundScaleX =
        screenWidth / background:getWidth()

    backgroundScaleY =
        screenHeight / background:getHeight()

    -- KING PORTRAIT
    kingPortrait = love.graphics.newImage(
        "assets/king1/king1_c.png"
    )

    kingPortrait:setFilter("linear", "linear")

    -- PLAYER DIALOGUE PORTRAIT
    playerDialoguePortrait = love.graphics.newImage(
        "assets/player/Normal/player.png"
    )

    playerDialoguePortrait:setFilter("linear", "linear")

    -- INTERACTION ICON
    interactionIcon = love.graphics.newImage(
        "assets/ui/interaction_e.png"
    )

    interactionIcon:setFilter("linear", "linear")

    -- The cave is part of Bloodfang2.jpg; only load the dungeon areas separately.
    for areaIndex, path in ipairs(dungeonBackgroundPaths) do
        dungeonBackgrounds[areaIndex] = loadOptionalUIAsset(
            path,
            "Hill Dungeon Area " .. tostring(areaIndex)
        )
    end

    -- Load the remade skeleton animation frames. Each state is a sequence
    -- of individually cropped transparent PNGs, aligned to the same floor.
    local function loadSkeletonAnimation(state, frameCount)
        local frames = {}
        for frameIndex = 1, frameCount do
            local framePath = string.format(
                "assets/environment/dungeon/skeleton/%s/%s_%02d.png",
                state,
                state,
                frameIndex
            )
            local loaded, image = pcall(love.graphics.newImage, framePath)
            if loaded then
                image:setFilter("nearest", "nearest")
                frames[#frames + 1] = image
            else
                print("[BLIND MIRROR] Missing skeleton frame: " .. framePath)
                print(tostring(image))
            end
        end
        dungeonSkeletonAnimations[state] = frames
    end

    loadSkeletonAnimation("idle", 1)
    loadSkeletonAnimation("walk", 5)
    loadSkeletonAnimation("run", 5)
    loadSkeletonAnimation("attack", 5)
    loadSkeletonAnimation("hurt", 2)
    loadSkeletonAnimation("death", 2)

    -- ORNAMENTAL HUD + INVENTORY PANEL
    hudHealthStaminaArt = loadOptionalUIAsset(
        "assets/ui/hud/01_hud_large_health_stamina.png",
        "health and stamina HUD"
    )

    inventoryPanelArt = loadOptionalUIAsset(
        "assets/ui/hud/11_panel_wide.png",
        "inventory panel"
    )

    chestClosedIllustration = loadOptionalUIAsset(
        "assets/environment/dungeon/chest_closed_high_angle.png",
        "closed chest cinematic illustration"
    )
    chestOpenIllustration = loadOptionalUIAsset(
        "assets/environment/dungeon/chest_open_glow.png",
        "open chest cinematic illustration"
    )

    -- Small side-view sprites used by the actual 2D dungeon world.
    chestWorldClosed = loadOptionalUIAsset(
        "assets/environment/dungeon/chest_closed.png",
        "closed dungeon chest sprite"
    )
    chestWorldOpen = loadOptionalUIAsset(
        "assets/environment/dungeon/chest_open.png",
        "open glowing dungeon chest sprite"
    )

    -- FONTS
    dialogueFont = love.graphics.newFont(21)
    speakerFont = love.graphics.newFont(16)
    promptFont = love.graphics.newFont(14)

    notificationTitleFont = love.graphics.newFont(11)
    notificationTextFont = love.graphics.newFont(17)
    hudValueFont = love.graphics.newFont(10)
    hudHintFont = love.graphics.newFont(11)

    -- PLAYER ANIMATIONS
    loadFrames(
        "assets/player/idle",
        "idle",
        6,
        animations.idle,
        normalFrameBounds.idle
    )

    loadFrames(
        "assets/player/run",
        "run",
        8,
        animations.run,
        normalFrameBounds.run
    )

    loadFrames(
        "assets/player/jump",
        "jump",
        7,
        animations.jump,
        normalFrameBounds.jump
    )

    -- ATTACK SPRITESHEETS
    loadAttackStrip(
        "assets/player/attacks/base_combo_spritesheet.png",
        attackAnimations.base_combo
    )

    loadAttackStrip(
        "assets/player/attacks/heavy_thrust_spritesheet.png",
        attackAnimations.heavy_thrust
    )

    loadAttackStrip(
        "assets/player/attacks/plunging_attack_spritesheet.png",
        attackAnimations.plunging_attack
    )

    -- WALL TEXTURE (falls back to the procedural stone drawing if missing).
    local wallLoaded, wallResult = pcall(
        love.graphics.newImage,
        wallTexturePath
    )

    if wallLoaded then
        wallTexture = wallResult
        wallTexture:setFilter("linear", "linear")
    else
        wallTexture = nil
        print("[BLIND MIRROR] Wall texture could not load: " .. tostring(wallResult))
    end

    -- THREE ORDINARY BANDITS.
    -- Reuse the original Bandit module and its original spritesheet.
    bandits = {}
    for i = 1, #banditSpawnLayout do
        local banditLoaded, banditResult = pcall(
            Bandit.new,
            banditSpritePath
        )

        if banditLoaded then
            banditResult.isMinion = true
            banditResult.maxHealth = 1
            banditResult.health = 1
            banditResult.damage = 25
            bandits[#bandits + 1] = banditResult
            print("[BLIND MIRROR] Original Bandit " .. i .. " loaded successfully.")
        else
            print("[BLIND MIRROR] Original Bandit " .. i .. " failed to load:")
            print(tostring(banditResult))
        end
    end

    -- FAST BLOODFANG BANDIT DUELIST.
    local duelistLoaded, duelistResult = pcall(
        Duelist.new,
        duelistSpritePath
    )

    if duelistLoaded then
        duelist = duelistResult
        print("[BLIND MIRROR] Bloodfang Duelist loaded successfully.")
    else
        duelist = nil
        print("[BLIND MIRROR] Duelist failed to load:")
        print(tostring(duelistResult))
        showNotification("NOTICE", "Duelist sprite failed to load", 4)
    end
end

-- ==========================================
-- UPDATE
-- ==========================================

function love.update(dt)
    -- Scene transitions are timed through dt; no blocking sleep calls.
    if sceneFade.active then
        updateSceneFade(dt)
        return
    end

    -- SHAKE UPDATE
    updateCameraShake(dt)

    -- NOTIFICATION TIMER
    if notificationTimer > 0 then
        notificationTimer = math.max(
            0,
            notificationTimer - dt
        )
    end

    -- HIT STOP
    -- Briefly pauses the game on attack impact.
    if hitstopTimer > 0 then
        hitstopTimer = math.max(
            0,
            hitstopTimer - dt
        )

        return
    end

    -- PLAYER INVULNERABILITY TIMER
    playerInvulnerabilityTimer = math.max(
        0,
        playerInvulnerabilityTimer - dt
    )

    -- ATTACK RECOVERY
    attackState.recoveryTimer = math.max(
        0,
        attackState.recoveryTimer - dt
    )

    -- THE DEATH SCREEN FREEZES WORLD SIMULATION.
    if playerDead then
        return
    end

    -- Chest dialogue is a small cinematic: animate its text/timing while
    -- keeping player movement, enemies and combat paused.
    if chestDialogue.active then
        updateChestDialogue(dt)
        return
    end

    -- Dialogue keeps animating while the world is paused.
    if kingDialogueOpen then
        updateDialogueTextAnimation(dt)
    end

    -- FREEZE DURING MENUS
    if kingDialogueOpen or destinationSelectionOpen or inventoryOpen then
        return
    end

    -- Stamina regenerates while moving or standing still. Movement itself
    -- never consumes stamina; only successful attacks and jumps do.
    updateStamina(dt)
    healingFlask.updateDrop(dt)

    local dx = 0

    -- MOVEMENT
    if love.keyboard.isDown("a", "left") then
        dx = dx - 1
    end

    if love.keyboard.isDown("d", "right") then
        dx = dx + 1
    end

    -- FACING
    -- Keep the attack direction consistent for the full animation.
    if dx ~= 0 and not attackState.name then
        player.facing = dx > 0 and 1 or -1
    end

    -- WORLD WIDTH
    local worldWidth = screenWidth

    if currentScene == "bloodfang_forest"
    and forestBackground then
        worldWidth = forestWorldWidth
    end

    -- HORIZONTAL MOVEMENT + WALL SIDE COLLISION
    movePlayerHorizontally(dx, dt, worldWidth)

    -- GRAVITY + VERTICAL MOVEMENT
    local previousBottom = player.y + player.height

    player.velocityY = player.velocityY + gravity * dt
    player.y = player.y + player.velocityY * dt

    -- SCENE-SPECIFIC GROUND / PLATFORM COLLISION
    local activeGroundY = groundY

    if currentScene == "bloodfang_forest" then
        activeGroundY = forestGroundY
    elseif currentScene == "hill_dungeon" then
        activeGroundY = hillDungeonGroundY
    end

    resolveForestVerticalCollision(previousBottom, activeGroundY)
    updateWallContact()

    -- Walk into the cave opening to enter the dungeon automatically.
    -- The cave itself has no E prompt or interaction requirement.
    if currentScene == "bloodfang_forest"
    and caveTrigger.enabled
    and player.x + player.width > caveTrigger.x
    and player.x < caveTrigger.x + caveTrigger.width
    and player.y + player.height > caveTrigger.y
    and player.y < caveTrigger.y + caveTrigger.height then
        beginSceneFade("hill_dungeon")
        return
    end

    -- Three dungeon rooms connect through the same edge-to-edge fade.
    if currentScene == "hill_dungeon" then
        if currentDungeonArea == 1 and player.x <= 0 then
            -- The entrance remains the route back to Bloodfang Forest.
            beginSceneFade("bloodfang_return")
            return
        elseif currentDungeonArea == 1
        and player.x + player.width >= screenWidth then
            beginSceneFade("dungeon_area", 2)
            return
        elseif currentDungeonArea == 2 and player.x <= 0 then
            beginSceneFade("dungeon_area", 1)
            return
        elseif currentDungeonArea == 2
        and player.x + player.width >= screenWidth then
            beginSceneFade("dungeon_area", 3)
            return
        elseif currentDungeonArea == 3 and player.x <= 0 then
            beginSceneFade("dungeon_area", 2)
            return
        end
    end

    nearbyDungeonChest = findNearbyDungeonChest()

    -- Dungeon skeletons pursue, attack, react to hits, and play their own animations.
    if currentScene == "hill_dungeon" then
        local playerCenter = player.x + player.width / 2
        for _, skeleton in ipairs(dungeonSkeletons) do
            if skeleton.area == currentDungeonArea then
                if skeleton.alive then
                    skeleton.attackCooldown = math.max(0, skeleton.attackCooldown - dt)

                    if skeleton.state == "hurt" then
                        skeleton.hurtTimer = math.max(0, skeleton.hurtTimer - dt)
                        if skeleton.hurtTimer <= 0 then
                            setDungeonSkeletonState(skeleton, "idle")
                        end

                    elseif skeleton.state == "attack" then
                        skeleton.stateTimer = skeleton.stateTimer + dt
                        local distance = playerCenter - (skeleton.x + skeleton.width / 2)
                        if skeleton.stateTimer >= 0.32 and not skeleton.attackHit then
                            -- The sword connects once during the middle of the attack animation.
                            if math.abs(distance) <= skeleton.attackRange + 14
                            and player.y + player.height > skeleton.groundY - skeleton.height + 12 then
                                damagePlayer(12)
                            end
                            skeleton.attackHit = true
                        end
                        if skeleton.stateTimer >= 0.62 then
                            setDungeonSkeletonState(skeleton, "idle")
                        end

                    else
                        local skeletonCenter = skeleton.x + skeleton.width / 2
                        local distance = playerCenter - skeletonCenter
                        skeleton.facing = distance >= 0 and 1 or -1
                        local absoluteDistance = math.abs(distance)

                        if absoluteDistance > skeleton.attackRange then
                            local nextState = absoluteDistance > 180 and "run" or "walk"
                            setDungeonSkeletonState(skeleton, nextState)
                            local moveSpeed = nextState == "run"
                                and skeleton.runSpeed or skeleton.walkSpeed
                            skeleton.x = skeleton.x
                                + skeleton.facing * moveSpeed * dt
                            skeleton.x = math.max(
                                18,
                                math.min(screenWidth - skeleton.width - 18, skeleton.x)
                            )
                        elseif skeleton.attackCooldown <= 0 then
                            skeleton.attackCooldown = 1.45
                            setDungeonSkeletonState(skeleton, "attack")
                        else
                            setDungeonSkeletonState(skeleton, "idle")
                        end
                    end
                end

                -- Dead skeletons remain on the floor and finish their collapse animation.
                if not skeleton.alive and skeleton.state == "death" then
                    skeleton.stateTimer = skeleton.stateTimer + dt
                end
                updateDungeonSkeletonAnimation(skeleton, dt)
            end
        end
    end

    updateDungeonBoss(dt)

    -- ======================================
    -- ATTACK ANIMATION UPDATE
    -- ======================================

    if attackState.name then
        local attackAnimation =
            attackAnimations[attackState.name]

        attackState.timer = attackState.timer + dt

        -- Light attack: shorten only the final two frames slightly.
        -- Other attack animation speeds remain unchanged.
        local currentFrameSpeed = attackAnimation.frameSpeed

        if attackState.name == "base_combo"
        and attackState.frame >= attackAnimation.frameCount - 1 then
            currentFrameSpeed = attackAnimation.frameSpeed * 0.75
        end

        while attackState.timer >= currentFrameSpeed do
            attackState.timer =
                attackState.timer - currentFrameSpeed

            if attackState.frame < attackAnimation.frameCount then
                attackState.frame = attackState.frame + 1
            elseif attackState.name == "plunging_attack"
            and not player.grounded then
                -- HOLD THE FINAL PLUNGE FRAME UNTIL LANDING
                attackState.frame = attackAnimation.frameCount
                break
            else
                -- Heavy thrust has a short recovery after its animation.
                if attackState.name == "heavy_thrust" then
                    attackState.recoveryTimer = 0.22
                end

                attackState.name = nil
                attackState.frame = 1
                attackState.timer = 0
                attackState.hitbox = nil
                attackState.hasHit = false
                attackState.impactTriggered = false
                break
            end
        end

        -- END PLUNGE WHEN PLAYER LANDS
        if attackState.name == "plunging_attack"
        and player.grounded
        and attackState.frame >= 5 then
            attackState.name = nil
            attackState.frame = 1
            attackState.timer = 0
            attackState.hitbox = nil
            attackState.hasHit = false
            attackState.impactTriggered = false
        end

        updateAttackHitbox()
        resolvePlayerAttackHits()
    else
        -- NORMAL MOVEMENT ANIMATIONS
        if not player.grounded then
            setAnimation("jump")
        elseif dx ~= 0 then
            setAnimation("run")
        else
            setAnimation("idle")
        end

        animationTimer = animationTimer + dt

        local delay = animationSpeed[currentAnimation]

        if animationTimer >= delay then
            animationTimer = animationTimer - delay

            if currentAnimation == "jump" then
                frame = math.min(
                    frame + 1,
                    #animations.jump
                )
            else
                frame =
                    frame % #animations[currentAnimation] + 1
            end
        end
    end

    -- FOREST ENEMIES (BLOODFANG FOREST ONLY)
    if currentScene == "bloodfang_forest" then
        for _, enemy in ipairs(bandits) do
            if enemy.alive then
                -- Existing Bandit:update() returns true only when its
                -- close-range attack connects with the player.
                local landedHit = enemy:update(
                    dt,
                    player,
                    forestWorldWidth
                )

                -- Patrol boundaries apply while idle. Once alerted, the
                -- Bandit may chase outside its patrol zone instead of getting stuck.
                if enemy.state == "patrol" then
                    if enemy.x < enemy.patrolMin then
                        enemy.x = enemy.patrolMin
                        enemy.patrolDirection = 1
                    elseif enemy.x > enemy.patrolMax then
                        enemy.x = enemy.patrolMax
                        enemy.patrolDirection = -1
                    end
                end

                if landedHit then
                    damagePlayer(enemy.damage or 25)
                end
            end
        end

        if duelist and duelist.alive then
            local duelistDamage = duelist:update(
                dt,
                player,
                forestWorldWidth
            )

            if duelistDamage > 0 then
                damagePlayer(duelistDamage)
            end
        end

    end

    -- CAMERA
    updateCamera(dt)

    -- INTERACTION DETECTION
    if currentScene == "royal_court" then
        local playerCenter = player.x + player.width / 2

        canInteract =
            math.abs(playerCenter - king.x)
            <= king.interactionRange
            and player.grounded

        canInteractDoor =
            math.abs(playerCenter - door.x)
            <= door.interactionRange
            and player.grounded
    else
        canInteract = false
        canInteractDoor = false
    end
end

-- ==========================================
-- KEYBOARD INPUT
-- ==========================================

function love.keypressed(key)
    -- NAME INPUT
    if nameInputActive then
        if key == "backspace" then
            if #nameInputText > 0 then
                nameInputText = nameInputText:sub(1, -2)
            end
        elseif key == "return" or key == "kpenter" then
            finishNameInput()
        end

        return
    end

    -- DEATH SCREEN
    if playerDead then
        if key == "r" then
            restartForestEncounter()
        end
        return
    end

    -- CHEST VISUAL-NOVEL INTERACTION
    if chestDialogue.active then
        handleChestDialogueInput(key)
        return
    end

    -- INVENTORY
    if inventoryOpen then
        if key == "i" or key == "escape" then
            inventoryOpen = false

        -- Q / E cycle the category list. Number keys select a category directly.
        elseif key == "q" then
            changeInventoryCategory(-1)
        elseif key == "e" then
            changeInventoryCategory(1)
        elseif key == "1" then
            selectedInventoryCategory = 1
            selectedInventoryItem = 1
        elseif key == "2" then
            selectedInventoryCategory = 2
            selectedInventoryItem = 1
        elseif key == "3" then
            selectedInventoryCategory = 3
            selectedInventoryItem = 1
        elseif key == "4" then
            selectedInventoryCategory = 4
            selectedInventoryItem = 1

        -- Four-column item grid.
        elseif key == "left" or key == "a" then
            moveInventorySelection(-1)
        elseif key == "right" or key == "d" then
            moveInventorySelection(1)
        elseif key == "up" or key == "w" then
            moveInventorySelection(-4)
        elseif key == "down" or key == "s" then
            moveInventorySelection(4)
        end

        return
    end

    if key == "i"
    and not kingDialogueOpen
    and not destinationSelectionOpen then
        inventoryOpen = true
        selectedInventoryCategory = healingFlask.unlocked and 2 or (hasItem("Letter") and 4 or 2)
        selectedInventoryItem = 1
        return
    end

    -- DESTINATION MENU
    if destinationSelectionOpen then
        if key == "up" or key == "w" then
            selectedDestination = selectedDestination - 1

            if selectedDestination < 1 then
                selectedDestination = #destinations
            end
        elseif key == "down" or key == "s" then
            selectedDestination = selectedDestination + 1

            if selectedDestination > #destinations then
                selectedDestination = 1
            end
        elseif key == "e"
        or key == "return"
        or key == "kpenter"
        or key == "space" then
            local destination = destinations[selectedDestination]

            if destination == "Bloodfang Forest" then
                teleportToForest()
            end
        elseif key == "escape" then
            destinationSelectionOpen = false
        end

        return
    end

    -- KING DIALOGUE
    if kingDialogueOpen then
        if key == "e" or key == "space" then
            local currentLine = kingDialogue[dialogueIndex] or ""
            local totalCharacters = countDialogueCharacters(currentLine)

            -- First press completes the typewriter reveal.
            if dialogueVisibleCharacters < totalCharacters then
                dialogueVisibleCharacters = totalCharacters
                dialogueTypeAccumulator = totalCharacters
                dialogueLineIntro = 1
                return
            end

            if dialogueIndex == 1 and playerName == "" then
                nameInputActive = true
                nameInputText = ""
                love.keyboard.setTextInput(true)
                return
            end

            dialogueIndex = dialogueIndex + 1

            if dialogueIndex > #kingDialogue then
                if not hasItem("Letter") then
                    addItem("Letter")
                end

                kingDialogueOpen = false
                dialogueIndex = 1
                resetDialogueTextAnimation()
            else
                resetDialogueTextAnimation()
            end
        end

        return
    end

    -- HEALING FLASK: F uses a charge; E collects the nearby Duelist drop.
    if key == "f" and healingFlask.unlocked then
        healingFlask.use()
        return
    end

    if key == "e" and currentScene == "bloodfang_forest" then
        if healingFlask.tryPickup() then
            return
        end
    end

    -- DOOR INTERACTION
    if key == "e"
    and currentScene == "royal_court"
    and canInteractDoor then
        destinationSelectionOpen = true
        selectedDestination = 1
        return
    end

    -- KING INTERACTION
    if key == "e"
    and currentScene == "royal_court"
    and canInteract then
        kingDialogueOpen = true
        dialogueIndex = 1
        resetDialogueTextAnimation()
        return
    end

    -- DUNGEON CHEST INTERACTION
    if key == "e" and currentScene == "hill_dungeon" then
        if nearbyDungeonChest then
            startChestDialogue(nearbyDungeonChest)
        end
        return
    end

    -- ======================================
    -- COMBAT INPUT
    -- ======================================
    if currentScene == "bloodfang_forest"
    or currentScene == "hill_dungeon" then
        -- LIGHT ATTACK
        if key == "j" or key == "z" then
            if player.grounded then
                startAttack("base_combo")
            else
                startAttack("plunging_attack")
            end

            return
        end

        -- HEAVY ATTACK
        if key == "k" then
            if player.grounded then
                startAttack("heavy_thrust")
            end

            return
        end
    end

    -- JUMP / WALL-ASSISTED DOUBLE JUMP
    if key == "space" or key == "w" or key == "up" then
        performJump()
    end
end

-- ==========================================
-- TEXT INPUT
-- ==========================================

function love.textinput(text)
    if not nameInputActive then
        return
    end

    if #nameInputText < 18 then
        nameInputText = nameInputText .. text
    end
end

-- ==========================================
-- DRAW INTERACTION PROMPT
-- ==========================================

local function drawInteractionPrompt()
    if (not canInteract and not canInteractDoor)
    or kingDialogueOpen
    or destinationSelectionOpen then
        return
    end

    local iconWidth = 58
    local iconHeight = 58

    local drawX =
        player.x + player.width / 2 - iconWidth / 2

    local drawY =
        player.y - iconHeight - 12

    love.graphics.setColor(1, 1, 1, 1)

    love.graphics.draw(
        interactionIcon,
        drawX,
        drawY,
        0,
        iconWidth / interactionIcon:getWidth(),
        iconHeight / interactionIcon:getHeight()
    )
end

-- ==========================================
-- DRAW CONTAINED IMAGE
-- ==========================================

local function drawContained(image, x, y, w, h, flipX)
    if not image then
        return
    end

    local scale = math.min(
        w / image:getWidth(),
        h / image:getHeight()
    )

    local drawW = image:getWidth() * scale
    local drawH = image:getHeight() * scale

    love.graphics.setColor(1, 1, 1, 1)

    if flipX then
        love.graphics.draw(
            image,
            x + (w + drawW) / 2,
            y + (h - drawH) / 2,
            0,
            -scale,
            scale
        )
    else
        love.graphics.draw(
            image,
            x + (w - drawW) / 2,
            y + (h - drawH) / 2,
            0,
            scale,
            scale
        )
    end
end

-- ==========================================
-- DRAW KING DIALOGUE
-- ==========================================

local function drawKingDialogue()
    if not kingDialogueOpen then
        return
    end

    local playerBox = {
        x = 55, y = 225, w = 235, h = 175
    }

    local npcBox = {
        x = 670, y = 215, w = 235, h = 185
    }

    local textBox = {
        x = 130, y = 390, w = 700, h = 120
    }

    drawContained(
        playerDialoguePortrait,
        playerBox.x,
        playerBox.y,
        playerBox.w,
        playerBox.h,
        false
    )

    drawContained(
        kingPortrait,
        npcBox.x,
        npcBox.y,
        npcBox.w,
        npcBox.h,
        false
    )

    -- TEXTBOX BACKGROUND
    love.graphics.setColor(0.125, 0.125, 0.125, 1)

    love.graphics.rectangle(
        "fill",
        textBox.x,
        textBox.y,
        textBox.w,
        textBox.h
    )

    -- BORDER
    love.graphics.setColor(0.27, 0.27, 0.27, 1)

    love.graphics.rectangle(
        "line",
        textBox.x,
        textBox.y,
        textBox.w,
        textBox.h
    )

    -- SPEAKER NAME
    love.graphics.setFont(speakerFont)
    love.graphics.setColor(0.72, 0.72, 0.72, 1)

    love.graphics.print(
        speakerName,
        textBox.x + 24,
        textBox.y + 10
    )

    -- HEADER DIVIDER
    love.graphics.setColor(0.27, 0.27, 0.27, 1)

    love.graphics.line(
        textBox.x + 24,
        textBox.y + 34,
        textBox.x + textBox.w - 24,
        textBox.y + 34
    )

    -- NAME INPUT
    if nameInputActive then
        love.graphics.setFont(dialogueFont)
        love.graphics.setColor(0.88, 0.88, 0.88, 1)

        love.graphics.print(
            "What is your name?",
            textBox.x + 24,
            textBox.y + 43
        )

        love.graphics.setColor(0.35, 0.35, 0.35, 1)

        love.graphics.rectangle(
            "line",
            textBox.x + 24,
            textBox.y + 72,
            textBox.w - 48,
            28
        )

        love.graphics.setFont(dialogueFont)
        love.graphics.setColor(0.88, 0.88, 0.88, 1)

        love.graphics.print(
            nameInputText .. "_",
            textBox.x + 32,
            textBox.y + 73
        )

        love.graphics.setFont(promptFont)
        love.graphics.setColor(0.52, 0.52, 0.52, 1)

        love.graphics.printf(
            "ENTER TO CONFIRM",
            textBox.x + 16,
            textBox.y + textBox.h - 21,
            textBox.w - 32,
            "right"
        )

        love.graphics.setColor(1, 1, 1, 1)
        return
    end

    -- DIALOGUE TEXT: typewriter reveal with a subtle fade and slide-in.
    local fullLine = kingDialogue[dialogueIndex] or ""
    local displayedLine = dialoguePrefix(
        fullLine,
        dialogueVisibleCharacters
    )
    local introAlpha = math.min(1, dialogueLineIntro)
    local textOffsetY = (1 - introAlpha) * 3

    love.graphics.setFont(dialogueFont)
    love.graphics.setColor(0.89, 0.89, 0.89, introAlpha)

    love.graphics.printf(
        displayedLine,
        textBox.x + 24,
        textBox.y + 45 + textOffsetY,
        textBox.w - 48,
        "left"
    )

    -- Continue prompt appears only when the whole line is visible.
    love.graphics.setFont(promptFont)
    local totalCharacters = countDialogueCharacters(fullLine)
    if dialogueVisibleCharacters >= totalCharacters then
        local promptPulse = 0.48 + 0.10 * math.sin(love.timer.getTime() * 3)
        love.graphics.setColor(0.52, 0.52, 0.52, promptPulse)
        love.graphics.printf(
            "E / SPACE  —  CONTINUE",
            textBox.x + 16,
            textBox.y + textBox.h - 21,
            textBox.w - 32,
            "right"
        )
    else
        love.graphics.setColor(0.38, 0.38, 0.38, 0.8)
        love.graphics.printf(
            "...",
            textBox.x + 16,
            textBox.y + textBox.h - 21,
            textBox.w - 32,
            "right"
        )
    end

    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- DRAW DESTINATION MENU
-- ==========================================

local function drawDestinationSelection()
    if not destinationSelectionOpen then
        return
    end

    love.graphics.setColor(0, 0, 0, 0.72)

    love.graphics.rectangle(
        "fill",
        0,
        0,
        screenWidth,
        screenHeight
    )

    local panelX = 260
    local panelY = 145
    local panelW = 440
    local panelH = 250

    love.graphics.setColor(0, 0, 0, 1)

    love.graphics.rectangle(
        "fill",
        panelX,
        panelY,
        panelW,
        panelH
    )

    -- TITLE
    love.graphics.setFont(dialogueFont)
    love.graphics.setColor(0.78, 0.78, 0.78, 1)

    love.graphics.printf(
        "SELECT DESTINATION",
        panelX + 20,
        panelY + 30,
        panelW - 40,
        "center"
    )

    -- OPTIONS
    love.graphics.setFont(dialogueFont)

    for i, destination in ipairs(destinations) do
        local optionY = panelY + 105 + (i - 1) * 42

        if i == selectedDestination then
            love.graphics.setColor(0.78, 0.78, 0.78, 1)

            love.graphics.printf(
                "> " .. destination .. " <",
                panelX + 20,
                optionY,
                panelW - 40,
                "center"
            )
        else
            love.graphics.setColor(1, 1, 1, 1)

            love.graphics.printf(
                destination,
                panelX + 20,
                optionY,
                panelW - 40,
                "center"
            )
        end
    end

    -- CONTROLS
    love.graphics.setFont(promptFont)
    love.graphics.setColor(0.52, 0.52, 0.52, 1)

    love.graphics.printf(
        "E / ENTER: CONFIRM       ESC: BACK",
        panelX + 15,
        panelY + panelH - 38,
        panelW - 30,
        "center"
    )

    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- DRAW NOTIFICATION
-- ==========================================

local function drawItemNotification()
    if notificationTimer <= 0 then
        return
    end

    local boxWidth = 250
    local boxHeight = 64

    local x = screenWidth - boxWidth - 20
    local y = 25

    local fadeIn = math.min(
        1,
        (notificationDuration - notificationTimer) / 0.25
    )

    local fadeOut = math.min(
        1,
        notificationTimer / 0.35
    )

    local alpha = math.min(fadeIn, fadeOut)

    -- BACKGROUND
    love.graphics.setColor(
        0.10,
        0.10,
        0.10,
        0.96 * alpha
    )

    love.graphics.rectangle(
        "fill",
        x,
        y,
        boxWidth,
        boxHeight
    )

    -- BORDER
    love.graphics.setColor(
        0.27,
        0.27,
        0.27,
        alpha
    )

    love.graphics.rectangle(
        "line",
        x,
        y,
        boxWidth,
        boxHeight
    )

    -- HEADING
    love.graphics.setFont(notificationTitleFont)
    love.graphics.setColor(0.55, 0.55, 0.55, alpha)

    love.graphics.print(
        notificationHeading,
        x + 15,
        y + 10
    )

    -- MESSAGE
    love.graphics.setFont(notificationTextFont)
    love.graphics.setColor(0.90, 0.90, 0.90, alpha)

    love.graphics.print(
        itemNotification,
        x + 15,
        y + 31
    )

    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- DRAW PLAYER
-- ==========================================

local function drawPlayer()
    local normalScale = 0.34

    local drawX =
        player.x + player.width / 2

    -- ATTACK ANIMATION
    if attackState.name then
        local attackAnimation =
            attackAnimations[attackState.name]

        local quad =
            attackAnimation.quads[attackState.frame]

        local bounds =
            attackAnimation.bounds[attackState.frame]

        if not attackAnimation.image or not quad or not bounds then
            return
        end

        -- Match attack visible height to the current normal animation.
        local normalBounds =
            normalFrameBounds[currentAnimation][frame]

        local normalSprite =
            animations[currentAnimation][frame]

        if not normalBounds or not normalSprite then
            return
        end

        local targetVisibleHeight =
            normalBounds.height * normalScale

        local attackScale =
            targetVisibleHeight / math.max(bounds.height, 1)

        -- Anchor on the visible bottom of the attack frame.
        local idleOffset =
            currentAnimation == "idle" and 5 or 0

        local drawY =
            player.y + player.height + idleOffset

        local visibleCenterX =
            bounds.x + bounds.width / 2

        local visibleBottomY =
            bounds.y + bounds.height

        love.graphics.setColor(1, 1, 1, 1)

        love.graphics.draw(
            attackAnimation.image,
            quad,
            drawX,
            drawY,
            0,
            attackScale * attackState.facing,
            attackScale,
            visibleCenterX,
            visibleBottomY
        )

        return
    end

    -- NORMAL ANIMATION
    local sprite =
        animations[currentAnimation][frame]

    if not sprite then
        return
    end

    local spriteHeight =
        sprite:getHeight() * normalScale

    local idleOffset =
        currentAnimation == "idle" and 5 or 0

    local drawY =
        player.y + player.height -
        spriteHeight + idleOffset

    love.graphics.setColor(1, 1, 1, 1)

    love.graphics.draw(
        sprite,
        drawX,
        drawY,
        0,
        normalScale * player.facing,
        normalScale,
        sprite:getWidth() / 2,
        0
    )
end

-- ==========================================
-- DRAW BLOODFANG WALL
-- ==========================================

local function drawForestWall(wall)
    local x = wall.x
    local y = wall.y
    local w = wall.width
    local h = wall.height

    if wallTexture then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(
            wallTexture,
            x,
            y,
            0,
            w / wallTexture:getWidth(),
            h / wallTexture:getHeight()
        )
    else
        -- Fallback if the optional wall texture is missing.
        love.graphics.setColor(0.25, 0.25, 0.27, 1)
        love.graphics.rectangle("fill", x, y, w, h)
        love.graphics.setColor(0.14, 0.14, 0.16, 1)
        love.graphics.rectangle("fill", x + w - 7, y + 4, 7, h - 4)
        love.graphics.rectangle("fill", x - 3, y - 5, w + 6, 7)
        love.graphics.setColor(0.10, 0.10, 0.12, 1)
        love.graphics.rectangle("line", x, y, w, h)
        love.graphics.setColor(0.39, 0.37, 0.40, 0.8)
        for lineY = y + 38, y + h - 20, 39 do
            love.graphics.line(x + 3, lineY, x + w - 9, lineY)
        end
    end

    -- Dark top edge makes the platform lip readable.
    love.graphics.setColor(0.10, 0.10, 0.12, 0.9)
    love.graphics.rectangle("fill", x - 2, y - 4, w + 4, 4)
    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- ORNAMENTAL PLAYER HUD
-- ==========================================

local function drawPlayerHUD()
    local healthRatio = math.max(
        0,
        math.min(1, playerHealth / math.max(playerMaxHealth, 1))
    )

    local staminaRatio = math.max(
        0,
        math.min(1, playerStamina / math.max(playerMaxStamina, 1))
    )

    if hudHealthStaminaArt then
        local x = 14
        local y = 12
        local scale = 0.34

        -- Draw the complete ornamental frame first.
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(
            hudHealthStaminaArt,
            x,
            y,
            0,
            scale,
            scale
        )

        local barX = x + 232 * scale
        local barWidth = 535 * scale

        -- Cover only unused bar interiors; keep the steel frame untouched.
        local function coverEmptyBar(ratio, barY, barHeight)
            local emptyWidth = barWidth * (1 - ratio)
            if emptyWidth <= 0 then
                return
            end

            love.graphics.setColor(0.025, 0.030, 0.038, 0.98)
            love.graphics.rectangle(
                "fill",
                barX + barWidth * ratio,
                barY,
                emptyWidth,
                barHeight
            )
        end

        coverEmptyBar(healthRatio, y + 68 * scale, 30 * scale)
        coverEmptyBar(staminaRatio, y + 130 * scale, 29 * scale)

        -- Cool silver readouts, aligned within the right end of each bar.
        love.graphics.setFont(hudValueFont)
        love.graphics.setColor(0.88, 0.90, 0.94, 1)
        love.graphics.printf(
            tostring(playerHealth) .. "/" .. tostring(playerMaxHealth),
            barX + barWidth - 57,
            y + 69 * scale,
            49,
            "right"
        )
        love.graphics.printf(
            tostring(math.floor(playerStamina + 0.5)) ..
                "/" .. tostring(playerMaxStamina),
            barX + barWidth - 57,
            y + 131 * scale,
            49,
            "right"
        )

        -- Place the inventory key hint below the frame, not across its border.
        local hintY = y + 216 * scale + 4
        local keyX = x + 14
        local keySize = 16

        love.graphics.setColor(0.035, 0.040, 0.050, 0.88)
        love.graphics.rectangle(
            "fill", keyX, hintY, keySize, keySize, 3, 3
        )
        love.graphics.setColor(0.57, 0.62, 0.70, 0.95)
        love.graphics.rectangle(
            "line", keyX, hintY, keySize, keySize, 3, 3
        )

        love.graphics.setFont(hudHintFont)
        love.graphics.setColor(0.88, 0.90, 0.94, 1)
        love.graphics.printf("I", keyX, hintY + 1, keySize, "center")
        love.graphics.print(
            "INVENTORY",
            keyX + keySize + 7,
            hintY + 2
        )

        healingFlask.drawHUD()
        love.graphics.setColor(1, 1, 1, 1)
        return
    end

    -- Fallback if the ornamental HUD image is missing.
    local x = 22
    local y = 22
    local width = 190
    local height = 12
    local healthBarY = y + 22
    local staminaBarY = healthBarY + 40

    love.graphics.setFont(promptFont)
    love.graphics.setColor(0.84, 0.87, 0.91, 1)
    love.graphics.print("HEALTH", x, y)
    love.graphics.setColor(0.025, 0.030, 0.038, 0.92)
    love.graphics.rectangle("fill", x, healthBarY, width, height)
    love.graphics.setColor(0.55, 0.16, 0.14, 1)
    love.graphics.rectangle("fill", x, healthBarY, width * healthRatio, height)

    love.graphics.setColor(0.78, 0.82, 0.88, 1)
    love.graphics.print("STAMINA", x, staminaBarY - 18)
    love.graphics.setColor(0.025, 0.030, 0.038, 0.92)
    love.graphics.rectangle("fill", x, staminaBarY, width, height)
    love.graphics.setColor(0.43, 0.43, 0.25, 1)
    love.graphics.rectangle("fill", x, staminaBarY, width * staminaRatio, height)

    love.graphics.setColor(0.88, 0.90, 0.94, 1)
    love.graphics.print(
        tostring(playerHealth) .. " / " .. tostring(playerMaxHealth),
        x + width + 10,
        healthBarY - 3
    )
    love.graphics.print(
        tostring(math.floor(playerStamina + 0.5)) ..
            " / " .. tostring(playerMaxStamina),
        x + width + 10,
        staminaBarY - 3
    )
    love.graphics.setFont(hudHintFont)
    love.graphics.print("I  INVENTORY", x + 14, y + 112)
    healingFlask.drawHUD()
    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- DRAW DUNGEON CHESTS
-- ==========================================

local function drawDungeonSkeleton(skeleton)
    local x = skeleton.x + skeleton.width / 2
    local y = skeleton.groundY
    local frames = dungeonSkeletonAnimations[skeleton.state]
        or dungeonSkeletonAnimations.idle
    local sprite = frames and frames[skeleton.animFrame]
        or (frames and frames[1])

    -- The cropped frames share one canvas and one baseline, so every state
    -- stays planted on the same floor point (including the death pose).
    local drawW, drawH = 108, 86
    if sprite then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(
            sprite,
            x,
            y,
            0,
            (drawW / sprite:getWidth()) * skeleton.facing,
            drawH / sprite:getHeight(),
            sprite:getWidth() / 2,
            sprite:getHeight() - 3
        )
    else
        love.graphics.setColor(0.72, 0.70, 0.64, 1)
        love.graphics.rectangle(
            "fill",
            skeleton.x + 14,
            y - skeleton.height,
            20,
            skeleton.height,
            5,
            5
        )
        love.graphics.setColor(1, 1, 1, 1)
    end

    if skeleton.alive and skeleton.hp < skeleton.maxHp then
        local barW = 54
        local barX = x - barW / 2
        local barY = y - drawH - 9
        love.graphics.setColor(0.08, 0.07, 0.07, 0.9)
        love.graphics.rectangle("fill", barX, barY, barW, 5)
        love.graphics.setColor(0.68, 0.16, 0.14, 1)
        love.graphics.rectangle(
            "fill",
            barX,
            barY,
            barW * (skeleton.hp / skeleton.maxHp),
            5
        )
        love.graphics.setColor(1, 1, 1, 1)
    end
end

local function drawDungeonChest(chest)
    local sprite = chest.opened and chestWorldOpen or chestWorldClosed

    if not sprite then
        -- Keep the old simple chest as a fallback if an asset is missing.
        local x = chest.x - chest.width / 2
        local y = chest.groundY - chest.height
        love.graphics.setColor(0.10, 0.075, 0.055, 1)
        love.graphics.rectangle("fill", x, y + 11, chest.width, chest.height - 11, 3, 3)
        love.graphics.setColor(0.43, 0.43, 0.42, 1)
        love.graphics.rectangle("line", x, y, chest.width, chest.height, 3, 3)
        love.graphics.setColor(1, 1, 1, 1)
        return
    end

    -- Keep both states at the same width and ground anchor. The open lid
    -- naturally extends higher because its source illustration is taller.
    local targetWidth = 88
    local scale = targetWidth / sprite:getWidth()
    local targetHeight = sprite:getHeight() * scale
    local drawX = chest.x - targetWidth / 2
    -- Nudge the sprite down to sit flush on the dungeon floor.
    local groundOffset = 7
    local drawY = chest.groundY - targetHeight + groundOffset

    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(sprite, drawX, drawY, 0, scale, scale)
end

local function drawDungeonChestPrompt()
    if not nearbyDungeonChest then
        return
    end

    love.graphics.setFont(promptFont)
    love.graphics.setColor(0.92, 0.89, 0.80, 1)
    love.graphics.printf(
        "E  -  EXAMINE CHEST",
        nearbyDungeonChest.x - 105,
        nearbyDungeonChest.groundY - nearbyDungeonChest.height - 31,
        210,
        "center"
    )
    love.graphics.setColor(1, 1, 1, 1)
end

local function drawChestDialogueUI()
    if not chestDialogue.active then
        return
    end

    -- Fade the dungeon away and present the chest as a brief cinematic shot.
    love.graphics.setColor(0.008, 0.009, 0.012, 0.94)
    love.graphics.rectangle("fill", 0, 0, screenWidth, screenHeight)

    love.graphics.setColor(0.045, 0.041, 0.036, 0.75)
    love.graphics.rectangle("fill", 150, 8, 660, 345)
    love.graphics.setColor(0.24, 0.22, 0.19, 0.75)
    love.graphics.rectangle("line", 150, 8, 660, 345)

    local illustration = chestClosedIllustration
    if chestDialogue.phase == "found" then
        illustration = chestOpenIllustration
    end

    if illustration then
        drawContained(illustration, 166, 13, 628, 335, false)
    elseif chestDialogue.chest then
        -- Safe fallback if either illustration file is missing.
        drawDungeonChest(chestDialogue.chest)
    end

    -- Bottom visual-novel dialogue box.
    local boxX, boxY, boxW, boxH = 42, 362, 876, 166
    love.graphics.setColor(0.035, 0.034, 0.032, 0.98)
    love.graphics.rectangle("fill", boxX, boxY, boxW, boxH)
    love.graphics.setColor(0.34, 0.31, 0.26, 1)
    love.graphics.rectangle("line", boxX, boxY, boxW, boxH)
    love.graphics.setColor(0.20, 0.19, 0.17, 1)
    love.graphics.line(boxX + 22, boxY + 34, boxX + boxW - 22, boxY + 34)

    love.graphics.setFont(speakerFont)
    love.graphics.setColor(0.76, 0.70, 0.58, 1)
    love.graphics.print("YOU", boxX + 24, boxY + 9)

    local displayedText = dialoguePrefix(
        chestDialogue.message,
        chestDialogue.visibleCharacters
    )
    love.graphics.setFont(dialogueFont)
    love.graphics.setColor(0.91, 0.90, 0.87, 1)
    love.graphics.printf(
        displayedText,
        boxX + 24,
        boxY + 45,
        boxW - 48,
        "left"
    )

    if chestDialogue.phase == "choice" then
        local choices = { "Open it", "Leave it alone" }
        for index, label in ipairs(choices) do
            local choiceY = boxY + 97 + (index - 1) * 23
            if chestDialogue.selectedChoice == index then
                love.graphics.setColor(0.24, 0.20, 0.14, 0.75)
                love.graphics.rectangle("fill", boxX + 22, choiceY - 2, 220, 22)
                love.graphics.setColor(0.91, 0.77, 0.49, 1)
            else
                love.graphics.setColor(0.68, 0.67, 0.63, 1)
            end
            love.graphics.setFont(promptFont)
            love.graphics.print(
                (chestDialogue.selectedChoice == index and ">  " or "   ") .. label,
                boxX + 34,
                choiceY
            )
        end

        love.graphics.setFont(hudHintFont)
        love.graphics.setColor(0.60, 0.58, 0.53, 1)
        love.graphics.printf(
            "UP / DOWN  SELECT       E  CONFIRM",
            boxX + 250,
            boxY + boxH - 23,
            boxW - 275,
            "right"
        )
    elseif chestDialogue.phase == "opening" then
        love.graphics.setFont(hudHintFont)
        love.graphics.setColor(0.56, 0.53, 0.47, 0.8)
        love.graphics.printf(
            "...",
            boxX + 20,
            boxY + boxH - 23,
            boxW - 40,
            "right"
        )
    else
        love.graphics.setFont(hudHintFont)
        love.graphics.setColor(0.69, 0.65, 0.57, 1)
        love.graphics.printf(
            "E  /  SPACE  —  CONTINUE",
            boxX + 20,
            boxY + boxH - 23,
            boxW - 40,
            "right"
        )
    end

    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- DRAW INVENTORY
-- ==========================================

local function drawInventoryUI()
    if not inventoryOpen then
        return
    end

    local category = inventoryCategories[selectedInventoryCategory]
    local entries = getInventoryEntries()
    local selectedEntry = entries[selectedInventoryItem]

    -- DS3-inspired slate overlay and framed menu.
    love.graphics.setColor(0.008, 0.010, 0.015, 0.86)
    love.graphics.rectangle("fill", 0, 0, screenWidth, screenHeight)

    local panelX, panelY = 34, 30
    local panelW, panelH = 892, 480

    love.graphics.setColor(0.035, 0.043, 0.055, 0.985)
    love.graphics.rectangle("fill", panelX, panelY, panelW, panelH)
    love.graphics.setColor(0.34, 0.38, 0.44, 1)
    love.graphics.rectangle("line", panelX, panelY, panelW, panelH)
    love.graphics.setColor(0.15, 0.18, 0.23, 1)
    love.graphics.rectangle("line", panelX + 5, panelY + 5, panelW - 10, panelH - 10)

    -- Header.
    love.graphics.setFont(dialogueFont)
    love.graphics.setColor(0.88, 0.88, 0.85, 1)
    love.graphics.print("INVENTORY", panelX + 27, panelY + 18)

    love.graphics.setFont(promptFont)
    love.graphics.setColor(0.57, 0.60, 0.64, 1)
    love.graphics.printf(
        "THE MESSENGER'S BELONGINGS",
        panelX + 510,
        panelY + 27,
        345,
        "right"
    )

    love.graphics.setColor(0.37, 0.40, 0.45, 0.95)
    love.graphics.line(panelX + 24, panelY + 62, panelX + panelW - 24, panelY + 62)

    -- Three framed sections: category navigation, item grid, and item details.
    local sectionY = panelY + 79
    local sectionH = 333
    local categoryX, categoryW = panelX + 22, 166
    local gridX, gridW = panelX + 204, 418
    local detailX, detailW = panelX + 638, 230

    local function drawSection(x, y, w, h)
        love.graphics.setColor(0.020, 0.026, 0.036, 0.92)
        love.graphics.rectangle("fill", x, y, w, h)
        love.graphics.setColor(0.22, 0.26, 0.32, 1)
        love.graphics.rectangle("line", x, y, w, h)
    end

    drawSection(categoryX, sectionY, categoryW, sectionH)
    drawSection(gridX, sectionY, gridW, sectionH)
    drawSection(detailX, sectionY, detailW, sectionH)

    -- Category list.
    love.graphics.setFont(speakerFont)
    love.graphics.setColor(0.63, 0.66, 0.70, 1)
    love.graphics.print("CATEGORIES", categoryX + 14, sectionY + 15)

    for i, name in ipairs(inventoryCategories) do
        local rowY = sectionY + 55 + (i - 1) * 61
        local selected = i == selectedInventoryCategory

        if selected then
            love.graphics.setColor(0.22, 0.20, 0.15, 0.82)
            love.graphics.rectangle("fill", categoryX + 8, rowY - 8, categoryW - 16, 43)
            love.graphics.setColor(0.68, 0.55, 0.32, 1)
            love.graphics.rectangle("fill", categoryX + 8, rowY - 8, 3, 43)
            love.graphics.setColor(0.90, 0.86, 0.76, 1)
        else
            love.graphics.setColor(0.67, 0.70, 0.74, 1)
        end

        love.graphics.setFont(promptFont)
        love.graphics.print(name, categoryX + 22, rowY + 3)
        love.graphics.setFont(hudHintFont)
        love.graphics.setColor(0.43, 0.47, 0.53, 1)
        love.graphics.printf(tostring(i), categoryX + categoryW - 29, rowY + 5, 14, "right")
    end

    -- Item grid heading and count.
    love.graphics.setFont(speakerFont)
    love.graphics.setColor(0.82, 0.83, 0.84, 1)
    love.graphics.print(string.upper(category), gridX + 15, sectionY + 14)
    love.graphics.setFont(hudHintFont)
    love.graphics.setColor(0.55, 0.59, 0.64, 1)
    love.graphics.printf(
        string.format("%02d ENTRIES", #entries),
        gridX + gridW - 104,
        sectionY + 19,
        88,
        "right"
    )

    love.graphics.setColor(0.25, 0.29, 0.34, 1)
    love.graphics.line(gridX + 13, sectionY + 44, gridX + gridW - 13, sectionY + 44)

    local columns = 4
    local rows = 3
    local tileW, tileH = 91, 78
    local gapX, gapY = 7, 9
    local tilesX = gridX + 13
    local tilesY = sectionY + 57
    local pageSize = columns * rows
    local pageStart = math.floor((selectedInventoryItem - 1) / pageSize) * pageSize + 1

    if #entries == 0 then
        love.graphics.setFont(dialogueFont)
        love.graphics.setColor(0.53, 0.57, 0.63, 1)
        love.graphics.printf(
            category == "Equipment" and "NO EQUIPMENT" or "NOTHING CARRIED",
            gridX + 18,
            sectionY + 130,
            gridW - 36,
            "center"
        )
        love.graphics.setFont(promptFont)
        love.graphics.setColor(0.48, 0.52, 0.58, 1)
        local emptyMessage = category == "Equipment"
            and "Equipment slots will appear here once equipment is added."
            or "This section is currently empty."
        love.graphics.printf(
            emptyMessage,
            gridX + 48,
            sectionY + 169,
            gridW - 96,
            "center"
        )
    else
        local visibleCount = math.min(pageSize, #entries - pageStart + 1)
        for visibleIndex = 1, visibleCount do
            local entryIndex = pageStart + visibleIndex - 1
            local entry = entries[entryIndex]
            local cell = visibleIndex - 1
            local column = cell % columns
            local row = math.floor(cell / columns)
            local x = tilesX + column * (tileW + gapX)
            local y = tilesY + row * (tileH + gapY)
            local selected = entryIndex == selectedInventoryItem

            love.graphics.setColor(
                selected and 0.17 or 0.055,
                selected and 0.16 or 0.067,
                selected and 0.13 or 0.082,
                1
            )
            love.graphics.rectangle("fill", x, y, tileW, tileH, 2, 2)

            love.graphics.setColor(
                selected and 0.72 or 0.27,
                selected and 0.60 or 0.31,
                selected and 0.38 or 0.37,
                1
            )
            love.graphics.rectangle("line", x, y, tileW, tileH, 2, 2)

            -- Simple engraved placeholder icon; actual item art can replace it later.
            local iconSize = 39
            local iconX = x + (tileW - iconSize) / 2
            local iconY = y + 5
            love.graphics.setColor(0.025, 0.032, 0.043, 1)
            love.graphics.rectangle("fill", iconX, iconY, iconSize, iconSize)
            love.graphics.setColor(0.34, 0.37, 0.41, 1)
            love.graphics.rectangle("line", iconX, iconY, iconSize, iconSize)
            love.graphics.setFont(dialogueFont)
            love.graphics.setColor(selected and 0.87 or 0.64, selected and 0.79 or 0.68, selected and 0.62 or 0.73, 1)
            love.graphics.printf(
                string.upper(string.sub(entry.name, 1, 1)),
                iconX,
                iconY + 7,
                iconSize,
                "center"
            )

            love.graphics.setFont(hudHintFont)
            love.graphics.setColor(selected and 0.93 or 0.72, selected and 0.90 or 0.74, selected and 0.82 or 0.77, 1)
            local tileLabel = entry.name
            if #tileLabel > 15 then
                tileLabel = tileLabel:sub(1, 13) .. ".."
            end
            love.graphics.printf(tileLabel, x + 3, y + 49, tileW - 6, "center")

            if entry.amount and entry.amount > 1 then
                love.graphics.setColor(0.91, 0.85, 0.69, 1)
                love.graphics.printf("x" .. tostring(entry.amount), x + tileW - 32, y + 3, 27, "right")
            end
        end
    end

    -- Page indicator for larger inventories.
    if #entries > pageSize then
        local currentPage = math.floor((selectedInventoryItem - 1) / pageSize) + 1
        local totalPages = math.ceil(#entries / pageSize)
        love.graphics.setFont(hudHintFont)
        love.graphics.setColor(0.55, 0.59, 0.64, 1)
        love.graphics.printf(
            "PAGE " .. currentPage .. " / " .. totalPages,
            gridX + 10,
            sectionY + sectionH - 22,
            gridW - 20,
            "center"
        )
    end

    -- Selected-item details.
    love.graphics.setFont(speakerFont)
    love.graphics.setColor(0.82, 0.83, 0.84, 1)
    love.graphics.print("ITEM DETAILS", detailX + 14, sectionY + 14)
    love.graphics.setColor(0.25, 0.29, 0.34, 1)
    love.graphics.line(detailX + 13, sectionY + 44, detailX + detailW - 13, sectionY + 44)

    if selectedEntry then
        local iconSize = 72
        local iconX = detailX + (detailW - iconSize) / 2
        local iconY = sectionY + 59

        love.graphics.setColor(0.025, 0.032, 0.043, 1)
        love.graphics.rectangle("fill", iconX, iconY, iconSize, iconSize)
        love.graphics.setColor(0.56, 0.48, 0.34, 1)
        love.graphics.rectangle("line", iconX, iconY, iconSize, iconSize)
        love.graphics.setFont(dialogueFont)
        love.graphics.setColor(0.86, 0.79, 0.65, 1)
        love.graphics.printf(
            string.upper(string.sub(selectedEntry.name, 1, 1)),
            iconX,
            iconY + 17,
            iconSize,
            "center"
        )

        love.graphics.setFont(speakerFont)
        love.graphics.setColor(0.91, 0.89, 0.84, 1)
        love.graphics.printf(
            selectedEntry.name,
            detailX + 12,
            sectionY + 142,
            detailW - 24,
            "center"
        )

        love.graphics.setFont(hudHintFont)
        love.graphics.setColor(0.67, 0.62, 0.51, 1)
        love.graphics.printf(
            selectedEntry.kind,
            detailX + 12,
            sectionY + 168,
            detailW - 24,
            "center"
        )

        love.graphics.setColor(0.25, 0.29, 0.34, 1)
        love.graphics.line(detailX + 15, sectionY + 191, detailX + detailW - 15, sectionY + 191)

        love.graphics.setFont(hudHintFont)
        love.graphics.setColor(0.58, 0.62, 0.68, 1)
        love.graphics.print("DESCRIPTION", detailX + 15, sectionY + 204)

        love.graphics.setFont(promptFont)
        love.graphics.setColor(0.79, 0.80, 0.81, 1)
        love.graphics.printf(
            selectedEntry.description,
            detailX + 15,
            sectionY + 226,
            detailW - 30,
            "left"
        )

        if selectedEntry.amount then
            love.graphics.setFont(hudHintFont)
            love.graphics.setColor(0.82, 0.77, 0.65, 1)
            love.graphics.print(
                "QUANTITY   x" .. tostring(selectedEntry.amount),
                detailX + 15,
                sectionY + sectionH - 35
            )
        end
    else
        love.graphics.setFont(promptFont)
        love.graphics.setColor(0.56, 0.60, 0.66, 1)
        love.graphics.printf(
            category == "Equipment"
                and "No equipment is currently equipped."
                or "Select an item to view its description.",
            detailX + 18,
            sectionY + 135,
            detailW - 36,
            "center"
        )
    end

    -- Control hints.
    love.graphics.setFont(hudHintFont)
    love.graphics.setColor(0.68, 0.70, 0.73, 1)
    love.graphics.printf(
        "Q / E  CATEGORY       ARROWS  SELECT       1 - 4  QUICK CATEGORY       I / ESC  CLOSE",
        panelX + 20,
        panelY + panelH - 31,
        panelW - 40,
        "center"
    )

    love.graphics.setColor(1, 1, 1, 1)
end

local function drawDeathScreen()
    if not playerDead then
        return
    end

    love.graphics.setColor(0, 0, 0, 0.76)
    love.graphics.rectangle("fill", 0, 0, screenWidth, screenHeight)

    love.graphics.setFont(dialogueFont)
    love.graphics.setColor(0.88, 0.88, 0.88, 1)
    love.graphics.printf(
        "YOU DIED",
        0,
        screenHeight / 2 - 35,
        screenWidth,
        "center"
    )

    love.graphics.setFont(promptFont)
    love.graphics.setColor(0.58, 0.58, 0.58, 1)
    love.graphics.printf(
        "PRESS R TO TRY AGAIN",
        0,
        screenHeight / 2 + 12,
        screenWidth,
        "center"
    )

    love.graphics.setColor(1, 1, 1, 1)
end

-- ==========================================
-- DRAW GAME
-- ==========================================

function love.draw()
    love.graphics.clear(0.07, 0.07, 0.09)

    -- ======================================
    -- BLOODFANG FOREST
    -- ======================================
    if currentScene == "bloodfang_forest" then
        love.graphics.push()

        -- CAMERA + SHAKE TRANSFORM
        love.graphics.translate(
            -camera.x + camera.shakeX,
            camera.shakeY
        )

        -- BACKGROUND: TWO DIFFERENT IMAGE SECTIONS SIDE BY SIDE.
        -- Bloodfang1.png comes first; Bloodfang2.jpg begins immediately
        -- after it and already contains the cave entrance.
        love.graphics.setColor(1, 1, 1, 1)

        love.graphics.draw(
            forestBackground,
            0,
            0,
            0,
            forestScale,
            forestScale
        )

        love.graphics.draw(
            forestBackgroundEnd,
            forestTileWidth,
            0,
            0,
            forestScale,
            forestScale
        )

        -- TWO WALL-JUMP OBSTACLES
        for _, wall in ipairs(forestWalls) do
            drawForestWall(wall)
        end

        -- The Duelist's flask remains at the place where he fell.
        healingFlask.drawDrop()

        -- WORLD ACTORS: draw enemies behind or in front by X position.
        for _, enemy in ipairs(bandits) do
            if enemy.alive and enemy.x < player.x then
                enemy:draw()
            end
        end
        if duelist and duelist.alive and duelist.x < player.x then
            duelist:draw()
        end

        drawPlayer()

        for _, enemy in ipairs(bandits) do
            if enemy.alive and enemy.x >= player.x then
                enemy:draw()
            end
        end
        if duelist and duelist.alive and duelist.x >= player.x then
            duelist:draw()
        end

        love.graphics.pop()

        -- UI DOES NOT SHAKE
        drawPlayerHUD()

        if inventoryOpen then
            drawInventoryUI()
            return
        end

        if duelist then
            duelist:drawHUD(screenWidth, promptFont)
        end
        drawItemNotification()
        drawDeathScreen()
        drawSceneFade()

        return
    end

    -- ======================================
    -- HILL DUNGEON
    -- ======================================
    if currentScene == "hill_dungeon" then
        local dungeonBackground = dungeonBackgrounds[currentDungeonArea]
            or (currentDungeonArea == 3 and dungeonBackgrounds[2])

        if dungeonBackground then
            local scale = screenHeight / dungeonBackground:getHeight()
            local drawWidth = dungeonBackground:getWidth() * scale
            local drawX = (screenWidth - drawWidth) / 2

            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.draw(
                dungeonBackground,
                drawX,
                0,
                0,
                scale,
                scale
            )
        else
            love.graphics.setColor(0.035, 0.04, 0.055, 1)
            love.graphics.rectangle("fill", 0, 0, screenWidth, screenHeight)
            love.graphics.setFont(promptFont)
            love.graphics.setColor(0.85, 0.86, 0.90, 1)
            love.graphics.printf(
                "Dungeon background missing: " ..
                    tostring(dungeonBackgroundPaths[currentDungeonArea]),
                30,
                screenHeight / 2,
                screenWidth - 60,
                "center"
            )
        end

        -- Skeletons are drawn in the room before the player for correct depth layering.
        for _, skeleton in ipairs(dungeonSkeletons) do
            if skeleton.area == currentDungeonArea then
                drawDungeonSkeleton(skeleton)
            end
        end

        -- Area chests are drawn in the room before the player.
        for _, chest in ipairs(dungeonChests) do
            if chest.area == currentDungeonArea then
                drawDungeonChest(chest)
            end
        end

        if currentDungeonArea == dungeonBoss.area then
            drawDungeonBoss()
        end

        drawPlayer()
        drawPlayerHUD()
        drawDungeonBossHUD()

        -- Small location label keeps the two connected rooms identifiable.
        love.graphics.setFont(promptFont)
        love.graphics.setColor(0.82, 0.83, 0.86, 0.82)
        love.graphics.print(
            "HILL DUNGEON  /  " .. (dungeonAreaNames[currentDungeonArea] or "UNKNOWN AREA"),
            screenWidth - 360,
            18
        )
        love.graphics.setColor(1, 1, 1, 1)

        if inventoryOpen then
            drawInventoryUI()
        elseif chestDialogue.active then
            drawChestDialogueUI()
        else
            drawDungeonChestPrompt()
            drawItemNotification()
            drawDeathScreen()
        end

        drawSceneFade()
        love.graphics.setColor(1, 1, 1, 1)
        return
    end

    -- ======================================
    -- ROYAL COURT
    -- ======================================
    love.graphics.setColor(1, 1, 1, 1)

    love.graphics.draw(
        background,
        0,
        0,
        0,
        backgroundScaleX,
        backgroundScaleY
    )

    -- DESTINATION MENU
    if destinationSelectionOpen then
        drawDestinationSelection()
        drawItemNotification()
        return
    end

    -- KING DIALOGUE
    if kingDialogueOpen then
        drawKingDialogue()
        return
    end

    -- PLAYER
    drawPlayer()

    -- INTERACTION PROMPT
    drawInteractionPrompt()

    -- HUD is visible in the Royal Court as well as Bloodfang Forest.
    drawPlayerHUD()

    if inventoryOpen then
        drawInventoryUI()
        return
    end

    -- NOTIFICATION
    drawItemNotification()
    drawSceneFade()
end

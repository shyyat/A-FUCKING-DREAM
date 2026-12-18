-- ==========================================
-- BLIND MIRROR - BLOODFANG BANDIT
-- Fast hostile duelist with dash and shadow-pulse attacks.
-- Receives damage from the player's existing J/K/plunge attacks.
-- ==========================================

local Duelist = {}
Duelist.__index = Duelist

local SPRITE_PATH = "Assets/enemy/duelist/duelist_spritesheet.png"

-- The generated sheet is a uniform 6-column x 4-row grid.
local COLUMNS = 6
local ROWS = 4
local FRAME_W = 256
local FRAME_H = 256
local FRAMES_PER_ROW = 6

local IDLE_ROW = 1
local RUN_ROW = 2
local DASH_ROW = 3
local RECOVER_ROW = 4

local VISIBLE_HEIGHT = 72
local ALPHA_THRESHOLD = 0.025

local DETECTION_DISTANCE = 430
local APPROACH_SPEED = 178
local DASH_SPEED = 520
local DASH_DURATION = 0.30
local DASH_COOLDOWN = 1.15
local DASH_DAMAGE = 18

local PULSE_RANGE = 108
local PULSE_WINDUP = 0.32
local PULSE_COOLDOWN = 1.45
local PULSE_DAMAGE = 16

local RECOVERY_TIME = 0.38
local CLOSE_GAP = 58
local DASH_START_DISTANCE = 86
local MAX_HEALTH = 100

-- The final Bandit commits to a readable three-part combo, then has a
-- punishable recovery window before he can begin another sequence.
local COMBO_START_RANGE = 178
local COMBO_FIRST_DASH_SPEED = 540
local COMBO_SECOND_DASH_SPEED = 625
local COMBO_FIRST_DASH_TIME = 0.23
local COMBO_SECOND_DASH_TIME = 0.25
local COMBO_FIRST_DAMAGE = 10
local COMBO_SECOND_DAMAGE = 12
local COMBO_CHAIN_PAUSE = 0.22
local COMBO_FINISH_WINDUP = 0.38
local COMBO_FINISH_RANGE = 112
local COMBO_FINISH_DAMAGE = 17
local COMBO_RECOVERY_TIME = 1.35
local COMBO_COOLDOWN = 1.55

-- Readable mid-range dark-energy attack. The projectile is aimed at the
-- player's position when the wind-up begins, so moving or jumping can evade it.
local RANGED_MIN_RANGE = 242
local RANGED_MAX_RANGE = 500
local RANGED_WINDUP = 0.82
local RANGED_RECOVERY = 0.82
local RANGED_COOLDOWN = 3.20
local RANGED_PHASE_TWO_COOLDOWN = 2.65
local RANGED_PROJECTILE_SPEED = 390
local RANGED_PROJECTILE_DAMAGE = 14
local RANGED_PHASE_TWO_SPEED = 435
local RANGED_PHASE_TWO_DAMAGE = 9
local RANGED_PROJECTILE_LIFETIME = 2.4

-- The dark aura activates as the Duelist enters Bloodfang Forest, then
-- remains as a restrained smoky halo around him during the encounter.
local AURA_ACTIVATION_TIME = 1.35
local AURA_BASE_ALPHA = 0.24

local SOUND_PATHS = {
    auraHum = "Assets/audio/bloodfang/aura_hum.wav",
    auraRise = "Assets/audio/bloodfang/aura_rise.wav",
    charge = "Assets/audio/bloodfang/dark_charge.wav",
    projectile = "Assets/audio/bloodfang/dark_projectile.wav",
    projectileHit = "Assets/audio/bloodfang/dark_impact.wav",
    phaseShift = "Assets/audio/bloodfang/phase_shift.wav"
}

-- Lower-tier shadow minions: one-hit enemies with a slower contact pulse.
local MINION_DETECTION_DISTANCE = 235
local MINION_APPROACH_SPEED = 112
local MINION_PATROL_SPEED = 24
local MINION_ATTACK_RANGE = 48
local MINION_WINDUP = 0.40
local MINION_RECOVERY = 0.52
local MINION_COOLDOWN = 1.25
local MINION_DAMAGE = 12

local FRAME_TIMES = {
    idle = 0.16,
    run = 0.075,
    dash = 0.055,
    recover = 0.095
}

local function getVisibleBounds(imageData, x, y, width, height)
    local minX, minY = width, height
    local maxX, maxY = -1, -1

    for py = y, y + height - 1 do
        for px = x, x + width - 1 do
            local _, _, _, alpha = imageData:getPixel(px, py)
            if alpha > ALPHA_THRESHOLD then
                local lx = px - x
                local ly = py - y
                minX = math.min(minX, lx)
                minY = math.min(minY, ly)
                maxX = math.max(maxX, lx)
                maxY = math.max(maxY, ly)
            end
        end
    end

    if maxX < minX or maxY < minY then
        return { x = 0, y = 0, width = width, height = height }
    end

    return {
        x = minX,
        y = minY,
        width = maxX - minX + 1,
        height = maxY - minY + 1
    }
end

local function makeRowFrames(image, imageData, row)
    local frames = {}
    local imageWidth = image:getWidth()
    local imageHeight = image:getHeight()

    for column = 0, FRAMES_PER_ROW - 1 do
        local x = column * FRAME_W
        local y = (row - 1) * FRAME_H

        local quad = love.graphics.newQuad(
            x, y, FRAME_W, FRAME_H,
            imageWidth, imageHeight
        )

        frames[#frames + 1] = {
            quad = quad,
            bounds = getVisibleBounds(
                imageData, x, y, FRAME_W, FRAME_H
            )
        }
    end

    return frames
end

local function overlaps(a, b)
    return a.x < b.x + b.width
        and a.x + a.width > b.x
        and a.y < b.y + b.height
        and a.y + a.height > b.y
end

local assetCache = {}

local function loadAssets(spritePath)
    if assetCache[spritePath] then
        return assetCache[spritePath]
    end

    if not love.filesystem.getInfo(spritePath) then
        error("Duelist spritesheet not found: " .. spritePath)
    end

    local image = love.graphics.newImage(spritePath)
    image:setFilter("linear", "linear")

    if image:getWidth() ~= COLUMNS * FRAME_W
    or image:getHeight() ~= ROWS * FRAME_H then
        error(
            "Duelist spritesheet must be 1536x1024 (6 columns x 4 rows). " ..
            "Found " .. image:getWidth() .. "x" .. image:getHeight()
        )
    end

    local imageData = love.image.newImageData(spritePath)
    local assets = {
        image = image,
        idleFrames = makeRowFrames(image, imageData, IDLE_ROW),
        runFrames = makeRowFrames(image, imageData, RUN_ROW),
        dashFrames = makeRowFrames(image, imageData, DASH_ROW),
        recoverFrames = makeRowFrames(image, imageData, RECOVER_ROW),
        sounds = {}
    }
    imageData:release()

    -- Audio is optional: the fight remains fully playable if any sound file
    -- is missing or the user's LÖVE audio device is unavailable.
    if love.audio and love.audio.newSource then
        for soundName, soundPath in pairs(SOUND_PATHS) do
            if love.filesystem.getInfo(soundPath) then
                local soundOK, soundSource = pcall(
                    love.audio.newSource,
                    soundPath,
                    "static"
                )
                if soundOK and soundSource then
                    assets.sounds[soundName] = soundSource
                else
                    print("[BLIND MIRROR] Optional sound failed: " .. soundPath)
                end
            end
        end
    end

    assetCache[spritePath] = assets
    return assets
end

local function playSound(self, soundName, volume)
    local source = self.sounds and self.sounds[soundName]
    if not source then
        return
    end

    pcall(function()
        source:stop()
        source:rewind()
        source:setLooping(false)
        source:setVolume(volume or 0.34)
        source:play()
    end)
end

local function startAuraSound(self)
    local source = self.sounds and self.sounds.auraHum
    if not source then
        return
    end

    pcall(function()
        source:stop()
        source:rewind()
        source:setLooping(true)
        source:setVolume(0.045)
        source:play()
    end)
end

local function updateAuraSound(self)
    local source = self.sounds and self.sounds.auraHum
    if source and self.auraActive then
        pcall(function()
            source:setVolume(0.045 + 0.055 * (self.auraIntensity or 0))
        end)
    end
end

local function stopAuraSound(self)
    local source = self.sounds and self.sounds.auraHum
    if source then
        pcall(function()
            source:stop()
        end)
    end
end

function Duelist.new(spritePath, variant)
    spritePath = spritePath or SPRITE_PATH
    variant = variant or "duelist"
    local isMinion = variant == "minion"

    -- All three minions and the final Bandit share one cached spritesheet
    -- and frame-bound table instead of loading/scanning the PNG four times.
    local assets = loadAssets(spritePath)

    local self = setmetatable({}, Duelist)
    self.image = assets.image
    self.idleFrames = assets.idleFrames
    self.runFrames = assets.runFrames
    self.dashFrames = assets.dashFrames
    self.recoverFrames = assets.recoverFrames
    self.sounds = assets.sounds or {}

    self.x = 0
    -- The final duelist has a larger body and contact box than the minions.
    -- Minion dimensions remain compact so they keep their fodder-enemy feel.
    self.width = isMinion and 34 or 50
    self.height = isMinion and 42 or 62
    self.groundY = 457
    self.facing = -1

    self.isMinion = isMinion
    self.maxHealth = isMinion and 1 or MAX_HEALTH
    self.health = self.maxHealth
    self.visibleHeight = isMinion and 47 or VISIBLE_HEIGHT
    self.tint = isMinion and { 0.78, 0.79, 0.82 } or { 1, 1, 1 }
    self.alive = true
    self.engaged = false

    self.state = "waiting"
    self.stateTimer = 0
    self.dashCooldown = 0.28
    self.pulseCooldown = 0.38
    self.dashHitPlayer = false
    self.comboCooldown = 1.15
    self.comboDashHit = false
    self.rangedCooldown = 1.55
    self.rangedTargetX = nil
    self.rangedTargetY = nil
    self.projectiles = {}
    self.phase = 1
    self.phaseTransitionTimer = 0

    self.auraActive = false
    self.auraFirstEngage = true
    self.auraTime = 0
    self.auraActivationTimer = 0
    self.auraIntensity = 0
    self.auraHitPulse = 0

    self.patrolDirection = 1

    self.animation = "idle"
    self.frame = 1
    self.animationTimer = 0

    self.flashTimer = 0
    self.staggerTimer = 0

    return self
end

function Duelist:reset(worldWidth, groundY)
    worldWidth = math.max(worldWidth or 1600, 600)
    self.groundY = groundY or 457

    if self.isMinion then
        self.minX = 0
        self.maxX = worldWidth - self.width
        self.x = math.floor(worldWidth * 0.5)
    else
        -- The duelist used to be locked inside the final 21% of the map.
        -- That invisible arena boundary made him stop chasing at a fixed X.
        -- Keep only the real world edges so he can pursue the player anywhere.
        self.minX = 0
        self.maxX = math.max(0, worldWidth - self.width)
        self.x = math.min(math.floor(worldWidth * 0.88), self.maxX)
    end

    self.health = self.maxHealth
    self.alive = true
    self.engaged = false
    self.facing = -1

    self.state = "waiting"
    self.stateTimer = 0
    self.dashCooldown = 0.28
    self.pulseCooldown = 0.38
    self.dashHitPlayer = false
    self.comboCooldown = 1.15
    self.comboDashHit = false
    self.rangedCooldown = 1.8
    self.rangedTargetX = nil
    self.rangedTargetY = nil
    self.projectiles = {}
    self.phase = 1
    self.phaseTransitionTimer = 0
    self.patrolDirection = self.patrolDirection or 1

    self.auraActive = not self.isMinion
    self.auraFirstEngage = not self.isMinion
    self.auraTime = 0
    self.auraActivationTimer = self.isMinion and 0 or AURA_ACTIVATION_TIME
    self.auraIntensity = 0
    self.auraHitPulse = 0

    self:setAnimation("idle")
    self.flashTimer = 0
    self.staggerTimer = 0

    if self.auraActive then
        playSound(self, "auraRise", 0.32)
        startAuraSound(self)
    else
        stopAuraSound(self)
    end
end

function Duelist:setAnimation(name)
    if self.animation ~= name then
        self.animation = name
        self.frame = 1
        self.animationTimer = 0
    end
end

function Duelist:getFrames()
    if self.animation == "run" then
        return self.runFrames
    elseif self.animation == "dash" then
        return self.dashFrames
    elseif self.animation == "recover" then
        return self.recoverFrames
    end
    return self.idleFrames
end

function Duelist:updateAnimation(dt)
    local frames = self:getFrames()
    local delay = FRAME_TIMES[self.animation] or 0.12

    self.animationTimer = self.animationTimer + dt
    while self.animationTimer >= delay do
        self.animationTimer = self.animationTimer - delay
        self.frame = self.frame % #frames + 1
    end
end

function Duelist:takeDamage(amount, hitDirection)
    if not self.alive then
        return false
    end

    amount = math.max(0, tonumber(amount) or 0)
    if amount <= 0 then
        return false
    end

    local previousPhase = self.phase or 1
    self.health = math.max(0, self.health - amount)
    self.flashTimer = 0.16
    self.auraHitPulse = 0.24

    self.phase = self.health <= self.maxHealth * 0.5 and 2 or 1
    if self.phase == 2 and previousPhase == 1 then
        self.phaseTransitionTimer = 1.25
        self.rangedCooldown = math.max(self.rangedCooldown or 0, 1.6)
        playSound(self, "phaseShift", 0.42)
    end

    if self.health <= 0 then
        self.alive = false
        self.state = "defeated"
        self.projectiles = {}
        self.auraActive = false
        stopAuraSound(self)
        return true
    end

    -- A clean hit briefly interrupts the enemy, creating a readable opening.
    self.staggerTimer = 0.18
    self.state = "stagger"
    self.stateTimer = 0

    local direction = hitDirection or -self.facing
    self.x = self.x + direction * 12

    return false
end

local function updateStagger(self, dt)
    if self.staggerTimer and self.staggerTimer > 0 then
        self.staggerTimer = math.max(0, self.staggerTimer - dt)
        self:setAnimation("recover")
        self:updateAnimation(dt)
        return true
    end

    if self.state == "stagger" then
        self.state = self.engaged and "approach" or "waiting"
    end

    return false
end

function Duelist:updateMinion(dt, player, worldWidth)
    if updateStagger(self, dt) then
        return 0
    end

    local selfCenter = self.x + self.width / 2
    local playerCenter = player.x + player.width / 2
    local dx = playerCenter - selfCenter
    local distance = math.abs(dx)
    local sameLevel = math.abs(
        (player.y + player.height) - self.groundY
    ) < 90

    if not self.engaged then
        if distance <= MINION_DETECTION_DISTANCE and sameLevel then
            self.engaged = true
            self.state = "approach"
        else
            -- Minions patrol their own spawn section instead of standing still.
            local patrolMin = self.patrolMin or self.zoneMin or 0
            local patrolMax = self.patrolMax or self.zoneMax
                or math.max(0, (worldWidth or 1600) - self.width)

            if self.x <= patrolMin then
                self.x = patrolMin
                self.patrolDirection = 1
            elseif self.x >= patrolMax then
                self.x = patrolMax
                self.patrolDirection = -1
            end

            self.facing = self.patrolDirection
            local step = MINION_PATROL_SPEED * dt
            self.x = self.x + self.patrolDirection * step
            self.x = math.max(patrolMin, math.min(self.x, patrolMax))
            self:setAnimation(step > 0 and "run" or "idle")
            self:updateAnimation(dt)
            return 0
        end
    end

    if not sameLevel then
        self:setAnimation("idle")
        self:updateAnimation(dt)
        return 0
    end

    self.facing = dx >= 0 and 1 or -1
    local damage = 0

    if self.state == "approach" then
        if distance > MINION_ATTACK_RANGE then
            local step = math.min(
                MINION_APPROACH_SPEED * dt,
                distance - MINION_ATTACK_RANGE
            )
            self.x = self.x + self.facing * step
            self:setAnimation(step > 0 and "run" or "idle")
        elseif self.pulseCooldown <= 0 then
            self.state = "pulse_windup"
            self.stateTimer = 0
            self:setAnimation("recover")
        else
            self:setAnimation("idle")
        end

    elseif self.state == "pulse_windup" then
        self.stateTimer = self.stateTimer + dt
        self:setAnimation("recover")

        if self.stateTimer >= MINION_WINDUP then
            local nowDistance = math.abs(
                (player.x + player.width / 2) - (self.x + self.width / 2)
            )
            if nowDistance <= MINION_ATTACK_RANGE + 10 then
                damage = MINION_DAMAGE
            end
            self.state = "recovery"
            self.stateTimer = 0
            self.pulseCooldown = MINION_COOLDOWN
        end

    elseif self.state == "recovery" then
        self.stateTimer = self.stateTimer + dt
        self:setAnimation("recover")
        if self.stateTimer >= MINION_RECOVERY then
            self.state = "approach"
            self.stateTimer = 0
        end
    end

    local maxX = math.max(0, (worldWidth or 1600) - self.width)
    self.x = math.max(self.minX or 0, math.min(self.x, math.min(maxX, self.maxX or maxX)))
    self:updateAnimation(dt)
    return damage
end

local function updateComboDash(self, dt, player, speed, damage, aggression)
    local oldX = self.x
    local movement = self.facing * speed * aggression * dt
    self.x = self.x + movement

    local sweptHitbox = {
        x = math.min(oldX, self.x) + 4,
        y = self.groundY - self.height,
        width = math.max(1, math.abs(self.x - oldX) + self.width - 8),
        height = self.height
    }

    if not self.comboDashHit and overlaps(sweptHitbox, {
        x = player.x,
        y = player.y,
        width = player.width,
        height = player.height
    }) then
        self.comboDashHit = true
        return damage
    end

    return 0
end

local function angleFromVector(y, x)
    if math.atan2 then
        return math.atan2(y, x)
    end

    if math.atan then
        return math.atan(y, x)
    end

    if x > 0 then
        return math.atan(y / x)
    elseif x < 0 and y >= 0 then
        return math.atan(y / x) + math.pi
    elseif x < 0 and y < 0 then
        return math.atan(y / x) - math.pi
    elseif y > 0 then
        return math.pi / 2
    elseif y < 0 then
        return -math.pi / 2
    end
    return 0
end

local function spawnDarkProjectile(self, targetX, targetY, enraged)
    local originX = self.x + self.width / 2 + self.facing * 34
    local originY = self.groundY - self.height * 0.58
    local dx = (targetX or originX + self.facing * 240) - originX
    local dy = (targetY or originY) - originY
    local length = math.sqrt(dx * dx + dy * dy)

    if length < 1 then
        dx = self.facing
        dy = 0
        length = 1
    end

    local baseX = dx / length
    local baseY = dy / length
    local offsets = enraged and { -0.105, 0.105 } or { 0 }
    local speed = enraged and RANGED_PHASE_TWO_SPEED or RANGED_PROJECTILE_SPEED
    local damage = enraged and RANGED_PHASE_TWO_DAMAGE or RANGED_PROJECTILE_DAMAGE

    for _, offset in ipairs(offsets) do
        local cosine = math.cos(offset)
        local sine = math.sin(offset)
        local dirX = baseX * cosine - baseY * sine
        local dirY = baseX * sine + baseY * cosine

        self.projectiles[#self.projectiles + 1] = {
            x = originX,
            y = originY,
            vx = dirX * speed,
            vy = dirY * speed,
            angle = angleFromVector(dirY, dirX),
            radius = enraged and 8 or 10,
            damage = damage,
            life = RANGED_PROJECTILE_LIFETIME,
            age = 0,
            spin = (offset < 0 and -1 or 1)
        }
    end

    playSound(self, "projectile", 0.40)
end

local function updateProjectiles(self, dt, player, worldWidth)
    local damage = 0
    local playerBox = {
        x = player.x + 2,
        y = player.y + 2,
        width = player.width - 4,
        height = player.height - 4
    }

    for index = #self.projectiles, 1, -1 do
        local projectile = self.projectiles[index]
        projectile.x = projectile.x + projectile.vx * dt
        projectile.y = projectile.y + projectile.vy * dt
        projectile.age = projectile.age + dt
        projectile.life = projectile.life - dt

        local projectileBox = {
            x = projectile.x - projectile.radius,
            y = projectile.y - projectile.radius,
            width = projectile.radius * 2,
            height = projectile.radius * 2
        }

        if overlaps(projectileBox, playerBox) then
            damage = math.max(damage, projectile.damage)
            table.remove(self.projectiles, index)
            playSound(self, "projectileHit", 0.38)
        elseif projectile.life <= 0
        or projectile.x < -40
        or projectile.x > (worldWidth or 1600) + 40
        or projectile.y < -80
        or projectile.y > self.groundY + 160 then
            table.remove(self.projectiles, index)
        end
    end

    return damage
end

local function updateAura(self, dt)
    if not self.auraActive then
        return
    end

    self.auraTime = self.auraTime + dt
    self.auraHitPulse = math.max(0, (self.auraHitPulse or 0) - dt)

    if self.auraActivationTimer > 0 then
        self.auraActivationTimer = math.max(0, self.auraActivationTimer - dt)
        self.auraIntensity = 1 - self.auraActivationTimer / AURA_ACTIVATION_TIME
    else
        self.auraIntensity = 1
    end

    self.phaseTransitionTimer = math.max(0, (self.phaseTransitionTimer or 0) - dt)
    updateAuraSound(self)
end

function Duelist:update(dt, player, worldWidth)
    if self.isMinion then
        self.pulseCooldown = math.max(0, self.pulseCooldown - dt)
        self.flashTimer = math.max(0, self.flashTimer - dt)
        if not self.alive or not player then
            return 0
        end
        return self:updateMinion(dt, player, worldWidth)
    end

    if not self.alive or not player then
        return 0
    end

    updateAura(self, dt)
    local projectileDamage = updateProjectiles(self, dt, player, worldWidth)

    if updateStagger(self, dt) then
        return projectileDamage
    end

    self.comboCooldown = math.max(0, (self.comboCooldown or 0) - dt)
    self.rangedCooldown = math.max(0, (self.rangedCooldown or 0) - dt)
    self.flashTimer = math.max(0, self.flashTimer - dt)

    local selfCenter = self.x + self.width / 2
    local playerCenter = player.x + player.width / 2
    local playerMidY = player.y + player.height * 0.5
    local dx = playerCenter - selfCenter
    local distance = math.abs(dx)
    local sameLevel = math.abs(
        (player.y + player.height) - self.groundY
    ) < 95

    if not self.engaged then
        if distance <= DETECTION_DISTANCE then
            self.engaged = true
            self.state = "approach"
            self:setAnimation("run")

            -- Re-surge the aura when the player first draws near, so the
            -- entrance effect is actually visible when the encounter begins.
            if self.auraFirstEngage then
                self.auraFirstEngage = false
                self.auraActivationTimer = AURA_ACTIVATION_TIME
                self.auraIntensity = 0
                playSound(self, "auraRise", 0.32)
                startAuraSound(self)
            end
        else
            self:updateAnimation(dt)
            return projectileDamage
        end
    end

    if self.state == "approach" then
        self.facing = dx >= 0 and 1 or -1
    end

    local damagePlayer = projectileDamage
    local moving = false
    local enraged = self.health <= self.maxHealth * 0.5
    local aggression = enraged and 1.08 or 1.0

    if self.state == "approach" then
        if sameLevel
        and distance <= COMBO_START_RANGE
        and self.comboCooldown <= 0 then
            -- Close-range commitment: two quick dashes and a readable finisher.
            self.state = "combo_dash_one"
            self.stateTimer = 0
            self.comboDashHit = false
            self:setAnimation("dash")

        elseif distance >= RANGED_MIN_RANGE
        and distance <= RANGED_MAX_RANGE
        and self.rangedCooldown <= 0 then
            -- Lock the target at the beginning of the telegraph. The player
            -- can dodge by moving or jumping before the wave is released.
            self.rangedTargetX = playerCenter
            self.rangedTargetY = playerMidY
            self.rangedFacing = dx >= 0 and 1 or -1
            self.facing = self.rangedFacing
            self.state = "ranged_windup"
            self.stateTimer = 0
            self:setAnimation("recover")
            playSound(self, "charge", 0.38)

        else
            -- Pursuit stays inside the true forest bounds, with no invisible
            -- arena clamp. Close distance after the ranged attack is spent.
            if distance > CLOSE_GAP then
                local stopDistance = sameLevel
                    and math.min(112, COMBO_START_RANGE - 24)
                    or CLOSE_GAP
                local step = math.min(
                    APPROACH_SPEED * aggression * dt,
                    math.max(0, distance - stopDistance)
                )
                self.x = self.x + self.facing * step
                moving = step > 0
            end
        end

    elseif self.state == "ranged_windup" then
        self.stateTimer = self.stateTimer + dt
        self.facing = self.rangedFacing or self.facing
        self:setAnimation("recover")

        local windup = RANGED_WINDUP * (enraged and 0.97 or 1.0)
        if self.stateTimer >= windup then
            spawnDarkProjectile(
                self,
                self.rangedTargetX,
                self.rangedTargetY,
                enraged
            )
            self.state = "ranged_recovery"
            self.stateTimer = 0
            self.rangedCooldown = enraged
                and RANGED_PHASE_TWO_COOLDOWN
                or RANGED_COOLDOWN
            self:setAnimation("recover")
        end

    elseif self.state == "ranged_recovery" then
        self.stateTimer = self.stateTimer + dt
        self:setAnimation("recover")

        local recovery = RANGED_RECOVERY * (enraged and 0.96 or 1.0)
        if self.stateTimer >= recovery then
            self.state = "approach"
            self.stateTimer = 0
        end

    elseif self.state == "combo_dash_one" then
        self.stateTimer = self.stateTimer + dt
        self:setAnimation("dash")
        damagePlayer = math.max(
            damagePlayer,
            updateComboDash(
                self,
                dt,
                player,
                COMBO_FIRST_DASH_SPEED,
                COMBO_FIRST_DAMAGE,
                aggression
            )
        )

        if self.stateTimer >= COMBO_FIRST_DASH_TIME then
            self.state = "combo_chain_pause"
            self.stateTimer = 0
            self:setAnimation("recover")
        end

    elseif self.state == "combo_chain_pause" then
        self.stateTimer = self.stateTimer + dt
        self:setAnimation("recover")

        if self.stateTimer >= COMBO_CHAIN_PAUSE then
            -- Re-aim only between combo beats, not after the warning begins.
            local currentDx = (player.x + player.width / 2)
                - (self.x + self.width / 2)
            self.facing = currentDx >= 0 and 1 or -1
            self.comboDashHit = false
            self.state = "combo_dash_two"
            self.stateTimer = 0
            self:setAnimation("dash")
        end

    elseif self.state == "combo_dash_two" then
        self.stateTimer = self.stateTimer + dt
        self:setAnimation("dash")
        damagePlayer = math.max(
            damagePlayer,
            updateComboDash(
                self,
                dt,
                player,
                COMBO_SECOND_DASH_SPEED,
                COMBO_SECOND_DAMAGE,
                aggression
            )
        )

        if self.stateTimer >= COMBO_SECOND_DASH_TIME then
            self.state = "combo_finish_windup"
            self.stateTimer = 0
            self:setAnimation("recover")
        end

    elseif self.state == "combo_finish_windup" then
        self.stateTimer = self.stateTimer + dt
        self:setAnimation("recover")

        local windup = COMBO_FINISH_WINDUP * (enraged and 0.96 or 1.0)
        if self.stateTimer >= windup then
            local currentDistance = math.abs(
                (player.x + player.width / 2)
                - (self.x + self.width / 2)
            )
            local currentVerticalDistance = math.abs(
                (player.y + player.height) - self.groundY
            )

            if currentDistance <= COMBO_FINISH_RANGE
            and currentVerticalDistance < 95 then
                damagePlayer = math.max(damagePlayer, COMBO_FINISH_DAMAGE)
            end

            self.state = "combo_recovery"
            self.stateTimer = 0
            self:setAnimation("recover")
        end

    elseif self.state == "combo_recovery" then
        -- Deliberate opening: the player can punish or rebuild stamina.
        self.stateTimer = self.stateTimer + dt
        self:setAnimation("recover")

        local recoveryTime = COMBO_RECOVERY_TIME * (enraged and 0.94 or 1.0)
        if self.stateTimer >= recoveryTime then
            self.state = "approach"
            self.stateTimer = 0
            self.comboCooldown = COMBO_COOLDOWN * (enraged and 0.92 or 1.0)
        end
    end

    local maxX = math.max(0, (worldWidth or 1600) - self.width)
    self.x = math.max(
        self.minX or 0,
        math.min(self.x, math.min(maxX, self.maxX or maxX))
    )

    if self.state == "approach" and moving then
        self:setAnimation("run")
    elseif self.state == "approach" then
        self:setAnimation("idle")
    end

    self:updateAnimation(dt)
    return damagePlayer
end

function Duelist:drawAura()
    if self.isMinion or not self.auraActive then
        return
    end

    local cx = self.x + self.width / 2
    local cy = self.groundY - self.height * 0.52
    local pulse = 0.5 + 0.5 * math.sin(self.auraTime * 2.6)
    local activation = self.auraIntensity or 0
    local hitPulse = math.min(1, (self.auraHitPulse or 0) / 0.24)
    local intensity = math.min(1, activation + hitPulse * 0.22)
    local expand = 1 + pulse * 0.045

    -- Dark, smoky body halo: restrained so the silhouette remains readable.
    love.graphics.setColor(0.025, 0.018, 0.04, AURA_BASE_ALPHA * intensity)
    love.graphics.ellipse("fill", cx, cy, 43 * expand, 67 * expand)

    love.graphics.setColor(0.075, 0.045, 0.095, 0.22 * intensity)
    love.graphics.ellipse("fill", cx, cy + 4, 34 * expand, 54 * expand)

    love.graphics.setColor(0.20, 0.14, 0.23, (0.25 + pulse * 0.08) * intensity)
    love.graphics.setLineWidth(1.7)
    love.graphics.ellipse("line", cx, cy, 47 * expand, 71 * expand)

    -- Slow drifting wisps wrap around the body instead of forming a flat ring.
    for i = 1, 7 do
        local angle = self.auraTime * (0.65 + i * 0.025) + i * 0.897
        local radiusX = 37 + 5 * math.sin(self.auraTime * 1.4 + i)
        local radiusY = 51 + 7 * math.cos(self.auraTime * 1.1 + i * 0.7)
        local x1 = cx + math.cos(angle) * radiusX
        local y1 = cy + math.sin(angle) * radiusY
        local x2 = cx + math.cos(angle + 0.20) * (radiusX + 5)
        local y2 = cy + math.sin(angle + 0.20) * (radiusY + 7)
        local x3 = cx + math.cos(angle + 0.38) * (radiusX + 2)
        local y3 = cy + math.sin(angle + 0.38) * (radiusY + 2)

        love.graphics.setColor(0.23, 0.17, 0.28, (0.24 + pulse * 0.10) * intensity)
        love.graphics.setLineWidth(2.0)
        love.graphics.line(x1, y1, x2, y2, x3, y3)
    end

    -- Entrance activation: a single expanding ring as the aura wakes up.
    if self.auraActivationTimer > 0 then
        local progress = 1 - self.auraActivationTimer / AURA_ACTIVATION_TIME
        local radiusX = 22 + progress * 92
        local radiusY = 8 + progress * 19
        local alpha = (1 - progress) * 0.48

        love.graphics.setColor(0.25, 0.18, 0.30, alpha)
        love.graphics.setLineWidth(2.2)
        love.graphics.ellipse(
            "line",
            cx,
            self.groundY - 3,
            radiusX,
            radiusY
        )
    end

    -- Ground shadow reinforces that the aura belongs to this character.
    love.graphics.setColor(0.025, 0.018, 0.035, 0.36 * intensity)
    love.graphics.ellipse("fill", cx, self.groundY - 1, 38, 7)
    love.graphics.setColor(1, 1, 1, 1)
end

function Duelist:drawProjectiles()
    for _, projectile in ipairs(self.projectiles or {}) do
        local tailX = projectile.x - projectile.vx * 0.055
        local tailY = projectile.y - projectile.vy * 0.055
        local radius = projectile.radius
        local flicker = 0.8 + 0.2 * math.sin(projectile.age * 31)

        love.graphics.setColor(0.10, 0.065, 0.14, 0.36)
        love.graphics.setLineWidth(radius * 1.15)
        love.graphics.line(tailX, tailY, projectile.x, projectile.y)

        love.graphics.push()
        love.graphics.translate(projectile.x, projectile.y)
        love.graphics.rotate(projectile.angle or 0)

        -- Dark crescent-like wave with a muted violet core and thin pale edge.
        love.graphics.setColor(0.075, 0.045, 0.11, 0.92)
        love.graphics.ellipse("fill", 0, 0, radius * 1.75, radius * 0.90)
        love.graphics.setColor(0.28, 0.20, 0.34, 0.82 * flicker)
        love.graphics.ellipse("fill", 1, 0, radius * 1.22, radius * 0.52)
        love.graphics.setColor(0.53, 0.46, 0.60, 0.54 * flicker)
        love.graphics.ellipse("line", 1, 0, radius * 1.48, radius * 0.66)

        love.graphics.setColor(0.13, 0.085, 0.18, 0.76)
        love.graphics.polygon(
            "fill",
            -radius * 1.25, -radius * 0.25,
            -radius * 2.25, 0,
            -radius * 1.25, radius * 0.25,
            radius * 0.50, 0
        )
        love.graphics.pop()
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function Duelist:drawRangedTelegraph()
    if self.state ~= "ranged_windup" then
        return
    end

    local enraged = self.health <= self.maxHealth * 0.5
    local windup = RANGED_WINDUP * (enraged and 0.97 or 1.0)
    local progress = math.min(1, self.stateTimer / math.max(windup, 0.001))
    local originX = self.x + self.width / 2 + self.facing * 34
    local originY = self.groundY - self.height * 0.58
    local targetX = self.rangedTargetX or (originX + self.facing * 200)
    local targetY = self.rangedTargetY or originY
    local dx = targetX - originX
    local dy = targetY - originY

    -- A faint dotted lane warns the player where the released wave is aimed.
    love.graphics.setColor(0.30, 0.23, 0.36, 0.12 + progress * 0.27)
    love.graphics.setLineWidth(1.2)
    love.graphics.line(originX, originY, targetX, targetY)

    for i = 1, 7 do
        local t = i / 8
        love.graphics.setColor(0.38, 0.29, 0.45, 0.18 + progress * 0.30)
        love.graphics.circle("fill", originX + dx * t, originY + dy * t, 1.3 + progress)
    end

    -- Charge orb grows in front of the bandit's hand/upper body.
    local orbRadius = 5 + progress * 9
    local flicker = 0.85 + 0.15 * math.sin(self.stateTimer * 35)
    love.graphics.setColor(0.08, 0.045, 0.12, 0.50 + progress * 0.25)
    love.graphics.circle("fill", originX, originY, orbRadius * 1.75)
    love.graphics.setColor(0.32, 0.22, 0.41, 0.72 * flicker)
    love.graphics.circle("fill", originX, originY, orbRadius)
    love.graphics.setColor(0.63, 0.56, 0.69, 0.68 * flicker)
    love.graphics.circle("line", originX, originY, orbRadius + 2)

    love.graphics.setColor(1, 1, 1, 1)
end

function Duelist:draw()
    if not self.alive then
        return
    end

    -- Effects are drawn in world space; main.lua already applies the camera.
    if not self.isMinion then
        self:drawAura()
        self:drawProjectiles()
        self:drawRangedTelegraph()
    end

    local frames = self:getFrames()
    local frame = frames[self.frame]
    if not frame then
        return
    end

    -- Minion pulses and the final combo strike have visible ground telegraphs.
    if self.state == "pulse_windup"
    or self.state == "combo_finish_windup" then
        local windupTime
        local pulseRange

        if self.state == "combo_finish_windup" then
            local enraged = self.health <= self.maxHealth * 0.5
            windupTime = COMBO_FINISH_WINDUP * (enraged and 0.96 or 1.0)
            pulseRange = COMBO_FINISH_RANGE
        else
            windupTime = MINION_WINDUP
            pulseRange = MINION_ATTACK_RANGE + 10
        end

        local progress = math.min(1, self.stateTimer / math.max(windupTime, 0.001))
        local radius = 14 + progress * pulseRange
        local alpha = 0.15 + progress * 0.38
        love.graphics.setColor(0.42, 0.37, 0.43, alpha)
        love.graphics.setLineWidth(2)
        love.graphics.circle(
            "line",
            self.x + self.width / 2,
            self.groundY - 5,
            radius
        )
    end

    local bounds = frame.bounds
    local scale = (self.visibleHeight or VISIBLE_HEIGHT) / math.max(bounds.height, 1)
    local drawX = self.x + self.width / 2
    local drawY = self.groundY
    local originX = bounds.x + bounds.width / 2
    local originY = bounds.y + bounds.height

    if self.flashTimer > 0 then
        love.graphics.setColor(1, 0.86, 0.86, 1)
    else
        love.graphics.setColor(
            self.tint[1], self.tint[2], self.tint[3], 1
        )
    end

    love.graphics.draw(
        self.image,
        frame.quad,
        drawX,
        drawY,
        0,
        scale * self.facing,
        scale,
        originX,
        originY
    )

    love.graphics.setColor(1, 1, 1, 1)
end

function Duelist:drawHUD(screenWidth, font)
    if self.isMinion or not self.alive or not self.engaged then
        return
    end

    if font then
        love.graphics.setFont(font)
    end

    local width = 360
    local height = 9
    local x = (screenWidth - width) / 2
    local y = 25
    local ratio = self.health / self.maxHealth

    love.graphics.setColor(0.72, 0.72, 0.72, 0.95)
    love.graphics.printf("BLOODFANG BANDIT", x, y - 17, width, "center")

    love.graphics.setColor(0.08, 0.08, 0.09, 0.92)
    love.graphics.rectangle("fill", x, y, width, height)

    love.graphics.setColor(0.48, 0.34, 0.37, 1)
    love.graphics.rectangle("fill", x, y, width * ratio, height)

    love.graphics.setColor(0.25, 0.25, 0.27, 1)
    love.graphics.rectangle("line", x, y, width, height)

    local phaseLabel = self.phase == 2 and "PHASE II - ENRAGED" or "PHASE I - THE HUNT"
    love.graphics.setColor(0.57, 0.53, 0.60, 0.92)
    love.graphics.printf(phaseLabel, x, y + 13, width, "center")

    if self.phaseTransitionTimer > 0 then
        local alpha = math.min(1, self.phaseTransitionTimer / 0.35)
        love.graphics.setColor(0.68, 0.58, 0.72, alpha)
    end

    love.graphics.setColor(1, 1, 1, 1)
end

return Duelist

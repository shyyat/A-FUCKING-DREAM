-- ==========================================
-- BLIND MIRROR - BLOODFANG BANDIT
-- Small fodder enemy.
-- Patrols, notices the player, closes distance,
-- and makes a simple timed close-range attack.
-- One player hit defeats it.
-- ==========================================

local Bandit = {}
Bandit.__index = Bandit

-- Spritesheet layout used by this project.
local SHEET_COLUMNS = 10
local SHEET_ROWS = 8
local IDLE_ROW = 1
local WALK_ROW = 2
local FRAMES_PER_ANIMATION = 4

-- "Mini enemy" means fodder-tier difficulty, not a tiny character.
-- Render him at roughly the player character height.
local BANDIT_VISIBLE_HEIGHT = 48
local IDLE_FRAME_TIME = 0.16
local WALK_FRAME_TIME = 0.11
local ALPHA_THRESHOLD = 0.04

-- Basic enemy behaviour.
local DETECTION_DISTANCE = 270
local FORGET_DISTANCE = 370
local STOP_DISTANCE = 40
local APPROACH_SPEED = 82
local PATROL_SPEED = 43

-- Abstract, close-range attack timing.
local ATTACK_RANGE = 49
local ATTACK_WINDUP = 0.30
local ATTACK_RECOVERY = 0.70

local function visibleBounds(imageData, x, y, width, height)
    local minX, minY = width, height
    local maxX, maxY = -1, -1

    for py = y, y + height - 1 do
        for px = x, x + width - 1 do
            local _, _, _, alpha = imageData:getPixel(px, py)
            if alpha > ALPHA_THRESHOLD then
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

    for index = 1, FRAMES_PER_ANIMATION do
        local column = index - 1
        local x1 = math.floor(column * imageWidth / SHEET_COLUMNS)
        local x2 = math.floor((column + 1) * imageWidth / SHEET_COLUMNS)
        local y1 = math.floor((row - 1) * imageHeight / SHEET_ROWS)
        local y2 = math.floor(row * imageHeight / SHEET_ROWS)

        local frameWidth = x2 - x1
        local frameHeight = y2 - y1

        local quad = love.graphics.newQuad(
            x1, y1, frameWidth, frameHeight,
            imageWidth, imageHeight
        )

        frames[index] = {
            quad = quad,
            bounds = visibleBounds(
                imageData, x1, y1, frameWidth, frameHeight
            )
        }
    end

    return frames
end

function Bandit.new(spritePath)
    spritePath = spritePath or "Assets/enemy/bandit/bandit_spritesheet.png"

    if not love.filesystem.getInfo(spritePath) then
        error("Bandit spritesheet not found: " .. spritePath)
    end

    local image = love.graphics.newImage(spritePath)
    image:setFilter("nearest", "nearest")

    local imageData = love.image.newImageData(spritePath)

    local self = setmetatable({}, Bandit)
    self.image = image
    self.idleFrames = makeRowFrames(image, imageData, IDLE_ROW)
    self.walkFrames = makeRowFrames(image, imageData, WALK_ROW)
    imageData:release()

    -- Human-sized collision footprint; the bandit is weak, not miniature.
    self.width = 34
    self.height = 45
    self.damage = 25
    self.maxHealth = 1
    self.health = 1
    self.alive = true

    self.x = 700
    self.groundY = 457
    self.facing = -1

    self.patrolMin = 620
    self.patrolMax = 900
    self.patrolDirection = 1

    self.state = "patrol"
    self.stateTimer = 0
    self.animation = "walk"
    self.frame = 1
    self.animationTimer = 0

    return self
end

function Bandit:reset(groundY, worldWidth)
    self.groundY = groundY or 457
    worldWidth = math.max(worldWidth or 1200, 500)

    self.patrolMin = math.max(180, math.min(620, worldWidth - 260))
    self.patrolMax = math.min(900, worldWidth - 90)

    if self.patrolMax < self.patrolMin + 100 then
        self.patrolMax = math.min(worldWidth - 35, self.patrolMin + 180)
    end

    if self.patrolMax <= self.patrolMin then
        self.patrolMin = math.max(40, worldWidth - 220)
        self.patrolMax = worldWidth - 35
    end

    self.x = math.min(self.patrolMin + 45, self.patrolMax)
    self.facing = 1
    self.patrolDirection = 1

    self.state = "patrol"
    self.stateTimer = 0
    self.animation = "walk"
    self.frame = 1
    self.animationTimer = 0

    self.health = self.maxHealth
    self.alive = true
end

function Bandit:setAnimation(name)
    if self.animation ~= name then
        self.animation = name
        self.frame = 1
        self.animationTimer = 0
    end
end

function Bandit:updateAnimation(dt)
    local frames = self.animation == "walk"
        and self.walkFrames or self.idleFrames
    local delay = self.animation == "walk"
        and WALK_FRAME_TIME or IDLE_FRAME_TIME

    if not frames or #frames == 0 then
        return
    end

    self.animationTimer = self.animationTimer + dt
    while self.animationTimer >= delay do
        self.animationTimer = self.animationTimer - delay
        self.frame = self.frame % #frames + 1
    end
end

function Bandit:update(dt, player, worldWidth)
    if not self.alive or not player then
        return false
    end

    local banditCenter = self.x + self.width / 2
    local playerCenter = player.x + player.width / 2
    local dx = playerCenter - banditCenter
    local distance = math.abs(dx)
    local sameLevel = math.abs(
        (player.y + player.height) - self.groundY
    ) < 75

    local moving = false
    local landedHit = false

    if self.state == "patrol" then
        if distance <= DETECTION_DISTANCE and sameLevel then
            self.state = "approach"
        end
    elseif self.state == "approach" then
        if distance >= FORGET_DISTANCE or not sameLevel then
            self.state = "patrol"
        elseif distance <= ATTACK_RANGE then
            self.state = "windup"
            self.stateTimer = 0
            self.facing = dx >= 0 and 1 or -1
        end
    elseif self.state == "windup" then
        if distance >= FORGET_DISTANCE or not sameLevel then
            self.state = "patrol"
            self.stateTimer = 0
        else
            self.facing = dx >= 0 and 1 or -1
            self.stateTimer = self.stateTimer + dt

            if self.stateTimer >= ATTACK_WINDUP then
                -- The attack is an abstract close-range game hit.
                -- It only connects if the player remains nearby.
                if distance <= ATTACK_RANGE + 12 then
                    landedHit = true
                end

                self.state = "recovery"
                self.stateTimer = 0
            end
        end
    elseif self.state == "recovery" then
        self.stateTimer = self.stateTimer + dt
        if self.stateTimer >= ATTACK_RECOVERY then
            self.state = "approach"
            self.stateTimer = 0
        end
    end

    -- Movement for patrol and approach states.
    if self.state == "patrol" then
        self.x = self.x + self.patrolDirection * PATROL_SPEED * dt
        self.facing = self.patrolDirection
        moving = true

        if self.x <= self.patrolMin then
            self.x = self.patrolMin
            self.patrolDirection = 1
            self.facing = 1
        elseif self.x >= self.patrolMax then
            self.x = self.patrolMax
            self.patrolDirection = -1
            self.facing = -1
        end
    elseif self.state == "approach" then
        -- Recalculate after a state transition so it never walks past the player.
        banditCenter = self.x + self.width / 2
        playerCenter = player.x + player.width / 2
        dx = playerCenter - banditCenter
        distance = math.abs(dx)

        if distance > STOP_DISTANCE then
            local direction = dx >= 0 and 1 or -1
            self.facing = direction
            local movement = math.min(
                APPROACH_SPEED * dt,
                distance - STOP_DISTANCE
            )
            self.x = self.x + direction * movement
            moving = movement > 0
        else
            self.facing = dx >= 0 and 1 or -1
        end
    else
        -- Windup and recovery are stationary, making the small enemy readable.
        moving = false
    end

    local maxX = math.max(0, (worldWidth or 960) - self.width)
    self.x = math.max(0, math.min(self.x, maxX))

    self:setAnimation(moving and "walk" or "idle")
    self:updateAnimation(dt)

    return landedHit
end

function Bandit:getHitbox()
    return {
        x = self.x + 3,
        y = self.groundY - self.height,
        width = self.width - 6,
        height = self.height
    }
end

function Bandit:takeHit(damage)
    if not self.alive then
        return false
    end

    self.health = self.health - (damage or 1)

    if self.health <= 0 then
        self.health = 0
        self.alive = false
        self.state = "dead"
        return true
    end

    return false
end

function Bandit:draw()
    if not self.alive then
        return
    end

    local frames = self.animation == "walk"
        and self.walkFrames or self.idleFrames
    local frame = frames[self.frame]

    if not frame then
        return
    end

    local bounds = frame.bounds
    local scale = BANDIT_VISIBLE_HEIGHT / math.max(bounds.height, 1)
    local drawX = self.x + self.width / 2
    local drawY = self.groundY
    local centerX = bounds.x + bounds.width / 2
    local bottomY = bounds.y + bounds.height

    local r, g, b, a = love.graphics.getColor()
    love.graphics.setColor(1, 1, 1, 1)

    love.graphics.draw(
        self.image,
        frame.quad,
        drawX,
        drawY,
        0,
        scale * self.facing,
        scale,
        centerX,
        bottomY
    )

    love.graphics.setColor(r, g, b, a)
end

return Bandit

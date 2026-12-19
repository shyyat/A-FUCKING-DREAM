-- ==========================================
-- BLIND MIRROR - HEALING FLASK PICKUP
-- A single guaranteed drop from the Bloodfang Duelist.
-- ==========================================

local Flask = {}
Flask.__index = Flask

function Flask.new(options)
    options = options or {}

    return setmetatable({
        maxCharges = math.max(1, math.floor(tonumber(options.maxCharges) or 3)),
        healAmount = math.max(1, math.floor(tonumber(options.healAmount) or 45)),
        charges = 0,
        drop = nil,
        dropSpawned = false,
        bobTimer = 0
    }, Flask)
end

-- The drop is deliberately one-time. Resetting the Duelist after player
-- death does not create another flask or erase an uncollected one.
function Flask:spawn(x, groundY)
    if self.dropSpawned then
        return false
    end

    self.dropSpawned = true
    self.drop = {
        x = tonumber(x) or 0,
        groundY = tonumber(groundY) or 0
    }
    return true
end

function Flask:update(dt)
    if self.drop then
        self.bobTimer = self.bobTimer + math.max(0, dt or 0)
    end
end

function Flask:isNearby(player, scene)
    if scene ~= "bloodfang_forest"
    or not self.drop
    or self.charges >= self.maxCharges
    or not player then
        return false
    end

    local playerCenter = player.x + player.width / 2
    local playerFeet = player.y + player.height
    local horizontalDistance = math.abs(playerCenter - self.drop.x)
    local verticalDistance = math.abs(playerFeet - self.drop.groundY)

    return horizontalDistance <= 78 and verticalDistance <= 64
end

function Flask:collect()
    if not self.drop or self.charges >= self.maxCharges then
        return false
    end

    self.charges = self.charges + 1
    self.drop = nil
    return true
end

-- Returns: updatedHealth, actualHealing, wasUsed.
function Flask:use(currentHealth, maxHealth)
    currentHealth = tonumber(currentHealth) or 0
    maxHealth = math.max(0, tonumber(maxHealth) or 0)

    if self.charges <= 0 or currentHealth >= maxHealth then
        return currentHealth, 0, false
    end

    local actualHealing = math.min(self.healAmount, maxHealth - currentHealth)
    if actualHealing <= 0 then
        return currentHealth, 0, false
    end

    self.charges = self.charges - 1
    return currentHealth + actualHealing, actualHealing, true
end

-- Draws a small muted-red bottle directly in world coordinates.
-- This is placeholder geometry, so it does not require an additional image.
function Flask:drawWorld(player, promptFont, scene)
    if not self.drop then
        return
    end

    local x = self.drop.x
    local bob = math.sin(self.bobTimer * 3.2) * 2
    local groundY = self.drop.groundY
    local bottleY = groundY - 27 + bob

    -- Soft ground glow.
    love.graphics.setColor(0.34, 0.12, 0.11, 0.16)
    love.graphics.ellipse("fill", x, groundY - 3, 17, 5)
    love.graphics.setColor(0.48, 0.19, 0.16, 0.24)
    love.graphics.ellipse("line", x, groundY - 4, 13, 4)

    -- Cork and neck.
    love.graphics.setColor(0.42, 0.31, 0.22, 1)
    love.graphics.rectangle("fill", x - 3, bottleY, 6, 5, 1, 1)
    love.graphics.setColor(0.55, 0.43, 0.29, 1)
    love.graphics.rectangle("fill", x - 4, bottleY + 4, 8, 3)

    -- Glass body and dark-red contents.
    love.graphics.setColor(0.30, 0.23, 0.22, 1)
    love.graphics.rectangle("fill", x - 7, bottleY + 7, 14, 16, 4, 4)
    love.graphics.setColor(0.43, 0.12, 0.12, 1)
    love.graphics.rectangle("fill", x - 5, bottleY + 13, 10, 8, 2, 2)
    love.graphics.setColor(0.74, 0.48, 0.38, 0.9)
    love.graphics.rectangle("fill", x - 4, bottleY + 9, 2, 6, 1, 1)
    love.graphics.setColor(0.16, 0.13, 0.13, 1)
    love.graphics.rectangle("line", x - 7, bottleY + 7, 14, 16, 4, 4)

    if self:isNearby(player, scene) and promptFont then
        love.graphics.setFont(promptFont)
        love.graphics.setColor(0.88, 0.82, 0.72, 1)
        love.graphics.printf(
            "E  -  PICK UP FLASK",
            x - 92,
            bottleY - 27,
            184,
            "center"
        )
    end

    love.graphics.setColor(1, 1, 1, 1)
end

return Flask

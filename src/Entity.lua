Entity = Class{}

particle = love.graphics.newImage('graphics/particle.png')
local FLASH_FREQUENCY = 0.12
local FLASH_DURATION = 0.4
local DAMAGE = 1

function Entity:init(def)
  self.updatePathCount = 0
  self.x = def.x
  self.y = def.y
  if def.x and def.y then
    self.startingTileX = math.floor((def.x + 8) / TILE_SIZE + 1)
    self.startingTileY = math.floor((def.y + 8) / TILE_SIZE + 1)
  end
  self.dx = 0
  self.dy = 0
  self.dialogueBox = {}
  self.hit = false
  self.enemy = def.enemy or false
  self.width = def.width
  self.height = def.height
  self.pathColor = def.pathColor or {1, 0, 0, 120/255}
  if self.pathColor == 'blue' then
    self.pathColor = {0, 0, 1, 120/255}
  end
  self.darkBat = false or def.darkBat
  self.direction = def.direction or 'down'
  self.animations = self:createAnimations(def.animations)
  self.spawning = def.spawning or nil
  self.blocked = false
  self.flapTimer = 0
  self.flapThreshold = 0.5
  self.flapActive = false
  self.offAxis = false
  self.path1Long = false
  self.validPath = true
  self.validPathRetryTimer = 0
  self.goingHome = false
  self.pathEnabled = def.pathEnabled or false
  --self:changeAnimation('idle-down')
  self.spawnRow = def.spawnRow or nil
  self.spawnColumn = def.spawnColumn or nil
  self.originalSpawnRow = def.spawnRow or nil
  self.originalSpawnColumn = def.spawnColumn or nil
  self.health = def.health
  self.originalHealth = def.health
  self.corrupted = def.corrupted
  self.originalCorrupted = def.corrupted
  self.zigzagTime = def.zigzagTime or nil
  self.zigzagFrequency = def.zigzagFrequency or nil
  self.zigzagAmplitude = def.zigzagAmplitude or nil
  self.damageFlash = false
  self.damageFlashDuration = FLASH_DURATION
  self.damageFlashTimer = FLASH_FREQUENCY
  self.displacementMagnitude = def.displacementMagnitude
  self.spawnTimer = def.spawnTimer or 0
  self.pursueTimer = 0
  self.pursueTrigger = def.pursueTrigger or 1.5
  self.originalSpawnTimer = def.spawnTimer or 0
  self.walkSpeed = def.walkSpeed
  self.originalWalkSpeed = def.walkSpeed
  self.aiPath = def.aiPath
  self.geckoCollideCount = 0
  self.splashed = false
  --self.walkSpeed = math.random
  self.offscreen = false
  self.psystem = love.graphics.newParticleSystem(particle, 400)
  self.status = def.status or 'corrupt'

  self.offsetX = def.offsetX or 0
  self.offsetY = def.offsetY or 0
  self.type = def.type or nil
  if self.type == 'bat' then
    self.attackSpeed = def.attackSpeed or BAT_ATTACK_SPEED
  end
  if self.type == 'gecko' or self.type == 'geckoC' then
    self.psystem:setColors(GECKO_CORRUPTED_PARTICLE)
  end

  self.colorOption = 'corrupted'

  --ORIGINAL POSITION RESETS
  self.originalAnimations = self:createAnimations(def.animations)
  self.originalX = def.x
  self.originalY = def.y
  self.originalDirection = def.direction
  self.originalType = def.type
  self.splashed = false
  self.splashTimer = 0

  self.aquisCollides = false
  self.entitySelector = false
  self.axisAligned = false

  self.nearestTileRow = 0
  self.nearestTileColumn = 0
  self.nearestLegalTileRow = 0
  self.nearestLegalTileColumn = 0
  self.pathFindingInitialized = false
  self.pathNodes = {}
  self.destinationNodeIndex = 2
  self.jumperMap = {}
  self.distanceToPlayer = nil
  self.resonanceRings = {}
  self.resonanceState = def.resonanceState
end

function Entity:initPathFinding()
  local tileIndex = 1
  for i = 1, 8 do
    self.jumperMap[i] = {}
    for j = 1, 10 do
      if MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableTileIds[tileIndex] == 0 then
        table.insert(self.jumperMap[i], 0)
      elseif MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableTileIds[tileIndex] == 180 then
        table.insert(self.jumperMap[i], 1)
      end
      tileIndex = tileIndex + 1
    end
  end

  for k, v in pairs(MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableMapObjects) do
    if v.classType == 'pushable' and v.active then
       local tileX = v.tileX
       local tileY = v.tileY
       self.jumperMap[tileY][tileX] = 1
    end
  end

  for k, pit in pairs(MAP[sceneView.currentMap.row][sceneView.currentMap.column].pits) do
    self.jumperMap[pit.tileY][pit.tileX] = 1
  end

  local walkable = 0

  local Grid = require('lib/jumper.grid')
  local Pathfinder = require('lib/jumper.pathfinder')
 
  local grid = Grid(self.jumperMap)

  self.myFinder = Pathfinder(grid, 'DIJKSTRA', walkable)

  self.myFinder:setHeuristic('MANHATTAN')
  self.myFinder:setMode('ORTHOGONAL')
end

function Entity:calculateDirection()
  local destinationNode = self.pathNodes[self.destinationNodeIndex]
  if destinationNode == nil then return end

  if destinationNode:getX() == self.nearestTileColumn + 1 then
    self.direction = 'right'
  elseif destinationNode:getX() == self.nearestTileColumn - 1 then
    self.direction = 'left'
  elseif destinationNode:getY() == self.nearestTileRow - 1 then
    self.direction = 'up'
  elseif destinationNode:getY() == self.nearestTileRow + 1 then
    self.direction = 'down'
  end
end

function Entity:goHome()
  if not self.goingHome then
    self.jumperMap = {}

    local tileIndex = 1
    for i = 1, 8 do
      self.jumperMap[i] = {}
      for j = 1, 10 do
        if MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableTileIds[tileIndex] == 0 then
          table.insert(self.jumperMap[i], 0)
        elseif MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableTileIds[tileIndex] == 180 then
          table.insert(self.jumperMap[i], 1)
        end
        tileIndex = tileIndex + 1
      end
    end

    for k, v in pairs(MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableMapObjects) do
      if v.classType == 'pushable' then
        local tileX = v.tileX
        local tileY = v.tileY
        self.jumperMap[tileY][tileX] = 1
      end
    end

    self.pathNodes = {}
    --self.destinationNodeIndex = 2
    --local startx, starty, endx, endy
    local startx = math.max(1, math.min(10, self.nearestTileColumn))
    local starty = math.max(1, math.min(8, self.nearestTileRow))
    local endx = math.max(1, math.min(10, self.startingTileX))
    local endy = math.max(1, math.min(8, self.startingTileY))

    --PATH DEBUG
    local path = self.myFinder:getPath(startx, starty, endx, endy)
    if path then
      --print(('Path found! Length: %.2f'):format(path:getLength()))
      for node, count in path:nodes() do
        --print(('Step: %d - x: %d - y: %d'):format(count, node:getX(), node:getY()))
        table.insert(self.pathNodes, node)
        --print((node:getX(), node:getY()))
        -- print('X: ' .. tostring(self.pathNodes[1]:getX()))
        -- print('Y: ' .. tostring(self.pathNodes[1]:getY()))
      end
    end
    self.goingHome = true
  end
end

function Entity:updatePath()
  self.jumperMap = {}

  local tileIndex = 1
  for i = 1, 8 do
    self.jumperMap[i] = {}
    for j = 1, 10 do
      if MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableTileIds[tileIndex] == 0 then
        table.insert(self.jumperMap[i], 0)
      elseif MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableTileIds[tileIndex] == 180 then
        table.insert(self.jumperMap[i], 1)
      end
      tileIndex = tileIndex + 1
    end
  end

  for k, v in pairs(MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableMapObjects) do
    if v.classType == 'pushable' then
      local tileX = v.tileX
      local tileY = v.tileY
      self.jumperMap[tileY][tileX] = 1
    end
  end

  --DEBUG BOAR
  for k, v in pairs(MAP[sceneView.currentMap.row][sceneView.currentMap.column].entities) do
    if v.enemy then
      --print('Entity: ' .. tostring(v.type))
      --print(tostring(#MAP[sceneView.currentMap.row][sceneView.currentMap.column].entities))
      --print('updatePathCount' .. tostring(self.updatePathCount))
    end
  end

  self.pathNodes = {}
  self.destinationNodeIndex = 2
  self.goingHome = false


  local startx = math.max(1, math.min(10, self.nearestTileColumn))
  local starty = math.max(1, math.min(8, self.nearestTileRow))
  local endx = math.max(1, math.min(10, gPlayer.nearestLegalTileColumn))
  local endy = math.max(1, math.min(8, gPlayer.nearestLegalTileRow))
  --local endx, endy = math.min(10, gPlayer.nearestTileColumn), math.min(8, gPlayer.nearestTileRow)

  if gPlayer.pitFalling then
    endx = math.max(1, math.min(10, self.startingTileX))
    endy = math.max(1, math.min(8, self.startingTileY))
  end

  --PATH DEBUG
  local path = self.myFinder:getPath(startx, starty, endx, endy)

  if path then
    self.validPath = true
    --print(('Path found! Length: %.2f'):format(path:getLength()))
    for node, count in path:nodes() do
      print(('Step: %d - x: %d - y: %d'):format(count, node:getX(), node:getY()))
      table.insert(self.pathNodes, node)
      --print((node:getX(), node:getY()))
      -- print('X: ' .. tostring(self.pathNodes[1]:getX()))
      -- print('Y: ' .. tostring(self.pathNodes[1]:getY()))
    end
  else
    self.validPath = false
  end
end

function Entity:resetOriginalPosition()
  self.x = self.originalX
  self.y = self.originalY
  self.health = self.originalHealth
  self.locationSet = false
  self.damageFlash = false
  self.flashing = false
  self.corrupted = true
  self.walkSpeed = self.originalWalkSpeed
  self.dx = 0
  self.dy = 0
  self.splashed = false
  self.splashTimer = 0
  self.colorOption = 'corrupted'
  self.splashed = false
  self.pathFindingInitialized = false
  self.pathNodes = {}

  self.aquisCollides = false
  if self.type == 'bat' then
    self:changeAnimation('pursue')
    self:changeState('bat-spawn')
    self.locationSet = false
    self.spawnTimer = self.originalSpawnTimer
    self.pursueTimer = 0
    self.flapActive = false
    --self.pursueTrigger = 1.5 + self.spawnTimer
  end
  if self.type == 'gecko' or self.type == 'geckoC' then
    self.direction = self.originalDirection
    self:changeState('entity-idle')
    self:changeAnimation('idle-right')
    self.animations = self:createAnimations(ENTITY_DEFS['geckoC'].animations)
    self.psystem:setColors(GECKO_CORRUPTED_PARTICLE)
  end
  if self.type == 'boar' then
    self.direction = self.originalDirection
  end
  self.type = self.originalType
  self.offscreen = false
  self.psystem:reset()
end

function Entity:createAnimations(animations)
  local animationsReturned = {}

  for k, animationsDef in pairs(animations) do
    animationsReturned[k] = Animation {
      texture = animationsDef.texture or 'entities',
      frames = animationsDef.frames,
      interval = animationsDef.interval,
      looping = animationsDef.looping
    }
  end
  return animationsReturned
end

function Entity:collides(target)
  return not (self.x + self.width - COLLISION_BUFFER < target.x or self.x + COLLISION_BUFFER > target.x + target.width or
  self.y + self.height - COLLISION_BUFFER < target.y or self.y + COLLISION_BUFFER > target.y + target.height)
end

function Entity:coinCollides(target)
  return not (self.x + self.width - COLLISION_BUFFER < target.x + 4 or self.x + COLLISION_BUFFER > target.x + target.width - 4 or
  self.y + self.height - COLLISION_BUFFER < target.y or self.y + COLLISION_BUFFER > target.y + target.height - 5)
end

function Entity:dialogueCollides(target)
  return not (self.dialogueBoxX + self.dialogueBoxWidth - COLLISION_BUFFER < target.x or self.dialogueBoxX + COLLISION_BUFFER > target.x + target.width or
  self.dialogueBoxY + self.dialogueBoxHeight - COLLISION_BUFFER < target.y or self.dialogueBoxY + COLLISION_BUFFER > target.y + target.height)
end

function Entity:fireSpellCollides(target)
  return not (self.x + self.width - COLLISION_BUFFER < target.x or self.x + COLLISION_BUFFER > target.x + target.width or
  self.y + self.height - COLLISION_BUFFER < target.y + FLAME_COLLISION_BUFFER or self.y + COLLISION_BUFFER > target.y + target.height)
end

function Entity:leftCollidesMapObject(target)
  return not (self.x + 1 > target.x + target.width or self.x + 3 < target.x or
  self.y + 8 > target.y + target.height or self.y + self.height - 2 < target.y)
end

function Entity:rightCollidesMapObject(target)
  return not (self.x + self.width - 3 > target.x + target.width or self.x + self.width - 1 < target.x or
  self.y + 8 > target.y + target.height or self.y + self.height - 2 < target.y)
end

function Entity:topCollidesMapObject(target)
  return not (self.x + 3 > target.x + target.width or self.x + self.width - 3 < target.x or
  self.y + 6 > target.y + target.height or self.y + 8 < target.y)
end

function Entity:topCollidesWallObject(target)
  return not (self.x + 3 > target.x + target.width or self.x + self.width - 3 < target.x or
  self.y + 1 > target.y + target.height or self.y + 3 < target.y)
end

function Entity:leftCollidesWallObject(target)
  return not (self.x + 1 > target.x + target.width or self.x + 3 < target.x or
  self.y + 3 > target.y + target.height or self.y + self.height - 2 < target.y)
end

function Entity:rightCollidesWallObject(target)
  return not (self.x + self.width - 3 > target.x + target.width or self.x + self.width - 1 < target.x or
  self.y + 3 > target.y + target.height or self.y + self.height - 2 < target.y)
end

function Entity:bottomCollidesMapObject(target)
  return not (self.x + 3 > target.x + target.width or self.x + self.width - 3 < target.x or
  self.y + self.height - 2 > target.y + target.height or self.y + self.height < target.y)
end

function Entity:changeState(name)
  self.stateMachine:change(name)
end

function Entity:changeAnimation(name)
  self.currentAnimation = self.animations[name]
end

function Entity:circleCollides(target)
  local castRadius = gPlayer.aquisProjectile.spellLevel
  local biggerX = math.max(self.x + 8, target.x)
  local smallerX = math.min(self.x + 8, target.x)
  local biggerY = math.max(self.y + 8, target.y)
  local smallerY = math.min(self.y + 8, target.y)
  local sideA = biggerX - smallerX
  local sideB = biggerY - smallerY
  local sideCSquared = (sideA * sideA) + (sideB * sideB)
  local sideC = math.sqrt(sideCSquared)
  if sideC <= castRadius + TILE_SIZE / 2 then
    --COLLIDE
    love.graphics.setColor(1,0,0,1)
    return true
  else
    --NOT COLLIDE
    love.graphics.setColor(0,0,1,1)
    return false
  end
end

function Entity:update(dt)
  if not self.pathFindingInitialized then
    self:initPathFinding()
    self.pathFindingInitialized = true
  end

  if not self.validPath and self.pathEnabled then
    self.validPathRetryTimer = self.validPathRetryTimer + dt
    if self.validPathRetryTimer > 1 then
      self:updatePath()
      self.validPathRetryTimer = 0
    end
  end

  --DISTANCE TO PLAYER
  local aLength, bLength, cLength, aSquared, bSquared, cSquared = 0, 0, 0, 0, 0, 0
  aLength = math.abs((gPlayer.x + 8) - (self.x + 8))
  bLength = math.abs((gPlayer.y + 8) - (self.y + 8))
  aSquared = aLength * aLength
  bSquared = bLength * bLength
  cSquared = aSquared + bSquared
  cLength = math.sqrt(cSquared)
  self.distanceToPlayer = cLength

  -- local startx, starty = math.min(10, self.nearestTileColumn), math.min(8, self.nearestTileRow)
  -- local endx, endy = math.min(10, gPlayer.nearestTileColumn), math.min(8, gPlayer.nearestTileRow)

  -- if self.enemy then
  --   if self.path1Long then
  --     if startx == endx and starty == endy then
  --       --print('HELLO BRIGHTSIDE')
  --     else
  --       self.path1Long = false
  --       self:updatePath()
  --       print('UPDATED PATH! PATH NO LONGER 1 LONG')
  --     end
  --   end
  -- end

  if not self.validPath then
    print('HELLO BRIGHTSIDE INVALID PATH')
  end

  --REMOVE ONCE PATH 1 LONG FIX
  -- if startx == endx and starty == endy then
  --   self.path1Long = true
  -- else
  --   self.path1Long = false
  -- end

  if gPlayer.aquisCasting then
    self.aquisCollides = self:circleCollides(gPlayer.aquisProjectile)
  end

  if love.mouse.isDown(1) and gameX and gameY then
    if gameX > self.x and gameX < self.x + self.width and gameY > self.y and gameY < self.y + self.height then
      self.entitySelector = true
    else
      self.entitySelector = false
    end
  end

  --ENTITY RINGS UPDATE
  for k, v in pairs(self.resonanceRings) do
    v:update(dt)
  end

  --REMOVE RINGS
  for i = #self.resonanceRings, 1, -1 do
    if self.resonanceRings[i].luteResonanceAlpha == 0 then
      table.remove(self.resonanceRings, i)
    end
  end


  local knockbackSpeed = SPELL_KNOCKBACK / 3
  --AQUIS TO PLAYER COLLISION
  if self.aquisCollides and self.type ~= 'player' then
    self.hit = true
    if gPlayer.aquisProjectile.direction == 'down' then
      self.dy = knockbackSpeed
    elseif gPlayer.aquisProjectile.direction == 'up' then
      self.dy = -knockbackSpeed
    elseif gPlayer.aquisProjectile.direction == 'left' then
      self.dx = -knockbackSpeed
    elseif gPlayer.aquisProjectile.direction == 'right' then
      self.dx = knockbackSpeed
    end
    self.splashed = true
    self.aquisCollides = false
    self.damageFlash = true
    self.splashTimer = 0
    self.colorOption = 'blue'
    --ADD SPLASH SOUND
  end

  --UNSPLASH
  local splashMax = 10
  if self.splashTimer > splashMax then
    self.splashTimer = 0
    self.splashed = false
    self.psystem:setParticleLifetime(1, 4)
    self.psystem:setColors(GECKO_CORRUPTED_PARTICLE)
    self.walkSpeed = self.originalWalkSpeed
    self.colorOption = 'corrupted'
  end

  --SPLASHED WALK SPEED
  if self.splashed then
    self.splashTimer = self.splashTimer + dt
    self.walkSpeed = 3
  end
  local flashSpeed = .2

  --BAT FLAP
  if self.type == 'bat' then
    if self.flapActive then
      self.flapTimer = self.flapTimer + dt
    end
    if self.flapTimer > self.flapThreshold then
      self.flapTimer = 0
      sfx['bat-flap']:play()
    end
  end
  --[[
  if self.flapTimer > self.flapThreshold then
    self.flapTimer = 0
    sfx['bat-flap']:play()
  end
  if self.type == 'bat' then
    if self.stateName == 'spawn' then
      if self.spawning then
        if self.flapTimer > self.flapThreshold then
          self.flapTimer = 0
          sfx['bat-flap']:play()
        end
      end
    elseif self.stateName == 'pursue' or self.stateName == 'flee' then
      if self.flapTimer > self.flapThreshold then
        self.flapTimer = 0
        sfx['bat-flap']:play()
      end
    end
  end
  --]]

  if self.damageFlash then
    self.damageFlashTimer = self.damageFlashTimer - dt
    if self.damageFlashTimer <= 0 then
      self.flashing = not self.flashing
      self.damageFlashTimer = FLASH_FREQUENCY
    end
    self.damageFlashDuration = self.damageFlashDuration - dt
    if self.damageFlashDuration <= 0 then
      self.damageFlashDuration = FLASH_DURATION
      self.damageFlash = false
      self.flashing = false
    end
  end

  self.nearestTileRow = math.floor((self.y + 8) / TILE_SIZE + 1)
  self.nearestTileColumn = math.floor((self.x + 8) / TILE_SIZE + 1)

  --TODO FIX THE NEAREST LEGAL TILES

  --UPDATE NEAREST TILE ROW COL
  if self.enemy then
    self.nearestTileRow = math.floor((self.y + 8) / TILE_SIZE + 1)
    self.nearestTileColumn = math.floor((self.x + 8) / TILE_SIZE + 1)
  elseif self.type == 'player' then
    if (#MAP[sceneView.currentMap.row][sceneView.currentMap.column].pits == 0) then
      self.nearestLegalTileRow = self.nearestTileRow
      self.nearestLegalTileColumn = self.nearestLegalTileColumn
    end

    local topPitCollision = nil
    local rightPitCollision = nil
    local bottomPitCollision = nil

    if not gPlayer.falling then
      for k, v in pairs(MAP[sceneView.currentMap.row][sceneView.currentMap.column].pits) do
        if gPlayer.footCollider:collides(v, 'pit') then
          sceneView.player.chasmCollided = v
          sceneView.player.pitFalling = true
        end
        if v.tileX == gPlayer.nearestTileColumn and v.tileY == gPlayer.nearestTileRow then
          if not gPlayer.falling and not gPlayer.pitFalling then
            if gPlayer.footCollider.y > v.y + (TILE_SIZE / 2) then
              if self.type == 'player' then
                print('PIT ABOVE US')
                topPitCollision = true
              end
            elseif gPlayer.footCollider.y < v.y + (TILE_SIZE / 2) then
              print('PIT BELOW US')
              bottomPitCollision = true
            elseif gPlayer.footCollider.x + gPlayer.footCollider.width < v.x + (TILE_SIZE / 2) then
              if self.type == 'player' then
                print('PIT TO THE RIGHT')
                rightPitCollision = true
              end
            end
          end
        end
      end
    end

    --DEFAULT LEGAL TILE FROM NEAREST TILE
    if not gPlayer.pitFalling and not gPlayer.falling and not gPlayer.graveyard then
      self.nearestLegalTileRow = self.nearestTileRow
      self.nearestLegalTileColumn = self.nearestTileColumn

      if topPitCollision then
        self.nearestLegalTileRow = self.nearestTileRow + 1
      end
      if rightPitCollision then
        self.nearestLegalTileColumn = self.nearestTileColumn - 1
      end
      if bottomPitCollision then
        self.nearestLegalTileRow = self.nearestTileRow - 1
      end
    end

  end

  self.stateMachine:update(dt)

  if self.currentAnimation then
    self.currentAnimation:update(dt)
  end

  --GECKO PARTICLE SYSTEM
  --GECKO SPLASH
  if self.type == 'gecko' then
    if self.corrupted then
      self.psystem:moveTo(self.x + 8, self.y + 8)
      self.psystem:setParticleLifetime(1, 4)
      self.psystem:setEmissionArea('borderellipse', 2, 2)
      self.psystem:setEmissionRate(40)
      self.psystem:setTangentialAcceleration(0, 4)
      if self.splashed then
        self.psystem:setTangentialAcceleration(0, 3)
        self.psystem:setParticleLifetime(1, 3)
      else
        self.psystem:setColors(GECKO_CORRUPTED_PARTICLE)
        self.psystem:setTangentialAcceleration(2, 6)
      end
      self.psystem:update(dt)
    else
      self.psystem:update(dt)
    end
  end

  --SPELLCAST TO ENTITY COLLISION
  if self.enemy and successfulCast then
    for i = 1, sceneView.spellcastEntityCount do
      local spellX = sceneView.spellcastEntities[i].x
      local spellY = sceneView.spellcastEntities[i].y
      --ENTITY KNOCKBACK FOR SPELL COLLISIONS
      if self:fireSpellCollides(sceneView.spellcastEntities[i]) and not self.hit and self.corrupted then
        self.damageFlash = true
        self.health = math.max(0, self.health - DAMAGE)
        sounds['hurt']:play()
        sfx['fire-blast2']:play()
        if self.x > spellX then
          self.dx = SPELL_KNOCKBACK
        else
          self.dx = -SPELL_KNOCKBACK
        end
        if self.y > spellY then
          self.dy = SPELL_KNOCKBACK
        else
          self.dy = -SPELL_KNOCKBACK
        end
        self.hit = true
        --FIXED TELEPORTING FIX TELEPORTING
        self.offAxis = true
      end
    end
    --SPELLCAST TO BAT COLLISION
  elseif self.type == 'bat' and successfulCast then
    for i = 1, sceneView.spellcastEntityCount do
      local spellX = sceneView.spellcastEntities[i].x
      local spellY = sceneView.spellcastEntities[i].y
      --ENTITY KNOCKBACK FOR SPELL COLLISIONS
      if self:fireSpellCollides(sceneView.spellcastEntities[i]) and not self.hit and self.corrupted and not self.spawning then
        self.damageFlash = true
        self.health = math.max(0, self.health - DAMAGE)
        sfx['bat-damaged']:play()
        sfx['fire-blast2']:play()
        if self.x > spellX then
          self.dx = SPELL_KNOCKBACK
        else
          self.dx = -SPELL_KNOCKBACK
        end
        if self.y > spellY then
          self.dy = SPELL_KNOCKBACK
        else
          self.dy = -SPELL_KNOCKBACK
        end
        self.hit = true
      end
    end
  end

  --SHOULD NEST IN SELF.HIT? WAS CAUSING BUGS
  ---[[
  if self.hit then
    if self.dx > 0 then
      self.dx = math.max(0, self.dx - SLOW_TO_STOP * dt)
    end
    if self.dy > 0 then
      self.dy = math.max(0, self.dy - SLOW_TO_STOP * dt)
    end
    if self.dx < 0 then
      self.dx = math.min(0, self.dx + SLOW_TO_STOP * dt)
    end
    if self.dy < 0 then
      self.dy = math.min(0, self.dy + SLOW_TO_STOP * dt)
    end
  end
  --]]

  --self.x = self.x + self.dx * dt
  --self.y = self.y + self.dy * dt
  --
  self.x = self.x + self.dx * dt
  self.y = self.y + self.dy * dt

  --KNOCKBACK FINISHES
  if self.hit then
    if self.dx == 0 and self.dy == 0 then
      self.offAxis = true
      self.hit = false
      self.nearestTileRow = math.floor((self.y + 8) / TILE_SIZE + 1)
      self.nearestTileColumn = math.floor((self.x + 8) / TILE_SIZE + 1)
      if self.enemy and self.pathEnabled then
        self:updatePath()
        self:calculateDirection()
        print('UPDATED PATH! WE SLOWED TO A STOP')
      end
      --CALCULATE PIXEL OFFSET OF GRID ALIGNMENT
    end
  end

  self.dialogueBox.x = self.x
  self.dialogueBox.y = self.y
  ---[[


  --TODO
  if self.type == 'gecko' and self.corrupted then
    --BOUNDARY LIMIT ENTITY CLAMPING
    --TOP BOUNDARY
    if self.y <= -SIDE_EDGE_BUFFER_PLAYER then
      self.y = -SIDE_EDGE_BUFFER_PLAYER
    end

    --RIGHT BOUNDARY
    if self.x + self.width >= VIRTUAL_WIDTH + SIDE_EDGE_BUFFER_PLAYER then
      self.x = VIRTUAL_WIDTH + SIDE_EDGE_BUFFER_PLAYER - self.width
    end

    --BOTTOM BOUNDARY
    if self.y + self.height >= SCREEN_HEIGHT_LIMIT + BOTTOM_BUFFER then
      self.y = SCREEN_HEIGHT_LIMIT + BOTTOM_BUFFER - self.height
    end

    --LEFT BOUNDARY
    if self.x <= -SIDE_EDGE_BUFFER_PLAYER then
      self.x = -SIDE_EDGE_BUFFER_PLAYER
    end
  end


  --ENTITY TO MAP OBJECT COLLISION DETECTION
  ---[[
  for k, v in pairs(MAP[sceneView.currentMap.row][sceneView.currentMap.column].collidableMapObjects) do
    local object = v
    --ENTITY TO COLLIABLE MAP OBJECT -TO PUSHABLE
    if self.type == 'spellcast' then
      break
    end
    if v.active and self.pathEnabled then
      if self:leftCollidesMapObject(object) then
        self.x = object.x + object.width - AABB_SIDE_COLLISION_BUFFER
      end
      if self:rightCollidesMapObject(object) then
        self.x = object.x - self.width + AABB_SIDE_COLLISION_BUFFER
      end
      if self:topCollidesMapObject(object) then
        self.y = object.y + object.height - AABB_TOP_COLLISION_BUFFER
      end
      if self:bottomCollidesMapObject(object) then
        self.y = object.y - self.height
      end
    end
  end
  --ENTITY TO PIT COLLISION
  if self.enemy then
    for k, pit in pairs(MAP[sceneView.currentMap.row][sceneView.currentMap.column].pits) do
      if self.pathEnabled then
        if self:leftCollidesMapObject(pit) then
          self.x = pit.x + pit.width - AABB_SIDE_COLLISION_BUFFER
        end
        if self:rightCollidesMapObject(pit) then
          self.x = pit.x - self.width + AABB_SIDE_COLLISION_BUFFER
        end
        if self:topCollidesMapObject(pit) then
          self.y = pit.y + pit.height - AABB_TOP_COLLISION_BUFFER
        end
        if self:bottomCollidesMapObject(pit) then
          self.y = pit.y - self.height
        end
      end
    end
  end
end

function Entity:processAI(params, dt, player)
  self.stateMachine:processAI(params, dt, player)
end

function Entity:render(adjacentOffsetX, adjacentOffsetY)
  if self.type ~= 'spellcast' then
    if self.flashing then
      love.graphics.setColor(RED)
    else
      love.graphics.setColor(WHITE)
    end
  end

  self.x, self.y = self.x + (adjacentOffsetX or 0), self.y + (adjacentOffsetY or 0)

  --love.graphics.setColor(230/255,20/255,20/255,1)
  if self.type == 'gecko' then
    love.graphics.setColor(WHITE)
    if self.stateMachine.current.stateName == 'flee' then
      love.graphics.setColor(1,1,1,self.stateMachine.current.alpha/255)
    end
    self.psystem:setColors(GECKO_CORRUPTED_PARTICLE)
    love.graphics.draw(self.psystem, math.floor(adjacentOffsetX), math.floor(adjacentOffsetY))
  end
  if self.type == 'gecko' then --IF TYPE HAS PARTICLE SYSTEM TODO
    if self.stateMachine.current.stateName == 'flee' then
      love.graphics.setColor(1,1,1,self.stateMachine.current.alpha/255)
    end
  end

  if self.type == 'boar' then
    if self.colorOption == 'blue' then
      local color = SPLASHED_BOAR_COLOR
      love.graphics.setColor(color[1], color[2], color[3], self.stateMachine.current.alpha/255)
    end
  end

  if self.type == 'gecko' then
    --CORRUPT
    if self.colorOption == 'corrupted' then
      local color = CORRUPT_GECKO_COLOR
      love.graphics.setColor(color[1], color[2], color[3], self.stateMachine.current.alpha/255)
    end
    if self.colorOption == 'cleansed' then
      --CLEANSED
      local color = CLEANSED_GECKO_COLOR
      love.graphics.setColor(color[1], color[2], color[3], self.stateMachine.current.alpha/255)
    end


    if self.splashed then
      local color = SPLASHED_GECKO_COLOR
      love.graphics.setColor(color[1], color[2], color[3], self.stateMachine.current.alpha/255)
    elseif not self.damageFlash and not self.colorOption == 'cleansed' then
      local color = CORRUPTED_GECKO_COLOR
      love.graphics.setColor(color[1], color[2], color[3], self.stateMachine.current.alpha/255)
    end

    if self.damageFlash then
      if self.flashing then
        local color = DAMAGED_GECKO_COLOR
        love.graphics.setColor(color[1], color[2], color[3], self.stateMachine.current.alpha/255)
      else
        local color = SPLASHED_GECKO_COLOR
        love.graphics.setColor(color[1], color[2], color[3], self.stateMachine.current.alpha/255)
      end
    end
  end

  self.stateMachine:render()

  --DISTANCE TO PLAYER
  --love.graphics.print(tostring(self.distanceToPlayer), self.x, self.y)

  --NEAREST TILE RENDER
  if self.type ~= 'spellcast' then
    if self.type == 'player' then
      love.graphics.setColor(0,0,1, 100/255)
      --NEAREST LEGAL TILE RENDER
      -- love.graphics.rectangle('fill', self.nearestLegalTileColumn * TILE_SIZE - TILE_SIZE, self.nearestLegalTileRow * TILE_SIZE - TILE_SIZE, TILE_SIZE, TILE_SIZE)
      -- love.graphics.setColor(1,1,1, 250/255)
      --NEAREST TILE RENDER
      --love.graphics.rectangle('fill', self.nearestTileColumn * TILE_SIZE - TILE_SIZE, self.nearestTileRow * TILE_SIZE - TILE_SIZE, TILE_SIZE, TILE_SIZE)
    end
  end
  -- love.graphics.setColor(WHITE)
  --love.graphics.setColor(BLACK)
  -- love.graphics.print('row: ' .. tostring(self.nearestTileRow), self.x, self.y)
  -- love.graphics.print('col: ' .. tostring(self.nearestTileColumn), self.x, self.y + 5)

  --ENTITY SELECTOR
  if self.entitySelector then
    love.graphics.setColor(WHITE)
    love.graphics.rectangle('line', math.floor(self.x), math.floor(self.y), self.width, self.height)
    love.graphics.print('axisAligned: ' .. tostring(self.axisAligned), 4, 4)
    love.graphics.print('aiPath: ' .. tostring(self.aiPath), 4, 14)
    love.graphics.print('walkSpeed: ' .. tostring(self.walkSpeed), 4, 4 + 20)
    --love.graphics.print('damageFlash: ' .. tostring(self.damageFlash), 4, 4)
    --love.graphics.print('splash: ' .. tostring(self.splashed), 4, 4 + 10)
    --love.graphics.print('walkSpeed: ' .. tostring(self.walkSpeed), 4, 4 + 20)
  end
  --GECKO DEBUG
  --love.graphics.print(tostring(self.hit), self.x + 12, self.y)
  --love.graphics.print(tostring(self.dy), self.x + 12, self.y + 10)
  self.x, self.y = self.x - (adjacentOffsetX or 0), self.y - (adjacentOffsetY or 0)

  --love.graphics.setColor(0,1,0,1)
  --love.graphics.circle('line', self.x + 8, self.y + 8, TILE_SIZE / 2)

  --love.graphics.circle('line', self.x, self.y, TILE_SIZE / 2)
  --CIRCLE COLLISION
  --
  -- if gPlayer.aquisCasting then
  --   local aquisCollides = self:circleCollides(gPlayer.aquisProjectile)
  --   if aquisCollides then
  --     love.graphics.setColor(1,0,0,1)
  --   else
  --     love.graphics.setColor(0,0,1,1)
  --   end
  -- end

  --PATH NODE RENDER
  --
  -- if #self.pathNodes > 0 then
  --   local steps = #self.pathNodes
  --   local alphaSteps = (255 - 120) / steps
  --   local currentAlpha = 120
  --
  --   love.graphics.setLineWidth(2)
  --   for node, nodes in ipairs(self.pathNodes) do
  --     if self.enemy then
  --       -- love.graphics.setColor(1, 0, 0, currentAlpha / 255)
  --       love.graphics.setColor(self.pathColor)
  --       love.graphics.rectangle('line', nodes:getX() * TILE_SIZE - TILE_SIZE, nodes:getY() * TILE_SIZE - TILE_SIZE, TILE_SIZE, TILE_SIZE)
  --       currentAlpha = currentAlpha + alphaSteps
  --     end
  --   end
  -- end


  -- ENTITY RING RESONANCE RENDER
  for k, v in pairs(self.resonanceRings) do
    v:render()
  end

  --DEBUG
  love.graphics.setColor(WHITE)
  if self.type == 'player' then
    -- love.graphics.print('chasmFalling: ' .. tostring(self.chasmFalling), self.x, self.y)
    -- love.graphics.print('Falling: ' .. tostring(self.falling), self.x, self.y + 5)
    --love.graphics.print('damageFlash: ' .. tostring(gPlayer.damageFlash), 0, 0)
  end
  --ENEMY DEBUG
  --[[
  if self.enemy then
    love.graphics.print('walkSpeed: ' .. tostring(self.walkSpeed), self.x, self.y + 5)
    --love.graphics.print('goingHome: ' .. tostring(self.goingHome), self.x, self.y + 10)
  end
  --]]
end

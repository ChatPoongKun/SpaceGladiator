-- Mockup Tech Tree progression state, orbital edge sampler, and undirected-BFS Fog-of-War.
-- Purely in-memory for UI/UX testing; does not unlock gameplay modules or alter ship stats yet.

local TechTreeData = require("src.data.tech_tree_data")
local ChassisData = require("src.data.chassis_data")

local TechTree = {}
TechTree.__index = TechTree

local DEFAULT_RING_STEP = TechTreeData.RING_STEP or 110
local DEFAULT_SPOKE_STEP = TechTreeData.SPOKE_STEP_DEG or 30

local function hypot(dx, dy)
    return math.sqrt(dx * dx + dy * dy)
end

local function normDeg(deg)
    local d = (tonumber(deg) or 0) % 360
    if d < 0 then d = d + 360 end
    return d
end

local function shortestDeltaDeg(fromDeg, toDeg)
    local d = normDeg(toDeg) - normDeg(fromDeg)
    if d > 180 then d = d - 360 end
    if d < -180 then d = d + 360 end
    return d
end

local function nodeWorldPos(node, ringStep)
    if not node or (node.ring or 0) <= 0 then
        return 0, 0
    end
    local r = node.ring * ringStep
    local rad = math.rad(node.angleDeg or 0)
    return math.cos(rad) * r, math.sin(rad) * r
end

local function pickRadialSpoke(fromNode, toNode, spokeStep)
    if (fromNode.ring or 0) == 0 then
        return normDeg(math.floor(((toNode.angleDeg or 0) / spokeStep) + 0.5) * spokeStep)
    end
    if (toNode.ring or 0) == 0 then
        return normDeg(math.floor(((fromNode.angleDeg or 0) / spokeStep) + 0.5) * spokeStep)
    end

    local a1 = normDeg(fromNode.angleDeg)
    local a2 = normDeg(toNode.angleDeg)
    local delta = shortestDeltaDeg(a1, a2)

    local rem = a1 % spokeStep
    if math.abs(rem) < 0.001 or math.abs(spokeStep - rem) < 0.001 then
        return normDeg(math.floor((a1 / spokeStep) + 0.5) * spokeStep)
    end

    local bestSpoke = nil
    local bestDist = math.huge
    for s = 0, 360 - spokeStep, spokeStep do
        local dFromA1 = shortestDeltaDeg(a1, s)
        local valid = false
        local dist = 0
        if delta > 0 and dFromA1 >= 0 and dFromA1 <= delta + 0.001 then
            valid = true
            dist = dFromA1
        elseif delta < 0 and dFromA1 <= 0 and dFromA1 >= delta - 0.001 then
            valid = true
            dist = math.abs(dFromA1)
        end
        if valid and dist < bestDist then
            bestDist = dist
            bestSpoke = s
        end
    end
    if bestSpoke ~= nil then
        return bestSpoke
    end

    local sLow = math.floor(a1 / spokeStep) * spokeStep
    local sHigh = normDeg(sLow + spokeStep)
    local dLow = math.abs(shortestDeltaDeg(a1, sLow))
    local dHigh = math.abs(shortestDeltaDeg(a1, sHigh))
    if math.abs(dLow - dHigh) < 0.001 then
        if math.abs(shortestDeltaDeg(a2, sLow)) <= math.abs(shortestDeltaDeg(a2, sHigh)) then
            return sLow
        end
        return sHigh
    end
    return (dLow < dHigh) and sLow or sHigh
end

local function sampleEdgePolyline(fromNode, toNode, ringStep, spokeStep)
    local pts = {}
    local function pushPt(x, y)
        local n = #pts
        if n == 0 or hypot(pts[n].x - x, pts[n].y - y) > 0.5 then
            pts[n + 1] = { x = x, y = y }
        end
    end
    local function pushArc(radius, startDeg, endDeg)
        local d = shortestDeltaDeg(startDeg, endDeg)
        if math.abs(d) < 0.05 or radius <= 0 then return end
        local steps = math.max(4, math.ceil(math.abs(d) / 4))
        for i = 0, steps do
            local rad = math.rad(startDeg + (d * i) / steps)
            pushPt(math.cos(rad) * radius, math.sin(rad) * radius)
        end
    end

    local sx, sy = nodeWorldPos(fromNode, ringStep)
    local ex, ey = nodeWorldPos(toNode, ringStep)
    pushPt(sx, sy)

    local spoke = nil
    if (fromNode.ring or 0) == (toNode.ring or 0) then
        pushArc((fromNode.ring or 0) * ringStep, fromNode.angleDeg or 0, toNode.angleDeg or 0)
    else
        spoke = pickRadialSpoke(fromNode, toNode, spokeStep)
        local rFrom = (fromNode.ring or 0) * ringStep
        local rTo = (toNode.ring or 0) * ringStep
        local spokeRad = math.rad(spoke)

        if (fromNode.ring or 0) > 0 then
            pushArc(rFrom, fromNode.angleDeg or 0, spoke)
        end
        pushPt(math.cos(spokeRad) * rFrom, math.sin(spokeRad) * rFrom)
        pushPt(math.cos(spokeRad) * rTo, math.sin(spokeRad) * rTo)
        if (toNode.ring or 0) > 0 then
            pushArc(rTo, spoke, toNode.angleDeg or 0)
        end
        pushPt(ex, ey)
    end

    local cumLen = { 0 }
    local totalLen = 0
    for i = 2, #pts do
        totalLen = totalLen + hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)
        cumLen[i] = totalLen
    end

    return {
        from = fromNode.id,
        to = toNode.id,
        spoke = spoke,
        pts = pts,
        cumLen = cumLen,
        totalLen = totalLen,
    }
end

function TechTree.new()
    return setmetatable({
        unlocked = {},
        trees = {},
        visCache = {},
    }, TechTree)
end

function TechTree:_buildTree(chassisId)
    local raw = TechTreeData.trees and TechTreeData.trees[chassisId] or nil
    local chDef = ChassisData.get(chassisId)
    local ringStep = DEFAULT_RING_STEP
    local spokeStep = DEFAULT_SPOKE_STEP

    local nodes = {}
    local nodeById = {}
    local startId = nil
    local maxRing = 1
    local isPlaceholder = (raw == nil)

    if raw and type(raw.nodes) == "table" and #raw.nodes > 0 then
        for _, rn in ipairs(raw.nodes) do
            local tier = rn.tier or "small"
            local ring = (tier == "start") and 0 or (tonumber(rn.ring) or 1)
            local angleDeg = (tier == "start") and 0 or normDeg(rn.angleDeg or 0)
            local wx, wy = nodeWorldPos({ ring = ring, angleDeg = angleDeg }, ringStep)
            local unlockTargets = {}
            if type(rn.unlockTargets) == "table" then
                for _, tid in ipairs(rn.unlockTargets) do
                    if type(tid) == "string" then
                        local trimmed = tid:match("^%s*(.-)%s*$")
                        if trimmed and trimmed ~= "" then
                            unlockTargets[#unlockTargets + 1] = trimmed
                        end
                    end
                end
            elseif type(rn.unlockTarget) == "string" then
                local trimmed = rn.unlockTarget:match("^%s*(.-)%s*$")
                if trimmed and trimmed ~= "" then
                    unlockTargets[#unlockTargets + 1] = trimmed
                end
            end
            local node = {
                id = rn.id,
                name = rn.name,
                tier = tier,
                ring = ring,
                angleDeg = angleDeg,
                x = wx,
                y = wy,
                nodeType = rn.nodeType or ((tier == "large") and "module" or (tier == "medium" and "rig" or "upgrade")),
                category = rn.category or "any",
                unlockScope = rn.unlockScope or "chassis",
                cost = tonumber(rn.cost) or 0,
                prerequisites = rn.prerequisites or {},
                unlockTargets = unlockTargets,
                designSpec = rn.designSpec,
            }
            if tier == "start" then
                startId = node.id
            end
            if ring > maxRing then maxRing = ring end
            nodes[#nodes + 1] = node
            nodeById[node.id] = node
        end
    end

    if not startId then
        startId = "start_" .. tostring(chassisId)
        local startNode = {
            id = startId,
            name = chDef and ChassisData.getName(chDef) or tostring(chassisId),
            tier = "start",
            ring = 0,
            angleDeg = 0,
            x = 0,
            y = 0,
            nodeType = "upgrade",
            category = "any",
            unlockScope = "chassis",
            cost = 0,
            prerequisites = {},
            designSpec = chDef and ChassisData.getDescription(chDef) or nil,
        }
        table.insert(nodes, 1, startNode)
        nodeById[startId] = startNode
    end

    local incoming = {}
    local outgoing = {}
    local adjUndirected = {}
    for _, n in ipairs(nodes) do
        incoming[n.id] = {}
        outgoing[n.id] = {}
        adjUndirected[n.id] = {}
    end

    local edges = {}
    local edgeSeen = {}
    local function addEdge(fromId, toId)
        if not fromId or not toId or fromId == toId then return end
        if not nodeById[fromId] or not nodeById[toId] then return end
        local key = fromId .. "->" .. toId
        if edgeSeen[key] then return end
        edgeSeen[key] = true
        local edge = { from = fromId, to = toId }
        edges[#edges + 1] = edge
        outgoing[fromId][#outgoing[fromId] + 1] = toId
        incoming[toId][#incoming[toId] + 1] = fromId
        adjUndirected[fromId][#adjUndirected[fromId] + 1] = toId
        adjUndirected[toId][#adjUndirected[toId] + 1] = fromId
    end

    if raw and type(raw.edges) == "table" and #raw.edges > 0 then
        for _, e in ipairs(raw.edges) do
            addEdge(e.from, e.to)
        end
    else
        for _, n in ipairs(nodes) do
            for _, pid in ipairs(n.prerequisites or {}) do
                addEdge(pid, n.id)
            end
        end
    end

    local edgePaths = {}
    local edgePathByKey = {}
    for idx, e in ipairs(edges) do
        local poly = sampleEdgePolyline(nodeById[e.from], nodeById[e.to], ringStep, spokeStep)
        poly.index = idx
        edgePaths[idx] = poly
        edgePathByKey[e.from .. "->" .. e.to] = poly
    end

    return {
        chassisId = chassisId,
        code = (raw and raw.code) or (chDef and chDef.code) or string.upper(string.sub(tostring(chassisId), 1, 3)),
        name = (raw and raw.name) or (chDef and ChassisData.getName(chDef)) or tostring(chassisId),
        color = (raw and raw.color) or "#45e6ff",
        isPlaceholder = isPlaceholder,
        ringStep = ringStep,
        spokeStep = spokeStep,
        maxRing = maxRing,
        startId = startId,
        nodes = nodes,
        nodeById = nodeById,
        edges = edges,
        edgePaths = edgePaths,
        edgePathByKey = edgePathByKey,
        incoming = incoming,
        outgoing = outgoing,
        adjUndirected = adjUndirected,
    }
end

function TechTree:getTree(chassisId)
    if not self.trees[chassisId] then
        self.trees[chassisId] = self:_buildTree(chassisId)
    end
    return self.trees[chassisId]
end

function TechTree:ensureChassisInit(chassisId)
    local tree = self:getTree(chassisId)
    if not self.unlocked[chassisId] then
        self.unlocked[chassisId] = { [tree.startId] = true }
        self.visCache[chassisId] = nil
    end
    return self.unlocked[chassisId]
end

function TechTree:isUnlocked(chassisId, nodeId)
    local set = self:ensureChassisInit(chassisId)
    return set[nodeId] == true
end

function TechTree:canUnlock(chassisId, nodeId)
    local tree = self:getTree(chassisId)
    local node = tree.nodeById[nodeId]
    if not node or node.tier == "start" then
        return false
    end
    local set = self:ensureChassisInit(chassisId)
    if set[nodeId] then
        return false
    end
    local inc = tree.incoming[nodeId]
    if not inc or #inc == 0 then
        return false
    end
    for _, prereqId in ipairs(inc) do
        if not set[prereqId] then
            return false
        end
    end
    return true
end

function TechTree:canUnassign(chassisId, nodeId)
    local tree = self:getTree(chassisId)
    local node = tree.nodeById[nodeId]
    if not node or node.tier == "start" then
        return false
    end
    local set = self:ensureChassisInit(chassisId)
    if not set[nodeId] then
        return false
    end
    local out = tree.outgoing[nodeId]
    if out then
        for _, childId in ipairs(out) do
            if set[childId] then
                return false
            end
        end
    end
    return true
end

function TechTree:unlockNode(chassisId, nodeId)
    if not self:canUnlock(chassisId, nodeId) then
        return false
    end
    local set = self:ensureChassisInit(chassisId)
    set[nodeId] = true
    self.visCache[chassisId] = nil
    return true
end

function TechTree:unassignNode(chassisId, nodeId)
    if not self:canUnassign(chassisId, nodeId) then
        return false
    end
    local set = self:ensureChassisInit(chassisId)
    set[nodeId] = nil
    self.visCache[chassisId] = nil
    return true
end

function TechTree:getUnlockedCount(chassisId)
    local tree = self:getTree(chassisId)
    local set = self:ensureChassisInit(chassisId)
    local count = 0
    for id, on in pairs(set) do
        if on and id ~= tree.startId then
            count = count + 1
        end
    end
    return count
end

-- Computes undirected BFS hop distance from the unlocked frontier:
--   dist == 0: unlocked
--   dist == 1 or 2: revealed (clearly visible & inspectable, including missing AND partners)
--   dist >= 3 or nil: fog (presence-only cosmic silhouette; details hidden)
function TechTree:computeVisibility(chassisId)
    if self.visCache[chassisId] then
        return self.visCache[chassisId]
    end
    local tree = self:getTree(chassisId)
    local set = self:ensureChassisInit(chassisId)

    local dist = {}
    local state = {}
    local queue = {}
    local head = 1

    for _, n in ipairs(tree.nodes) do
        if set[n.id] then
            dist[n.id] = 0
            state[n.id] = "unlocked"
            queue[#queue + 1] = n.id
        end
    end

    while head <= #queue do
        local cur = queue[head]
        head = head + 1
        local nextDist = dist[cur] + 1
        for _, nb in ipairs(tree.adjUndirected[cur] or {}) do
            if dist[nb] == nil then
                dist[nb] = nextDist
                state[nb] = (nextDist <= 2) and "revealed" or "fog"
                queue[#queue + 1] = nb
            end
        end
    end

    for _, n in ipairs(tree.nodes) do
        if dist[n.id] == nil then
            state[n.id] = "fog"
        end
    end

    local vis = { dist = dist, state = state }
    self.visCache[chassisId] = vis
    return vis
end

return TechTree

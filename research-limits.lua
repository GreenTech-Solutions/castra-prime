---@param technology LuaTechnology
---@return number
local function get_taken_levels(technology)
    local levels = technology.level - technology.prototype.level
    if technology.researched then
        levels = levels + 1
    end
    return levels
end

---@param technology LuaTechnology
---@return boolean
local function is_repeatable(technology)
    return technology.prototype.max_level == 4294967295
end

---@param technology LuaTechnology
---@return boolean
local function only_adds_artillery_range(technology)
    local effects = technology.prototype.effects
    if not effects or #effects == 0 then
        return false
    end

    for _, effect in pairs(effects) do
        if effect.type ~= "artillery-range" then
            return false
        end
    end

    return true
end

---@param technology LuaTechnology
---@return boolean
local function is_limit_reached(technology)
    if only_adds_artillery_range(technology) then
        local limit = settings.global["castra-prime-artillery-range-limit"].value
        if limit == 0 then
            return false
        end

        local taken_levels = 0
        for _, force_technology in pairs(technology.force.technologies) do
            if only_adds_artillery_range(force_technology) then
                taken_levels = taken_levels + get_taken_levels(force_technology)
            end
        end
        return taken_levels >= limit
    end

    if is_repeatable(technology) then
        local limit = settings.global["castra-prime-repeatable-research-limit"].value
        return limit > 0 and get_taken_levels(technology) >= limit
    end

    return false
end

return {
    is_limit_reached = is_limit_reached
}

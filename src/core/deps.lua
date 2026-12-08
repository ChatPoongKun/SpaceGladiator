local Deps = {}

function Deps.check(owner, deps, keys)
    if type(deps) ~= "table" then
        error(string.format("[%s] expected deps table, got %s", tostring(owner), type(deps)), 2)
    end
    for i = 1, #keys do
        local k = keys[i]
        if deps[k] == nil then
            error(string.format("[%s] missing required dependency: %s", tostring(owner), tostring(k)), 2)
        end
    end
    return deps
end

return Deps

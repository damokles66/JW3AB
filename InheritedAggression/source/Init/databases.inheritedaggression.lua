local DatabaseConfig = module(...)
local tConfig = {
    tLoad = {},
    tCreateAndMerge = {},
}
DatabaseConfig.GetDatabaseConfig = function()
    return tConfig
end

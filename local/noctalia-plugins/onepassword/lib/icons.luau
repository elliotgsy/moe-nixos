--!nonstrict
-- Site icons for the service, from the service the 1Password apps use for
-- their "rich icons". Only a host name is ever sent, and only when the icons
-- setting is on and the shell is not in offline mode.
--
-- Icons are cached for good in the plugin data directory as <host>.png.
-- Hosts the service has no icon for are remembered so they are not asked
-- for again until RETRY_DAYS have passed.

local M = {}

local BASE = "https://c.1password.com/richicons/images/login/120/"
local PARALLEL = 3
local RETRY_DAYS = 14
-- Republish the item list after this many new icons, and once at the end.
local BATCH = 20

local dir = nil
local have = {} -- host -> path of a cached icon
local missing = {} -- host -> unix seconds of the failed lookup
local queued = {} -- host -> true while waiting or downloading
local probed = {} -- host -> true once the cache directory was checked for it
local queue = {}
local active = 0
local fresh = 0
local onProgress = nil
local loaded = false

local function now()
  return math.floor(noctalia.nowMs() / 1000)
end

local function missingPath()
  return dir .. "/missing.json"
end

local function load()
  if loaded then
    return dir ~= nil
  end
  loaded = true
  local data = noctalia.pluginDataDir()
  if type(data) ~= "string" then
    return false
  end
  dir = data .. "/icons"
  noctalia.mkdirAll(dir)
  local raw = noctalia.readFile(missingPath())
  if type(raw) == "string" then
    local decoded = noctalia.json.decode(raw)
    if type(decoded) == "table" then
      for host, at in decoded do
        if type(host) == "string" and type(at) == "number" then
          missing[host] = at
        end
      end
    end
  end
  return true
end

local function saveMissing()
  local encoded = noctalia.json.encode(missing)
  if type(encoded) == "string" then
    noctalia.writeFile(missingPath(), encoded)
  end
end

-- The host of an address, lower case, or nil when it is not a plain DNS
-- name. That also keeps anything odd out of the request and the file name.
function M.hostOf(url)
  if type(url) ~= "string" or url == "" then
    return nil
  end
  local rest = string.lower(url)
  rest = (string.gsub(rest, "^%a[%w%+%.%-]*://", ""))
  rest = string.match(rest, "^[^/?#]*") or ""
  rest = (string.gsub(rest, "^.*@", ""))
  rest = (string.gsub(rest, ":%d*$", ""))
  if #rest > 253 or string.match(rest, "^%w[%w%.%-]*%.%a[%w%-]*$") == nil then
    return nil
  end
  if string.find(rest, "..", 1, true) ~= nil then
    return nil
  end
  return rest
end

-- github.com for gist.github.com, example.org for www.example.org.
local function candidates(host)
  local list = { host }
  local rest = host
  for _ = 1, 3 do
    local parent = string.match(rest, "^[^.]+%.(.+%..+)$")
    if parent == nil then
      break
    end
    table.insert(list, parent)
    rest = parent
  end
  return list
end

local function isPng(path)
  local data = noctalia.readFile(path)
  return type(data) == "string" and string.sub(data, 1, 4) == "\137PNG"
end

local pump

local function settle()
  active -= 1
  if fresh >= BATCH or (active == 0 and #queue == 0) then
    if active == 0 and #queue == 0 then
      saveMissing()
    end
    if fresh > 0 and onProgress ~= nil then
      fresh = 0
      onProgress()
    end
  end
  pump()
end

local function fetch(host, names, index)
  if index > #names then
    missing[host] = now()
    queued[host] = nil
    settle()
    return
  end
  local dest = `{dir}/{host}.png`
  local started = noctalia.download(BASE .. names[index] .. ".png", dest, function(ok)
    if ok and isPng(dest) then
      have[host] = dest
      queued[host] = nil
      fresh += 1
      settle()
      return
    end
    if noctalia.fileExists(dest) then
      noctalia.removeFile(dest)
    end
    fetch(host, names, index + 1)
  end)
  if not started then
    queued[host] = nil
    settle()
  end
end

pump = function()
  while active < PARALLEL and #queue > 0 do
    local host = table.remove(queue, 1)
    active += 1
    fetch(host, candidates(host), 1)
  end
end

-- Called when new icons have arrived and the items should be published again.
function M.onProgress(callback)
  onProgress = callback
end

-- Sets `icon` on every item that has a cached icon. With `download`, queues
-- the hosts that have none yet.
function M.apply(items, download)
  if not load() then
    return
  end
  local cutoff = now() - RETRY_DAYS * 86400
  for _, item in items do
    local host = M.hostOf(item.url)
    item.icon = nil
    if host ~= nil then
      local path = have[host]
      if path == nil and not queued[host] and not probed[host] then
        probed[host] = true
        local candidate = `{dir}/{host}.png`
        if noctalia.fileExists(candidate) then
          have[host] = candidate
          path = candidate
        end
      end
      if path ~= nil then
        item.icon = path
      elseif download and not queued[host] and (missing[host] == nil or missing[host] < cutoff) then
        queued[host] = true
        table.insert(queue, host)
      end
    end
  end
  pump()
end

-- Forget what is still waiting, for a lock.
function M.cancel()
  for _, host in queue do
    queued[host] = nil
  end
  queue = {}
end

return M

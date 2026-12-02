--!nonstrict
-- Shared by every entry. Each entry gets its own copy: entries run in
-- separate VMs and only exchange plain values through noctalia.state.

local M = {}

M.PLUGIN = "elliotgsy/audio-mixer"
M.PANEL = M.PLUGIN .. ":mixer"

-- Node names of the panel's own level meters, which never show as streams.
M.METER_PREFIX = "audio-mixer-meter"

function M.tr(key, subst)
  if subst ~= nil then
    return noctalia.tr(key, subst)
  end
  return noctalia.tr(key)
end

function M.str(value, fallback)
  if type(value) == "string" then
    return value
  end
  return fallback or ""
end

function M.num(value, fallback)
  if type(value) == "number" then
    return value
  end
  return fallback
end

function M.list(value)
  if type(value) == "table" then
    return value
  end
  return {}
end

-- One argument for a /bin/sh command line.
function M.quote(text)
  return "'" .. string.gsub(tostring(text), "'", "'\\''") .. "'"
end

-- "sh <plugin dir>/<name>", so the helper needs no executable bit.
function M.script(name)
  return "sh " .. M.quote(M.str(noctalia.pluginDir(), ".") .. "/" .. name)
end

-- The service's `audio`, with every field present.
function M.model(value)
  local source = if type(value) == "table" then value else {}
  return {
    ready = source.ready == true,
    error = M.str(source.error),
    sinks = M.list(source.sinks),
    sources = M.list(source.sources),
    playback = M.list(source.playback),
    capture = M.list(source.capture),
    cards = M.list(source.cards),
    defaultSink = M.num(source.defaultSink, nil),
    defaultSource = M.num(source.defaultSource, nil),
  }
end

function M.find(entries, id)
  if id == nil then
    return nil
  end
  for _, entry in entries do
    if entry.id == id then
      return entry
    end
  end
  return nil
end

-- 0.81 -> "81%"
function M.percent(volume)
  return `{math.floor(M.num(volume, 0) * 100 + 0.5)}%`
end

-- The loudest a volume slider goes: 1, or 1.5 with the shell's overdrive.
function M.maxVolume()
  local ok, overdrive = pcall(noctalia.getSetting, "audio.enable_overdrive")
  return if ok and overdrive == true then 1.5 else 1
end

-- The same glyphs as the shell's own volume widget.
function M.volumeGlyph(volume, muted, input)
  local silent = muted or math.floor(M.num(volume, 0) * 100 + 0.5) == 0
  if input then
    return if silent then "microphone-mute" else "microphone"
  end
  if silent then
    return "volume-mute"
  end
  return if volume < 0.4 then "volume-low" else "volume-high"
end

-- Runs `run(key, value, done)` for the newest value of each key, one at a
-- time per key: a slider reports far more values than a command can keep up
-- with, and only the last one matters.
function M.latest(run)
  local waiting = {}
  local busy = {}
  local pump
  pump = function(key)
    if busy[key] or waiting[key] == nil then
      return
    end
    local value = waiting[key]
    waiting[key] = nil
    busy[key] = true
    run(key, value, function()
      busy[key] = false
      pump(key)
    end)
  end
  return function(key, value)
    waiting[key] = value
    pump(key)
  end
end

-- ── Preferences ──────────────────────────────────────────────────────────────
-- prefs.json in the plugin's data directory. Written by the panel, read by
-- the service when it restores hardware levels.
--   tab      the tab the panel opens on
--   hidden   [card name][control key] = true
--   linked   [card name][control key] = whether its channels move together
--   names    [card name][control or channel key] = what it is called here
--   saved    [card name][control key] = { iface, name, index, values }

local function prefsPath()
  local dir = noctalia.pluginDataDir()
  if type(dir) ~= "string" then
    return nil
  end
  return dir .. "/prefs.json"
end

function M.loadPrefs()
  local prefs = nil
  local path = prefsPath()
  if path ~= nil and noctalia.fileExists(path) then
    local raw = noctalia.readFile(path)
    if type(raw) == "string" then
      prefs = noctalia.json.decode(raw)
    end
  end
  if type(prefs) ~= "table" then
    prefs = {}
  end
  for _, key in { "hidden", "linked", "names", "saved" } do
    if type(prefs[key]) ~= "table" then
      prefs[key] = {}
    end
  end
  prefs.tab = M.str(prefs.tab, "mixer")
  return prefs
end

function M.savePrefs(prefs)
  local path = prefsPath()
  if path == nil then
    return
  end
  local encoded = noctalia.json.encode(prefs, true)
  if type(encoded) == "string" then
    noctalia.writeFile(path, encoded)
  end
end

-- ── Sizes ────────────────────────────────────────────────────────────────────
-- The shell's own sizes, from lib/ui/style.h in Noctalia's source. The ui.*
-- props take plain numbers and there are no named sizes to pass instead, so
-- the panel uses these and nothing in between, and lines up with the shell's
-- own panels. Colours need no such table: they are palette roles by name.
M.space = { xs = 4, sm = 8, md = 12, lg = 16 }
M.font = { mini = 11, caption = 13, body = 14, title = 16, header = 20 }
M.glyphSize = 16

-- A corner radius that follows the shell's "corner radius" setting, as the
-- shell's own panels and controls do. A radius given to ui.* as a plain
-- number is only scaled with the screen.
local RADII = { sm = 3, md = 6, lg = 9, xl = 12 }

function M.radius(size)
  local ok, scale = pcall(noctalia.getSetting, "shell.corner_radius_scale")
  return RADII[size] * (if ok and type(scale) == "number" then scale else 1)
end

return M

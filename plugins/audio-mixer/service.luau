--!nonstrict
-- Follows PipeWire and publishes what the panel and the bar widget show.
--
-- watch.sh streams the graph: every sink, source, application stream, sound
-- card and link, and then each change as it happens. This script keeps those
-- objects by id and, after every batch that touched one, publishes `audio`:
--
--   ready, error
--   sinks, sources    { id, name, label, volume, muted, state, card, serial }
--   playback, capture { id, app, media, icon, volume, muted, target, pinned }
--   cards             { id, name, label, bus, alsa, profile, profiles }
--   defaultSink, defaultSource   node ids
--
-- Volumes are on the scale of a volume slider, 1 for 100%. Changing things is
-- left to whoever shows them: the panel and the widget run wpctl themselves,
-- and the change comes back here through the watch.
--
-- The one thing the service changes is hardware levels, and only when
-- "Restore hardware levels" is on: see restore().

local common = require("./lib/common.luau")
local alsa = require("./lib/alsa.luau")

local nodes = {}
local devices = {}
local links = {}
local meta = { id = nil, sink = nil, source = nil, targets = {} }

local watching = false
local ready = false
local dirty = false
local failure = ""
-- Cards whose saved levels were applied since they last appeared.
local restored = {}

noctalia.setUpdateInterval(3000)

local SINK = "Audio/Sink"
local SOURCE = "Audio/Source"

local function isSink(class)
  return class == SINK or class == "Audio/Sink/Virtual" or class == "Audio/Duplex"
end

local function isSource(class)
  return class == SOURCE or class == "Audio/Source/Virtual" or class == "Audio/Duplex"
end

-- PipeWire keeps a linear gain per channel; a volume slider shows the cube
-- root of the loudest one, which is also what wpctl prints.
local function sliderVolume(volumes)
  if type(volumes) ~= "table" then
    return 1
  end
  local loudest = 0
  for _, value in volumes do
    if type(value) == "number" and value > loudest then
      loudest = value
    end
  end
  return loudest ^ (1 / 3)
end

local function byLabel(a, b)
  local left, right = string.lower(a.label), string.lower(b.label)
  if left ~= right then
    return left < right
  end
  return a.id < b.id
end

local function publish()
  dirty = false
  if not ready then
    noctalia.state.set("audio", { ready = false, error = failure })
    return
  end

  local model = {
    ready = true,
    error = "",
    sinks = {},
    sources = {},
    playback = {},
    capture = {},
    cards = {},
  }

  local bySerial = {}
  for id, node in nodes do
    if type(node.serial) == "number" then
      bySerial[node.serial] = id
    end
  end

  -- Where each stream plays to or records from, from the links.
  local playsTo = {}
  local recordsFrom = {}
  for _, link in links do
    local from, to = nodes[link.o], nodes[link.i]
    if from ~= nil and to ~= nil then
      if from.class == "Stream/Output/Audio" and isSink(to.class) then
        playsTo[from.id] = to.id
      elseif to.class == "Stream/Input/Audio" and (isSource(from.class) or isSink(from.class)) then
        recordsFrom[to.id] = from.id
      end
    end
  end

  -- A device a stream was moved to by hand, which holds whatever the default.
  local pinned = {}
  for _, target in meta.targets do
    if type(target.s) == "number" and type(target.v) == "number" and target.v >= 0 then
      local id = if target.k == "target.node" then target.v else bySerial[target.v]
      if id ~= nil then
        pinned[target.s] = id
      end
    end
  end

  for id, node in nodes do
    local class = node.class
    local stream = class == "Stream/Output/Audio" or class == "Stream/Input/Audio"
    if stream then
      -- Level meters (this panel's, pavucontrol's) and the two halves of a
      -- loopback or filter are plumbing, not applications.
      local plumbing = node.monitor == true
        or node.group ~= nil
        or string.sub(common.str(node.name), 1, #common.METER_PREFIX) == common.METER_PREFIX
      if not plumbing then
        local entry = {
          id = id,
          app = common.str(node.app, common.str(node.bin, common.str(node.name, "?"))),
          media = common.str(node.media),
          icon = common.str(node.icon, common.str(node.bin)),
          volume = sliderVolume(node.vols),
          muted = node.mute == true,
          target = if class == "Stream/Output/Audio" then playsTo[id] else recordsFrom[id],
          pinned = pinned[id],
        }
        entry.label = entry.app
        table.insert(if class == "Stream/Output/Audio" then model.playback else model.capture, entry)
      end
    else
      local device = if type(node.dev) == "number" then devices[node.dev] else nil
      local entry = {
        id = id,
        name = common.str(node.name),
        label = common.str(node.desc, common.str(node.nick, common.str(node.name, "?"))),
        volume = sliderVolume(node.vols),
        muted = node.mute == true,
        state = common.str(node.state),
        card = if device ~= nil then device.id else nil,
        serial = node.serial,
      }
      if isSink(class) then
        table.insert(model.sinks, entry)
        if entry.name == meta.sink then
          model.defaultSink = id
        end
      end
      if isSource(class) then
        table.insert(model.sources, entry)
        if entry.name == meta.source then
          model.defaultSource = id
        end
      end
    end
  end

  for id, device in devices do
    local profiles = {}
    for _, profile in common.list(device.profiles) do
      -- "no" is a profile whose jack or cable is not connected.
      if type(profile.i) == "number" and (profile.a ~= "no" or profile.i == device.profile) then
        table.insert(profiles, { index = profile.i, label = common.str(profile.d, tostring(profile.i)) })
      end
    end
    table.insert(model.cards, {
      id = id,
      name = common.str(device.name),
      label = common.str(device.desc, common.str(device.nick, common.str(device.name, "?"))),
      bus = common.str(device.bus),
      alsa = common.num(device.card, nil),
      profile = common.num(device.profile, nil),
      profiles = profiles,
    })
  end

  table.sort(model.sinks, byLabel)
  table.sort(model.sources, byLabel)
  table.sort(model.playback, byLabel)
  table.sort(model.capture, byLabel)
  table.sort(model.cards, byLabel)
  noctalia.state.set("audio", model)
end

-- The default devices and the streams moved by hand.
local function readMeta()
  if meta.id == nil then
    return
  end
  local command = `{common.script("watch.sh")} meta {meta.id}`
  noctalia.runAsync(command, function(result)
    local decoded = noctalia.json.decode(common.str(result.stdout))
    if type(decoded) ~= "table" then
      return
    end
    meta.sink = decoded.sink
    meta.source = decoded.source
    meta.targets = common.list(decoded.targets)
    publish()
  end)
end

-- Puts back the hardware levels last set in the panel, for interfaces that
-- start from their defaults each time they are plugged in or powered on.
-- Only controls changed in the panel have a saved value, and only they are
-- written. Off unless "Restore hardware levels" is on.
local function restore(device)
  if noctalia.getConfig("restore_hardware") ~= true or type(device.card) ~= "number" then
    return
  end
  local name = common.str(device.name)
  if name == "" or restored[name] or not alsa.available() then
    return
  end
  restored[name] = true
  local saved = common.loadPrefs().saved[name]
  if type(saved) ~= "table" then
    return
  end
  for _, control in saved do
    if type(control) == "table" and type(control.name) == "string" and type(control.values) == "table" then
      alsa.write(device.card, control, control.values)
    end
  end
end

local function onLine(line)
  local object = noctalia.json.decode(line)
  if type(object) ~= "table" then
    return
  end
  local kind, id = object.t, object.id
  if kind == "node" then
    nodes[id] = object
    dirty = true
  elseif kind == "dev" then
    local new = devices[id] == nil
    devices[id] = object
    dirty = true
    if new then
      restore(object)
    end
  elseif kind == "link" then
    links[id] = object
    dirty = true
  elseif kind == "meta" then
    meta.id = id
    readMeta()
  elseif kind == "gone" then
    if nodes[id] ~= nil or links[id] ~= nil then
      nodes[id] = nil
      links[id] = nil
      dirty = true
    elseif devices[id] ~= nil then
      restored[common.str(devices[id].name)] = nil
      devices[id] = nil
      dirty = true
    end
  elseif kind == "sync" then
    if not ready then
      ready = true
      dirty = true
    end
    if dirty then
      publish()
    end
  elseif kind == "end" then
    -- PipeWire went away. update() starts a new watch.
    watching = false
    ready = false
    nodes, devices, links = {}, {}, {}
    meta = { id = nil, sink = nil, source = nil, targets = {} }
    failure = common.tr("errors.pipewire")
    publish()
  end
end

local function watch()
  if watching then
    return
  end
  for _, tool in { "pw-dump", "jq" } do
    if not noctalia.commandExists(tool) then
      failure = common.tr("errors.missing", { tool = tool })
      publish()
      return
    end
  end
  watching = noctalia.runStream(`{common.script("watch.sh")} watch`, onLine)
  if not watching then
    failure = common.tr("errors.pipewire")
    publish()
  end
end

function update()
  watch()
end

function onResume()
  -- Interfaces that lost power during the suspend come back as new cards and
  -- are restored then; one that stayed powered keeps its levels.
  watch()
end

function onConfigChanged()
  -- Read where it is used. Defined so a settings change keeps the watch
  -- running instead of restarting the service.
end

function onIpc(event, _payload)
  if event == "refresh" then
    readMeta()
    publish()
  end
end

watch()

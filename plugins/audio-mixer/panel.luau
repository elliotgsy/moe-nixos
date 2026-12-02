--!nonstrict
-- The mixer panel. Three tabs:
--   mixer    the default output and input, each with a device picker, volume
--            and a live level meter, and the hardware controls of the sound
--            cards behind them
--   apps     what is playing and recording: volume, mute and which device
--   devices  every sound card: profile, the volume of each of its devices,
--            which one is the default, and its hardware controls
--
-- The service publishes what there is to show (`audio`). Changes are made
-- here, with wpctl and pw-metadata, and come back through the service. The
-- hardware controls are read and written here as well, with amixer.

local common = require("./lib/common.luau")
local alsa = require("./lib/alsa.luau")

local tr = common.tr
local space = common.space
local font = common.font

local TABS = { "mixer", "apps", "devices" }

-- How long a volume just set here is shown instead of the service's, so the
-- number does not jump back while the change is on its way round.
local HOLD_MS = 700

local METER_FLOOR = -60 -- dBFS at the left end of a meter
local METER_DECAY = 40 -- dB per second the bar falls back
local METER_HOLD_MS = 1500 -- how long the peak marker stays
local METER_STALE_MS = 400 -- a meter without lines for this long reads empty
local CLIP_MS = 2000 -- how long a clipped peak stays flagged
local CLIP_LEVEL = 32700 -- of 32767

local HARDWARE_POLL_MS = 1500
-- No re-read this soon after a change made here: it could show the value
-- from before the change.
local HARDWARE_QUIET_MS = 900

local LABEL_WIDTH = 100
local VALUE_WIDTH = 54

local model = common.model(nil)
local prefs = common.loadPrefs()
local prefsDirty = false
local open = false
local tab = "mixer"
local editing = false -- hardware controls: show hidden ones and the hide buttons
local pickedCard = nil -- devices tab: name of the card picked from the list
local held = {} -- [node id] = { value, at }
local hardware = {} -- [card name] = { controls, error, loading, readAt, touchedAt }
local shownCards = {} -- cards whose hardware controls the last render showed
local icons = {} -- [icon name] = path or false
local lastRender = 0

local meters = {
  out = { token = "", target = nil, shown = METER_FLOOR, hold = METER_FLOOR, holdAt = 0, at = 0, clipAt = 0 },
  ["in"] = { token = "", target = nil, shown = METER_FLOOR, hold = METER_FLOOR, holdAt = 0, at = 0, clipAt = 0 },
}

local render

for _, name in TABS do
  if prefs.tab == name then
    tab = name
  end
end

-- ── Changing things ──────────────────────────────────────────────────────────

local function run(argv)
  noctalia.runAsync(argv, function(result)
    if result.exitCode ~= 0 then
      noctalia.log(`audio-mixer: {argv[1]} failed: {noctalia.string.trim(common.str(result.stderr))}`)
    end
  end)
end

local sendVolume = common.latest(function(id, value, done)
  local started = noctalia.runAsync({ "wpctl", "set-volume", tostring(id), string.format("%.3f", value) }, function()
    done()
  end)
  if not started then
    done()
  end
end)

local function volumeOf(entry)
  local mine = held[entry.id]
  if mine ~= nil and noctalia.nowMs() - mine.at < HOLD_MS then
    return mine.value
  end
  return common.num(entry.volume, 0)
end

-- `ids` is one device, or every stream of an application.
local function setVolume(ids, percent)
  local value = math.clamp((tonumber(percent) or 0) / 100, 0, common.maxVolume())
  for _, id in ids do
    held[id] = { value = value, at = noctalia.nowMs() }
    sendVolume(id, value)
  end
  render()
end

local function setMuted(ids, muted)
  for _, id in ids do
    run({ "wpctl", "set-mute", tostring(id), if muted then "1" else "0" })
  end
end

local function setDefault(id)
  run({ "wpctl", "set-default", tostring(id) })
end

local function setProfile(card, index)
  run({ "wpctl", "set-profile", tostring(card.id), tostring(index) })
end

-- Moves a stream to a device and keeps it there, or with `nil` lets it
-- follow the default device again. WirePlumber reads the target from the
-- default metadata, by the device's object serial.
local function moveStreams(ids, device)
  for _, streamId in ids do
    local id = tostring(streamId)
    if device == nil then
      run({ "pw-metadata", "-d", id, "target.object" })
      run({ "pw-metadata", "-d", id, "target.node" })
    elseif type(device.serial) == "number" then
      run({ "pw-metadata", id, "target.object", tostring(device.serial) })
    end
  end
end

local function flushPrefs()
  if prefsDirty then
    prefsDirty = false
    common.savePrefs(prefs)
  end
end

local function setTab(name)
  tab = name
  editing = false
  prefs.tab = name
  prefsDirty = true
end

-- ── Level meters ─────────────────────────────────────────────────────────────

local function metersWanted()
  return open and tab == "mixer" and model.ready and noctalia.getConfig("meters") ~= false
end

local function stopMeter(kind)
  local meter = meters[kind]
  if meter.target ~= nil then
    meter.target = nil
    meter.token = ""
    meter.shown, meter.hold = METER_FLOOR, METER_FLOOR
    noctalia.runAsync(`{common.script("meter.sh")} stop {kind}`)
  end
end

local function onMeterLine(line)
  local token, peakText = string.match(line, "^(%S+) (%d+) %d+$")
  if token == nil then
    return
  end
  local kind = if string.sub(token, 1, 1) == "o" then "out" else "in"
  local meter = meters[kind]
  -- A line from a meter that has since been replaced or stopped.
  if token ~= meter.token or not open then
    return
  end
  local now = noctalia.nowMs()
  local peak = tonumber(peakText) or 0
  local level = if peak > 0 then math.max(METER_FLOOR, 20 * math.log10(peak / 32768)) else METER_FLOOR
  local fallen = meter.shown - METER_DECAY * math.min(now - meter.at, 250) / 1000
  meter.shown = math.max(level, fallen, METER_FLOOR)
  if level >= meter.hold or now - meter.holdAt > METER_HOLD_MS then
    meter.hold = level
    meter.holdAt = now
  end
  if peak >= CLIP_LEVEL then
    meter.clipAt = now
  end
  meter.at = now
  -- Two meters at 20 lines a second each: no need to draw every one.
  if now - lastRender >= 30 then
    render()
  end
end

-- Starts, moves or stops the meters to match what the panel shows.
local function syncMeters()
  local wanted = metersWanted()
  for _, kind in { "out", "in" } do
    local meter = meters[kind]
    local target = nil
    if wanted then
      local device = if kind == "out"
        then common.find(model.sinks, model.defaultSink)
        else common.find(model.sources, model.defaultSource)
      if device ~= nil and device.name ~= "" then
        target = device.name
      end
    end
    if target == nil then
      stopMeter(kind)
    elseif target ~= meter.target then
      meter.target = target
      meter.token = `{kind}-{noctalia.nowMs()}`
      meter.shown, meter.hold = METER_FLOOR, METER_FLOOR
      meter.at, meter.clipAt = 0, 0
      -- Starting a meter ends the one before it for the same kind.
      local command = `{common.script("meter.sh")} start {kind} {meter.token} {common.quote(target)}`
      if not noctalia.runStream(command, onMeterLine) then
        meter.target = nil
      end
    end
  end
end

-- ── Hardware controls ────────────────────────────────────────────────────────

local function hardwareWanted(card)
  local mode = noctalia.getConfig("hardware_controls")
  if mode == "off" or card == nil or card.alsa == nil then
    return false
  end
  return mode == "all" or card.bus == "usb"
end

local function nested(root, key)
  if type(root[key]) ~= "table" then
    root[key] = {}
  end
  return root[key]
end

local function isHidden(card, key)
  return type(prefs.hidden[card.name]) == "table" and prefs.hidden[card.name][key] == true
end

local function setHidden(card, key, hidden)
  nested(prefs.hidden, card.name)[key] = if hidden then true else nil
  prefsDirty = true
  render()
end

-- Whether the channels of a control move together. Unless set otherwise, a
-- pair does and anything wider does not: a four-channel preamp gain is four
-- separate inputs.
local function isLinked(card, control)
  local choice = type(prefs.linked[card.name]) == "table" and prefs.linked[card.name][control.key]
  if type(choice) == "boolean" then
    return choice
  end
  return #control.values == 2
end

local function setLinked(card, control, linked)
  nested(prefs.linked, card.name)[control.key] = linked
  prefsDirty = true
  render()
end

local function remember(card, control)
  nested(prefs.saved, card.name)[control.key] = {
    name = control.name,
    index = control.index,
    values = control.values,
  }
  prefsDirty = true
end

local function readHardware(card)
  local state = hardware[card.name]
  if state == nil then
    state = { controls = nil, error = "", loading = false, readAt = 0, touchedAt = 0 }
    hardware[card.name] = state
  end
  if state.loading then
    return
  end
  state.loading = true
  alsa.read(card.alsa, function(controls, problem)
    local now = noctalia.nowMs()
    state.loading = false
    state.readAt = now
    if controls == nil then
      state.error = if problem ~= "" then problem else tr("hardware.unreadable")
      render()
      return
    end
    if now - state.touchedAt < HARDWARE_QUIET_MS then
      return
    end
    local changed = state.controls == nil
      or noctalia.json.encode(state.controls) ~= noctalia.json.encode(controls)
    state.controls = controls
    state.error = ""
    if changed then
      -- A knob on the interface moved it: what was saved follows.
      local saved = prefs.saved[card.name]
      if type(saved) == "table" then
        for _, control in controls do
          if saved[control.key] ~= nil then
            remember(card, control)
          end
        end
      end
      render()
    end
  end)
end

local sendControl = common.latest(function(_key, job, done)
  alsa.write(job.card, job.control, job.values, function()
    done()
  end)
end)

-- Sets one channel of a control (all of them when linked) to a raw value.
local function setControl(card, control, channel, value)
  local state = hardware[card.name]
  local values = table.clone(control.values)
  if channel == nil or isLinked(card, control) then
    for index in values do
      values[index] = value
    end
  else
    values[channel] = value
  end
  control.values = values
  if state ~= nil then
    state.touchedAt = noctalia.nowMs()
  end
  remember(card, control)
  sendControl(`{card.name}/{control.key}`, { card = card.alsa, control = control, values = values })
  render()
end

-- ── Small pieces ─────────────────────────────────────────────────────────────

local function caption(text, color)
  return ui.label({ text = text, color = color or "on_surface_variant", fontSize = font.caption, maxLines = 1 })
end

local function heading(text)
  return ui.label({
    text = text,
    color = "on_surface_variant",
    fontSize = font.caption,
    fontWeight = "bold",
    maxLines = 1,
  })
end

local function card(key, children)
  return ui.column({
    key = key,
    fill = "surface_container/0.55",
    radius = common.radius("lg"),
    padding = space.md,
    gap = space.sm,
  }, children)
end

-- A label that takes a set width whatever its text, right-aligned: the
-- numbers at the end of a row, which would otherwise move the slider's end.
local function valueLabel(width, props)
  return ui.row({ width = width, justify = "end", align = "center" }, { ui.label(props) })
end

local function iconButton(key, glyph, tooltip, onClick, selected)
  return ui.button({
    key = key,
    glyph = glyph,
    glyphSize = common.glyphSize,
    variant = "ghost",
    controlSize = "sm",
    selected = selected == true,
    tooltip = tooltip,
    onClick = onClick,
  })
end

-- Mute button, volume slider and percentage for a device or a stream. `ids`
-- is what the controls act on, when that is more than the entry shown.
local function volumeRow(key, entry, input, ids)
  local volume = volumeOf(entry)
  local percent = math.floor(volume * 100 + 0.5)
  local targets = ids or { entry.id }
  return ui.row({ key = key, gap = space.sm, align = "center" }, {
    iconButton(
      key .. "-mute",
      common.volumeGlyph(volume, entry.muted, input),
      tr(if entry.muted then "actions.unmute" else "actions.mute"),
      function()
        setMuted(targets, not entry.muted)
      end,
      entry.muted
    ),
    ui.slider({
      key = key .. "-volume",
      min = 0,
      max = math.floor(common.maxVolume() * 100),
      step = 1,
      value = percent,
      flexGrow = 1,
      controlSize = "sm",
      onChange = function(value)
        setVolume(targets, value)
      end,
    }),
    valueLabel(VALUE_WIDTH - 14, {
      text = `{percent}%`,
      fontSize = font.caption,
      color = if entry.muted then "on_surface_variant" else "on_surface",
      maxLines = 1,
    }),
  })
end

local function meterRow(kind)
  local meter = meters[kind]
  local now = noctalia.nowMs()
  local live = meter.target ~= nil and now - meter.at < METER_STALE_MS
  local shown = if live then meter.shown else METER_FLOOR
  local hold = if live then meter.hold else METER_FLOOR
  local clipped = live and now - meter.clipAt < CLIP_MS
  local text = "–"
  local color = "on_surface_variant"
  if clipped then
    text = tr("meter.clip")
    color = "error"
  elseif live and hold > METER_FLOOR then
    text = tr("meter.db", { value = string.format("%d", math.floor(hold + 0.5)) })
  end
  local fraction = function(level)
    return math.clamp((level - METER_FLOOR) / -METER_FLOOR, 0, 1)
  end
  return ui.row({ key = "meter-" .. kind, gap = space.sm, align = "center" }, {
    ui.progress({
      key = "meter-bar-" .. kind,
      progress = fraction(shown),
      marker = if hold > METER_FLOOR then fraction(hold) else nil,
      markerColor = if clipped then "error" else "on_surface_variant",
      fill = if clipped then "error" elseif shown > -9 then "tertiary" else "primary",
      track = "on_surface/0.08",
      radius = 2,
      height = 4,
      flexGrow = 1,
    }),
    valueLabel(VALUE_WIDTH, {
      text = text,
      fontSize = font.mini,
      color = color,
      maxLines = 1,
    }),
  })
end

-- The icon a stream names, or failing that the one of an application called
-- what the stream is called: a game under Wine names only its loader.
local function appIcon(stream, size)
  local cacheKey = `{stream.icon}|{stream.app}`
  if icons[cacheKey] == nil then
    local path = nil
    for _, name in { common.str(stream.icon), common.str(stream.app) } do
      if path == nil and name ~= "" then
        path = noctalia.appIconPath(name, size * 2)
      end
    end
    icons[cacheKey] = path or false
  end
  local path = icons[cacheKey]
  if type(path) == "string" then
    return ui.image({ key = "icon-" .. stream.id, path = path, width = size, height = size, fit = "contain" })
  end
  return ui.glyph({ name = "apps", size = size - 4, color = "on_surface_variant" })
end

-- ── Hardware controls, drawn ─────────────────────────────────────────────────

-- What a control or one of its channels is called: the name given to it in
-- Customise, or the driver's.
local function customName(cardInfo, key)
  local names = prefs.names[cardInfo.name]
  local name = if type(names) == "table" then common.str(names[key]) else ""
  return if name ~= "" then name else nil
end

local function setName(cardInfo, key, text)
  local name = noctalia.string.trim(common.str(text))
  nested(prefs.names, cardInfo.name)[key] = if name ~= "" then name else nil
  prefsDirty = true
end

-- A label, or while customising a field to rename it in.
local function nameField(cardInfo, key, default, props)
  if editing then
    props.key = `name-{cardInfo.name}-{key}`
    props.value = customName(cardInfo, key) or ""
    props.placeholder = default
    props.controlSize = "sm"
    props.fontSize = font.caption
    props.onChange = function(text)
      setName(cardInfo, key, text)
    end
    return ui.input(props)
  end
  local label = ui.label({ text = customName(cardInfo, key) or default, fontSize = font.caption, maxLines = 1, flexGrow = 1 })
  return ui.row({ width = props.width, flexGrow = props.flexGrow, align = "center" }, { label })
end

-- "Mic", or "Mic · capture" on a card that also has a "Mic" for playback.
local function controlName(control, ambiguous)
  if ambiguous and control.direction ~= "" then
    return `{control.label} · {tr("hardware." .. control.direction)}`
  end
  return control.label
end

local function hideButton(cardInfo, key, hidden)
  return iconButton(
    `hide-{cardInfo.name}-{key}`,
    if hidden then "eye-off" else "eye",
    tr(if hidden then "hardware.show" else "hardware.hide"),
    function()
      setHidden(cardInfo, key, not hidden)
    end,
    false
  )
end

local function sliderRow(cardInfo, control, channel, text, hiddenKey)
  local key = `ctl-{cardInfo.name}-{control.key}-{channel or 0}`
  local value = control.values[channel or 1] or control.min
  local hidden = isHidden(cardInfo, hiddenKey) or isHidden(cardInfo, control.key)
  local children = {
    nameField(cardInfo, hiddenKey, text, { width = LABEL_WIDTH }),
    ui.slider({
      key = key .. "-slider",
      min = control.min,
      max = control.max,
      step = 1,
      value = value,
      flexGrow = 1,
      controlSize = "sm",
      onChange = function(raw)
        setControl(cardInfo, control, channel, tonumber(raw) or control.min)
      end,
    }),
    valueLabel(VALUE_WIDTH, {
      text = alsa.valueText(control, value),
      fontSize = font.caption,
      maxLines = 1,
    }),
  }
  if editing and hiddenKey ~= nil then
    table.insert(children, hideButton(cardInfo, hiddenKey, isHidden(cardInfo, hiddenKey)))
  end
  return ui.row({ key = key, gap = space.sm, align = "center", opacity = if hidden then 0.45 else 1 }, children)
end

-- The rows of one control, and how many of its parts are hidden.
local function controlRows(cardInfo, control, ambiguous)
  local rows = {}
  local hiddenCount = 0
  local whole = isHidden(cardInfo, control.key)
  if whole then
    hiddenCount += 1
    if not editing then
      return rows, hiddenCount
    end
  end
  local key = `ctl-{cardInfo.name}-{control.key}`
  local name = controlName(control, ambiguous)
  local channels = #control.values

  if control.type == "INTEGER" then
    local linked = isLinked(cardInfo, control)
    if channels == 1 or linked then
      if editing and channels > 1 then
        table.insert(rows, ui.row({ key = key .. "-head", gap = space.sm, align = "center" }, {
          ui.spacer({ flexGrow = 1 }),
          ui.button({
            key = key .. "-link",
            glyph = "link",
            text = tr("hardware.linked"),
            variant = "ghost",
            controlSize = "sm",
            selected = true,
            onClick = function()
              setLinked(cardInfo, control, false)
            end,
          }),
        }))
      end
      table.insert(rows, sliderRow(cardInfo, control, nil, name, control.key))
    else
      local head = { nameField(cardInfo, control.key, name, { flexGrow = 1 }) }
      -- "Mic 1", "Mic 2" under a control renamed or left as "Mic".
      local shownName = customName(cardInfo, control.key) or name
      if editing then
        table.insert(head, ui.button({
          key = key .. "-link",
          glyph = "unlink",
          text = tr("hardware.separate"),
          variant = "ghost",
          controlSize = "sm",
          onClick = function()
            setLinked(cardInfo, control, true)
          end,
        }))
        table.insert(head, hideButton(cardInfo, control.key, whole))
      end
      local channelRows = {}
      for channel = 1, channels do
        local channelKey = `{control.key}@{channel}`
        local hidden = isHidden(cardInfo, channelKey)
        if hidden and not whole then
          hiddenCount += 1
        end
        if editing or not hidden then
          table.insert(channelRows, sliderRow(
            cardInfo,
            control,
            channel,
            `{shownName} {channel}`,
            channelKey
          ))
        end
      end
      if #channelRows > 0 then
        table.insert(rows, ui.row({
          key = key .. "-head",
          gap = space.sm,
          align = "center",
          opacity = if whole then 0.45 else 1,
        }, head))
        for _, row in channelRows do
          table.insert(rows, row)
        end
      end
    end
  elseif control.type == "BOOLEAN" then
    local on = false
    for _, value in control.values do
      on = on or value ~= 0
    end
    local children = {
      nameField(cardInfo, control.key, name, { flexGrow = 1 }),
      ui.toggle({
        key = key .. "-toggle",
        checked = on,
        onChange = function(value)
          setControl(cardInfo, control, nil, if value == "true" then 1 else 0)
        end,
      }),
    }
    if editing then
      table.insert(children, hideButton(cardInfo, control.key, whole))
    end
    table.insert(rows, ui.row({ key = key, gap = space.sm, align = "center", opacity = if whole then 0.45 else 1 }, children))
  elseif control.type == "ENUMERATED" then
    local children = {
      nameField(cardInfo, control.key, name, { flexGrow = 1 }),
      ui.select({
        key = key .. "-select",
        options = control.items,
        selectedIndex = control.values[1] or 0,
        width = 180,
        controlSize = "sm",
        onChange = function(index)
          setControl(cardInfo, control, nil, tonumber(index) or 0)
        end,
      }),
    }
    if editing then
      table.insert(children, hideButton(cardInfo, control.key, whole))
    end
    table.insert(rows, ui.row({ key = key, gap = space.sm, align = "center", opacity = if whole then 0.45 else 1 }, children))
  end
  return rows, hiddenCount
end

-- The hardware controls of a card as a list of rows, or nil when it has none
-- worth a section. Marks the card as shown, so update() keeps it fresh.
local function hardwareRows(cardInfo)
  if not hardwareWanted(cardInfo) then
    return nil
  end
  if not alsa.available() then
    return { caption(tr("hardware.no_amixer")) }
  end
  shownCards[cardInfo.name] = cardInfo
  local state = hardware[cardInfo.name]
  if state == nil then
    readHardware(cardInfo)
    return nil
  end
  if state.controls == nil then
    return if state.error ~= "" then { caption(state.error, "error") } else nil
  end
  if #state.controls == 0 then
    return nil
  end

  local uses = {}
  for _, control in state.controls do
    uses[control.label] = (uses[control.label] or 0) + 1
  end
  local rows = {}
  local hiddenCount = 0
  for _, control in state.controls do
    local controlRowList, hidden = controlRows(cardInfo, control, uses[control.label] > 1)
    hiddenCount += hidden
    for _, row in controlRowList do
      table.insert(rows, row)
    end
  end
  if #rows == 0 and not editing then
    table.insert(rows, caption(tr("hardware.all_hidden")))
  end
  local footer = tr("hardware.customise")
  if editing then
    footer = tr("hardware.done")
  elseif hiddenCount > 0 then
    footer = noctalia.trp("hardware.customise_hidden", hiddenCount)
  end
  table.insert(rows, ui.row({ key = `hw-foot-{cardInfo.name}`, align = "center" }, {
    ui.spacer({ flexGrow = 1 }),
    ui.button({
      key = `hw-edit-{cardInfo.name}`,
      text = footer,
      glyph = if editing then "check" else "adjustments-horizontal",
      variant = if editing then "secondary" else "ghost",
      controlSize = "sm",
      onClick = function()
        editing = not editing
        render()
      end,
    }),
  }))
  return rows
end

-- ── Mixer tab ────────────────────────────────────────────────────────────────

-- The default output or input: device picker, volume, meter.
local function hero(kind)
  local input = kind == "in"
  local entries = if input then model.sources else model.sinks
  local current = common.find(entries, if input then model.defaultSource else model.defaultSink)
  local children = {}

  local options = {}
  local selected = 0
  for index, entry in entries do
    options[index] = entry.label
    if current ~= nil and entry.id == current.id then
      selected = index - 1
    end
  end

  table.insert(children, ui.row({ key = kind .. "-head", gap = space.sm, align = "center" }, {
    ui.glyph({ name = if input then "microphone" else "headphones", size = common.glyphSize, color = "primary" }),
    heading(tr(if input then "mixer.input" else "mixer.output")),
  }))

  if #entries == 0 then
    table.insert(children, caption(tr(if input then "mixer.no_inputs" else "mixer.no_outputs")))
    return card("hero-" .. kind, children)
  end

  table.insert(children, ui.select({
    key = kind .. "-device",
    options = options,
    selectedIndex = selected,
    placeholder = tr("mixer.choose"),
    controlSize = "sm",
    onChange = function(index)
      local entry = entries[(tonumber(index) or 0) + 1]
      if entry ~= nil then
        setDefault(entry.id)
      end
    end,
  }))

  if current == nil then
    return card("hero-" .. kind, children)
  end

  table.insert(children, volumeRow(kind .. "-volume", current, input))
  if noctalia.getConfig("meters") ~= false then
    table.insert(children, meterRow(kind))
  end

  if input then
    -- Who is listening to this input, and who is listening to another one:
    -- the usual reason a microphone "does not work" in one application.
    local here = {}
    for _, stream in model.capture do
      if stream.target == current.id then
        table.insert(here, stream.app)
      end
    end
    if #here > 0 then
      table.insert(children, caption(tr("mixer.used_by", { apps = table.concat(here, ", ") })))
    end
    for _, stream in model.capture do
      local other = common.find(model.sources, stream.target)
      if other ~= nil and other.id ~= current.id then
        table.insert(children, ui.row({ key = "elsewhere-" .. stream.id, gap = space.sm, align = "center" }, {
          ui.glyph({ name = "alert-triangle", size = common.glyphSize - 2, color = "tertiary" }),
          ui.label({
            text = tr("mixer.elsewhere", { app = stream.app, device = other.label }),
            fontSize = font.caption,
            color = "on_surface_variant",
            flexGrow = 1,
            maxLines = 2,
          }),
          ui.button({
            key = "move-" .. stream.id,
            text = tr("mixer.move_here"),
            variant = "outline",
            controlSize = "sm",
            onClick = function()
              moveStreams({ stream.id }, current)
            end,
          }),
        }))
      end
    end
  end
  return card("hero-" .. kind, children)
end

local function mixerTab()
  local children = { hero("out"), hero("in") }
  -- The cards behind the two default devices, each once.
  local seen = {}
  for _, id in { model.defaultSource, model.defaultSink } do
    local source = common.find(model.sources, id) or common.find(model.sinks, id)
    local cardInfo = if source ~= nil then common.find(model.cards, source.card) else nil
    if cardInfo ~= nil and not seen[cardInfo.id] then
      seen[cardInfo.id] = true
      local rows = hardwareRows(cardInfo)
      if rows ~= nil then
        table.insert(rows, 1, ui.row({ key = "hw-head-" .. cardInfo.name, gap = space.sm, align = "center" }, {
          ui.glyph({ name = "adjustments-horizontal", size = common.glyphSize, color = "primary" }),
          heading(tr("hardware.title", { card = cardInfo.label })),
        }))
        table.insert(children, card("hw-" .. cardInfo.name, rows))
      end
    end
  end
  return children
end

-- ── Apps tab ─────────────────────────────────────────────────────────────────

-- The streams of one application as a single entry: a game with a stream for
-- music and one for effects is still one thing to turn down or move.
local function groupStreams(streams)
  local groups = {}
  local byApp = {}
  for _, stream in streams do
    local group = byApp[stream.app]
    if group == nil then
      group = { app = stream.app, lead = stream, ids = {} }
      byApp[stream.app] = group
      table.insert(groups, group)
    end
    table.insert(group.ids, stream.id)
  end
  return groups
end

local function streamCard(group, input)
  local stream = group.lead
  local devices = if input then model.sources else model.sinks
  local default = if input then model.defaultSource else model.defaultSink
  local options = { tr("apps.follow_default") }
  local selected = 0
  -- A stream follows the default unless it was moved by hand, or its
  -- application asked for a device itself.
  local wanted = stream.pinned
  if wanted == nil and stream.target ~= nil and stream.target ~= default then
    wanted = stream.target
  end
  for index, device in devices do
    options[index + 1] = device.label
    if wanted == device.id then
      selected = index
    end
  end

  local names = {
    ui.label({ text = stream.app, fontSize = font.body, maxLines = 1 }),
  }
  -- Recording what a device is playing rather than a microphone.
  local monitored = if input then common.find(model.sinks, stream.target) else nil
  if monitored ~= nil then
    table.insert(names, caption(tr("apps.monitor_of", { device = monitored.label })))
  elseif #group.ids > 1 then
    table.insert(names, caption(noctalia.trp("apps.streams", #group.ids)))
  elseif stream.media ~= "" and stream.media ~= stream.app then
    table.insert(names, caption(stream.media))
  end

  local key = `app-{if input then "in" else "out"}-{stream.app}`
  return card(key, {
    ui.row({ key = key .. "-head", gap = space.sm, align = "center" }, {
      appIcon(stream, 24),
      ui.column({ gap = 0, flexGrow = 1 }, names),
      ui.row({ width = 170 }, { ui.select({
        key = key .. "-device",
        options = options,
        selectedIndex = selected,
        flexGrow = 1,
        controlSize = "sm",
        enabled = monitored == nil,
        onChange = function(index)
          local position = tonumber(index) or 0
          moveStreams(group.ids, if position == 0 then nil else devices[position])
        end,
      }) }),
    }),
    volumeRow(key .. "-volume", stream, input, group.ids),
  })
end

local function appsTab()
  local children = { heading(tr("apps.playing")) }
  local playing = groupStreams(model.playback)
  if #playing == 0 then
    table.insert(children, caption(tr("apps.nothing_playing")))
  end
  for _, group in playing do
    table.insert(children, streamCard(group, false))
  end
  table.insert(children, heading(tr("apps.recording")))
  local recording = groupStreams(model.capture)
  if #recording == 0 then
    table.insert(children, caption(tr("apps.nothing_recording")))
  end
  for _, group in recording do
    table.insert(children, streamCard(group, true))
  end
  return children
end

-- ── Devices tab ──────────────────────────────────────────────────────────────

-- One line per device: mute, name, volume, and the star that makes it the
-- default. A sound card can have a dozen of them.
local function deviceRows(entry, input)
  local default = entry.id == (if input then model.defaultSource else model.defaultSink)
  local key = `device-{if input then "in" else "out"}-{entry.id}`
  local volume = volumeOf(entry)
  local percent = math.floor(volume * 100 + 0.5)
  return {
    ui.row({ key = key, gap = space.sm, align = "center" }, {
      iconButton(
        key .. "-mute",
        common.volumeGlyph(volume, entry.muted, input),
        tr(if entry.muted then "actions.unmute" else "actions.mute"),
        function()
          setMuted({ entry.id }, not entry.muted)
        end,
        entry.muted
      ),
      ui.row({ width = 132, align = "center", tooltip = entry.label }, {
        ui.label({
          text = entry.label,
          fontSize = font.caption,
          color = if default then "primary" else "on_surface",
          flexGrow = 1,
          maxLines = 1,
        }),
      }),
      ui.slider({
        key = key .. "-volume",
        min = 0,
        max = math.floor(common.maxVolume() * 100),
        step = 1,
        value = percent,
        flexGrow = 1,
        controlSize = "sm",
        onChange = function(value)
          setVolume({ entry.id }, value)
        end,
      }),
      valueLabel(VALUE_WIDTH - 14, {
        text = `{percent}%`,
        fontSize = font.caption,
        color = if entry.muted then "on_surface_variant" else "on_surface",
        maxLines = 1,
      }),
      iconButton(
        key .. "-default",
        if default then "star-filled" else "star",
        tr(if default then "devices.is_default" else "devices.make_default"),
        function()
          setDefault(entry.id)
        end,
        false
      ),
    }),
  }
end

local function devicesOf(cardId)
  local rows = {}
  for _, entry in model.sinks do
    if entry.card == cardId then
      for _, row in deviceRows(entry, false) do
        table.insert(rows, row)
      end
    end
  end
  for _, entry in model.sources do
    if entry.card == cardId then
      for _, row in deviceRows(entry, true) do
        table.insert(rows, row)
      end
    end
  end
  return rows
end
-- The Devices tab shows one sound card at a time, chosen from a list at the
-- top. Every card at once does not fit a panel, and a wheel turned over a
-- column of volume sliders moves the sliders rather than the page.
local OTHER = "" -- the entry for devices that belong to no card

local function cardChoices()
  local choices = {}
  for _, cardInfo in model.cards do
    table.insert(choices, { name = cardInfo.name, label = cardInfo.label, card = cardInfo })
  end
  -- Virtual sinks, network devices, filters.
  if #devicesOf(nil) > 0 then
    table.insert(choices, { name = OTHER, label = tr("devices.other"), card = nil })
  end
  return choices
end

-- The card picked by hand, or the one behind the default input or output.
local function currentChoice(choices)
  for _, choice in choices do
    if choice.name == pickedCard then
      return choice
    end
  end
  for _, id in { model.defaultSource, model.defaultSink } do
    local device = common.find(model.sources, id) or common.find(model.sinks, id)
    for _, choice in choices do
      if device ~= nil and choice.card ~= nil and choice.card.id == device.card then
        return choice
      end
    end
  end
  return choices[1]
end

local function cardDetail(choice)
  local cardInfo = choice.card
  local key = "card-" .. choice.name
  local children = {}

  if cardInfo ~= nil and #cardInfo.profiles > 1 then
    local options = {}
    local selected = 0
    for index, profile in cardInfo.profiles do
      options[index] = profile.label
      if profile.index == cardInfo.profile then
        selected = index - 1
      end
    end
    table.insert(children, heading(tr("devices.profile")))
    -- On a row of its own: a profile is called things like "High Fidelity
    -- Playback (A2DP Sink, codec aptX HD)".
    table.insert(children, ui.select({
      key = key .. "-profile",
      options = options,
      selectedIndex = selected,
      controlSize = "sm",
      onChange = function(index)
        local profile = cardInfo.profiles[(tonumber(index) or 0) + 1]
        if profile ~= nil then
          setProfile(cardInfo, profile.index)
        end
      end,
    }))
  end

  local rows = devicesOf(if cardInfo ~= nil then cardInfo.id else nil)
  if #rows > 0 then
    table.insert(children, heading(tr("devices.devices")))
    table.insert(children, ui.column({ key = key .. "-devices", gap = 0 }, rows))
  elseif cardInfo ~= nil then
    table.insert(children, caption(tr("devices.no_devices")))
  end

  local hardwareList = if cardInfo ~= nil then hardwareRows(cardInfo) else nil
  if hardwareList ~= nil then
    table.insert(children, heading(tr("hardware.controls")))
    for _, row in hardwareList do
      table.insert(children, row)
    end
  end
  return card(key, children)
end

local function devicesTab()
  local choices = cardChoices()
  if #choices == 0 then
    return { caption(tr("devices.none")) }
  end
  local current = currentChoice(choices)
  local options = {}
  local selected = 0
  for index, choice in choices do
    options[index] = choice.label
    if choice == current then
      selected = index - 1
    end
  end
  return {
    ui.select({
      key = "card-picker",
      options = options,
      selectedIndex = selected,
      onChange = function(index)
        local choice = choices[(tonumber(index) or 0) + 1]
        if choice ~= nil then
          pickedCard = choice.name
          editing = false
          render()
        end
      end,
    }),
    cardDetail(current),
  }
end

-- ── The panel ────────────────────────────────────────────────────────────────

local function header()
  local children = {}
  for _, name in TABS do
    local text = tr("tabs." .. name)
    if name == "apps" then
      local count = #model.playback + #model.capture
      if count > 0 then
        text = `{text} · {count}`
      end
    end
    table.insert(children, ui.button({
      key = "tab-" .. name,
      text = text,
      variant = if tab == name then "secondary" else "ghost",
      controlSize = "sm",
      selected = tab == name,
      onClick = function()
        setTab(name)
        syncMeters()
        render()
      end,
    }))
  end
  table.insert(children, ui.spacer({ flexGrow = 1 }))
  table.insert(children, iconButton("settings", "settings", tr("actions.settings"), function()
    noctalia.openSettings()
  end, false))
  table.insert(children, iconButton("close", "close", tr("actions.close"), function()
    panel.close()
  end, false))
  return ui.row({ key = "header", gap = space.xs, align = "center" }, children)
end

render = function()
  if not open then
    return
  end
  lastRender = noctalia.nowMs()
  shownCards = {}
  local body
  if not model.ready then
    body = {
      ui.column({ key = "unavailable", gap = space.sm, align = "center", paddingV = space.lg }, {
        ui.glyph({ name = "volume-mute", size = 28, color = "on_surface_variant" }),
        ui.label({
          text = if model.error ~= "" then model.error else tr("status.starting"),
          color = "on_surface_variant",
          maxLines = 3,
        }),
      }),
    }
  elseif tab == "apps" then
    body = appsTab()
  elseif tab == "devices" then
    body = devicesTab()
  else
    body = mixerTab()
  end
  panel.render(ui.column({ gap = space.md }, {
    header(),
    ui.scroll({ key = "body-" .. tab, gap = space.md, flexGrow = 1 }, body),
  }))
end

function onOpen(context)
  open = true
  for _, name in TABS do
    if context == name then
      setTab(name)
    end
  end
  model = common.model(noctalia.state.get("audio"))
  panel.setWantsSecondTicks(true)
  syncMeters()
  render()
end

function onClose()
  open = false
  editing = false
  panel.setWantsSecondTicks(false)
  syncMeters()
  flushPrefs()
end

-- Second ticks while open: hardware controls follow the knobs on the
-- interface, preferences reach the disk, and a meter that went quiet clears.
function update()
  if not open then
    return
  end
  local now = noctalia.nowMs()
  for _, cardInfo in shownCards do
    local state = hardware[cardInfo.name]
    if state ~= nil and now - state.readAt >= HARDWARE_POLL_MS and now - state.touchedAt >= HARDWARE_QUIET_MS then
      readHardware(cardInfo)
    end
  end
  flushPrefs()
  render()
end

function onExit()
  noctalia.runAsync(`{common.script("meter.sh")} stop`)
  flushPrefs()
end

noctalia.state.watch("audio", function(value)
  model = common.model(value)
  if open then
    syncMeters()
    render()
  end
end)

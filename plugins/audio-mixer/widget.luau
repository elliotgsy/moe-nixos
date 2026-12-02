--!nonstrict
-- Bar tile: the volume of the default output, or of the default input.
-- Click opens the mixer, right click mutes, the wheel changes the volume.
--
-- The shell's own volume widget does the same without the mixer; this one
-- is for a bar where a click should open the mixer next to the tile.

local common = require("./lib/common.luau")

local tr = common.tr

-- Same as the panel: a volume set here shows at once and holds until the
-- service has caught up.
local HOLD_MS = 700

local input = noctalia.getConfig("device") == "input"
local model = common.model(nil)
local held = nil -- { value, at }

local function device()
  if input then
    return common.find(model.sources, model.defaultSource)
  end
  return common.find(model.sinks, model.defaultSink)
end

local function volumeOf(entry)
  if held ~= nil and noctalia.nowMs() - held.at < HOLD_MS then
    return held.value
  end
  return common.num(entry.volume, 0)
end

local sendVolume = common.latest(function(id, value, done)
  local started = noctalia.runAsync({ "wpctl", "set-volume", tostring(id), string.format("%.3f", value) }, function()
    done()
  end)
  if not started then
    done()
  end
end)

local function render()
  local entry = device()
  if entry == nil then
    barWidget.setGlyph(common.volumeGlyph(0, true, input))
    barWidget.setText("")
    barWidget.setTooltip(if model.error ~= "" then model.error else tr("widget.none"))
    return
  end
  local volume = volumeOf(entry)
  barWidget.setGlyph(common.volumeGlyph(volume, entry.muted, input))
  barWidget.setText(if noctalia.getConfig("show_label") ~= false then common.percent(volume) else "")
  barWidget.setGlyphColor(if entry.muted then "error" else "on_surface")
  barWidget.setColor(if entry.muted then "error" else "on_surface")
  barWidget.setTooltip({
    { tr(if input then "widget.input" else "widget.output"), entry.label },
    { tr("widget.volume"), if entry.muted then tr("widget.muted") else common.percent(volume) },
  })
end

function onClick()
  noctalia.togglePanel(common.PANEL)
end

function onRightClick()
  local entry = device()
  if entry ~= nil then
    noctalia.runAsync({ "wpctl", "set-mute", tostring(entry.id), "toggle" })
  end
end

function onScroll(axis, steps)
  local entry = device()
  if axis ~= "vertical" or entry == nil then
    return
  end
  local step = common.num(noctalia.getConfig("step"), 5) / 100
  local volume = math.clamp(volumeOf(entry) - steps * step, 0, common.maxVolume())
  -- Whole steps, so 80% and a notch is 85% and not 84.6%.
  volume = math.floor(volume / step + 0.5) * step
  held = { value = volume, at = noctalia.nowMs() }
  sendVolume(entry.id, volume)
  noctalia.osd.show(common.volumeGlyph(volume, false, input), common.percent(volume), {
    progress = math.clamp(volume / common.maxVolume(), 0, 1),
  })
  render()
end

noctalia.state.watch("audio", function(value)
  model = common.model(value)
  render()
end)

model = common.model(noctalia.state.get("audio"))
render()

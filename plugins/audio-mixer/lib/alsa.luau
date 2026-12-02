--!nonstrict
-- Hardware controls of a sound card, through amixer.
--
-- PipeWire's volumes are applied in software. An audio interface also has
-- controls of its own (preamp gain, monitor mix, phantom power, clock source)
-- which ALSA lists as "mixer controls" and PipeWire leaves alone. This module
-- reads them with `amixer contents` and changes them with `amixer cset`.

local common = require("./common.luau")

local M = {}

function M.command()
  local configured = common.str(noctalia.getConfig("amixer_path"))
  return if configured ~= "" then configured else "amixer"
end

function M.available()
  local command = M.command()
  if string.sub(command, 1, 1) == "/" then
    return noctalia.fileExists(command)
  end
  return noctalia.commandExists(command)
end

-- "Mic Playback Volume" -> "Mic", "playback". The words ALSA drivers put at
-- the end of a name say what kind of control it is, which the row shows with
-- a slider or a switch already.
local SUFFIXES = {
  { " Playback Volume", "playback" },
  { " Capture Volume", "capture" },
  { " Playback Switch", "playback" },
  { " Capture Switch", "capture" },
  { " Playback Enum", "playback" },
  { " Capture Enum", "capture" },
  { " Volume", "" },
  { " Switch", "" },
  { " Enum", "" },
}

local function label(name)
  for _, entry in SUFFIXES do
    local suffix = entry[1]
    if #name > #suffix and string.sub(name, -#suffix) == suffix then
      return noctalia.string.trim(string.sub(name, 1, #name - #suffix)), entry[2]
    end
  end
  return name, ""
end

-- The text of `amixer contents`, as a list of the controls a panel can show:
-- writable INTEGER, BOOLEAN and ENUMERATED controls of the mixer interface.
--
--   numid=3,iface=MIXER,name='Mic Playback Volume'
--     ; type=INTEGER,access=rw---R--,values=4,min=0,max=116,step=0
--     : values=0,0,0,0
--     | dBminmax-min=-8.00dB,max=50.00dB
function M.parse(text)
  local controls = {}
  local current = nil

  local function finish()
    if current == nil then
      return
    end
    local wanted = current.iface == "MIXER"
      and current.writable
      and (current.type == "INTEGER" or current.type == "BOOLEAN" or current.type == "ENUMERATED")
      and #current.values > 0
    if wanted then
      current.label, current.direction = label(current.name)
      current.key = if current.index > 0 then `{current.name}#{current.index}` else current.name
      table.insert(controls, current)
    end
    current = nil
  end

  for line in string.gmatch(text, "[^\n]+") do
    local numid, iface, rest = string.match(line, "^numid=(%d+),iface=(%w+),name=(.*)$")
    if numid ~= nil then
      finish()
      -- The name is quoted and may itself hold commas and quotes; an index
      -- follows it only when it is not 0.
      local index = 0
      local name, tail = string.match(rest, "^'(.*)',index=(%d+)$")
      if name ~= nil then
        index = tonumber(tail) or 0
      else
        name = string.match(rest, "^'(.*)'$") or rest
      end
      current = {
        numid = tonumber(numid),
        iface = iface,
        name = name,
        index = index,
        type = "",
        writable = false,
        min = 0,
        max = 1,
        values = {},
        items = {},
        dbMin = nil,
        dbMax = nil,
      }
    elseif current ~= nil then
      local kind, access = string.match(line, "^%s*; type=(%w+),access=([%w%-]+)")
      if kind ~= nil then
        current.type = kind
        current.writable = string.sub(access, 2, 2) == "w"
        current.min = tonumber(string.match(line, ",min=(%-?%d+)")) or 0
        current.max = tonumber(string.match(line, ",max=(%-?%d+)")) or 1
      else
        local item, itemName = string.match(line, "^%s*; Item #(%d+) '(.*)'$")
        local values = string.match(line, "^%s*: values=(.*)$")
        local low, high = string.match(line, "dBminmax%-min=(%-?[%d%.]+)dB,max=(%-?[%d%.]+)dB")
        local scaleLow, scaleStep = string.match(line, "dBscale%-min=(%-?[%d%.]+)dB,step=(%-?[%d%.]+)dB")
        if item ~= nil then
          current.items[tonumber(item) + 1] = itemName
        elseif values ~= nil then
          for value in string.gmatch(values, "[^,]+") do
            if value == "on" then
              table.insert(current.values, 1)
            elseif value == "off" then
              table.insert(current.values, 0)
            else
              table.insert(current.values, tonumber(value) or 0)
            end
          end
        elseif low ~= nil then
          current.dbMin = tonumber(low)
          current.dbMax = tonumber(high)
        elseif scaleLow ~= nil then
          current.dbMin = tonumber(scaleLow)
          current.dbMax = current.dbMin + (tonumber(scaleStep) or 0) * (current.max - current.min)
        end
      end
    end
  end
  finish()
  return controls
end

-- Decibels for a raw value, or nil when the control has no dB scale.
function M.decibels(control, value)
  if control.dbMin == nil or control.dbMax == nil or control.max <= control.min then
    return nil
  end
  return control.dbMin + (control.dbMax - control.dbMin) * (value - control.min) / (control.max - control.min)
end

-- "+30 dB", or "26%" for a control without a dB scale.
function M.valueText(control, value)
  local db = M.decibels(control, value)
  if db == nil then
    if control.max <= control.min then
      return tostring(value)
    end
    return `{math.floor((value - control.min) / (control.max - control.min) * 100 + 0.5)}%`
  end
  local rounded = math.floor(db * 10 + 0.5) / 10
  local text = if rounded == math.floor(rounded) then string.format("%d", rounded) else string.format("%.1f", rounded)
  return (if rounded > 0 then "+" else "") .. text .. " dB"
end

-- Reads every control of a card. `done(controls, nil)` or `done(nil, error)`.
function M.read(card, done)
  local started = noctalia.runAsync({ M.command(), "-c", tostring(card), "contents" }, function(result)
    if result.exitCode ~= 0 then
      done(nil, noctalia.string.trim(common.str(result.stderr)))
      return
    end
    done(M.parse(common.str(result.stdout)), nil)
  end)
  if not started then
    done(nil, "")
  end
end

-- The address of a control for `amixer cset`. By name rather than by numid:
-- the numbers are handed out by the driver and can differ after an update.
function M.address(control)
  -- amixer reads a quoted name up to the same quote character and knows no
  -- escapes, so a name with an apostrophe goes in double quotes.
  local quote = if string.find(control.name, "'", 1, true) ~= nil then '"' else "'"
  local address = `iface=MIXER,name={quote}{control.name}{quote}`
  if common.num(control.index, 0) > 0 then
    address ..= `,index={control.index}`
  end
  return address
end

-- Sets all channels of a control. `done(ok)` is optional.
function M.write(card, control, values, done)
  local parts = {}
  for _, value in values do
    table.insert(parts, tostring(math.floor(value + 0.5)))
  end
  local argv = { M.command(), "-q", "-c", tostring(card), "cset", M.address(control), table.concat(parts, ",") }
  local started = noctalia.runAsync(argv, function(result)
    if done ~= nil then
      done(result.exitCode == 0)
    end
  end)
  if not started and done ~= nil then
    done(false)
  end
end

return M

--!nonstrict
-- /shot in the launcher, and the same rows in the plain search once a few
-- letters are typed. Added to the community Grabit plugin by
-- home/elliot/noctalia.nix, so it shares the plugin's state channels: rows
-- write to "command" exactly as the plugin's own mode menu does.
--
-- The modes that leave the machine (upload, OCR + translate) are left out.

-- Lets the launcher finish closing before grabit freezes the screen
local CAPTURE_DELAY_MS = 300
-- Below an application of the same name
local HANDICAP = 0.2

local CAPTURES = {
  { mode = "copy", title = "Screenshot region", subtitle = "Select an area, copy it to the clipboard", glyph = "screenshot", keywords = "capture grab snip area clipboard" },
  { mode = "save", title = "Screenshot region to file", subtitle = "Select an area, save it as an image", glyph = "download", keywords = "capture grab snip area save" },
  { mode = "window", title = "Screenshot window", subtitle = "Pick a window", glyph = "window", keywords = "capture grab" },
  { mode = "fullscreen", title = "Screenshot screen", subtitle = "The whole monitor", glyph = "maximize", keywords = "capture grab fullscreen monitor display" },
  { mode = "last", title = "Screenshot last region", subtitle = "The same area as the previous capture", glyph = "history", keywords = "capture grab repeat again" },
  { mode = "annotate", title = "Screenshot and annotate", subtitle = "Draw, blur and label before copying", glyph = "edit", keywords = "capture draw arrow blur edit markup" },
  { mode = "ocr", title = "Copy text from screen", subtitle = "Select an area, copy the text in it", glyph = "text-recognition", keywords = "ocr recognise recognize read tesseract" },
  { mode = "pin", title = "Pin region to desktop", subtitle = "Keep an area floating on top", glyph = "pin", keywords = "capture sticky float" },
  { mode = "unpin-all", title = "Remove all pins", subtitle = "Close every pinned capture", glyph = "pinned-off", keywords = "unpin close clear" },
}

local function status()
  local value = noctalia.state.get("status")
  if type(value) ~= "table" then
    return { state = "idle", available = false }
  end
  return value
end

local function send(action, extra)
  local payload = { action = action }
  if extra then
    for key, value in pairs(extra) do
      payload[key] = value
    end
  end
  noctalia.state.set("command", payload)
end

-- What is offered depends on whether a recording is running
local function rows()
  local now = status()
  if not now.available then
    return { { id = "none", title = "grabit is not installed", glyph = "alert-triangle", keywords = "screenshot record" } }
  end

  if now.state == "recording" or now.state == "paused" or now.state == "pending" then
    local list = {
      { id = "stop", title = "Stop recording", subtitle = "Finish and save the clip", glyph = "player-stop-filled", keywords = "screen record video end" },
    }
    if now.state == "recording" then
      table.insert(list, { id = "pause", title = "Pause recording", glyph = "player-pause-filled", keywords = "screen record video" })
    elseif now.state == "paused" then
      table.insert(list, { id = "resume", title = "Resume recording", glyph = "player-play-filled", keywords = "screen record video continue" })
    end
    return list
  end

  local list = {}
  for _, capture in CAPTURES do
    table.insert(list, {
      id = "capture:" .. capture.mode,
      title = capture.title,
      subtitle = capture.subtitle,
      glyph = capture.glyph,
      keywords = capture.keywords,
    })
  end
  table.insert(list, { id = "record", title = "Record screen", subtitle = "Select an area, record a clip", glyph = "video", keywords = "capture video clip gif screencast" })
  table.insert(list, { id = "menu", title = "Grabit menu", subtitle = "Every mode, and the settings", glyph = "layout-grid", keywords = "screenshot record options" })
  return list
end

local function result(row, score)
  return { id = row.id, title = row.title, subtitle = row.subtitle, glyph = row.glyph, score = score }
end

function onQuery(text)
  local query = if type(text) == "string" then text else ""
  local trimmed = string.gsub(query, "^%s*(.-)%s*$", "%1")

  local results = {}
  for index, row in rows() do
    if trimmed == "" then
      -- In the order written above
      table.insert(results, result(row, -index))
    else
      local best = noctalia.fuzzyScore(trimmed, row.title)
      local byKeyword = noctalia.fuzzyScore(trimmed, row.keywords or "")
      if byKeyword ~= nil and (best == nil or byKeyword > best) then
        best = byKeyword
      end
      if best ~= nil then
        table.insert(results, result(row, best - HANDICAP))
      end
    end
  end
  launcher.setResults(query, results)
end

function onActivate(id)
  if type(id) ~= "string" then
    return
  end
  if string.sub(id, 1, 8) == "capture:" then
    send("capture", { mode = string.sub(id, 9), delay_ms = CAPTURE_DELAY_MS })
  elseif id == "record" then
    send("record", { delay_ms = CAPTURE_DELAY_MS })
  elseif id == "stop" or id == "pause" or id == "resume" or id == "menu" then
    send(id)
  end
end

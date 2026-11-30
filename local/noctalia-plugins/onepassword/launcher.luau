--!nonstrict
-- /op in the launcher: fuzzy search over the item list the service
-- publishes. Enter runs the default action from the plugin settings.

local common = require("./lib/common.luau")

local tr = common.tr

local RESULT_LIMIT = 60
-- Kept below every item so "lo" finds logins before it finds Lock.
local ACTION_HANDICAP = 0.3

local status = common.status(nil)
local items = {}
local lastQuery = ""
local queried = false

local function row(id, title, subtitle, glyph, score)
  return { id = id, title = title, subtitle = subtitle, glyph = glyph or "lock", score = score }
end

local function itemRow(item, score)
  local subtitle = common.subtitle(item)
  if item.favorite == true then
    subtitle = if subtitle ~= "" then "★ " .. subtitle else "★"
  end
  local result = row("item:" .. item.id, common.str(item.title), subtitle, common.glyph(item), score)
  if type(item.icon) == "string" and item.icon ~= "" then
    -- A file path is shown as is; the glyph stays as the fallback.
    result.icon = item.icon
    result.glyph = nil
  end
  return result
end

local function stateRows()
  local state = status.state
  local detail = if status.error ~= "" then status.error else status.account
  if state == "missing" then
    return { row("action:refresh", tr("launcher.missing"), status.error, "alert-triangle") }
  elseif state == "no_account" then
    return {
      row("action:setup", tr("launcher.setup"), tr("launcher.setup_hint"), "user-plus"),
      row("action:refresh", tr("launcher.recheck"), status.error, "refresh"),
    }
  elseif state == "unlocking" or state == "loading" or state == "starting" then
    return { row("action:none", tr("status." .. state), status.account, "loader-2") }
  end
  return { row("action:unlock", tr("launcher.unlock"), detail, "lock-open") }
end

local function readyRows(query)
  local rows = {}
  local found = common.search(items, query, RESULT_LIMIT)
  for _, entry in found do
    table.insert(rows, itemRow(entry.item, entry.score))
  end

  local actions = {
    row("action:new", tr("launcher.new"), tr("launcher.new_hint"), "circle-plus"),
    row("action:vault", tr("launcher.vault"), tr("launcher.vault_hint"), "list-search"),
    row("action:refresh", tr("launcher.refresh"), tr("launcher.refresh_hint"), "refresh"),
    row("action:lock", tr("launcher.lock"), status.account, "lock"),
  }
  for _, action in actions do
    if query == "" then
      action.score = -1
      table.insert(rows, action)
    else
      local score = noctalia.fuzzyScore(query, action.title)
      if score ~= nil then
        action.score = score - ACTION_HANDICAP
        table.insert(rows, action)
      end
    end
  end

  if query ~= "" and #found == 0 then
    -- Nothing by that name yet: offer to make it, with the name filled in.
    table.insert(rows, row("new:" .. query, tr("launcher.new_named", { title = query }), tr("launcher.new_hint"), "circle-plus", 1))
  end
  return rows
end

local function publishResults(text)
  lastQuery = text
  if status.state ~= "ready" then
    launcher.setResults(text, stateRows())
    return
  end
  launcher.setResults(text, readyRows(common.trim(text)))
end

local function findItem(id)
  for _, item in items do
    if item.id == id then
      return item
    end
  end
  return nil
end

local function openVault(view)
  noctalia.state.set("open_view", view)
  noctalia.togglePanel(common.VAULT_PANEL)
end

function onQuery(text)
  queried = true
  publishResults(common.str(text))
end

function onActivate(id)
  if type(id) ~= "string" then
    return
  end
  if id == "action:unlock" then
    noctalia.togglePanel(common.UNLOCK_PANEL)
  elseif id == "action:vault" then
    openVault(nil)
  elseif id == "action:new" then
    openVault({ view = "new" })
  elseif id == "action:lock" then
    common.send({ action = "lock" })
  elseif id == "action:refresh" then
    common.send({ action = "refresh" })
  elseif id == "action:setup" then
    common.send({ action = "setup" })
  elseif string.sub(id, 1, 4) == "new:" then
    openVault({ view = "new", title = string.sub(id, 5) })
  elseif string.sub(id, 1, 5) == "item:" then
    local itemId = string.sub(id, 6)
    local what = noctalia.getConfig("default_action")
    if what == "pick" then
      local item = findItem(itemId)
      openVault({ view = "detail", id = itemId, title = if item ~= nil then item.title else "" })
    else
      if what ~= "username" and what ~= "otp" then
        what = "password"
      end
      common.send({ action = "copy", id = itemId, what = what })
    end
  end
end

-- Results follow a lock, an unlock or a refresh while the launcher is open.
local function republish()
  if queried then
    publishResults(lastQuery)
  end
end

status = common.status(noctalia.state.get("status"))
local published = noctalia.state.get("items")
items = if type(published) == "table" then published else {}

noctalia.state.watch("status", function(value)
  status = common.status(value)
  republish()
end)

noctalia.state.watch("items", function(value)
  items = if type(value) == "table" then value else {}
  republish()
end)

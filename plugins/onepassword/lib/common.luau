--!nonstrict
-- Shared by every entry. Each entry gets its own copy: entries run in
-- separate VMs and only exchange plain values through noctalia.state.

local M = {}

M.PLUGIN = "elliotgsy/onepassword"
M.UNLOCK_PANEL = M.PLUGIN .. ":unlock"
M.VAULT_PANEL = M.PLUGIN .. ":vault"

-- Category as op reports it -> glyph, for items without a site icon.
M.GLYPHS = {
  LOGIN = "key",
  PASSWORD = "password",
  SECURE_NOTE = "notes",
  CREDIT_CARD = "credit-card",
  IDENTITY = "id",
  SSH_KEY = "terminal-2",
  API_CREDENTIAL = "api",
  DATABASE = "database",
  SERVER = "server",
  WIRELESS_ROUTER = "wifi",
  DOCUMENT = "file-text",
  EMAIL_ACCOUNT = "mail",
  BANK_ACCOUNT = "building-bank",
  SOFTWARE_LICENSE = "license",
}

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

function M.trim(value)
  return noctalia.string.trim(M.str(value))
end

-- Sends a command to the service and returns its stamp, which the service
-- echoes in `result` for the commands that report back. The stamp also makes
-- two identical commands in a row two distinct values.
local sent = 0
function M.send(cmd)
  sent += 1
  cmd.stamp = `{noctalia.nowMs()}-{sent}`
  noctalia.state.set("command", cmd)
  return cmd.stamp
end

-- The service's `status`, with every field present.
function M.status(value)
  local source = if type(value) == "table" then value else {}
  return {
    state = M.str(source.state, "starting"),
    account = M.str(source.account),
    error = M.str(source.error),
    count = if type(source.count) == "number" then source.count else 0,
    openVault = source.openVault == true,
    opener = M.str(source.opener),
  }
end

function M.glyph(item)
  return M.GLYPHS[item.category] or "lock"
end

-- "username · vault", from what the item list carries.
function M.subtitle(item)
  local parts = {}
  local sub = M.str(item.sub)
  if sub ~= "" and sub ~= "—" then
    table.insert(parts, sub)
  end
  local vault = M.str(item.vault)
  if vault ~= "" then
    table.insert(parts, vault)
  end
  return table.concat(parts, " · ")
end

-- Best fuzzy score of a query against the searchable texts of an item, or
-- nil when none matches.
function M.score(query, item)
  local best = nil
  local function consider(text, weight)
    if type(text) ~= "string" or text == "" then
      return
    end
    local score = noctalia.fuzzyScore(query, text)
    if score ~= nil then
      score *= weight
      if best == nil or score > best then
        best = score
      end
    end
  end
  consider(item.title, 1)
  consider(item.sub, 0.7)
  consider(item.url, 0.6)
  return best
end

-- Items matching a query, best first; with no query, the first `limit` in
-- the service's order (favourites, then by title).
function M.search(items, query, limit)
  local found = {}
  local wanted = M.trim(query)
  if wanted == "" then
    for index, item in items do
      if index > limit then
        break
      end
      table.insert(found, { item = item, score = 1000 - index })
    end
    return found
  end
  for _, item in items do
    local score = M.score(wanted, item)
    if score ~= nil then
      table.insert(found, { item = item, score = score })
    end
  end
  table.sort(found, function(a, b)
    return a.score > b.score
  end)
  while #found > limit do
    table.remove(found)
  end
  return found
end

-- "123456" -> "123 456"
function M.formatCode(code)
  local text = M.str(code)
  if #text == 6 then
    return string.sub(text, 1, 3) .. " " .. string.sub(text, 4)
  elseif #text == 8 then
    return string.sub(text, 1, 4) .. " " .. string.sub(text, 5)
  end
  return text
end

-- Seconds left in the current window of a one-time password.
function M.otpRemaining(period)
  local seconds = math.floor(noctalia.nowMs() / 1000)
  return period - (seconds % period)
end

function M.otpWindow(period)
  return math.floor(noctalia.nowMs() / 1000 / period)
end

-- A recipe for op's --generate-password, for example letters,digits,24.
function M.recipe(length, digits, symbols)
  local parts = { "letters" }
  if digits then
    table.insert(parts, "digits")
  end
  if symbols then
    table.insert(parts, "symbols")
  end
  table.insert(parts, tostring(math.clamp(math.floor(length), 8, 64)))
  return table.concat(parts, ",")
end

-- Generator defaults from the plugin settings.
function M.generatorDefaults()
  local length = noctalia.getConfig("gen_length")
  return {
    length = if type(length) == "number" then math.clamp(math.floor(length), 8, 64) else 24,
    digits = noctalia.getConfig("gen_digits") ~= false,
    symbols = noctalia.getConfig("gen_symbols") ~= false,
  }
end

-- The shell's own sizes, from lib/ui/style.h in Noctalia's source. The ui.*
-- props take plain numbers and there are no named sizes to pass instead, so
-- the panels use these and nothing in between, and line up with the shell's
-- own panels. Colours need no such table: they are palette roles by name.
M.space = { xs = 4, sm = 8, md = 12, lg = 16 }
M.font = { mini = 11, caption = 13, body = 14, title = 16, header = 20 }
M.glyphSize = 16

-- A corner radius: "sm" for small things such as an icon, "md" for a row.
-- The panel's own corners are the shell's. It follows the shell's "corner
-- radius" setting as the shell's panels and controls do; a radius given to
-- ui.* as a plain number is only scaled with the screen, so it would stay
-- round on a square-cornered shell.
local RADII = { sm = 3, md = 6, lg = 9, xl = 12 }

function M.radius(size)
  local scale = noctalia.getSetting("shell.corner_radius_scale")
  return RADII[size] * (if type(scale) == "number" then scale else 1)
end

return M

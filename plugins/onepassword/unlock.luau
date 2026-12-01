--!nonstrict
-- Password prompt. Also the place that explains a missing op or a missing
-- account, since it is what opens whenever the vault is not usable.
--
-- The typed password lives here until Unlock is pressed, is handed to the
-- service once and is then dropped.

local common = require("./lib/common.luau")

local tr = common.tr
local space = common.space
local font = common.font

local status = common.status(nil)
local password = ""
local inputKey = 0
local open = false
local submitted = false
local thenVault = false
-- The bar widget that will open it, "" when the service does
local opener = ""

local function header()
  return ui.row({ gap = space.sm, align = "center" }, {
    ui.glyph({ name = if status.state == "ready" then "lock-open" else "lock", size = common.glyphSize, color = "primary" }),
    ui.label({ text = tr("title"), fontWeight = "bold", flexGrow = 1 }),
    ui.label({ text = status.account, color = "on_surface_variant", fontSize = font.caption, maxLines = 1 }),
  })
end

local function note(text, color)
  return ui.label({ text = text, color = color or "on_surface_variant", maxLines = 6 })
end

local function closeButton()
  return ui.button({ text = tr("panel.close"), variant = "ghost", onClick = "onClosePanel" })
end

local function render()
  if not open then
    return
  end
  local state = status.state
  local children = { header() }

  if state == "missing" then
    table.insert(children, note(if status.error ~= "" then status.error else tr("panel.missing")))
    table.insert(children, ui.row({ gap = space.sm, align = "center" }, {
      ui.button({ text = tr("panel.recheck"), variant = "primary", onClick = "onRecheck" }),
      closeButton(),
    }))
  elseif state == "no_account" then
    table.insert(children, note(tr("panel.no_account")))
    if status.error ~= "" then
      table.insert(children, note(status.error, "error"))
    end
    table.insert(children, ui.row({ gap = space.sm, align = "center" }, {
      ui.button({ text = tr("panel.setup"), variant = "primary", onClick = "onSetup" }),
      ui.button({ text = tr("panel.recheck"), onClick = "onRecheck" }),
      closeButton(),
    }))
  elseif state == "unlocking" or state == "loading" or state == "starting" then
    table.insert(children, note(tr("status." .. state)))
  elseif state == "ready" then
    table.insert(children, note(tr("status.ready")))
    table.insert(children, ui.row({ gap = space.sm, align = "center" }, {
      ui.button({ text = tr("panel.open_vault"), variant = "primary", onClick = "onOpenVault" }),
      ui.button({ text = tr("panel.lock"), onClick = "onLock" }),
      closeButton(),
    }))
  else
    table.insert(children, ui.input({
      key = "pw_" .. tostring(inputKey),
      value = "",
      placeholder = tr("panel.password_placeholder"),
      password = true,
      focus = true,
      onChange = "onPasswordChange",
      onSubmit = "onUnlock",
    }))
    if status.error ~= "" then
      table.insert(children, note(status.error, "error"))
    end
    table.insert(children, ui.row({ gap = space.sm, align = "center" }, {
      ui.button({ text = tr("panel.unlock"), variant = "primary", onClick = "onUnlock" }),
      closeButton(),
    }))
  end

  panel.render(ui.column({ gap = space.md, align = "stretch" }, children))
end

function onPasswordChange(value)
  password = common.str(value)
end

-- Enter passes the field's text; the button passes nothing, so the last
-- onChange is used then.
function onUnlock(value)
  if type(value) == "string" and value ~= "" then
    password = value
  end
  if password == "" or status.state == "unlocking" then
    return
  end
  local typed = password
  password = ""
  inputKey += 1
  submitted = true
  common.send({ action = "unlock", password = typed, openVault = thenVault, opener = opener })
end

function onRecheck()
  common.send({ action = "refresh" })
end

function onSetup()
  common.send({ action = "setup" })
  panel.close()
end

function onLock()
  common.send({ action = "lock" })
end

function onOpenVault()
  noctalia.togglePanel(common.VAULT_PANEL)
end

function onClosePanel()
  panel.close()
end

function onOpen(_context)
  open = true
  password = ""
  inputKey += 1
  submitted = false
  thenVault = noctalia.state.get("unlock_then") == "vault"
  noctalia.state.set("unlock_then", nil)
  opener = if thenVault then common.str(noctalia.state.get("unlock_opener")) else ""
  noctalia.state.set("unlock_opener", nil)
  status = common.status(noctalia.state.get("status"))
  render()
end

function onClose()
  open = false
  password = ""
  submitted = false
end

noctalia.state.watch("status", function(value)
  status = common.status(value)
  if not open then
    return
  end
  if submitted and status.state == "ready" then
    submitted = false
    -- When the vault was asked for, the service or the bar widget opens it
    -- and that replaces this panel; closing here as well could close the
    -- vault instead.
    if not status.openVault then
      panel.close()
      return
    end
  elseif submitted and status.state == "locked" then
    -- Sign-in failed: fresh, focused field with the error underneath.
    submitted = false
    inputKey += 1
  end
  render()
end)

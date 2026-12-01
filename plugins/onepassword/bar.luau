--!nonstrict
-- Bar tile: a padlock that is open while the vault is unlocked. Click opens
-- the vault, or the password prompt when it is locked. Right click locks.

local common = require("./lib/common.luau")

local tr = common.tr

local status = common.status(nil)

-- Names this widget for the unlock it started. Each bar has its own copy of
-- this script, so only the one that was clicked opens the vault afterwards.
local token = ""

local function render()
  local ready = status.state == "ready"
  barWidget.setGlyph(if ready then "lock-open" else "lock")
  barWidget.setText("")
  local rows = { { tr("title"), tr("status." .. status.state) } }
  if status.account ~= "" then
    table.insert(rows, { tr("tooltip.account"), status.account })
  end
  if ready then
    table.insert(rows, { tr("tooltip.items"), tostring(status.count) })
  elseif status.error ~= "" then
    table.insert(rows, { tr("tooltip.note"), status.error })
  end
  barWidget.setTooltip(rows)
end

function onClick()
  if status.state == "ready" then
    noctalia.togglePanel(common.VAULT_PANEL)
  else
    token = `{noctalia.nowMs()}-{math.random(1, 1000000)}`
    noctalia.state.set("unlock_then", "vault")
    noctalia.state.set("unlock_opener", token)
    noctalia.togglePanel(common.UNLOCK_PANEL)
  end
end

function onRightClick()
  common.send({ action = "lock" })
end

status = common.status(noctalia.state.get("status"))
render()

noctalia.state.watch("status", function(value)
  status = common.status(value)
  render()
  -- The unlock this widget started has finished. Toggled from here, the
  -- vault is anchored to this widget like the prompt was; the service would
  -- open it at the default position.
  if status.openVault and token ~= "" and status.opener == token then
    token = ""
    noctalia.togglePanel(common.VAULT_PANEL)
  end
end)

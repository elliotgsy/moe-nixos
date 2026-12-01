--!nonstrict
-- The vault panel. Four views:
--   list    search field over the item list
--   detail  the fields of one item; a click copies, one-time codes tick
--   edit    change, add and remove fields of that item
--   new     create a Login, Password or Secure Note
--
-- Stored secrets never come here: concealed fields are listed by name,
-- copied by the service and cannot be typed over. What does pass through is
-- what you type into a form, and the one-time codes the detail view shows.

local common = require("./lib/common.luau")

local tr = common.tr
local space = common.space
local font = common.font

local RESULT_LIMIT = 50
local MASK = "••••••••"
-- Seconds between two attempts to fetch a fresh one-time code.
local OTP_RETRY_MS = 4000

local CATEGORIES = { "Login", "Password", "Secure Note" }
-- Types a field added here can have, as op names them. No secret ones.
local FIELD_TYPES = { "text", "url", "email" }

local status = common.status(nil)
local items = {}
local vaults = {}
local open = false
local view = "list"
local query = ""
local searchKey = 0
local detail = nil -- the service's `detail`
local form = nil -- state of the edit or new form
local formSerial = 0
local pendingStamp = nil -- command awaiting its `result`
local otpAsked = 0
local ticking = false

local render

-- ── Small pieces ─────────────────────────────────────────────────────────────

local function note(text, color)
  return ui.label({ text = text, color = color or "on_surface_variant", maxLines = 6 })
end

local function caption(text)
  return ui.label({ text = text, color = "on_surface_variant", fontSize = font.caption, maxLines = 1 })
end

local function iconNode(item, size)
  if type(item.icon) == "string" and item.icon ~= "" then
    return ui.image({ path = item.icon, width = size, height = size, radius = common.radius("sm"), fit = "contain" })
  end
  return ui.glyph({ name = common.glyph(item), size = size - 2, color = "on_surface_variant" })
end

local function star()
  return ui.glyph({ name = "star-filled", size = font.caption, color = "primary" })
end

local function listItem(id)
  for _, item in items do
    if item.id == id then
      return item
    end
  end
  return nil
end

local function hasOtp()
  if detail == nil or type(detail.fields) ~= "table" then
    return false
  end
  for _, field in detail.fields do
    if type(field) == "table" and field.type == "OTP" and common.str(field.code) ~= "" then
      return true
    end
  end
  return false
end

local function setTicking(wanted)
  if wanted ~= ticking then
    ticking = wanted
    panel.setWantsSecondTicks(wanted)
  end
end

-- ── Actions ──────────────────────────────────────────────────────────────────

local function copy(id, what)
  common.send({ action = "copy", id = id, what = what })
  panel.close()
end

local function openDetail(item)
  view = "detail"
  form = nil
  detail = { id = item.id, title = common.str(item.title), loading = true, error = "", fields = {} }
  common.send({ action = "fields", id = item.id, title = item.title })
  render()
end

local function activate(item)
  local what = noctalia.getConfig("default_action")
  if what == "pick" then
    openDetail(item)
    return
  end
  if what ~= "username" and what ~= "otp" then
    what = "password"
  end
  copy(item.id, what)
end

local function backToList()
  view = "list"
  detail = nil
  form = nil
  pendingStamp = nil
  noctalia.state.set("detail", nil)
  searchKey += 1
  query = ""
  render()
end

local function newForm(title)
  formSerial += 1
  local generator = common.generatorDefaults()
  local vault = 1
  for index, entry in vaults do
    local name = common.str(entry.name)
    if name == "Private" or name == "Personal" or name == "Employee" then
      vault = index
      break
    end
  end
  form = {
    mode = "new",
    serial = formSerial,
    category = 1,
    vault = vault,
    title = common.str(title),
    username = "",
    password = "",
    url = "",
    notes = "",
    tags = "",
    favorite = false,
    generate = true,
    length = generator.length,
    digits = generator.digits,
    symbols = generator.symbols,
    error = "",
  }
  view = "new"
  detail = nil
  render()
end

local function editForm()
  if detail == nil or detail.loading then
    return
  end
  formSerial += 1
  local generator = common.generatorDefaults()
  form = {
    mode = "edit",
    serial = formSerial,
    title = common.str(detail.title),
    url = common.str(detail.url),
    tags = table.concat(if type(detail.tags) == "table" then detail.tags else {}, ", "),
    favorite = detail.favorite == true,
    values = {}, -- field id -> typed text
    touched = {}, -- field id -> true once typed into
    removed = {}, -- field id -> true
    adds = {}, -- { label, type, value }
    newLabel = "",
    newValue = "",
    newType = 1,
    addSerial = 0,
    generate = false,
    length = generator.length,
    digits = generator.digits,
    symbols = generator.symbols,
    confirmArchive = false,
    error = "",
  }
  view = "edit"
  render()
end

-- "a, b ,c" -> "a,b,c"
local function normalTags(text)
  local parts = {}
  for part in string.gmatch(common.str(text), "[^,]+") do
    local tag = common.trim(part)
    if tag ~= "" then
      table.insert(parts, tag)
    end
  end
  return table.concat(parts, ",")
end

local function submit(cmd)
  form.error = ""
  pendingStamp = common.send(cmd)
  render()
end

-- op matches section and field names without regard to case or spaces.
local function plainName(text)
  return string.lower((string.gsub(common.str(text), "%s", "")))
end

-- Whether op can be told which field is meant. Edits go to op as
-- "[section.]label=value", so a label has to be the only one of its name in
-- its section, or in the whole item for a field outside sections. A bracket
-- in a label would be read as a field type.
local function addressable(field)
  local label = common.str(field.label)
  if label == "" or string.find(label, "[", 1, true) ~= nil or string.find(label, "]", 1, true) ~= nil then
    return false
  end
  local section = plainName(field.section)
  local same = 0
  for _, other in detail.fields do
    if type(other) == "table" and plainName(other.label) == plainName(label) then
      if section == "" or plainName(other.section) == section then
        same += 1
      end
    end
  end
  return same == 1
end

-- Fields whose value the edit form may change: plain text only. Anything
-- secret would have to be typed here and passed to op as an argument, where
-- other processes can read it.
local function editable(field)
  return field.secret ~= true and field.type ~= "OTP" and field.purpose ~= "NOTES" and addressable(field)
end

local function saveEdit()
  if pendingStamp ~= nil or form == nil or detail == nil then
    return
  end
  local spec = {}
  local title = common.trim(form.title)
  if title == "" then
    form.error = tr("errors.title_required")
    render()
    return
  end
  if title ~= common.str(detail.title) then
    spec.title = title
  end
  if form.favorite ~= (detail.favorite == true) then
    spec.favorite = form.favorite
  end
  if common.trim(form.url) ~= common.str(detail.url) then
    spec.url = common.trim(form.url)
  end
  local tags = normalTags(form.tags)
  if tags ~= table.concat(if type(detail.tags) == "table" then detail.tags else {}, ",") then
    spec.tags = tags
  end

  local set = {}
  local remove = {}
  for _, field in detail.fields do
    local id = tostring(field.id)
    local name = { section = common.str(field.section), label = common.str(field.label) }
    if form.removed[id] then
      table.insert(remove, name)
    elseif form.touched[id] and editable(field) then
      local value = common.str(form.values[id])
      if value ~= common.str(field.value) then
        name.value = value
        table.insert(set, name)
      end
    end
  end
  spec.set = set
  spec.remove = remove
  spec.add = form.adds
  if form.generate then
    spec.generate = common.recipe(form.length, form.digits, form.symbols)
  end
  submit({ action = "edit", id = detail.id, title = title, spec = spec })
end

local function saveNew()
  if pendingStamp ~= nil or form == nil then
    return
  end
  local title = common.trim(form.title)
  if title == "" then
    form.error = tr("errors.title_required")
    render()
    return
  end
  local category = CATEGORIES[form.category] or "Login"
  local vault = vaults[form.vault]
  local spec = {
    category = category,
    title = title,
    vault = if type(vault) == "table" then common.str(vault.id) else "",
    username = form.username,
    url = form.url,
    notes = form.notes,
    tags = normalTags(form.tags),
    favorite = form.favorite,
  }
  if category ~= "Secure Note" then
    if form.generate then
      spec.generate = common.recipe(form.length, form.digits, form.symbols)
    else
      spec.password = form.password
    end
  end
  submit({ action = "create", spec = spec })
end

local function toggleFavorite()
  if detail == nil or detail.loading or pendingStamp ~= nil then
    return
  end
  local wanted = not (detail.favorite == true)
  -- Shown at once; the service refreshes the item after op has saved it.
  detail.favorite = wanted
  common.send({ action = "edit", id = detail.id, title = detail.title, spec = { favorite = wanted } })
  render()
end

-- ── Locked ───────────────────────────────────────────────────────────────────

local function lockedView()
  local state = status.state
  local message = if status.error ~= "" then status.error else tr("status." .. state)
  local buttons = {}
  if state == "locked" or state == "missing" or state == "no_account" then
    table.insert(buttons, ui.button({
      text = if state == "locked" then tr("panel.unlock") else tr("panel.details"),
      variant = "primary",
      onClick = "onUnlockClicked",
    }))
  end
  table.insert(buttons, ui.button({ text = tr("panel.close"), variant = "ghost", onClick = "onClosePanel" }))
  return ui.column({ gap = space.md, align = "stretch", flexGrow = 1 }, {
    ui.row({ gap = space.sm, align = "center" }, {
      ui.glyph({ name = "lock", size = common.glyphSize, color = "primary" }),
      ui.label({ text = tr("title"), fontWeight = "bold", flexGrow = 1 }),
      caption(status.account),
    }),
    note(message),
    ui.row({ gap = space.sm, align = "center" }, buttons),
  })
end

-- ── List ─────────────────────────────────────────────────────────────────────

local function itemRow(item)
  local titleRow = { ui.label({ text = common.str(item.title), fontWeight = "medium", maxLines = 1 }) }
  if item.favorite == true then
    table.insert(titleRow, star())
  end
  return ui.row({
    key = "item_" .. item.id,
    gap = space.sm,
    align = "center",
    paddingH = space.sm,
    paddingV = space.xs,
    radius = common.radius("md"),
    onClick = function()
      activate(item)
    end,
  }, {
    iconNode(item, 22),
    ui.column({ gap = 0, flexGrow = 1 }, {
      ui.row({ gap = space.xs, align = "center" }, titleRow),
      caption(common.subtitle(item)),
    }),
    ui.button({
      glyph = "user",
      variant = "ghost",
      controlSize = "sm",
      tooltip = tr("panel.copy_username"),
      onClick = function()
        copy(item.id, "username")
      end,
    }),
    ui.button({
      glyph = "key",
      variant = "ghost",
      controlSize = "sm",
      tooltip = tr("panel.copy_password"),
      onClick = function()
        copy(item.id, "password")
      end,
    }),
    ui.button({
      glyph = "chevron-right",
      variant = "ghost",
      controlSize = "sm",
      tooltip = tr("panel.all_fields"),
      onClick = function()
        openDetail(item)
      end,
    }),
  })
end

local function listView()
  local rows = {}
  for _, entry in common.search(items, query, RESULT_LIMIT) do
    table.insert(rows, itemRow(entry.item))
  end
  if #rows == 0 then
    table.insert(rows, note(if #items == 0 then tr("panel.empty") else tr("panel.no_match")))
  end
  return ui.column({ gap = space.md, align = "stretch", flexGrow = 1 }, {
    ui.row({ gap = space.sm, align = "center" }, {
      ui.input({
        key = "search_" .. tostring(searchKey),
        value = "",
        placeholder = tr("panel.search_placeholder"),
        focus = true,
        flexGrow = 1,
        onChange = "onSearchChange",
        onSubmit = "onSearchSubmit",
      }),
      ui.button({ glyph = "x", variant = "ghost", controlSize = "sm", tooltip = tr("panel.close"), onClick = "onClosePanel" }),
    }),
    ui.scroll({ gap = space.xs, flexGrow = 1 }, rows),
    ui.row({ gap = space.sm, align = "center" }, {
      ui.label({
        text = tr("panel.count", { count = status.count }),
        color = "on_surface_variant",
        fontSize = font.caption,
        flexGrow = 1,
      }),
      ui.button({ text = tr("panel.new"), glyph = "plus", controlSize = "sm", variant = "primary", onClick = "onNew" }),
      ui.button({
        glyph = "refresh",
        variant = "ghost",
        controlSize = "sm",
        tooltip = tr("panel.refresh"),
        onClick = "onRefresh",
      }),
      ui.button({ text = tr("panel.lock"), glyph = "lock", controlSize = "sm", onClick = "onLock" }),
    }),
  })
end

-- ── Detail ───────────────────────────────────────────────────────────────────

local function fieldLabel(field)
  local label = common.str(field.label, tostring(field.id))
  if field.type == "OTP" then
    label = tr("panel.otp")
  elseif field.purpose == "NOTES" then
    label = tr("form.notes")
  end
  local section = common.str(field.section)
  if section ~= "" then
    label = section .. " · " .. label
  end
  return label
end

local function copyRow(key, label, trailing, onClick)
  local children = { ui.label({ text = label, fontWeight = "medium", maxLines = 1 }), ui.spacer({ flexGrow = 1 }) }
  for _, node in trailing do
    table.insert(children, node)
  end
  return ui.row({
    key = key,
    gap = space.sm,
    align = "center",
    paddingH = space.sm,
    paddingV = space.sm,
    radius = common.radius("md"),
    onClick = onClick,
  }, children)
end

local function otpRow(field)
  local period = if type(field.period) == "number" and field.period > 0 then field.period else 30
  local fetched = if type(detail.fetchedMs) == "number" then detail.fetchedMs else 0
  -- The code is stale once the clock has moved into a later window than the
  -- one it was fetched in; update() is already asking for the next one.
  local stale = math.floor(fetched / 1000 / period) ~= common.otpWindow(period)
  local remaining = common.otpRemaining(period)
  return copyRow("field_" .. tostring(field.id), fieldLabel(field), {
    ui.label({
      text = common.formatCode(field.code),
      fontSize = font.header,
      fontWeight = "bold",
      color = if stale then "on_surface_variant" else "primary",
      maxLines = 1,
    }),
    ui.ring({
      progress = if stale then 0 else remaining / period,
      width = 20,
      height = 20,
      thickness = 3,
      fill = if remaining <= 5 then "error" else "primary",
      track = "outline_variant",
    }),
    ui.label({
      text = if stale then "…" else tostring(remaining),
      color = "on_surface_variant",
      fontSize = font.caption,
      width = 18,
      maxLines = 1,
    }),
  }, function()
    copy(detail.id, "field:" .. tostring(field.id))
  end)
end

local function fieldRow(field)
  if field.type == "OTP" then
    return otpRow(field)
  end
  local preview = if field.secret == true then MASK else common.str(field.value)
  return copyRow("field_" .. tostring(field.id), fieldLabel(field), {
    ui.label({ text = preview, color = "on_surface_variant", maxLines = 1, maxWidth = 230 }),
    ui.glyph({ name = "copy", size = common.glyphSize, color = "on_surface_variant" }),
  }, function()
    copy(detail.id, "field:" .. tostring(field.id))
  end)
end

local function detailView()
  local body = {}
  if detail.loading then
    table.insert(body, note(tr("panel.loading")))
  elseif common.str(detail.error) ~= "" then
    table.insert(body, note(detail.error, "error"))
  else
    local url = common.str(detail.url)
    if url ~= "" then
      table.insert(body, copyRow("url", tr("form.website"), {
        ui.label({ text = url, color = "on_surface_variant", maxLines = 1, maxWidth = 200 }),
        ui.button({
          glyph = "external-link",
          variant = "ghost",
          controlSize = "sm",
          tooltip = tr("panel.open_website"),
          onClick = function()
            noctalia.runAsync({ "xdg-open", url })
            panel.close()
          end,
        }),
      }, function()
        copy(detail.id, "url")
      end))
    end
    local shown = 0
    for _, field in detail.fields do
      if type(field) == "table" and (field.filled == true or (field.type == "OTP" and common.str(field.code) ~= "")) then
        table.insert(body, fieldRow(field))
        shown += 1
      end
    end
    if shown == 0 and url == "" then
      table.insert(body, note(tr("panel.no_fields")))
    end
  end

  local header = {
    ui.button({ glyph = "arrow-left", variant = "ghost", controlSize = "sm", onClick = "onBack" }),
    iconNode(listItem(detail.id) or detail, 22),
    ui.label({ text = common.str(detail.title), fontWeight = "bold", flexGrow = 1, maxLines = 1 }),
  }
  if not detail.loading and common.str(detail.error) == "" then
    table.insert(header, ui.button({
      glyph = if detail.favorite == true then "star-filled" else "star",
      variant = "ghost",
      controlSize = "sm",
      tooltip = if detail.favorite == true then tr("panel.unfavorite") else tr("panel.favorite"),
      onClick = "onToggleFavorite",
    }))
    table.insert(header, ui.button({ text = tr("panel.edit"), glyph = "pencil", controlSize = "sm", onClick = "onEdit" }))
  end

  local meta = {}
  if common.str(detail.vault) ~= "" then
    table.insert(meta, detail.vault)
  end
  if type(detail.tags) == "table" and #detail.tags > 0 then
    table.insert(meta, table.concat(detail.tags, ", "))
  end

  return ui.column({ gap = space.sm, align = "stretch", flexGrow = 1 }, {
    ui.row({ gap = space.sm, align = "center" }, header),
    caption(table.concat(meta, " · ")),
    ui.scroll({ gap = space.xs, flexGrow = 1 }, body),
    caption(tr("panel.detail_hint")),
  })
end

-- ── Forms ────────────────────────────────────────────────────────────────────

local function formKey(name)
  return `form{form.serial}:{name}`
end

local function labeled(text, node)
  return ui.column({ gap = space.xs }, { caption(text), node })
end

-- A text field bound to form[name].
local function formInput(name, label, placeholder, extra)
  local props = {
    key = formKey(name),
    value = common.str(form[name]),
    placeholder = placeholder,
    onChange = function(value)
      form[name] = common.str(value)
    end,
  }
  if extra ~= nil then
    for key, value in extra do
      props[key] = value
    end
  end
  return labeled(label, ui.input(props))
end

local function toggleRow(name, label)
  return ui.row({ gap = space.sm, align = "center" }, {
    ui.toggle({
      key = formKey(name),
      checked = form[name] == true,
      onChange = function(value)
        form[name] = value == "true"
        render()
      end,
    }),
    ui.label({ text = label, flexGrow = 1 }),
  })
end

-- "Generate a password" with the recipe controls underneath while it is on.
local function generatorRows(label)
  local rows = { toggleRow("generate", label) }
  if form.generate then
    table.insert(rows, ui.row({ gap = space.sm, align = "center" }, {
      ui.label({ text = tr("form.length", { count = form.length }), width = 110 }),
      ui.slider({
        key = formKey("length"),
        min = 8,
        max = 64,
        step = 1,
        value = form.length,
        controlSize = "sm",
        flexGrow = 1,
        onChange = function(value)
          form.length = math.clamp(math.floor((tonumber(value) or form.length) + 0.5), 8, 64)
          render()
        end,
      }),
    }))
    table.insert(rows, ui.row({ gap = space.lg, align = "center" }, {
      toggleRow("digits", tr("form.digits")),
      toggleRow("symbols", tr("form.symbols")),
    }))
  end
  return ui.column({ gap = space.sm }, rows)
end

local function formFooter(saveLabel, extraButtons)
  local buttons = {
    ui.button({
      text = if pendingStamp ~= nil then tr("form.saving") else saveLabel,
      glyph = "device-floppy",
      variant = "primary",
      enabled = pendingStamp == nil,
      onClick = "onSave",
    }),
    ui.button({ text = tr("form.cancel"), variant = "ghost", enabled = pendingStamp == nil, onClick = "onCancel" }),
    ui.spacer({ flexGrow = 1 }),
  }
  if extraButtons ~= nil then
    for _, button in extraButtons do
      table.insert(buttons, button)
    end
  end
  local rows = {}
  if form.error ~= "" then
    table.insert(rows, note(form.error, "error"))
  end
  table.insert(rows, ui.row({ gap = space.sm, align = "center" }, buttons))
  return ui.column({ gap = space.sm }, rows)
end

local function fieldEditor(field)
  local id = tostring(field.id)
  local label = fieldLabel(field)
  if form.removed[id] then
    return ui.row({ key = formKey("gone:" .. id), gap = space.sm, align = "center" }, {
      ui.label({ text = tr("form.removed", { label = label }), color = "on_surface_variant", flexGrow = 1, maxLines = 1 }),
      ui.button({
        glyph = "arrow-back-up",
        variant = "ghost",
        controlSize = "sm",
        tooltip = tr("form.undo"),
        onClick = function()
          form.removed[id] = nil
          render()
        end,
      }),
    })
  end

  local line = {}
  if editable(field) then
    table.insert(line, ui.input({
      key = formKey("field:" .. id),
      flexGrow = 1,
      value = common.str(field.value),
      onChange = function(value)
        form.values[id] = common.str(value)
        form.touched[id] = true
      end,
    }))
  else
    -- Shown so the item reads complete, but not changed from here.
    local why = if not addressable(field)
      then tr("form.ambiguous")
      elseif field.purpose == "PASSWORD" then tr("form.password_only_generated")
      else tr("form.app_only")
    table.insert(line, ui.label({ text = why, color = "on_surface_variant", flexGrow = 1, maxLines = 2 }))
  end
  -- op can empty a built-in field but not delete it.
  if common.str(field.purpose) == "" and addressable(field) then
    table.insert(line, ui.button({
      glyph = "trash",
      variant = "ghost",
      controlSize = "sm",
      tooltip = tr("form.remove"),
      onClick = function()
        form.removed[id] = true
        render()
      end,
    }))
  end
  local rows = { caption(label), ui.row({ gap = space.sm, align = "center" }, line) }
  if field.purpose == "PASSWORD" then
    table.insert(rows, generatorRows(tr("form.generate_new")))
  end
  return ui.column({ key = formKey("row:" .. id), gap = space.xs }, rows)
end

local function typeLabels()
  local labels = {}
  for _, kind in FIELD_TYPES do
    table.insert(labels, tr("form.type." .. kind))
  end
  return labels
end

local function addFieldRows()
  local rows = { caption(tr("form.add_field")) }
  for index, added in form.adds do
    table.insert(rows, ui.row({ key = formKey("added:" .. tostring(index)), gap = space.sm, align = "center" }, {
      ui.label({ text = added.label, fontWeight = "medium", maxLines = 1 }),
      ui.label({
        text = tr("form.type." .. added.type),
        color = "on_surface_variant",
        fontSize = font.caption,
        flexGrow = 1,
        maxLines = 1,
      }),
      ui.button({
        glyph = "trash",
        variant = "ghost",
        controlSize = "sm",
        tooltip = tr("form.remove"),
        onClick = function()
          table.remove(form.adds, index)
          render()
        end,
      }),
    }))
  end
  -- A fresh key after each Add empties the two inputs.
  local serial = tostring(form.addSerial)
  table.insert(rows, ui.row({ gap = space.sm, align = "center" }, {
    ui.input({
      key = formKey("newLabel:" .. serial),
      value = "",
      placeholder = tr("form.new_label"),
      width = 120,
      onChange = function(value)
        form.newLabel = common.str(value)
      end,
    }),
    ui.select({
      key = formKey("newType"),
      options = typeLabels(),
      selectedIndex = form.newType - 1,
      width = 110,
      onChange = function(index)
        form.newType = (tonumber(index) or 0) + 1
        render()
      end,
    }),
    ui.input({
      key = formKey("newValue:" .. serial),
      value = "",
      placeholder = tr("form.new_value"),
      flexGrow = 1,
      onChange = function(value)
        form.newValue = common.str(value)
      end,
      onSubmit = "onAddField",
    }),
    ui.button({ glyph = "plus", controlSize = "sm", tooltip = tr("form.add"), onClick = "onAddField" }),
  }))
  return ui.column({ gap = space.sm }, rows)
end

local function editView()
  local body = {
    formInput("title", tr("form.title"), ""),
    formInput("url", tr("form.website"), "https://"),
    formInput("tags", tr("form.tags"), tr("form.tags_placeholder")),
    toggleRow("favorite", tr("form.favorite")),
    ui.separator({ spacing = space.xs }),
  }
  for _, field in detail.fields do
    if type(field) == "table" then
      table.insert(body, fieldEditor(field))
    end
  end
  table.insert(body, ui.separator({ spacing = space.xs }))
  table.insert(body, addFieldRows())
  table.insert(body, note(tr("form.secret_note")))

  return ui.column({ gap = space.sm, align = "stretch", flexGrow = 1 }, {
    ui.row({ gap = space.sm, align = "center" }, {
      ui.glyph({ name = "pencil", size = common.glyphSize, color = "primary" }),
      ui.label({ text = tr("form.editing", { title = common.str(detail.title) }), fontWeight = "bold", flexGrow = 1, maxLines = 1 }),
    }),
    ui.scroll({ gap = space.md, flexGrow = 1 }, body),
    formFooter(tr("form.save"), {
      ui.button({
        text = if form.confirmArchive then tr("form.archive_confirm") else tr("form.archive"),
        glyph = "archive",
        variant = if form.confirmArchive then "destructive" else "outline",
        enabled = pendingStamp == nil,
        onClick = "onArchive",
      }),
    }),
  })
end

local function newView()
  local category = CATEGORIES[form.category] or "Login"
  local categoryLabels = {}
  for _, name in CATEGORIES do
    table.insert(categoryLabels, tr("form.category." .. name))
  end
  local pickers = {
    ui.select({
      key = formKey("category"),
      options = categoryLabels,
      selectedIndex = form.category - 1,
      flexGrow = 1,
      onChange = function(index)
        form.category = (tonumber(index) or 0) + 1
        render()
      end,
    }),
  }
  if #vaults > 0 then
    local names = {}
    for _, vault in vaults do
      table.insert(names, common.str(vault.name))
    end
    table.insert(pickers, ui.select({
      key = formKey("vault"),
      options = names,
      selectedIndex = form.vault - 1,
      flexGrow = 1,
      onChange = function(index)
        form.vault = (tonumber(index) or 0) + 1
        render()
      end,
    }))
  end

  local body = {
    ui.row({ gap = space.sm, align = "center" }, pickers),
    formInput("title", tr("form.title"), tr("form.title_placeholder"), { focus = true }),
  }
  if category == "Login" then
    table.insert(body, formInput("username", tr("form.username"), ""))
    table.insert(body, formInput("url", tr("form.website"), "https://"))
  end
  if category ~= "Secure Note" then
    table.insert(body, generatorRows(tr("form.generate")))
    if not form.generate then
      table.insert(body, formInput("password", tr("form.password"), ""))
    end
  end
  table.insert(body, formInput("notes", tr("form.notes"), "", { multiline = true, height = 80 }))
  table.insert(body, formInput("tags", tr("form.tags"), tr("form.tags_placeholder")))
  table.insert(body, toggleRow("favorite", tr("form.favorite")))
  if category ~= "Secure Note" then
    table.insert(body, note(tr("form.copy_note")))
  end

  return ui.column({ gap = space.sm, align = "stretch", flexGrow = 1 }, {
    ui.row({ gap = space.sm, align = "center" }, {
      ui.glyph({ name = "circle-plus", size = common.glyphSize, color = "primary" }),
      ui.label({ text = tr("form.new_item"), fontWeight = "bold", flexGrow = 1 }),
    }),
    ui.scroll({ gap = space.md, flexGrow = 1 }, body),
    formFooter(tr("form.create"), nil),
  })
end

-- ── Rendering and callbacks ──────────────────────────────────────────────────

render = function()
  if not open then
    return
  end
  if status.state ~= "ready" then
    setTicking(false)
    panel.render(lockedView())
  elseif view == "edit" and form ~= nil and detail ~= nil then
    setTicking(false)
    panel.render(editView())
  elseif view == "new" and form ~= nil then
    setTicking(false)
    panel.render(newView())
  elseif view == "detail" and detail ~= nil then
    setTicking(hasOtp())
    panel.render(detailView())
  else
    setTicking(false)
    panel.render(listView())
  end
end

-- Second ticks, while a one-time code is on screen.
function update()
  if not open or view ~= "detail" or detail == nil or not hasOtp() then
    return
  end
  local fetched = if type(detail.fetchedMs) == "number" then detail.fetchedMs else 0
  local stale = false
  for _, field in detail.fields do
    if type(field) == "table" and field.type == "OTP" then
      local period = if type(field.period) == "number" and field.period > 0 then field.period else 30
      if math.floor(fetched / 1000 / period) ~= common.otpWindow(period) then
        stale = true
      end
    end
  end
  local now = noctalia.nowMs()
  if stale and now - otpAsked > OTP_RETRY_MS then
    otpAsked = now
    common.send({ action = "fields", id = detail.id, title = detail.title, quiet = true })
  end
  render()
end

function onSearchChange(value)
  query = common.str(value)
  render()
end

function onSearchSubmit()
  local found = common.search(items, query, 1)
  if #found > 0 then
    activate(found[1].item)
  end
end

function onRefresh()
  common.send({ action = "refresh" })
end

function onLock()
  common.send({ action = "lock" })
  panel.close()
end

function onNew()
  newForm(common.trim(query))
end

function onBack()
  backToList()
end

function onEdit()
  editForm()
end

function onToggleFavorite()
  toggleFavorite()
end

function onSave()
  if form == nil then
    return
  end
  if form.mode == "new" then
    saveNew()
  else
    saveEdit()
  end
end

function onCancel()
  if form ~= nil and form.mode == "edit" and detail ~= nil then
    form = nil
    view = "detail"
    render()
  else
    backToList()
  end
end

function onArchive()
  if form == nil or detail == nil or pendingStamp ~= nil then
    return
  end
  if not form.confirmArchive then
    form.confirmArchive = true
    render()
    return
  end
  submit({ action = "archive", id = detail.id })
end

function onAddField()
  if form == nil or form.mode ~= "edit" or detail == nil then
    return
  end
  local label = common.trim(form.newLabel)
  if label == "" or form.newValue == "" then
    form.error = tr("errors.field_incomplete")
    render()
    return
  end
  -- To op, an assignment to a name that exists edits that field.
  local taken = string.find(label, "[", 1, true) ~= nil or string.find(label, "]", 1, true) ~= nil
  for _, field in detail.fields do
    if type(field) == "table" and plainName(field.label) == plainName(label) then
      taken = true
    end
  end
  for _, added in form.adds do
    if plainName(added.label) == plainName(label) then
      taken = true
    end
  end
  if taken then
    form.error = tr("errors.label_taken")
    render()
    return
  end
  table.insert(form.adds, { label = label, type = FIELD_TYPES[form.newType] or "text", value = form.newValue })
  form.newLabel = ""
  form.newValue = ""
  form.addSerial += 1
  form.error = ""
  render()
end

function onUnlockClicked()
  -- The unlock panel replaces this one and asks the service to come back
  -- here once the vault is open.
  noctalia.state.set("unlock_then", "vault")
  noctalia.state.set("unlock_opener", nil)
  noctalia.togglePanel(common.UNLOCK_PANEL)
end

function onClosePanel()
  panel.close()
end

function onOpen(_context)
  open = true
  view = "list"
  detail = nil
  form = nil
  pendingStamp = nil
  query = ""
  searchKey += 1
  status = common.status(noctalia.state.get("status"))
  local published = noctalia.state.get("items")
  items = if type(published) == "table" then published else {}
  local knownVaults = noctalia.state.get("vaults")
  vaults = if type(knownVaults) == "table" then knownVaults else {}
  -- The launcher and the service leave a view to start in here.
  local wanted = noctalia.state.get("open_view")
  noctalia.state.set("open_view", nil)
  if status.state == "ready" and type(wanted) == "table" then
    if wanted.view == "new" then
      newForm(wanted.title)
      return
    elseif wanted.view == "detail" and type(wanted.id) == "string" then
      openDetail(wanted)
      return
    end
  end
  render()
end

function onClose()
  open = false
  view = "list"
  detail = nil
  form = nil
  pendingStamp = nil
  query = ""
  ticking = false
  -- Takes the one-time codes out of the shared state.
  noctalia.state.set("detail", nil)
end

noctalia.state.watch("status", function(value)
  status = common.status(value)
  if status.state ~= "ready" then
    view = "list"
    detail = nil
    form = nil
    pendingStamp = nil
  end
  render()
end)

noctalia.state.watch("items", function(value)
  items = if type(value) == "table" then value else {}
  -- Typing into a form re-renders nothing, so a list refresh should not
  -- either: it would only cost a layout pass.
  if view == "list" or view == "detail" then
    render()
  end
end)

noctalia.state.watch("vaults", function(value)
  vaults = if type(value) == "table" then value else {}
  if view == "new" then
    render()
  end
end)

noctalia.state.watch("detail", function(value)
  if detail == nil or type(value) ~= "table" or value.id ~= detail.id then
    return
  end
  detail = value
  if type(detail.fields) ~= "table" then
    detail.fields = {}
  end
  detail.loading = value.loading == true
  detail.error = common.str(value.error)
  if view == "detail" then
    render()
  end
end)

noctalia.state.watch("result", function(value)
  if type(value) ~= "table" or pendingStamp == nil or value.stamp ~= pendingStamp then
    return
  end
  pendingStamp = nil
  if value.ok ~= true then
    if form ~= nil then
      form.error = common.str(value.error, tr("errors.unknown"))
      form.confirmArchive = false
    end
    render()
    return
  end
  if value.action == "create" then
    local id = common.str(value.id)
    local title = if form ~= nil then form.title else ""
    form = nil
    if id ~= "" then
      openDetail({ id = id, title = title })
    else
      backToList()
    end
  elseif value.action == "archive" then
    backToList()
  else
    -- Edited: the service has already asked op for the item again.
    form = nil
    view = "detail"
    render()
  end
end)

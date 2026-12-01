--!nonstrict
-- 1Password service: the only entry that runs op.
--
-- Publishes
--   status  { state, account, error, count, openVault, opener }
--           openVault is set on the one publish that follows an unlock which
--           asked for the vault. opener names the bar widget that will open
--           it, so the panel lands above that widget; when it is empty the
--           service opens the vault itself.
--           state is starting | missing | no_account | locked | unlocking |
--           loading | ready
--   items   array of { id, title, category, vault, sub, url, favorite, icon }
--   vaults  array of { id, name }
--   detail  the item the vault panel is showing, as op.sh `fields` prints it,
--           plus { loading, error }
--   result  { stamp, action, ok, error, id } after an edit, create or archive
-- and consumes `command`, which the other entries set through common.send.
--
-- No stored secret is ever held here. The account password and the details
-- of a new item pass through once, on their way to a file op.sh
-- reads and deletes. Passwords are copied inside op.sh. The one exception is
-- by design: current one-time codes are published in `detail` so the panel
-- can show them.

local common = require("./lib/common.luau")
local icons = require("./lib/icons.luau")

local tr = common.tr

noctalia.setUpdateInterval(15000)

local status = {
  state = "starting",
  account = "",
  error = "",
  count = 0,
  openVault = false,
  opener = "",
}

local items = {} -- as last published
local busy = false -- a sign-in is running
local loading = false -- an item list is running
local reloadWanted = false -- another list was asked for meanwhile
local mutating = false -- an edit, create or archive is running
local lastActivity = 0
local pendingOpenVault = false
local pendingOpener = ""
local fileCounter = 0

local function cfg(key)
  return noctalia.getConfig(key)
end

local function cfgString(key, fallback)
  local value = common.trim(cfg(key))
  if value == "" then
    return fallback
  end
  return value
end

local function opPath()
  return cfgString("op_path", "op")
end

local function account()
  return cfgString("account", "")
end

-- Private, on tmpfs and gone at logout. The data directory is the fallback
-- for a session without XDG_RUNTIME_DIR.
local function runDir()
  local base = noctalia.getenv("XDG_RUNTIME_DIR")
  if type(base) == "string" and base ~= "" then
    return base .. "/noctalia-onepassword"
  end
  local dir = noctalia.pluginDataDir()
  return (if type(dir) == "string" then dir else "/tmp") .. "/run"
end

local function sessionFile()
  return runDir() .. "/session"
end

local function helperArgv(cmd, args)
  local argv = { "sh", common.str(noctalia.pluginDir(), ".") .. "/op.sh", opPath(), runDir(), account(), cmd }
  if args ~= nil then
    for _, arg in args do
      table.insert(argv, arg)
    end
  end
  return argv
end

local function helper(cmd, args, onDone, timeoutMs)
  local started = noctalia.runAsync(helperArgv(cmd, args), function(result)
    if type(result) ~= "table" then
      result = { exitCode = -1, stdout = "", stderr = "", timedOut = false }
    end
    -- 3 is "that field is empty". Anything else is worth a line in the log;
    -- op.sh keeps secrets out of what it prints.
    if result.exitCode ~= 0 and result.exitCode ~= 3 then
      local said = string.sub(common.trim(result.stderr), 1, 400)
      noctalia.log(`onepassword: op.sh {cmd} exited {result.exitCode}{if result.timedOut then " (timed out)" else ""}: {said}`)
    end
    onDone(result)
  end, timeoutMs or 20000)
  if not started then
    onDone({ exitCode = -1, stdout = "", stderr = tr("errors.not_started"), timedOut = false })
  end
end

-- Writes a file only this user can read into the run directory and returns
-- its path. op.sh deletes it.
local function writePrivate(prefix, content)
  local dir = runDir()
  noctalia.mkdirAll(dir)
  fileCounter += 1
  local path = `{dir}/{prefix}-{noctalia.nowMs()}-{fileCounter}`
  local ok, err = noctalia.writeFile(path, content)
  if not ok then
    return nil, common.str(err, tr("errors.unknown"))
  end
  return path, nil
end

local function removeIfLeft(path)
  if noctalia.fileExists(path) then
    noctalia.removeFile(path)
  end
end

local function publish()
  noctalia.state.set("status", {
    state = status.state,
    account = status.account,
    error = status.error,
    count = status.count,
    openVault = status.openVault,
    opener = status.opener,
  })
end

local function setState(state, err)
  status.state = state
  status.error = common.str(err)
  publish()
end

local function touch()
  lastActivity = noctalia.nowMs()
end

-- op prefixes its messages with "[ERROR] 2026/01/31 12:00:00 ".
local function errorText(result)
  if result.timedOut then
    return tr("errors.timeout")
  end
  local last = ""
  for line in string.gmatch(common.str(result.stderr), "[^\r\n]+") do
    local tool = string.match(line, "^missing: (.+)$")
    if tool ~= nil then
      return tr("errors.missing_tool", { tool = tool })
    end
    local message = string.match(line, "^%[ERROR%] %S+ %S+ (.+)$")
    if message ~= nil then
      last = message
    elseif last == "" and common.trim(line) ~= "" then
      last = common.trim(line)
    end
  end
  if last == "" then
    return tr("errors.unknown")
  end
  return last
end

local function mentions(result, needles)
  local text = string.lower(common.str(result.stderr))
  for _, needle in needles do
    if string.find(text, needle, 1, true) ~= nil then
      return true
    end
  end
  return false
end

local function signedOut(result)
  return mentions(result, {
    "not currently signed in",
    "not signed in",
    "session expired",
    "invalid session token",
    "authentication required",
  })
end

local function iconsWanted()
  return cfg("icons") ~= false and noctalia.getSetting("shell.offline_mode") ~= true
end

local function publishItems()
  icons.apply(items, iconsWanted())
  if cfg("icons") == false then
    for _, item in items do
      item.icon = nil
    end
  end
  noctalia.state.set("items", items)
end

icons.onProgress(function()
  if status.state == "ready" then
    publishItems()
  end
end)

local function clearItems()
  items = {}
  status.count = 0
  icons.cancel()
  noctalia.state.set("items", {})
  noctalia.state.set("vaults", {})
  noctalia.state.set("detail", nil)
end

local function forgetSession()
  -- Ends the session at 1Password when there is one, then deletes the token.
  helper("signout", nil, function() end, 10000)
end

local function expire()
  pendingOpenVault = false
  status.openVault = false
  status.opener = ""
  clearItems()
  forgetSession()
  setState("locked", tr("errors.session_expired"))
end

local function lock(reason)
  if status.state == "missing" or status.state == "no_account" or status.state == "starting" then
    return
  end
  pendingOpenVault = false
  status.openVault = false
  status.opener = ""
  clearItems()
  forgetSession()
  setState("locked", reason)
end

local function loadVaults()
  helper("vaults", nil, function(result)
    if result.exitCode ~= 0 then
      return
    end
    local vaults = noctalia.json.decode(result.stdout)
    if type(vaults) == "table" and status.state == "ready" then
      noctalia.state.set("vaults", vaults)
    end
  end, 30000)
end

local function loadItems()
  if loading then
    reloadWanted = true
    return
  end
  loading = true
  local wasReady = status.state == "ready"
  if not wasReady then
    setState("loading")
  end
  helper("list", nil, function(result)
    loading = false
    local again = reloadWanted
    reloadWanted = false

    local listed = nil
    local failure = nil
    if result.exitCode ~= 0 then
      if signedOut(result) then
        expire()
        return
      end
      failure = errorText(result)
    elseif result.stdoutTruncated then
      failure = tr("errors.bad_list")
    else
      listed = noctalia.json.decode(result.stdout)
      if type(listed) ~= "table" then
        failure = tr("errors.bad_list")
      end
    end

    if failure ~= nil then
      pendingOpenVault = false
      status.openVault = false
      status.opener = ""
      if wasReady then
        noctalia.notifyError(tr("title"), failure)
        setState("ready")
      else
        clearItems()
        setState("locked", failure)
      end
      return
    end

    table.sort(listed, function(a, b)
      if (a.favorite == true) ~= (b.favorite == true) then
        return a.favorite == true
      end
      return string.lower(tostring(a.title)) < string.lower(tostring(b.title))
    end)
    items = listed
    status.count = #items
    publishItems()
    touch()
    status.openVault = pendingOpenVault
    status.opener = if pendingOpenVault then pendingOpener else ""
    setState("ready")
    if pendingOpenVault then
      -- A panel toggled from here has no anchor and opens at the default
      -- position. The bar widget that started the unlock toggles it instead,
      -- on the publish above, so the vault opens where the prompt was.
      if pendingOpener == "" then
        noctalia.togglePanel(common.VAULT_PANEL)
      end
      pendingOpenVault = false
      status.openVault = false
      status.opener = ""
    end
    if not wasReady then
      loadVaults()
    end
    if again then
      loadItems()
    end
  end, 45000)
end

local function accountLabel(entry)
  if type(entry) ~= "table" then
    return ""
  end
  local email = common.str(entry.email)
  if email ~= "" then
    return email
  end
  return common.str(entry.url)
end

local function pickAccount(accounts)
  local wanted = account()
  if wanted == "" then
    return accounts[1]
  end
  for _, entry in accounts do
    if type(entry) == "table" then
      for _, key in { "shorthand", "url", "email", "user_uuid", "account_uuid" } do
        if entry[key] == wanted then
          return entry
        end
      end
    end
  end
  return nil
end

-- Finds op and its accounts, then either resumes a session a reload left
-- behind or waits for the password.
local function probe()
  local path = opPath()
  local found = if string.find(path, "/", 1, true) ~= nil then noctalia.fileExists(path) else noctalia.commandExists(path)
  if not found then
    clearItems()
    status.account = ""
    setState("missing", tr("errors.op_missing", { path = path }))
    return
  end
  helper("accounts", nil, function(result)
    local accounts = if result.exitCode == 0 then noctalia.json.decode(result.stdout) else nil
    if type(accounts) ~= "table" then
      clearItems()
      status.account = ""
      setState("no_account", errorText(result))
      return
    end
    if #accounts == 0 then
      clearItems()
      status.account = ""
      setState("no_account")
      return
    end
    local chosen = pickAccount(accounts)
    status.account = accountLabel(chosen)
    local hint = ""
    if chosen == nil then
      hint = tr("errors.account_not_found", { account = account() })
    elseif #accounts > 1 and account() == "" then
      hint = tr("errors.choose_account")
    end
    if noctalia.fileExists(sessionFile()) then
      loadItems()
    else
      clearItems()
      setState("locked", hint)
    end
  end, 15000)
end

local function unlock(password, openVault, opener)
  if busy then
    return
  end
  if type(password) ~= "string" or password == "" then
    setState("locked", tr("errors.password_required"))
    return
  end
  local pwFile, err = writePrivate("pw", password .. "\n")
  if pwFile == nil then
    setState("locked", err)
    return
  end
  busy = true
  setState("unlocking")
  helper("signin", { pwFile }, function(result)
    busy = false
    removeIfLeft(pwFile)
    if result.exitCode ~= 0 then
      local message = errorText(result)
      -- op answers a refused sign-in, a wrong password included, with the
      -- same "You are not currently signed in" it uses everywhere else.
      if mentions(result, { "unauthorized", "401", "authentication", "not currently signed in" }) then
        message = tr("errors.wrong_password")
      end
      setState("locked", message)
      return
    end
    pendingOpenVault = openVault == true
    pendingOpener = common.str(opener)
    loadItems()
  end, 45000)
end

local COPIED = {
  password = "copied.password",
  username = "copied.username",
  otp = "copied.otp",
  url = "copied.url",
}

local function copy(id, what, message)
  if type(id) ~= "string" or id == "" or type(what) ~= "string" then
    return
  end
  if status.state ~= "ready" then
    return
  end
  local clear = cfg("clear_clipboard_seconds")
  if type(clear) ~= "number" or clear < 0 then
    clear = 0
  end
  touch()
  helper("copy", { id, what, tostring(math.floor(clear)) }, function(result)
    if result.exitCode == 0 then
      if message ~= nil or cfg("notify_on_copy") ~= false then
        noctalia.notify(tr("title"), message or tr(COPIED[what] or "copied.field"))
      end
    elseif result.exitCode == 3 then
      noctalia.notifyError(tr("title"), tr("errors.empty_field"))
    elseif signedOut(result) then
      expire()
      noctalia.notifyError(tr("title"), tr("errors.session_expired"))
    else
      noctalia.notifyError(tr("title"), errorText(result))
    end
  end, 30000)
end

-- `quiet` refreshes what the panel already shows, for a new one-time code or
-- after a save, without flashing "Loading…".
local function showFields(id, title, quiet)
  if type(id) ~= "string" or id == "" or status.state ~= "ready" then
    return
  end
  local name = common.str(title)
  if not quiet then
    noctalia.state.set("detail", { id = id, title = name, loading = true, error = "", fields = {} })
  end
  touch()
  helper("fields", { id }, function(result)
    if result.exitCode ~= 0 then
      if signedOut(result) then
        expire()
        return
      end
      if not quiet then
        noctalia.state.set("detail", { id = id, title = name, loading = false, error = errorText(result), fields = {} })
      end
      return
    end
    local item = noctalia.json.decode(result.stdout)
    if type(item) ~= "table" or type(item.fields) ~= "table" then
      if not quiet then
        noctalia.state.set("detail", { id = id, title = name, loading = false, error = tr("errors.unknown"), fields = {} })
      end
      return
    end
    local current = noctalia.state.get("detail")
    if type(current) ~= "table" or current.id ~= id then
      -- The panel moved on while op was working.
      return
    end
    item.loading = false
    item.error = ""
    item.fetchedMs = noctalia.nowMs()
    noctalia.state.set("detail", item)
  end, 30000)
end

local function report(cmd, ok, err, id)
  noctalia.state.set("result", {
    stamp = cmd.stamp,
    action = cmd.action,
    ok = ok,
    error = common.str(err),
    id = common.str(id, common.str(cmd.id)),
  })
end

-- Runs one op.sh command that changes the vault, then reloads the list and
-- tells the panel how it went.
local function mutate(cmd, helperCmd, args, onSuccess)
  if status.state ~= "ready" then
    report(cmd, false, tr("errors.session_expired"))
    return
  end
  if mutating then
    report(cmd, false, tr("errors.busy"))
    return
  end
  mutating = true
  touch()
  helper(helperCmd, args, function(result)
    mutating = false
    if result.exitCode ~= 0 then
      if signedOut(result) then
        expire()
        report(cmd, false, tr("errors.session_expired"))
      else
        report(cmd, false, errorText(result))
      end
      return
    end
    local id = onSuccess(result)
    loadItems()
    report(cmd, true, "", id)
  end, 60000)
end

-- Field types op accepts in an assignment for a new field. Passwords and
-- one-time passwords are left out on purpose: an assignment is a command
-- line argument, and a secret must never be one.
local ADD_TYPES = { text = true, url = true, email = true }

-- { section, label } of an existing field, as op.sh addresses it.
local function fieldName(entry)
  if type(entry) ~= "table" or common.str(entry.label) == "" then
    return nil
  end
  return { section = common.str(entry.section), label = entry.label }
end

local function edit(cmd)
  local id = cmd.id
  local raw = cmd.spec
  if type(id) ~= "string" or id == "" or type(raw) ~= "table" then
    report(cmd, false, tr("errors.unknown"))
    return
  end
  -- Rebuilt key by key, so only what op.sh expects reaches the file.
  -- Lists are left out when empty: an empty table would be written as {}.
  local spec = {}
  local set = {}
  local add = {}
  local remove = {}
  if type(raw.title) == "string" and common.trim(raw.title) ~= "" then
    spec.title = common.trim(raw.title)
  end
  if type(raw.favorite) == "boolean" then
    spec.favorite = raw.favorite
  end
  if type(raw.tags) == "string" then
    spec.tags = raw.tags
  end
  if type(raw.url) == "string" then
    spec.url = common.trim(raw.url)
  end
  if type(raw.generate) == "string" and raw.generate ~= "" then
    spec.generate = raw.generate
  end
  if type(raw.set) == "table" then
    for _, entry in raw.set do
      local name = fieldName(entry)
      if name ~= nil and type(entry.value) == "string" then
        name.value = entry.value
        table.insert(set, name)
      end
    end
  end
  if type(raw.remove) == "table" then
    for _, entry in raw.remove do
      local name = fieldName(entry)
      if name ~= nil then
        table.insert(remove, name)
      end
    end
  end
  if type(raw.add) == "table" then
    for _, entry in raw.add do
      if type(entry) == "table" and type(entry.value) == "string" and common.trim(entry.label) ~= "" then
        table.insert(add, {
          label = common.trim(entry.label),
          type = if ADD_TYPES[entry.type] then entry.type else "text",
          value = entry.value,
        })
      end
    end
  end
  if #set > 0 then
    spec.set = set
  end
  if #add > 0 then
    spec.add = add
  end
  if #remove > 0 then
    spec.remove = remove
  end
  if next(spec) == nil then
    -- Nothing changed; say so instead of running op for nothing.
    report(cmd, true, "", id)
    return
  end
  local encoded = noctalia.json.encode(spec)
  if type(encoded) ~= "string" then
    report(cmd, false, tr("errors.unknown"))
    return
  end
  local specFile, err = writePrivate("edit", encoded)
  if specFile == nil then
    report(cmd, false, err)
    return
  end
  mutate(cmd, "edit", { id, specFile }, function()
    removeIfLeft(specFile)
    if spec.generate ~= nil then
      copy(id, "password", tr("saved.generated"))
    else
      noctalia.notify(tr("title"), tr("saved.edited"))
    end
    showFields(id, spec.title or cmd.title, true)
    return id
  end)
end

local CATEGORIES = { Login = true, Password = true, ["Secure Note"] = true }

local function create(cmd)
  local raw = cmd.spec
  if type(raw) ~= "table" or common.trim(raw.title) == "" then
    report(cmd, false, tr("errors.title_required"))
    return
  end
  local category = if CATEGORIES[raw.category] then raw.category else "Login"
  local spec = {
    category = category,
    title = common.trim(raw.title),
    vault = common.str(raw.vault),
    notes = common.str(raw.notes),
    favorite = raw.favorite == true,
    tags = common.str(raw.tags),
  }
  local hasPassword = false
  if category == "Login" then
    spec.username = common.str(raw.username)
    spec.url = common.trim(raw.url)
  end
  if category ~= "Secure Note" then
    if type(raw.generate) == "string" and raw.generate ~= "" then
      spec.generate = raw.generate
      hasPassword = true
    elseif common.str(raw.password) ~= "" then
      spec.password = raw.password
      hasPassword = true
    end
  end
  local encoded = noctalia.json.encode(spec)
  if type(encoded) ~= "string" then
    report(cmd, false, tr("errors.unknown"))
    return
  end
  local specFile, err = writePrivate("new", encoded)
  if specFile == nil then
    report(cmd, false, err)
    return
  end
  mutate(cmd, "create", { specFile }, function(result)
    removeIfLeft(specFile)
    local made = noctalia.json.decode(result.stdout)
    local id = if type(made) == "table" then common.str(made.id) else ""
    if id ~= "" and hasPassword then
      -- Ready to paste into the sign-up form the item was made for.
      copy(id, "password", tr("saved.created_copied"))
    else
      noctalia.notify(tr("title"), tr("saved.created"))
    end
    return id
  end)
end

local function archive(cmd)
  local id = cmd.id
  if type(id) ~= "string" or id == "" then
    report(cmd, false, tr("errors.unknown"))
    return
  end
  mutate(cmd, "archive", { id }, function()
    noctalia.state.set("detail", nil)
    noctalia.notify(tr("title"), tr("saved.archived"))
    return id
  end)
end

local function setup()
  -- Adding an account asks for the sign-in address, email, Secret Key and
  -- password, so it happens in a terminal, once.
  noctalia.runInTerminal(
    opPath() .. " account add; echo; echo 'Done. Close this window, then unlock 1Password from the bar or with /op.'; read -r _"
  )
end

local function refresh()
  if status.state == "ready" then
    loadItems()
  elseif status.state ~= "unlocking" and status.state ~= "loading" then
    probe()
  end
end

local function handle(cmd)
  local action = cmd.action
  if action == "unlock" then
    unlock(cmd.password, cmd.openVault, cmd.opener)
  elseif action == "lock" then
    lock("")
  elseif action == "refresh" then
    refresh()
  elseif action == "copy" then
    copy(cmd.id, cmd.what)
  elseif action == "fields" then
    showFields(cmd.id, cmd.title, cmd.quiet == true)
  elseif action == "edit" then
    edit(cmd)
  elseif action == "create" then
    create(cmd)
  elseif action == "archive" then
    archive(cmd)
  elseif action == "setup" then
    setup()
  end
end

noctalia.state.watch("command", function(cmd)
  if type(cmd) ~= "table" then
    return
  end
  -- Drop it straight away: it can carry the account password or new values.
  noctalia.state.set("command", nil)
  handle(cmd)
end)

function update()
  if status.state ~= "ready" then
    return
  end
  local minutes = cfg("auto_lock_minutes")
  if type(minutes) == "number" and minutes > 0 and noctalia.nowMs() - lastActivity > minutes * 60000 then
    lock(tr("status.auto_locked"))
  end
end

function onSuspend()
  lock("")
end

function onResume()
  lock("")
end

function onConfigChanged()
  if status.state == "ready" then
    -- The icons setting or offline mode may have changed.
    publishItems()
  end
  refresh()
end

-- noctalia msg plugin elliotgsy/onepassword:service all <event>
function onIpc(event, _payload)
  if event == "lock" then
    lock("")
  elseif event == "refresh" then
    refresh()
  elseif event == "unlock" then
    noctalia.togglePanel(common.UNLOCK_PANEL)
  elseif event == "vault" then
    noctalia.togglePanel(common.VAULT_PANEL)
  elseif event == "new" then
    noctalia.state.set("open_view", { view = "new" })
    noctalia.togglePanel(common.VAULT_PANEL)
  end
end

function onExit(_signal, reason)
  -- A reload keeps the session so editing a setting does not lock the vault.
  -- Anything else signs out; detached, because this runtime is going away.
  if reason ~= "reload" then
    noctalia.runAsync(helperArgv("signout", nil))
  end
end

publish()
probe()

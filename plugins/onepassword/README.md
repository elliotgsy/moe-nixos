# 1Password

1Password in the Noctalia launcher (`/op`) and a panel: search, copy
passwords, usernames and one-time codes, watch one-time codes count down,
create and edit items, and generate passwords with 1Password's own generator.
Everything goes through the 1Password CLI, `op`; the desktop app is not
needed.

| Field | Value |
| --- | --- |
| ID | `elliotgsy/onepassword` |
| Entries | Service `service`; launcher provider `finder` (`/op`); panels `unlock` and `vault`; bar widget `status` |

## Requirements

On `PATH` of the Noctalia process:

- `op`, the 1Password CLI
- `jq`
- `wl-copy` and `wl-paste` from wl-clipboard
- `script` from util-linux: `op` only takes a password from a terminal, so
  sign-in runs it inside a pseudo-terminal
- `xdg-open`, for the button that opens an item's website

## First use

`op` has to know your account before the plugin can sign in. Add it once, in a
terminal, with your sign-in address, email, Secret Key and password:

```sh
op account add
```

The unlock panel offers the same command behind **Add account** while `op` has
no account. After that, unlock from the bar widget, the unlock panel or the
**Unlock 1Password** row of `/op`.

## Usage

### Launcher

`/op` lists items, favourites first and marked with a star, each with its
site icon. Typing filters. Enter runs the default action (copy the password,
unless changed in the plugin settings). The list also has rows for **New
item**, the vault panel, reloading and locking; a search that finds nothing
offers to create an item by that name.

### Vault panel

`noctalia msg panel-toggle elliotgsy/onepassword:vault`

- **List**: search, click an item for the default action, or use the buttons
  on its row to copy the username, copy the password or open the item.
- **Item**: every filled-in field; a click copies it. One-time passwords are
  shown as digits with a ring and the seconds left, and refresh themselves.
  The star toggles the favourite, the arrow button opens the website.
- **Edit**: title, website, tags, favourite and every plain-text field.
  Custom fields can be removed and new ones added (text, address, email).
  Secrets are not typed here: **Replace with a generated password** has
  1Password generate one of the chosen length and character types, which is
  copied when the item is saved; other concealed fields, one-time password
  secrets and notes are changed in a 1Password app. **Archive** moves the
  item to the Archive.
- **New**: a Login, Password or Secure Note in the vault of your choice, with
  a generated password by default. The password is copied on creation, ready
  to paste into the site you are signing up for.

The panel does not close on a click outside it, so a half-filled form is not
lost; Escape or the close button dismisses it.

### Bar widget and IPC

- Widget: `type = "elliotgsy/onepassword:status"`. A padlock, open while
  unlocked. Click opens the vault or the password prompt, right click locks.
- `noctalia msg plugin elliotgsy/onepassword:service all <event>` with
  `lock`, `refresh`, `unlock`, `vault` or `new`, for keybinds.

## What it cannot do

- Type a new value for a secret on an existing item. `op` takes a secret
  off the command line only by rewriting the whole item from JSON, which
  drops a passkey stored on it. So edits are sent as flags and plain
  arguments instead, which never rewrites the item, and are limited to
  what is safe to show in a process list: plain-text fields. A new
  password comes from the generator, which is a flag.
- Change a field that shares its name with another field of the item:
  `op` is told which field by name. Such fields are shown locked.
- New fields are added outside sections, and attachments, passkeys, sharing
  and categories beyond Login, Password and Secure Note are left to the apps.
- Stored passwords are never displayed, only copied.

## Where secrets go

- The account password is typed into the unlock panel, written to an
  owner-only file under `$XDG_RUNTIME_DIR/noctalia-onepassword/` (tmpfs),
  read from there by `op signin` and deleted as soon as `op` returns. The
  details of a new item take the same route.
- The session token `op` prints is kept in `session` in that directory and
  passed to later `op` calls in the environment. A new item is sent to `op`
  on its standard input. No secret is ever on a command line.
- The item list held in memory has titles, usernames, addresses and vault
  names only. An open item adds the values of its plain-text fields and its
  current one-time codes, which are dropped when the panel closes.
- A copy runs `op item get` and pipes the one value to `wl-copy` inside
  `op.sh`. Passwords, one-time codes and other fields are copied with
  `--sensitive`, which keeps them out of clipboard histories, and are cleared
  after a while if the clipboard still holds them.

The vault locks, which signs the session out and deletes the token, after the
configured idle time, when the system suspends, when Noctalia exits and when
the plugin is disabled. `op` itself ends a session after 30 idle minutes.

## Site icons

With **Site icons** on, the host name of each item's website is requested from
`c.1password.com`, the service behind the rich icons option of the 1Password
apps. Nothing else is sent, and nothing at all in Noctalia's offline mode.
Icons are cached for good as `<host>.png` in the plugin's data directory, so
that directory lists the sites you have items for. Turn the setting off to
stop both.

## Settings

| Key | Default | |
| --- | --- | --- |
| `op_path` | `op` | Name or path of the CLI |
| `account` | empty | Which account, when `op` knows several |
| `default_action` | `password` | `password`, `username`, `otp` or `pick` (open the item) |
| `auto_lock_minutes` | `10` | `0` leaves locking to `op` |
| `clear_clipboard_seconds` | `45` | `0` keeps copied secrets |
| `notify_on_copy` | `true` | |
| `icons` | `true` | Site icons, see above |
| `gen_length` | `24` | Starting length of generated passwords |
| `gen_digits` | `true` | |
| `gen_symbols` | `true` | |

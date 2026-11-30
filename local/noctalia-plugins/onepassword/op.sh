#!/bin/sh
# Every op call the plugin makes goes through here.
#
#   op.sh OP RUNDIR ACCOUNT COMMAND [ARGS]
#
# OP is the op executable, RUNDIR a private directory on tmpfs and ACCOUNT the
# account to use, or "" for the only one. None of the three is secret.
#
# Nothing secret is ever an argument of a process, since other users can read
# command lines in /proc:
#   - the session token op prints on sign-in is kept in RUNDIR/session and
#     reaches later op calls through the environment;
#   - the account password and the details of a new item arrive in files
#     the service writes to RUNDIR, which are deleted here once read;
#   - a new item is sent to op on its standard input.
#
# Exit status: 0 done, 3 nothing to copy, 4 a tool is missing, otherwise what
# op returned with its message on stderr.

set -u
umask 077

if [ "$#" -lt 4 ]; then
  echo "usage: op.sh OP RUNDIR ACCOUNT COMMAND [ARGS]" >&2
  exit 2
fi

OP=$1
RUNDIR=$2
ACCOUNT=$3
CMD=$4
shift 4

SESSION_FILE=$RUNDIR/session

need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "missing: $1" >&2
    exit 4
  fi
}

# The only line op.sh ever stores and sources.
SESSION_LINE='^export OP_SESSION_[A-Za-z0-9_]+="[A-Za-z0-9_=+/-]+"$'

load_session() {
  if [ -n "$ACCOUNT" ]; then
    export OP_ACCOUNT="$ACCOUNT"
  fi
  if [ -r "$SESSION_FILE" ] && grep -E -q -x "$SESSION_LINE" "$SESSION_FILE"; then
    # shellcheck disable=SC1090
    . "$SESSION_FILE"
  fi
}

# A --generate-password recipe such as letters,digits,symbols,24.
check_recipe() {
  case "$1" in
    *[!a-z0-9,]* | "")
      echo "bad password recipe" >&2
      exit 2
      ;;
  esac
}

# What the detail view and the edit form need of one item. Concealed values
# are left out; a one-time password field carries its current code and period
# instead of the secret it is derived from.
ITEM_VIEW='
  def secret: .type == "CONCEALED" or .type == "SSHKEY" or .type == "CREDIT_CARD_NUMBER";
  {
    id,
    title: (.title // ""),
    category: (.category // ""),
    favorite: (.favorite // false),
    tags: (.tags // []),
    vault: (.vault.name // ""),
    url: (first((.urls // [])[] | select(.primary == true) | .href) // first((.urls // [])[] | .href) // ""),
    fields: [(.fields // [])[] | {
      id,
      label: (.label // .id),
      type: (.type // "STRING"),
      purpose: (.purpose // ""),
      section: (.section.label // ""),
      secret: secret,
      filled: ((.value // "") != ""),
      value: (if secret or .type == "OTP" then "" else ((.value // "") | tostring | .[0:4000]) end),
      code: (if .type == "OTP" then (.totp // "") else "" end),
      period: (if .type == "OTP"
        then (((.value // "") | [match("[?&]period=([0-9]+)").captures[0].string] | first // "30") | tonumber)
        else 0 end)
    }]
  }'

case "$CMD" in
  # Accounts added with `op account add`. Needs no session.
  accounts)
    need "$OP"
    exec "$OP" account list --format json
    ;;

  # signin PWFILE: signs in with the password in PWFILE, which is deleted as
  # soon as op returns and on any other way out of this script.
  #
  # op asks for the password with a terminal call and gives up when it has no
  # terminal, which is the case under Noctalia. script(1) gives it a
  # pseudo-terminal and types the file into it. -f makes op print the export
  # line even though its output is now a terminal.
  signin)
    need "$OP"
    need script
    PWFILE=$1
    trap 'rm -f "$PWFILE"' EXIT INT TERM
    mkdir -p "$RUNDIR"
    chmod 700 "$RUNDIR"
    rm -f "$SESSION_FILE"
    # The names reach the inner shell through the environment, so nothing in
    # them is parsed as shell.
    OP_SIGNIN_BIN=$OP
    OP_SIGNIN_ACCOUNT=$ACCOUNT
    export OP_SIGNIN_BIN OP_SIGNIN_ACCOUNT
    # shellcheck disable=SC2016
    if [ -n "$ACCOUNT" ]; then
      out=$(script -qec '"$OP_SIGNIN_BIN" signin --account "$OP_SIGNIN_ACCOUNT" -f' /dev/null <"$PWFILE" 2>&1)
    else
      out=$(script -qec '"$OP_SIGNIN_BIN" signin -f' /dev/null <"$PWFILE" 2>&1)
    fi
    rc=$?
    rm -f "$PWFILE"
    # A terminal ends lines with CR LF.
    out=$(printf '%s\n' "$out" | tr -d '\r')
    line=$(printf '%s\n' "$out" | grep -E -x "$SESSION_LINE" | head -n 1)
    if [ "$rc" -ne 0 ] || [ -z "$line" ]; then
      # Only op's own error lines: the rest of the terminal output can hold
      # the password, echoed before op switched echo off.
      printf '%s\n' "$out" | grep -o '\[ERROR\].*' >&2 \
        || echo "op did not print a session token" >&2
      # What op asked for, up to the colon so nothing typed after it is
      # included. A second prompt here means it wanted more than a password.
      printf 'op asked: %s\n' "$(printf '%s\n' "$out" | grep -o 'Enter [^:]*:' | tr '\n' ' ')" >&2
      out=""
      if [ "$rc" -ne 0 ]; then
        exit "$rc"
      fi
      exit 1
    fi
    out=""
    printf '%s\n' "$line" >"$SESSION_FILE"
    ;;

  # Every item, cut down to what the lists show. Titles, usernames and
  # addresses only: op item list returns no secret fields.
  list)
    need "$OP"
    need jq
    load_session
    out=$("$OP" item list --format json) || exit $?
    printf '%s' "$out" | jq -c '[.[] | {
      id,
      title: (.title // ""),
      category: (.category // ""),
      vault: (.vault.name // ""),
      sub: (.additional_information // ""),
      url: (first((.urls // [])[] | select(.primary == true) | .href) // first((.urls // [])[] | .href) // ""),
      favorite: (.favorite // false)
    }]'
    ;;

  # Vaults a new item can be saved in.
  vaults)
    need "$OP"
    need jq
    load_session
    out=$("$OP" vault list --format json) || exit $?
    printf '%s' "$out" | jq -c '[.[] | {id, name: (.name // .id)}]'
    ;;

  # fields ID: one item for the detail view.
  fields)
    need "$OP"
    need jq
    load_session
    out=$("$OP" item get "$1" --format json) || exit $?
    printf '%s' "$out" | jq -c "$ITEM_VIEW"
    ;;

  # copy ID WHAT CLEAR_SECONDS: WHAT is password, username, otp, url or
  # field:<field id>. The value goes from op to wl-copy inside this shell.
  copy)
    need "$OP"
    need jq
    need wl-copy
    ID=$1
    WHAT=$2
    CLEAR=${3:-0}
    load_session
    json=$("$OP" item get "$ID" --format json --reveal) || exit $?
    sensitive=1
    field=""
    case "$WHAT" in
      password)
        filter='first(.fields[]? | select(.purpose == "PASSWORD") | .value // empty)
          // first(.fields[]? | select(.type == "CONCEALED") | .value // empty | select(. != ""))
          // empty'
        ;;
      username)
        sensitive=0
        filter='first(.fields[]? | select(.purpose == "USERNAME") | .value // empty) // empty'
        ;;
      otp)
        filter='first(.fields[]? | select(.type == "OTP") | .totp // empty) // empty'
        ;;
      url)
        sensitive=0
        filter='first(.urls[]? | select(.primary == true) | .href)
          // first(.urls[]? | .href) // empty'
        ;;
      field:*)
        field=${WHAT#field:}
        filter='first(.fields[]? | select(.id == $field)
          | (if .type == "OTP" then .totp else .value end) // empty) // empty'
        ;;
      *)
        echo "unknown field: $WHAT" >&2
        exit 2
        ;;
    esac
    value=$(printf '%s' "$json" | jq -r --arg field "$field" "$filter")
    json=""
    if [ -z "$value" ]; then
      exit 3
    fi
    # --sensitive keeps the copy out of clipboard histories. printf is a shell
    # builtin, so the value is not an argument of any process.
    if [ "$sensitive" -eq 1 ]; then
      printf '%s' "$value" | wl-copy --sensitive >/dev/null 2>&1 || exit 1
    else
      printf '%s' "$value" | wl-copy >/dev/null 2>&1 || exit 1
    fi
    if [ "$sensitive" -eq 1 ] && [ "$CLEAR" -gt 0 ] 2>/dev/null \
      && command -v wl-paste >/dev/null 2>&1 && command -v sha256sum >/dev/null 2>&1; then
      # Clear the clipboard later, but only if it still holds this copy. The
      # digest travels in the environment, not on the command line.
      OP_COPY_DIGEST=$(printf '%s' "$value" | sha256sum | cut -d ' ' -f 1)
      OP_COPY_CLEAR=$CLEAR
      export OP_COPY_DIGEST OP_COPY_CLEAR
      value=""
      # shellcheck disable=SC2016
      setsid sh -c '
        sleep "$OP_COPY_CLEAR"
        now=$(wl-paste --no-newline 2>/dev/null | sha256sum | cut -d " " -f 1)
        if [ "$now" = "$OP_COPY_DIGEST" ]; then
          wl-copy --clear
        fi
      ' </dev/null >/dev/null 2>&1 &
    fi
    ;;

  # edit ID SPECFILE: SPECFILE is JSON written by the service,
  #   { title?, favorite?, tags? ("a,b"), url?, generate?,
  #     set: [{section, label, value}], remove: [{section, label}],
  #     add: [{label, type, value}] }
  # Everything is a flag or an assignment argument of op item edit, so the
  # item is never rewritten from JSON, which op warns would drop a passkey
  # stored on it. Arguments are visible to other processes, which is why the
  # plugin offers no way to type a new secret here: the service only passes
  # on plain-text fields, and a new password comes from --generate-password.
  edit)
    need "$OP"
    need jq
    ID=$1
    SPEC=$2
    trap 'rm -f "$SPEC"' EXIT INT TERM
    load_session
    set -- item edit "$ID"
    if jq -e 'has("title")' "$SPEC" >/dev/null; then
      set -- "$@" --title "$(jq -r '.title' "$SPEC")"
    fi
    if jq -e 'has("favorite")' "$SPEC" >/dev/null; then
      set -- "$@" "--favorite=$(jq -r '.favorite' "$SPEC")"
    fi
    if jq -e 'has("tags")' "$SPEC" >/dev/null; then
      set -- "$@" "--tags=$(jq -r '.tags' "$SPEC")"
    fi
    if jq -e 'has("url")' "$SPEC" >/dev/null; then
      set -- "$@" --url "$(jq -r '.url' "$SPEC")"
    fi
    if jq -e 'has("generate")' "$SPEC" >/dev/null; then
      recipe=$(jq -r '.generate' "$SPEC")
      check_recipe "$recipe"
      set -- "$@" "--generate-password=$recipe"
    fi
    # [section.]field=value, [section.]field[delete], field[type]=value.
    # op wants a backslash before a period, an equals sign or a backslash in
    # a section or field name, and nothing escaped in the value.
    assignments=$(jq -c '
      def esc: gsub("\\\\"; "\\\\") | gsub("\\."; "\\.") | gsub("="; "\\=");
      def name: (if (.section // "") != "" then (.section | esc) + "." else "" end) + (.label | esc);
      [(.set // [])[] | name + "=" + .value]
      + [(.remove // [])[] | name + "[delete]"]
      + [(.add // [])[] | (.label | esc) + "[" + .type + "]=" + .value]' "$SPEC") || exit 1
    rm -f "$SPEC"
    count=$(printf '%s' "$assignments" | jq 'length')
    if [ "$count" -gt 0 ]; then
      # After --, so a field named like a flag is not read as one.
      set -- "$@" --
      i=0
      while [ "$i" -lt "$count" ]; do
        set -- "$@" "$(printf '%s' "$assignments" | jq -r ".[$i]")"
        i=$((i + 1))
      done
    fi
    # /dev/null, so op does not take an inherited pipe for an item template.
    "$OP" "$@" </dev/null >/dev/null
    ;;

  # create SPECFILE: SPECFILE is JSON written by the service,
  #   { category, title, vault?, username?, password?, notes?, url?,
  #     favorite?, tags?, generate? }
  # category is a name op item template get accepts. Prints {id, title}.
  create)
    need "$OP"
    need jq
    SPEC=$1
    trap 'rm -f "$SPEC"' EXIT INT TERM
    load_session
    category=$(jq -r '.category // "Login"' "$SPEC")
    template=$("$OP" item template get "$category") || exit $?
    set -- item create --format json
    vault=$(jq -r '.vault // ""' "$SPEC")
    if [ -n "$vault" ]; then
      set -- "$@" --vault "$vault"
    fi
    if jq -e '.favorite == true' "$SPEC" >/dev/null; then
      set -- "$@" --favorite
    fi
    if jq -e '(.tags // "") != ""' "$SPEC" >/dev/null; then
      set -- "$@" "--tags=$(jq -r '.tags' "$SPEC")"
    fi
    if jq -e '(.url // "") != ""' "$SPEC" >/dev/null; then
      set -- "$@" --url "$(jq -r '.url' "$SPEC")"
    fi
    if jq -e 'has("generate")' "$SPEC" >/dev/null; then
      recipe=$(jq -r '.generate' "$SPEC")
      check_recipe "$recipe"
      set -- "$@" "--generate-password=$recipe"
    fi
    json=$(printf '%s' "$template" | jq -c --slurpfile spec "$SPEC" '
      $spec[0] as $s
      | .title = ($s.title // "")
      | .fields = [(.fields // [])[]
          | if .purpose == "USERNAME" then .value = ($s.username // "")
            elif .purpose == "PASSWORD" then .value = ($s.password // "")
            elif .purpose == "NOTES" then .value = ($s.notes // "")
            else . end]') || exit 1
    rm -f "$SPEC"
    out=$(printf '%s' "$json" | "$OP" "$@" -) || exit $?
    json=""
    printf '%s' "$out" | jq -c '{id, title: (.title // "")}'
    ;;

  # archive ID: moves the item to the Archive, from where the 1Password apps
  # can restore it.
  archive)
    need "$OP"
    load_session
    "$OP" item delete "$1" --archive </dev/null >/dev/null
    ;;

  # End the session at 1Password and forget the token.
  signout)
    if [ -r "$SESSION_FILE" ]; then
      load_session
      "$OP" signout >/dev/null 2>&1
      rm -f "$SESSION_FILE"
    fi
    ;;

  *)
    echo "unknown command: $CMD" >&2
    exit 2
    ;;
esac

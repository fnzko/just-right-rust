#!/bin/sh
# Symposium PostToolUse hook: once the session has changed Rust code, runs Clippy with the
# just-right-rust lints in the background, so the hook returns at once, and hands the agent the
# warnings on the lines the session added as soon as a later call finds the run finished.
# Each warning is reported once per session. Every lint of lints/lints.toml the project does not set
# itself is passed as a flag, so a lint the project allows stays off and one added to the list
# applies at once; the clippy.toml settings missing from the project's are added the same way.
#
# `clippy.sh --stop <state>` is the Stop hook's part: it waits briefly for a run in progress and
# prints the warnings not reported yet, one per line.
dir=$(cd "$(dirname "$0")" && pwd)
lints=$(cd "$dir/../lints" && pwd)
. "$lints/lints.sh"

if [ "${1:-}" = --stop ]; then
  state="$2"
else
  . "$dir/state.sh"
fi
[ -n "$state" ] && [ -s "$state.base" ] || exit 0
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0
manifest=$(cargo locate-project --workspace --message-format plain 2>/dev/null) || exit 0
root=$(dirname "$manifest")
top=$(git rev-parse --show-toplevel)
lock="$state.clippy.lock"
out="$state.clippy.out"
started="$state.clippy.started"

changed() {
  ref="$started"
  [ -e "$ref" ] || ref="$state.base"
  [ -n "$(find "$root" -name target -prune -o -name '*.rs' -newer "$ref" -print 2>/dev/null | head -n 1)" ]
}

run_clippy() {
  conf="$root/clippy.toml"
  [ -e "$conf" ] || [ ! -e "$root/.clippy.toml" ] || conf="$root/.clippy.toml"
  mkdir -p "$state.clippy.conf"
  { jrr_settings | missing "$conf" ""; [ ! -e "$conf" ] || cat "$conf"; } > "$state.clippy.conf/clippy.toml"
  CLIPPY_CONF_DIR="$state.clippy.conf" cargo clippy --all-targets --quiet --message-format=short -- \
    $(jrr_lints | missing "$manifest" "$(lint_table "$manifest")" | sed 's/ .*//; s/^/-Wclippy::/')
}

start() {
  if ! mkdir "$lock" 2>/dev/null; then
    [ -n "$(find "$lock" -prune -mmin +15 2>/dev/null)" ] || return 0
    rm -rf "$lock"
    mkdir "$lock" 2>/dev/null || return 0
  fi
  (
    cd "$root" || exit 0
    while changed; do
      touch "$started"
      run_clippy > "$out.tmp" 2>&1
      mv "$out.tmp" "$out"
    done
    rm -rf "$lock"
  ) </dev/null >/dev/null 2>&1 &
}

added() {
  prefix=$(git rev-parse --show-prefix)
  base=$(cat "$state.base")
  [ "$base" != none ] || base=$(git hash-object -t tree /dev/null)
  {
    git -C "$top" -c core.quotepath=off diff --no-color --no-ext-diff --no-textconv \
      --src-prefix=a/ --dst-prefix=b/ -U0 "$base" -- '*.rs'
    git -C "$top" -c core.quotepath=off ls-files --others --exclude-standard -- '*.rs' | while IFS= read -r path; do
      git -C "$top" -c core.quotepath=off diff --no-color --no-index --src-prefix=a/ --dst-prefix=b/ -U0 -- /dev/null "$path"
    done
  } 2>/dev/null | awk -v prefix="$prefix" -v skip="$state.untracked" '
    BEGIN { while ((getline key < skip) > 0) skipped[prefix key] = 1 }
    /^\+\+\+ / { path = ($0 ~ /^\+\+\+ b\//) ? substr($0, 7) : ""; if (path in skipped) path = ""; next }
    /^@@ / { split(substr($3, 2), new, ","); line = new[1] + 0; next }
    /^\+/ && path != "" { print path ":" line; line++ }
  '
}

findings() {
  [ -s "$out" ] || return 0
  [ ! -e "$state.clippy.read" ] || [ "$out" -nt "$state.clippy.read" ] || return 0
  touch "$state.clippy.read"
  : >> "$state.clippy.seen"
  added > "$state.clippy.added"
  awk -v top="$top" -v prefix="$(cd "$root" && git rev-parse --show-prefix)" -v seen="$state.clippy.seen" -v lines="$state.clippy.added" '
    FILENAME == lines { want[$0] = 1; next }
    {
      if (!match($0, /^[^ :][^:]*\.rs:[0-9]+:[0-9]+: warning: /)) next
      split(substr($0, 1, RLENGTH), at, ":")
      path = prefix at[1]; line = at[2]; message = substr($0, RLENGTH + 1)
      if (!((path ":" line) in want)) next
      text = ""; n = 0
      file = top "/" path
      while ((getline row < file) > 0) if (++n == line) { text = row; break }
      close(file)
      sub(/^[ \t]+/, "", text)
      key = path ": " message ": " text
      if (key in known) next
      if (!loaded) { while ((getline old < seen) > 0) known[old] = 1; close(seen); loaded = 1; if (key in known) next }
      known[key] = 1
      print key >> seen
      if (++count <= 15) printf "%s:%d: %s\n", path, line, message
    }
    END { if (count > 15) printf "and %d more warnings, not listed.\n", count - 15 }
  ' "$state.clippy.added" - < "$out"
}

if [ "${1:-}" = --stop ]; then
  changed && start
  waited=0
  while [ -d "$lock" ] && [ "$waited" -lt 4 ]; do sleep 1; waited=$((waited + 1)); done
  findings
  exit 0
fi

changed && start
report=$(findings)
[ -n "$report" ] || exit 0
printf '{"PostToolUse":{"additionalContext":"'
{
  printf '%s\n' "just-right-rust clippy: warnings in the Rust lines this session added."
  printf '%s\n' "$report"
  printf '%s\n' "Fix them now, in the lines you added, changing existing code just enough where that is what it takes. That the existing code does the same is not a reason to keep one. Do not silence a lint with #[allow] or #[expect]; keep a warning only when its rule does not apply to that line, and say why in one line."
} | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/	/\\t/g' | awk '{ printf "%s\\n", $0 }'
printf '"}}\n'

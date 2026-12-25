# Shared by the scripts that run a probe in the test copy of the app. Source it from the repo's root.
# A result is build/probe/<name>/<date and time>.json. The last ten of each probe are kept.

APP="build/test/Glazier.app"

# Builds the test copy unless it is newer than everything it is made from and names the commit and state of now.
build_test_copy() {
  local built commit
  if [[ -f "$APP.built" ]] && [[ -z "$(find Sources Resources Package.swift scripts/build.sh -newer "$APP.built" -print -quit)" ]]; then
    built="$(plutil -extract GitCommitHash raw -o - "$APP/Contents/Info.plist" 2>/dev/null || true)"
    # The same command as in build.sh.
    commit="$(git describe --always --dirty --exclude '*' 2>/dev/null || echo unknown)"
    if [[ "$built" == "$commit" ]]; then return; fi
  fi
  scripts/build.sh --test >/dev/null
}

# new_result <name>: sets OUT to where this run's result goes, and removes what is older than the last nine.
new_result() {
  local dir stamp
  dir="$PWD/build/probe/$1"
  mkdir -p "$dir"
  while read -r stamp; do
    rm -rf "${dir:?}/$stamp".*
  done < <(find "$dir" -mindepth 1 -maxdepth 1 -exec basename {} \; | cut -d. -f1 | sort -ru | tail -n +10)
  OUT="$dir/$(date +%Y%m%d-%H%M%S).json"
}

# run_probe <name> [arguments...]: runs it in the background, waits for it to end, and checks that it wrote OUT.
# An app started through `open` has no terminal, so what it says of a bad argument goes to a file.
run_probe() {
  open -n -g -W --stderr "$OUT.stderr" "$APP" --args --probe "$@" --out "$OUT"
  if [[ ! -s "$OUT" ]]; then
    cat "$OUT.stderr" >&2
    echo "The probe wrote no result." >&2
    exit 1
  fi
  rm -f "$OUT.stderr"
}

show_result() {
  cat "$OUT"
  echo
  echo "Result: ${OUT#"$PWD/"}"
}

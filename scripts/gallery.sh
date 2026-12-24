#!/bin/bash
# Write build/gallery/index.html: every preview scenario drawn offscreen, light and dark, captioned by name.
# Shows no windows. Open the page with: open build/gallery/index.html
#
# --captures also captures the real settings window on every page (live check, tier T4): the test copy of the app
# shows the window behind every other window for about 8 seconds, once nobody is using the Mac, and quits. It does not become the front app.
# Needs Screen Recording granted to Glazier. Without the flag the page shows the captures from the last run.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(pwd)/build/gallery"
mkdir -p "$OUT"
# Pictures of scenarios that no longer exist must not stay on the page.
find "$OUT" -maxdepth 1 -type f ! -name 'window-*.png' ! -name 'windows.tsv' -delete

if [[ "${1:-}" == "--captures" ]]; then
  source scripts/lib/probe.sh
  build_test_copy
  NEW="$(mktemp -d "$PWD/build/captures.XXXXXX")"
  trap 'rm -rf "$NEW"' EXIT
  open -n -g -W "$APP" --args --probe window-captures --when-away --dir "$NEW" --out "$OUT/window-captures.json"
  # For an array, "raw" prints how many items it holds. The key `run.inconclusive` is only there when the run counts for nothing.
  if [[ "$(plutil -extract errors raw -o - "$OUT/window-captures.json" 2>/dev/null)" == "0" ]] \
    && ! plutil -extract run.inconclusive raw -o - "$OUT/window-captures.json" >/dev/null 2>&1; then
    rm -f "$OUT"/window-*.png "$OUT/windows.tsv"
    mv "$NEW"/window-*.png "$NEW/windows.tsv" "$OUT/"
  else
    cat "$OUT/window-captures.json" >&2
    echo "The window was not captured on every page. The captures of the last good run are kept." >&2
  fi
elif [[ $# -gt 0 ]]; then
  echo "Usage: $0 [--captures]" >&2
  exit 1
fi

# The test process that draws the pictures has no app icon of its own, so it is handed one.
scripts/icon.sh Resources >/dev/null
GLAZIER_RENDER_DIR="$OUT" GLAZIER_RENDER_ICON="$(pwd)/build/icon/AppIcon-Default.png" \
  swift test --disable-sandbox --filter ScenarioRenderGallery 2>&1 | grep -E "✘|error" || true
if [[ ! -f "$OUT/scenarios.tsv" ]]; then
  echo "The renders were not written. Run: swift test --disable-sandbox --filter ScenarioRenderGallery" >&2
  exit 1
fi

escape() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' <<<"$1"; }

{
  cat <<'HTML'
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>Glazier gallery</title>
<style>
  body { font: 14px/1.45 -apple-system, sans-serif; margin: 32px; background: #8e8e93; color: #fff; }
  h1 { font-size: 22px; margin: 0 0 4px; }
  h2 { font-size: 17px; margin: 44px 0 4px; padding-top: 12px; border-top: 1px solid rgba(255, 255, 255, .35); }
  nav a { color: #fff; margin-right: 14px; }
  figure { margin: 22px 0 0; }
  figcaption { margin-bottom: 8px; }
  figcaption b { font-size: 15px; }
  code { font: 12px ui-monospace, monospace; opacity: .85; margin-left: 8px; }
  .hint, .note { display: block; opacity: .85; max-width: 720px; }
  .pair { display: flex; gap: 16px; align-items: flex-start; flex-wrap: wrap; }
  .pair img { display: block; border-radius: 8px; }
  ul.menu { list-style: none; margin: 0; padding: 6px 0; width: 240px; border-radius: 8px; background: #f4f4f4; color: #1d1d1f; }
  ul.menu li { padding: 3px 14px; }
  ul.menu li.rule { height: 1px; padding: 0; margin: 5px 14px; background: #c9c9c9; }
</style>
<h1>Glazier gallery</h1>
<p>Every scenario of the preview, drawn offscreen. Light on the left, dark on the right. Point at one by the id beside its title.</p>
HTML
  echo "<nav>"
  cut -f2 "$OUT/scenarios.tsv" | awk '!seen[$0]++' | while IFS= read -r group; do
    echo "<a href=\"#$(tr ' ' '-' <<<"$group")\">$(escape "$group")</a>"
  done
  [[ -f "$OUT/windows.tsv" ]] && echo "<a href=\"#Whole-window\">Whole window</a>"
  echo "</nav>"
  last=""
  while IFS=$'\t' read -r id group title kind hint; do
    if [[ "$group" != "$last" ]]; then
      echo "<h2 id=\"$(tr ' ' '-' <<<"$group")\">$(escape "$group")</h2>"
      last="$group"
    fi
    echo "<figure><figcaption><b>$(escape "$title")</b><code>$id</code>"
    [[ -n "$hint" ]] && echo "<span class=\"hint\">$(escape "$hint")</span>"
    [[ "$kind" == "tall" ]] && echo "<span class=\"note\">Longer than the window: in the app this page scrolls.</span>"
    [[ "$kind" == "text" ]] && echo "<span class=\"note\">The menu's items as text, not a picture. Open it in the preview to see it.</span>"
    echo "</figcaption>"
    if [[ "$kind" == "text" ]]; then
      echo "<ul class=\"menu\">"
      while IFS= read -r item; do
        if [[ "$item" == "---" ]]; then echo "<li class=\"rule\"></li>"; else echo "<li>$(escape "$item")</li>"; fi
      done <"$OUT/$id.txt"
      echo "</ul>"
    else
      # The pictures hold two pixels per point, and 2x tells the browser so.
      echo "<div class=\"pair\"><img srcset=\"$id-light.png 2x\" alt=\"$id, light\"><img srcset=\"$id-dark.png 2x\" alt=\"$id, dark\"></div>"
    fi
    echo "</figure>"
  done <"$OUT/scenarios.tsv"
  if [[ -f "$OUT/windows.tsv" ]]; then
    echo "<h2 id=\"Whole-window\">Whole window</h2>"
    echo "<p class=\"note\">Captures of the real window. It sat behind the other windows, so macOS drew it as"
    echo "a background window: switches that are on are grey and the title is dim.</p>"
    while IFS=$'\t' read -r id title; do
      echo "<figure><figcaption><b>$(escape "$title")</b><code>$id</code></figcaption>"
      echo "<div class=\"pair\"><img srcset=\"$id-light.png 2x\" alt=\"$id, light\"><img srcset=\"$id-dark.png 2x\" alt=\"$id, dark\"></div></figure>"
    done <"$OUT/windows.tsv"
  fi
} >"$OUT/index.html"

echo "Gallery: build/gallery/index.html ($(wc -l <"$OUT/scenarios.tsv" | tr -d ' ') scenarios)"

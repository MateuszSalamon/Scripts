#!/usr/bin/env bash
profile="${1:-$HOME/.local/share/konsole/General.profile}"

awk '
  /^\[Appearance\]$/ { in_appearance=1; next }
  /^\[/ { in_appearance=0 }
  in_appearance && /^Font=/ {
    sub(/^Font=/, "")
    split($0, parts, ",")
    printf "%s (%s pt)\n", parts[1], parts[2]
    found=1
    exit
  }
  END {
    if (!found) {
      print "Font setting not found in [Appearance]." > "/dev/stderr"
      exit 1
    }
  }
' "$profile"

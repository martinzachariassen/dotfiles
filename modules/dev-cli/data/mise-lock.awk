/^\[\[tools\./ { t = $0; sub(/^\[\[tools\./, "", t); sub(/\]\]$/, "", t); next }
t != "" && $1 == "version" { v = $3; gsub(/"/, "", v); print t, v; t = "" }

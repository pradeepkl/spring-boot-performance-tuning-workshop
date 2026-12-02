#!/usr/bin/env bash
# Lab 2 helper: count thread state, top frame and first application frame for Tomcat worker threads.
#
# Usage: ./labs/lab2/summarize-dumps.sh <dump-file> [thread-name-prefix]
# Default prefix: http-nio   (Tomcat worker threads are named http-nio-8080-exec-N)
#
# Output: one line per (state | top frame | first app frame) group, most common first.
# "top frame" is where the JVM is. "app frame" is the first com.training.perf line: our code.

DUMP="${1:?usage: summarize-dumps.sh <dump-file> [prefix]}"
PREFIX="${2:-http-nio}"

awk -v prefix="$PREFIX" '
BEGIN { RS = ""; FS = "\n" }
index($1, "\"" prefix) == 1 {
  state = "?"; top = "?"; app = "(none)"
  for (i = 1; i <= NF; i++) {
    if ($i ~ /java.lang.Thread.State:/) {
      s = $i; sub(/.*java.lang.Thread.State: /, "", s); split(s, a, " "); state = a[1]
    }
    if (top == "?" && $i ~ /^\tat /) {
      t = $i; sub(/^\tat /, "", t); sub(/\(.*/, "", t); top = t
    }
    if (app == "(none)" && $i ~ /^\tat com\.training\.perf/) {
      x = $i; sub(/^\tat /, "", x); sub(/\(.*/, "", x); app = x
    }
  }
  print state " | " top " | " app
}' "$DUMP" | sort | uniq -c | sort -rn

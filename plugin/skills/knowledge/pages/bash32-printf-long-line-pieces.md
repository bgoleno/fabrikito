---
title: "bash 3.2's printf writes a line longer than 1 KB to a file in 1024-byte pieces"
applies: bash 3.2, macOS
checked: "bash 3.2.57 and ruby 2.6.10 on macOS 27.3, 2026-12"
source: "#804"
---

## The fact

macOS's `/bin/bash` 3.2 writes the output of its builtin `printf` to a file in pieces of at most 1024
bytes, one `write` call each. The newline counts: a line of up to 1024 bytes with its newline (1023 bytes
of text and the newline) goes out in one write. A longer line goes out in several.

Appending with `>>` opens the file with `O_APPEND`, which keeps each write whole at the end of the file,
not each line. So when another process appends to the same file at that moment, its writes can land
between the pieces, and the long line is split.

## How to see it

Anywhere with a folder to write in. A background loop appends a short line to one file while bash
appends one long line, 100 times; then each try counts whether the long line is still whole, and prints
the lengths of the runs of `0` it was split into.

```sh
cat > m.sh <<'EOF'
n=$1; line=$(printf "%0${n}d" 0); whole=0
for i in $(seq 1 100); do
  : > f; rm -f stop
  ( while [ ! -e stop ]; do printf 'x\n' >> f; done ) &
  printf '%s\n' "$line" >> f
  touch stop; wait
  grep -qx "$line" f && whole=$((whole+1)) || tr -d '\n' < f | tr -s x '\n' | awk 'length { printf "%d ", length } END { print "" }'
done
echo "$n bytes: whole $whole of 100"
EOF
/bin/bash m.sh 950
# 950 bytes: whole 100 of 100
/bin/bash m.sh 4000
# lines such as "1024 2976", "3072 928", "2048 1952", then
# 4000 bytes: whole 58 of 100
```

Every split falls at a multiple of 1024 bytes. The rate varies from run to run: runs gave 87 of 100
whole at 1100 bytes, and 58 and 67 of 100 at 4000; another, with 300 tries each, gave 6 at 1100 and 0 at
4000. The script's length counts the line without its newline. At 1023 (1024 bytes with the newline), no
try was split, in two runs of 100. At 1024 (1025 bytes with the newline), runs gave 8 and 7 of 100
split, each at 1024 bytes: the line's newline landed after another process's line.

The same line written by ruby in one call (`File.open(path, "a") { |f| f.write(line) }`) stayed whole in
100 of 100 tries at 4000 and at 20000 bytes. `/usr/bin/printf` stayed whole at 4000 bytes but not at
20000 (51 of 100): an external command buffers its output too, in larger pieces.

Not checked: Linux, and bash versions other than 3.2.57 (bash 4 and 5, or a bash 3.2 built elsewhere).
Whether a single write of a long line stays whole against every other writer also depends on the file
system; these runs used a local APFS volume.

## What it costs

A file that several processes append records to, one line each (a log, a list of results), gets a
record cut in two with another record inside it. A reader that takes one line as one record then reads
two broken ones. It shows only for long records and only when two writers meet, so a test with short
lines, or with one writer, passes.

## Instead

Write each record that other processes may append beside in one `write` call, from a tool that does so,
such as ruby's `File#write` on a file opened for append. An external command is not one write by itself:
it holds only up to its own buffer's size. Keep the builtin `printf` for records you know stay at 1024
bytes or under with the newline counted (1023 bytes of text), or for a file no other process writes.

---
title: "macOS's system ruby is 2.6: no endless methods, and its YAML refuses a colon in a flow scalar"
applies: ruby, macOS
checked: "ruby 2.6.10 (Psych 3.1.0, libyaml 0.2.1) on macOS 27, 2026-12"
source: "#376"
---

## The fact

`/usr/bin/ruby` on macOS is ruby 2.6. Syntax from ruby 3.0 and later is a syntax error there: an endless
method definition (`def x = 1`) is one. Its YAML parser is libyaml 0.2.1, which refuses a plain (unquoted)
scalar holding a `:` inside a flow collection (`{ ... }` or `[ ... ]`), such as a URL or `a:b`:
`found unexpected ':' while scanning a plain scalar`. The same value is taken in block style
(`u: a:b`), or quoted.

## How to see it

Anywhere: it only reads.

```sh
/usr/bin/ruby -v
/usr/bin/ruby -e 'def x = 1'; echo "rc=$?"                              # syntax error, unexpected '=', rc=1
/usr/bin/ruby -ryaml -e 'puts Psych::VERSION, Psych::LIBYAML_VERSION'   # 3.1.0, 0.2.1
for y in '{u: a:b}' '[a:b]' '{u: "a:b"}' 'u: a:b'; do
  /usr/bin/ruby -ryaml -e 'begin; p YAML.safe_load(ARGV[0]); rescue => e; puts e.message; end' "$y"
done
# the first two: found unexpected ':' while scanning a plain scalar; the last two: {"u"=>"a:b"}
```

## What it costs

Code written for a newer ruby fails on the first run on a host that has only the system one. A file that
a newer parser reads, with a URL unquoted in a flow mapping, fails to load there.

## Instead

A method written with `def ... end` parses on 2.6 and on newer ruby. A value with a colon, quoted, loads
in a flow mapping on both.

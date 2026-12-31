#!/usr/bin/env python3
import sys

files = sys.argv[1:]
# Write header
sys.stdout.write("op")
sys.stdout.write("\t")
for file in files:
  sys.stdout.write(file)
  sys.stdout.write("\t")
sys.stdout.write("\n")

keys = set()
fileVals = []
for file in files:
  vals = {}
  fileVals.append(vals)
  try:
    for line in open(file).readlines():
      toks = line.split()
      if len(toks) != 2:
        print("Bad line: %s" % repr(toks), file=sys.stderr)
      else:
        k, v = toks
        vals[k] = v
        keys.add(k)
  except Exception as e:
    print("Error in line \"%s\" of file %s" % (line, file),
          file=sys.stderr)
    raise e


for key in sorted(keys):
  sys.stdout.write(key)
  for vals in fileVals:
    sys.stdout.write("\t")
    sys.stdout.write(str(vals.get(key, 0)))
  sys.stdout.write("\n")

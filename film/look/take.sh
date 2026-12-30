#!/bin/bash
# look/take.sh build   |   look/take.sh outdir frames [width samples]
cd "$(dirname "$0")/.."; B=$(ls -d blender-app/*/blender.exe)
if [ "$1" = build ]; then "$B" -b --factory-startup real/street.blend -t 10 -P scripts/take.py -- build 640 24 .06 1 > look/takebuild.log 2>&1; grep -E '^@|Error|line [0-9]' look/takebuild.log | cut -c1-420
else "$B" -b --factory-startup real/take.blend -t 10 -P scripts/takeshots.py -- "$1" "${3:-640}" "${4:-24}" .06 "$2" > look/take.log 2>&1; grep -E '^@|Error|line [0-9]' look/take.log | cut -c1-420; fi

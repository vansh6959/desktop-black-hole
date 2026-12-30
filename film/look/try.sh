# small test stills of one move: try.sh shot frames [width samples]
cd /c/Users/Vansh/Projects/desktop-black-hole/film; B=$(ls -d blender-app/*/blender.exe); rm -rf look/m$1
cmd //c start //b //wait //belownormal "" "$(cygpath -w $B)" -b -t 8 --factory-startup real/street.blend -P scripts/mirror.py -- look/m$1 ${3:-560} ${4:-16} 0.1 $2 $1 > look/m$1.log 2>&1; grep -E '^@|Error|line [0-9]' look/m$1.log | grep -v HIP | tail -16; [ -d look/m$1 ] && python scripts/sheet.py look/m$1 look/m$1.jpg 2 ${3:-560}

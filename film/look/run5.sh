B=$(ls -d blender-app/*/blender.exe)
("$B" -b --disable-autoexec cities.blend -P scripts/collide.py -- check 2>&1 | grep -E '^@|Error|line' > look/chk.txt) &
"$B" -b --disable-autoexec cities.blend -P scripts/collide.py -- look/$1 960 32 0.08 20 70 115 160 200 290 335 385 2>&1 | grep -E '^@|Error|line'
wait; cat look/chk.txt; python scripts/sheet.py look/$1 look/$1.png 2 800

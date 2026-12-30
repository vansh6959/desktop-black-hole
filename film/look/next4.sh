cd /c/Users/Vansh/Projects/desktop-black-hole/film; B=$(ls -d blender-app/*/blender.exe); date +%H:%M:%S
LEVEL=1 "$B" -b --factory-startup real/bodyscene.blend -t 6 -P scripts/clothsim.py -- pants > look/pants.log 2>&1 &
"$B" -b --factory-startup real/bodyscene.blend -t 4 -P scripts/clothsim.py -- sweater > look/sweater.log 2>&1 &
wait; grep -hE '^@ (big|saved)|Error' look/pants.log look/sweater.log | cut -c1-220; date +%H:%M:%S
"$B" -b --factory-startup real/take.blend -P scripts/realbody.py 2>&1 | grep -E '^@|Error|line [0-9]' | cut -c1-200
rm -rf look/tk; bash look/take.sh look/tk 30,60,94,104,176,198,293,440,500,560,640,706 960 32 2>&1 | grep -E '^@|Error|line [0-9]' | grep -vi hip; python scripts/sheet.py look/tk look/tk.jpg 3 640; date +%H:%M:%S

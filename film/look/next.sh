cd /c/Users/Vansh/Projects/desktop-black-hole/film; B=$(ls -d blender-app/*/blender.exe)
while tasklist | grep -qi blender.exe; do sleep 3; done
grep -E 'Error|line [0-9]|vehicles|stacked|mismatch|saved' look/chain2.log | grep -v -i deprec | cut -c1-300
python look/edit_dark.py || exit 1
"$B" -b --factory-startup -P scripts/nyc.py 2>&1 | grep -E '^@|Error'
bash look/take.sh build > look/chain3.log 2>&1; grep -E 'Error|line [0-9]|stacked|room|mismatch|turn|saved' look/chain3.log look/takebuild.log | grep -v -i deprec | cut -c1-300
rm -rf look/tk; bash look/take.sh look/tk 30,62,90,310,330,350,375,400,430,480,560,655 2>&1 | grep -E 'Error|line [0-9]'; python scripts/sheet.py look/tk look/tk.jpg 3 640; date +%H:%M

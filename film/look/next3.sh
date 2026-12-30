cd /c/Users/Vansh/Projects/desktop-black-hole/film; B=$(ls -d blender-app/*/blender.exe)
while tasklist | grep -qi '^blender.exe'; do sleep 3; done
[ -s people/crowd2.blend ] || { echo "no crowd"; exit 1; }
cp real/cloth_pants.pc2 look/pants_v1.pc2; date +%H:%M:%S
bash look/take.sh build > look/chain5.log 2>&1; grep -E 'Error|line [0-9]|slide|people|clear|turn|mismatch|saved' look/chain5.log | grep -v -i deprec | cut -c1-300; date +%H:%M:%S
grep -q 'scene saved' look/chain5.log || exit 1
"$B" -b --factory-startup real/take.blend -P look/isolate.py 2>&1 | grep -E '^@ saved|Error'; date +%H:%M:%S

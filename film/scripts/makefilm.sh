# Renders whatever frames are still missing, then finishes and joins the film. Safe to stop and start again.
cd /c/Users/Vansh/Projects/desktop-black-hole/film; B=$(ls -d blender-app/*/blender.exe); PY=$(ls -d blender-app/*/*/python/bin/python.exe); W="$(cygpath -w $B)"; mkdir -p mirror
go(){ n=$1; d=$2; shift 2; for k in 1 2 3 4 5 6; do [ $(ls $d 2>/dev/null | wc -l) -ge $n ] && break; cmd //c start //b //wait //belownormal "" "$W" -b -t 8 --factory-startup real/street.blend -P "$@" >> look/makefilm.log 2>&1; sleep 4; done; echo "$(date +%H:%M) $d $(ls $d | wc -l) of $n"; }
go 72 tip scripts/tip.py -- tip 1920 72 0.025 1:73
go 108 mirror/b scripts/mirror.py -- mirror/b 1920 72 0.025 1:109 b
go 132 mirror/c scripts/mirror.py -- mirror/c 1920 72 0.025 1:133 c
go 108 mirror/d scripts/mirror.py -- mirror/d 1920 72 0.025 1:109 d
go 60 mirror/e scripts/mirror.py -- mirror/e 1920 72 0.025 1:61 e
grep -E 'Error:' look/makefilm.log | tail -4
rm -rf tipf mirror/bf mirror/cf mirror/df mirror/ef; "$PY" -I scripts/post.py tip tipf; for s in b c d e; do "$PY" -I scripts/post.py mirror/$s mirror/${s}f; done
"$PY" -I scripts/soundmirror.py; "$PY" -I scripts/join.py mirrorfull tipf mirror/bf mirror/cf mirror/df mirror/ef
[ $(ls mirrorfull | wc -l) -eq 480 ] && FPS=24 "$B" -b --factory-startup -P scripts/filmvideo.py -- mirrorfull mirror-dimension-2.mp4 mirror.wav 2>&1 | grep -E '^@|Error'; ls -la mirror-dimension-2.mp4

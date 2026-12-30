cd /c/Users/Vansh/Projects/desktop-black-hole/film
date +%H:%M:%S; bash look/take.sh build > look/chain4.log 2>&1; grep -E 'Error|line [0-9]|stacked|mismatch|saved' look/chain4.log | grep -v -i deprec | cut -c1-300; date +%H:%M:%S
rm -rf look/tk; bash look/take.sh look/tk 45,345,365,390,430,480,540,600,655 2>&1 | grep -E 'Error|line [0-9]'; python scripts/sheet.py look/tk look/tk.jpg 3 640; date +%H:%M:%S

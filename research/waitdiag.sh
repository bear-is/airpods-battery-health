#!/bin/zsh
# Wait for the iPhone, then pull any sysdiagnose from today whose name time is >= $1 (HH-MM-SS) into $2.
min=${1:?usage: waitdiag.sh HH-MM-SS <output folder>}; out=${2:?output folder}; day=$(date +%Y.%m.%d)
for i in {1..90}; do
  if /opt/homebrew/bin/idevice_id -l | grep -q .; then
    /opt/homebrew/bin/idevicecrashreport -k -f sysdiagnose_$day "$out" >/dev/null 2>&1
    f=$(find "$out" -name "sysdiagnose_${day}_*.tar.gz" | while read p; do t=${${p:t}#sysdiagnose_${day}_}; [[ "${t[1,8]}" > "$min" || "${t[1,8]}" == "$min" ]] && echo $p; done | head -1)
    if [[ -n "$f" ]]; then s1=$(stat -f %z "$f"); sleep 15; s2=$(stat -f %z "$f"); [[ $s1 == $s2 ]] && { echo "GOT $f $s2"; exit 0; }; fi
  else echo "$(date +%T) waiting for iPhone"; fi
  sleep 20
done; echo TIMEOUT

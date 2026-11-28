#!/bin/bash
D=/tmp/claude-0/-home-user-crossing-europe---a-racing-xperience/3a945943-d653-5a54-8279-676b9bc6f9e5/scratchpad/v080/m1/AUE
SCRIPT=$D/tmp/check_old.gd EXTRA=--voice-trace $D/tools/variants.sh vollgas,tunnel_lautheit "h2_autos=" < /dev/null
python3 $D/tools/envgain.py $D/var/h2_autos
$D/tools/variants.sh vollgas,ducking,vorbeifahrt,tunnelhall,tunnel_lautheit,schlimmster_fall "full2=" < /dev/null
grep -E "^AUDIO-CHECK" $D/logs/var_full2.log
echo RUNAB DONE

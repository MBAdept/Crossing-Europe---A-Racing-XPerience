#!/bin/bash
D=/tmp/claude-0/-home-user-crossing-europe---a-racing-xperience/3a945943-d653-5a54-8279-676b9bc6f9e5/scratchpad/v080/m1/AUE
for r in 0.96; do
	$D/tools/variants.sh tunnelhall,tunnel_lautheit "room$r={\"audio\":{\"modern\":{\"env\":{\"presets\":{\"tunnel\":{\"room\":$r}}}}}}" < /dev/null
	grep -E "^AUDIO-CHECK" $D/logs/var_room$r.log | cut -c1-330
done
echo ROOMVAR DONE

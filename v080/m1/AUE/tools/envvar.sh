#!/bin/bash
D=/tmp/claude-0/-home-user-crossing-europe---a-racing-xperience/3a945943-d653-5a54-8279-676b9bc6f9e5/scratchpad/v080/m1/AUE
while IFS=$'\t' read -r name json; do
	EXTRA=--voice-trace $D/tools/variants.sh tunnel_lautheit "$name=$json" > /dev/null 2>&1 < /dev/null
	echo "$name $(grep -E '^AUDIO-CHECK tunnel' $D/logs/var_$name.log | grep -oE 'vor dem Portal.*dB\)')"
done < $D/tmp/vlist.txt
echo ENVVAR DONE

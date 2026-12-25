# play.sh file.lua [secs]: runs it as the robot, waits, prints what it logged
python() { command python "$@"; local r=$?; if [ $r = 3 ]; then echo "somebody plays in it: stopped" >&2; kill -TERM $$; exit 3; fi; return $r; }
python g.py robo.lua >/dev/null; python g.py $1
n=${2:-60}; for i in $(seq $n); do sleep 1; [ "$(python g.py -c 'return wsState')" = done ] && break; done
python g.py -c 'return wsState .. "\n" .. table.concat(wsLog, "\n")'

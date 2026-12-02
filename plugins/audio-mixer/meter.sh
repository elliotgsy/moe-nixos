#!/bin/sh
# Level meter for the panel. Two modes:
#
#   meter.sh start KIND TOKEN TARGET   KIND is "in" or "out", TARGET a node name
#   meter.sh stop [KIND]               stop one meter, or both
#
# `start` records from TARGET (for "out", from what the device is playing) and
# prints one line every 50 ms: "TOKEN PEAK RMS", both 0 to 32767. The samples
# go from pw-record through od into awk and are gone once awk has the two
# numbers; no audio is stored, written to disk or sent anywhere.
#
# The panel cannot stop a command it started, so `start` leaves the pw-record
# process id in $XDG_RUNTIME_DIR/noctalia-audio-mixer/ and `stop` ends that
# process, which ends the rest of the pipeline. If Noctalia goes away first,
# the pipeline ends by itself on its next line.
#
# The stream carries node.link-group, which marks it as plumbing rather than
# an application recording. Noctalia's privacy indicator leaves such streams
# out, so opening the mixer does not announce "microphone in use" for its own
# meter. The stream is named "Level meter" from "Audio Mixer" so it is easy to
# recognise in pw-top or wpctl status.

dir="${XDG_RUNTIME_DIR:-/tmp}/noctalia-audio-mixer"

stop() {
  file="$dir/meter-$1.pid"
  [ -f "$file" ] || return 0
  pid=$(cat "$file" 2>/dev/null)
  rm -f "$file"
  case "$pid" in
    '' | *[!0-9]*) return 0 ;;
  esac
  # Only end what is still our recorder: the id may have been reused.
  if [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = "pw-record" ]; then
    kill "$pid" 2>/dev/null
  fi
}

case "$1" in
  start)
    kind="$2"
    token="$3"
    target="$4"
    case "$kind" in
      in) capture="" ;;
      out) capture="stream.capture.sink=true" ;;
      *) exit 2 ;;
    esac
    [ -n "$target" ] || exit 2
    mkdir -p "$dir" && chmod 700 "$dir"
    stop "$kind"
    {
      pw-record --target "$target" \
        -P "{ node.name=audio-mixer-meter-$kind node.link-group=audio-mixer-meter stream.monitor=true node.dont-reconnect=true $capture application.name=\"Audio Mixer\" media.name=\"Level meter\" }" \
        --format s16 --rate 16000 --channels 1 --latency 20ms --raw - 2>/dev/null &
      echo $! > "$dir/meter-$kind.pid"
      wait
    } | od -An -v -td2 | awk -v token="$token" -v window=800 '
      {
        for (i = 1; i <= NF; i++) {
          v = $i < 0 ? -$i : $i
          if (v > peak) peak = v
          squares += $i * $i
          n++
          if (n >= window) {
            printf "%s %d %d\n", token, peak, sqrt(squares / n)
            fflush()
            peak = 0; squares = 0; n = 0
          }
        }
      }'
    ;;

  stop)
    if [ -n "$2" ]; then
      stop "$2"
    else
      stop in
      stop out
    fi
    ;;

  *)
    echo "usage: meter.sh start in|out TOKEN TARGET | stop [in|out]" >&2
    exit 2
    ;;
esac

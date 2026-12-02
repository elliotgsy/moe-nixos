#!/bin/sh
# Reads the PipeWire graph for the service. Two modes:
#
#   watch.sh watch      follow the graph until PipeWire goes away
#   watch.sh meta ID    print the default devices and stream targets once
#
# `pw-dump --monitor` prints the whole graph once and then, on every change,
# an array holding just the objects that changed. jq reduces each object to
# the few fields the mixer uses and prints one object per line, followed by a
# {"t":"sync"} line after each array so the service knows a batch is complete.
#
# The metadata object is the exception: a change lists only the entries that
# changed and a removed entry is not listed at all, so the watch only reports
# that it changed and the service asks for all of it with `meta`.
#
# Nothing is written anywhere. Only pw-dump and jq run.

case "$1" in
  watch)
    pw-dump --monitor --no-colors 2>/dev/null | jq --unbuffered -c '
      def node:
        (.info.props // {}) as $p
        | ($p["media.class"] // "") as $class
        | select($class | test("^(Audio/(Sink|Source|Duplex)(/Virtual)?|Stream/(Output|Input)/Audio)$"))
        | (.info.params.Props // [] | map(select(.channelVolumes != null)) | .[0] // {}) as $props
        | {
            t: "node",
            id,
            class: $class,
            state: .info.state,
            name: $p["node.name"],
            desc: $p["node.description"],
            nick: $p["node.nick"],
            app: $p["application.name"],
            bin: $p["application.process.binary"],
            icon: $p["application.icon-name"],
            media: $p["media.name"],
            dev: $p["device.id"],
            serial: $p["object.serial"],
            monitor: $p["stream.monitor"],
            group: $p["node.link-group"],
            capsink: $p["stream.capture.sink"],
            vols: $props.channelVolumes,
            mute: $props.mute
          };

      def device:
        (.info.props // {}) as $p
        | select($p["media.class"] == "Audio/Device")
        | {
            t: "dev",
            id,
            name: $p["device.name"],
            desc: $p["device.description"],
            nick: $p["device.nick"],
            bus: $p["device.bus"],
            card: $p["api.alsa.card"],
            profile: (.info.params.Profile // [] | .[0].index),
            profiles: [.info.params.EnumProfile // [] | .[] | { i: .index, d: .description, a: .available }]
          };

      def link:
        { t: "link", id, o: .info["output-node-id"], i: .info["input-node-id"] };

      def metadata:
        select(.props["metadata.name"] == "default") | { t: "meta", id };

      (.[]
        | if .type == null then { t: "gone", id }
          elif .type == "PipeWire:Interface:Node" then node
          elif .type == "PipeWire:Interface:Device" then device
          elif .type == "PipeWire:Interface:Link" then link
          elif .type == "PipeWire:Interface:Metadata" then metadata
          else empty end),
      { t: "sync" }
    '
    # pw-dump exits when PipeWire restarts. The service starts a new watch.
    echo '{"t":"end"}'
    ;;

  meta)
    pw-dump --no-colors "$2" 2>/dev/null | jq -c '
      .[0]
      | {
          sink: ([.metadata[]? | select(.key == "default.audio.sink") | .value.name] | .[0]),
          source: ([.metadata[]? | select(.key == "default.audio.source") | .value.name] | .[0]),
          targets: [.metadata[]?
            | select(.key == "target.object" or .key == "target.node")
            | { s: .subject, k: .key, v: .value }]
        }
    '
    ;;

  *)
    echo "usage: watch.sh watch | meta ID" >&2
    exit 2
    ;;
esac

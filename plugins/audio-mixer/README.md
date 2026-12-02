# Audio Mixer

A mixer panel for PipeWire: volumes and device pickers, live level meters,
per-application volume and routing, sound card profiles, and the hardware
controls of audio interfaces (preamp gain, monitor mix, phantom power) that
PipeWire leaves alone.

## Plugin

| Field | Value |
| --- | --- |
| ID | `elliotgsy/audio-mixer` |
| Entries | Panel: `mixer`; bar widget: `volume`; service: `service` |

## Requirements

On `PATH` of the Noctalia process:

- `pipewire`, for `pw-dump`, `pw-record` and `pw-metadata`
- `wireplumber`, for `wpctl`
- `jq`
- `awk` and `od`, for the level meters
- `alsa-utils`, for `amixer`. Optional: without it the hardware controls are
  left out and everything else works.

## Usage

Open the panel:

```sh
noctalia msg panel-toggle elliotgsy/audio-mixer:mixer
```

`panel-open elliotgsy/audio-mixer:mixer apps` opens it on a given tab
(`mixer`, `apps` or `devices`).

To open it from the shell's own volume widget, bind the click:

```toml
[widget.volume.actions]
left = "panel-toggle elliotgsy/audio-mixer:mixer"
```

Or use this plugin's bar widget, `type = "elliotgsy/audio-mixer:volume"`:
click opens the mixer, right click mutes, the wheel changes the volume.

### Mixer

The default output and input. Each has a device picker, a volume slider and a
level meter with a peak marker; the reading turns to `CLIP` when a peak
reaches full scale.

Under the input, the panel names the applications recording from it. An
application recording from a *different* input is listed with a **Move here**
button, which covers the usual reason a microphone works everywhere but in
one program.

Below are the hardware controls of the sound cards behind the two devices:
sliders in decibels, switches and choices, as the driver offers them.
**Customise** lets you rename a control or a channel, hide the ones you do not
use, and choose whether the channels of a control move together.

### Apps

What is playing and recording, one entry per application: volume, mute, and
the device it uses. **Default device** lets it follow the default again.

### Devices

Every sound card with its profile (for example A2DP or headset for Bluetooth,
stereo or surround for a card), and each of its devices with volume, mute and
a star that makes it the default. Cards open and close; the ones holding a
default device start open.

## Settings

| Setting | Type | Default | Description |
| --- | --- | --- | --- |
| `hardware_controls` | `select` | `usb` | Which cards show hardware controls: `usb` interfaces, `all` cards, or `off`. |
| `restore_hardware` | `bool` | `false` | Write the hardware levels last set in the panel back when an interface appears and when Noctalia starts. For interfaces that forget them. |
| `meters` | `bool` | `true` | Level meters on the Mixer tab. |
| `amixer_path` | `string` | `amixer` | Name or full path of `amixer`. |

Bar widget:

| Setting | Type | Default | Description |
| --- | --- | --- | --- |
| `device` | `select` | `output` | Follow the default `output` or `input`. |
| `show_label` | `bool` | `true` | Show the percentage next to the glyph. |
| `step` | `int` | `5` | Percent of volume per wheel notch, 1 to 20. |

## IPC

```sh
noctalia msg plugin elliotgsy/audio-mixer:service all refresh
```

Re-reads the default devices and publishes the state again.

## Notes

- **Processes.** The service runs `pw-dump --monitor` piped into `jq` for as
  long as the plugin is enabled. The panel runs `wpctl`, `pw-metadata` and
  `amixer` when you change something, `amixer contents` every 1.5 seconds
  for the cards whose controls are on screen, and two `pw-record` pipelines
  while the Mixer tab is open.
- **Level meters and the microphone.** The input meter records from the
  default input while the Mixer tab is open. The samples are reduced to a
  peak number by `awk` and discarded; nothing is stored or sent. The stream
  is tagged `node.link-group`, so Noctalia's privacy indicator does not
  report the mixer's own meter as an application using the microphone. Turn
  `meters` off to never record.
- **Files.** `prefs.json` in the plugin's data directory holds the tab last
  used, the names and hidden state of hardware controls, and the last levels
  set. The meter keeps process ids in
  `$XDG_RUNTIME_DIR/noctalia-audio-mixer/` while it runs.
- **Network.** None.
- **Hardware controls** are whatever the kernel driver exposes, under the
  driver's names, which can be misleading: the Audient EVO 4 calls its preamp
  gain `Mic Playback Volume`. Rename them in **Customise**. Controls that
  PipeWire already drives, such as the master volume of an onboard card, are
  listed as well when `hardware_controls` is `all`.
- Moving a stream sets `target.object` in PipeWire's default metadata, which
  WirePlumber follows; the application's own device setting is not changed.
- **Scrolling.** A wheel turned over a slider adjusts the slider, in Noctalia
  panels generally. Where a tab is longer than the panel, scroll with the
  pointer over a name or a gap rather than over a slider.

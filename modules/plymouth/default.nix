{ config, lib, pkgs, inputs, ... }:

# The passphrase prompt as a copy of the login screen, then a status panel
# while booting and shutting down. Colours, wallpaper and corner rounding come
# from the greeter's settings.

let
  appearance = config.services.displayManager.noctalia-greeter.settings.appearance;
  color = appearance.palette;

  tabler = "${inputs.noctalia-greeter}/assets/fonts/tabler.ttf";
  # UTF-8 for the private-use code points in assets/fonts/tabler.json
  icons = {
    lock = "\\xee\\xab\\xa2"; # U+EAE2
    arrowRight = "\\xee\\xa8\\x9f"; # U+EA1F
    circleFilled = "\\xef\\x99\\xb1"; # U+F671
    sunrise = "\\xee\\xbc\\x9c"; # U+EF1C
    moon = "\\xee\\xab\\xb8"; # U+EAF8
    refresh = "\\xee\\xac\\x93"; # U+EB13
    hourglass = "\\xee\\xbe\\x93"; # U+EF93
  };

  # Plymouth has no UI scale, so the panel is drawn once per monitor scale and
  # the script picks by screen height
  sizes = [{ name = "100"; scale = 1.0; minHeight = 0; }] ++ map
    (m: {
      name = toString (builtins.floor (m.scale * 100 + 0.5));
      inherit (m) scale;
      minHeight = m.height;
    })
    config.monitors;

  modes = [
    { name = "boot"; icon = icons.sunrise; title = "Starting up"; }
    { name = "shutdown"; icon = icons.moon; title = "Shutting down"; }
    { name = "reboot"; icon = icons.refresh; title = "Restarting"; }
    { name = "other"; icon = icons.hourglass; title = "Please wait"; }
  ];
  round = x: builtins.floor (x + 0.5);

  # The login screen's own numbers, from layout() in its
  # src/greeter/greeter_surface.cpp, src/ui/style.h and src/ui/controls/input.cpp
  metrics = scale:
    let
      px = v: round (v * scale);
    in
    rec {
      border = lib.max 1 (round scale);
      # Half of what the border is wider than a pixel: strokes are centred
      # on their path, so this far in they land on whole pixels
      inset = (border - 1) / 2.0;
      radius = 12 * appearance.corner_radius_scale * scale;
      controlRadius = 6 * appearance.corner_radius_scale * scale;

      width = px 540;
      padding = px 16;

      iconY = px 24;
      iconSize = px 64;
      titleY = px 100;
      titleLine = px 22;
      titleFont = px 16;

      entryX = padding;
      entryY = px 144;
      entryHeight = px 36;
      buttonSize = entryHeight;
      entryWidth = width - 2 * padding - px 8 - buttonSize;
      buttonX = width - padding - buttonSize;
      buttonIcon = px 16;
      textInset = px 15;
      textFont = px 14;
      bulletFont = 14 * 0.82 * scale;
      bulletCell = px 11;
      maxBullets = (entryWidth - 2 * textInset) / bulletCell;
      cursorWidth = lib.max 1 (round (1.25 * scale));
      cursorHeight = px 18;

      height = entryY + entryHeight + padding;

      statusY = entryY + entryHeight + px 8;
      statusLine = px 16;
      statusFont = px 12;
      errorHeight = statusY + statusLine + padding;
      unitY = height - padding - statusLine;
      trackHeight = px 6;
      trackX = padding;
      trackY = unitY - px 10 - trackHeight;
      trackWidth = width - 2 * padding;
      segmentWidth = px 120;
    };

  # A rounded rectangle x y width height radius, as an ImageMagick -draw
  roundedRectangle = m: x: y: w: h: r:
    let
      f = toString;
    in
    "roundrectangle ${f (x + m.inset)},${f (y + m.inset)} ${f (x + w - 1 - m.inset)},${f (y + h - 1 - m.inset)} ${f r},${f r}";

  # A bar x y width height with round ends, as an ImageMagick -draw
  pill = x: y: w: h:
    let
      f = toString;
    in
    "roundrectangle ${f x},${f y} ${f (x + w - 1)},${f (y + h - 1)} ${f (h / 2.0)},${f (h / 2.0)}";
  renderSize = size:
    let
      m = metrics size.scale;
      f = toString;
    in
    ''
      mkdir ${size.name}

      magick -size ${f m.width}x${f m.height} xc:none \
        -strokewidth ${f m.border} \
        -fill '${color.surface_variant}' -stroke '${color.outline}' \
        -draw '${roundedRectangle m 0 0 m.width m.height m.radius}' \
        -fill '${color.surface}' -stroke '${color.primary}' \
        -draw '${roundedRectangle m m.entryX m.entryY m.entryWidth m.entryHeight m.controlRadius}' \
        -fill '${color.primary}' -stroke none \
        -draw 'roundrectangle ${f m.buttonX},${f m.entryY} ${f (m.buttonX + m.buttonSize - 1)},${f (m.entryY + m.entryHeight - 1)} ${f m.controlRadius},${f m.controlRadius}' \
        ${size.name}/card.png

      icon lock.png ${f m.iconSize} '${color.on_surface}' '${icons.lock}'
      centre ${size.name}/card.png lock.png 0 ${f m.iconY} ${f m.width} ${f m.iconSize}
      text title.png 'Noto Sans Bold ${f m.titleFont}px' '${color.on_surface}' 'Unlock disk'
      centre ${size.name}/card.png title.png 0 ${f m.titleY} ${f m.width} ${f m.titleLine}
      icon arrow.png ${f m.buttonIcon} '${color.on_primary}' '${icons.arrowRight}'
      centre ${size.name}/card.png arrow.png ${f m.buttonX} ${f m.entryY} ${f m.buttonSize} ${f m.entryHeight}

      magick -size ${f m.width}x${f m.errorHeight} xc:none \
        -strokewidth ${f m.border} \
        -fill '${color.surface_variant}' -stroke '${color.outline}' \
        -draw '${roundedRectangle m 0 0 m.width m.errorHeight m.radius}' \
        ${size.name}/card-error.png
      # All but the first panel's bottom edge, which would cross the new one
      magick ${size.name}/card.png -crop ${f m.width}x${f (m.entryY + m.entryHeight)}+0+0 +repage top.png
      magick ${size.name}/card-error.png top.png -composite ${size.name}/card-error.png
      text error.png 'Noto Sans ${f m.statusFont}px' '${color.error}' 'Wrong passphrase, try again'
      centre ${size.name}/card-error.png error.png ${f m.entryX} ${f m.statusY} 0 ${f m.statusLine}

      text placeholder.png 'Noto Sans ${f m.textFont}px' '${color.on_surface_variant}' 'Type passphrase'
      magick placeholder.png -channel A -evaluate multiply 0.68 +channel ${size.name}/placeholder.png
      icon ${size.name}/bullet.png ${f m.bulletFont} '${color.on_surface}' '${icons.circleFilled}'
      magick -size ${f m.cursorWidth}x${f m.cursorHeight} xc:'${color.primary}' ${size.name}/cursor.png

      ${lib.concatMapStrings (mode: ''
        magick -size ${f m.width}x${f m.height} xc:none \
          -strokewidth ${f m.border} \
          -fill '${color.surface_variant}' -stroke '${color.outline}' \
          -draw '${roundedRectangle m 0 0 m.width m.height m.radius}' \
          -fill '${color.surface}' -stroke none \
          -draw '${pill m.trackX m.trackY m.trackWidth m.trackHeight}' \
          ${size.name}/status-${mode.name}.png
        icon mode.png ${f m.iconSize} '${color.on_surface}' '${mode.icon}'
        centre ${size.name}/status-${mode.name}.png mode.png 0 ${f m.iconY} ${f m.width} ${f m.iconSize}
        text mode-title.png 'Noto Sans Bold ${f m.titleFont}px' '${color.on_surface}' '${mode.title}'
        centre ${size.name}/status-${mode.name}.png mode-title.png 0 ${f m.titleY} ${f m.width} ${f m.titleLine}
      '') modes}
      magick -size ${f m.trackWidth}x${f m.trackHeight} xc:none -fill '${color.primary}' \
        -draw '${pill 0 0 m.trackWidth m.trackHeight}' ${size.name}/progress.png
      magick -size ${f m.segmentWidth}x${f m.trackHeight} xc:none -fill '${color.primary}' \
        -draw '${pill 0 0 m.segmentWidth m.trackHeight}' ${size.name}/segment.png
    '';

  # #rrggbb as the three 0 to 1 numbers the script wants
  scriptColor = name: hex:
    let
      channel = offset: toString (lib.fromHexString (builtins.substring offset 2 hex) / 255.0);
    in
    ''
      ${name}.red = ${channel 1};
      ${name}.green = ${channel 3};
      ${name}.blue = ${channel 5};
    '';

  scriptSize = index: size:
    let
      m = metrics size.scale;
      entry = "sizes[${toString index}]";
    in
    ''
      ${entry}.dir = "${size.name}";
      ${entry}.min_height = ${toString size.minHeight};
      ${entry}.entry_x = ${toString m.entryX};
      ${entry}.entry_y = ${toString m.entryY};
      ${entry}.entry_height = ${toString m.entryHeight};
      ${entry}.text_inset = ${toString m.textInset};
      ${entry}.bullet_cell = ${toString m.bulletCell};
      ${entry}.max_bullets = ${toString m.maxBullets};
      ${entry}.message_font = "Noto Sans ${toString m.statusFont}px";
      ${entry}.message_margin = ${toString m.padding};
      ${entry}.track_x = ${toString m.trackX};
      ${entry}.track_y = ${toString m.trackY};
      ${entry}.track_width = ${toString m.trackWidth};
      ${entry}.unit_y = ${toString m.unitY};
      ${entry}.unit_height = ${toString m.statusLine};
    '';

  scriptHeader = pkgs.writeText "abyss-header.script" ''
    ${scriptColor "surface" color.surface}
    ${scriptColor "muted" color.on_surface_variant}
    ${lib.concatImapStrings (position: scriptSize (position - 1)) sizes}
  '';

  theme = pkgs.runCommand "plymouth-theme-abyss"
    {
      nativeBuildInputs = [ pkgs.imagemagick ];
      FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.noto-fonts ]; };
    }
    ''
      export XDG_CACHE_HOME=$TMPDIR

      # text <file> <font> <colour> <words>
      text() {
        magick -background none pango:"<span font_desc='$2' foreground='$3'>$4</span>" "$1"
      }
      # icon <file> <size> <colour> <character>, cut down to what is drawn
      icon() {
        magick -background none -fill "$3" -font ${tabler} -pointsize "$2" \
          label:"$(printf "$4")" -trim +repage "$1"
      }
      # centre <onto> <image> <x> <y> <width> <height>: the image in the
      # middle of that box; a width of 0 keeps it at x
      centre() {
        local size x=$3
        size=($(magick identify -format '%w %h' "$2"))
        if [ "$5" -gt 0 ]; then
          x=$(( $3 + ($5 - size[0]) / 2 ))
        fi
        magick "$1" "$2" -geometry +$x+$(( $4 + ($6 - size[1]) / 2 )) -composite "$1"
      }

      theme=$out/share/plymouth/themes/abyss
      mkdir -p $theme
      cd $TMPDIR

      ${lib.concatMapStrings renderSize sizes}
      ${lib.concatMapStrings (size: "mv ${size.name} $theme/\n") sizes}

      # No larger than the largest monitor: it is read from the boot partition
      magick ${appearance.wallpaper.path} -resize '3840x2160^>' \
        -gravity center -extent '3840x2160>' -strip $theme/wallpaper.png

      cat ${scriptHeader} ${./abyss.script} > $theme/abyss.script

      cat > $theme/abyss.plymouth <<EOF
      [Plymouth Theme]
      Name=Abyss
      Description=The disk passphrase and boot status on a copy of the login screen
      ModuleName=script

      [script]
      ImageDir=$theme
      ScriptFile=$theme/abyss.script
      EOF
    '';
in
{
  imports = [ ../monitors.nix ];

  boot.plymouth = {
    enable = true;
    theme = "abyss";
    themePackages = [ theme ];
    font = "${pkgs.noto-fonts}/share/fonts/noto/NotoSans.ttf";
    extraConfig = ''
      # Wait up to eight seconds for the graphics driver before falling back to
      # the firmware's screen
      # The script does its own scaling
      DeviceScale=1
    '';
  };

  # The highest resolution the firmware has, instead of 1024x768
  boot.loader.systemd-boot.consoleMode = "max";

  boot.consoleLogLevel = 3;
  boot.kernelParams = [ "quiet" "udev.log_level=3" "systemd.show_status=auto" ];
}

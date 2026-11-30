# "Abyss": a dark palette taken from wallpapers/wallpaper0.png.
#
# The painting is warm canyon rock under a magenta haze, with pale lilac
# flowers in the foreground and plum shadows wherever the light does not
# reach. Those four things are the palette:
#
#   surfaces   the plum shadows, nearly black so the wallpaper glows through
#              the translucent panels instead of fighting them
#   primary    the magenta haze, lifted to an orchid pink that reads on dark
#   secondary  the amber of the cliffs, the lantern light and Riko's hair
#   tertiary   the lilac of the flowers
#
# This is Noctalia's palette format, written out as
# ~/.config/noctalia/palettes/Abyss.json by noctalia.nix. Every app that is
# themed takes its colours from Noctalia, so this file is the one place to
# change a colour.
# https://docs.noctalia.dev/noctalia/theming/palette/
let
  plum = "#171019"; # deepest shadow
  plumRaised = "#251a29"; # cards, title bars
  plumLine = "#4d3b55"; # borders and separators
  petal = "#f3e6ee"; # text: white with a breath of pink
  petalDim = "#cdb6c6"; # secondary text

  orchid = "#f29bcf";
  amber = "#f4b76b";
  lilac = "#b7a5f7";
  coral = "#ff7a85"; # the red markings on the creatures
  moss = "#9fd8a3"; # grass in the foreground
  sky = "#8eaaf9"; # the strip of sky, top left
  mist = "#7fd6cf"; # the teal in that same sky
in
{
  version = 2;
  base = "Abyss";

  dark = {
    primary = orchid;
    on_primary = "#45112f";
    secondary = amber;
    on_secondary = "#432705";
    tertiary = lilac;
    on_tertiary = "#24175a";
    error = coral;
    on_error = "#4a0d15";

    surface = plum;
    on_surface = petal;
    surface_container = plumRaised;
    on_surface_variant = petalDim;
    outline_variant = plumLine;
    shadow = "#08050a";

    # Rows and buttons under the pointer light up lilac
    hover = lilac;
    on_hover = "#24175a";

    terminal = {
      background = plum;
      foreground = petal;
      cursor = orchid;
      cursor_text = plum;
      selection_bg = "#5a3a57";
      selection_fg = petal;
      normal = {
        black = plumRaised;
        red = coral;
        green = moss;
        yellow = amber;
        blue = sky;
        magenta = orchid;
        cyan = mist;
        white = "#dccbd6";
      };
      bright = {
        black = "#6b5674";
        red = "#ffa0a8";
        green = "#bfe8c0";
        yellow = "#f9d199";
        blue = "#b3c6ff";
        magenta = "#f8bbe0";
        cyan = "#a8e8e2";
        white = "#fff5fb";
      };
    };
  };
}

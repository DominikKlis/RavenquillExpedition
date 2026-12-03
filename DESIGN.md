# Design: it looks like Blizzard's UI

Every window, panel and control in the suite should feel like part of the game.

- **Copy first.** Before designing or building a window, find the Blizzard frame that does a similar job and copy its
  layout, sizes, fonts and atlases.
- **Inherit Blizzard templates** where they exist. Rebuild a template with its own atlases and sizes only when it
  brings behaviour we can't use (spell buttons, secure code).
- **Invent a component only when no Blizzard one fits**, and build it from Blizzard atlases and fonts too.
- No CSS or hand-drawn imitations, and no textures cropped from screenshots.

## Use components the way Blizzard does

Pick a component the way Blizzard would for the same job, and look at how Blizzard's own windows use it. A control
should mean in our windows what it means in theirs.

## The game files are the reference

`RavenquillExpedition/dev/preview/art.py` and its `casc` module read atlases, textures, fonts and FrameXML from the
installed client (`wowf`). Forever loads the `Camelot` variants of Blizzard's addons (for example
`Interface/AddOns/Blizzard_ProfessionsBook/Camelot/`) and the `-c60` atlases. FrameXML gives the exact sizes,
anchors and fonts.

Mockups in `designs/` use the extracted textures and the FrameXML sizes.

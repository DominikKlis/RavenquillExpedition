# Design: it looks like Blizzard's UI

Every window, panel and control in the suite should feel like part of the game.

- **Copy first.** Before designing or building a window, find the Blizzard frame that does the same job and copy its
  layout, sizes, fonts and atlases.
- **Inherit Blizzard templates** where they exist: `ButtonFrameTemplate`, `UIPanelButtonTemplate`,
  `PanelTabButtonTemplate`, side tabs, rank bars and so on. Rebuild a template with its own atlases and sizes only when
  it brings behaviour we can't use (spell buttons, secure code).
- **Invent a component only when no Blizzard one fits**, and build it from Blizzard atlases and fonts too.
- No CSS or hand-drawn imitations, and no textures cropped from screenshots.

## Tabs

- Bottom tabs (`PanelTabButtonTemplate`) switch a window's main views.
- Side tabs (`common-sidetab`) switch icon categories, as in the spellbook and the `/rq` overview.
- Text tabs inside a frame are for two or three short sub-views.

## The game files are the reference

`RavenquillExpedition/dev/preview/art.py` and its `casc` module read atlases, textures, fonts and FrameXML from the
installed client (`wowf`). Forever loads the `Camelot` variants of Blizzard's addons (for example
`Interface/AddOns/Blizzard_ProfessionsBook/Camelot/`) and the `-c60` atlases. FrameXML gives the exact sizes,
anchors and fonts.

Mockups in `designs/` use the extracted textures and the FrameXML sizes.

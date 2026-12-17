# Lumen UI

A dark, rounded Roblox UI library. Layout from the Neverlose CS2 "Recurrence" ClickGui,

```lua
local Lumen = require(game.ReplicatedStorage.Lumen)

local Window = Lumen:CreateWindow({
	Title = "Lumen", Subtitle = "Lifetime", Icon = "grid",
	Sidebar = true,                       -- false = no selection column, tabs in the top bar
	ToggleKey = Enum.KeyCode.RightShift,
	Profile = { Name = "you", Status = "Lifetime", Menu = { ... } },
})
local Tab = Window:AddTab({ Name = "Players", Icon = "rbxassetid://...", Category = "Common" })
local Section = Tab:AddSection({ Title = "Player", Side = "Left" })

local t = Section:AddToggle({ Name = "Enabled", Default = true, Flag = "enabled", Callback = print })
t:AddColorPicker({ Default = Color3.new(1, 1, 1) })
t:AddKeybind({ Default = Enum.KeyCode.F })
local more = t:AddSettings()             -- the "..." button → popover
more:AddSlider({ Name = "Radius", Min = 0, Max = 100 })
```

Run the showcase with Rojo (`rojo serve`) or paste `src/Lumen.lua` into a ModuleScript
named `Lumen` in ReplicatedStorage and `src/Example.client.lua` into a LocalScript.

## Icons
`Icon` accepts an asset (`"rbxassetid://123"`, a number, `rbxthumb://…`) or a built-in
icon name: `chevron-down`, `chevron-up`, `chevron-left`, `chevron-right`, `updown`, `dots`,
`check`, `plus`, `x`, `search`, `grid`, `dot`, `bell`, `keyboard`, `trash`, `reset`, `edit`,
`palette`, `gear`, `eye`, `save`, `star`, `info`, `copy`.

The built-ins are [Font Awesome Free](https://fontawesome.com) 6.7.2 solid icons
(CC BY 4.0). Their SVG paths are stored in the module (`FA_ICONS`) and drawn at runtime into one
EditableImage sheet (64 px sprites, 4× subsampled, drawn the first time each icon is used),
so there is nothing to upload. Add your own with
`Lumen.AddIcon(name, viewBoxWidth, viewBoxHeight, svgPath)`: copy the `viewBox` and `d` of any
single-path SVG, for example another Font Awesome icon. Where EditableImage isn't available, the
original 13 icons fall back to the uploaded sheet ([SVG](assets/LumenIcons.svg),
`rbxassetid://126708391077669`).

## Window
| Option | Default | |
|---|---|---|
| `Title`, `Subtitle`, `Icon` | | brand |
| `Sidebar` | `true` | `false` hides the selection column |
| `Size`, `Position`, `Scale` | 780×540 / 600×520 | |
| `ToggleKey` | RightShift | |
| `Profile` | | `{ Name, Status, Avatar, Callback, Menu }` footer + context menu |
| `Search` | `true` | search box filters rows on the current tab |
| `TabSwap` | `true` | no-sidebar mode: selected tab shows icon + label |
| `Theme`, `Font` | | applied before building |
| `NotificationPosition` | `"BottomLeft"` | or `"BottomRight"`; toasts live in their own ScreenGui (`<Name>Notifications`, DisplayOrder − 2), under the window and the HUD widgets |
| `ThemeEditor` | `true` | adds **Theme** to the profile menu; `false` hides it |
| `Parent` | PlayerGui | |

Methods: `AddTab`, `AddCategory`, `SelectTab`, `AddTopbarButton{Icon, Tooltip, Callback}`, `OpenThemeEditor(anchor?)`, `AddHotkeys{...}`,
`Notify{Title, Content, Duration, Icon, Color}`, `ContextMenu(def, anchor)` (items: `Text, Icon, Value, Callback, Submenu, Panel, Color`),
`SetVisible`, `Toggle`, `SetTitle`, `Destroy`.

Notifications are compact one-line toasts styled after the Recurrence "Nontification": a
popup-toned squircle pill (`Theme.Notification` / `NotificationTransparency`) with Lumen's
outline and a soft dark glow, a 2×21 grey-blue bar with the same fade as the Figma (`Theme.NotificationIndicator`), an icon, an optional bold `Title`,
then `Content` in muted text. They stack
from the bottom-left (newest at the bottom), slide and fade in, and close on click or after
`Duration` (4 s). `Icon = false` hides the icon; `Color` tints bar and icon. Long messages
truncate at 440 px. `Notify` returns `{ Close, Frame }`.

`Tab:AddSection{ Title, Side = "Left" | "Right" }` (tabs take `Columns = 1 | 2`).

## Elements
Every element accepts `Name`, `Icon`, `Description`, `Tooltip`, `Flag`, `Callback`
and returns an object with `:Set(v)`, `:Get()`, `:OnChanged(fn)`, `:SetVisible(b, instant?)`,
`:Hide(instant?)`, `:Show(instant?)`, `:SetText(s)`, `:Destroy()`.

`Hide` / `Show` (and `SetVisible`) animate: the row fades out while its space closes, so
everything below slides up to fill the gap (0.24 s), and `Show` reverses it. Only the space
animates; the row's content never resizes. Pass `true` to skip the animation. Sections have the
same three methods (`Section:Hide()` collapses the whole card). A button inside a shared
`AddButtons` row, a key pill or a colour swatch attached to a row just toggles itself.

| Method | Extra options |
|---|---|
| `AddToggle` | `Default`, `TrackSize`, `KnobSize` (Vector2: pill knobs), `KnobCorner`, `Stretch` (opt-in, default 0), `Binds` (`false` turns off the right-click menu) |
| `AddSlider` | `Min`, `Max`, `Increment`, `Default`, `Suffix`, `Layout = "Stacked" \| "Inline"`, `Width`, `ThumbSize` (Vector2: long thumbs), `ThumbCorner`, `TrackHeight`, `Binds` (`false` turns off the right-click menu) |
| `AddDropdown` | `Options` (strings or `{Text, Icon}`), `Default`, `Multi`, `Width`, `MaxVisible`, `Chevron` (rotating chevron instead of ⇅), `Placeholder`, `Binds` (`false` turns off the right-click menu; multi-selects have none); `:SetOptions(list)` |
| `AddButton` | `Style = "Primary" \| "Secondary" \| "Ghost"`, `Color` / `TextColor` (custom fill / label colour; `:SetColor(c, tc)`), `Icon`, `IconRight`, `Toggle`, `Pill`, `Height` |
| `AddToggleButton` | button that stays on after a click |
| `AddButtons{ {...}, {...} }` | several buttons sharing a row (icon-only if no `Name`) |
| `AddImageButton` | `Image`, `Height`, `Width`, `ScaleType` |
| `AddSegmented` | `Options` (strings or `{Text, Icon}`), `Default`, `Fill`, `Swap`, `Height`. Set `Header = true` to place a compact switcher beside the section title. |
| `AddChips` | multi-select pills, `Options`, `Default`, `Multi` |
| `AddColorPicker` | `Default`, `Transparency`, `SwatchSize` (default 20), `Presets` (list of Color3), `MaxPresets` (15). Click `+` to save the current colour, click a preset to apply it or right-click to remove it. Supports `el:AddPreset(c)` and `el.Presets`. |
| `AddKeybind` | `Default`, `Mode = "Toggle" \| "Hold" \| "Always"`, `ChangedCallback` |
| `AddTextbox` | `Placeholder`, `Default`, `Width`, `Numeric`, `Live`, `EnterOnly`, `BoxIcon` |
| `AddLabel`, `AddParagraph{Title, Content}`, `AddDivider` | |

Row attachments: `element:AddColorPicker{}`, `element:AddKeybind{}`, `element:AddSettings{Title, Width}`.

**Bind options (right-click a switch, slider or dropdown):** a menu with its key binds,
**New Bind** and **Reset** (back to `Default`). Each bind opens a panel with:
- **Key** — click, then press a key or mouse button (Esc clears)
- **Mode** — `Toggle`: the first press sets *Value*, the next press goes back (a switch flips
  to the opposite; a slider or dropdown returns to what it was before) ·
  `Hold`: *Value* while held, the previous value on release
- **Value** — what the bind sets: on/off for a switch, a number (slider) for a slider, an
  option (dropdown) for a dropdown. A new bind starts at the element's current value.
- **Remove bind**

From code: `toggle:AddBind{ Key = "G", Mode = "Hold", Value = true }`,
`slider:AddBind{ Key = "X", Value = 500 }`, `dropdown:AddBind{ Key = "N", Value = "Neon" }`,
`el:RemoveBind(b)`, `el:SetBinds{...}`, `el.Binds`, `el:OpenOptions()`. Slider and dropdown binds
show in the HotKeys widget as `Name Value` (e.g. "Material Neon"), lit while the element sits at
that value. Binds of flagged elements are saved by `SaveConfig` / restored by `LoadConfig`
(under `__binds`).

Pass `Transparency = 0` to show the opacity slider with an opaque initial colour.
Dragging left reaches full transparency (`1`) and reveals the checkerboard in both
swatches. With the slider enabled, `Callback` and `:OnChanged()` receive
`(color, transparency)`. Use `:Set(color, transparency)` and `:Get()` to set or
read both values.

## Look
- **Squircles** — the window, cards, popups, rows and controls use anti-aliased
  9-slice `EditableImage`s cached per radius at 2× resolution. The corner exponent
  is 2.95. Colour swatches keep their own shape (exponent 3) at 4× resolution.
  `Theme.Squircle = false` (or no EditableImage access) falls back to `UICorner`.
- **Tones** — the sidebar (`Theme.Sidebar`, `Theme.SidebarTransparency`) matches
  the section cards over the darker page (`Theme.Background`,
  `Theme.BackgroundTransparency`). Each pane has its own fill. Section cards
  use `Theme.Card`, `Theme.CardTransparency` and a top-lit edge
  (`Theme.CardStrokeTransparency`). `Theme.CardShadow` controls the soft inset
  have a crisp 1px squircle outline on all sides (brightest at the top).
  Shadows on small controls (switches, dropdowns, segmented, picker thumbs) are
  scaled by `Theme.ControlShadowStrength` (default 0.4).
- **Slider thumb glow** — hovering or dragging fades in a faint accent `UIShadow`
  around the thumb (62% / 45% transparent, 2px spread; nothing changes size).
- **Popups** stay mostly solid (`Theme.PopupTransparency` 0.08): `UIBlur` does not
  blur GUI underneath, so a see-through list shows the rows behind it.
  Sidebar, footer and top bar dividers have a subtle shadow.
- **Colour picker** — [LumenPicker.png](assets/LumenPicker.png) is the 4× texture
  uploaded as `rbxassetid://92340444609974`. It contains the value gradient,
  hue strip and opacity mask. The picker tints the value gradient in one layer
  to keep the rounded corners clean. It uses native Roblox controls while the
  texture loads, when access is unavailable or when `Theme.Squircle = false`.
- **Blur** — `Theme.BlurStrength` defaults to `Enum.UIBlurStrength.Light` on the
  window. Cards share the window blur. `Theme.PopupBlurStrength` defaults to
  `Enum.UIBlurStrength.Medium` on popups, tooltips and notifications.
  Set `Theme.Blur = false` to disable it.
- **No Size or UIScale animations anywhere** — popups/tooltips fade + slide, buttons darken on
  press, the window slides in. `CreateWindow{ Scale = 0.9 }` is a static scale only.
  The window, its popups, tooltip and notifications all use that scale; row
  labels and scroll canvases are measured in layout units, so nothing is offset
  or over-scrolls at `Scale ≠ 1`.
- **Insets** — the ScreenGui ignores the top-bar inset (`ScreenInsets = None`); all
  pointer math is done in `AbsolutePosition` space, so drags, popups and tooltips line
  up with or without the Roblox top bar.
- Single dropdowns open macOS-style: the picked item sits exactly over the control and the
  list unfolds outward from it (a soft transparency mask, not a resize); closing is a quick
  fade. Below-the-control dropdowns unfold downward.

## Theme & config
```lua
Lumen:SetAccent(Color3.fromRGB(75, 125, 254))      -- Neverlose blue, live
Lumen:SetTheme({ Background = Color3.fromRGB(8, 12, 16), Dividers = false })
local json = Lumen:SaveConfig()                      -- every element with a Flag
Lumen:LoadConfig(json)
print(Lumen.Flags.enabled)
```

### Config files (`Lumen_file.lua`)
`src/Lumen_file.lua` is the executor build: the same library plus saving through the executor
file system (`writefile`, `readfile`, `isfile`, `isfolder`, `makefolder`, `listfiles`,
`delfile`). Everything lives under `Lumen.Folder` (default `"Lumen"`) in the executor workspace:

| Path | Contents |
|---|---|
| `Lumen/configs/<name>.json` | `Lumen:SaveConfig()` output |
| `Lumen/themes/<name>.json` | one custom theme each, written as you edit, rename or delete it |
| `Lumen/theme.txt` | the selected theme, applied when the first window opens |
| `Lumen/autoload.txt` | the config to load on start |

```lua
local Window = Lumen:CreateWindow({ Title = "Lumen", ConfigFolder = "MyHub" }) -- or Lumen:SetFolder("MyHub")
local Settings = Window:AddTab({ Name = "Settings" }):AddSection({ Title = "Configs" })
Settings:AddConfigManager() -- name box, config list, Save / Load / delete / refresh, "Load on start"

Lumen:SaveConfigFile("legit")      -- true | false, reason
Lumen:LoadConfigFile("legit")
Lumen:DeleteConfigFile("legit")
print(Lumen:ListConfigs())         -- { "legit", "rage" }
Lumen:SetAutoLoad("legit")         -- nil clears it; Lumen:GetAutoLoad()
-- last line of the script, once every element exists:
Lumen:LoadAutoLoad()
```
Names are cleaned to letters, digits, spaces, `-` and `_` (max 60), so a name can't leave the
folder or pick another extension. `Lumen.FileSystem` is `false` where those functions don't
exist (plain Roblox / Studio): the file calls then return `false`, and `AddConfigManager` shows
a short note instead of the controls. The rows it adds have no flags, so they're never saved
into the configs.

### Themes
Profile menu → **Theme** lists the themes, each with a preview of its background, section and
accent colours. Click one to apply it live. The built-in presets are **Lumen** (the colours the
first window opened with), **Midnight**, **Rose**, **Mint** and **Amber**.

**New theme** copies the current colours into a custom theme ("Custom 1", …) and opens its
editor: a name field, then a colour picker per theme colour (Accent, Background, Sidebar,
Sections, Controls + hover, Segmented, Popups, Notifications, HotKeys (`Widget`, with opacity)
and HotKeys chips (`WidgetChip`), Text, Secondary/Muted text,
Outlines, Switch off, Switch knob). Surface colours also get an opacity slider. Edits apply
live and are stored in that theme. Custom themes have edit and delete buttons in the list;
deleting the active one switches back to the first theme.

```lua
Lumen:AddTheme("Ocean", { Accent = Color3.fromRGB(0, 170, 255), Background = Color3.fromRGB(6, 12, 18) })
Lumen:ApplyTheme("Ocean")
print(Lumen.ThemeName, Lumen:GetThemes())
Lumen:RemoveTheme("My theme") -- custom themes only
```
`AddTheme(name, colors, custom?)` only needs the keys that differ from Lumen's defaults; pass
`custom = true` to make it editable in the panel. `SaveConfig` stores the selected theme and every
custom theme (`__themes`) and `LoadConfig` restores them; older configs with only `__theme`
still load. Without a profile footer, call `Window:OpenThemeEditor(anchorOrPosition)`.

### HotKeys widget
```lua
local hk = Window:AddHotkeys({ Title = "HotKeys", Position = UDim2.fromOffset(16, 300) })
```
A HUD list in Lumen's chip style that works like the starstruck keybind list in its
backgroundless mode: only the title has a box (the "HotKeys" header pill); the rows run under it
from one edge of the header to the other, a key chip (`F`, `LCTRL · hold`) on the left and
a name chip on the right. It collects every keybind in the window: `toggle:AddKeybind{}`,
binds added from a switch's right-click menu, and standalone `AddKeybind` rows (pass
`Hotkeys = false` to leave one out, e.g. the menu key).

- Menu closed: only binds whose feature is on are listed; with none, the whole widget fades out
  (`HideWhenEmpty = false` keeps the header).
- Animations (same logic as starstruck): each row eases in/out over 0.2 s (smoothstep);
  arriving rows slide in 12 px from the left while fading, leaving rows only fade, and the
  rows below close up as one leaves. The header is as wide as the widest row (name chip + key
  chip + 18 px, min 120 px) and glides to a new width, so a longer bind widens the header and
  the gap between the chips; nothing stretches. The widget fades as a whole (following the
  menu's fade when it's only there for the menu), and a list that is only now appearing
  arrives in one piece.
- Menu open: every bind is listed, inactive ones dimmed, and the widget can be **dragged**. While
  dragging it lifts above the menu, a faint 20px grid appears, and it snaps to the screen margins
  and centre lines, the menu window's edges and (magnetically) the grid; accent guide lines show
  which edge it snapped to. It can't be moved while the menu is closed.
- Options: `Title`, `Icon`, `Position`, `ShowAllWhileOpen` (default `true`), `HideWhenEmpty`, `Moved(pos)`.
- Methods: `:SetVisible(bool)`, `:SetPosition(UDim2|Vector2)`, `:GetPosition()`, `:Refresh()`, `:Destroy()`.
- Positions are saved by `SaveConfig` (under `__widgets`) and restored by `LoadConfig`.
- Follows the theme live (`Notification` header, `Control` chips, `Accent` icon and guides).

### Live theme changes
`SetTheme`, `ApplyTheme` and the theme editor recolour everything immediately: themed properties update,
and anything that was painted with an old theme colour (icons, labels, hover states, selected
chips) is moved to the new one. Colours shared by several keys (white strokes and knobs) are
left to their themed properties.

### Popups and hover
Roblox fires `MouseEnter` on everything under the cursor, even GUI covered by a popup. Lumen
routes all hover effects (rows, buttons, tooltips, slider glow…) through a popup-aware layer:
anything under an open popup stops looking hovered and picks back up when uncovered. Menus
use hover intent: crossing other items on the way into an open submenu/panel doesn't close it.
Font: Inter from the Creator Store (`rbxassetid://12187365364`). Neverlose uses Mukta,
which Roblox doesn't ship; set `Theme.FontFamily` (or `CreateWindow{ Font = ... }`) to
`rbxasset://fonts/families/GothamSSm.json` / `BuilderSans.json` for a built-in family.

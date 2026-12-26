# Scrollable main grid with section-based widgets

New widgets are sections in the main bento grid, not tiles or separate pages, so they remain glanceable, reorderable and toggleable in Customize. Because the panel caps content height (~780 units), `mainColumn` is wrapped in a `Flickable` capped at `Style.space(700)` with `TouchpadScroll`, and transitions target `mainFlickable` instead of `mainColumn`.

## Consequences

- `normalizeLayoutConfig` inserts newly introduced sections before `actions` when migrating older configs, keeping the footer at the bottom by default.
- Main-page keyboard shortcuts are ignored while a widget text field (Obsidian/Todoist) has focus.
- Each card sets its own `implicitHeight` from its content Column, like existing cards.

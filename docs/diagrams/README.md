# Diagrams

Edit the `.excalidraw` files in [excalidraw.com](https://excalidraw.com). Render with the [Excalidraw CLI](https://github.com/excalidraw/cli): `excalidraw check <file>`, then `excalidraw render <file> --theme light|dark --out <name>.svg|<name>-dark.svg`.

## Color standard

All diagrams use the same color for the same role. Fill and stroke come from the Excalidraw palette.

| Role | Use for | Fill | Stroke |
|---|---|---|---|
| Author | you, people, input files | `#a5d8ff` | `#1971c2` |
| Check | offline checks, rules, policy | `#d0bfff` | `#6741d9` |
| Plan | CI plan, modules, process | `#99e9f2` | `#0c8599` |
| Apply | apply, result, Claude Platform org | `#b2f2bb` | `#2f9e44` |
| Operate | every day, drift, monitoring | `#ffd8a8` | `#e8590c` |
| Decision gate | a yes/no step, a person approves | `#ffec99` | `#f08c00` |
| Blocked | fail, blocked, nothing applied | `#ffc9c9` | `#e03131` |
| External / note | other products, notes | `#e9ecef` | `#868e96` |
| Group | a box around other boxes (dashed) | `#f8f9fa` | `#868e96` |

Arrows are `#1e1e1e`. Use green `#2f9e44` for a pass path and red `#e03131` for a blocked path.

---
"mirage": minor
---

MirageKit: `DisplayInfo` carries its `frame` in the Mac's arrangement, hosts report the pointer with `WireMessage.pointer`, and `DisplayArrangement` locates the pointer and finds the display past an edge. Both additions are optional on the wire; apps that switch over `WireMessage` exhaustively need a case for `.pointer`.

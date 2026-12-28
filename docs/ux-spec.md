# Inspector interaction notes

The inspector uses Material 3 with a restrained neutral surface, indigo selection,
readable method/status pills, monospace metadata and text labels for status meaning.
Theme factories provide light and dark variants. Keyboard focus and tooltips use
standard Flutter controls.

The desktop breakpoint is 1,000 logical pixels. The list pane can be resized within
bounded widths. On smaller screens, selecting a record pushes a detail route; the
route reads the same session and reports clearing/eviction rather than keeping a
stale record silently. Detail tabs preserve the selected record's JSON explorer
state across tab switches. Long URLs can scroll within three lines; constrained
heights and large text allow the details to scroll without a flex overflow.

Traffic search is debounced 150 ms. Status chips are horizontally scrollable;
method/host/slow/body-search filters live in a sheet. The slow threshold is selectable
from 100 ms to 10 seconds. Active filters have removable
chips and a reset action. Empty, paused, pending, no-results and evicted states are
explicit. Timeline order is newest first. Selection persists while filtering hides
it and returns when filters are cleared.

JSON search is debounced 120 ms. Matches can be inside collapsed branches; selecting
a match reveals ancestors and scrolls to it. The path bar is copyable. Tree actions
include expand-all, collapse-all, wrapping and copy. The default is fully expanded
pretty JSON with quoted keys, indentation, braces/brackets and commas. Clicking a
line selects it; only the chevron collapses it. Long values wrap by default. Each node has copy
value/subtree, key, JSONPath and JSON Pointer actions. Arrow keys navigate the
focused tree; Ctrl/Cmd+C copies the selected value. Recognizer icons open details;
Base64 and JWT decoding use explicit actions. JWT details show header/claims and
local/UTC token times with an unverified-signature label. Authorization headers also
have a Decode JWT action. Redacted markers cannot be restored or decoded.

The session menu exports JSON using the capture policy through a selectable preview and clipboard.
The detail menu copies URL, JSON or POSIX cURL. Clipboard failures show a message.
A privacy reminder explains that ordinary personal/business data can still remain.
Export and clear do not initiate network traffic. Pausing capture does not pause Dio.

Actual renderer captures are in docs/images. Automated widget tests cover both
themes, 320px with 2× text scaling, mobile navigation, desktop details, filters,
clipboard, JSON search and keyboard interaction. Manual browser and native-device
validation is tracked separately in PROGRESS.md.

# Interaction notes

Dev Rig is a sheet over the app, which stays visible and dimmed at the top, so it's clear that
the app is still there. It closes by dragging the handle or the title bar down on any page, by
tapping the app above it, or with the button on its first page. Further down, drags belong to the
page. If a menu or another sheet is in front, only the handle closes Dev Rig. The app can be used
as soon as the sheet starts to leave.

The first page lists the tools. An arrow marks those that open a page. The version of Dev Rig is a
footnote at the bottom, with its name, so it isn't taken for the version of the app.

The inspector uses Material 3 with a restrained neutral surface, indigo selection,
readable method/status pills, monospace metadata and text labels for status meaning.
Theme factories provide light and dark variants. Keyboard focus and tooltips use
standard Flutter controls.

The desktop breakpoint is 1,000 logical pixels. The list pane can be resized within
bounded widths. On smaller screens, selecting a record pushes a detail route; the
route reads the same session and reports clearing/eviction rather than keeping a
stale record silently.

Each detail tab is one scroll view that starts with the summary (method, status, URL,
time) and the tabs. The summary scrolls away and the tabs stay pinned, with a back
button on phones. Swiping changes tabs. While swiping, headers of neighbouring tabs
line up, so the header looks like it stands still. Tabs keep their scroll position,
selection and expanded nodes. Tapping the current tab scrolls to the top.

The traffic list is one scroll view as well. Only its title bar stays, with the pause
button and session menu; the title shrinks and rows fade out under it. Tapping the title,
or the status bar on iOS, scrolls to the top. The recording state, counts and active
filters scroll away. Rows have no dividers. Paths line up behind the method column, which
is as wide as the longest method in the list. The desktop list pane is the same page.

A floating bar has everything that changes the list. Its buttons are tinted and show
their value while they do:

- **Search** opens a field in the bar, debounced 150 ms. It closes when it loses focus
  and the search stays. A Bodies toggle includes captured body previews.
- **Filter** opens a sheet with status, method, host and minimum duration. Values of one
  kind add up, different kinds narrow down. Options show how many requests have them;
  method and host only appear when there is more than one. The list updates behind the
  sheet. Active filters are tags above the list, and tapping one removes it.
- **Show as** switches between Timeline, Endpoints and Paths. These are shapes of the same
  requests rather than tabs, so groups start open and the request at the top stays in
  view. The options stay up to compare them and close on scroll. In a group, a request is
  one line with only what the heading doesn't say. Folders that hold a single folder
  share a row.

Requests that arrive while the list is scrolled don't move the rows on screen. Empty,
paused, pending and no-results states are explicit. Selection persists while filtering
hides it. Horizontal scroll views run from edge to edge and pad their content instead.

Rows have no buttons of their own, apart from the arrow that folds an object; its whole
margin is the target. Tapping a row selects it and a floating bar shows its actions,
each at least 56 px high and sharing the width. This works the same for headers,
query parameters, the overview and timing.

- A tap selects one row in place of the last one, and a second tap clears it. An object or
  array is selected with everything in it.
- Holding a row selects it too, and taps then add and remove rows until nothing is selected.
  The bar says so. Screen readers have the same action. Ctrl/Cmd+click adds a row as well.
- In this mode, a tap inside a selected object narrows the selection to that row.
- Hold and drag selects exactly the lines passed over, and scrolls near the edges.
  Lines hidden in a collapsed object are included. A range that covers one whole object
  counts as that object.
- One row offers Copy value, Copy line, decoding when it applies, and key, JSONPath and
  JSON Pointer under More. Several rows offer one copy action.
- Copying confirms in the bar and clears the selection.

Pages end with space for the bar, and selecting a row under it moves the row up. When
nothing is selected, the bar offers Find and the JSON actions: expand all, collapse
all, wrapping and copy.

JSON search is debounced 120 ms. Matches can be inside collapsed branches; going to a
match reveals its ancestors and scrolls to it. The default is fully expanded pretty
JSON with quoted keys, indentation, braces/brackets and commas. Long values wrap by
default. Arrow keys, Shift+arrows, Ctrl/Cmd+C, Ctrl/Cmd+F and Esc work once the page
has focus.

A dotted underline marks values that can be explained or decoded, in headers, query
parameters and bodies. Readings that fit in two lines, such as dates and lifetimes, show in
the bar. Everything else is an explicit Decode action that opens a sheet. The sheet has the
rows and bar of a body, so values inside a value can be decoded in another sheet on top.
It opens as tall as its content needs, up to three quarters, and can be dragged further.
JWTs say whether they expired and that the signature isn't verified. Redacted markers
cannot be restored or decoded.

**Mock** is next to the status in the details, with a label because it changes what the app
gets. It opens the response in an editor, with the next request preselected. If the endpoint
has a mock, that one opens, and Use captured starts over from the request.

The editor starts with the requests to answer: method, host and path, then the query, the
request body and how often, each with Any or the broadest choice first. It says that headers
aren't compared, because people wonder. Status and headers are checked while typing; a body
that isn't valid JSON is only pointed out, because sending one can be the point. Headers start
closed, as in the details, so that the body is in view. Their rows are selected like captured ones,
but each value has its own, as several `set-cookie` can't be joined.

The body has the rows and bar of a captured one, with Edit as the main action. The selected
part becomes a field between its neighbors, which can still be read but not tapped. A field
with the whole body would take seconds per key. A single value has a choice of types and no
quotes, and opens selected, so typing replaces it. Lines are edited as colored JSON, with the
line of a mistake and keys for quotes and brackets above the keyboard. A selection that cuts
through an object is widened to all of it, and Edit says how many lines that is. Cancel and
Apply stay in the bar, and Save applies an open change.

Headers are edited in place too. One has a field for the name and one for the value, or both as
raw text; several are lines of text. Only one part changes at a time, so the rest can't be tapped
meanwhile. Edit as text, next to Headers and Body, opens all of it on a page of its own.

Once there are mocks, a button in the title bar of the
list counts the ones that are on, so a forgotten one is easy to notice. Mocked requests say so in
their status. The mocks page says whether they are saved, because that puts response data on
the device.

Build info uses the same title bar, rows and floating bar. It opens with the version, the
fact people look for most, and lists the rest under App, Build, Device, Screen and Bundle.
Facts a platform doesn't report are left out rather than shown as unknown. The bar offers
Copy all until rows are selected.

The session menu exports JSON using the capture policy through a selectable preview and clipboard.
The detail menu copies URL, JSON or POSIX cURL. Clipboard failures show a message.
A privacy reminder explains that ordinary personal/business data can still remain.
Export and clear do not initiate network traffic. Pausing capture does not pause Dio.

Actual renderer captures are in docs/images. Automated widget tests cover both
themes, 320px with 2× text scaling, mobile navigation, desktop details, filters,
clipboard, JSON search and keyboard interaction. Manual browser and native-device
validation is tracked separately in PROGRESS.md.

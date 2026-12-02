# Winnow

Winnow is a personal iPhone and iPad app. It shows instagram.com in a web view and removes the
algorithmic parts: it opens the Following feed, hides the Reels tab and the reels feed, hides the
Explore grid and hides suggestions. Reels from followed accounts stay. A "Seen before" line shows
where the new posts end. Flick mode (off by default) moves one post per flick in the home feed.

- Not for the App Store. Install from Xcode on the device, or through internal TestFlight. App Review
  would likely reject a wrapped third-party website (guidelines 4.2 and 5.2.2). Never use
  "Instagram", "Insta" or "gram" in the app name or icon, and never copy Instagram's logo, colors or
  markup.
- Native SwiftUI for iOS and iPadOS 26+. Keep pure logic (routes, flick paging, settings) in
  `Sources/WinnowCore`, Foundation-only, and test it with `swift test`.
- `Web/winnow.js` and `Web/winnow.css` do the hiding inside the page. The script runs in its own
  content world. Prefer link targets (`href`) and page structure over class names or visible text.
  Mark nodes with `data-winnow-hidden="<reason>"` and hide them with CSS; never remove nodes.
  A block hidden around a suggestion must never hold posts: on a first load Instagram draws the
  "Suggested for you" column before any post, and the iPad feed stayed blank (`showPostsIn`).
  Keep language-dependent labels in the lists at the top of the script.
- Instagram's Following page has no stories tray. `StoriesStrip` loads the home page in a second,
  small web view and `Web/stories.js` shows only the tray; the main page makes room above the list
  of posts (`setStoriesSpace`, a margin on `[data-winnow-feed]`). Never put the room on a post:
  Instagram removes posts far above the screen, and the room would move down the feed. A tapped
  story plays in the strip itself: Instagram's own viewer knows the tray, so it goes on to the next
  person and marks stories seen. While the strip's page shows `/stories/…`, the strip covers the
  feed (`isShowingStory`); when Instagram closes the story, it is the tray again, with no reload,
  and the feed keeps its place. Outside a story, the strip must never play a video or make sound
  (`Web/stories.js` stops each one as it starts), and only tapped links and pages opened from a
  story may go from the strip to the main web view. While a reload looks for the tray, keep the
  old room, so the feed does not jump.
- The Home tab goes back in the history to the feed (`FeedHistory`) and loads the feed only when
  it is not in the history; a new load starts the feed at the top again. Never go back past a login
  or logout page: the feed before it belongs to the other login (it showed the logged-out start
  page again right after a login).
- Instagram keeps only a few posts in the page: it removes posts far above the screen, adds them
  again on the way back up, and keeps its place with padding. So in the home feed: scroll anchoring
  is off (`overflow-anchor` in `winnow.css`), and a post Winnow hides or marks must get its mark
  when Instagram adds it (`markAdded`, a mutation observer), never later in the debounced scan. A
  post drawn at one height and changed later made the feed jump by whole posts, often to the top.
  `testPostsAreReadyBeforeThePageDrawsThemAgain` checks this with the fixture.
- Never hide posts the person has seen: Instagram loads the feed a page at a time, and hidden posts
  left it empty (half a minute) while Instagram loaded them. "Show where I stopped" (`markSeen`):
  posts scrolled past are kept as post codes (30 days, 3000 at most) in the page's `localStorage`
  (`winnow.seenPosts`) and in the app (`SeenStore`: UserDefaults `seen_posts`, shared between the
  person's devices through iCloud key-value storage, key `seenPosts`). The page reports new codes
  (`type: 'seen'`); the app passes all codes to the next page load (`__winnowBoot.seen`) and merges
  copies with `SeenPosts.merge` (every code, later day). From the next page load on, a "Seen before"
  card sits above the first of them. It is chosen once per page load, so it never moves. In flick
  mode the card fills the screen between the bars and is a stop of its own (`postPositions`); its
  height is set once, before the first post gets the card. UI tests seed codes with
  `-WinnowSeenPosts` and never touch iCloud.
- The strip loads only after login and only while the main web view shows the feed
  (`StoriesPolicy`). Both web views share one cookie store: a load of Instagram while logged out
  replaces the `csrftoken` cookie, and the login form then fails. Check the login by the name of
  the `sessionid` cookie only; never read cookie values.
- Never use `devicectl device copy to --remove-existing-content`: it deleted the whole app
  container on 26 November 2026 (login and settings). `scripts/device-probe.sh` copies a folder
  without it.
- The web view shrinks with the keyboard (`.ignoresSafeArea(.container, …)`, not all regions): the
  page then lays out above it. When the web view stayed as tall as the screen, WebKit scrolled the
  whole page up and a message box at the bottom ended up partly under the keyboard on an iPhone.
  `testKeyboardLeavesTheMessageBoxVisible` checks this with `Fixtures/fixture-direct.html`. SwiftUI
  must host the web view itself: inside a container view, the page moved up again.
- The first load starts once the web view is in a window with a size (`PageWebView`). When the
  app comes to the front, `checkPageIsDrawn` repairs a scroll position past the end and a page laid
  out for another width (an iPad stayed black after opening until a rotation; not reproduced).
- `RoutePolicy` decides which pages may load. Keep it in sync with the route names in `winnow.js`.
  Any new redirect needs a unit test and must go through `RedirectGuard`.
- `Fixtures/fixture-*.html` are hand-written test pages, not Instagram markup. They are in Debug
  builds only (`EXCLUDED_SOURCE_FILE_NAMES` in Release). When a hook in `winnow.js` changes, change
  the fixture and the UI tests with it.
- Never put Instagram credentials, cookies, screenshots of a real account or other personal data in
  the repo, logs, tests or issues. UI tests only use the fixture and never load instagram.com.
- Settings live in `Resources/Settings.bundle/Root.plist`. Keep its keys and defaults equal to
  `FilterSettings`.
- Generated Xcode project: edit `project.yml`, regenerate with `scripts/xcodegen.sh` (pinned
  XcodeGen 2.46.0), and commit the project plus the generated Info.plists, entitlements and shared
  schemes. CI runs `scripts/xcodegen.sh --check` and fails when they drift. Shared rule for all
  ScreamXY apps since 14 October 2026.
- App icon: `swift scripts/make-icon.swift` draws it. Change the script, not the PNG files.
- Read `README.md` for the design and `docs/RESEARCH.md` for sources and open questions.

ScreamXY-wide notes (all apps, portal, release TODO, trader and contact decisions) live in the
Obsidian vault at `~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Privat/Development/ScreamXY/`
(`ScreamXY.md`, `TODO.md`). If the vault is not on this machine, say so.

## Shared release and CI rules

Winnow carries the shared rules without the App Store eligibility bullet, because it never goes to
the App Store. Its Xcode Cloud archive may use **TestFlight (Internal Testing Only)**.

Status (1 December 2026): App ID, App Store Connect record "Winnow: Following Feed" (Apple ID
`6839693814`), the internal TestFlight group "Internal" and the Xcode Cloud workflow exist; a push
to `main` archives the app and delivers it to "Internal". Not confirmed yet: a build from Xcode Cloud
in TestFlight, and the iCloud key-value entitlement in its signing. Release scheme: `Winnow`.
Workflow settings and status: `docs/TESTFLIGHT.md`.

- Public support and security contact: `screamcode@gmail.com`. Keep in-app contact details, portal policies and App Store metadata consistent.
- `AGENTS.md` owns the rules. `CLAUDE.md` contains only: `See @AGENTS.md for monorepo documentation and guidelines.`
- Delivery (14 October 2026): feature branches are run from Xcode directly on the device with development signing. A push to `main` triggers the app's Xcode Cloud workflow, which archives the release scheme and delivers it to the internal TestFlight group; `ci_scripts/ci_post_xcodebuild.sh` writes the "What to Test" notes from the commit subjects. GitHub Actions stays the fast PR check and never signs or uploads. Xcode Cloud stamps its own build number (ignore `CURRENT_PROJECT_VERSION` there); after a manual upload, raise the next build number in the product's Xcode Cloud settings. A red Xcode Cloud run on `main` is a release problem: fix it on a branch, do not retry.
- Every Actions job needs a finite timeout and minimal permissions. Cancel superseded checks, but let an active production deployment finish.
- Exclude confirmed internal documentation from app builds. Documentation shipped in the product remains a build input. Scope jobs to their component and shared dependencies; unknown paths still run. Keep fixtures, migrations, dependency locks, localization and build configuration in CI scope.
- GitHub runners are for fast lint, type checks, deterministic unit tests and compilation only. Extensive browser E2E, simulator/device suites and screenshots run locally, including when agents code; do not add hosted opt-ins for them. Never run paid AI calls, live provider corpus runs, production database tests or signing/publishing as routine PR checks.
- Keep artifacts short-lived (7 days or less), and release bundles limited to tags/manual runs. Cheap lint, type checks, deterministic tests and compilation remain automatic.
- Release status lives in the Obsidian vault: `~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Privat/Development/ScreamXY/` (`ScreamXY.md`, `TODO.md`). If unavailable, say so. Distinguish prepared files, published pages, CI results and hardware verification.

## Local validation required for relevant changes

`sh scripts/check.sh` (SwiftLint, swift-format, `swift test`, XcodeGen and a simulator build), then
`bash scripts/ci-test.sh iPhone` and `bash scripts/ci-test.sh iPad` for changes to the app, the page
script, the styles or the fixture. Discover installed simulators; the script records local evidence
under `build/ci/`. If `xcode-select` points at the Command Line Tools, prefix commands with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

Filters can only be fully checked against the real instagram.com on a device: connect the device,
open Safari → Develop → the device → Winnow, and inspect the page. Agents use the Debug-only probe
instead (`App/DebugProbe.swift`): with Winnow Dev open on the device, `scripts/device-probe.sh
<device> <script.js> [--snapshot]` runs the script in the page and prints the answer. On a simulator,
write the script straight into `$(xcrun simctl get_app_container <udid> com.screamxy.winnow
data)/Documents/probe/request.js` (`request-page.js` runs it in Instagram's own script world, for
example to see which of its scripts moves the page). Probe scripts
return page structure only (tags, roles, link patterns, sizes), never names, captions or messages.
Probe output and snapshots stay in `build/` (ignored by git) and are never committed. Report what
was checked on a device separately from simulator results.

Run the affected suites before committing and report what actually ran. Keep tests
and local scripts even when their hosted jobs are removed. Do not increase a CI
timeout to hide a hang; inspect the failure first.

# centretracker

A Node.js web scraper that monitors Vancouver Community Centre swimming pool schedules and stores the data as JSON. Currently tracks **Hillcrest**, **Britannia**, **Templeton**, **Renfrew**, **Kensington**, **Killarney**, and **Lord Byng** community centres.

Runs on a scheduled GitHub Actions workflow twice daily (02:00 and 14:00 UTC) and commits the output JSON back to the repository.

## How it works

For each venue, the scraper:

1. Launches a headless Chromium browser via Playwright
2. Navigates to the venue's ActiveCommunities calendar (a JavaScript SPA)
3. Intercepts JSON API responses while the page loads; waits an extra 3 s for deferred XHRs
4. Waits for the FullCalendar Web Component's Shadow DOM to render events
5. Extracts the weekly pool session schedule (API interception primary, Shadow DOM fallback)
6. Validates the page isn't a Cloudflare block page
7. Writes a page-summary JSON and a pool-times JSON for that venue

Both venues are scraped in parallel.

## Output files

| File | Venue | Contents |
|---|---|---|
| `page-summary.json` | Hillcrest | Page title + primary heading |
| `pool-times.json` | Hillcrest | Weekly pool session schedule |
| `britannia-page-summary.json` | Britannia | Page title + primary heading |
| `britannia-pool-times.json` | Britannia | Weekly pool session schedule |
| `pool-times-debug-api.json` | Hillcrest | API response previews (CI diagnostic) |
| `pool-times-debug.html` | Hillcrest | Full rendered page HTML (CI diagnostic) |
| `britannia-pool-times-debug-api.json` | Britannia | API response previews (CI diagnostic) |
| `britannia-pool-times-debug.html` | Britannia | Full rendered page HTML (CI diagnostic) |

`pool-times.json` / `britannia-pool-times.json` structure:

```json
{
  "lastUpdated": "2026-03-02T00:00:00.000Z",
  "weekRange": { "start": "2026-03-02", "end": "2026-03-08" },
  "days": [
    {
      "date": "2026-03-02",
      "dayOfWeek": "Monday",
      "sessions": [
        { "name": "Public Swim", "time": "6:00am - 8:00am", "location": "Pool" }
      ]
    }
  ]
}
```

## Setup

```bash
npm ci
npx playwright install --with-deps chromium
```

## Usage

```bash
npm start
```

## Target URLs

| Venue | URL |
|---|---|
| [Hillcrest Community Centre](https://anc.ca.apm.activecommunities.com/vancouver/calendars?onlineSiteId=0&no_scroll_top=true&defaultCalendarId=55&locationId=59&displayType=0&view=2) | locationId=59 |
| [Britannia Community Centre](https://anc.ca.apm.activecommunities.com/vancouver/calendars?onlineSiteId=0&no_scroll_top=true&defaultCalendarId=55&locationId=37&displayType=0&view=2) | locationId=37 |

## Changelog

| Date/Time (UTC)      | Change                                              |
|----------------------|-----------------------------------------------------|
| 2026-03-06 10:42:07  | Added native iOS companion app (SwiftUI, iOS 17+) under ios/CentreTracker/: reads pool schedule JSON from GitHub raw content URLs; includes Venue model, PoolTimes Codable structs, ScheduleService network layer, and VenueListView/VenueScheduleView/SessionRowView SwiftUI views |
| 2026-02-27 09:22:45  | Initial README created                              |
| 2026-02-27 09:22:45  | Switched target URL to Renfrew ActiveCommunities calendar; updated wait strategy to `networkidle` for SPA rendering |
| 2026-02-27 09:23:55  | Added README maintenance rule to CLAUDE.md to persist across sessions |
| 2026-02-27 09:42:54  | Removed scrapers for britanniacentre.org/pool/ and vancouver.ca/parks-recreation-culture/vancouver-aquatic-centre.aspx; kept only anc.ca.apm.activecommunities.com scraper; deleted scrape-britanniacentre-pool.js, scrape-vancouver-aquatic-centre.js, britanniacentre-pool-hours.json |
| 2026-02-27 10:05:23  | Added extractPoolTimes(): hybrid API-interception/DOM-fallback function that extracts the weekly pool session table and writes pool-times.json; updated CI workflow to commit pool-times.json alongside britannia-hours.json |
| 2026-02-27 10:20:59  | Fix empty pool-times.json: widen JSON capture to all content-types containing "json" (removed URL-fragment filter); replace fixed candidates list in parseApiResponseForSessions with recursive findSessionArray; rewrite DOM fallback using text-pattern matching instead of guessed CSS class names; add debug-page.html dump when both paths yield no sessions |
| 2026-02-27 10:37:18  | Fix DOM fallback to pierce Shadow DOM: replace `document.querySelectorAll("*")` text-pattern walk with Shadow DOM extraction via `document.getElementById('calendar').shadowRoot`; parse session date/time/name/location from `data-date` attributes and `aria-label` strings on FullCalendar Web Component events |
| 2026-02-27 10:57:35  | Remove dead npm scripts referencing non-existent scrape-britanniacentre-pool.js and scrape-vancouver-aquatic-centre.js |
| 2026-02-27 10:59:43  | Fix 4 bugs: parseMonthDay slash format year-rollover, normalizeSessions date fields used as times, sort comparator for equal values, add debug-page.html to .gitignore |
| 2026-02-27 20:51:06  | Rename scrape-britannia-playwright.js → scraper.js and britannia-hours.json → page-summary.json for clarity; update all references in package.json, workflow, CLAUDE.md, README.md |
| 2026-02-28 06:23:34  | Add issues.md documenting five root causes for empty pool-times.json output |
| 2026-02-28 07:12:48  | Add debug-page.html to CI git add so failed extractions leave an inspectable artefact |
| 2026-02-28 07:20:00  | Always save debug-page.html on every scrape run, not only on empty-session failures |
| 2026-03-01 06:24:17  | Update issues.md: mark Issue 3 (debug-page.html not committed) as fixed |
| 2026-03-01 06:38:58  | Fix pool-data extraction: remove debug-page.html from .gitignore (was silently blocking CI commits); fix Shadow DOM fallback to also query document directly when no shadow root exists; add daygrid event selectors; wait for FullCalendar events after networkidle to catch late-loading API calls; log JSON response body previews to diagnose Issue 1 |
| 2026-03-01 20:46:44  | Fix SyntaxError: restore scraper.js from last known good state after prior commits replaced its content with broken placeholder code containing await outside async function |
| 2026-03-02 05:24:11  | Fix Shadow DOM wait: replace waitForSelector (which does not pierce Shadow DOM) with waitForFunction that polls calEl.shadowRoot directly, so the scraper waits until the active-calendar-scheduler Web Component has rendered its events before extracting |
| 2026-03-02 06:34:55  | Update issues.md: mark Issue 5 fully fixed with corrected resolution description; note prior waitForSelector fix was incomplete because it did not pierce Shadow DOM |
| 2026-03-02 06:43:38  | Rename target from Renfrew to Hillcrest Community Centre throughout README.md and CLAUDE.md; locationId=59 was always Hillcrest |
| 2026-03-02 07:09:20  | Fix findSessionArray false-positive on navigation menu API responses: add real-value guard so arrays where every time-like key is null/empty are skipped; add 3s post-networkidle delay for active-calendar-scheduler deferred XHR; broaden shadow DOM selectors; write debug-api-responses.json each run |
| 2026-03-02 07:35:58  | Fix pool-times.json capturing navigation menu items: add post-grouping validation in extractPoolTimes() to reject API responses where no session has a real ISO date and time; fix CI workflow to commit debug-api-responses.json |
| 2026-03-02 07:47:23  | Add index.html: single-line status page showing Hillcrest Pool open/closed based on pool-times.json |
| 2026-03-02 07:51:48  | index.html: when closed, show next opening time and session name below the status line |
| 2026-03-02 08:54:39  | Add Britannia Community Centre scraper: URL_BRITANNIA (locationId=37), britannia-page-summary.json, britannia-pool-times.json; run both venues in parallel from main entry point; update CI workflow to commit Britannia output files |
| 2026-03-02 08:58:03  | Fix race condition: derive debug file paths from outputPath (pool-times-debug-api.json, pool-times-debug.html, britannia-pool-times-debug-api.json, britannia-pool-times-debug.html) so parallel extractPoolTimes calls no longer overwrite each other's debug output |
| 2026-03-02 08:59:34  | Fix stale log message ("debug-page.html") left over from race condition fix; update README for two-venue setup; update issues.md |
| 2026-03-02 09:04:26  | index.html: add Britannia Pool row; redesign with modern card UI (badges, subtle shadows, CSS custom properties) |
| 2026-03-02 10:02:48  | Add Aquatic Centre, Templeton, and Renfrew venues to scraper.js, index.html, and CI workflow |
| 2026-03-02 10:05:01  | Add Kensington, Killarney, and Lord Byng venues to scraper.js, index.html, and CI workflow |
| 2026-03-02 10:17:33  | index.html: redesign card UI — replace badge pill with bold Open/Closed text under venue name; show closing time (if open) or next open–close range (if closed) on right; show program name and time range below status |
| 2026-03-02 10:19:33  | index.html: sort venue cards alphabetically |
| 2026-03-04 10:45:50  | index.html: tap a card to expand and see today's full session schedule (times left, names right); active session highlighted in green |
| 2026-03-05 21:25:42  | index.html: when open show pool closing time (last session end); when closed show full pool hours (first–last session) for next open day |
| 2026-03-07 20:19:22  | Reorganize project structure: move scraper to scraper/, all JSON/debug output to data/, web app to web/; rename hillcrest files from pool-times.json to hillcrest-pool-times.json; update all references in scraper.js, scrape.yml, index.html, Venue.swift, CLAUDE.md |
| 2026-03-07 20:33:16  | Reorganize data/ by activity type: all pool files moved to data/pool/<venue>.json; add activityURL(activity:) to Venue.swift for future gym/basketball/etc. activities; update all path references |
| 2026-03-08 01:47:21  | Move index.html from web/ to repo root for GitHub Pages compatibility; update fetch paths from ../data/pool/ to data/pool/ |
| 2026-03-08 02:00:21  | Add docs/scraper.md, docs/web-app.md, docs/ios-app.md: detailed feature reference for each component |
| 2026-03-08 18:11:03  | Fix iOS app: add CentreTracker.xcodeproj (iOS 17 target, all 7 Swift sources), add Assets.xcassets, fix ISO 8601 fractional-seconds date decoding in ScheduleService, add @MainActor for thread-safe UI updates |
| 2026-03-11 03:57:10  | iOS app: add feature parity with webapp using iOS 26 Liquid Glass UI — Open/Closed status badges with closing/next-session times, bulkhead session filtering, active session green highlight, today-first schedule layout, 60s live refresh, parallel venue loading, gradient background |
| 2026-03-14 23:40:49  | iOS app: show current session name and time range below the status row on venue list cards when pool is open |
| 2026-03-14 23:44:31  | iOS app: round displayed session times ending in :X9 up by one minute (e.g. 8:59 → 9:00, 9:29 → 9:30) across list cards, schedule rows, and closing time labels |
| 2026-03-15 00:08:33  | iOS app: replace hardcoded blue gradient background with system-adaptive light/dark mode colors; use systemGroupedBackground and secondarySystemGroupedBackground for proper appearance switching |
| 2026-03-15 00:15:38  | iOS app: fix venue cards showing "No upcoming" when today is outside the scraped week; now searches future days in the data and shows next opening time (e.g. "Sun 10 AM") |
| 2026-03-15 00:25:18  | iOS app: treat sessions with "closed" in the name (e.g. "Renfrew Pool Closed") as non-public so they don't count as open; pool shows as closed with the next real session's opening time instead |
| 2026-03-15 00:55:26  | iOS app: show end time below start time on session rows in venue schedule view; add endTimeLabel computed property to Session model |
| 2026-03-15 01:20:20  | iOS app: add venue address and coordinates to Venue model; show address with Directions dropdown (Apple Maps / Google Maps) on venue schedule page |
| 2026-03-15 17:42:26  | Web app: bring to parity with iOS app — status pill capsule style; Closes/Opens label below time; filter "closed"-named sessions; time rounding (:X9→next); session rows show end time + location; expanded schedule shows today + future days with day headers; venue address + Google Maps / Apple Maps links in expanded card |
| 2026-11-12 22:47:22  | Remove Vancouver Aquatic Centre from scraper, web app, iOS app, data and docs (Milestone 1); add FRD.md, todo.txt, study.md, human-todo.md |
| 2026-11-12 23:49:52  | todo.txt: tick Milestone 1 follow-up — scrape workflow verified without Aquatic Centre |
| 2026-11-13 00:13:32  | Milestone 2 (iOS): pools count as open only during lengths or public swim; list cards show each kind on now and until when the current block ends; "Out of date" state and last-updated footer; schedule footer no longer overlaps rows; first XCTest target (PoolStatusTests). Scraper: cleanSession splits locations glued onto session names; cleaned Templeton, Kensington and Lord Byng data |
| 2026-11-13 00:36:24  | Milestone 3 (iOS): closed venue cards show "● Closed until <next opening>" with a red dot, matching open cards; removed the Closed pill and right-hand Opens column; todo.txt: ticked push of Milestone 2 |
| 2026-11-13 01:45:59  | Records: Milestone 4 (venue logos) proposed, built, then dropped at the user's request — no code kept; todo.txt follow-up for Renfrew "1 Lane Available" sessions |
| 2026-12-25 07:57:38 | iOS clean-up: schedule screen shares the list's data instead of refetching from empty; minute timers stop when a screen closes; 11:59 PM shows as 12 AM, not 12 PM; HTTP errors reported as such; schedule view split into sections; duplicate date, slug and status code removed; Xcode user state untracked; 4 more unit tests; docs/ios-app.md corrected |
| 2026-12-25 08:07:04 | Fix scrape workflow: pin runner to ubuntu-24.04; ubuntu-latest moved to 26.04, which Playwright 1.58.2 does not support (every run failed since 2026-11-16) |
| 2026-12-28 10:00:34 | iOS: days the scraper leaves out (no sessions) show as closed instead of "Out of date"; "Pool Closure" and "Facility Closure" entries no longer listed as sessions; 3 more unit tests; docs/ios-app.md updated |
| 2026-12-28 16:21:42 | Delete the web app (index.html, docs/web-app.md, .claude/launch.json); the iOS app is the only client. Web app parity follow-up dropped from todo.txt |
| 2026-12-28 18:22:51 | Remove unused scraper leftovers data/debug-page.html and data/debug-api-responses.json |

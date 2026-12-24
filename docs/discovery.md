# YouTube metadata discovery

Discovery is optional. Without a key, use the local library as usual.

1. Enable YouTube Data API v3 for your Google project and restrict a key to that API.
2. In Marrow, open **Discovery → API Key**, paste just the key into the masked field and click **Save**. Run a search to check access and quota. Saving does not contact Google.
3. Reopen **API Key** to **Replace** the saved key or choose **Remove…** and confirm. This only removes the local copy; revoke the key at Google if needed.

Marrow uses a macOS Keychain generic password named **Marrow – YouTube API key** (service `Marrow.YouTubeDataAPI`, account `discovery`). It applies to all projects on this Mac. Changes take effect on the next search without restarting. The field is never prefilled. macOS may ask for Keychain access, especially after rebuilding the executable.

The saved key takes precedence. If there is no saved key, Marrow still supports `YOUTUBE_API_KEY` for existing setups. Denied Keychain access does not silently switch keys. Remove any old shell export if you no longer want this fallback. Removing the saved key cannot change an already running process's environment.

Search sends the query and optional page token to Google's [search.list](https://developers.google.com/youtube/data/reference/rest/v3/search/list) endpoint over HTTPS. Each page is a separate API request against your quota. The key travels in `X-Goog-Api-Key`, not the URL. Requests use an ephemeral session without a URL cache, refuse redirects, time out after 20 seconds and cap the response at 512 KiB. Failures display local messages, never the raw response or request.

## Editor integration

- Link `platform/search.m` with ARC, Foundation, AppKit and Security. Allow `mm_search_*` in the package FFI symbols and `provide { Discovery }` at the root. No extra packages are needed.
- Keep one `Search {}` for the discovery panel. Call `search(mut s, query, "")` on submit and redraw immediately, including when `busy` is false (empty query or missing key). Submitting again cancels and replaces the old search. A blank query clears the panel.
- During regular UI ticks, redraw if `poll_search(mut s)` returns true. With a nonempty `s.next`, clone the token before borrowing the state mutably and call `search(mut s, original_query, token)` for the next page. Each page replaces the previous one with up to 20 videos. Start over if the query changes.
- `browse(candidate)` opens the YouTube watch page in the default browser. It only accepts an 11-character video ID in `source`, never a stored URL. Clone a `Candidate` to bookmark it. `notes` is user text (for example a timestamp or an estimated key); `linked` is a local asset ID, or zero if unlinked. Only an authorized, imported asset can be played. No audio, BPM, key, duration or waveform comes from this provider.

Call the adapter on the UI thread only, never from audio callbacks. The native side copies query bytes before returning. Each task has its own serial delegate and body, so a cancelled task cannot publish into a replacement. The UI reads an atomic completion code and copies the completed body into Blood-owned storage once. Blood validates UTF-8, decodes JSON and updates panel state. The session never calls into Blood from a background thread. Only bookmarks, not transient search state, belong in project files.

## Verification

Run the AppKit dialog test in a logged-in macOS session. It substitutes in-memory storage for Keychain and uses a fake fallback. It does not read saved keys or make network requests.

```sh
clang -Wall -Wextra -Werror -fobjc-arc -framework Security -framework AppKit \
  tests/discovery_key_test.m -o /tmp/marrow-discovery-dialog
YOUTUBE_API_KEY=fake-fallback /tmp/marrow-discovery-dialog
```

Run `blood test discovery_tests.blood` with Blood 0.0.20. Tests need no credentials: they supply fake status codes and response bytes at the Blood state transitions, exercise native cancellation, and check bookmark cloning and JSON round trips. The compiler supplies `Clone` automatically. For a live check, search for a phrase containing `+` and `&`, advance a page, replace an in-flight search and open a result. Verify that local editing still works offline.

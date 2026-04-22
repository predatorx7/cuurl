# cuurl - Client UI for Urls

## Mission
To provide a minimal, fast, and 100% compatible desktop GUI frontend for the `curl` command.

## Goals
1. **True Parity:** Execute the host machine's `curl` binary directly, ensuring that the app behaves exactly like running `curl` in the terminal.
2. **Minimal UI:** Focus on the essential components of a request (URL, Method, Headers, Body) without overwhelming the user with complex features initially.
3. **Local First:** All history and requests are stored locally on the user's disk in standard formats (HAR). The user has full control over where this data is stored.
4. **Productivity:** Quick actions like "Copy as cURL", duplicating requests, and easy history navigation.

## Future Scope
- Support for advanced `curl` features such as `--data-urlencode`, `--form`, cookies, and certificates.
- Syntax highlighting for response body (JSON, HTML).
- Importing external cURL commands by pasting them into the app.

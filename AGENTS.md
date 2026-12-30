# Rules to remember

- This is open source and public. Never commit secrets, private details or personal email addresses.
- One repository holds both apps: Android and iOS. Consider both in every decision.
- Each app is native to its platform. No cross-platform UI frameworks.
- Use the latest stable tech, APIs and SDKs. Look versions up, never trust memory.
- Performance matters a lot. Keep startup fast, frames smooth and work off the main thread.
- Use the latest stable lint, formatter and unit test tools. Nothing merges unless they all pass.
- Never push to `main`. Open a pull request, and merge it once every check passes.
- Standard tools beat custom scripts.
- Manage packages properly: one version catalog for each app, stable releases only, pinned and checksummed tools, automatic update pull requests.
- Nepali and English are equal. Every string ships in both.

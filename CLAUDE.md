# MoonFocus — Claude Code instructions

## Product
MoonFocus is a premium native iOS music app built with SwiftUI (iOS 17+), AVFoundation and MoonCore. Its visual direction is an original premium music experience combining native Apple Liquid Glass on iOS 26+, Spotify-quality usability and SoundCloud-style discovery. Do not copy another app.

## Team workflow
- ChatGPT is the product architect and reviewer. GitHub Issues are the task handoff channel.
- Claude is the implementation agent.
- Treat a task's issue body and explicit acceptance criteria as the source of truth.
- For visual work, inspect the existing implementation and screenshots first. Do not invent a new visual direction or replace the entire app.
- Report exact files changed, commands run, test/build results, known limitations and commit/PR links.

## Engineering constraints
- Preserve the existing architecture and working functionality unless the task explicitly requires a change.
- Keep MoonCore independent of SwiftUI where practical.
- Use official Apple APIs and availability checks. Use genuine SwiftUI Liquid Glass APIs on iOS 26+ and a deliberate fallback for iOS 17–25.
- Do not imitate Liquid Glass with stacks of blur, border and shadow modifiers when native APIs are available.
- Do not fake music catalog access, playback, lyrics, downloads, authentication or test results.
- Respect provider API restrictions, copyright, licensing and DRM.
- Never put secrets, tokens or credentials in source code, logs, issues or commits.
- Add or update tests for logic changes.
- Run relevant tests and the available Xcode build/CI before claiming success. If the environment cannot run Xcode, state that clearly and rely on CI rather than claiming a build passed.

## Git safety
- Never commit directly to the repository's default branch.
- Work on a dedicated claude/* branch and open/update a Pull Request.
- Do not merge PRs, publish releases, change repository settings or alter secrets.
- Do not rewrite history or force-push.
- Keep changes focused on the requested task.
- Do not start unrelated features while fixing an existing task.
- If requirements are ambiguous in a way that could cause destructive or broad changes, ask in the issue before proceeding.

## Definition of done
A task is complete only when:
1. The requested behavior is implemented.
2. Relevant tests are added or updated and run.
3. CI status is reported accurately.
4. The PR describes implementation, verification and remaining limitations.
5. No unrelated files or generated artifacts are included.

# Contributing to Gemini Composer HUD

Thank you for helping make **Gemini.app & Antigravity-in-Gemini on macOS** feel magical!

## Development Setup
- macOS 15.0+ with Xcode 16+ / Swift 6.0+
- Run tests: `swift test`
- Build & package `.app`, `.dmg`, and `.zip`: `./scripts/build-app.sh`
- Render 2× visual verification previews headlessly:
  ```bash
  swift build
  .build/debug/GeminiComposerHUD --render-showcase ./showcase_out
  ```

## Guidelines
- Never modify `/Applications/Gemini.app`, bypass code signing, or probe undocumented private auth services.
- Keep `ComposerHUDCore` free of AppKit/SwiftUI dependencies so all parsing, layout, pacing, and seasonal logic remains cleanly unit-tested.
- Every visual change should keep the inner composer typing safe-area unobstructed on both light and dark modes.

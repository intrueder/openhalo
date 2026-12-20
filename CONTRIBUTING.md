# Contributing to OpenHalo

Thanks for helping keep SmartHalos alive. Bug reports from real devices are the most useful thing
right now, especially for navigation and alerts. Please use the bug report template, which explains
how to copy the live log.

## Code

1. Fork the repository and create a branch.
2. Make the change, with a test. The simulated SmartHalo 2 in
   `packages/sh2_core/lib/simulator.dart` lets you test the device side without hardware.
3. Run the checks:

   ```sh
   cd packages/sh2_core && dart test
   cd app && flutter analyze && flutter test
   ```

4. Open a pull request that says what changed and how you tried it. If you tried it on a real
   device, say which one.

CI runs the same checks on every pull request, and the maintainer reviews every change.

## Protocol findings

New facts about the SmartHalo 2 protocol (commands, byte layouts, events) are welcome. Say where
they come from: your own captures, the published firmware source, or another project. OpenHalo
reuses published findings but does not copy other projects' source code.

## Licence

By contributing you agree that your contribution is released under the [MIT licence](LICENSE).

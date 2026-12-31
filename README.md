# XEmulator CI

Automated build and UI checks on standard GitHub-hosted runners. No remote desktops, user credentials, firmware or disk images are stored in this repository.

## iOS 27 UI baseline

The Xcode runner boots an available iOS 27 iPhone Simulator, preferring 27.2. It captures the initial screen, opens Settings, and checks both captures for visible content and a change of view. Download the `ios27-ui` artifact to inspect the evidence, including the actual runtime, device, and Settings PID.

This is an Apple Simulator reference test. A passing result does not establish that iOS boots on Windows or on HackiOS.

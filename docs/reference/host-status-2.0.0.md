# Host compatibility for 2.0.0

Vendor feeds were checked on 2026-12-19. These are separate from installed builds and previous observed compatibility. Newer vendor builds need their own native-session acceptance.

| Host or surface | Vendor feed | Observed compatibility |
| --- | --- | --- |
| ZCode Desktop | [4.2.1](https://zcode.z.ai/en/changelog) | 4.2.1 native browser; bundled CLI 0.18.4 hosted |

Use the [host routes](host-routes.md) and [installation guide](../03-install-and-host-verification.md) for the selected native client. Keep native package pins and compatibility variants aligned with the installed host. Mainland releases are the primary targets where distinct channels exist. International editions with equivalent maintained capabilities are untested. Retired editions are outside active 2.0 support.

The 2.0 visual candidate passed ZCode 4.2.1 built-in browser, plan navigation and Agents board. The bundled native CLI installed the local candidate in an isolated marketplace profile. Prior hosted tests observed lead relay; direct worker-to-worker messaging remains host-dependent. Check the matching [installation path](../03-install-and-host-verification.md) and [release notes](../../RELEASE_NOTES.md) before upgrading your active workspace.

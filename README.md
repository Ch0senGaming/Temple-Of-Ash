# Temple-Of-Ash

**Chosen: Power Surge** is a browser action game by CHOS3N GAMING.

[Play the official game](https://ch0sengaming.github.io/Temple-Of-Ash/) · [Usage and permissions](LICENSE.md)

Share the official link, gameplay recordings, screenshots and reviews. Hosting a copy or embedding the game elsewhere requires permission.

© 2026 CHOS3N GAMING. All rights reserved.

## Publishing changes

The browser checks both inline scripts against the Content Security Policy in `index.html`. After reviewing a script change, run `node scripts/refresh-csp.mjs` and commit the updated HTML. Run `node scripts/refresh-csp.mjs --check` to verify it without changing the file.

The account library loads only for online play. When changing its version, verify the published browser bundle and update the exact URL in both the policy and loader, together with the loader's integrity value. Test guest play and account access before publishing.

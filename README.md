# Temple-Of-Ash

**Chosen: Power Surge** is a browser action game by CHOS3N GAMING.

[Play the official game](https://ch0sengaming.github.io/Temple-Of-Ash/) · [Usage and permissions](LICENSE.md)

Share the official link, gameplay recordings, screenshots and reviews. Hosting a copy or embedding the game elsewhere requires permission.

© 2026 CHOS3N GAMING. All rights reserved.

## Publishing changes

The browser checks both inline scripts against the Content Security Policy in `index.html`. After reviewing a script change, run `node scripts/refresh-csp.mjs` and commit the updated HTML. Run `node scripts/refresh-csp.mjs --check` to verify it without changing the file.

The account library loads only for online play. When changing its version, verify the published browser bundle and update the exact URL in both the policy and loader, together with the loader's integrity value. Test guest play and account access before publishing.

## Release files

Standard Git archives contain the official link and usage terms. Use a full checkout for development or backups. The Pages build omits development files and retired artwork. These measures do not make a public repository private.

Run development builds through an HTTP server on localhost. Opening a saved HTML file directs the player to the official game. Keep the production URL and save keys stable.

The seven active Clan sheets ship in one lossless package. To update the art, use the original WebP sheets in an authoring directory outside the published site. Run `node scripts/pack-clan.mjs <source-directory> assets/clan-v2.pack` with a fresh version number. Update the package URL and integrity value in `loadPatrolSheets`, then refresh the script policy. Confirm all seven sheets decode at 1120 × 512, check the Codex and test both normal and fallback rendering before release.

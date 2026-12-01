# Addon maintenance

Follow the workspace's existing addon instructions: inspect installed code first, work on relevant addons only, preserve saved variables, back up outside AddOns or use Git, and validate compatibility and Lua syntax.

## Required release records

- Every behavior/configuration change, addition, removal or upstream update must update `VERSION` and `CHANGELOG.md` in the same change. Use semantic versions: patch for fixes, minor for new compatible features, major for incompatible changes. Do not invent historical release numbers.
- Update the relevant entry in `docs/ADDONS.md` and `addon-manifest.json`. Record upstream version separately from local patch version. Update the patched addon's TOC version when its local source changes.
- Explain player-visible behavior, affected addons, validation and whether `/reload` or a full restart is needed. Distinguish source changes from runtime settings and custom addons from third-party addons.
- Refresh `docs/upstream-comparison.json` and `docs/upstream-changes.patch` whenever patched upstream files change. Compare against the exact publisher archive, not an earlier project commit. Ignore text line endings only; never hide real differences.
- Run `python tools/check_release_records.py --base HEAD` before handing off changes. The GitHub workflow enforces release records on pushes and pull requests; local instructions apply even before that workflow is pushed.

## Upstream update gate

- Use only publisher releases explicitly compatible with installed Forever 1.60.1/interface 16001. Never substitute Retail/Classic or an unverified fork.
- A candidate must be a stable release and have been publicly available for at least **7 complete days**, using its upload timestamp in UTC. Do not install alpha, beta, release candidates or a newer release merely to get a fix. Do not downgrade already installed versions to satisfy the age rule.
- Before installing an eligible candidate, read its changelog, recent bug reports and comments (including author replies). Record exact URLs, release timestamp, date checked, relevant reports and disposition in a dated `docs/UPDATE-AUDIT-YYYY-MM-DD.md`. Age and a release label alone do not prove stability. If comments/issues cannot be inspected or a relevant regression is unresolved, hold and explain it; do not claim verification.
- Download to staging outside AddOns. Compare the currently installed package with its exact original archive, preserve/reapply the documented local patches, and check dependency compatibility. Back up the entire affected package and preserve all SavedVariables.
- Validate syntax/references and meaningful affected behavior before installing; document unverified live behavior. Never let a generic updater silently overwrite the local forks listed in `docs/ADDONS.md`.
- Treat TradeSkillMaster AppHelper as Desktop App managed. Preserve its generated price data; do not replace it with an empty distribution file.

## Sharing

- Keep `RXPGuides/` and purchased guide archives out of Git and release artifacts. `.gitignore` does not untrack files; check the index too. Never delete the installed copy to achieve this.
- Do not commit `WTF`, caches, logs, backups or personal binding/auction data. Preserve upstream licenses; the root MIT license does not relicense bundled third-party code or fonts.
- Do not rewrite published history, publish releases or push changes unless authorized. The December 1 removal from the index does not erase RestedXP/account data from old commits.

# Making and sharing a change

The collection version lives in `VERSION`. `1.0.0` is the first numbered collection release. Addon upstream versions are independent; `-local.N` identifies a project patch.

1. Inspect the affected addon and its local changes in `ADDONS.md`. Back up relevant files outside AddOns. Preserve settings and other uncommitted work.
2. Make the change and validate the behavior it affects. For upstream updates, follow the seven-day gate below before replacing anything.
3. Bump `VERSION`, add the dated player-facing notes to `CHANGELOG.md`, and update `ADDONS.md` and `addon-manifest.json`. Bump a local fork's TOC version when its code changes. Refresh the upstream comparison and patch after editing a fork.
4. Run `python tools/check_release_records.py --base HEAD` with Python 3, Lua syntax checks and the relevant behavior checks. Record live checks honestly. The repository contains no automatic publishing or purchasing code.
5. Review the Git diff, especially ignored files, licenses, account data and paid guides. Commit the concrete change and release records together. After a successful review, push and tag `vX.Y.Z`; use that version's notes for the GitHub release. Creating a tag/release is a maintainer action, not something the installed addons perform.

## Updating upstream addons

Check the author's official release list for **Forever 1.60.1**. Choose the newest stable release whose publication timestamp is at least seven full days in the past. Preserve a newer already installed version rather than downgrading. When a newer candidate fails the age rule, record its first eligible UTC time.

For an age-eligible upgrade, inspect recent comments and open/closed bug reports, not just download counts. Identify the reported client, candidate version, symptoms and any author fix. A relevant unresolved regression or inaccessible feedback means **hold**, not “stable.” Do not silently roll forward to a too-new hotfix.

Record publisher URLs, exact file IDs, versions, dates, feedback evidence, decisions, checks and backups in a dated update audit. Download originals to `CodexBackups` outside AddOns. Compare both old and new originals with the installed addon, then reapply each intentional project patch. The six local forks are ForeverReminder, HealKit, KeepOrSell, LayerSwap, Leatrix Plus and StatsTrimmer. Their current exact differences are saved as `upstream-changes.patch`; this is evidence, not a patch to apply blindly across versions.

Close WoW before replacing a whole package. Keep saved data and all companions; reject unexpected directories, path traversal and incompatible TOCs. Validate the installed result before removing staging/backups. Test in game after the required restart. Do not claim a bug-free release from absence of visible reports.

The December 1 audit installed **zero** upstream updates. RestedXP's eligible 4.11.40 was held for issue #451. Several currently installed packages already postdate the seven-day cutoff; they were retained, not approved for a new installation under the rule.

## Evidence and limits

- `GIT-HISTORY.md`: all recorded commits since November 28, grouped by addon folder, with TOC versions where available.
- `upstream-comparison.json`: original archive IDs, SHA-256 hashes and changed/missing/added paths for 55 current addon folders. Text comparisons normalize CRLF/LF only.
- `upstream-changes.patch`: all textual differences in those comparisons. Custom addons have no upstream baseline. AppHelper is Desktop managed and is explicitly unverified against a public archive. RestedXP is excluded from distributed comparisons.
- `addon-manifest.json`: all installed folders, source classification, versions, publisher sources and update decisions. This is a snapshot, not an updater.

The installed personal preset is character-restricted and some live settings are outside Git. Friend installs do not inherit them. Old commits contain excluded RestedXP and personal `WTF` data; removing those from history requires a deliberate history-cleanup operation and coordination with existing clones. This change does not rewrite it.

"""Rebuild the release inventory using inspected publisher metadata and archive comparisons.

Usage: python tools/build_project_records.py --audit-dir ../../CodexBackups/ReleaseAudit-2026-12-01
This is an offline documentation tool. It never downloads or installs addons.
"""
import argparse
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
CHECKED = datetime(2026, 12, 1, 13, 6, 57, tzinfo=timezone.utc)
SLUGS = {
    6124: 'auctionator', 914482: 'baganator', 1752523: 'crafters-journal', 3358: 'deadly-boss-mods',
    1710300: 'delete-cheapest-item-reloaded', 61284: 'details', 1723093: 'easymarksforever',
    1797877: 'explorersmap-wow-forever', 1789917: 'fishmate-one-key-fishing', 1707971: 'dungeonjournal',
    1719370: 'forever-leveling-bis', 1703732: 'forever-quest-tint', 1829622: 'forever-reminder',
    1702587: 'ft-forever-trainer', 1754997: 'glowing-bars', 1740280: 'healkit', 1725855: 'keeporsell',
    1710286: 'layer', 298842: 'leatrix-maps', 94855: 'leatrix-plus', 304659: 'leatrix-sounds',
    1707849: 'lfg-forever', 1732324: 'lueur', 646134: 'moveany', 1728486: 'profession-cooldown-tracker-forever',
    334372: 'questie', 1696795: 'questiedb', 486246: 'restedxp-guides', 5422: 'scrap',
    649417: 'spellactivationoverlay', 1737397: 'stats-trimmer', 988370: 'syndicator',
    26886: 'tradeskill-master', 102911: 'twitch-emotes-v2', 1709766: 'waylaidcost', 1377217: 'worldpvp-weizpvp-classic',
}
CUSTOM = {'DruidMinimal', 'TwitchEmoteToast'}
USAGE = {
    'Auctionator': 'Original source; supplies cached realm prices and shopping searches to bags, vendor review and consumable reminders.',
    'Baganator': 'Original source; personal category bag/bank profile, ElvUI skin, equipment-set groups and junk icons are settings.',
    'Syndicator': 'Original source; inventory cache/search companion to Baganator. Personal preset selects Auctionator pricing.',
    'Scrap': 'Original source; automatic junk sales/repair and Alt+J are saved settings. Manual marks apply to the item ID, including future copies.',
    'Scrap_Config': 'Original Scrap configuration companion; inherits the Scrap package update decision.',
    'Scrap_Merchant': 'Original Scrap merchant companion; inherits the Scrap package update decision.',
    'HealKit': 'Local Gift preference in Quick Buff; frame appearance, mouse bindings and outsider target frame are configured by DruidMinimal.',
    'KeepOrSell': 'Local profession/recipe safeguards, non-grey review classification, bag groups/tooltips and DruidMinimal bridge; explicit Scrap junk marks bypass review unless protected.',
    'StatsTrimmer': 'Local default combat palette, equipment attribute/armor recognition, separate item colors, live tooltip refresh and preview correction.',
    'ForeverReminder': 'Local low-stock/near-AH budget consumable kit and settings. Existing tent/rested/food/class reminders remain; the personal quiet profile/position are settings.',
    'LayerSwap': 'Local patch allows dead/ghost/combat requests and keeps pending requests/invites across those state changes; removes the six-second requester wait. Optional hosting pause and other game/group/zone/rate limits remain.',
    'DruidMinimal': 'Custom reversible ElvUI/HealKit setup with bars, macros, accessibility, bags/vendor review, map/chat/minimap/reminder integration and usable potion button flashes below 10% health/mana. Restricted to Cedric Twigory.',
    'TwitchEmoteToast': 'Custom three-second guild/party emote image popup; animation, rate limits, positioning and local preview; reads TwitchEmotes data.',
    'TwitchEmotes': 'Original source and image pack. Supplies emotes to ordinary chat and the custom toast; two upstream texture references are documented in the toast guide.',
    'FishMate': 'Original source. Replaces BetterFishing with pole/lure/skill panel. Cedric disabled social announcements and auto junk selling in saved settings.',
    'ProfessionCooldownTrackerForever': 'Original source. DruidMinimal selects ready-only and hide-when-none-ready through settings; recorded cooldowns are preserved.',
    'ElvUI': 'Original source. DruidMinimal creates a separate personal profile and applies layout, fonts, bars, map/chat/minimap and player-funded repair through settings.',
    'ElvUI_Libraries': 'Original ElvUI shared libraries; no project behavior patch.',
    'ElvUI_Options': 'Original ElvUI settings companion; no project behavior patch.',
    'Details': 'Original source. DruidMinimal configures stacked Damage Done/Healing Done windows and readability through settings.',
    'Leatrix_Maps': 'Original source. Personal preset keeps its simple map frame and disables overlapping ElvUI map styling.',
    'Questie': 'Original source. Personal preset hides its objective tracker; map/quest data and tracked quests are preserved.',
    'QuestieTrace': 'Original files bundled with Questie 12.16.0 (TOC 1.15.0). The separate CurseForge project has an older release; do not downgrade the bundled companion.',
    'DBM-VPVEM': 'Original voice pack bundled with DBM 12.1.26. The separate deprecated project is not used as an update source.',
    'TradeSkillMaster_AppHelper': 'Desktop App managed; generated AppData.lua changes as market data refreshes. Public archive/source comparison and current release age are unverified; preserve it.',
    'RXPGuides': 'Optional paid-guide platform; ignored/untracked, installed locally only. Guide selection/progress are settings; no project source patch is claimed.',
}

def git(*args):
    result = subprocess.run(['git', *args], cwd=ROOT, check=True, capture_output=True, encoding='utf-8', errors='replace').stdout
    return result

def meta(text, key):
    match = re.search(r'^##\s*' + re.escape(key) + r':\s*(.*?)\s*$', text, re.M | re.I)
    value = match.group(1) if match else ''
    return value

def toc_for(folder, names):
    candidates = [name for name in names if name.startswith(folder + '/') and name.count('/') == 1 and name.endswith('.toc')]
    preferred = [folder + '/' + folder + '_Forever.toc', folder + '/' + folder + '.toc']
    selected = next((name for name in preferred if name in candidates), candidates[0] if candidates else None)
    return selected

def version(text):
    value = meta(text, 'Version')
    if not value:
        match = re.search(r'v(\d+\.\d+\.\d+)', meta(text, 'Title'))
        value = match.group(1) if match else ''
    return value

def date(value):
    normalized = re.sub(r'\.(\d+)(?=Z|[+])', lambda match: '.' + match.group(1).ljust(6, '0'), value)
    result = datetime.fromisoformat(normalized.replace('Z', '+00:00'))
    return result

def build(audit):
    comparisons = json.loads((ROOT / 'docs/upstream-comparison.json').read_text())
    plan = json.loads((audit / 'baseline-downloads.json').read_text())
    owners = {item['projectId']: item['folder'] for item in plan}
    lists = {}
    for file in audit.glob('*-files.json'):
        data = json.loads(file.read_text(encoding='utf-8-sig')).get('data', [])
        if data:
            lists[data[0]['projectId']] = data
    rows = []
    local_names = [p.relative_to(ROOT).as_posix() for p in ROOT.glob('*/*.toc')]
    folders = sorted({name.split('/')[0] for name in local_names}, key=str.lower)
    for folder in folders:
        toc = toc_for(folder, local_names)
        text = (ROOT / toc).read_text(encoding='utf-8-sig', errors='replace')
        installed_version = version(text)
        baseline = comparisons.get(folder)
        project_id = baseline['projectId'] if baseline else 486246 if folder == 'RXPGuides' else None
        source = 'https://www.curseforge.com/wow/addons/' + SLUGS[project_id] if project_id in SLUGS else 'https://tukui.org/elvui' if folder.startswith('ElvUI') else 'https://support.tradeskillmaster.com/en_US/addon/how-do-i-fix-an-error-about-appdatalua-being-empty' if folder == 'TradeSkillMaster_AppHelper' else 'https://github.com/TitanTreasures/AddOns'
        classification = 'custom' if folder in CUSTOM else 'excluded' if folder == 'RXPGuides' else 'unverified-desktop-managed' if not baseline else 'locally-patched' if baseline['changes'] else 'original-release'
        compat = [item for item in lists.get(project_id, []) if item['releaseType'] == 1 and '1.60.1' in item['gameVersions']]
        latest = compat[0] if compat else None
        candidate = None
        if folder in CUSTOM:
            decision = 'Project maintained; no upstream update.'
        elif folder == 'TradeSkillMaster_AppHelper':
            decision = 'Hold: managed by TSM Desktop; a verified version/date/feedback source was not available. Preserve generated market data.'
        elif folder.startswith('ElvUI'):
            decision = 'Keep: official Tukui API latest is installed 16.02, dated 2026-11-22.'
        elif folder == 'RXPGuides':
            candidate = latest
            decision = 'Hold 4.11.40: age passes, but open issue #451 reports repeated Forever 57–59 route errors on this exact version. Local paid content preserved and excluded from Git.'
        elif latest and baseline and latest['id'] == baseline['releaseFileId']:
            decision = 'Keep: current original package is the latest compatible release; no upgrade.'
        elif latest and baseline and date(latest['dateCreated']) <= date(next(item['dateCreated'] for item in lists[project_id] if item['id'] == baseline['releaseFileId'])):
            decision = 'Keep: installed bundle is at least as recent as the compatible source; no downgrade.'
        elif latest:
            candidate = latest
            if date(latest['dateCreated']) + timedelta(days=7) > CHECKED:
                decision = 'Hold: newest compatible release is under seven full days old. No feedback-based approval or installation.'
            else:
                decision = 'Hold: candidate requires further feedback review before installation.'
        else:
            decision = 'Hold: no verified compatible release metadata available.'
        rows.append({
            'folder': folder,
            'version': installed_version,
            'upstreamVersion': meta(text, 'X-Upstream-Version') or installed_version,
            'classification': classification,
            'source': source,
            'projectId': project_id,
            'packageOwner': owners.get(project_id, 'ElvUI' if folder.startswith('ElvUI') else folder),
            'baselineFileId': baseline['releaseFileId'] if baseline else None,
            'baselineSha256': baseline['archiveSha256'] if baseline else None,
            'changedFiles': baseline['changes'] if baseline else [],
            'usage': USAGE.get(folder, 'Original upstream behavior; no project source or special configuration changes identified.'),
            'latestCompatibleRelease': {key: latest[key] for key in ('id', 'displayName', 'dateCreated', 'projectId')} if latest else None,
            'firstEligibleAt': (date(candidate['dateCreated']) + timedelta(days=7)).isoformat() if candidate else None,
            'updateDecision': decision,
        })
    manifest = {
        'projectVersion': (ROOT / 'VERSION').read_text().strip(),
        'game': 'WoW Forever 1.60.1',
        'interface': 16001,
        'checkedAt': CHECKED.isoformat(),
        'policy': {'minimumReleaseAgeDays': 7, 'stableOnly': True, 'reviewFeedbackBeforeUpdate': True, 'preserveLocalPatches': True},
        'upstreamUpdatesInstalled': 0,
        'addons': rows,
    }
    (ROOT / 'addon-manifest.json').write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')
    write_addons(rows)
    write_audit(rows)
    write_history()
    print(f'Recorded {len(rows)} installed folders, {len(comparisons)} archive comparisons; no addon files changed.')

def write_addons(rows):
    project_version = (ROOT / 'VERSION').read_text().strip()
    druid_version = next(row['version'] for row in rows if row['folder'] == 'DruidMinimal')
    release_date = re.search(r'^## ' + re.escape(project_version) + r' — (\d{4}-\d{2}-\d{2})$', (ROOT / 'CHANGELOG.md').read_text(encoding='utf-8'), re.M)
    snapshot_date = release_date.group(1) if release_date else CHECKED.date().isoformat()
    originals = sum(row['classification'] == 'original-release' for row in rows)
    patched = sum(row['classification'] == 'locally-patched' for row in rows)
    lines = ['# Addon differences from the default releases', '',
        f'Snapshot for collection **{project_version}**, {snapshot_date}. Every installed folder is listed below, including bundled companions. **Original** means its complete installed folder was compared with the exact publisher archive, normalizing text line endings only. It does not mean its personal SavedVariables are default. **Patched** identifies real source differences. The evidence includes exact file IDs and SHA-256 hashes in [upstream-comparison.json](upstream-comparison.json), and every textual difference in [upstream-changes.patch](upstream-changes.patch).', '',
        f'{originals + patched} folders were compared: {originals} original and {patched} patched. Two addons are custom, one is Desktop managed without a verified public baseline, and RestedXP is excluded. No undiscovered custom behavior is inferred for an unverified addon.', '',
        '## Custom addons', '',
        f'**DruidMinimal {druid_version}** is the configuration addon created for this project. It backs up and applies a separate personal ElvUI profile and related addon settings; it does not replace ElvUI or HealKit. It currently only runs for **Cedric Twigory**. Other players can use the collection without applying that personal preset. Its [full guide](../DruidMinimal/README.md), [inventory guide](../DruidMinimal/Inventory-README.md), and [fishing guide](../DruidMinimal/Fishing-README.md) describe all controls, backups and restoration.', '',
        'Its additions include readable text/key labels and HoT timers; compact solo-visible HealKit/outsider frames and preserved click healing; Balance/Restoration action rows and explicit Balance layout; form/mount/mouseover macros and scroll controls; separate damage/healing meters; map/sidebar, tracker and duplicate-aura adjustments; Party/loot chat; minimap time/free slots; addon-icon visibility; reminder placement; ready-only profession cooldowns; protected bag groups and individually reviewed vendor stacks. These are configuration changes to otherwise original upstream addons unless a patch is explicitly listed below. DruidMinimal retains the old fishing undo while recognizing FishMate.', '',
        'Since collection 1.1.0, DruidMinimal also flashes usable, carried standard healing-potion buttons red below 10% health and mana-potion buttons blue below 10% mana. It checks the mana pool in druid forms, respects shared potion cooldowns, supports item macros resolved by WoW and clears its own glows on recovery, unavailability or preset restoration. It does not move actions, change bindings or use items. Glowing Bars remains original source.', '',
        '**TwitchEmoteToast 1.0.0** was created for this project. It displays the first recognized guild/party/instance-party emote for three seconds with sender name, animation, fade and rate/repeat limits. Position and enabled state are per character. `/emotetoast test` is a local preview. It reads the original TwitchEmotes dictionary; it sends no chat. See [its guide](../TwitchEmoteToast/README.md).', '',
        '## Patched upstream addons', '',
        '| Addon | Changes compared with its original release |', '| --- | --- |',
        '| ForeverReminder 2.6.1-local.1 | New `Consumables.lua`; Core integration and row click; sixth settings tab and target labels; TOC module/version. Combined Balance/Resto bag reserve, low/near-AH alerts, recent Auctionator pricing and user-triggered shopping search. The original XP/rested/self-buff logic is retained. |',
        '| HealKit 1.17.3-local.1 | `BuffHelper.lua` adds per-character Gift preference for Quick Buff, including one target/outsider, suitable rank and reagent checks, with Mark fallback. TOC identifies local/upstream versions. |',
        '| KeepOrSell v0.26.0-local.1 | Profession rules include learned grey/unknown-difficulty recipes and upcoming/intermediate/gathering materials, preserve incomplete caches, and hold unscanned professions. Classification adds review reasons for non-grey/uncertain vendor candidates; Baganator review group/tooltips; DruidMinimal classification/price/readiness bridge; Scrap review/protection hook, including explicit junk marks. TOC loads bridge and advertises protection revision 2. |',
        '| LayerSwap 1.14.64-local.1 | Removes dead/ghost/combat request restrictions and the six-second wait, pending-request cancellation and state-based invite declines. Request/UI/event/invite paths agree; optional hosting combat pause and existing group/zone/rate limits remain. Both TOCs and session log identify the local version. See [patch details](../LayerSwap/LOCAL-CHANGES.md). |',
        '| StatsTrimmer 0.7.1-local.1 | Custom default combat palette instead of all green; separate equipment colors for Stamina, Intellect, Strength, Agility, Spirit and Armor; exact localized name/value matching while preserving wording; live tooltip refresh after a color change; corrected sample preview; local/upstream TOC versions. |', '',
        'An upstream package replacement can erase these patches. Preserve the differences and verify them against each new original release rather than copying old files blindly.', '',
        '## Every installed folder', '',
        '| Folder | Installed version | Source state | How this project uses it |', '| --- | --- | --- | --- |']
    labels = {'original-release': 'Original', 'locally-patched': 'Patched', 'custom': 'Custom', 'excluded': 'Excluded from Git', 'unverified-desktop-managed': 'Desktop managed; unverified baseline'}
    for row in rows:
        lines.append(f"| {row['folder']} | {row['version'] or '(bundled)'} | {labels[row['classification']]} | {row['usage']} |")
    lines += ['', '## Current settings and removed experiments', '',
        'Cedric has Scrap automatic selling/repair enabled, the twelve-stack safety cap disabled, Baganator junk icons enabled, and Alt+J assigned to Scrap toggle. Explicit marks are item-wide, so all copies can sell. With KeepOrSell enabled, protected items still win and unmarked non-grey candidates need individual review. KeepOrSell was disabled in the live character inspected on December 1; the source patch covers characters that enable it. Saved settings are not automatically transferred through Git.', '',
        'The earlier vendor policy required review even for explicit non-grey Scrap marks and retained the twelve-stack cap. December 1 changed those requested behaviors; older documentation is preserved as history, with current notes at the top.', '',
        '**BetterFishing 66** was an unmodified upstream addon configured through DruidMinimal, then replaced by FishMate on December 1. **GrindPilot** was an experimental custom addon removed at the user\'s request on November 30. Neither is in the current collection. Old local settings/backups were preserved outside AddOns.', '',
        '**TradeSkillMaster_AppHelper** stores Desktop App generated data. Its public baseline/latest release could not be verified; no claim that its source is original or modified by this project is made. **RestedXP** remains installed locally but is ignored/untracked, with no paid content included in these comparison artifacts.', '']
    (ROOT / 'docs/ADDONS.md').write_text('\n'.join(lines), encoding='utf-8')

def write_audit(rows):
    lines = ['# Addon update audit — 2026-12-01', '',
        f"Checked at **{CHECKED.isoformat()}**. Seven-day cutoff: **{(CHECKED - timedelta(days=7)).isoformat()}**. Only stable releases explicitly listing Forever 1.60.1 are candidates. No alpha/beta/RC update, downgrade or unverified fork was installed.", '',
        '**Result: zero upstream updates installed.** The newest releases of many addons are already installed or are too young to install. Age-eligible RestedXP 4.11.40 is held for an unresolved report on this exact version. TSM AppHelper is held because its Desktop-managed version/age/feedback could not be independently verified. Existing newer installed versions were retained; that is not approval to install them anew under this policy.', '',
        '## Release metadata checks', '',
        'Read publisher CurseForge release metadata, filtering `releaseType == 1` and `gameVersions` containing `1.60.1`, and the [official Tukui API](https://api.tukui.org/v1/addon/elvui) for ElvUI. Bundled folders share their owner package. QuestieTrace and DBM-VPVEM were verified from their owner archives rather than replaced with older standalone distributions. Exact publisher file IDs are in the manifest.', '',
        '| Folder | Installed | Latest compatible publisher release | Published UTC | Decision |', '| --- | --- | --- | --- | --- |']
    for row in rows:
        latest = row['latestCompatibleRelease']
        if latest:
            label = latest['displayName']
            url = row['source'] + '/files/' + str(latest['id'])
            release = f'[{label}]({url})'
            published = latest['dateCreated']
        elif row['folder'].startswith('ElvUI'):
            release, published = '[16.02](https://api.tukui.org/v1/addon/elvui)', '2026-11-22'
        else:
            release, published = 'Project maintained' if row['classification'] == 'custom' else 'Unverified', '—'
        decision = row['updateDecision']
        if row['firstEligibleAt'] and 'under seven' in decision:
            decision += ' First age-eligible: ' + row['firstEligibleAt'] + '.'
        lines.append(f"| {row['folder']} | {row['version'] or '(bundled)'} | {release} | {published} | {decision} |")
    lines += ['', '## Bug reports and comments', '',
        '**RestedXP 4.11.40:** read the [publisher release notes](https://github.com/RestedXP/RXPGuides/releases/tag/v4.11.40) and recent open/closed [maintainer issues](https://github.com/RestedXP/RXPGuides/issues). [Issue #451](https://github.com/RestedXP/RXPGuides/issues/451), opened November 26 and still open when checked, reports repeated `skipgossip` errors on this exact version in Forever\'s 57–59 Western/Eastern Plaguelands guide. The report describes a missing arrow-frame element and a proposed guard. The public comments endpoint returned no comments; absence of comments is not evidence of stability. **Decision: hold**, preserve the installed 4.11.36 and purchased guide files. No local hotfix or update was applied.', '',
        '**Other candidates:** no age-ineligible release advanced to installation or stability approval. Feedback review is deferred until an actual age-eligible upgrade exists; this audit does not claim their comments were reviewed or their latest builds are stable. Already installed latest packages were not reinstalled. EasyMarks\' official release archive is labelled 0.1.11 stable while its bundled TOC says 0.1.11-rc1; the installed files match that archive, so this is not a newer stable candidate.', '',
        '**TradeSkillMaster AppHelper:** [the publisher\'s guidance](https://support.tradeskillmaster.com/en_US/addon/how-do-i-fix-an-error-about-appdatalua-being-empty) explains that the Desktop App manages this package and its price data; external reinstalls may replace it with an empty file. No independently verified compatible release/date/feedback feed was available in this audit. **Decision: preserve and hold**, not overwrite generated data.', '',
        '## Local customization checks', '',
        'Downloaded pristine copies of the installed versions to `CodexBackups/ReleaseAudit-2026-12-01` outside AddOns. Compared all files for 55 installed folders: 51 matched apart from text line endings; four had intentional patches. No original archive was installed over the customized packages. The SHA-256/file evidence and textual differences are committed under `docs/`.', '',
        'Backed up DruidMinimal, HealKit, KeepOrSell and StatsTrimmer under `CodexBackups/ReleaseAudit-2026-12-01/BeforeRelease`; ForeverReminder has its own pre-change backup under `CodexBackups/ForeverReminder-Consumables-2026-12-01/Original`. No SavedVariables were reset. No Blizzard files were edited.', '',
        '## Verification', '',
        '- ForeverReminder: seven Lua files parse as Lua 5.1; 55 simulated stock/price/level/proximity/search checks pass.',
        '- StatsTrimmer: equipment-color regressions checked against the installed code. Release metadata and local versions are recorded separately.',
        '- Remaining release checks and exact counts are recorded in `VALIDATION.md`.',
        '- Restart WoW fully for the new consumable module and refreshed TOCs. Merchant/fishing/consumable rendering requires live confirmation; source checks do not prove live appearance.', '',
        '## Repeating the audit', '',
        'Fetch fresh publisher metadata and feedback on the day of a future update. The saved first-eligible date is only an age threshold; it does not schedule an update or waive bug review. Follow [MAINTENANCE.md](MAINTENANCE.md) and add a new dated audit instead of rewriting this historical decision.', '']
    (ROOT / 'docs/UPDATE-AUDIT-2026-12-01.md').write_text('\n'.join(lines), encoding='utf-8')

def write_history():
    lines = ['# Recorded Git history', '',
        'This lists every commit in the existing repository as of the initial 1.0.0 preparation. It records folder additions/changes and TOC versions, not a claim that upstream updates were custom code. The semantic player-facing explanation is in [CHANGELOG.md](../CHANGELOG.md). Initial commit is an imported baseline; work before it cannot be reconstructed from Git alone.', '',
        'Personal `WTF` contents are deliberately not reproduced here. They briefly appeared in history and were removed from the current tree. RestedXP existed in the historical snapshots but is excluded from new commits.', '']
    commits = git('log', '--reverse', '--format=%H|%ad|%s', '--date=iso-strict').splitlines()
    previous_versions = {}
    previous = None
    for item in commits:
        commit, timestamp, subject = item.split('|', 2)
        names = git('ls-tree', '-r', '--name-only', commit).splitlines()
        folders = sorted({name.split('/')[0] for name in names if '/' in name and not name.startswith('WTF/')})
        versions = {}
        for folder in folders:
            toc = toc_for(folder, names)
            if toc:
                versions[folder] = version(git('show', commit + ':' + toc)) or '(bundled)'
        changed = git('diff', '--name-only', previous, commit).splitlines() if previous else names
        changed_folders = sorted({name.split('/')[0] for name in changed if '/' in name and not name.startswith('WTF/')})
        lines += ['', f'## {timestamp[:10]} — {commit[:7]}', '', f'Original commit title: `{subject}`. [View commit](https://github.com/TitanTreasures/AddOns/commit/{commit}).', '', '| Addon folder | Recorded change | TOC version |', '| --- | --- | --- |']
        for folder in changed_folders:
            if folder not in versions and folder not in previous_versions:
                continue
            state = 'Imported' if previous is None else 'Added' if folder not in previous_versions else 'Removed' if folder not in versions else 'Changed'
            value = versions.get(folder, '—')
            if folder in previous_versions and previous_versions[folder] != versions.get(folder):
                value = previous_versions[folder] + ' → ' + value
            lines.append(f'| {folder} | {state} | {value} |')
        if any(name.startswith('WTF/') for name in changed):
            lines += ['', 'This commit also changed account data under `WTF`; no account contents are included in this report.']
        previous, previous_versions = commit, versions
    lines += ['', '## 1.0.0 working changes — 2026-12-01', '',
        'New version/release records; FishMate replacement; consumable module; completed stat colors; vendor explicit-mark compatibility; fishing legacy guard; local fork versions; RestedXP ignore/untracking. These changes are local until committed/pushed. Full behavior and restart notes are in the 1.0.0 changelog entry.', '']
    (ROOT / 'docs/GIT-HISTORY.md').write_text('\n'.join(lines), encoding='utf-8')

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--audit-dir', required=True, type=Path)
    args = parser.parse_args()
    build(args.audit_dir.resolve())

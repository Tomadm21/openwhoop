# Pulshain — notices and modifications

Pulshain is an independent, modified version of [OpenStrap Edge](https://github.com/OpenStrap/edge), maintained by [Tomadm21](https://github.com/Tomadm21). Changes through **2026-12-16** include the Pulshain name and runner icon, application identifiers, German localization, strength training plans, nutrition tracking and the iPhone preview workflow.

The code is available under the [GNU Affero General Public License, version 3](LICENSE). See the [original copyright notice](NOTICE) and [upstream trademark policy](TRADEMARKS.md). The iPhone preview ZIP includes a link to the exact source revision in `SOURCE.txt`. The pinned protocol and analytics revisions are listed in [pubspec.yaml](pubspec.yaml).

Pulshain is not affiliated with, sponsored by or endorsed by WHOOP, Inc. or OpenStrap. Device names identify compatible hardware. Trademarks belong to their respective owners.

## wger exercise data

`lib/ui2/activity/wger_exercises.g.dart` contains selected fields (names,
aliases, muscles, equipment, categories) from the [wger](https://wger.de)
exercise database, limited to the movements listed in
`tool/wger_weightlifting_selection.dart`. Each entry is available under
CC BY-SA 3.0, CC BY-SA 4.0 or CC0, and each row keeps its source UUID and the
author/license credits of its base data and translations. This data stays under
those licenses, separate from the AGPL-licensed code. Refresh with
`dart run tool/update_wger_exercises.dart`.

## Preview build 112 · 2026-12-16

This revision adds an offline dashboard tour using demo screenshots, updates the
report worker tooling, changes the inert iOS configuration placeholder and adds
a separate Android packaging step for offline signing. The tour makes no changes
to the user's health history. Release notes link to the exact source revision.

# Pulshain launch drafts

Only send once the demo is live and the linked assets have been checked. The drafts describe preview 112. Announce build 113 separately after device tests and publication. Check each community’s posting rules and disclose project involvement. Never solicit votes.

## Show HN

**Show HN: Pulshain – a local-first fitness diary for iPhone and Android**

https://tomadm21.github.io/pulshain/demo/

I maintain Pulshain, an open-source project based on OpenStrap Edge. I wanted to see my last strength session, meals and recovery in one place without creating another account. The browser demo lets you change a set or add breakfast and see the totals update. It runs in memory and needs no install.

The Flutter app stores the diary in SQLite. An interesting constraint is what to do when a sensor reports only part of a night. Missing readings stay missing. A live pulse alone cannot recreate a sleep timeline.

The mobile builds are experimental. Android has a signed APK. The iPhone preview requires personal signing. I’d especially like feedback on what gets in the way between installation and the first useful session.

Source and limitations https://github.com/Tomadm21/pulshain

## Reddit · open-source mobile communities

**I’m building an open-source workout diary. Could you try logging one set?**

I maintain Pulshain. I’m testing whether the workout log makes sense on a small screen. Open https://tomadm21.github.io/pulshain/demo/ on your phone, open Activity, log two bench press sets, then remove the first one. Did the result match what you expected?

This is a small web demo with sample data. The mobile app also has meals, trends and sensor-based sleep views. It grew out of OpenStrap Edge. The code, install steps and firmware limitations are at https://github.com/Tomadm21/pulshain. Feedback about your phone model and where you got stuck is enough. Please keep health data private.

## Short posts

**EN** · What did I lift last week? Pulshain puts sets, meals and recovery in one open-source diary. Try a set in the browser, no account needed. I maintain the project and would love feedback on the flow. https://tomadm21.github.io/pulshain/demo/

**DE** · Wie viel Gewicht hatte ich beim letzten Training? Mit Pulshain halte ich Sätze und Mahlzeiten fest und sehe meine Woche auf einen Blick. Probier das Trainingstagebuch direkt im Browser aus. Was fehlt dir? https://tomadm21.github.io/pulshain/de/demo/

## Short video

Use sample data in portrait orientation. Start with the last logged set. Change 40 kg to 45 kg and save eight reps. Cut to the new volume, undo the entry and end with the demo link. Add captions in the language of the post. For a dashboard walkthrough use the [20-second tour](https://tomadm21.github.io/pulshain/tour.mp4).

## First four weeks

1. Verify the [sitemap](https://tomadm21.github.io/pulshain/sitemap.xml) under the exact Pages property in Google Search Console and Bing Webmaster Tools. Verify ownership before submitting. Use separate pages for English and German queries. Check indexing of a guide and the demo.
2. Run five consent-based usability sessions. Ask testers to log a set, find the previous workout and import one session. Count completions and record only the point of friction. Fix the most frequent blocker.
3. Post in one suitable community, answer questions, then schedule Show HN when a maintainer can respond. Keep a log of publication dates, release download counts and actionable reports.
4. Compare weekly search impressions, clicks, asset downloads and voluntary return reports. Downloads are not active users. Use the [beta checklist](../guides/BETA.md) for the next cohort. Avoid adding health data or identifiers to marketing metrics.

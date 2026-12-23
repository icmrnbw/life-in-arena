# Play Store kit for Emberpit

Everything here is ready to paste into Play Console. Listing text in all 16 languages is in `listing/<code>.txt`
(first line = short description, max 80 characters; the rest = full description, max 4000).

## App details

- App name: **Emberpit** (Hero Arena Survival)
- Category: Games > Action. Tags: Roguelike, Action RPG, Offline
- Free, no ads, no in-app purchases
- Contains ads: No
- Privacy policy URL: https://github.com/icmrnbw/life-in-arena/blob/v1.0.0/PRIVACY.md
- Package: com.emberpit.game
- Keep "Warcraft", "Blizzard", "Life in Arena" and "DotA" out of every field.

## Data safety form

- Does your app collect or share any of the required user data types? **No**
- Is all of the user data collected by your app encrypted in transit? Not applicable (nothing collected)
- Do you provide a way for users to request that their data be deleted? Not applicable (nothing collected)

## Content rating questionnaire (IARC)

- Category: Game
- Violence: fantasy violence against fantasy creatures and humanoid figures, no blood or gore beyond red damage numbers and stylised hits. Answer "Yes" to fantasy violence, "No" to realistic violence, gore, and violence against realistic humans.
- Sexuality, language, drugs, alcohol, gambling: No. (Gold and the shop use in-game currency only, with no real money.)
- User interaction or sharing, location sharing, digital purchases: No.
- Expected result: PEGI 7 / ESRB Everyone 10+ / USK 6.

## Target audience

- Age groups: 13-15, 16-17, 18+ (leave under-13 unticked so the Families policy does not apply).
- Appeals to children? No.

## Graphics

All of it is ready to upload. Play asks for the picture sizes listed on
[its own page](https://support.google.com/googleplay/android-developer/answer/9866151); the files below fit them.

| Asset | Size | Files |
| --- | --- | --- |
| App icon | 512 x 512 PNG | `icon-512.png` |
| Feature graphic | 1024 x 500 PNG, no alpha | `feature-graphic.png` |
| Phone screenshots | 8 of 1920 x 1080 | `screens/phone/` |
| Tablet screenshots (use them for both 7-inch and 10-inch) | 4 of 2560 x 1440 | `screens/tablet/` |
| Foldable screenshots | 1:1, 4:3 and 16:10 | `screens/foldable/` (Play asks games for them [from April 2027](https://developer.android.com/blog/posts/elevating-game-quality-foldables-large-screens-google-play)) |
| Trailer | YouTube link, 30-45 s | not made yet, optional |

The pictures are real frames of the game, not mock-ups. To take new ones, see `--nohud`, `--scene=` and `--lang=` in `CONTRACT.md`.

## The bundle and the signing key

Play takes the `.aab`, not the APK. `.github/workflows/release-aab.yml` builds it on GitHub.

- The release key is not in this repository, and must never be: the repository is public.
- Add it once as the repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS`
  ([Settings > Secrets > Actions](https://github.com/icmrnbw/life-in-arena/settings/secrets/actions)). Then every bundle comes out
  signed and ready to upload. Without the secrets the workflow signs with a throwaway test key, which Play would accept once
  and then never again for an update.
- On the first upload choose to let Play sign with our own key
  ([Play App Signing](https://developer.android.com/studio/publish/app-signing)). Then the game from Play and the APK
  from GitHub have the same signature, and one updates over the other without losing the saves.

## Closed test first

A personal developer account made after 13 November 2023 has to run a closed test before it can publish:
at least 12 testers who stay opted in for 14 days in a row ([Play's rule](https://support.google.com/googleplay/android-developer/answer/14151465)).
Add their Google account emails to a closed-testing track, share the opt-in link, and ask them to keep the game installed.

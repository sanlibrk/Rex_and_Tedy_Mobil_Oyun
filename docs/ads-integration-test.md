# SuperAwesome integration, test branch only

The actual game shares one `GameBreakAdHost` for Story and Endless Run. It offers a cached ad after a story result or Endless result; there is no async presentation, delay to continue, production request, paid account or publisher placement in this branch. The existing two-natural-break, three-minute cooldown and session cap policy still applies.

- Default and Release: vendor framework not linked; no SDK initialization.
- Isolated Debug Simulator: the CI patch selects only the direct `SuperAwesome` SDK at exact 10.2.6 without the AdMob product. Default test launch on `org.example.rexadsintegration` exercises the real menu with the test switch off.
- An explicitly authorized Sandbox QA run may separately launch this synthetic game with `--rex-superawesome-staging`. The compiled adapter can use only staging and the public documented test placement 30473; no production codepath or production placement. Preload once when the menu is active and connectivity is present. No fill or late fill never blocks progress. An SDK callback cannot present.
- The sample is not evidence of Apple approval, privacy compliance or Turkish payouts. Before enabling anything live, verify provider onboarding/fees/individual Türkiye payouts, exact production configuration and disclosures, reporting/targeting information inside the game, age-appropriate human review, data handling, close/gate and old-device checks. No Apple action until user approves the revised gameplay and production ads are verified.

Official references: [SDK installation](https://sdks.superawesome.com/docs/ios/add-sdk), [interstitial public test placement](https://sdks.superawesome.com/docs/ios/interstitial-ads), [Apple review guidelines](https://developer.apple.com/app-store/review/guidelines/).

# Build 4 gameplay quality rework — development branch

This candidate responds to the Build 3 playtest feedback. It is **not an App Store submission or a signed two-device IPA**. Build 3 remains recoverable; existing completed chapter stars are preserved while incompatible old room checkpoints and old scoring records do not masquerade as results for the new layouts.

## Adventure

The adventure retains 30 chapter identities across Toy Room, Pillow Forest and Night Station, but replaces the previous 315-room route with 96 purposefully paced rooms (3–4 per chapter). The first room teaches the bridge, then the friends reunite and repair the Moon Button's light to bring the stranded toy train home. Each chapter has a localized narrative beat. No chapter repeats its own room mechanic. Difficulty comes from timing windows, marked character-operated switches, weight plates, moving crossings, chase sequences and three guardian encounters, rather than only repetition.

Rex moves heavy cargo and powers flame switches. Teddy reaches elevated switches inaccessible to Rex's normal jump. On-screen markers identify the next objective, required hero or action, and open/closed exit state. Fragment pickups charge a temporary ability every three distinct acquisitions in a room; stars determine access to subsequent chapters. The three-heart checkpoint rule remains. Scenery shifts with camera movement and stage progress, with distinct world artwork and midground landmarks.

## Endless run

The seeded course uses 12 mixed encounter sequences, five hazard types and gradual difficulty phases. Rex charges on the ground; Teddy glides in the air. Three hearts, crystal energy (eight per heal or shield), clean-clear combo multiplier and damage recovery give each pickup and risk a purpose. World artwork crossfades and scrolls with distance. The old score namespace is kept separate from this changed scoring model.

## Startup and menus

The original Rex and Teddy portraits animate on cold launch (reduced-motion fallback); the startup chime and separate menu soundtrack are generated from original music synthesis. Effects and music retain independent saved settings. Chapter selection shows world art, meaningful story goals, completion progress, collected stars and checkpoint status.

## Release gates

- Portable Swift tests: actual fixed-step chapter solutions, character requirements, reward accounting, old-save migration, endless mode and audio validity.
- Native interaction: launch, main and story menu, audio settings, pause/restart/resume, gameplay controls, real in-game mechanics/screenshots and endless run.
- Integrated candidate: iPhone, iPad, Apple Silicon Mac (Catalyst), tvOS and iPad-on-visionOS compatibility compile/launch/controls as applicable.
- Original assets and offline rules; no new ads, network service, external SDK, purchase, tracking or private data.
- Only the final verified signed test package for the two registered iPhones proceeds to Burak and Erva. App Store review remains on hold until the new candidate is accepted on both.

Automated completion is not a claim that subjective game feel is perfect. This candidate specifically needs real play on both phones.

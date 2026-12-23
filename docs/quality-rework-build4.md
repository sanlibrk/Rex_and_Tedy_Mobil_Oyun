# Build 4 gameplay quality rework — development branch

This candidate responds to the Build 3 playtest feedback. It is **not an App Store submission or a signed two-device IPA**. Build 3 remains recoverable; existing completed chapter stars are preserved while incompatible old room checkpoints and old scoring records do not masquerade as results for the new layouts.

## Adventure

The adventure retains 30 chapter identities across Toy Room, Pillow Forest and Night Station, but replaces the previous 315-room route with 96 purposefully paced rooms (3–4 per chapter). The first room teaches the bridge, then the friends reunite and repair the Moon Button's light to bring the stranded toy train home. Each chapter has a localized narrative beat. Teddy is separated and must be reached/rescued at the prologue, forest pursuit and final depot; in these Rex-only rescue sequences switching to Teddy is disabled. Six mid-story endings reveal new clues and stakes. No chapter repeats its own room mechanic. Difficulty comes from timing windows, marked character-operated switches, weight plates, moving crossings, chase sequences and three guardian encounters, rather than only repetition.

Rex moves heavy cargo and powers flame switches. Teddy reaches elevated switches inaccessible to Rex's normal jump. On-screen markers identify the next objective, required hero or action, and open/closed exit state. Fragment pickups charge a temporary ability every three distinct acquisitions in a room; stars determine access to subsequent chapters. The three-heart checkpoint rule remains. Each loss reports its actual engine cause (pit, toy collision, trap, service-motor pressure) and the exact room used for retry. First two retries retain prior completed room progress; after the third, a chapter reset starts with three hearts only when the player starts again, not by closing the app. New room checkpoint is persisted before its brief visual arrival; final grades and earned abilities are persisted before celebration. The player bridge powers a faulty maintenance locomotive on its own continuous lower service track, separate from the stranded passenger train; the visible pressure front matches the core catch boundary. Three permanent earned abilities provide optional mastery rather than blocking story progress: 2 stars in the Toy Room chapter 3 timing trial grants Teddy one extra aerial jump per chapter; 2 stars in the Toy Guardian chapter 10 grants Rex one shielded hit per chapter; 3 stars in the Forest Guardian chapter 10 earns an optional-fragment pickup range boost. Bronze still advances the story, and replay can earn the upgrade. Spent chapter reserves persist through room retry and app close, only replenishing upon a chapter restart or new chapter. Scenery shifts with camera movement and stage progress, with distinct world artwork and midground landmarks.

## Combat and motion

Rex starts a room with one ember and can hold at most four. Fire spends a shot even when it misses. Visible path cells, certain crates, and stomps replenish embers. A marked single-charge emergency refill beside an unresolved mandatory flame objective prevents a wasted shot from soft-locking a chapter. Original roller and spring toys have actual patrol/hop and collision behavior; either hero can stomp from above, Rex can fire at them, and side contact costs a life unless a shield absorbs it. Core selects the nearest single hit so a visual projectile cannot disable both a nearer crate and a farther enemy.

Action-driven SpriteKit presentation adds bounded effects, distinct jump/landing squash, hero swapping, ability pulses, shield rings, ember/projectile impacts and original sound effects. These follow actual core events and never modify collision or scoring. Reduce Motion suppresses decorative repeated motion while preserving meaningful movement cues.

## Endless run

The seeded course uses 12 mixed encounter sequences, five hazard types and gradual difficulty phases. Rex charges on the ground; Teddy glides in the air. Three hearts, crystal energy (eight per heal or shield), clean-clear combo multiplier and damage recovery give each pickup and risk a purpose. World artwork crossfades and scrolls with distance. The old score namespace is kept separate from this changed scoring model.

## Startup and menus

The original Rex and Teddy portraits animate on cold launch (reduced-motion fallback); the 0.46-second original fire whoosh/crackle, startup chime and separate menu soundtrack are generated from original music synthesis. Effects and music retain independent saved settings. Chapter selection shows world art, meaningful story goals, completion progress, collected stars and checkpoint status.

## Release gates

- Portable Swift tests: actual fixed-step chapter solutions, character requirements, reward accounting, old-save migration, endless mode and audio validity.
- Native interaction: launch, main and story menu, audio settings, pause/restart/resume, gameplay controls, real in-game mechanics/screenshots and endless run.
- Integrated candidate: iPhone, iPad, Apple Silicon Mac (Catalyst), tvOS and iPad-on-visionOS compatibility compile/launch/controls as applicable.
- Original assets and offline rules; no new ads, network service, external SDK, purchase, tracking or private data.
- Only the final verified signed test package for the two registered iPhones proceeds to Burak and Erva. App Store review remains on hold until the new candidate is accepted on both.

Automated completion is not a claim that subjective game feel is perfect. This candidate specifically needs real play on both phones.

### Timing crossings
Moving-platform rooms now contain two or three long-gap crossings. The paired platforms begin in alternating directions and have larger travel spans; a visible rail and end markers telegraph the timing. Real fixed-step routes must board and ride every crossing, with measured waiting ticks.

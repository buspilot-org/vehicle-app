# Threat model — Buspilot Crew

## 1.1 Header

- **Project**: Buspilot Crew (buspilot-org/vehicle-app): the Flutter app
  that drivers and assistants use in the bus. On Android it runs shifts with
  their checklists (the alcohol check among them), sends the bus's positions
  to the Engine with the Traccar Client SDK, and can run as a phone that
  stays in one bus or as a bus screen; on a car's centre screen (Automotive
  Grade Linux) it runs a reduced set. Published on Google Play as "Buspilot
  Crew" (`org.buspilot.vehicle`).
- **Version binding**: commit `c745e5fddc0df90e217e73ce1251ea9f3f0cd323` on
  `main` (2026-12-15, buspilot-org/vehicle-app#160, "Bus screen mode: crew
  tap their name on the bus's screen"). The repository has no release tags;
  a Play build carries `version: x.y.z+N` from `pubspec.yaml`, built from a
  commit on `main`. A report against a later commit is triaged against the
  model as it stood at that commit. Amended on 2026-12-16 by the pull
  request that closes buspilot-org/vehicle-app#161 (setup codes checked
  against the build's service), and on the same day by the pull request
  that closes buspilot-org/vehicle-app#169 (addresses on the settings screen
  checked against the build's service): the parts they changed describe the
  code as of those pull requests. Amended on 2026-12-24 by the pull request
  that closes buspilot-org/vehicle-app#203 (a shared phone registers with a
  one-time code and keeps a secret of its own), and on the same day by the
  one that closes buspilot-org/vehicle-app#204 (sign-in with a staff card and
  a PIN on such a phone; sign-out when no shift starts). Amended on
  2026-12-25 for the photos in checklists (buspilot-org/server#32).
- **Date / author**: 2026-12-16, written for the maintainer. Tracking:
  buspilot-org/vehicle-app#76, part of buspilot-org/internal#29.
- **Generation metadata**: produced with AI assistance. Model/agent: Claude
  Opus 5.5 (`claude-opus-5-5`) in Claude Code; effort: default. Skills used:
  the Alpha-Omega `threat-model` plugin, version 1.2.1 at commit
  `192fd60cd0afe8851128ce4c68ed68c174c11948` (orchestrator plus
  `threat-model-recon`, `threat-model-surface`, `threat-model-interview` in
  draft-first mode, `threat-model-authoring`, `threat-model-backtest`,
  `threat-model-sidecar`), and the Geolonia question bank
  (`geolonia-skills:threat-model-geolonia`), sections A (hosted service, read
  from the client's side), C (multi-tenant service, as a client of one), E
  (GitHub Actions, for the repository's check and the release scripts), F
  (infrastructure, used for the Android manifest and the device-owner setup)
  and G (meta). No MCP servers were used; a fresh read-only subagent reviewed
  the text before the draft pull request, and another after the maintainer's
  answers were applied.
- **Reporting cross-reference**: a finding that violates a §1.11 property
  is reported privately through GitHub's private vulnerability reporting for
  this repository, which is enabled; not in a public issue. A finding that
  lands in §1.3 or §1.12 is closed citing this document. `SECURITY.md`
  at the repository root says the same for reporters and links this model.
- **Status**: accepted, 2026-12-16. The maintainer answered the three
  question waves (Q1–Q13) in one batch on 2026-12-16, accepting every
  proposed answer; the claims they ratified carry *(maintainer, 2026-12)*
  and no **inferred** or **assumption** tag remains. The questions and their
  answers are recorded in `docs/threat-model-pilot-notes.md`. Closure
  constraint: an **inferred** claim may escalate a report but never close
  it, and an **assumption** closes only what the triage policy below
  permits.
- **Triage policy**: `strict` (by maintainer ruling, 2026-12). Should an
  **assumption** be added in a later revision, it escalates and never
  closes. See §1.17.
- **Provenance legend**: *(documented, source)* = stated in the named source
  of this repository (README, `docs/`, a source file's header comment, a
  manifest or build-file comment) or of a sibling model; *(maintainer,
  YYYY-MM)* = confirmed by the maintainer in answer to this process;
  *(assumption, QN)* = a conservative default the author applies now, to be
  ratified by question `QN` in §1.18 (none present in this revision);
  *(inferred, QN)* = reasoned from code, settings or the platform's
  documented behaviour without a committed statement, open as question `QN`
  in §1.18 (none present in this revision). The design notes in the private
  repository buspilot-org/internal are not cited: a reader of this public
  repository cannot check them. README sources are cited by their heading
  (for example README "Positions"); a bold bullet label inside a section is
  given after it ("Positions", **No token**).
- **Glossary**: a short plain-language glossary is at the end of this
  document (Appendix A).
- **Confidence**: 193 documented / 52 maintainer / 0 inferred / 0
  assumption. Counted as the plugin's validator counts, over §1.2 to §1.19:
  one count per parenthesised tag, by its first kind; the tags in this header
  and its legend are not counted.
- **Backtest note**: no historical corpus was available; the backtest routed N synthesized cases only (N = 24). The repository has no advisories, no issues labelled security and no code-scanning alerts; no issue was closed as "by design" on a security ground. The 24 cases cover all 8 in-scope families, the out-of-scope seed (the server), and both project-specific dimensions, in 22 clusters. Dispositions: 6 `VALID`, 0 `VALID-HARDENING`, 3 `KNOWN-NON-FINDING`, 7 `BY-DESIGN: property-disclaimed`, 3 `OUT-OF-MODEL: adversary-not-in-scope`, 1 `OUT-OF-MODEL: trusted-input`, 1 `OUT-OF-MODEL: non-default-build`, 1 `OUT-OF-MODEL: dependency-contract`, 2 `OUT-OF-MODEL: unsupported-component`, 0 `MODEL-GAP`. Fail-safe figure: 0 of 0 historically-fixed items route to a closing disposition (there are none). 18 of 24 close outright, each licensed by a **documented** or **maintainer** claim; none escalates. The six that escalated in the draft (a forged setup code, the session in backups, the settings of a phone, the alcohol check on a shared phone, a stolen phone, the car's broker) close since the maintainer's answers; the cases were routed again after the answers, and three cases were added for the areas the answers changed (a car screen in a production bus, another app on the phone, a certificate the app does not pin). For buspilot-org/vehicle-app#161 the forged setup code was routed again: in the Play build it is now `VALID` against `P-SETUP-FOR-BUILD-SERVICE`, and a case for a self-hosted build was added, which closes on `D-SETUP-IS-TRUSTED-CONFIG`. For buspilot-org/vehicle-app#169 the settings case was routed again: another host typed into the settings of a Play build is now `VALID` against `P-SETUP-FOR-BUILD-SERVICE`; in a self-hosted build it still closes on `D-SETUP-IS-TRUSTED-CONFIG`. No contradictions, because there is no historical call to contradict. The routing table is producer-side (`.threat-model/backtest.md`, ignored by git); the figures here are its only published part.
- **Sibling models**: the server model in buspilot-org/server
  (`threat-model.md`, accepted 2026-12-02 in buspilot-org/server#83; its
  bus-screen revision merged in buspilot-org/server#275) covers everything
  Crew reaches on the server: row-level security, the shift and checklist
  functions, the `bus_*` functions and the `bus-screen-sign-in`,
  `register-shared-phone` and `card-sign-in` Edge Functions, the Engine's position route and its staff endpoints. The Office
  model in buspilot-org/office (`threat-model.md`, accepted 2026-12-02 in
  buspilot-org/office#63; its bus-screen revision merged in
  buspilot-org/office#135) describes the QR codes Crew scans from Office's
  side. This model cites both by property ID (for example "server
  `P-POSITION-SENDER-BOUND`", "Office `P-SETUP-QR-NO-SECRET`") and does not
  re-derive them.

Buspilot tracks privately operated buses (schools, kindergartens, driving
schools, hotel shuttles, sports clubs) and tells riders and parents when the
bus arrives. Crew is the app in the bus: staff sign in with an email code,
start a shift on a vehicle, answer the checklists the office set up, and the
driver's phone sends the bus's positions straight to the Engine while the
shift runs *(documented, README "Shifts"; README "Positions": "There is no
Traccar server in between.")*. Who may start which shift, answer which
checklist or end which trip is decided by the server (server
`P-TENANT-RLS` and the functions' own checks); Crew holds the signed-in
person's session or a bus's credential and nothing more.

> **Triager quick-start.** Given an inbound finding:
> 0. Read the triage policy above (`strict`). It decides what an
>    **assumption** may do in step 8.
> 1. Locate the sink → look up its row in the §1.7 input-trust table (or the
>    §1.8 output statement, for "downstream may assume X" findings).
> 2. Locate the contract dimension → for numeric domain and representational
>    limits, failure/exception atomicity, recursive or cyclic topology,
>    callback/collaborator execution, serialization/reconstruction,
>    reference/object lifecycle, concurrency/reentrancy, resource
>    complexity, or the project-specific `x-credential-at-rest` and
>    `x-configured-endpoint` dimensions, follow the component's row in the
>    §1.7 matrix to its owning claim.
> 3. Check the required attacker capability and control kind against
>    §1.7/§1.10; distinguish data from size, rate, resource name, serialized
>    state and collaborator behaviour.
> 4. Check the affected component against §1.2/§1.3, and any required
>    configuration against §1.6.
> 5. If the root cause is on the server (row-level security, a function, the
>    Edge Function, the Engine), triage it against the server model; if it is
>    in a dependency or a platform (Android, the Traccar Client SDK, Supabase,
>    Flutter, Google Play), apply §1.9.
> 6. Apply §1.17's precedence order, beginning with an exact §1.15 match.
> 7. Assign exactly one §1.17 disposition, citing the licensing section and
>    its provenance. If none fits, assign `MODEL-GAP` and trigger §1.16; do
>    not improvise.
> 8. **Before closing, check the provenance of the claim that licenses the
>    close.** This gate applies to every `OUT-OF-MODEL: *`, `BY-DESIGN: *`
>    and `KNOWN-NON-FINDING` route; `VALID` and `MODEL-GAP` are unaffected.
>    - **documented** or **maintainer** → close.
>    - **inferred** → **escalate, never close**, under either policy.
>    - **assumption** → escalate under `strict` (this model). Under `relaxed`
>      it licenses only a **provisional** close for `trusted-input`,
>      `adversary-not-in-scope`, `unsupported-component`,
>      `non-default-build` or a non-security-critical `property-disclaimed`.
>    - An **assumption** never closes `KNOWN-NON-FINDING`, a
>      security-critical `property-disclaimed` or `dependency-contract`.
>    - A disclaimer that rests on the **absence** of a statement never closes
>      a security-critical report, whatever its tag. §1.12 marks the basis of
>      each disclaimer.
>    Record the outcome as `closed`, `provisional` or `escalated` (§1.17).
>    An escalated finding keeps its disposition; it is not a `MODEL-GAP`.

## 1.2 Scope and intended use

Crew is the staff client of the one hosted Buspilot service. It keeps no
data of its own on a server: it talks to the Supabase project of its setup
(Auth, the Data API and RPCs, the `bus-screen-sign-in`,
`register-shared-phone` and `card-sign-in` Edge Functions), to the
Engine (positions through the Traccar Client SDK, the trip and system-check
reads with the person's access token), and to the map style and tile hosts
*(documented, README "Code layout", "Positions", "Shifts")*. On the phone it
keeps the setup, the shift state, the Supabase session, the phone's tracking
ID and the SDK's buffer of unsent positions *(documented,
`lib/src/setup/setup_store.dart` header; README "What runs in the
background")*.

What Crew decides itself, and what this model therefore covers, is: which
setup it accepts and where that setup sends the person's sign-in, positions
and access token; which credential it holds and where it keeps it; when it
sends positions and with which ID; how a shared phone, a phone that stays in
one bus and a bus screen behave towards the people who pick them up; what it
does on a car screen; and how a Play build is signed and uploaded. Whether a
person may start, join or end a shift, answer or confirm a checklist, or end
a trip is decided by the server *(maintainer, 2026-12)*. A report that a person can
do more on the server than their role allows is a server report even when it
is found through Crew (§1.3).

Crew is AGPL and can be built for another Buspilot service; a build without
`config/service.json` offers only the setup code from Office *(documented,
README "First start: sign in first": "A build without a service")*. The
Play build (with `config/service.json` and `config/review.json`) is
supported, and a build without a service (self-hosted) is supported on the
same terms; debug builds are for development only; the car screen (AGL) is a
demo and unsupported for production use until it ships (§1.3); the engine URL
and vehicle token in the settings are unsupported: the Engine's vehicle event
route takes a driver's sign-in, no vehicle token *(maintainer, 2026-12)*.

Roles, as this model uses them *(maintainer, 2026-12)*:

- **Staff member**: a Supabase Auth user with a staff role at an operator,
  signed in on a phone with an email code; the app never creates accounts
  *(documented, README "Shifts", **Sign-in**)*. Trusted for their own
  shifts within their role; untrusted towards other operators and towards
  shifts that are not theirs.
- **Person at a shared phone or a bus screen**: whoever picks up a shelf
  phone that is still signed in, or taps a name on a bus screen. A bus
  screen acts for anyone on today's crew of its bus *(documented,
  `lib/src/shift/bus_screen_api.dart` header)*.
- **Holder of a dedicated phone**: anyone in the bus with a phone that stays
  in one bus; it sends with the vehicle's own device ID and needs no
  sign-in *(documented, README "Code for a phone that stays in one bus")*.
- **Holder of a code**: a person who scans or replaces the operator's
  setup code, a bus phone's code or a driver's "code for assistants" (QR
  codes), who sees a bus screen code (typed in), or who finds or copies a
  staff card.
- **Operator of the deployment** (the Buspilot team): holds merge rights on
  `main`, the Play upload key, the Play Console with a publishing service
  account that the upload script uses through the maintainer's own Google
  sign-in, and the Supabase project. Trusted; has already won.
- **Platforms**: Android and Google Play services, Google Play, the Traccar
  Client SDK, Supabase, Cloudflare Turnstile, the map hosts; on a car screen
  the car's Linux and its KUKSA Databroker. Trusted collaborators (§1.9).

### Component families

| Family | Representative entry point | Touches outside the process | In model |
| --- | --- | --- | --- |
| `staff-sign-in` | `lib/src/shift/sign_in_screen.dart` (email code), `lib/src/shift/staff_card.dart` and `lib/src/shift/staff_card_sign_in.dart` (staff card and PIN on a registered shared phone), `lib/src/shift/staff_card_pin_change.dart` and `lib/src/shift/change_pin_screen.dart` (change the PIN), `lib/src/setup/account_sign_in_screen.dart` (sign in first), `lib/src/shift/review_sign_in_screen.dart`, the captcha web view (`lib/src/ui/captcha_view.dart`); the session kept by `supabase_flutter` | Supabase Auth; the `card-sign-in` Edge Function; the captcha page and Cloudflare's challenge frames | yes |
| `shift-app` | `lib/src/shift/` (check-in, takeover, checklists with the alcohol check, assistants joining, end of shift), `lib/src/road/` and `lib/src/check/` (the Engine's trip and system-check reads), `lib/src/recording/` (starting a drive that records a route's line), `lib/src/update/` (the minimum build) | the Supabase project (Data API, RPCs), the Engine's `/v1/live/…` and `/v1/staff/…` routes, the map hosts | yes |
| `phone-setup` | `lib/src/setup/` (the setup code, the build's service, the bus phone code, typing by hand), `lib/src/config/` (the settings), the QR scanner | the setup's Supabase project, only to register a shared phone (`register-shared-phone`); else none at setup; the values decide every later connection | yes |
| `position-sending` | `lib/src/tracking/` (the Traccar Client SDK, the app's own background service, the shift watch, the permission screen) | the Engine's `/v1/positions`; Supabase `tracking_shift_open` | yes |
| `bus-screen` | `lib/src/shift/bus_screen.dart`, `lib/src/shift/bus_screen_api.dart`: the code from Office, today's crew list, the `bus_*` functions | the build's Supabase project (`bus-screen-sign-in`, `bus_*` RPCs) | yes |
| `dedicated-phone` | `lib/src/device/` and `android/app/src/main/kotlin/…/device/` (kiosk mode, device owner, start on boot, battery health), `lib/src/ble/` and `lib/src/events/` (tag scanning, the vehicle event queue and upload) | the Engine's `/v1/vehicle-events`: during a shift with the driver's sign-in, on a dedicated phone when an engine URL is set | yes |
| `car-screen` | `lib/src/car/` (positions from the KUKSA Databroker, the trip handed to the driver's screen, the map through maplibre-ivi) | the KUKSA Databroker; the Engine | yes (a demo; production use is out of scope, §1.3) |
| `release` | `android/app/build.gradle.kts` (signing), `tool/build_android_release.sh`, `tool/play_upload.sh`, the build config files, `.github/workflows/check.yml`, `.github/dependabot.yml` | Google Play's publishing API; pub.dev and GitHub (dependencies) | yes |
| tests and tooling | `test/`, `tool/check_file_sizes.dart`, `tool/gen_ja_phrased.dart`, `tool/subset_fonts.py`, `tool/launcher_icons.py` | none | no (§1.3) |

## 1.3 Out of scope (explicit non-goals)

- **The server.** Row-level security, the shift, checklist and trip
  functions, the `bus_*` functions and the `bus-screen-sign-in`,
  `register-shared-phone` and `card-sign-in` Edge Functions, Supabase Auth settings and the Engine are covered by the server
  model (§1.1). A report that Crew lets a person do something the server
  should refuse is a server report *(documented, server model §1.3, "The
  client apps")*.
- **Office and the other clients.** The QR codes Crew scans are made by
  Office; what Office puts into them is in the Office model (§1.8 there).
  The rider app and the website are not modelled yet (buspilot-org/rider-app#65).
- **Theft or loss of a phone**: out of layer, as in the server model; what
  a stolen phone can still do with what Crew stored is described in §1.12
  so that the operator knows what to revoke, as the server model does for
  its layer *(maintainer, 2026-12)*.
- **The car screen in production use**: the car-screen build (AGL) is a
  demo until it ships; a finding that needs it in a production bus is
  `OUT-OF-MODEL: unsupported-component` *(maintainer, 2026-12)*. The
  `car-screen` family describes it so that a demo finding can be routed.
- **The organisation's shared security workflows**: the checks that the
  buspilot-org organisation runs across its repositories are outside this
  model *(maintainer, 2026-12)*.
- **Tests and tooling** (`test/`, the scripts that check file sizes, build
  the phrased Japanese texts, subset the font and draw the launcher icons):
  not shipped. A finding there is `OUT-OF-MODEL: unsupported-component`.
- **Android, Google Play services, the Traccar Client SDK, Supabase and
  Cloudflare themselves**: trusted (§1.9).
- **Things not built** *(documented, README "Buspilot vehicle app" list,
  "What it does (planned)"; README "Shifts", **Tracking ID**)*: the
  tag events on the Engine (its vehicle event route takes only a shift
  phone's health, server#35), trips started from the schedule,
  the boarding check with Bluetooth tags, iPhone builds
  (buspilot-org/vehicle-app#24). A report about them is a §1.16 trigger once they exist.
- **The rights of the operator's own staff towards the operator**: which
  person gets which role, and who is planned on which bus, is the operator's
  choice in Office.

## 1.4 Trust boundaries and data flow

```mermaid
flowchart LR
  subgraph Phone["Phone or car screen"]
    APP[Crew UI] --- ST[(app storage:\nsetup, shift state,\nsession, tracking ID)]
    BG[background service\n+ Traccar SDK] --- BUF[(SDK position buffer,\nevent queue)]
  end
  QR[Setup code, bus phone code,\nbus screen code, join code,\nstaff card] -- scanned or typed --> APP
  CFG[Build config\nservice.json] --> APP
  subgraph Supabase["Supabase project"]
    AU[Auth]
    PR[Data API + RPCs\nRLS, bus_*]
    EF[bus-screen-sign-in,\nregister-shared-phone,\ncard-sign-in]
  end
  EN[Engine\n/v1/positions, /v1/live, /v1/staff]
  CAP[captcha page\n+ challenges]
  MAP[Map style + tiles]
  KU[KUKSA Databroker\non the car]
  APP -- email, code, captcha token --> AU
  APP -- publishable key + access token --> PR
  APP -- bus screen code,\nshared phone's one-time code and secret,\nstaff card, PIN --> EF
  APP -- access token --> EN
  BG -- device ID + fix --> EN
  APP --- CAP
  APP --> MAP
  KU -- position --> APP
  GH[main on GitHub] --> REL[maintainer's build\n+ upload key] --> PLAY[Google Play] --> APP
```

Boundaries, each a trust transition *(documented, README "Positions",
"Phone setup QR code", "What runs in the background", "Release (Android)")*:

1. **QR code or typed text → the phone's setup.** A setup code, a bus
   phone's code or the settings decide which Supabase project the person
   signs in to, where positions go and which Engine gets the access token.
   A build with a service takes only codes for that service, and the token
   goes only to its engine (§1.11 `P-SETUP-FOR-BUILD-SERVICE`); a build
   without one takes the code as trusted configuration (§1.12
   `D-SETUP-IS-TRUSTED-CONFIG`).
2. **Phone → Supabase.** Every request carries the publishable key and,
   once signed in, the person's (or the bus account's) access token; the
   server decides (§1.11 `P-SESSION-OWN-RIGHTS`).
3. **Phone → Engine, positions.** The SDK posts each fix with the phone's
   device ID and no other credential (§1.12 `D-DEVICE-ID-IS-CREDENTIAL`).
4. **Phone → Engine, reads.** The on-the-road screen and the system check
   send the access token to the Engine origin taken from the setup's
   positions URL, in a build with a service only when it is the service's
   engine (§1.11 `P-TOKEN-IN-HEADER-ONLY`, `P-SETUP-FOR-BUILD-SERVICE`).
5. **Person → shared phone or bus screen.** Whoever holds the phone or taps
   a name acts with the session that is there (§1.12
   `D-BUS-SCREEN-PICK-NOT-AUTHENTICATED`, `D-SHARED-PHONE-HOLDER`).
6. **Car → car screen.** Positions come from the car's KUKSA Databroker
   (§1.12 `D-CAR-BROKER-TRUSTED`).
7. **GitHub `main` → Google Play → phones.** The maintainer builds from
   `main`, signs with the upload key and uploads; Google re-signs with the
   app signing key (§1.12 `D-MAIN-IS-RELEASE`).

Reachability preconditions:

- `staff-sign-in`: reachable by anyone who holds a phone with the app, for
  any email address; with a staff card only on a phone the operator
  registered.
- `shift-app`: reachable by a signed-in staff member, and by whoever holds a
  phone that is still signed in.
- `phone-setup`: reachable by whoever sets the phone up, and by whoever can
  put a QR code in front of its camera at setup; the settings by anyone
  with the phone outside a shift.
- `position-sending`: runs on its own while tracking is on; reachable from
  the network only through the answers of the Engine and Supabase.
- `bus-screen`: reachable by whoever holds a bus screen code within its 30
  minutes, and by anyone in front of a set-up screen.
- `dedicated-phone`: reachable by anyone in the bus with the phone.
- `car-screen`: reachable by whatever writes to the car's KUKSA Databroker,
  and by the people at the car's screen.
- `release`: reachable by whoever can push to `main`, hold the upload key
  and run the upload script; pull requests reach only the read-only check.

## 1.5 Assumptions about the environment

- **Runtime**: Android phones and tablets (Google Play build); Automotive
  Grade Linux through the ivi-homescreen Flutter embedder for the car
  screen, without the SDK, the camera and a web view, built with `--debug`
  today *(documented, `docs/car-screen.md`, "What is different on a car
  screen", "Build and run")*. No iPhone
  build *(documented, README "Buspilot vehicle app": "Android only")*.
- **Transport**: HTTPS to Supabase and the Engine in release builds; debug
  builds accept `http` *(documented, `android/app/src/debug/AndroidManifest.xml`
  comment: "Release builds require HTTPS."; `lib/src/setup/setup_payload.dart` `_checkUrl`)*.
  TLS is the platform's, with no pinning *(maintainer, 2026-12)*.
- **Storage**: the setup, the shift state and the settings are in
  `shared_preferences`, which is app-private storage *(documented,
  `lib/src/config/config_store.dart` header)*; the Supabase session is in
  the same store under Supabase's own key *(documented,
  `lib/src/app_home.dart` comment on `_ForgetStoredSession`: "Supabase's own
  session storage")*. Nothing is encrypted by the app *(maintainer,
  2026-12)*. Backups are off and the data extraction rules exclude every
  storage domain, so none of it goes into Android's cloud backup or to a new
  phone in a device transfer *(documented, `android/app/src/main/AndroidManifest.xml`
  comment: "No backups and no device transfer")*.
- **Background**: two foreground services in the app's process (the SDK's
  and the app's own), restarted after a reboot or an update; the SDK keeps
  unsent positions in SQLite and the app keeps unsent vehicle events in a
  file *(documented, README "What runs in the background")*.
- **Dedicated phones**: no screen lock, ideally the app as device owner,
  kiosk mode on *(documented, `docs/dedicated-phone.md`, sections 1 to 3)*.
- **Concurrency**: one shift per phone; the server settles takeovers and
  concurrent ends *(documented, README "Shifts", **Check-in**)*.

### No-surprise side-effects inventory

Negative claims are tagged by how good the scan was. Commands run in the
modeled tree.

- **Outbound network**: the Supabase project of the setup (Auth, Data API,
  RPCs, Storage for the photos in checklists, the `bus-screen-sign-in` Edge Function, `register-shared-phone` when a
  shared phone is set up and `card-sign-in` on such a phone, the `app_version_policy`
  read, `tracking_shift_open`); the Engine (`/v1/positions` through the
  SDK and on a car screen, `/v1/live/trips/…`, `/v1/staff/vehicles/…/check`,
  `/v1/vehicle-events` with a shift phone's health, and on a dedicated phone
  with an engine URL set); the
  captcha page loaded as `https://buspilot.org/` with Cloudflare's
  challenge frames; the map style and its tile hosts; the Play listing and
  the "what's new" page, opened in the phone's browser; on a car screen the
  KUKSA Databroker *(maintainer, 2026-12)*; Firebase Cloud Messaging and
  Firebase Installations (Google), only after sign-in and only if
  notifications are allowed, where the push says only what kind of news
  there is, never a notice's text or anything about a shift
  *(documented, `README.md`, "Messages")*. No analytics or crash reporting:
  `grep -rniE 'sentry|crashlytics|analytics' lib pubspec.yaml android/app/build.gradle.kts`
  — 0 hits.
- **Device storage**: `shared_preferences` (keys `setup.*`, `shift.*`,
  `intro.*`, the tracking settings, the Supabase session); `shift.*` holds
  the check-in as last loaded, for one person, until the sign-out, and the
  starts, check answers (the alcohol check among them), ends and notes that
  wait to be sent, for at most 7 days while the phone reaches the server;
  also after a sign-out it keeps that a person's start check failed, which
  counts for 24 hours (`lib/src/shift/kept_check_in.dart`); photos of
  checklists that wait to be sent, for at most 7 days, in the app support
  folder, with the photo's and the person's ID in the file name
  (`lib/src/shift/checklist_photos.dart`); the SDK's
  SQLite position buffer; the event queue file in the app support folder
  (`lib/src/tracking/companion_task_handler.dart:113`); the kiosk flag in the
  native preferences `buspilot_device`; on a car screen the map style and
  tile cache in the app's cache folder *(documented,
  `lib/src/setup/setup_store.dart` header; `lib/src/events/jsonl_queue.dart`
  header; `docs/car-screen.md`, "The map")*.
- **Sensors and radios**: location in the background, physical activity
  (stop detection), Bluetooth scanning for tags, the battery; the camera
  only on the QR scan screen and, for photos in checklists, on the app's own
  camera screen, with no microphone and nothing in the gallery *(documented,
  `android/app/src/main/AndroidManifest.xml` comments; README "Play Console
  declarations")*.
- **Device administration**: device owner only when set with `adb`; the
  app requests no device-admin policy *(documented,
  `android/app/src/main/res/xml/device_admin.xml` comment: "No policies are
  requested")*.
- **Child processes, servers, scheduled jobs**: none in the app; timers
  only while a screen or the background service runs *(documented, README
  "What runs in the background")*.
- **Logs**: `debugPrint` of errors only, no token or ID by the app's own
  code: `grep -rnE 'debugPrint|developer\.log' lib` — error texts of the
  theme store, the Japanese phrase model, the captcha, the road map, the
  car map and car positions, and the car route (errors, and the name of a
  stop it left out).
  The SDK's log is shown on the tracking screen *(documented,
  `lib/src/tracking/tracking_screen.dart` header)*.

## 1.6 Build-time and configuration variants

Support posture, not defaultness, controls routing. A defect in a supported
configuration is in-model even when the configuration is not the default.

| Knob | Where | Default | Effect on the model | Posture | Provenance |
| --- | --- | --- | --- | --- | --- |
| `config/service.json` (`BUSPILOT_SERVICE`) | `--dart-define-from-file` at build | none: setup code only | the Supabase project, publishable key and positions URL that "sign in first" and bus screens use; with it, a setup code must name the same project and engine (`P-SETUP-FOR-BUILD-SERVICE`) | supported; required for a Play build | *(documented, README "Build config": "Both hold no secrets.")* |
| `TURNSTILE_SITE_KEY` | `config/service.json` | empty: no captcha | the email code request and the review sign-in get a Turnstile token first | supported | *(documented, README "Build config")* |
| `config/review.json` (`REVIEW_SETUP`) | `--dart-define-from-file` at build | none: no review entry | a quiet link on the first screen to the review account's sign-in, set up for the demo operator | supported for the Play build only | *(documented, README "Sign-in for app review")* |
| debug vs release build | `flutter run` / `flutter build` | release for Play; the car screen is built with `--debug` today | debug builds accept `http` URLs and cleartext traffic (`lib/src/tracking/tracking_controller.dart:62`), so a car screen does too | debug is dev-only; the car screen is a demo, unsupported for production use (§1.3) | *(documented, `android/app/src/debug/AndroidManifest.xml` comment)* |
| upload key (`BUSPILOT_UPLOAD_*`, `android/key.properties`) | the maintainer's machine | none: release signed with the debug key | only an upload-key signed bundle can go to Play | debug-signed release builds are for contributors only | *(documented, `android/app/build.gradle.kts` comment: "Release signing with the Play upload key")* |
| app mode (`shifts`, `dedicated`, `busScreen`) | setup on the phone | none until set up | which credential the phone holds and who may act | supported | *(documented, `lib/src/setup/setup_store.dart` `AppMode`)* |
| phone kind (`personal`, `shelf`) | setup code or the phone | `personal` | a shelf phone signs out at the end of each shift (up to 15 minutes later while photos of a check are sent), and when no shift starts within 15 minutes after the sign-in | supported | *(documented, README "Phone setup QR code")* |
| settings: Buspilot address and device ID | settings screen, "Advanced" | from the bus phone code | where a dedicated phone sends and with which ID; a short ID with the engine address is refused; shown masked and changed only after a press and hold and a confirmation | supported, for the Buspilot team | *(documented, README "Code for a phone that stays in one bus")* |
| settings: engine URL and vehicle token | settings screen | empty: no vehicle events | a dedicated phone sends vehicle events with that token; cleared in shift mode; the token hidden and both changed only after a press and hold and a confirmation | unsupported: the Engine takes no vehicle token | *(maintainer, 2026-12)* |
| device owner, kiosk mode | `adb shell dpm set-device-owner`; the status screen | off | lock task on every start; leaving needs a long press | supported for dedicated phones | *(documented, `docs/dedicated-phone.md`, sections 2 and 3)* |
| `KUKSA_ADDRESS`, `MAPLIBRE_IVI_LIBRARY` | environment on the car | `127.0.0.1:55555`; the library path | where the car screen reads positions; which native map library it loads | car screen only; a demo, unsupported for production use | *(documented, `docs/car-screen.md`)*; posture *(maintainer, 2026-12)* |
| `min_build` / `latest_build` | server table `app_version_policy` | 0 | below `min_build` the app asks for an update, never during a shift | supported | *(documented, README "Minimum supported build")* |

## 1.7 Assumptions about inputs

### Per-input-operand trust table

Coverage: 28 rows. They cover the sign-in flow, the setup code and the
other QR codes, the settings, the build config, the answers of Supabase and
the Engine, the person on a shared phone or bus screen, the checklist
answers, the car's broker, app storage and the release inputs. The server's
own inputs are in the server model.

| Entry point | Input operand | Attacker-controllable? | Control kind | Caller must enforce | Provenance |
| --- | --- | --- | --- | --- | --- |
| email code form | email address | yes: anyone with the phone | data, rate | none — Supabase Auth's limits and captcha apply; the app never creates accounts | *(documented, `lib/src/shift/sign_in_screen.dart` header: "nobody can sign up here")* |
| email code form | the one-time code | yes: anyone with the phone | data, rate | none — checked by Supabase Auth | *(documented, README "Shifts", **Sign-in**)* |
| review sign-in | the review account's address and secret | yes: anyone with a Play build | data, rate | none — server `P-PASSWORD-SIGNIN-REVIEW-ONLY` | *(documented, README "Sign-in for app review")* |
| captcha web view | the page and the frames it loads | no: the page is the app's own HTML; frames only from Cloudflare's challenge host | collaborator-implementation | none — `P-CAPTCHA-VIEW-CONFINED` | *(documented, `lib/src/ui/captcha_view.dart` comment: "Only the captcha page and Cloudflare's challenge frames load here;")* |
| setup code (scan or typed) | `supabaseUrl`, `traccarUrl` | yes: whoever puts a code in front of the camera at setup | data | none — with a service in the build, `P-SETUP-FOR-BUILD-SERVICE` (both must be the service's origins); without one, `D-SETUP-IS-TRUSTED-CONFIG` (the form only, HTTPS and a host; the hosts are shown before use) | *(documented, `lib/src/setup/service_config.dart` comment: "must be for that service, its project and its engine")*; the trust without a service *(maintainer, 2026-12)* |
| setup code | `supabaseKey` | yes | data | none — `P-NO-SECRET-KEY-ON-PHONE` | *(documented, `lib/src/setup/setup_payload.dart` comment: "so the app never stores one, even if a wrong code was printed")* |
| setup code | `operatorId`, `operatorName`, `phone`, `v`, `t` | yes | data | none — UUID checked; the name shown only when confirming, cut to 100 characters, not kept; the operator's staff role checked after sign-in | *(documented, README "Phone setup QR code")* |
| setup code | `phoneCode` (one-time, for one shared phone) | yes: whoever sees the code within its 30 minutes can register another phone with it | data | none — `P-SHARED-PHONE-SECRET`; the server takes it once, and Office shows which phones are registered | *(documented, README "Registered shared phones")* |
| staff card (QR code) | the card's secret | yes: whoever puts a code in front of the camera; one of another form is not sent | data | none — server (the card and the PIN are checked there); sent only to the setup's service, `P-CARD-IN-MEMORY-ONLY` | *(documented, README "Staff card sign-in")* |
| card sign-in and PIN change keys | the PIN, the start code, a new PIN | yes: whoever holds the phone and a card | data | none — server (wrong tries are counted there); digits only, `P-CARD-IN-MEMORY-ONLY` | *(documented, README "Staff card sign-in")* |
| build service | `BUSPILOT_SERVICE` values | no: the build's operator | data | trusted (`R-BUILD-CONFIG`) | *(documented, `lib/src/setup/service_config.dart` header: "Like the setup code, it holds no secrets.")* |
| bus phone code | `positionsUrl`, `deviceId`, `vehicleName` | yes: whoever puts a code in front of the camera | data | none — with a service in the build, `P-SETUP-FOR-BUILD-SERVICE` (`positionsUrl` must be the service's engine); without one, `D-SETUP-IS-TRUSTED-CONFIG`; the ID must be 16–64 characters | *(documented, README "Code for a phone that stays in one bus")* |
| bus screen code | the 12-character code | yes: whoever types it | data | none — server `P-BUS-SCREEN-CODE`; sent only to the build's service | *(documented, `lib/src/shift/bus_screen_api.dart` comment: "The function waits at least a second per answer.")* |
| code for assistants | `shift`, `code` | yes: whoever shows a code | resource-name | none — server checks `join_shift` | *(documented, README "Code for a phone that stays in one bus", last paragraph)* |
| settings screen | Buspilot address, device ID (on a shift phone its tracking ID), engine URL, vehicle token | yes: anyone with the phone outside a shift, also on a signed-out shift phone (not on a bus screen or a car screen) | data | none — `D-DEDICATED-PHONE-HOLDER`; while the ID or the token holds a value, the ID shows only its end, the token stays hidden and none of the four can be changed until a press and hold and a confirmation; in a build with a service a changed address must be the service's engine (`P-SETUP-FOR-BUILD-SERVICE`) | *(maintainer, 2026-12)*; the lock *(documented, `lib/src/config/settings_screen.dart` header: "the ID shows only its end")* |
| Supabase answers | rows and RPC results (vehicles, planned shifts, checklists, names, trips) | text written by staff of the operator | data | none — rendered as Flutter text, never as markup or code | *(maintainer, 2026-12)* |
| Supabase answers | another operator's rows | no: the server refuses them (server `P-TENANT-RLS`) | — | trusted | *(documented, README "First start: sign in first": "allowed by row-level security")* |
| Engine answers | trip, stops, times, shape, system check | no: the Engine, a trusted collaborator | collaborator-implementation | trusted for content; a page that is not the Engine's answer counts as no connection | *(documented, `lib/src/road/road_api.dart` header: "the trip, the stop states and the times come from the engine.")* |
| `tracking_shift_open` | true or false | no: the server | collaborator-implementation | trusted | *(documented, `lib/src/tracking/shift_watch.dart` header)* |
| `app_version_policy` | `min_build`, `latest_build` | no: the server | collaborator-implementation | trusted; a failed read never blocks | *(documented, README "Minimum supported build")* |
| bus screen | the person tapped | yes: anyone at the screen | data | none — `D-BUS-SCREEN-PICK-NOT-AUTHENTICATED`; server `P-BUS-SCREEN-OWN-BUS` | *(documented, `lib/src/shift/bus_screen_api.dart` header)* |
| checklists | answers, the alcohol detector reading, who confirmed | yes: the person answering | data | none — the server checks each item and blocks a failed blocking item (server model) | *(documented, `lib/src/shift/checklist_screen.dart` header: "the person enters the result, the reading and who confirmed")* |
| checklists | photos | yes: the person answering | data | none — made anew on the phone (at most 1600 px, JPEG, no metadata); the server takes a file only for a photo named in a stored check, and keeps it private (server model) | *(documented, README "Shifts", **Photos in checklists**)* |
| shared phone | the signed-in session | yes: whoever picks the phone up while signed in | serialized-state | none — `D-SHARED-PHONE-HOLDER` | *(maintainer, 2026-12)* |
| car screen | latitude, longitude, heading, speed from KUKSA | no: the car, trusted | collaborator-implementation | trusted — `D-CAR-BROKER-TRUSTED` | *(maintainer, 2026-12)* |
| app storage | setup, shift state, session, IDs, a shared phone's secret | only by code running as the app or by the device's owner | serialized-state | none — `D-CREDENTIALS-IN-APP-STORAGE` | *(maintainer, 2026-12)* |
| map style at run time | style JSON, sprites, glyphs, tiles | no: the style host is trusted | collaborator-implementation | trusted | *(documented, `docs/car-screen.md`, "The map")* |
| release: dependencies | packages from pub.dev and two git dependencies pinned to a commit | no: trusted collaborators | collaborator-implementation | trusted (§1.9) | the pin *(documented, `pubspec.yaml` comment on `maplibre_ivi_vehicle`: "both pinned to the same commit")*; the trust *(maintainer, 2026-12)* |
| release: source | the commit on `main` the maintainer builds | push to `main`: no (trusted) | data | trusted (`D-MAIN-IS-RELEASE`) | *(documented, README "Release (Android)", **Version**)* |
| release: pull requests from forks | the fork's code | yes, in the check only: read-only token, no secrets | data | none — nothing built from a pull request reaches Play | *(documented, `.github/workflows/check.yml` header: "No secrets; read-only token.")* |

### Size, shape and rate

- The setup code's operator name is cut to 100 characters; a bus phone's
  vehicle name to 60; device IDs are 1–64 characters of `[A-Za-z0-9._-]`,
  and with the engine address at least 16 *(documented, README "Phone setup
  QR code", "Code for a phone that stays in one bus";
  `lib/src/config/tracking_config.dart` `minEngineDeviceIdLength`)*.
- A vehicle token is at most 512 visible ASCII characters *(documented,
  `lib/src/config/tracking_config.dart` `maxVehicleTokenLength`)*.
- Event uploads time out after 20 seconds and back off up to 5 minutes;
  trip reads after 8 seconds *(documented, `lib/src/events/event_uploader.dart`
  `Backoff`; `lib/src/road/road_api.dart:123`)*.
- The shift watch asks every 5 minutes while the app is not in front
  *(documented, `lib/src/tracking/shift_watch.dart` header)*.
- Rate limits on sign-in codes, the Data API and positions are the
  server's (server model).

### Contract-dimension matrix

One row per required dimension for every in-scope family, plus two
project-specific dimensions: `x-credential-at-rest` (a credential the app
keeps on the device: the session, a tracking ID, a vehicle token) and
`x-configured-endpoint` (a URL from a QR code, the settings or the build
that decides where sign-in, positions and the access token go). A
`disclaimed` row routes to a §1.12 ID; a `claimed` row to a §1.11 ID.

| Component | Dimension | Status | Conditions / boundary | Routes to | Provenance |
| --- | --- | --- | --- | --- | --- |
| staff-sign-in | numeric domain | N/A — an email address and a code, or a card and digits | — | — | *(documented, `lib/src/shift/sign_in_screen.dart` header)* |
| staff-sign-in | failure atomicity | claimed | leaving "sign in first" before an operator is chosen signs out again | §1.11 `P-SESSION-OWN-RIGHTS` | *(documented, `lib/src/setup/account_sign_in_screen.dart` header: "Leaving without one signs out")* |
| staff-sign-in | recursive/cyclic topology | N/A — flat form fields | — | — | *(maintainer, 2026-12)* |
| staff-sign-in | callback execution | claimed | the captcha web view runs Cloudflare's script and loads nothing else | §1.11 `P-CAPTCHA-VIEW-CONFINED` | *(documented, `lib/src/ui/captcha_view.dart` comment)* |
| staff-sign-in | serialization/reconstruction | N/A — Supabase Auth's own session format | — | — | *(documented, `lib/src/app_home.dart` comment on `_ForgetStoredSession`)* |
| staff-sign-in | reference lifecycle | claimed | a shelf phone signs out at the end of each shift (up to 15 minutes later while photos are sent) and when none starts within 15 minutes after the sign-in; "set up again" signs out and forgets the operator | §1.11 `P-SHELF-PHONE-SIGNS-OUT` | *(documented, README "First start: sign in first", **Set up again**)* |
| staff-sign-in | concurrency/reentrancy | N/A — one sign-in at a time | — | — | *(maintainer, 2026-12)* |
| staff-sign-in | resource complexity | N/A — limits are Supabase Auth's | — | — | *(documented, server model §1.7)* |
| staff-sign-in | x-credential-at-rest | disclaimed | the session stays in app storage on a personal phone | §1.12 `D-CREDENTIALS-IN-APP-STORAGE` | *(maintainer, 2026-12)* |
| shift-app | numeric domain | disclaimed | readings, kilometres and litres are checked in the form for the person; the server decides | §1.12 `D-CLIENT-CHECKS-ADVISORY` | *(maintainer, 2026-12)* |
| shift-app | failure atomicity | claimed | a shift start, takeover or end is one server call, also a start made without signal, which waits on the phone and is sent with the ID made there, so it counts once; a blocking check stops the start until the office confirms, without signal on that phone for 24 hours (a help only, `D-CLIENT-CHECKS-ADVISORY`) | §1.11 `P-SESSION-OWN-RIGHTS` | *(documented, README "Shifts", **Check-in**)* |
| shift-app | recursive/cyclic topology | N/A — flat rows from the server | — | — | *(maintainer, 2026-12)* |
| shift-app | callback execution | N/A — no code from the server or the map style is run | — | — | *(maintainer, 2026-12)* |
| shift-app | serialization/reconstruction | claimed | JSON from Supabase and the Engine is parsed as data and shown as text | §1.11 `P-SESSION-OWN-RIGHTS` | *(documented, `lib/src/road/road_api.dart` header)* |
| shift-app | reference lifecycle | claimed | a shift the server ended stops tracking when the app is in front or within 5 minutes in the background | §1.11 `P-POSITIONS-ONLY-IN-SHIFT` | *(documented, `lib/src/tracking/shift_watch.dart` header)* |
| shift-app | concurrency/reentrancy | claimed | takeovers ask first; the server settles them; a start sent later takes nothing over | §1.11 `P-SESSION-OWN-RIGHTS` | *(documented, README "Shifts", **Check-in**)* |
| shift-app | resource complexity | claimed | token refreshes wait for each other and back off up to 15 minutes | §1.11 `P-TOKEN-IN-HEADER-ONLY` | *(documented, `lib/src/check/system_check_api.dart` comment on refreshes)* |
| shift-app | x-configured-endpoint | claimed | the access token goes to the Engine origin taken from the setup's positions URL, in a build with a service only when it is the service's engine; without a service the confirmed setup is trusted (§1.12 `D-SETUP-IS-TRUSTED-CONFIG`) | §1.11 `P-SETUP-FOR-BUILD-SERVICE` | *(documented, `lib/src/check/system_check.dart` comment: "The engine that may get the signed-in person's access token")* |
| phone-setup | numeric domain | claimed | names cut, versions checked (`v` above 1 asks for an update), IDs 16–64 characters | §1.11 `P-NO-SECRET-KEY-ON-PHONE` | *(documented, README "Phone setup QR code")* |
| phone-setup | failure atomicity | claimed | a code that fails any check sets nothing | §1.11 `P-NO-SECRET-KEY-ON-PHONE` | *(documented, `lib/src/setup/setup_payload.dart` `SetupPayload.validated`)* |
| phone-setup | recursive/cyclic topology | N/A — flat JSON | — | — | *(documented, README "Phone setup QR code": "Unknown keys are ignored.")* |
| phone-setup | callback execution | N/A — a code is parsed, never run | — | — | *(documented, `lib/src/setup/qr_scan_screen.dart` header)* |
| phone-setup | serialization/reconstruction | claimed | JSON with fixed keys; other QR codes are ignored | §1.11 `P-NO-SECRET-KEY-ON-PHONE` | *(documented, README "Phone setup QR code")* |
| phone-setup | reference lifecycle | claimed | "set up again" forgets the operator and stops tracking; names from a code are not kept | §1.11 `P-SHELF-PHONE-SIGNS-OUT` | *(documented, README "First start: sign in first")* |
| phone-setup | concurrency/reentrancy | N/A — one setup at a time | — | — | *(maintainer, 2026-12)* |
| phone-setup | resource complexity | N/A — one QR code | — | — | *(documented, `lib/src/setup/qr_scan_screen.dart` header)* |
| phone-setup | x-configured-endpoint | claimed | in a build with a service, a code for another project or engine is refused before anything is saved; without a service, the code's URLs are trusted configuration and the setup code's hosts are shown before use (§1.12 `D-SETUP-IS-TRUSTED-CONFIG`) | §1.11 `P-SETUP-FOR-BUILD-SERVICE` | *(documented, README "Phone setup QR code")*; without a service *(maintainer, 2026-12)* |
| position-sending | numeric domain | N/A — fixes from the platform; the Engine checks ranges | — | — | *(documented, server model §1.7, `/v1/positions`)* |
| position-sending | failure atomicity | disclaimed | unsent positions wait in the SDK's buffer on the phone and are sent later | §1.12 `D-POSITIONS-BUFFERED` | *(documented, README "Positions")* |
| position-sending | recursive/cyclic topology | N/A | — | — | *(documented, README "Positions")* |
| position-sending | callback execution | N/A — the SDK runs in the app's process; no code from the network | — | — | *(documented, README "What runs in the background")* |
| position-sending | serialization/reconstruction | claimed | the ID travels in the form body, not in the URL | §1.11 `P-DEVICE-ID-RANDOM` | *(documented, README "Positions", **No token**)* |
| position-sending | reference lifecycle | claimed | positions only during a shift, only by the driver's phone | §1.11 `P-POSITIONS-ONLY-IN-SHIFT` | *(documented, README "Shifts")* |
| position-sending | concurrency/reentrancy | N/A — one owner of the event queue | — | — | *(documented, `lib/src/events/jsonl_queue.dart` header: "Only one isolate (the background service) may own the queue file.")* |
| position-sending | resource complexity | N/A — the SDK's interval and stop detection | — | — | *(documented, `lib/src/tracking/traccar_config.dart` comment)* |
| position-sending | x-credential-at-rest | disclaimed | the tracking ID is in app storage and is the phone's credential | §1.12 `D-DEVICE-ID-IS-CREDENTIAL` | *(documented, README "Positions", **No token**)* |
| bus-screen | numeric domain | claimed | the code is 12 letters and digits; anything else is not sent | §1.11 `P-BUS-SCREEN-BUILD-SERVICE-ONLY` | *(documented, `lib/src/shift/bus_screen_api.dart` `normalizeBusScreenCode`)* |
| bus-screen | failure atomicity | claimed | a refused code (`400`) sets nothing; after the function took a code, any later failure needs a new code | §1.11 `P-BUS-SCREEN-BUILD-SERVICE-ONLY` | *(documented, `lib/src/app_home.dart` comment: "The code is used up now: anything failing from here needs a")* |
| bus-screen | recursive/cyclic topology | N/A — flat JSON | — | — | *(documented, `lib/src/shift/bus_screen_api.dart` `BusScreenSignIn`)* |
| bus-screen | callback execution | N/A | — | — | *(maintainer, 2026-12)* |
| bus-screen | serialization/reconstruction | claimed | the function's answer is parsed for the refresh token, device ID, vehicle and operator, else refused | §1.11 `P-BUS-SCREEN-BUILD-SERVICE-ONLY` | *(documented, `lib/src/shift/bus_screen_api.dart:465`)* |
| bus-screen | reference lifecycle | disclaimed | the screen stays signed in as its bus until revoked; a person picked stays picked until the shift ends | §1.12 `D-BUS-SCREEN-PICK-NOT-AUTHENTICATED` | *(documented, `lib/src/shift/bus_screen_api.dart` header)* |
| bus-screen | concurrency/reentrancy | N/A — the server takes a code once | — | — | *(documented, server model, buspilot-org/server#275, `P-BUS-SCREEN-CODE`)* |
| bus-screen | resource complexity | N/A — the list is read when the screen comes back, no timer | — | — | *(documented, `lib/src/shift/bus_screen.dart` comment: "no timer")* |
| bus-screen | x-credential-at-rest | disclaimed | the bus account's session and the screen's device ID stay in app storage | §1.12 `D-CREDENTIALS-IN-APP-STORAGE` | *(maintainer, 2026-12)* |
| dedicated-phone | numeric domain | N/A — battery values from Android | — | — | *(documented, `docs/dedicated-phone.md`, section 7)* |
| dedicated-phone | failure atomicity | claimed | the event queue is rewritten through a temporary file, so a crash leaves no half-written queue | §1.11 `P-EVENTS-NO-PERSONAL-DATA` | *(documented, `lib/src/events/jsonl_queue.dart` header)* |
| dedicated-phone | recursive/cyclic topology | N/A | — | — | *(maintainer, 2026-12)* |
| dedicated-phone | callback execution | N/A — the boot receiver only starts the app's own screen | — | — | *(documented, `android/app/src/main/kotlin/org/buspilot/vehicle/device/BootReceiver.kt` header)* |
| dedicated-phone | serialization/reconstruction | claimed | events are queued in their wire format; tag events hold only the tag ID and RSSI | §1.11 `P-EVENTS-NO-PERSONAL-DATA` | *(documented, `lib/src/events/vehicle_event.dart` comment)* |
| dedicated-phone | reference lifecycle | disclaimed | kiosk mode can be left with a long press, without a PIN | §1.12 `D-DEDICATED-PHONE-HOLDER` | *(documented, `docs/dedicated-phone.md`, section 3)* |
| dedicated-phone | concurrency/reentrancy | N/A — one queue owner | — | — | *(documented, `lib/src/events/jsonl_queue.dart` header)* |
| dedicated-phone | resource complexity | N/A — backoff up to 5 minutes | — | — | *(documented, `lib/src/events/event_uploader.dart` `Backoff`)* |
| dedicated-phone | x-credential-at-rest | disclaimed | the vehicle's device ID and token are readable in the settings by anyone with the phone who knows the press and hold; otherwise only the ID's last four characters show | §1.12 `D-DEDICATED-PHONE-HOLDER` | *(maintainer, 2026-12)*; the lock *(documented, `lib/src/config/settings_screen.dart` header: "the ID shows only its end")* |
| car-screen | numeric domain | N/A — values from the car | — | — | *(documented, `docs/car-screen.md`)* |
| car-screen | failure atomicity | disclaimed | when the car writes nothing, nothing is sent | §1.12 `D-CAR-BROKER-TRUSTED` | *(documented, `docs/car-screen.md`, "The bus's position from the car")* |
| car-screen | recursive/cyclic topology | N/A | — | — | *(maintainer, 2026-12)* |
| car-screen | callback execution | N/A — the native map library is loaded from the car's image | — | — | *(documented, `docs/car-screen.md`, "The map")* |
| car-screen | serialization/reconstruction | claimed | positions are sent as the OsmAnd form body with the shift's device ID | §1.11 `P-DEVICE-ID-RANDOM` | *(documented, `docs/car-screen.md`: "OsmAnd to `/v1/positions` with the shift's device ID")* |
| car-screen | reference lifecycle | claimed | the route handed to the driver's screen is cleared when the trip or the shift ends | §1.11 `P-POSITIONS-ONLY-IN-SHIFT` | *(documented, `docs/car-screen.md`, "The trip on the driver's screen")* |
| car-screen | concurrency/reentrancy | N/A — one sender per shift | — | — | *(maintainer, 2026-12)* |
| car-screen | resource complexity | N/A — one send every 10 seconds; unsent positions are dropped | — | — | *(documented, `docs/car-screen.md`: "Positions that cannot be sent (offline) are not kept: the next one is newer.")* |
| release | numeric domain | N/A | — | — | *(documented, README "Release (Android)")* |
| release | failure atomicity | claimed | the build script fails unless the bundle is signed with the upload key; the upload script checks it again | §1.11 `P-RELEASE-UPLOAD-KEY` | *(documented, README "Release (Android)", **Upload**)* |
| release | recursive/cyclic topology | N/A | — | — | *(documented, README "Release (Android)")* |
| release | callback execution | disclaimed | whatever is on `main` when the maintainer builds goes into the bundle; dependencies' build code runs on the maintainer's machine | §1.12 `D-MAIN-IS-RELEASE` | *(maintainer, 2026-12)* |
| release | serialization/reconstruction | N/A | — | — | *(documented, README "Release (Android)")* |
| release | reference lifecycle | N/A — version codes only grow | — | — | *(documented, README "Release (Android)", **Version**)* |
| release | concurrency/reentrancy | N/A | — | — | *(documented, README "Release (Android)")* |
| release | resource complexity | N/A | — | — | *(documented, README "Release (Android)")* |

## 1.8 Assumptions and guarantees about outputs

| Output channel | Component | Taint | Downstream must not assume | Provenance |
| --- | --- | --- | --- | --- |
| positions to `/v1/positions` | position-sending | the device ID and the fix (time, place, speed, bearing, accuracy) in the form body | that a position came from the bus the ID names (`D-DEVICE-ID-IS-CREDENTIAL`) | *(documented, README "Positions")* |
| requests to Supabase | shift-app | the publishable key, the person's or the bus account's access token, the arguments the person chose | that Crew validated them (`D-CLIENT-CHECKS-ADVISORY`) | *(documented, README "Shifts")* |
| checklist records (the alcohol check among them) | shift-app | what the person at the phone or screen entered, in the name of the signed-in or picked person | that the person named answered (`D-SHARED-PHONE-HOLDER`, `D-BUS-SCREEN-PICK-NOT-AUTHENTICATED`) | *(documented, `lib/src/shift/checklist_screen.dart` header)* |
| requests to the Engine's trip and check routes | shift-app | the access token in the `Authorization` header | that the Engine origin was checked, in a build without a service (`D-SETUP-IS-TRUSTED-CONFIG`); with one it is the service's engine (`P-SETUP-FOR-BUILD-SERVICE`) | *(documented, `lib/src/road/road_api.dart:119`)* |
| vehicle events | dedicated-phone | from a shift phone: the device ID, battery and health values, the driver's access token as a Bearer header; from a dedicated phone also tag IDs with RSSI, with the vehicle token instead | — | *(documented, `lib/src/events/vehicle_event.dart` comment: "never names, MAC")* |
| code for assistants (QR on the driver's phone) | shift-app | the shift's ID and its secret code; whoever sees it and is staff of the operator can join and read the shift's notes until the driver takes someone off | that only the assistant it is shown to can use it | *(documented, README "Code for a phone that stays in one bus")* |
| the route on a car's driver screen | car-screen | the trip's line and stop names | — | *(documented, `docs/car-screen.md`, "The trip on the driver's screen")* |
| the Play bundle | release | signed with the upload key, re-signed by Google | — | *(documented, README "Release (Android)")* |

## 1.9 Assumptions about dependencies

Runtime dependencies (`pubspec.yaml` `dependencies`): `supabase_flutter`,
`traccar_client_sdk`, `flutter_foreground_task`, `shared_preferences`,
`http`, `mobile_scanner`, `qr_flutter`, `webview_flutter`,
`permission_handler`, `maplibre_gl`, `url_launcher`, `package_info_plus`,
`path_provider`, `budoux_dart`, `camera`, `image`, the two local plugins
(`packages/buspilot_ble_scanner`, `packages/buspilot_battery`) and, for the
car screen, `maplibre_ivi_vehicle` and `maplibre_ivi` pinned to a commit
*(documented, `pubspec.yaml`)*. The two git dependencies from the
maplibre-ivi repository, used only on a car screen, are trusted
collaborators like the pub.dev packages *(maintainer, 2026-12)*.

| Dependency | Relied on for | Violation routes to | Provenance |
| --- | --- | --- | --- |
| Traccar Client SDK | sending each position with the given ID to the given URL, buffering and resending | `OUT-OF-MODEL: dependency-contract` | *(documented, README "Positions")* |
| `supabase_flutter` | keeping and refreshing the session, sending the token only to the project URL, signing out | `OUT-OF-MODEL: dependency-contract` | *(documented, `lib/src/app_home.dart` comment on `_ForgetStoredSession`)* |
| Supabase Auth | email codes, captcha checks, its rate limits | `OUT-OF-MODEL: dependency-contract`; the project's settings are in the server model | *(documented, `lib/src/shift/captcha_host.dart` header)* |
| `webview_flutter`, Android System WebView and Cloudflare Turnstile's script | honouring the navigation filter of the captcha view; what Turnstile's script loads and posts | `OUT-OF-MODEL: dependency-contract` | *(documented, `lib/src/ui/captcha_view.dart` comment)* |
| `flutter_foreground_task` | running the background service and restarting it after a reboot | `OUT-OF-MODEL: dependency-contract` | *(documented, README "What runs in the background")* |
| `shared_preferences` and Android | keeping app storage private to the app | `OUT-OF-MODEL: dependency-contract` | *(documented, `lib/src/config/config_store.dart` header)* |
| `mobile_scanner` | reading a QR code on the phone, without network | `OUT-OF-MODEL: dependency-contract` | *(documented, `lib/src/setup/qr_scan_screen.dart` header)* |
| `camera` | taking a photo for a checklist into the app's cache, from where the app deletes it | `OUT-OF-MODEL: dependency-contract` | *(documented, `lib/src/shift/checklist_camera.dart`)* |
| `image` | reading the photo and writing it anew; that no metadata is left is the app's own promise, with a test | `OUT-OF-MODEL: dependency-contract` | *(documented, `lib/src/shift/checklist_photo.dart`)* |
| maplibre-ivi (`maplibre_ivi_vehicle`, `maplibre_ivi`) | reading the car's signals and drawing the map on a car screen | `OUT-OF-MODEL: dependency-contract` | *(documented, `docs/car-screen.md`)* |
| Google Play and Play App Signing | delivering the bundle the maintainer uploaded, signed with the app signing key | `OUT-OF-MODEL: dependency-contract` | *(documented, README "Release (Android)")* |
| pub.dev and GitHub | serving the packages `pubspec.lock` names | `OUT-OF-MODEL: dependency-contract` | *(documented, `pubspec.lock`)* |

Routing rule: a dependency that fails its own documented contract, while
Crew uses it as documented, is `OUT-OF-MODEL: dependency-contract` and goes
upstream. Crew misusing a dependency (a token put in a URL, a web view that
loads any page) is in model. Dependabot keeps the Dart packages and the
workflow actions current *(documented, `.github/dependabot.yml` header)*;
Dependabot security updates, secret scanning with push protection and code
scanning's default setup are on, read from GitHub on 2026-12-16, and the
maintainer's GitHub and Google accounts use two-factor sign-in
*(maintainer, 2026-12)*.

## 1.10 Adversary model

The deployment context is the one hosted Buspilot service: Play builds of
Crew on staff phones, bus phones and bus screens, talking to one Supabase
project shared by every operator *(documented, README "First start: sign in
first": "these are the same for every operator of one service")*.

| Actor | In scope? | Capabilities held | Capabilities excluded | Goals | Provenance |
| --- | --- | --- | --- | --- | --- |
| **Staff of another operator** (the co-tenant) | yes | a valid staff session; any request Crew can send, changed at will on their own phone | a role at the target operator; another phone's tracking ID | read or change another operator's shifts, vehicles or checks through Crew | *(documented, server model §1.10)* |
| **Person at a shared phone or bus screen** (a colleague, anyone in the bus) | yes | the session that is on the phone, or any name on today's crew of a bus screen | the mailbox of the person signed in; another bus | answer a check (the alcohol check) or start or end a shift in someone else's name | *(documented, `lib/src/shift/bus_screen_api.dart` header)*; shared phones *(maintainer, 2026-12)* |
| **Person with a dedicated phone** (anyone in the bus) | yes | leave kiosk mode with a long press; open the settings; read the device ID after a press and hold and a confirmation | a staff session | send positions for the bus from elsewhere; stop the phone sending | *(documented, `docs/dedicated-phone.md`: "This is not protected by a PIN yet, so anyone in the bus who knows it can do it.")* |
| **Person who replaces or shows a QR code** (a forged setup code pinned in the depot, a forged bus phone code) | yes | a code with URLs of their choice in front of the camera at setup | the real operator's Supabase key; a staff mailbox | receive positions, the device ID and the access token on their own host; have a phone sign in to another project | *(maintainer, 2026-12)* |
| **Holder of a device ID** (from a phone, a QR code, the settings) | yes | send positions for that vehicle while it may send | another vehicle's ID | fake a bus's position (server `D-POSITION-ID-IS-CREDENTIAL`) | *(documented, README "Positions", **No token**)* |
| **Person who sees a bus screen code** | yes | redeem it once within 30 minutes | used or expired codes | take over the bus screen (server `P-BUS-SCREEN-CODE`) | *(documented, `lib/src/l10n/app_en.arb` `busScreenSetupBody`: "The code works once, for 30 minutes.")* |
| **Person who sees a shared phone's setup code** | yes | register another phone with its one-time code within 30 minutes | a used or expired code; a staff card and its PIN | make their own phone a shared phone of the operator, which opens nothing by itself (server) | *(documented, README "Registered shared phones")* |
| **Person who finds or copies a staff card** | yes | scan it on a registered shared phone of the operator; try PINs | the PIN; the driver's mailbox | sign in as the driver (the server counts the tries and locks the card) | *(documented, `lib/src/shift/staff_card.dart` header)* |
| **Thief of a phone** | no — theft and loss are out of layer (§1.3); §1.12 says what the phone still holds | everything on the phone | — | — | *(maintainer, 2026-12)* |
| **Network attacker between the phone and Supabase or the Engine** | no, for release builds — HTTPS with the platform's trust store; a debug build's `http` is dev-only | read and change plain-HTTP traffic | breaking TLS; a certificate the phone trusts | read positions, codes or tokens | *(documented, `android/app/src/debug/AndroidManifest.xml` comment)*; no pinning *(maintainer, 2026-12)* |
| **Another app on the same phone** | no — Android keeps app storage private; the exported receivers act only on system actions, and the car's service (Android Auto) answers only the car apps the Car App Library knows | send intents to exported components | read app storage; hold a device-admin role | start or stop tracking; read the session | *(maintainer, 2026-12)* |
| **Whatever writes to the car's KUKSA Databroker** | no — the car is trusted: the broker is on the car and unauthenticated, and whatever can write to it already controls the car's screens | write any signal | — | fake the bus's position | *(maintainer, 2026-12)* |
| **Holder of a staff member's mailbox** | no — owns that account's sign-in (Office `D-SINGLE-FACTOR-SIGN-IN`) | receive the sign-in codes | — | — | *(documented, Office model §1.12)* |
| **Contributor without write access** (a pull request from a fork) | no — the fork's code runs only in the read-only check; nothing built from it reaches Play | open a pull request; run code in the check | merging; the upload key; the Play Console | run code in a release | *(documented, `.github/workflows/check.yml` header)* |
| **Operator of the deployment: merge rights on `main`, the upload key, the Play Console and its publishing service account, the Supabase project** | no — has already won | everything | — | — | *(documented, README "Release (Android)")* |
| **Google, Supabase, Cloudflare, the Traccar Client SDK, the map hosts** | no — trusted platforms | — | — | — | *(documented, README "Positions", "Build config")* |

## 1.11 Security properties the project provides

Each property states its conditions, violation symptom, tier, provenance and
what voids it. The tier says whether a violation is a vulnerability
(security-critical) or a bug (correctness-only). Symptoms outside the
plugin's closed set use an `x-` value.

- **`P-SESSION-OWN-RIGHTS`** — every request Crew sends to Supabase carries only the publishable key and the signed-in person's own session (on a bus screen, the bus account's), so Crew can never read or change more than the server allows that user; Crew holds no secret or service-role key and never creates accounts; shift starts, takeovers, checks and ends are single server calls. Symptom: `integrity-bypass`, `info-leak`. Tier: security-critical. *(documented, `lib/src/shift/sign_in_screen.dart` header: "nobody can sign up here"; README "First start: sign in first": "allowed by row-level security")*. Voided by: nothing a user can switch: a secret key in a setup code or in `config/service.json` is refused by the same parser (`lib/src/setup/setup_payload.dart` `validateSupabaseKey`, `P-NO-SECRET-KEY-ON-PHONE`). Search: `grep -rn "service_role\|sb_secret" lib` — only the refusal and its comment in `lib/src/setup/setup_payload.dart`.
- **`P-NO-SECRET-KEY-ON-PHONE`** — the app refuses a setup code, a typed setup or a build service whose key is a secret key (`sb_secret_…`) or a JWT whose role is not `anon`, and in release builds any URL that is not `https`, so it never stores a key that would give the phone full database access. Symptom: `info-leak`. Tier: security-critical. *(documented, `lib/src/setup/setup_payload.dart` comment: "so the app never stores one, even if a wrong code was printed")*. Voided by: a debug build, which accepts `http` (§1.6). Search: `grep -n "secretKey" lib/src/setup/setup_payload.dart` — the enum value and the two checks.
- **`P-TOKEN-IN-HEADER-ONLY`** — the person's access token leaves the phone only in the `Authorization` header, to the Supabase project of the setup and to the Engine origin taken from the setup's positions URL (in a build with a service, only the service's engine, `P-SETUP-FOR-BUILD-SERVICE`), never in a URL, a QR code or a log. Symptom: `info-leak`. Tier: security-critical. *(documented, server model `R-CLIENT-TOKENS`; `lib/src/road/road_api.dart:119`; `lib/src/check/system_check_api.dart:59`)*. Voided by: in a build without a service, a setup whose positions URL names another host (`D-SETUP-IS-TRUSTED-CONFIG`). Search: `grep -rni "authorization" lib` — the trip reads, the system check, the vehicle event upload (a shift phone's background service asks the app for the token for each request, `lib/src/events/shift_event_sender.dart`, and neither stores nor logs it) and the PIN change (`lib/src/shift/staff_card.dart`: to the setup's `card-sign-in` function, so that the server keeps this session when it ends the card's others).
- **`P-SETUP-FOR-BUILD-SERVICE`** — in a build with a service (`config/service.json`, the Play build), the app takes a setup code, the same values typed by hand or a bus phone code only when its Supabase URL and positions URL have the same origin (scheme, host and port) as the service's; any other code is refused with a plain message before anything is saved. The person's access token goes to an Engine only when its origin is the service's engine: a setup that names another one gets no Engine call, and a setup for another service stored before this check is not started (the phone asks for a code again). Symptom: `info-leak`. Tier: security-critical. *(documented, `lib/src/setup/service_config.dart` comment: "must be for that service, its project and its engine"; `lib/src/check/system_check.dart:516`)*. The settings screen applies the same rule to a changed position address and a changed engine address (where the vehicle token goes), so it cannot send positions, the ID or the vehicle token to another host either (buspilot-org/vehicle-app#169) *(documented, `lib/src/config/settings_screen.dart` header: "a changed address must be that service's engine")*. Voided by: a build without a service (self-hosted, `D-SETUP-IS-TRUSTED-CONFIG`); an address stored before that check, which the settings keep unchanged on save so the other settings can still be saved. Search: `grep -rn "trustedEngineBase\|checkSetupForService\|checkPositionsForService\|_otherService" lib` — the engine guard at `lib/src/check/system_check.dart:516`, used by the trip reads and the system check, the code checks in the setup screens, and the address check in the settings screen.
- **`P-DEVICE-ID-RANDOM`** — a phone's tracking ID, and a dedicated phone's new ID, is `bpv-` and 128 bits from a secure random source, never derived from the IMEI, the Android ID or another hardware identifier; it is sent in the form body, never in the URL; the settings refuse an ID under 16 characters with the engine address. Symptom: `integrity-bypass`. Tier: security-critical. *(documented, `lib/src/config/tracking_config.dart` header: "never derived from IMEI"; README "Positions", **No token**)*. Voided by: an ID typed by hand in the settings. Search: `grep -n "Random.secure" lib/src/config/tracking_config.dart` — at `lib/src/config/tracking_config.dart:424`.
- **`P-POSITIONS-ONLY-IN-SHIFT`** — on a shift phone positions are taken only during a shift and only by the driver's phone (an assistant's phone never sends); a shift started without signal counts from the driver's start, and its positions stay on the phone until the server has the shift, and with the app closed the phone stops recording 20 hours after that start (the 5 minutes below count once the server has the shift); a shift that the server ended stops tracking when the app comes to the front and, in the background, within 5 minutes; on a car screen the route handed to the driver's screen is cleared when the shift ends. Symptom: `x-tracking-outside-shift`. Tier: security-critical. *(documented, README "Shifts": "Positions are sent only during a shift, and only by the driver's phone."; `lib/src/tracking/shift_watch.dart` header)*. Voided by: a dedicated phone, which sends whenever tracking is on (by design, `docs/dedicated-phone.md`).
- **`P-SHELF-PHONE-SIGNS-OUT`** — a phone set up as `shelf` signs out at the end of each shift and when no shift starts within 15 minutes after the sign-in (30 while the checks before a drive are open), and a bus screen forgets the person picked at the end of each shift; "set up again" signs out, stops tracking and forgets the operator and a shared phone's secret. Symptom: `x-session-left-behind`. Tier: security-critical. *(documented, README "Shifts", **Sign-in**; README "Staff card sign-in"; README "First start: sign in first", **Set up again**; `lib/src/shift/bus_screen_api.dart` header)*. Conditions: the sign-out runs when the app sees the shift end, or the 15 minutes over: when the app rests in the background or is closed, as soon as it is opened again; a session that the server ended is noticed then too, or when the 15 minutes are over; while a shift end waits to be sent, the phone stays signed in until it is sent; while photos of a check are still being sent, for at most 15 minutes after the end (or after a late end has gone out), and the next person who starts or joins signs that session out first. Voided by: a shared phone set up as `personal` (`R-SHARED-PHONE-AS-SHELF`), where `lib/src/setup/setup_payload.dart` reads `phone`.
- **`P-SHARED-PHONE-SECRET`** — the one-time code in a shared phone's setup code goes once, on the person's confirmation, to the `register-shared-phone` function of the setup's own service (in a build with a service only the build's, `P-SETUP-FOR-BUILD-SERVICE`) and is never stored, shown or logged; the secret that comes back stays in app storage, is never shown or logged, goes to no other service, and is deleted by "set up again", by changing the phone to personal and by any new setup. A phone set up as shared without it only has the sign-in by email. Symptom: `info-leak`. Tier: security-critical. *(documented, `lib/src/setup/shared_phone.dart` header; README "Registered shared phones")*. Conditions: deleting it on the phone does not unregister the phone; the office removes it in Office. Voided by: nothing a user can switch. Search: `grep -rn "phoneSecret\|phoneCode" lib`.
- **`P-CARD-IN-MEMORY-ONLY`** — the content of a staff card, the PIN and the start code are only in memory, never stored, shown or logged; they go, with the phone's secret, only to the `card-sign-in` function of the setup's own service, and are forgotten after the sign-in or the PIN change, on "Cancel" and 2 minutes after the scan or the last key press, also without signal or with the app in the background. A PIN is tried again by itself only when nothing was sent, so that one entry never counts as two tries; a PIN change whose answer got lost is not sent again. Symptom: `info-leak`. Tier: security-critical. *(documented, `lib/src/shift/staff_card.dart` header; `lib/src/shift/staff_card_sign_in.dart` header; `lib/src/shift/staff_card_pin_change.dart` comments; README "Staff card sign-in")*. Conditions: "forgotten" means that the app drops them; Dart does not overwrite memory. Voided by: nothing a user can switch. Search: `grep -rn "cardSecret\|startCode\|newPin" lib/src/shift`.
- **`P-CAPTCHA-VIEW-CONFINED`** — the captcha web view refuses every navigation other than the app's own captcha page, `about:` and `data:` URLs and Cloudflare's challenge host; the scripts and frames that Cloudflare's script loads are Cloudflare's (§1.9); a message on the `Captcha` channel other than a token or `interactive` fails the captcha. Symptom: `x-script-injection`. Tier: security-critical. *(documented, `lib/src/ui/captcha_view.dart` comment: "Only the captcha page and Cloudflare's challenge frames load here;")*. Voided by: nothing a user can switch. Search: `grep -n "challenges.cloudflare.com" lib/src/ui/captcha_view.dart` — the filter at `lib/src/ui/captcha_view.dart:109` and the script tag it loads.
- **`P-BUS-SCREEN-BUILD-SERVICE-ONLY`** — a bus screen code is sent only to the `bus-screen-sign-in` function of the build's own service, never to a URL from a QR code; the screen keeps the bus account's session and the device ID the function returned, and a person who taps a name holds nothing. Symptom: `info-leak`. Tier: security-critical. *(documented, `lib/src/shift/bus_screen_api.dart` header; `lib/src/app_home.dart` `_connectBusScreen`)*. Voided by: nothing a user can switch.
- **`P-EVENTS-NO-PERSONAL-DATA`** — vehicle events carry the phone's device ID, tag IDs with RSSI (pseudonymous IDs of tags that passengers carry) and battery and health values, never names, MAC addresses or positions; a shift phone sends only battery and health values, only from the phone that tracks the shift, never tags, also none left from an earlier use; a bus screen sends none. Symptom: `info-leak`. Tier: security-critical. *(documented, `lib/src/events/vehicle_event.dart` comment: "never names, MAC"; README "What runs in the background"; `test/events/shift_event_sender_test.dart`)*. Voided by: nothing a user can switch. Search: `grep -n "only: shiftPhone" lib/src/tracking/companion_task_handler.dart` — the uploader of a shift phone takes `device_health` only.
- **`P-NO-BACKUP`** — nothing the app stores (the session with its refresh token, the tracking ID, a shared phone's secret, a vehicle's device ID and token, the setup, the SDK's position buffer, the event queue) goes into Android's cloud backup or to another phone in a device transfer through Android's backup service, since buspilot-org/vehicle-app#162: `android:allowBackup` is off, and the data extraction rules exclude every storage domain for both, so a restored or transferred phone starts signed out and not set up. Symptom: `info-leak`. Tier: security-critical. *(documented, `android/app/src/main/AndroidManifest.xml` comment: "No backups and no device transfer")*. Voided by: nothing a user can switch; a transfer tool that copies app data by other means (a rooted phone, a vendor tool with system rights) and reading the storage on the phone itself is §1.12 `D-CREDENTIALS-IN-APP-STORAGE`. Search: `grep -n "allowBackup\|dataExtractionRules" android/app/src/main/AndroidManifest.xml` — the attributes on `<application>`.
- **`P-RELEASE-UPLOAD-KEY`** — the release script reads the upload key's secret from outside the repository at build time, fails unless the bundle is signed with the upload key, and the upload script checks the signature again, so another app's bundle cannot be sent to this app. Symptom: `integrity-bypass`. Tier: correctness-only. *(documented, README "Release (Android)", **Upload**: "The script checks the upload-key signature again")*. Voided by: an upload made by hand in the Play Console, which skips the signer check at `tool/play_upload.sh:95`.
- **`P-UPDATE-NEVER-MID-SHIFT`** — the minimum-build screen never shows during a running shift, and a failed read of the policy never blocks the start. Symptom: `x-tracking-interrupted`. Tier: correctness-only. *(documented, README "Minimum supported build": "never blocks")*. Voided by: nothing a user can switch.

### Worked routing examples

Exported from the synthesized backtest and de-identified. Every closing row
carries its status; `VALID` takes none.

| Reported | Sink | Attacker needs | Symptom | Routes to | Licensed by |
| --- | --- | --- | --- | --- | --- |
| A setup code with an `sb_secret_` key is accepted and stored | setup code parser | a printed code | `info-leak` | `VALID` | `P-NO-SECRET-KEY-ON-PHONE` |
| The Supabase key in the build config is public | the built app | nothing | `info-leak` | `KNOWN-NON-FINDING` **(closed)** | `KNF-PUBLISHABLE-KEY` |
| Anyone at a bus screen can answer the alcohol check in a driver's name | bus screen | access to the screen | `integrity-bypass` | `BY-DESIGN: property-disclaimed` **(closed)** | `D-BUS-SCREEN-PICK-NOT-AUTHENTICATED`, a stated limit (`lib/src/shift/bus_screen_api.dart`) |
| A forged setup code (the real project, another positions host) sends the access token to that host in the Play build | setup code, Engine reads | a code in front of the camera | `info-leak` | `VALID` | `P-SETUP-FOR-BUILD-SERVICE`; the same code in a self-hosted build without a service routes to `BY-DESIGN: property-disclaimed` **(closed)**, `D-SETUP-IS-TRUSTED-CONFIG` |

## 1.12 Security properties the project does *not* provide

Each disclaimer names its boundary, its tier (the worst impact of a report it
would close) and the basis it rests on: a stated limit, or the absence of a
statement. A disclaimer on absence never closes a security-critical report.

| ID | The project does not provide | Conditions / boundary | Tier | False friend? | Provenance |
| --- | --- | --- | --- | --- | --- |
| `D-CLIENT-CHECKS-ADVISORY` | access control or validation in the app: which buttons a person sees, which vehicles are offered and the form checks help the person; the server decides | `shift-app`, `staff-sign-in`; server `P-TENANT-RLS`. Basis: stated, by maintainer ruling 2026-12 | security-critical | yes: a hidden button looks like a refused action | *(maintainer, 2026-12)* |
| `D-SETUP-IS-TRUSTED-CONFIG` | a check of where a setup sends things in a build without a service (self-hosted): there the setup code, the bus phone code and the settings name the Supabase project, the positions URL and with it the Engine origin that gets the access token; the app checks their form (HTTPS, a host, a publishable key); it shows the hosts of the operator's setup code, scanned or typed, before it is used, while a bus phone code is taken in one step and the settings show none. In a build without a service the settings can also change where positions go and, through the engine URL, where the vehicle token goes; in a build with a service only to the service's engine (buspilot-org/vehicle-app#169). In no build can they change where the person's access token goes | `phone-setup`, `position-sending`, `shift-app`; a build with a service checks codes against it (`P-SETUP-FOR-BUILD-SERVICE`), and a phone set up by "sign in first" or as a bus screen uses the build's service. Basis: stated, by maintainer ruling 2026-12; narrowed to builds without a service by buspilot-org/vehicle-app#161 | security-critical | yes: a code from the depot wall looks like it came from the office | *(maintainer, 2026-12)*; the narrowing *(documented, README "Phone setup QR code")* |
| `D-DEVICE-ID-IS-CREDENTIAL` | authentication of positions beyond the device ID: whoever reads a phone's tracking ID, a bus phone's ID or a bus screen's ID can send positions for its vehicle while it may send | `position-sending`, `dedicated-phone`, `bus-screen`, `car-screen`; server `D-POSITION-ID-IS-CREDENTIAL`. Basis: stated | security-critical | yes: the ID looks like a name | *(documented, README "Positions", **No token**: "the long random ID is the phone's credential.")* |
| `D-CREDENTIALS-IN-APP-STORAGE` | protection of what the app stores beyond Android's app sandbox: the session with its refresh token, the tracking ID, a shared phone's secret, a vehicle token, the setup and the checks, notes and photos that wait to be sent are kept unencrypted in app storage on the phone | `staff-sign-in`, `position-sending`, `bus-screen`, `dedicated-phone`. Basis: stated, by maintainer ruling 2026-12. Backups and device transfer are no longer part of this limit: since buspilot-org/vehicle-app#162 nothing goes into them (`P-NO-BACKUP`) | security-critical | no | *(maintainer, 2026-12)* |
| `D-DEDICATED-PHONE-HOLDER` | protection of a phone's settings from whoever holds it: on a dedicated phone kiosk mode can be left with a long press and no PIN, and the settings (open in kiosk mode too) show and change the address, the device ID and the vehicle token after a press and hold and a confirmation, with no PIN; a shift phone's settings, also when signed out, do the same for its tracking ID | `dedicated-phone`, `position-sending`; whoever holds the phone and knows the step holds the bus's credential (a shift phone's ID works only while its shift is open). Since buspilot-org/vehicle-app#163 the settings show the ID only by its last four characters and the token hidden, and change none of the addresses, the ID or the token, until that step: this keeps them from a passing look, not from someone who knows the step. Basis: stated for kiosk mode, and for the settings by maintainer ruling 2026-12; a PIN for both is a later improvement | security-critical | no | *(documented, `docs/dedicated-phone.md`: "This is not protected by a PIN yet, so anyone in the bus who knows it can do it.")*; the settings *(maintainer, 2026-12)*; the lock *(documented, `lib/src/config/settings_screen.dart` header: "the ID shows only its end")* |
| `D-SHARED-PHONE-HOLDER` | authentication of the person at a phone that is signed in: whoever holds it acts as the person signed in, until the shift ends on a shelf phone (or 15 minutes after the sign-in without one; `P-SHELF-PHONE-SIGNS-OUT` says when the sign-out can come later) and until "sign out" on a personal one; a checklist answer, the alcohol check included, names the signed-in person | `shift-app`, `staff-sign-in`. Basis: stated, by maintainer ruling 2026-12 | security-critical | yes: a record looks signed by the person it names | *(maintainer, 2026-12)* |
| `D-BUS-SCREEN-PICK-NOT-AUTHENTICATED` | authentication of the person on a bus screen: anyone at the screen can tap any name on today's crew and act for them, the alcohol check included; the records name the person picked | `bus-screen`; server `P-BUS-SCREEN-OWN-BUS` limits it to the screen's bus and today's crew. Basis: stated | security-critical | yes | *(documented, `lib/src/shift/bus_screen_api.dart` header; the ruling in buspilot-org/server#269, tap the name with no PIN; server model, buspilot-org/server#275)* |
| `D-CHECK-NOT-VERIFIED` | a check that an answer is true: the alcohol check records what the person enters (the result, the detector reading, who confirmed); the app reads no detector and checks no identity | `shift-app`, `bus-screen`. Basis: stated, by maintainer ruling 2026-12 | security-critical | yes: a record looks like a measured result | *(maintainer, 2026-12)* |
| `D-POSITIONS-BUFFERED` | deletion of unsent positions: the SDK keeps them on the phone while offline, and those of a shift started without signal until the Engine knows the shift, and sends them later, also after the shift has ended on the server | `position-sending`. Basis: stated | correctness-only | no | *(documented, README "Positions")* |
| `D-NO-CERT-PINNING` | certificate pinning: TLS uses the platform's trust store | all network families. Basis: stated, by maintainer ruling 2026-12 | security-critical | no | *(maintainer, 2026-12)* |
| `D-MAIN-IS-RELEASE` | a gate between `main` and a release other than the maintainer: `main` has no branch protection or ruleset, the check runs on pull requests but no merge waits for it, and the maintainer builds and uploads from their own machine | `release`. Basis: stated, by maintainer ruling 2026-12; the settings read from GitHub on 2026-12-16 | security-critical | no | *(maintainer, 2026-12)* |
| `D-CAR-BROKER-TRUSTED` | a check of the car's positions: whatever writes the position signals to the KUKSA Databroker decides where the bus is; the broker is on the car and unauthenticated, and whatever can write to it already controls the car's screens | `car-screen`. Basis: stated, by maintainer ruling 2026-12 | security-critical | no | *(maintainer, 2026-12)* |
| `D-REVIEW-ENTRY-VISIBLE` | hiding the app review entry: the Play build shows it to every driver; only the review account can sign in through it | `staff-sign-in`; server `P-PASSWORD-SIGNIN-REVIEW-ONLY`. Basis: stated | correctness-only | no | *(documented, README "Sign-in for app review": "so every driver can see the link")* |

Well-known attack classes the project leaves to others: denial of service
(Supabase and the Engine), credential stuffing against Supabase Auth (its
limits), Android malware with root or accessibility rights, and everything
that needs a role on the server (the server model).

## 1.13 Downstream responsibilities

What the operator of a deployment (today the Buspilot team) and the bus
operators must do for §1.5–§1.11 to hold.

- **`R-DEVICE-ID-SECRET`** — treat a device ID, a bus phone's code and a
  bus screen's session as the bus's credential; replace the code in Office
  when one leaked *(documented, server model `R-DEVICE-ID-SECRET`)*.
- **`R-SETUP-CODE-FROM-OFFICE`** — set phones up only with a code taken
  from Office (or "sign in first"), and replace a pinned setup code that may
  have been changed; in a build without a service, check the hosts the
  confirmation shows *(maintainer, 2026-12)*.
- **`R-SHARED-PHONE-AS-SHELF`** — set a phone that several drivers share
  as `shelf`, so it signs out after each shift *(documented, README "Phone
  setup QR code")*.
- **`R-SHARED-PHONE-CODE`** — show a shared phone's setup code only to the
  phone it is for, never print or send it; if another phone took it, remove
  that phone in Office and make a new code *(documented, README "Registered
  shared phones"; server README, "Shared phones")*.
- **`R-STAFF-CARD`** — a card and its PIN belong to one driver: do not
  photograph the card or write the PIN on it; when a card is lost, cancel it
  in Office *(documented, README "Staff card sign-in")*.
- **`R-DEDICATED-PHONE-SETUP`** — set dedicated phones up as the guide
  says: no accounts on the phone, the app as device owner, kiosk mode on
  *(documented, `docs/dedicated-phone.md`, sections 1 to 3)*.
- **`R-LOST-DEVICE`** — when a phone or bus screen is lost: end its open
  shift and revoke the bus screen *(documented, server model,
  buspilot-org/server#275, `R-BUS-SCREEN-CODE`)*; replace a bus phone's code
  *(documented, README "Code for a phone that stays in one bus")*; remove a
  shared phone in Office *(documented, README "Registered shared phones")*; remove
  the person's staff role if their phone stays signed in *(maintainer, 2026-12)*.
- **`R-BUILD-CONFIG`** — put only the publishable key and HTTPS URLs of the
  service in `config/service.json` and the review operator's setup code in
  `config/review.json` *(documented, README "Build config")*.
- **`R-RELEASE-KEY`** — keep the upload keystore and its secret outside the
  repository; build from a commit on `main`; ask Google for an upload key
  reset if it leaked *(documented, README "Release (Android)", **Upload key**)*.

## 1.14 Known misuse patterns

- **A shared phone set up as `personal`**: the next driver acts as the
  last one (`R-SHARED-PHONE-AS-SHELF`).
- **Photographing a bus phone's code or a bus screen code** and sending it
  in a chat: whoever holds it sends positions for the bus or takes over its
  screen (`R-DEVICE-ID-SECRET`).
- **Printing or photographing a shared phone's setup code**: whoever scans
  it first registers their phone instead (`R-SHARED-PHONE-CODE`).
- **Scanning a setup code that someone else pinned**: in a build without a
  service, the phone signs in and sends where the code says
  (`D-SETUP-IS-TRUSTED-CONFIG`); the Play build refuses a code for another
  service (`P-SETUP-FOR-BUILD-SERVICE`).
- **A dedicated phone without device owner and without screen pinning**:
  anyone in the bus can leave the app (`R-DEDICATED-PHONE-SETUP`).
- **A debug build on a bus**: it accepts `http` URLs (§1.6).

## 1.15 Known non-findings (recurring false positives)

Every entry is discharged by a claim in this document, matched on the
behaviour of the code, scoped to named components, and carries its own
provenance.

| ID | Components | Symptom / attack class | What gets reported | Conditions for an exact match | Discharged by | Provenance |
| --- | --- | --- | --- | --- | --- | --- |
| `KNF-PUBLISHABLE-KEY` | phone-setup, release | `info-leak` | the Supabase URL and key are in the setup code, the build config or the app | the key is the project's publishable key and the report shows no read or write beyond what the server allows that key | `P-SESSION-OWN-RIGHTS` | *(documented, README "Phone setup QR code": "The code holds no secrets.")* |
| `KNF-WEBVIEW-JAVASCRIPT` | staff-sign-in | `x-script-injection` | a scanner flags `JavaScriptMode.unrestricted` in the captcha view | navigations other than the captcha page, `about:`, `data:` and Cloudflare's challenge host are refused | `P-CAPTCHA-VIEW-CONFINED` | *(documented, `lib/src/ui/captcha_view.dart` comment)* |
| `KNF-DEBUG-SIGNED-RELEASE` | release | `integrity-bypass` | a contributor's release build is signed with the debug key | Play rejects such bundles; the release script refuses them | `P-RELEASE-UPLOAD-KEY` | *(documented, `android/app/build.gradle.kts` comment: "Release signing with the Play upload key")* |

## 1.16 Conditions that would change this model

Revise the model when any of these happens:

- A new credential on the phone: a per-device token for positions, a PIN
  for bus screens, passkeys, encrypted storage.
- A backup or device-transfer rule that lets any of the app's storage out
  again (`P-NO-BACKUP`).
- A change to what a setup code may name: other services a build with a
  service should accept (for example a list the service publishes), or a
  check of the hosts in builds without a service, on the setup screens or
  the settings screen.
- Tag events on the Engine's vehicle event route, tag scanning for the boarding check,
  trips started from the schedule.
- A new platform: an iPhone build, a car screen on Play or in production.
- A change to the release path: branch protection, a release workflow, a
  second uploader, a new track.
- A new outbound integration: analytics, crash reporting, push.
- A change in the server model that moves a check between the server and
  Crew.
- The first release tag (bind the model to it).
- A report that cannot be routed to exactly one §1.17 disposition.

## 1.17 Triage dispositions

| Disposition | Meaning | Licensed by |
| --- | --- | --- |
| `VALID` | Violates a claimed property, via an in-scope adversary and input. | §1.11, §1.7, §1.10 |
| `VALID-HARDENING` | No §1.11 property violated, but the app makes a §1.14 misuse easy enough to harden. Private; maintainer discretion; usually no CVE. | §1.14 |
| `OUT-OF-MODEL: trusted-input` | Requires attacker control of an input marked trusted. | §1.7 |
| `OUT-OF-MODEL: adversary-not-in-scope` | Requires an excluded attacker capability. | §1.10 |
| `OUT-OF-MODEL: unsupported-component` | Lands in out-of-scope code, including the server (triage it against the server model). | §1.3 |
| `OUT-OF-MODEL: non-default-build` | Requires a §1.6 configuration marked dev-only or unsupported. Non-default alone is not enough. | §1.6 |
| `OUT-OF-MODEL: dependency-contract` | Root cause is a dependency failing its own contract; Crew's use is conformant. Forward upstream. | §1.9 |
| `BY-DESIGN: property-disclaimed` | Concerns a property explicitly not provided. | §1.12 |
| `KNOWN-NON-FINDING` | Matches a documented recurring false positive. | §1.15 |
| `MODEL-GAP` | Fits none of the above. | triggers §1.16 |

Precedence (first matching rule wins):

1. An exact §1.15 pattern → `KNOWN-NON-FINDING`.
2. Unsupported component → `OUT-OF-MODEL: unsupported-component`.
3. Unsupported configuration → `OUT-OF-MODEL: non-default-build`.
4. Conformant use of a dependency that violated its own contract →
   `OUT-OF-MODEL: dependency-contract`.
5. Required control of a trusted input → `OUT-OF-MODEL: trusted-input`.
6. Required excluded attacker capability →
   `OUT-OF-MODEL: adversary-not-in-scope`.
7. Explicitly disclaimed property → `BY-DESIGN: property-disclaimed`.
8. Violated claimed property → `VALID`; otherwise an easy-to-prevent §1.14
   misuse may be `VALID-HARDENING`.
9. No unique supported conclusion → `MODEL-GAP`.

Closure constraint, all statuses: a disposition that closes a report against
the reporter (`OUT-OF-MODEL: *`, `BY-DESIGN: *`, `KNOWN-NON-FINDING`) must be
licensed by a **documented** or **maintainer** claim. An **inferred** claim
only escalates, under every policy. Under `strict` (this model, by maintainer ruling 2026-12) an
**assumption** also only escalates. Under `relaxed` an **assumption** may
license a provisional close for `trusted-input`, `adversary-not-in-scope`,
`unsupported-component`, `non-default-build` or a non-security-critical
`property-disclaimed`, never `KNOWN-NON-FINDING`, a security-critical
`property-disclaimed` or `dependency-contract`. A disclaimer that rests on the
absence of a statement never closes a security-critical report. `VALID` and
`MODEL-GAP` fail safe under every policy. An accepted model has zero
**inferred** and zero **assumption** claims.

Every closing disposition carries a status: `closed` (licensed by a
**documented** or **maintainer** claim), `provisional` (a `relaxed`-policy
**assumption** close; cite the `QN`, keep the §1.18 item open (none is open in this revision), re-open on
challenge) or `escalated` (the route is right but its claim cannot close yet;
hand to the maintainer with the intended disposition and the blocking `QN`).
Report both, as `DISPOSITION (status)`. An escalated finding is not a
`MODEL-GAP`.

## 1.18 Open questions for the maintainers

Not applicable — the maintainer answered the three waves (Q1–Q13) on 2026-12-16, accepting every proposed answer; the claims they ratified carry maintainer tags dated 2026-12, the questions and their answers are recorded in `docs/threat-model-pilot-notes.md`, and the questions were retired as the procedure requires.

## 1.19 Machine-readable companions

`threat-model.yaml` (schema `threat-model-sidecar/v2`) and
`threat-model.json` (the plugin's `schema.json`, `spec_version` 1) sit
beside this file at the repository root. Authority order: prose > yaml >
json. The YAML records the SHA-256 of the exact prose bytes it was derived
from; the JSON is a lossy export bound only by commit and date and is never
a triage input. Regenerate both whenever this file changes. The JSON is
completed by hand after export: the plugin's exporter takes the first
paragraph of §1.2 as `description`, cannot read §1.4's tags for
`trust_boundaries`, folds **maintainer** into **documented**, has no
`dependency-contract` disposition, and folds **assumption** claims into
**inferred**; the prose and the YAML carry all ten dispositions and every
tag kind.

## Appendix: prior security-policy back-map

Not applicable — the repository had no `SECURITY.md` and no document titled threat model at the bound commit; the change that adds this model also adds a `SECURITY.md` derived from it, written after the maintainer answered the questions; the statements mined for this model come from the README, `docs/`, manifest and build-file comments and source-file header comments, each cited inline, and from the sibling server and Office models.

## Appendix A: glossary

| Term | Plain meaning |
| --- | --- |
| Threat model | The written security contract between a project and the people who run or use it. Not a bug list; it describes the project as it is. |
| Crew | The staff app in the bus ("Buspilot Crew" on Google Play). |
| Operator | A customer of Buspilot: a school, a driving school, a hotel. Its data is one tenant in the shared database. |
| Shift | A person's time on one vehicle, from check-in to the end; positions are sent only during one. |
| Shared (shelf) phone | A phone that several drivers use; it signs out after each shift (up to 15 minutes later while photos are sent), and when none starts within 15 minutes. |
| Staff card | A printed card with a QR code. With the driver's PIN it signs them in on a registered shared phone. |
| Dedicated phone | A phone that stays in one bus and sends with the vehicle's own ID, without anyone signing in. |
| Bus screen | A tablet or car screen signed in as its bus; the crew tap their name to start. |
| Setup code | The QR code from Office that tells a phone which service and operator to use. It holds no secret; the one for a single shared phone also has a one-time code. |
| Device ID, tracking ID | The ID a phone sends with each position. On the Engine's position route it is the only credential. |
| Triager | Whoever decides whether an incoming report is a real problem, citing the section that justifies the call. |
| Disposition | The single bucket a report lands in after triage (§1.17). The set is closed. |
| Provenance tag | Who said so: **documented** (a source in this repository or a sibling model), **maintainer** (confirmed in a question wave), **assumption** (a cautious default to be ratified), **inferred** (an open question). Only the first two can close a report. |
| Close / escalate | Closing tells the reporter "not a problem for us" and needs a documented or maintainer claim. Otherwise the report goes to the maintainer with the intended disposition. |
| Sink | The specific place data flows into: a request, a stored value, a QR code, a record. |
| Control kind | What an attacker controls: the data, its size or rate, a resource name (an ID, a path), serialized state (a session), or a collaborator's behaviour. |
| Publishable key | The public key every client sends to Supabase; it identifies the project, not a person. Row-level security protects the data. |
| KUKSA Databroker | The service on a car that holds the car's signals (position, speed) for apps on its screens. |
| Security-critical / correctness-only | The tier of a property or disclaimer: whether a violation is a vulnerability or a bug. |
| False friend | Something that looks like a security guarantee but is not (a device ID looks like a name and is a credential). |
| Silence basis | A disclaimer written because nothing promises the property, rather than because the project stated a limit. It never closes a security-critical report. |

# Threat model: lessons from the Crew run

Date: 2026-12-16. The first draft of [`threat-model.md`](../threat-model.md)
(with `threat-model.yaml` and `threat-model.json`) was produced with the
Alpha-Omega `threat-model` plugin, version 1.2.1 at commit `192fd60`
(https://github.com/alpha-omega-security/threat-model, MIT), in draft-first
mode: the agent wrote version 1 from the repository and collected the open
questions for the maintainer in §1.18. This is the third Buspilot model
(buspilot-org/internal#29; this repository's issue is
buspilot-org/vehicle-app#76), after the server's (buspilot-org/server#83)
and Office's (buspilot-org/office#63), which it cites as siblings. The model
is a *draft, under maintainer review*: 13 questions in three waves wait for
one batch of answers.

## Time spent

| Phase | Agent wall time | Notes |
|---|---|---|
| Read the issue, the Geolonia skill and question bank, the plugin's references, the two sibling models and their open bus-screen revisions | about 15 min | The `/plugin` commands were not used; the validator and exporter ran from a checkout at the pin. |
| Recon and surface pass | about 30 min | About 32,000 lines of Dart. The README, `docs/`, the manifest, the Gradle signing block, the setup and bus-screen parsers, the session storage, the tracking and event code, the captcha view, the release scripts and the workflow were read directly; the GitHub settings with `gh api`. |
| Draft | about 30 min | Most claims are **documented**: the README and the source-file headers state the contract. The inferred claims are where the code does something no text states (where a setup code may send the token, what is in backups, the settings of a dedicated phone). |
| Backtest, sidecar, JSON export, validator | about 15 min | Synthesized only. The Office sidecar generator was reused with Crew's families, properties and mappings. |
| Fresh-subagent review and fixes | see the pull request | |

## Question-bank sections used

- The plugin's required wave-1 questions: scope and intended use (Q1),
  configuration support (Q2), the side-effects inventory (Q3). The
  coexistence question does not apply: there was no `SECURITY.md` and no
  earlier threat-model text.
- Geolonia **A** (hosted service, read from the client's side): Geolonia Q40
  roles (→ Q1); Q52 settings outside the repository (→ Q11).
- Geolonia **C** (multi-tenant service, as a client of one): Q60, the tenant
  boundary is the server's (→ Q1).
- Geolonia **E** (CLI and GitHub Actions): the read-only check and the fork
  pull request (§1.10), and the release scripts that talk to Play (→ Q11).
- Geolonia **F** (infrastructure), read for the Android manifest and the
  device-owner setup instead of CDK stacks (→ Q6, Q7).
- Geolonia **G** (meta): Q110 binding, Q111 policy, Q112 the reporting
  channel (→ Q4).

## What the question bank was missing

Written as generic questions with a proposed answer, in the bank's style:

- *A mobile client whose configuration comes from a QR code.* "We believe
  a configuration that arrives by QR code (or typed by hand) is trusted
  configuration that is also a URL: it decides which back end the person
  signs in to, where data goes and where the person's token is sent. We
  propose to say whether a forged code is in scope, and to list which values
  the app checks against something it already trusts (the build). Confirm."
  This became Q5 and the largest finding.
- *Credentials at rest on a phone.* "We believe the app keeps its session
  and device credentials in app-private storage without encryption, and that
  the platform's backup and device-transfer rules decide whether they leave
  the phone. Confirm, and say whether backups are in scope." (→ Q6)
- *A device that several people share.* "We believe whoever holds a
  signed-in shared device acts as the person signed in, and that records made
  there name the signed-in person, not who acted. Confirm, and say where the
  app ends the session." (→ Q8; the bank's roles assume one person per
  credential.)
- *A device left in a public place.* "We believe a device that stays in a
  vehicle or a lobby is held by anyone there; list what it shows and what
  can be changed without a staff sign-in." (→ Q7)
- *Sensor input from a host system.* "We believe data from the host system
  (a car's signal broker) is trusted; whatever writes to it already controls
  the host." (→ Q13)

## What did not fit

- The plugin's matrix wants eight dimensions for every family; for an app
  that only calls a server most are "not applicable". The two project
  dimensions (`x-credential-at-rest`, `x-configured-endpoint`) carry the
  substance.
- A known non-finding must be discharged by a property that covers its
  component. The exported boot receiver (it acts only on two system actions
  and only brings the app's own screen to the front) has no such property,
  so it was left out of §1.15 rather than discharged by an unrelated one.
- The car-screen build is a demo today; whether it counts as supported is
  a question (Q2), not a fact the repository states.

## Validator and exporter notes (at commit `192fd60`)

- §1.18 entries need "Proposed answer:" and "Lands in:" on lines of their
  own (sub-bullets); on one line the exporter leaves `lands_in` empty.
- `G3.property-voids` wants a `file:line` (or "nothing a user can switch")
  in every "Voided by"; a sentence without one fails.
- `SC.non-finding-discharge-scope` checks that the discharging property
  covers every component of the non-finding.
- `export_json.py` leaves the trust boundaries with the reachability text
  and `inferred`; `complete_json.py` sets them and the `description` after
  each export.

The scripts that regenerate the companions (`gen_sidecar.py` adapted for
Crew, `complete_json.py`, a recount of the tags) were kept outside the
repository.

## Wave questions (open)

The 13 questions and their proposed answers are in §1.18 of the model. Once
answered, they move here with the answers, the tags are promoted, §1.18 is
retired and `SECURITY.md` is added.

## Candidate issues (kept out of the model)

The model describes the app as it is. These were filed as issues instead:

- buspilot-org/vehicle-app#161 — check a setup code's hosts against the
  build's service before the access token goes there (Q5).
- buspilot-org/vehicle-app#162 — keep the session and the phone's IDs out of
  Android backups and device transfer (Q6).
- buspilot-org/vehicle-app#163 — protect the device ID and vehicle token in
  a dedicated phone's settings (Q7).

Not filed, because they are already tracked or are the server's: a PIN for
shared phones and bus screens (buspilot-org/vehicle-app#24 for shared
phones; the bus-screen ruling is buspilot-org/server#269), a per-device
token for positions (server model `D-POSITION-ID-IS-CREDENTIAL`), and the
revoked bus screen that keeps sending until its shift ends
(buspilot-org/server#274).

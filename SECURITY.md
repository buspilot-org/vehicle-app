# Security policy

## Reporting a vulnerability

Please report security problems privately, through GitHub's private
vulnerability reporting: open the **Security** tab of this repository and
choose **Report a vulnerability**. Do not open a public issue for a security
problem.

Please include what you found, how to reproduce it, and which build (the
app version from Google Play) or commit you tested.

## What we treat as a vulnerability

The security contract of this repository is its threat model,
[`threat-model.md`](threat-model.md) (with the machine-readable
[`threat-model.yaml`](threat-model.yaml) and
[`threat-model.json`](threat-model.json)). It says which inputs and
adversaries Buspilot Crew treats as untrusted, which properties it promises
(§1.11), which it does not (§1.12), and what the operators must do (§1.13).

- A report that breaks a security-critical property in §1.11 is a
  vulnerability; one that breaks a correctness-only property is a bug, which
  you may report privately all the same. The most important ones: every
  request to Supabase carries only the publishable key and the signed-in
  person's own session (on a bus screen, the bus account's), and the app
  holds no secret Supabase key; the access token goes only in a request
  header, never into a URL or a log; on a shift phone, positions are sent
  only during a shift and only by the driver's phone (a phone that stays in
  one bus sends whenever tracking is on); a phone set up as a shared
  (shelf) phone signs out when the app sees the shift end; the captcha view
  navigates only to the app's captcha page and Cloudflare's challenge host;
  a bus screen code goes only to the build's own service; the Play build
  takes a setup code only for its own service, and the access token goes
  only to that service's engine (`P-SETUP-FOR-BUILD-SERVICE`).
- A report about a property listed in §1.12 is a known limit, and we close
  it citing the model. The ones you may meet first: a phone's device ID is
  the bus's credential for positions (`D-DEVICE-ID-IS-CREDENTIAL`); in a
  self-hosted build without a service, a setup code is trusted
  configuration, so a forged one can send a phone elsewhere
  (`D-SETUP-IS-TRUSTED-CONFIG`); whoever holds a signed-in phone or stands at
  a bus screen acts for the person signed in or picked
  (`D-SHARED-PHONE-HOLDER`, `D-BUS-SCREEN-PICK-NOT-AUTHENTICATED`). Some of
  these have open improvement issues.
- What a staff member may read or change is decided by the server's
  row-level security and functions. Reports about that belong in
  [buspilot-org/server](https://github.com/buspilot-org/server), whose
  threat model covers it, even when you found them through Crew.

## Supported versions

Supported: the latest Play build ("Buspilot Crew"), built from a commit on
`main`, and a build from `main` for your own Buspilot service (self-hosted)
on the same terms. Debug builds are for development only; the car-screen
build is a demo, not supported for production use. There are no release
branches; fixes go to `main` and reach phones with the next release.

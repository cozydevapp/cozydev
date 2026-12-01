# Security

Report a vulnerability in confidence through GitHub's private form (the **Security** tab, then **Report a vulnerability**).
There is no email address for reports. Only the latest version gets fixes.

What to expect of a terminal:

- It runs what its configuration and your shell's rc file say, and what runs in a tab runs with the terminal's
  permissions: a privacy permission you give cozydev, such as Full Disk Access, every program in its tabs has too.
  cozydev does not sandbox your shell or your agents.
- Started from its disk image, cozydev can copy itself to Applications. It checks that the copy's signature is its own,
  and takes the quarantine mark off that copy only.
- A theme of your own draws anything in the scene behind your text. Install only themes you trust.
- Open-Meteo gets your place and a city's name as you type it; NOAA and CelesTrak get no place.
- `updates.cozydev.io` is asked once a day for a newer version (off under Settings ▸ Scene); nothing about you is sent.
  An update's disk image comes from github.com, which redirects to GitHub's file storage; Share Your Theme… opens github.com.
- Sparkle installs nothing without cozydev's signature, checked before anything is unpacked. Its two known limits: it
  follows a redirect, and it reads a feed of any size.

Check a download: `spctl -a -vv /Applications/cozydev.app` must say `Notarized Developer ID` and name this team, and
`defaults read /Applications/cozydev.app/Contents/Info SUPublicEDKey` must print this key.
- Team id: `CT8XBA7LM5` (from `App/release.conf`)
- Public key: `eEqMbDDr1HOUbajrWd8Zx5g/Fo8eIyI+6C10I4wKnZ0=`

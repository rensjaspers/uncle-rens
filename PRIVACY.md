# Privacy policy

Uncle Rens' Content Blocker (in Dutch: Oom Rens' Content Blocker) does not collect any data. There is no account, analytics, advertising or server run by the developer. Questions: hi@rensjaspers.nl.

## What stays on your device

- Your settings and rules.
- The number of blocked, allowed and failed requests per day, for at most 30 days, today included. Nothing is counted or logged during a pause.
- Only if you turn it on: an activity log with the time, domain and matching rule of each request. You choose 1, 7 or 30 days. Expired activity and counts are hidden at once and removed from storage when the app or the filter next runs. You can delete it at any time. Deletion is immediate.

The activity log is excluded from device backups. Nothing is written to the iOS system log, and nothing is synchronized with iCloud. Your settings can be part of your own device backup.

## Every network request the app makes

| Request | When | What the other side sees |
| --- | --- | --- |
| Filter lists of the categories and lists you enable, from the addresses shown in the app | When you turn one on, about once a day, or when you tap Update now | Your IP address and which list you download |
| Settings > Diagnostics > Test if it works: `www.apple.com` and a random name under a blocked domain | Only when you tap the button | Your DNS server sees `www.apple.com`. It can also see the random name if blocking does not work |
| DNS requests that are not blocked | When an app looks up a domain | The DNS server of your network, or the server you choose, sees the domain, as it would without this app |

The list downloads send no identifier, cookie, app name or version. Built-in lists come from GitHub, GitLab, jsDelivr, AdGuard, OISD and EasyList. Those services have their own privacy policies.

If you use your own DNS server and turn on "Use the network when it fails", the DNS server of your network receives requests that your server does not answer.

## VPN profile

iOS calls the local filter a VPN. No traffic goes to a VPN server. The app does not sell, use or disclose any data to third parties.

## Diagnostics

The diagnostic report contains no domains, addresses or rules. The app never sends it. You can share it yourself.
